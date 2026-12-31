import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/aniyomi/data/aniyomi_web_provider.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/web_playback_proxy.dart';
import 'package:anime_tv/features/marketplace/data/web_stream_validator.dart';
import 'package:anime_tv/features/player/application/media3_platform_player.dart';
import 'package:anime_tv/features/player/presentation/media3_video_surface.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'support/first_party_aniyomi_relay_fixtures.dart';

/// Uses the repository's own generated HLS smoke media. The opt-in signed
/// fixture mode executes two exact first-party APKs through the real native
/// runtime instead of synthetic DTOs. No third-party site is accessed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const fixtureRoot = String.fromEnvironment('TETO_RELAY_FIXTURE_ROOT');

  testWidgets(
    'two fixture sources play through the shared HLS relay',
    (tester) async {
      expect(Platform.isAndroid || Platform.isWindows, isTrue);
      expect(
        fixtureRoot,
        isNotEmpty,
        reason: 'Stage the synthetic HLS fixture.',
      );
      final nativeFixtures = FirstPartyAniyomiRelayFixtures.enabled
          ? await FirstPartyAniyomiRelayFixtures.open()
          : null;
      if (nativeFixtures != null) addTearDown(nativeFixtures.close);
      final episode = EpisodeReference(
        anilistMediaId: 1,
        title: nativeFixtures == null ? 'Relay fixture' : 'Fixture anime',
        episode: 1,
      );
      final segmentBytes = {
        for (final name in ['seg-000.ts', 'seg-001.ts'])
          name: await File('$fixtureRoot/$name').readAsBytes(),
      };
      final requests = <Uri>[];
      final fixtureHost = nativeFixtures == null
          ? 'relay-fixture.example'
          : 'media.example.test';
      final proxy = WebPlaybackProxy(
        upstream: PinnedPublicWebProxyUpstream(
          targetValidator: (uri) async {
            if (uri.scheme != 'https' || uri.host != fixtureHost) {
              throw StateError('Unexpected synthetic target');
            }
          },
          hopFetcher: (request) async {
            requests.add(request.uri);
            final rootMatch = nativeFixtures == null
                ? null
                : RegExp(
                    r'^/(fixture|api17)\.m3u8$',
                  ).firstMatch(request.uri.path);
            final match = RegExp(
              nativeFixtures == null
                  ? r'^/(one|two)/(master\.m3u8|media/index\.m3u8|media/parts/seg-00[01]\.ts)$'
                  : r'^/(fixture|api17)/(media/index\.m3u8|media/parts/seg-00[01]\.ts)$',
            ).firstMatch(request.uri.path);
            if ((match == null && rootMatch == null) ||
                request.uri.hasQuery ||
                request.uri.hasFragment) {
              throw StateError('Unrecognized fixture resource');
            }
            final sourceName = (rootMatch ?? match)!.group(1)!;
            final path = rootMatch == null ? match!.group(2)! : 'master.m3u8';
            final manifest = path.endsWith('.m3u8');
            final bytes = switch (path) {
              'master.m3u8' => utf8.encode(
                '#EXTM3U\n#EXT-X-DEFINE:NAME="folder",VALUE="${rootMatch == null ? 'media' : '$sourceName/media'}"\n'
                '#EXT-X-STREAM-INF:BANDWIDTH=1000000\n'
                r'{$folder}/index.m3u8'
                '\n',
              ),
              'media/index.m3u8' => utf8.encode(
                '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:10\n'
                '#EXT-X-PLAYLIST-TYPE:VOD\n'
                '#EXT-X-DEFINE:NAME="folder",VALUE="parts"\n'
                '#EXTINF:10.416667,\n'
                r'{$folder}/seg-000.ts'
                '\n'
                '#EXTINF:4.583333,\n'
                r'{$folder}/seg-001.ts'
                '\n#EXT-X-ENDLIST\n',
              ),
              _ => segmentBytes[path.split('/').last]!,
            };
            final range = request.range == null
                ? null
                : RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(request.range!);
            final start = range == null ? 0 : int.parse(range[1]!);
            if (start >= bytes.length) {
              return WebProxyUpstreamResponse(
                statusCode: 416,
                uri: request.uri,
                requestHeaders: request.headers,
                headers: {
                  'content-range': ['bytes */${bytes.length}'],
                },
                body: const Stream.empty(),
              );
            }
            final end = range == null || range[2]!.isEmpty
                ? bytes.length - 1
                : int.parse(range[2]!).clamp(start, bytes.length - 1);
            final part = bytes.sublist(start, end + 1);
            return WebProxyUpstreamResponse(
              statusCode: range == null ? 200 : 206,
              uri: request.uri,
              requestHeaders: request.headers,
              headers: {
                'content-type': [
                  manifest ? 'application/vnd.apple.mpegurl' : 'video/mp2t',
                ],
                'content-length': ['${part.length}'],
                'accept-ranges': ['bytes'],
                if (range != null)
                  'content-range': ['bytes $start-$end/${bytes.length}'],
              },
              body: request.method == 'HEAD'
                  ? const Stream.empty()
                  : Stream.value(part),
            );
          },
        ),
      );
      addTearDown(proxy.close);
      final validator = WebStreamValidator(proxy: proxy);
      if (Platform.isWindows) MediaKit.ensureInitialized();

      final fixtures = nativeFixtures == null
          ? [('one', '71'), ('two', '72')]
          : [('fixture', '42'), ('api17', '17001')];
      final sources = <String, AniyomiWebProvider>{};
      for (final (name, id) in fixtures) {
        final source = nativeFixtures != null
            ? await nativeFixtures.install(name)
            : AniyomiWebProvider(
                extensionId: 'fixture-$name',
                sourceId: id,
                name: 'Synthetic $name',
                validateResultTarget: (_) async {},
                request: (request) async => switch (request['operation']) {
                  'search' => {
                    'items': [
                      {'url': '/fixture', 'title': episode.title},
                    ],
                  },
                  'details' => {
                    'item': {'url': '/fixture', 'title': episode.title},
                  },
                  'episodes' => {
                    'chapters': [
                      {'url': '/episode', 'name': 'Episode 1', 'number': 1.0},
                    ],
                  },
                  'videos' => {
                    'videos': [
                      {
                        'url':
                            'https://relay-fixture.example/$name/master.m3u8',
                        'quality': '720p',
                      },
                    ],
                  },
                  _ => throw StateError('Unexpected synthetic operation'),
                },
              );
        sources[name] = source;
      }
      if (nativeFixtures != null) {
        final installed = await nativeFixtures.gateway.call('list');
        expect(installed['extensions'], hasLength(2));
      }
      final progress = await aggregateWebStreamingProvidersIncrementally(
        sources.values.toList(),
        episode,
        maxConcurrentProviders: 2,
        deadline: aniyomiDiscoveryRuntimeLimit + const Duration(seconds: 2),
      ).last;
      expect(progress.isComplete, isTrue);
      expect(progress.completedProviders, 2);
      expect(progress.totalProviders, 2);
      final aggregate = progress.aggregation;
      expect(aggregate.failures, isEmpty);
      expect(aggregate.streams, hasLength(2));
      expect(
        aggregate.streams.map((row) => row.providerId).toSet(),
        sources.values.map((source) => source.id).toSet(),
      );
      for (final (name, _) in fixtures) {
        final source = sources[name]!;
        final stream = aggregate.streams.singleWhere(
          (row) => row.providerId == source.id,
        );
        expect(stream.providerId, source.id);
        expect(stream.matchedEpisodeNumber, episode.episode);
        if (nativeFixtures != null && name == 'api17') {
          final headers = stream.headers.map(
            (key, value) => MapEntry(key.toLowerCase(), value),
          );
          expect(headers['referer'], 'https://embed.example.test/');
          expect(headers['user-agent'], 'tetotv-fixture-api17');
        }
        final validated = await validator.validate(stream.uri, stream.headers);
        expect(validated.uri.host, '127.0.0.1');
        expect(validated.headers, isEmpty);
        expect(validated.contentType, 'application/vnd.apple.mpegurl');
        expect(proxy.isOwnedPlaybackProxyUri(validated.uri), isTrue);
        final backend = Platform.isAndroid ? Media3PlatformPlayer() : null;
        final player = backend == null
            ? Player()
            : Player(platformPlayer: backend);
        final errors = <String>[];
        final events = player.stream.error.listen(errors.add);
        final widget = backend == null
            ? Video(
                controller: VideoController(player),
                controls: NoVideoControls,
              )
            : Media3VideoSurface(player: backend, useSurfaceView: false);
        try {
          await tester.pumpWidget(MaterialApp(home: Scaffold(body: widget)));
          // Match the production resolver: opaque relay tokens do not have a
          // file extension, so Media3 needs the validated MIME hint.
          await player.open(
            Media(
              validated.uri.toString(),
              extras: {'mimeType': validated.contentType},
            ),
          );
          final deadline = Stopwatch()..start();
          while (((player.state.width ?? 0) <= 0 ||
                  player.state.position.inMilliseconds < 500) &&
              errors.isEmpty &&
              deadline.elapsed < const Duration(seconds: 30)) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(errors, isEmpty);
          expect(player.state.width, greaterThan(0));
          expect(
            player.state.position.inMilliseconds,
            greaterThanOrEqualTo(500),
          );
          if (backend != null) {
            final frames = await backend.readProperty(
              'tetotv-rendered-frame-count',
            );
            expect(frames, isNotNull);
            expect(int.tryParse(frames.toString()) ?? 0, greaterThan(0));
          }
          expect(
            requests.any((uri) => uri.path == '/$name/media/parts/seg-000.ts'),
            isTrue,
          );
        } finally {
          try {
            await tester.pumpWidget(const SizedBox.shrink());
            await events.cancel();
            await player.dispose();
          } finally {
            await validated.session?.close();
          }
        }
        expect(proxy.activeSessionCount, 0);
        // ignore: avoid_print
        print(
          'RELAY_PLAYBACK_PASS ${nativeFixtures == null ? 'synthetic' : 'signed'} $name ${Platform.operatingSystem}',
        );
      }
      expect(requests.every((uri) => !uri.toString().contains(r'{$')), isTrue);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
