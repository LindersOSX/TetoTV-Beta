import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/marketplace/application/source_pairing_controller.dart';
import 'package:anime_tv/features/marketplace/data/source_pairing_client.dart';
import 'package:anime_tv/features/marketplace/domain/source_pairing.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final version in [2, 3]) {
    test('negotiates typed repositories only with protocol $version', () async {
      final requests = <RequestOptions>[];
      final client = _client(version, requests);
      await client.ensureReady();
      final session = await client.createSession();
      expect(session.sourceTypes, version == 3 ? ['aniyomi_anime'] : isEmpty);
      expect(
        requests.last.data,
        version == 3
            ? {
                'source_types': ['aniyomi_anime'],
              }
            : isEmpty,
      );
      final result = await client.poll(session);
      expect(
        result.payload!.aniyomiAnimeRepositoryUrls,
        version == 3 ? ['https://catalog.example.com/index.json'] : isEmpty,
      );
      await client.acknowledge(
        session,
        SourceImportSummary(aniyomiRepositoriesAdded: version == 3 ? 1 : 0),
      );
      expect(
        (requests.last.data as Map).containsKey('aniyomi_repositories_saved'),
        version == 3,
      );
    });
  }
  test('does not accept unrequested Manga from a pairing response', () async {
    final requests = <RequestOptions>[];
    final client = _client(3, requests, unexpectedManga: true);
    await client.ensureReady();
    final session = await client.createSession();
    await expectLater(client.poll(session), throwsFormatException);
  });
  test(
    'imports anime and manga through the validated controller operation, not installation',
    () async {
      final added = <(String, AniyomiMediaKind)>[];
      final summary = await importPairedSourcesWithOperations(
        const SourcePairingPayload(
          aniyomiAnimeRepositoryUrls: [
            'https://catalog.example.com/anime.json',
          ],
          aniyomiMangaRepositoryUrls: [
            'https://catalog.example.com/manga.json',
          ],
        ),
        addRepository: (url, {refreshAfterAdd = true}) async => null,
        refreshRepositories: () async {},
        addManifest: (url) async => null,
        addAniyomiRepository: (url, kind) async => added.add((url, kind)),
      );
      expect(added.map((item) => item.$2), AniyomiMediaKind.values);
      expect(summary.aniyomiRepositoriesAdded, 2);
      expect(summary.totalAdded, 2);
      expect(summary.message, contains('2 Aniyomi repositories'));
      expect(summary.errors, isEmpty);
    },
  );
  test(
    'unsupported types are explicitly rejected rather than lost or acknowledged as saved',
    () async {
      final summary = await importPairedSourcesWithOperations(
        const SourcePairingPayload(
          aniyomiAnimeRepositoryUrls: [
            'https://catalog.example.com/anime.json',
          ],
        ),
        addRepository: (url, {refreshAfterAdd = true}) async => null,
        refreshRepositories: () async {},
        addManifest: (url) async => null,
      );
      expect(summary.totalAdded, 0);
      expect(summary.errors, hasLength(1));
    },
  );
  test(
    'repository failures do not claim success or block other source types',
    () async {
      final summary = await importPairedSourcesWithOperations(
        const SourcePairingPayload(
          aniyomiAnimeRepositoryUrls: [
            'https://catalog.example.com/anime.json',
          ],
          aniyomiMangaRepositoryUrls: [
            'https://catalog.example.com/manga.json',
          ],
        ),
        addRepository: (url, {refreshAfterAdd = true}) async => null,
        refreshRepositories: () async {},
        addManifest: (url) async => null,
        addAniyomiRepository: (url, kind) async {
          if (kind == AniyomiMediaKind.manga) {
            throw StateError('Manga disabled');
          }
        },
      );
      expect(summary.totalAdded, 1);
      expect(summary.errors, hasLength(1));
      expect(summary.errors.single, contains('manga'));
    },
  );
}

SourcePairingClient _client(
  int version,
  List<RequestOptions> requests, {
  bool unexpectedManga = false,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://pairing.example.com/'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        final data = options.path.endsWith('health')
            ? <String, Object?>{
                'status': 'ok',
                'source_pairing': true,
                'source_pairing_version': version,
              }
            : options.method == 'POST' && !options.path.endsWith('complete')
            ? <String, Object?>{
                'pairing_id': 'pairing_id_1234567890',
                'device_code': 'x' * 43,
                'user_code': 'ABCD-EFGH',
                'verification_uri': 'https://pairing.example.com/source-pair',
                'verification_uri_complete':
                    'https://pairing.example.com/source-pair?code=ABCD-EFGH',
                'expires_at': DateTime.now()
                    .add(const Duration(minutes: 10))
                    .toUtc()
                    .toIso8601String(),
                'interval': 3,
                if (version == 3) 'source_types': ['aniyomi_anime'],
              }
            : <String, Object?>{
                'status': 'submitted',
                'repository_urls': <String>[],
                'manifest_urls': version == 2
                    ? ['https://addon.example.com/manifest.json']
                    : <String>[],
                if (version == 3)
                  'aniyomi_anime_repository_urls': [
                    'https://catalog.example.com/index.json',
                  ],
                if (unexpectedManga)
                  'aniyomi_manga_repository_urls': [
                    'https://catalog.example.com/manga.json',
                  ],
              };
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data),
        );
      },
    ),
  );
  return SourcePairingClient(
    baseUrl: 'https://pairing.example.com',
    dio: dio,
    aniyomiAnimeEnabled: true,
  );
}
