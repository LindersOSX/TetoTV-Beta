import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_web_provider.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

// Explicit owner-authorized local test only. Pins are restricted to the five
// reviewed catalog artifacts for this regression. No automatic trust on the
// user's real app. Never fetch media bytes or export stream locators/headers.
const _yuzonoSigner =
    'cbec121aa82ebb02aaa73806992e0368a97d47b5451ed6524816d03084c45905';
const _sample = [
  (
    'anidb',
    '16.14',
    'c6b7ca98152dd4d533925ad2c5bb86fe471a77ca06a5dbab132b9ecfc07486c9',
    _yuzonoSigner,
  ),
  (
    'animetake',
    '16.23',
    '9ed807ca01d49d3ca17ddf234eb1ad365950ff5d11b297c1091bb97d339a50aa',
    _yuzonoSigner,
  ),
  (
    'animenosub',
    '14.33',
    '0b72bc7a9bee127dc3dad8b6cb5b7ff73011c10ed032c0c292b5626d7b0af09c',
    _yuzonoSigner,
  ),
  (
    'kisskh',
    '16.13',
    '050f5b2332013e543cec779e099be6fe33f0b7ffcbbc3d46c8bf41ee7b87d877',
    _yuzonoSigner,
  ),
  (
    'anilab',
    '16.20',
    '58d663245495156f194bb9ccbb22661c3d7512b3f45dab13aab4ea3804647871',
    'c7ebe223044970f2f9738f600dc25c180d3ed03994e088aaf5709338c57b93af',
  ),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const root = String.fromEnvironment('TETO_TEST_ANDROID_CATALOG_ROOT');
  const optIn = bool.fromEnvironment('TETO_TEST_LIVE_CATALOG');

  testWidgets(
    'compare pinned catalog extensions on disposable Android',
    (_) async {
      expect(optIn && Platform.isAndroid && root.isNotEmpty, isTrue);
      final gateway = AniyomiGateway(supportedPlatform: true);
      final approvals = <String>[];
      final providers =
          <
            ({
              String slug,
              AniyomiWebProvider source,
              Map<String, Object?> diagnostics,
            })
          >[];
      final results = <Map<String, Object?>>[];
      try {
        await gateway.configure(true, revokeApprovals: false);
        final initial = await gateway.call('list');
        expect(
          initial['extensions'],
          isEmpty,
          reason: 'Use a disposable, empty test profile',
        );
        for (final (slug, version, hash, signer) in _sample) {
          final file = File('$root/aniyomi-en.$slug-v$version.apk');
          expect(await file.length(), lessThanOrEqualTo(8 * 1024 * 1024));
          expect(sha256.convert(await file.readAsBytes()).toString(), hash);
          final identity = await gateway.call('inspect', {
            'path': file.path,
            'kind': 'anime',
          });
          expect(
            identity['packageName'],
            'eu.kanade.tachiyomi.animeextension.en.$slug',
          );
          expect(identity['versionName'], version);
          expect(identity['apkSha256'], hash);
          expect(identity['certificateSha256'], signer);
          final approval = await gateway.call('approve', {
            'inspectionId': identity['inspectionId'],
          });
          final id = approval['extensionId'] as String;
          approvals.add(id);
          final data = await gateway.request({
            'operation': 'sources',
            'extensionId': id,
          });
          final sources = data['sources'] as List;
          expect(sources, hasLength(1));
          final source = sources.single as Map;
          final details = <String, Object?>{};
          providers.add((
            slug: slug,
            diagnostics: details,
            source: AniyomiWebProvider(
              extensionId: id,
              sourceId: source['id'] as String,
              name: slug,
              apkSha256: hash,
              requiresLocalProxy: identity['requiresLocalProxy'] == true,
              request: gateway.request,
              startRequest: gateway.startRequest,
              onDiagnostic: details.addAll,
            ),
          ));
        }
        const episode = EpisodeReference(
          anilistMediaId: 21,
          title: 'One Piece',
          titleRomaji: 'ONE PIECE',
          episode: 1,
          year: 1999,
        );
        for (var index = 0; index < providers.length; index += 2) {
          await Future.wait(
            providers.skip(index).take(2).map((entry) async {
              var count = 0;
              try {
                final streams = await entry.source.streams(episode);
                count = streams
                    .where(
                      (stream) =>
                          stream.providerId == entry.source.id &&
                          stream.matchedEpisodeNumber == episode.episode,
                    )
                    .length;
              } on AniyomiWebProviderFailure {
                // The provider has already produced a closed, bounded diagnostic.
              } catch (_) {
                // Do not leak upstream exceptions or locators to test output.
              }
              final summary = <String, Object?>{
                'plugin': entry.slug,
                'candidates': count,
                for (final field in [
                  'stage',
                  'reason_code',
                  'native_code',
                  'native_stage',
                  'capability_code',
                  'broker_status_code',
                  'exact_title_match_count',
                  'exact_episode_match_count',
                ])
                  if (entry.diagnostics.containsKey(field))
                    field: entry.diagnostics[field],
              };
              results.add(summary);
              // ignore: avoid_print
              print('CATALOG_PROBE ${jsonEncode(summary)}');
            }),
          );
        }
        expect(results.length, _sample.length);
      } finally {
        try {
          for (final id in approvals.reversed) {
            await gateway.call('revoke', {'extensionId': id});
          }
        } finally {
          await gateway.configure(false, revokeApprovals: false);
          gateway.dispose();
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
    skip: !optIn,
  );
}
