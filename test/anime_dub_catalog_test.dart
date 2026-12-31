import 'dart:convert';

import 'package:anime_tv/features/catalog/data/anime_dub_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _payload(DateTime now) => {
  'fetchedAt': now.millisecondsSinceEpoch,
  'normal': {
    'language': 'English',
    'dubbed': [1, 2, 6],
  },
  'counts': {
    '1': 5,
    '2': 1,
    '3': 1,
    '6': 3,
    'partial': [6],
    '_new': 'ignored',
  },
};

void main() {
  test(
    'Japanese production fills missing cast evidence without guessing other countries',
    () {
      final catalog = AnimeDubCatalog(dubbedIds: {1}, uncertainIds: {3});
      AnimeAudioAvailability? audio(int id, String? country) =>
          catalog.availability(
            malId: id,
            hasJapaneseVoiceCast: false,
            countryOfOrigin: country,
          );
      expect(audio(1, 'JP'), AnimeAudioAvailability.subAndDub);
      expect(audio(2, ' jp '), AnimeAudioAvailability.sub);
      expect(audio(3, 'JP'), isNull);
      expect(audio(2, 'CN'), isNull);
      expect(audio(2, null), isNull);
    },
  );
  test(
    'classifies versions by canonical MAL ID, not preferences or filenames',
    () {
      final catalog = AnimeDubCatalogClient.decode(_payload(DateTime(2026)))!;
      AnimeAudioAvailability? audio(int? id, bool japanese) =>
          catalog.availability(malId: id, hasJapaneseVoiceCast: japanese);
      expect(audio(1, true), AnimeAudioAvailability.subAndDub);
      expect(audio(1, false), AnimeAudioAvailability.dub);
      expect(audio(20, true), AnimeAudioAvailability.sub);
      expect(audio(20, false), isNull);
      expect(audio(null, true), isNull);
      expect(audio(-1, true), isNull);
      // Curated single-source entries remain in the normal tier; unconfirmed
      // and partially dubbed entries cannot be relabelled as sub-only.
      expect(audio(2, true), AnimeAudioAvailability.subAndDub);
      expect(audio(3, true), isNull);
      expect(audio(6, true), isNull);
    },
  );

  test('rejects empty, wrong-language, malformed, and oversized datasets', () {
    final good = _payload(DateTime(2026));
    for (final normal in [
      null,
      [],
      {
        'language': 'French',
        'dubbed': [1],
      },
      {'language': 'English', 'dubbed': []},
      {
        'language': 'English',
        'dubbed': ['1'],
      },
      {
        'language': 'English',
        'dubbed': [-1],
      },
      {'language': 'English', 'dubbed': List.filled(20001, 1)},
    ]) {
      expect(AnimeDubCatalogClient.decode({...good, 'normal': normal}), isNull);
    }
    for (final counts in [
      null,
      [],
      {'1': '5'},
      {'1': -2},
      {
        '1': 5,
        'partial': ['1'],
      },
    ]) {
      expect(AnimeDubCatalogClient.decode({...good, 'counts': counts}), isNull);
    }
    expect(AnimeDubCatalogClient.decode(null), isNull);
  });

  test('all thumbnail lookups share two safe daily metadata requests', () async {
    var now = DateTime(2026, 10, 6);
    var requests = 0;
    Map<String, dynamic>? saved;
    final dio =
        Dio(
            BaseOptions(
              baseUrl:
                  'https://raw.githubusercontent.com/Joelis57/MyDubList/main/',
            ),
          )
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requests++;
                expect(options.queryParameters, isEmpty);
                expect(options.data, isNull);
                expect(options.headers.containsKey('Authorization'), isFalse);
                expect(options.followRedirects, isFalse);
                final key = options.path.contains('/normal/')
                    ? 'normal'
                    : 'counts';
                handler.resolve(
                  Response(
                    requestOptions: options,
                    data: jsonEncode(_payload(now)[key]),
                  ),
                );
              },
            ),
          );
    final client = AnimeDubCatalogClient(
      dio: dio,
      clock: () => now,
      readCache: (_) async => saved,
      writeCache: (value) async {
        saved = value;
      },
    );
    final results = await Future.wait(List.generate(50, (_) => client.load()));
    expect(requests, 2);
    expect(results.every((result) => identical(result, results.first)), isTrue);
    await client.load();
    expect(requests, 2);
    now = now.add(const Duration(hours: 25));
    await client.load();
    expect(requests, 4);
    expect(saved?['fetchedAt'], now.millisecondsSinceEpoch);
    client.dispose();
  });

  test(
    'outages use bounded disk cache then back off without guessing Sub',
    () async {
      var now = DateTime(2026, 10, 6);
      final saved = _payload(now.subtract(const Duration(days: 2)));
      var requests = 0;
      final reads = <bool>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests++;
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.connectionError,
                ),
              );
            },
          ),
        );
      final client = AnimeDubCatalogClient(
        dio: dio,
        clock: () => now,
        readCache: (stale) async {
          reads.add(stale);
          return saved;
        },
        writeCache: (_) async =>
            fail('Outages must not overwrite cached metadata'),
      );
      expect(await client.load(), isNotNull);
      expect(reads, [false, true]);
      expect(requests, 2);
      await client.load();
      expect(requests, 2);
      now = now.add(const Duration(days: 6));
      expect(await client.load(), isNull);
      expect(requests, 4);
      expect(await client.load(), isNull);
      expect(requests, 4);
      client.dispose();
    },
  );

  test(
    'fresh cached tags work offline and malformed replacements retain them',
    () async {
      final now = DateTime(2026, 10, 6);
      final saved = _payload(now.subtract(const Duration(hours: 2)));
      var requests = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests++;
              handler.resolve(Response(requestOptions: options, data: '{}'));
            },
          ),
        );
      final fresh = AnimeDubCatalogClient(
        dio: dio,
        clock: () => now,
        readCache: (_) async => saved,
        writeCache: (_) async => fail('Fresh cache write'),
      );
      expect(await fresh.load(), isNotNull);
      expect(requests, 0);
      final expired = AnimeDubCatalogClient(
        dio: dio,
        clock: () => now.add(const Duration(days: 2)),
        readCache: (_) async => saved,
        writeCache: (_) async => fail('Malformed cache write'),
      );
      expect(await expired.load(), isNotNull);
      expect(requests, 2);
      fresh.dispose();
    },
  );
}
