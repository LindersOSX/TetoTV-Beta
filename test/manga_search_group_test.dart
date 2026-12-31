import 'package:anime_tv/features/manga/domain/manga_search_group.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

MangaExtensionTitle title(
  String source,
  String name, {
  String language = 'en',
  int? year,
  String id = '1',
}) => MangaExtensionTitle(
  providerId: source,
  providerName: source,
  id: id,
  title: name,
  language: language,
  year: year,
);

void main() {
  test(
    'groups literal titles across sources, preserves each source capability',
    () {
      final first = title('a', 'Steins;Gate');
      final second = title('b', ' steins;gate  ');
      final groups = groupMangaSearchResults([first, second]);
      expect(groups, hasLength(1));
      expect(groups.single.titles, [first, second]);
    },
  );
  test(
    'does not fold different editions, punctuation, translations or years',
    () {
      expect(
        groupMangaSearchResults([
          title('a', 'Steins;Gate'),
          title('b', 'Steins Gate!'),
          title('c', 'Steins;Gate 0'),
          title('d', 'Steins;Gate (Omnibus)'),
          title('e', 'Steins;Gate', language: 'es'),
          title('f', 'Steins;Gate', year: 2011),
          title('g', 'Steins;Gate', year: 2020),
        ]),
        hasLength(7),
      );
    },
  );
  test('same-source duplicates and unknown translations stay separate', () {
    expect(
      groupMangaSearchResults([
        title('a', 'Book', id: 'first'),
        title('a', 'Book', id: 'second'),
        title('b', 'Book', language: 'unknown'),
        title('c', 'Book', language: 'unknown'),
      ]),
      hasLength(4),
    );
  });
  test('source status distinguishes blocking from generic unavailability', () {
    expect(
      mangaSearchFailureStatus(
        const AniyomiFailure(
          'extension_execution_failed',
          cause: 'http_access_denied',
        ),
      ),
      MangaSearchSourceStatus.accessBlocked,
    );
    expect(
      mangaSearchFailureStatus(StateError('runtime unavailable')),
      MangaSearchSourceStatus.unavailable,
    );
    expect(
      mangaSearchFailureStatus(
        DioException(
          requestOptions: RequestOptions(),
          response: Response(requestOptions: RequestOptions(), statusCode: 403),
        ),
      ),
      MangaSearchSourceStatus.accessBlocked,
    );
    expect(
      mangaSearchFailureStatus(
        DioException(
          requestOptions: RequestOptions(),
          response: Response(requestOptions: RequestOptions(), statusCode: 404),
        ),
      ),
      MangaSearchSourceStatus.unavailable,
    );
  });
}
