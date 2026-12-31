import 'package:anime_tv/features/manga/data/manga_image_safety.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/marketplace/data/public_https_dio.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Atsumaru Steins Gate chapter pages pass the reader network boundary',
    () async {
      final metadata = createPinnedPublicHttpsDio(
        BaseOptions(
          baseUrl: 'https://atsu.moe',
          headers: {
            'Referer': 'https://atsu.moe/',
            'User-Agent': 'Mozilla/5.0',
            'Accept': 'application/json',
          },
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          followRedirects: false,
        ),
      );
      final images = MangaPageFetchClient();
      addTearDown(() => metadata.close(force: true));
      addTearDown(images.close);
      final chapters = await metadata.get<Map<String, dynamic>>(
        '/api/manga/allChapters',
        queryParameters: {'mangaId': 'TUmcV'},
      );
      final entries = (chapters.data!['chapters'] as List)
          .cast<Map<String, dynamic>>();
      expect(entries, isNotEmpty);
      for (final number in [0, 1, 14]) {
        final chapter = entries.firstWhere((item) => item['number'] == number);
        final response = await metadata.get<Map<String, dynamic>>(
          '/api/read/chapter',
          queryParameters: {'mangaId': 'TUmcV', 'chapterId': chapter['id']},
        );
        final pages = response.data!['readChapter']['pages'] as List;
        expect(pages, isNotEmpty);
        // Match the community provider's public page URL/header contract.
        // Do not persist page URLs or image bytes in the test output.
        final image = pages.first['image'] as String;
        final bytes = await images.fetch(
          MangaRemotePageResource(
            uri: Uri.parse(
              image.startsWith('http') ? image : 'https://cdn.atsu.moe$image',
            ),
            headers: {
              'Referer': 'https://atsu.moe/read/TUmcV/${chapter['id']}',
            },
          ),
        );
        final info = inspectMangaImage(bytes);
        expect(info.width, greaterThan(100));
        expect(info.height, greaterThan(100));
      }
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_MANGA_SOURCE_PAGES'),
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
