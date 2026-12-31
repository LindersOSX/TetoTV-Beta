import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/features/streaming/data/stremio_torrent_release_source.dart';
import 'package:anime_tv/features/streaming/data/stremio_web_stream_provider.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const addon = HttpStreamAddon(
  manifestUrl: 'https://addon.example/private-token/manifest.json?auth=private',
);
const episode = EpisodeReference(
  anilistMediaId: 1,
  malMediaId: 2,
  title: 'Example Show Part 2',
  episode: 3,
  year: 2026,
);
final media = {
  'url': 'https://cdn.example/master.m3u8',
  'name': '1080p Dual Audio',
  'behaviorHints': {
    'proxyHeaders': {
      'request': {
        'Referer': 'https://site.example/',
        'Origin': 'https://site.example',
        'User-Agent': 'Example',
        'Host': 'evil.example',
        'Content-Length': '1',
        'Bad': 'x\r\ny',
      },
    },
  },
  'subtitles': [
    {'url': 'https://captions.example/spanish.vtt', 'lang': 'spa'},
    {'url': 'https://captions.example/english.vtt', 'lang': 'eng'},
  ],
};

void main() {
  test(
    'all stream resource declarations are considered, not just the first',
    () async {
      final requests = <Uri>[];
      final provider = _provider(
        onAddon: (request) {
          requests.add(request.uri);
          return request.uri.path.endsWith('manifest.json')
              ? {
                  'types': ['movie', 'series'],
                  'resources': [
                    {
                      'name': 'stream',
                      'types': ['movie'],
                      'idPrefixes': ['tt'],
                    },
                    {
                      'name': 'stream',
                      'types': ['series'],
                      'idPrefixes': ['kitsu'],
                    },
                  ],
                }
              : {
                  'streams': [media],
                };
        },
      );
      expect(await provider.streams(episode), hasLength(1));
      expect(
        Uri.decodeFull(requests.last.path),
        contains('/stream/series/kitsu:44:3.json'),
      );
    },
  );

  for (final prefixes in [null, <String>[]]) {
    test(
      'object resource prefixes $prefixes do not inherit global restrictions',
      () async {
        final provider = _provider(
          onAddon: (request) => request.uri.path.endsWith('manifest.json')
              ? {
                  'types': ['series'],
                  'idPrefixes': ['unrelated_namespace:'],
                  'resources': [
                    {
                      'name': 'stream',
                      'types': ['series'],
                      'idPrefixes': ?prefixes,
                    },
                  ],
                }
              : {
                  'streams': [media],
                },
        );
        expect(await provider.streams(episode), hasLength(1));
      },
    );
  }

  test(
    'resource type and prefix permissions are not combined into a cross product',
    () async {
      var metadataCalls = 0;
      final paths = <String>[];
      final provider = _provider(
        onAddon: (request) {
          paths.add(Uri.decodeFull(request.uri.path));
          return request.uri.path.endsWith('manifest.json')
              ? {
                  'types': ['movie', 'series'],
                  'resources': [
                    {
                      'name': 'stream',
                      'types': ['series'],
                      'idPrefixes': ['kitsu:'],
                    },
                    {
                      'name': 'stream',
                      'types': ['movie'],
                      'idPrefixes': ['tt'],
                    },
                  ],
                }
              : {'streams': []};
        },
        onMetadata: (_) {
          metadataCalls++;
          return {'metas': []};
        },
      );
      expect(await provider.streams(episode), isEmpty);
      expect(metadataCalls, 0);
      expect(
        paths.where((path) => path.contains('/stream/')).single,
        contains('/series/kitsu:44:3.json'),
      );
    },
  );

  for (final prefix in ['kitsu:44', 'kitsu:99']) {
    test(
      'specific prefix $prefix is checked against the full requested ID',
      () async {
        var streamRequests = 0;
        final provider = _provider(
          onAddon: (request) {
            if (request.uri.path.endsWith('manifest.json')) {
              return _manifest(prefix: prefix);
            }
            streamRequests++;
            return {
              'streams': [media],
            };
          },
        );
        final streams = await provider.streams(episode);
        expect(streams.length, prefix == 'kitsu:44' ? 1 : 0);
        expect(streamRequests, prefix == 'kitsu:44' ? 1 : 0);
      },
    );
  }

  test('a movie-only add-on is a normal no-match for a TV episode', () async {
    final provider = _provider(
      onAddon: (_) => _manifest(types: ['movie'], prefix: 'tt'),
      onMetadata: (_) =>
          throw StateError('No metadata request should be made.'),
    );
    await provider.checkConnection();
    expect(await provider.streams(episode), isEmpty);
  });

  test(
    'a malformed stream response is not mislabeled as a broken manifest',
    () async {
      final provider = _provider(
        onAddon: (request) => request.uri.path.endsWith('manifest.json')
            ? _manifest()
            : {'error': 'private https://example.test/token'},
      );
      await expectLater(
        provider.streams(episode),
        throwsA(
          isA<HttpAddonFailure>()
              .having((failure) => failure.stage, 'stage', 'stream_extraction')
              .having((failure) => failure.reason, 'reason', 'invalid_response')
              .having(
                (failure) => failure.message,
                'message',
                isNot(contains('manifest')),
              )
              .having(
                (failure) => failure.message,
                'private body',
                isNot(contains('private')),
              ),
        ),
      );
    },
  );

  for (final status in [301, 302, 307]) {
    test(
      'stream redirect $status remains rejected at the stream stage',
      () async {
        var requests = 0;
        final provider = _provider(
          onAddon: (request) {
            requests++;
            return request.uri.path.endsWith('manifest.json')
                ? _manifest()
                : status;
          },
        );
        await expectLater(
          provider.streams(episode),
          throwsA(
            isA<HttpAddonFailure>()
                .having(
                  (failure) => failure.stage,
                  'stage',
                  'stream_extraction',
                )
                .having(
                  (failure) => failure.reason,
                  'reason',
                  'invalid_response',
                ),
          ),
        );
        expect(requests, 2);
      },
    );
  }

  test(
    'metadata 404 keeps the lookup stage rather than blaming configuration',
    () async {
      final provider = _provider(
        onAddon: (_) => _manifest(prefix: 'tt'),
        onMetadata: (_) => 404,
      );
      await expectLater(
        provider.streams(
          const EpisodeReference(
            anilistMediaId: 1,
            title: 'Example Show',
            episode: 3,
            year: 2026,
          ),
        ),
        throwsA(
          isA<HttpAddonFailure>()
              .having((failure) => failure.stage, 'stage', 'title_matching')
              .having((failure) => failure.reason, 'reason', 'http_404')
              .having(
                (failure) => failure.message,
                'message',
                contains('title lookup'),
              ),
        ),
      );
    },
  );

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('checks HTTP result identity and filename independently', () {
    final good = {
      ...media,
      'name': 'Server - 1',
      'episodeIdentity': {
        'seriesIds': {'anilist': 1},
        'episodeNumber': 3,
      },
    };
    final results = StremioWebStreamProvider.parseStreams(
      {
        'streams': [
          {
            ...good,
            'url': 'https://cdn.example/wrong-series.m3u8',
            'episodeIdentity': {
              'seriesIds': {'anilist': 9},
              'episodeNumber': 3,
            },
          },
          {
            ...good,
            'url': 'https://cdn.example/wrong-episode.m3u8',
            'behaviorHints': {'filename': 'Example Show S02E04.mkv'},
          },
          good,
        ],
      },
      addon: addon,
      episode: episode,
    );
    expect(results.single.uri.path, '/master.m3u8');
    expect(results.single.episodeIdentity?.seriesIds, {'anilist': '1'});
    expect(results.single.matchedEpisodeNumber, 3);
  });

  test(
    'personal add-on normalization rejects private hosts, credentials and unsupported protocols',
    () {
      expect(
        normalizeHttpStreamAddonUrl(
          'stremio://addon.example/config/manifest.json',
        ),
        'https://addon.example/config/manifest.json',
      );
      for (final value in [
        'http://addon.example/manifest.json',
        'https://localhost/manifest.json',
        'https://127.0.0.1/manifest.json',
        'https://10.0.0.1/manifest.json',
        'https://user:pass@addon.example/manifest.json',
        'https://addon.example/page',
        'https://addon.example/manifest.json#secret',
      ]) {
        expect(normalizeHttpStreamAddonUrl(value), isNull, reason: value);
      }
    },
  );
  test(
    'identity and card address never contain personal configuration or query',
    () {
      expect(addon.id, matches(r'^http-addon:[a-f0-9]{64}$'));
      expect(addon.displayAddress, 'https://addon.example/…/manifest.json');
      expect(addon.id, isNot(contains('private')));
      expect(addon.name, 'HTTP stream add-on');
    },
  );
  test(
    'parses HTTPS media, safe required headers and the preferred caption language',
    () {
      final stream = StremioWebStreamProvider.parseStreams(
        {
          'streams': [media],
        },
        addon: addon,
        episode: episode,
        preferredSubtitleLanguage: 'spa',
      ).single;
      expect(stream.uri.toString(), 'https://cdn.example/master.m3u8');
      expect(stream.headers, {
        'Referer': 'https://site.example/',
        'Origin': 'https://site.example',
        'User-Agent': 'Example',
      });
      expect(stream.subtitleLanguage, 'spa');
      expect(
        stream.subtitleUri.toString(),
        'https://captions.example/spanish.vtt',
      );
      expect(
        stream.effectiveAudioCapability,
        WebStreamAudioCapability.subAndDub,
      );
      expect(
        stream.matchedEpisodeNumber,
        isNull,
      ); // The request is not evidence.
    },
  );
  test('unknown audio remains unknown and captions do not imply a dub', () {
    final stream = StremioWebStreamProvider.parseStreams(
      {
        'streams': [
          {...media, 'name': '1080p'},
        ],
      },
      addon: addon,
      episode: episode,
    ).single;
    expect(stream.audioCapability, WebStreamAudioCapability.unknown);
    expect(stream.audioLanguages, isEmpty);
  });
  group('HTTP add-on audio metadata', () {
    WebStreamResult parse(Map<String, Object?> fields) =>
        StremioWebStreamProvider.parseStreams(
          {
            'streams': [
              {...media, 'name': '1080p', ...fields},
            ],
          },
          addon: addon,
          episode: episode,
        ).single;

    for (final fixture in [
      (
        name: 'English language array',
        metadata: <String, Object?>{
          'audioLanguages': ['en-US'],
        },
        languages: ['eng'],
        capability: WebStreamAudioCapability.dub,
      ),
      (
        name: 'Japanese and English track objects',
        metadata: <String, Object?>{
          'audioTracks': [
            {'language': 'ja'},
            {'lang': 'eng'},
          ],
        },
        languages: ['jpn', 'eng'],
        capability: WebStreamAudioCapability.subAndDub,
      ),
      (
        name: 'Spanish language field',
        metadata: <String, Object?>{'audioLanguage': 'es-MX'},
        languages: ['spa'],
        capability: WebStreamAudioCapability.dub,
      ),
      (
        name: 'Japanese-only language field',
        metadata: <String, Object?>{'audioLanguage': 'jpn'},
        languages: ['jpn'],
        capability: WebStreamAudioCapability.sub,
      ),
      (
        name: 'explicit dual-audio capability',
        metadata: <String, Object?>{'audioMode': 'dual audio'},
        languages: <String>[],
        capability: WebStreamAudioCapability.subAndDub,
      ),
    ]) {
      test('reads ${fixture.name} without inferring it from captions', () {
        final stream = parse(fixture.metadata);
        expect(stream.audioLanguages, fixture.languages);
        expect(stream.effectiveAudioCapability, fixture.capability);
        expect(stream.isDubbed, fixture.capability.supportsDub);
        // Language metadata is not an external audio attachment. It cannot
        // manufacture another selectable native track in a single-audio file.
        expect(stream.externalAudioTracks, isEmpty);
      });
    }

    test('detects audio after the display label has been shortened', () {
      final stream = parse({
        'description':
            'Example Show S01E03 • 1080p H.264 MKV • Source: VAPlayer • '
            'Subtitles: ${List.filled(30, 'English, German, Portuguese').join(', ')}'
            '\nAudio: Japanese, English',
      });
      expect(stream.title.length, lessThanOrEqualTo(220));
      expect(stream.title, isNot(contains('Audio: Japanese')));
      expect(stream.audioLanguages, containsAll(['jpn', 'eng']));
      expect(
        stream.effectiveAudioCapability,
        WebStreamAudioCapability.subAndDub,
      );
    });

    test('reads audio from title when a separate description is present', () {
      final stream = parse({
        'description': '1080p • Subtitles: English, German',
        'title': 'Audio: Japanese, English',
      });
      expect(stream.audioLanguages, containsAll(['jpn', 'eng']));
      expect(
        stream.effectiveAudioCapability,
        WebStreamAudioCapability.subAndDub,
      );
    });

    test('recognizes a Japanese-only audio label as SUB', () {
      final stream = parse({'description': 'Audio: Japanese'});
      expect(stream.audioLanguages, ['jpn']);
      expect(stream.effectiveAudioCapability, WebStreamAudioCapability.sub);
    });

    test('trusts explicit track languages over a conflicting loose label', () {
      final stream = parse({
        'name': '1080p Dub',
        'audioTracks': [
          {'language': 'ja'},
        ],
      });
      expect(stream.audioLanguages, ['jpn']);
      expect(stream.effectiveAudioCapability, WebStreamAudioCapability.sub);
    });

    test('keeps a VAPlayer-style subtitle-only result unknown', () {
      final stream = parse({
        'description':
            'Example Show 2026 • S01E03 • 1080p • H.264 • MKV • '
            '~5.1 Mbps • Source: VAPlayer • 836 MB • '
            'Subtitles: American-English, German, Portuguese',
        'language': 'English',
        'subtitleTracks': [
          {'language': 'English'},
          {'language': 'German'},
        ],
      });
      expect(stream.audioLanguages, isEmpty);
      expect(stream.effectiveAudioCapability, WebStreamAudioCapability.unknown);
    });

    test('keeps metadata parsing bounded beyond the display limit', () {
      final stream = parse({'description': '${'x' * 9000}\nAudio: English'});
      expect(stream.title.length, lessThanOrEqualTo(220));
      expect(stream.audioLanguages, isEmpty);
      expect(stream.effectiveAudioCapability, WebStreamAudioCapability.unknown);
    });
  });
  test(
    'does not render external websites, local resources or torrent hashes as direct streams',
    () {
      final result = StremioWebStreamProvider.parseStreams(
        {
          'streams': [
            media,
            {'url': 'http://cdn.example/video.mp4'},
            {'url': 'https://127.0.0.1/private'},
            {'externalUrl': 'https://site.example/login'},
            {'infoHash': 'a' * 40},
            {'url': 'file:///private'},
            {'url': 'javascript:alert(1)'},
          ],
        },
        addon: addon,
        episode: episode,
      );
      expect(result, hasLength(1));
    },
  );
  test(
    'authentication notices are actionable, while a genuine empty response is no matches',
    () {
      expect(
        StremioWebStreamProvider.parseStreams(
          {'streams': []},
          addon: addon,
          episode: episode,
        ),
        isEmpty,
      );
      expect(
        () => StremioWebStreamProvider.parseStreams(
          {
            'streams': [
              {
                'name': 'Sign in',
                'externalUrl': 'https://addon.example/private-token',
              },
            ],
          },
          addon: addon,
          episode: episode,
        ),
        throwsA(
          isA<HttpAddonFailure>().having(
            (error) => error.reason,
            'reason',
            'empty_sources',
          ),
        ),
      );
    },
  );
  test(
    'duplicate media is removed but different required-header contexts remain available',
    () {
      final streams = StremioWebStreamProvider.parseStreams(
        {
          'streams': [
            media,
            media,
            {
              ...media,
              'behaviorHints': {
                'proxyHeaders': {
                  'request': {'Referer': 'https://other.example/'},
                },
              },
            },
          ],
        },
        addon: addon,
        episode: episode,
      );
      expect(streams, hasLength(2));
    },
  );
  test(
    'requests exact mapped Kitsu episode and retains personal query only on the add-on host',
    () async {
      final requests = <Uri>[];
      final provider = _provider(
        onAddon: (request) {
          requests.add(request.uri);
          return request.uri.path.endsWith('manifest.json')
              ? _manifest()
              : {
                  'streams': [media],
                };
        },
      );
      final streams = await provider.streams(episode);
      expect(streams, hasLength(1));
      expect(
        Uri.decodeFull(requests.last.path),
        contains('/stream/series/kitsu:44:3.json'),
      );
      expect(requests.last.queryParameters['auth'], 'private');
    },
  );
  for (final status in [401, 403, 429, 503]) {
    test('HTTP $status produces a fixed redacted recovery message', () async {
      final provider = _provider(onAddon: (_) => status);
      await expectLater(
        provider.checkConnection(),
        throwsA(
          isA<HttpAddonFailure>()
              .having((error) => error.reason, 'reason', 'http_$status')
              .having(
                (error) => error.message,
                'private URL',
                isNot(contains('private')),
              ),
        ),
      );
    });
  }
  test('configuration-required manifests cannot be saved as working', () async {
    final provider = _provider(
      onAddon: (_) => {
        ..._manifest(),
        'behaviorHints': {'configurationRequired': true},
      },
    );
    await expectLater(
      provider.checkConnection(),
      throwsA(isA<HttpAddonFailure>()),
    );
  });
  test('movie IDs use the movie resource and exact title/year', () async {
    Uri? streamUri;
    final provider = _provider(
      onAddon: (request) {
        if (request.uri.path.endsWith('manifest.json')) {
          return _manifest(types: ['movie'], prefix: 'tt');
        }
        streamUri = request.uri;
        return {
          'streams': [media],
        };
      },
      onMetadata: (_) => {
        'metas': [
          {'id': 'tt12345', 'name': 'Example Movie', 'releaseInfo': '2026'},
        ],
      },
    );
    await provider.streams(
      const EpisodeReference(
        anilistMediaId: 9,
        title: 'Example Movie',
        episode: 1,
        year: 2026,
        format: 'MOVIE',
      ),
    );
    expect(
      Uri.decodeFull(streamUri!.path),
      contains('/stream/movie/tt12345.json'),
    );
  });
  test(
    'an ambiguous split season is not replaced with a guessed IMDb episode',
    () async {
      var streamRequests = 0;
      final provider = _provider(
        onAddon: (request) {
          if (request.uri.path.endsWith('manifest.json')) {
            return _manifest(prefix: 'tt');
          }
          streamRequests++;
          return {
            'streams': [media],
          };
        },
      );
      await expectLater(
        provider.streams(episode),
        throwsA(
          isA<HttpAddonFailure>().having(
            (error) => error.reason,
            'reason',
            'episode_identity_mismatch',
          ),
        ),
      );
      expect(streamRequests, 0);
    },
  );
  test('cancellation stops the active add-on request', () async {
    final started = Completer<void>();
    final cancellation = WebProviderCancellation();
    final provider = StremioWebStreamProvider(
      addon,
      clientFactory: (token) {
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (request, handler) {
                started.complete();
                token.whenCancel.then(handler.reject);
              },
            ),
          );
        return StremioTorrentReleaseSource(
          manifestUrl: addon.manifestUrl,
          addonDio: dio,
          cancelToken: token,
          strictIdentity: true,
          targetValidator: (_) async {},
        );
      },
    );
    final future = provider.checkConnection(cancellation: cancellation);
    final assertion = expectLater(
      future,
      throwsA(isA<WebProviderSearchCancelled>()),
    );
    await started.future;
    cancellation.cancel();
    await assertion;
  });
  test(
    'full backups carry personal links but shareable presets cannot contain them',
    () {
      expect(isPortableSettingsKey(userHttpStreamAddonsStorageKey), true);
      expect(isConfigurationSettingsKey(userHttpStreamAddonsStorageKey), false);
      expect(
        decodeHttpStreamAddons(jsonEncode([addon.toJson()])).single.manifestUrl,
        addon.manifestUrl,
      );
    },
  );
  test(
    'controller verifies and stores add-ons without altering existing torrent settings',
    () async {
      final storage = const FlutterSecureStorage();
      await storage.write(
        key: 'user_torrent_source_manifest_urls',
        value: '["https://torrent.example/manifest.json"]',
      );
      var checked = 0;
      final controller = HttpStreamAddonsController(
        storage,
        check: (_) async => checked++,
        validateTarget: (_) async {},
      );
      addTearDown(controller.dispose);
      await controller.add(addon.manifestUrl);
      expect(checked, 1);
      expect(controller.state.addons.single.id, addon.id);
      await controller.setEnabled(controller.state.addons.single, false);
      expect(controller.state.addons.single.enabled, false);
      expect(
        await storage.read(key: 'user_torrent_source_manifest_urls'),
        '["https://torrent.example/manifest.json"]',
      );
      await controller.remove(controller.state.addons.single);
      expect(controller.state.addons, isEmpty);
    },
  );
  test(
    'a failed connection does not replace existing personal add-ons',
    () async {
      final storage = const FlutterSecureStorage();
      final saved = jsonEncode([addon.toJson()]);
      await storage.write(key: userHttpStreamAddonsStorageKey, value: saved);
      final controller = HttpStreamAddonsController(
        storage,
        check: (_) =>
            throw const HttpAddonFailure('Access blocked', reason: 'http_403'),
        validateTarget: (_) async {},
      );
      addTearDown(controller.dispose);
      await controller.add('https://second.example/personal/manifest.json');
      expect(controller.state.failed, true);
      expect(await storage.read(key: userHttpStreamAddonsStorageKey), saved);
      await controller.add(
        'https://second.example/personal/manifest.json',
        replace: addon,
      );
      expect(await storage.read(key: userHttpStreamAddonsStorageKey), saved);
    },
  );
  test(
    'replacing an add-on is verified, atomic and refreshes discovery identity',
    () async {
      final storage = const FlutterSecureStorage();
      await storage.write(
        key: userHttpStreamAddonsStorageKey,
        value: jsonEncode([addon.toJson()]),
      );
      final controller = HttpStreamAddonsController(
        storage,
        check: (_) async {},
        validateTarget: (_) async {},
      );
      addTearDown(controller.dispose);
      await controller.load();
      final generation = controller.snapshotGeneration;
      await controller.add(
        'https://new.example/replacement/manifest.json',
        replace: addon,
      );
      expect(controller.state.addons, hasLength(1));
      expect(controller.state.addons.single.uri.host, 'new.example');
      expect(controller.snapshotGeneration, isNot(generation));
    },
  );
  test('an unavailable APK runtime cannot hide HTTP results', () async {
    final provider = _provider(
      onAddon: (request) => request.uri.path.endsWith('manifest.json')
          ? _manifest()
          : {
              'streams': [media],
            },
    );
    final aggregator = WebStreamAggregator(
      _EmptyStore(),
      configuredProvidersLoader: () async => [provider],
      additionalProvidersLoader: () => throw StateError('Native unavailable'),
    );
    final result = await aggregator.search(episode);
    expect(result.streams, hasLength(1));
    expect(result.failures.single.providerId, 'aniyomi:loader');
  });
  test(
    'an unsupported authentication notice stays an error through the full search',
    () async {
      final provider = _provider(
        onAddon: (request) => request.uri.path.endsWith('manifest.json')
            ? _manifest()
            : {
                'streams': [
                  {
                    'name': 'Sign in required',
                    'externalUrl': 'https://addon.example/sign-in',
                  },
                ],
              },
      );
      await expectLater(
        provider.streams(episode),
        throwsA(
          isA<HttpAddonFailure>().having(
            (error) => error.reason,
            'reason',
            'empty_sources',
          ),
        ),
      );
    },
  );
  test(
    'IMDb episode mapping selects the unique requested-year season, not the first season',
    () async {
      Uri? target;
      final provider = _provider(
        onAddon: (request) {
          if (request.uri.path.endsWith('manifest.json')) {
            return _manifest(prefix: 'tt');
          }
          target = request.uri;
          return {
            'streams': [media],
          };
        },
        onMetadata: (request) => request.uri.path.contains('/catalog/')
            ? {
                'metas': [
                  {
                    'id': 'tt1234567',
                    'name': 'Example Show',
                    'releaseInfo': '2024–2026',
                  },
                ],
              }
            : {
                'meta': {
                  'videos': [
                    {
                      'id': 'tt1234567:1:3',
                      'season': 1,
                      'episode': 3,
                      'released': '2024-01-01',
                    },
                    {
                      'id': 'tt1234567:2:3',
                      'season': 2,
                      'episode': 3,
                      'released': '2026-01-01',
                    },
                  ],
                },
              },
      );
      await provider.streams(
        const EpisodeReference(
          anilistMediaId: 1,
          title: 'Example Show',
          episode: 3,
          year: 2026,
        ),
      );
      expect(Uri.decodeFull(target!.path), contains('tt1234567:2:3.json'));
    },
  );
}

