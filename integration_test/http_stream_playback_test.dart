import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/web_playback_proxy.dart';
import 'package:anime_tv/features/marketplace/data/web_stream_validator.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/data/stremio_torrent_release_source.dart';
import 'package:anime_tv/features/streaming/data/stremio_web_stream_provider.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

// Protocol responses and upstream media are injected; the proxy's loopback
// server and Windows MPV engine are real. No live account, source or DNS access.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const hlsFixtureRoot = String.fromEnvironment('HTTP_HLS_FIXTURE_ROOT');

  for (final hls in [false, true]) {
    testWidgets(
      'HTTP ${hls ? 'HLS' : 'video'} add-on reaches native MPV through the safe proxy',
      (tester) async {
        expect(Platform.isWindows, isTrue);
        MediaKit.ensureInitialized();
        const addon = HttpStreamAddon(
          manifestUrl: 'https://addon.example/personal-fixture/manifest.json',
        );
        const episode = EpisodeReference(
          anilistMediaId: 1,
          malMediaId: 2,
          title: 'Synthetic Show Part 2',
          episode: 3,
          year: 2026,
        );
        final requests = <Uri>[];
        final mediaPath = hls ? 'master.m3u8' : 'video.mp4';
        final provider = StremioWebStreamProvider(
          addon,
          preferredSubtitleLanguage: 'spa',
          clientFactory: (token) => StremioTorrentReleaseSource(
            manifestUrl: addon.manifestUrl,
            cancelToken: token,
            strictIdentity: true,
            targetValidator: (_) async {},
            addonDio: _fixtureDio((request) {
              requests.add(request.uri);
              if (request.uri.path.endsWith('manifest.json')) {
                return {
                  'id': 'synthetic-addon',
                  'resources': ['stream'],
                  'types': ['series'],
                  'idPrefixes': ['kitsu'],
                };
              }
              return {
                'streams': [
                  {
                    'name': '720p',
                    'url': 'https://media.example/$mediaPath',
                    if (hls) 'audioLanguages': ['en-US'],
                    'behaviorHints': {
                      'proxyHeaders': {
                        'request': {
                          'Authorization': 'Bearer synthetic-media-only',
                          'Referer': 'https://addon.example/',
                          'Host': 'must-not-forward.example',
                        },
                      },
                    },
                    'subtitles': [
                      {
                        'url': 'https://captions.example/spanish.vtt',
                        'lang': 'spa',
                      },
                    ],
                  },
                ],
              };
            }),
            kitsuDio: _fixtureDio(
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
            cinemetaDio: _fixtureDio(
              (_) => throw StateError('Unexpected metadata'),
            ),
          ),
        );
        final aggregator = WebStreamAggregator(
          _EmptyStore(),
          configuredProvidersLoader: () async => [provider],
        );
        final result = await aggregator.search(episode);
        expect(result.failures, isEmpty);
        final stream = result.streams.single;
        expect(Uri.decodeFull(requests.last.path), endsWith('kitsu:44:3.json'));
        expect(
          stream.audioCapability,
          hls ? WebStreamAudioCapability.dub : WebStreamAudioCapability.unknown,
        );
        expect(stream.audioLanguages, hls ? ['eng'] : isEmpty);
        expect(stream.subtitleLanguage, 'spa');

        final asset = await rootBundle.load('assets/videos/mpv_smoke.mp4');
        final video = asset.buffer.asUint8List(
          asset.offsetInBytes,
          asset.lengthInBytes,
        );
        final upstreamRequests = <WebProxyUpstreamRequest>[];
        final stages = <String>[];
        final proxy = WebPlaybackProxy(
          diagnosticRecorder:
              ({required stage, required status, required reasonCode}) async {
                stages.add('$stage/$status/$reasonCode');
              },
          upstream: PinnedPublicWebProxyUpstream(
            targetValidator: (uri) async {
              // Native HTTP callbacks run while tester.pump is guarded. Keep test
              // matchers out of those callbacks; assert recorded requests below.
              if (!{'media.example', 'captions.example'}.contains(uri.host)) {
                throw StateError('Unexpected synthetic upstream target');
              }
            },
            hopFetcher: (request) async {
              upstreamRequests.add(request);
              final subtitle = request.uri.host == 'captions.example';
              final manifest = request.uri.path.endsWith('.m3u8');
              if (hls &&
                  !subtitle &&
                  !RegExp(
                    r'^/(?:master\.m3u8|seg-\d+\.ts)$',
                  ).hasMatch(request.uri.path)) {
                throw StateError('Unexpected HLS fixture resource');
              }
              final bytes = subtitle
                  ? utf8.encode(
                      'WEBVTT\n\n00:00.000 --> 00:30.000\nPrueba de subtítulos\n',
                    )
                  : hls
                  ? await File(
                      '$hlsFixtureRoot${request.uri.path}',
                    ).readAsBytes()
                  : video;
              var first = 0, last = bytes.length - 1;
              final range = request.range == null
                  ? null
                  : RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(request.range!);
              if (range != null) {
                first = int.parse(range[1]!);
                last = range[2]!.isEmpty
                    ? last
                    : int.parse(range[2]!).clamp(first, last);
              }
              if (first >= bytes.length) {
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
              final body = bytes.sublist(first, last + 1);
              return WebProxyUpstreamResponse(
                statusCode: range == null ? 200 : 206,
                uri: request.uri,
                requestHeaders: request.headers,
                headers: {
                  'content-type': [
                    subtitle
                        ? 'text/vtt'
                        : manifest
                        ? 'application/vnd.apple.mpegurl'
                        : hls
                        ? 'video/mp2t'
                        : 'video/mp4',
                  ],
                  'content-length': ['${body.length}'],
                  'accept-ranges': ['bytes'],
                  if (range != null)
                    'content-range': ['bytes $first-$last/${bytes.length}'],
                },
                body: Stream.value(body),
              );
            },
          ),
        );
        final player = Player(
          configuration: const PlayerConfiguration(libass: true),
        );
        final controller = VideoController(player);
        final errors = <String>[];
        final subscription = player.stream.error.listen(errors.add);
        ValidatedWebStream? validated;
        try {
          validated = await WebStreamValidator(proxy: proxy).validate(
            stream.uri,
            stream.headers,
            subtitleUri: stream.subtitleUri,
          );
          expect(validated.headers, isEmpty);
          expect(validated.uri.host, '127.0.0.1');
          expect(validated.uri.toString(), isNot(contains('personal-fixture')));
          expect(validated.subtitleRejected, isFalse);
          final client = HttpClient();
          try {
            final request = await client.getUrl(validated.uri);
            final response = await request.close();
            expect(response.statusCode, 200);
            final received = await response.fold<List<int>>(
              [],
              (all, bytes) => all..addAll(bytes),
            );
            if (hls) {
              expect(utf8.decode(received), startsWith('#EXTM3U'));
              expect(
                utf8.decode(received),
                isNot(contains('https://media.example')),
              );
            } else {
              expect(received, video);
            }
          } finally {
            client.close(force: true);
          }
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Video(controller: controller, controls: NoVideoControls),
              ),
            ),
          );
          Future<void> waitFor(bool Function() condition) async {
            final clock = Stopwatch()..start();
            while (!condition() &&
                clock.elapsed < const Duration(seconds: 20)) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(
              condition(),
              isTrue,
              reason: 'Native playback did not reach expected state: $errors',
            );
          }

          await player.open(Media(validated.uri.toString()));
          await waitFor(
            () =>
                (player.state.width ?? 0) > 0 &&
                player.state.position.inMilliseconds > 100,
          );
          await player.pause();
          expect(player.state.playing, isFalse);
          await player.setSubtitleTrack(
            SubtitleTrack.uri(
              validated.subtitleUri.toString(),
              language: 'spa',
              title: 'Español',
            ),
          );
          await waitFor(() => player.state.track.subtitle.language == 'spa');
          final audio = player.state.tracks.audio.where(
            (track) => track.id != 'auto' && track.id != 'no',
          );
          expect(audio, isNotEmpty);
          await player.setAudioTrack(audio.first);
          await player.seek(const Duration(milliseconds: 600));
          await player.play();
          await waitFor(
            () =>
                player.state.playing &&
                player.state.position.inMilliseconds >= 600,
          );
          expect(errors, isEmpty);
          expect(
            stages,
            contains('prepare/ready/${hls ? 'hls' : 'progressive'}'),
          );
          expect(stages.where((stage) => stage.contains('/failed/')), isEmpty);
          for (final request in upstreamRequests) {
            expect(
              request.headers.keys.map((key) => key.toLowerCase()),
              isNot(contains('host')),
            );
            if (request.uri.host == 'media.example') {
              expect(
                request.headers['Authorization'],
                'Bearer synthetic-media-only',
              );
            } else {
              expect(request.headers, isNot(contains('Authorization')));
            }
          }
        } finally {
          await player.pause();
          await tester.pumpWidget(const SizedBox.shrink());
          await subscription.cancel();
          await player.dispose();
          await validated?.session?.close();
          await proxy.close();
        }
        expect(proxy.activeSessionCount, 0);
      },
      skip: hls && hlsFixtureRoot.isEmpty,
    );
  }
}

Dio _fixtureDio(Object Function(RequestOptions) response) =>
    Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: response(request),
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
