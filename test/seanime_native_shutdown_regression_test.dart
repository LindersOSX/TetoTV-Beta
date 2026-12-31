import 'dart:io';

import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

// Explicit opt-in: these headless tests require the already-built native DLL.
// All inputs are local fixtures; network and external providers are not used.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final nativeEnabled =
      Platform.isWindows &&
      Platform.environment['TETOTV_NATIVE_QUICKJS_TESTS'] == '1';
  const episode = EpisodeReference(
    anilistMediaId: 1,
    title: 'Shutdown Fixture',
    episode: 1,
  );

  SeanimeJavascriptProvider fixture(String searchBody) {
    final manifest = MarketplaceAddon.tryParse({
      'id': 'native-shutdown-fixture',
      'name': 'Shutdown Fixture',
      'description': 'Synthetic native shutdown regression',
      'author': 'TetoTV',
      'manifestURI': 'https://example.com/manifest.json',
      'payloadURI': 'https://example.com/provider.js',
      'version': '1.0.0',
      'type': 'onlinestream-provider',
      'language': 'javascript',
      'lang': 'en',
    }, repositoryUrl: 'https://example.com/catalog.json')!;
    return SeanimeJavascriptProvider(
      InstalledStreamingAddon(
        manifest: manifest,
        payload:
            '''
          class Provider {
            getSettings() { return {episodeServers: ['Fixture'], supportsDub: false}; }
            async search(input) { $searchBody }
            async findEpisodes(id) { return [{id: 'one', number: 1, url: 'one'}]; }
            async findEpisodeServer(episode, server) {
              return {server, videoSources: [
                {url: 'https://example.com/one.mp4', quality: '1080p'}
              ]};
            }
          }
        ''',
        enabled: true,
        installedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      validateResultTarget: (_) async {},
    );
  }

  test(
    'native worker result/exit ordering and slots survive repeated successful searches',
    () async {
      final provider = fixture(
        "return [{id: 'show', title: input.query, subOrDub: 'sub'}];",
      );
      for (var attempt = 0; attempt < 12; attempt++) {
        final result = await provider.streams(episode);
        expect(result, hasLength(1));
        expect(result.single.uri.toString(), 'https://example.com/one.mp4');
      }
    },
    skip: !nativeEnabled,
  );

  test(
    'cancelled native promise workers release their leases for the next search',
    () async {
      final provider = fixture('return await new Promise(() => {});');
      for (var attempt = 0; attempt < 8; attempt++) {
        final cancellation = WebProviderCancellation();
        final search = provider.streams(episode, cancellation: cancellation);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        cancellation.cancel();
        await expectLater(
          search.timeout(const Duration(seconds: 3)),
          throwsA(isA<WebProviderSearchCancelled>()),
        );
      }
    },
    skip: !nativeEnabled,
  );

  test(
    'synchronous native JS unwinds before cancellation completes',
    () async {
      final provider = fixture('for (;;) {}');
      final cancellation = WebProviderCancellation();
      final search = provider.streams(episode, cancellation: cancellation);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      cancellation.cancel();
      await expectLater(
        search.timeout(const Duration(seconds: 9)),
        throwsA(isA<WebProviderSearchCancelled>()),
      );
    },
    skip: !nativeEnabled,
    timeout: const Timeout(Duration(seconds: 15)),
  );

  test(
    'overlapping searches cannot exceed the native worker cap and recover after exit',
    () async {
      final waiting = fixture('return await new Promise(() => {});');
      final cancellations = List.generate(6, (_) => WebProviderCancellation());
      final pending = [
        for (final cancellation in cancellations)
          waiting.streams(episode, cancellation: cancellation),
      ];
      await expectLater(
        waiting.streams(episode),
        throwsA(
          isA<StateError>().having(
            (error) => error.message.toString(),
            'message',
            contains('workers are still stopping'),
          ),
        ),
      );
      for (final cancellation in cancellations) {
        cancellation.cancel();
      }
      await Future.wait([
        for (final search in pending)
          expectLater(
            search.timeout(const Duration(seconds: 3)),
            throwsA(isA<WebProviderSearchCancelled>()),
          ),
      ]);
      final working = fixture(
        "return [{id: 'show', title: input.query, subOrDub: 'sub'}];",
      );
      expect(await working.streams(episode), hasLength(1));
    },
    skip: !nativeEnabled,
  );
}