Map<String, Object> _manifest({
  List<String> types = const ['series'],
  String prefix = 'kitsu',
}) => {
  'id': 'synthetic-addon',
  'name': 'Synthetic',
  'resources': ['stream'],
  'types': types,
  'idPrefixes': [prefix],
};
StremioWebStreamProvider _provider({
  required Object Function(RequestOptions) onAddon,
  Object Function(RequestOptions)? onMetadata,
}) => StremioWebStreamProvider(
  addon,
  clientFactory: (token) => StremioTorrentReleaseSource(
    manifestUrl: addon.manifestUrl,
    strictIdentity: true,
    cancelToken: token,
    targetValidator: (_) async {},
    addonDio: _dio(onAddon),
    kitsuDio: _dio(
      (_) => {
        'data': [
          {
            'relationships': {
              'item': {
                'data': {'id': '44', 'type': 'anime'},
              },
            },
          },
        ],
      },
    ),
    cinemetaDio: _dio(onMetadata ?? (_) => {'metas': []}),
  ),
);
Dio _dio(Object Function(RequestOptions) response) => Dio()
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) {
        final body = response(request);
        handler.resolve(
          Response(
            requestOptions: request,
            statusCode: body is int ? body : 200,
            data: body is int ? {} : body,
          ),
        );
      },
    ),
  );

class _EmptyStore extends AddonStore {
  _EmptyStore() : super(TetoTvDatabase.instance);
  @override
  Future<Map<String, ProviderHealth>> providerHealth() async => {};
  @override
  Future<List<InstalledStreamingAddon>> installedStreamingAddons() async => [];
}
