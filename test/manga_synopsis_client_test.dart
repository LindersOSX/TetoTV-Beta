import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'explicit cover repair offers bounded manga candidates, not anime/novel/capability images',
    () async {
      const cover =
          'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/test.jpg';
      final requests = <RequestOptions>[];
      final client = _client([
        _row()..['coverImage'] = {'large': cover},
        _row(id: 2, name: 'Another edition')..['coverImage'] = {'large': cover},
        _row(id: 3, type: 'ANIME')..['coverImage'] = {'large': cover},
        _row(id: 4, format: 'NOVEL')..['coverImage'] = {'large': cover},
        _row(id: 5)..['coverImage'] = {'large': '$cover?private=token'},
      ], requests);
      addTearDown(client.close);
      final covers = await client.searchCovers('Steins;Gate');
      expect(covers.map((row) => row.id), [1, 2]);
      expect((requests.single.data as Map)['query'], contains('perPage: 12'));
    },
  );
  test(
    'literal titles outrank folded aliases without conflating cache keys',
    () async {
      const first =
          'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/original.jpg';
      const other =
          'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/comedy.jpg';
      final requests = <RequestOptions>[];
      final client = _client([
        _row(id: 2, name: 'Steins Gate!')..['coverImage'] = {'large': other},
        _row()..['coverImage'] = {'large': first},
      ], requests);
      addTearDown(client.close);
      expect(
        await client.lookupArtwork(_title('Steins;Gate')),
        Uri.parse(first),
      );
      expect(
        await client.lookupArtwork(_title('Steins Gate!')),
        Uri.parse(other),
      );
      expect(requests, hasLength(2));
    },
  );
  test('public covers share the exact-match lookup with descriptions', () async {
    const cover =
        'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/test.jpg';
    final requests = <RequestOptions>[];
    final row = _row()..['coverImage'] = {'extraLarge': cover};
    final client = _client([row], requests);
    addTearDown(client.close);
    expect(await client.lookupArtwork(_title('Steins;Gate')), Uri.parse(cover));
    expect(
      (await client.lookup(_title('Steins;Gate')))?.description,
      'A time travel story.',
    );
    expect(requests, hasLength(1));
    expect(
      (requests.single.data as Map)['query'],
      contains('coverImage { extraLarge large }'),
    );
  });
  test(
    'artwork rejects fuzzy, ambiguous, wrong-year, anime and novel matches',
    () async {
      const cover =
          'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/test.jpg';
      for (final rows in [
        [_row(name: 'Steins;Gate 0')],
        [_row(type: 'ANIME')],
        [_row(format: 'NOVEL')],
        [_row(year: 2020)],
        [_row(), _row(id: 2)],
      ]) {
        for (final row in rows) {
          row['coverImage'] = {'large': cover};
        }
        final client = _client(rows, []);
        expect(
          await client.lookupArtwork(_title('Steins;Gate', year: 2009)),
          isNull,
        );
        client.close();
      }
    },
  );
  test(
    'public recovery never accepts a credential/private/source image URL',
    () async {
      for (final url in [
        'http://s4.anilist.co/file/anilistcdn/media/manga/cover/a.jpg',
        'https://127.0.0.1/a.jpg',
        'https://source.example/a.jpg',
        'https://s4.anilist.co/file/anilistcdn/media/manga/cover/a.jpg?token=secret',
        'https://s4.anilist.co/file/anilistcdn/media/anime/cover/a.jpg',
      ]) {
        final client = _client([
          _row()..['coverImage'] = {'large': url},
        ], []);
        expect(await client.lookupArtwork(_title('Steins;Gate')), isNull);
        client.close();
      }
    },
  );
  test(
    'visible covers are queued, deduplicated and work without a synopsis',
    () async {
      final requests = <RequestOptions>[];
      final row = _row(description: '')
        ..['coverImage'] = {
          'large':
              'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/test.jpg',
        };
      final client = _client([row], requests);
      addTearDown(client.close);
      final results = await Future.wait([
        for (var i = 0; i < 12; i++)
          client.lookupArtwork(_title('Steins;Gate')),
      ]);
      expect(results.every((uri) => uri != null), isTrue);
      expect(requests, hasLength(1));
      expect(await client.lookup(_title('Steins;Gate')), isNull);
    },
  );
  test(
    'uses a fixed public endpoint and exact manga alias; caches result',
    () async {
      final requests = <RequestOptions>[];
      final client = _client([_row()], requests);
      addTearDown(client.close);
      final title = _title('Steins;Gate');
      expect((await client.lookup(title))?.description, 'A time travel story.');
      expect((await client.lookup(title))?.descriptionSource, 'AniList');
      expect(requests, hasLength(1));
      expect(requests.single.uri.toString(), 'https://graphql.anilist.co');
      expect(
        requests.single.headers.keys.map((v) => v.toLowerCase()),
        isNot(contains('authorization')),
      );
      expect(requests.single.followRedirects, isFalse);
      expect((requests.single.data as Map)['variables'], {
        'search': 'Steins;Gate',
      });
    },
  );
  test('never substitutes a fuzzy first result or an anime / novel', () async {
    for (final row in [
      _row(name: 'Steins;Gate 0'),
      _row(type: 'ANIME'),
      _row(format: 'NOVEL'),
      _row(year: 2020),
      _row(description: ''),
    ]) {
      final client = _client([row], []);
      expect(await client.lookup(_title('Steins;Gate', year: 2009)), isNull);
      client.close();
    }
  });
  test(
    'two exact IDs stay ambiguous even if only one has a description',
    () async {
      final client = _client([_row(), _row(id: 2, description: '')], []);
      addTearDown(client.close);
      expect(await client.lookup(_title('Steins;Gate')), isNull);
    },
  );
  test('synonyms and punctuation support an exact unambiguous match', () async {
    final row = _row(name: 'シュタインズゲート')..['synonyms'] = ['Steins Gate'];
    final client = _client([row], []);
    addTearDown(client.close);
    expect(await client.lookup(_title('Steins;Gate')), isNotNull);
  });
  test('short/overlong titles never issue requests', () async {
    final requests = <RequestOptions>[];
    final client = _client([], requests);
    addTearDown(client.close);
    expect(await client.lookup(_title('a')), isNull);
    expect(await client.lookup(_title('a' * 241)), isNull);
    expect(requests, isEmpty);
  });
}

MangaExtensionTitle _title(String name, {int? year}) => MangaExtensionTitle(
  providerId: 'source',
  providerName: 'Fixture',
  id: '1',
  title: name,
  language: 'en',
  year: year,
);
Map<String, Object?> _row({
  int id = 1,
  String name = 'Steins;Gate',
  String type = 'MANGA',
  String format = 'MANGA',
  int year = 2009,
  String description = 'A time travel story.',
}) => {
  'id': id,
  'title': {'romaji': name},
  'type': type,
  'format': format,
  'startDate': {'year': year},
  'description': description,
};
MangaSynopsisClient _client(
  List<Map<String, Object?>> rows,
  List<RequestOptions> requests,
) {
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'data': {
                  'Page': {'media': rows},
                },
              },
            ),
          );
        },
      ),
    );
  return MangaSynopsisClient(dio: dio);
}
