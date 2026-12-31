import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'long-running sessions reload episode metadata after its five-minute age',
    () async {
      var now = DateTime.utc(2026, 10, 18, 12);
      var requests = 0;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.ani.zip/'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests++;
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  data: {
                    'mappings': {'anilist_id': 1},
                    'episodes': {
                      for (var episode = 1; episode <= requests; episode++)
                        '$episode': {
                          'episode': '$episode',
                          'title': {'en': 'Episode $episode'},
                        },
                    },
                  },
                ),
              );
            },
          ),
        );
      final client = AniListCatalogClient(
        episodeMetadataDio: dio,
        now: () => now,
      );
      expect(await client.episodeMetadata(1), hasLength(1));
      now = now.add(const Duration(minutes: 4));
      expect(await client.episodeMetadata(1), hasLength(1));
      expect(requests, 1);
      now = now.add(const Duration(minutes: 1));
      expect(await client.episodeMetadata(1), hasLength(2));
      expect(requests, 2);
    },
  );

  test(
    'retains bounded explicit TVDB/absolute crosswalks and rejects non-integer values',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.ani.zip/'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'mappings': {'anilist_id': 185874},
                  'episodes': {
                    '6': {
                      'episode': '6',
                      'title': {'en': 'The End'},
                      'tvdbShowId': 74796,
                      'seasonNumber': 17,
                      'episodeNumber': 46,
                      'absoluteEpisodeNumber': 412,
                    },
                    '7': {
                      'episode': '7',
                      'tvdbShowId': -1,
                      'seasonNumber': 0,
                      'episodeNumber': 46.5,
                      'absoluteEpisodeNumber': '100001',
                    },
                    'S1': {
                      'episode': 'S1',
                      'tvdbShowId': 74796,
                      'seasonNumber': 0,
                      'episodeNumber': 46,
                      'absoluteEpisodeNumber': 412,
                    },
                  },
                },
              ),
            ),
          ),
        );
      final rows = await AniListCatalogClient(
        episodeMetadataDio: dio,
      ).episodeMetadata(185874);
      expect(rows[6]?.tvdbShowId, 74796);
      expect(rows[6]?.tvdbSeasonNumber, 17);
      expect(rows[6]?.tvdbEpisodeNumber, 46);
      expect(rows[6]?.absoluteEpisodeNumber, 412);
      expect(rows[7]?.tvdbShowId, isNull);
      expect(rows[7]?.tvdbSeasonNumber, isNull);
      expect(rows[7]?.tvdbEpisodeNumber, isNull);
      expect(rows[7]?.absoluteEpisodeNumber, isNull);
      expect(rows.containsKey(0), isFalse);
    },
  );
  test(
    'loads, validates, sanitizes, and caches AniZip episode metadata',
    () async {
      var requests = 0;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.ani.zip/'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests++;
              expect(options.uri.path, '/mappings');
              expect(options.queryParameters['anilist_id'], 21);
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'mappings': <String, dynamic>{'anilist_id': 21},
                    'episodes': <String, dynamic>{
                      '1': <String, dynamic>{
                        'episode': '1',
                        'title': <String, dynamic>{
                          'en': 'Romance Dawn',
                          'x-jat': 'Romance Dawn',
                        },
                        'image': 'https://images.example/one-piece-1.jpg',
                        'summary':
                            '<b>Luffy</b> begins his adventure.\nSource: Test',
                        'runtime': 25,
                      },
                      '2': <String, dynamic>{
                        'episode': '2',
                        'title': <String, dynamic>{'x-jat': 'Zoro Appears'},
                        'image': 'http://images.example/not-secure.jpg',
                        'length': 24,
                      },
                      '3': <String, dynamic>{
                        'episode': '99',
                        'title': <String, dynamic>{'en': 'Wrong mapping'},
                      },
                      'S1': <String, dynamic>{
                        'episode': 'S1',
                        'title': <String, dynamic>{'en': 'Special'},
                      },
                    },
                  },
                ),
              );
            },
          ),
        );
      final client = AniListCatalogClient(episodeMetadataDio: dio);

      final first = await client.episodeMetadata(21);
      final cached = await client.episodeMetadata(21);

      expect(requests, 1);
      expect(identical(first, cached), isTrue);
      expect(first.keys, <int>[1, 2]);
      expect(first[1]?.title, 'Romance Dawn');
      expect(first[1]?.thumbnailUrl, 'https://images.example/one-piece-1.jpg');
      expect(first[1]?.synopsis, 'Luffy begins his adventure. Source: Test');
      expect(first[1]?.durationMinutes, 25);
      expect(first[2]?.title, 'Zoro Appears');
      expect(first[2]?.thumbnailUrl, isNull);
      expect(first[2]?.durationMinutes, 24);
    },
  );

  test('rejects episode metadata for a different AniList identity', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.ani.zip/'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{
                'mappings': <String, dynamic>{'anilist_id': 999},
                'episodes': <String, dynamic>{
                  '1': <String, dynamic>{
                    'episode': '1',
                    'title': <String, dynamic>{'en': 'Wrong show'},
                  },
                },
              },
            ),
          ),
        ),
      );

    expect(
      await AniListCatalogClient(episodeMetadataDio: dio).episodeMetadata(21),
      isEmpty,
    );
  });
}
