import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final studio in [true, false]) {
    test(
      '${studio ? 'studio' : 'staff'} collection omits nested voice-cast metadata',
      () async {
        late String submittedQuery;
        final client = AniListCatalogClient(
          dio: _dio((query, _) {
            submittedQuery = query;
            return studio
                ? {
                    'Studio': {
                      'media': _connection([_anime(9253)]),
                    },
                  }
                : {
                    'Staff': {
                      'staffMedia': _connection([_anime(9253)]),
                      'characterMedia': _connection([_anime(9253)]),
                    },
                  };
          }),
        );
        final result = studio
            ? await client.studioAnimePage(314)
            : await client.staffAnimePage(104572);
        expect(result.items.map((anime) => anime.id), [9253]);
        // AniList returns HTTP 500 for this optional nested resolver inside
        // Studio/Staff media connections. Ordinary detail queries retain it.
        expect(submittedQuery, isNot(contains('originalVoiceCast')));
        expect(submittedQuery, isNot(contains('voiceActors(')));
        expect(submittedQuery, isNot(contains('characters(')));
        expect(submittedQuery, contains('coverImage { extraLarge }'));
        expect(submittedQuery, contains('countryOfOrigin'));
      },
    );
  }

  test(
    'voice and production credits merge without manga, adult or duplicate IDs',
    () async {
      final client = AniListCatalogClient(
        dio: _dio((query, variables) {
          expect(query, contains('characterMedia(page: \$page'));
          expect(query, contains('staffMedia(page: \$page'));
          expect(query, contains('type: ANIME'));
          expect(variables, {'id': 81, 'page': 2});
          return {
            'Staff': {
              'characterMedia': _connection([
                _anime(1),
                _anime(1),
                _anime(2, type: 'MANGA'),
                _anime(3, adult: true),
              ], more: true),
              'staffMedia': _connection([_anime(1), _anime(4)]),
            },
          };
        }),
      );
      final result = await client.staffAnimePage(81, page: 2);
      expect(result.items.map((anime) => anime.id), [1, 4]);
      expect(result.hasNextPage, isTrue);
    },
  );

  test('voice actors with no production credits still have shows', () async {
    final client = AniListCatalogClient(
      dio: _dio(
        (_, _) => {
          'Staff': {
            'staffMedia': _connection([]),
            'characterMedia': _connection([_anime(5)]),
          },
        },
      ),
    );
    expect((await client.staffAnime(81)).map((anime) => anime.id), [5]);
  });

  test(
    'staff pagination continues while either credits connection has another page',
    () async {
      final client = AniListCatalogClient(
        dio: _dio(
          (_, _) => {
            'Staff': {
              'staffMedia': _connection([], more: true),
              'characterMedia': _connection([]),
            },
          },
        ),
      );
      expect((await client.staffAnimePage(81)).hasNextPage, isTrue);
    },
  );

  test(
    'studio pages use main animation credits and exclude non-anime',
    () async {
      final client = AniListCatalogClient(
        dio: _dio((query, variables) {
          expect(query, contains('isMain: true'));
          expect(query, contains('pageInfo { hasNextPage }'));
          expect(variables, {'id': 71, 'page': 3});
          return {
            'Studio': {
              'media': _connection([
                _anime(1),
                _anime(1),
                _anime(2, type: 'MANGA'),
                _anime(3, adult: true),
              ], more: true),
            },
          };
        }),
      );
      final result = await client.studioAnimePage(71, page: 3);
      expect(result.items.map((anime) => anime.id), [1]);
      expect(result.hasNextPage, isTrue);
    },
  );

  test('absent studio or staff returns a real empty collection', () async {
    final client = AniListCatalogClient(dio: _dio((_, _) => {}));
    expect((await client.studioAnimePage(71)).items, isEmpty);
    expect((await client.staffAnimePage(81)).hasNextPage, isFalse);
  });

  test(
    'character profile keeps public ID and a birthday without a year',
    () async {
      final client = AniListCatalogClient(
        dio: _dio((query, variables) {
          expect(query, contains('query CharacterDetails'));
          expect(query, contains('description(asHtml: false)'));
          expect(variables, {'id': 7});
          return {'Character': _character()};
        }),
      );
      final profile = await client.characterDetails(7);
      expect(profile.id, 7);
      expect(profile.name, 'Test Character');
      expect(profile.nativeName, 'キャラクター');
      expect(profile.age, '27');
      expect(profile.gender, 'Male');
      expect(profile.bloodType, 'B');
      expect(profile.birthMonth, 6);
      expect(profile.birthDay, 26);
      expect(profile.hasSpoilers, isTrue);
      expect(profile.biography(), 'Public biography.');
      expect(profile.biography(showSpoilers: true), contains('Hidden ending.'));
    },
  );

  for (final payload in [
    null,
    <String, dynamic>{..._character(), 'id': 8},
  ]) {
    test(
      'missing or wrong character identity never displays another profile: $payload',
      () async {
        final client = AniListCatalogClient(
          dio: _dio((_, _) => {'Character': payload}),
        );
        await expectLater(
          client.characterDetails(7),
          throwsA(isA<AniListCatalogException>()),
        );
      },
    );
  }

  test('missing character optional fields remain absent', () async {
    final client = AniListCatalogClient(
      dio: _dio(
        (_, _) => {
          'Character': {
            'id': 7,
            'name': {'full': 'Test Character'},
            'age': '  ',
          },
        },
      ),
    );
    final profile = await client.characterDetails(7);
    expect(profile.age, isNull);
    expect(profile.birthDay, isNull);
    expect(profile.imageUrl, isNull);
    expect(profile.biography(), isEmpty);
  });

  test('invalid fictional birthday is omitted instead of normalized', () async {
    final client = AniListCatalogClient(
      dio: _dio(
        (_, _) => {
          'Character': {
            ..._character(),
            'dateOfBirth': {'month': 2, 'day': 30},
          },
        },
      ),
    );
    final profile = await client.characterDetails(7);
    expect(profile.birthMonth, isNull);
    expect(profile.birthDay, isNull);
  });

  test('invalid identities and page numbers never make a request', () async {
    var calls = 0;
    final client = AniListCatalogClient(
      dio: _dio((_, _) {
        calls++;
        return {};
      }),
    );
    await expectLater(client.characterDetails(0), throwsArgumentError);
    await expectLater(client.staffAnimePage(-1), throwsArgumentError);
    await expectLater(client.studioAnimePage(1, page: 0), throwsArgumentError);
    expect(calls, 0);
  });

  test(
    'later page outage stays an error, never substitutes unrelated fallback titles',
    () async {
      final client = AniListCatalogClient(
        dio: _dio(
          (_, _) => {
            'errors': [
              {'message': 'Too Many Requests.', 'status': 429},
            ],
          },
          graphQlError: true,
        ),
      );
      await expectLater(
        client.staffAnimePage(81, page: 2),
        throwsA(isA<AniListCatalogException>()),
      );
    },
  );

  test('spoilers, including incomplete blocks, are hidden by default', () {
    expect(
      plainCharacterBiography('Before ~!hidden!~ after ~!unfinished'),
      'Before  after',
    );
    expect(plainCharacterBiography('~!one!~ visible ~!two!~'), 'visible');
    expect(plainCharacterBiography('~!one!~', showSpoilers: true), 'one');
  });

  test('biographies render markup and links as inert readable text', () {
    expect(
      plainCharacterBiography(
        '__Height:__ 185 cm<br>[Friend](https://example.com) &amp; crew',
      ),
      'Height: 185 cm\nFriend & crew',
    );
  });
}

Dio _dio(
  Map<String, dynamic> Function(String, Map<String, dynamic>) response, {
  bool graphQlError = false,
}) => Dio(BaseOptions(baseUrl: 'https://graphql.anilist.co'))
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final body = options.data as Map<String, dynamic>;
        final result = response(
          body['query'] as String,
          body['variables'] as Map<String, dynamic>,
        );
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: graphQlError ? result : {'data': result},
          ),
        );
      },
    ),
  );

Map<String, dynamic> _connection(
  List<Map<String, dynamic>> nodes, {
  bool more = false,
}) => {
  'nodes': nodes,
  'pageInfo': {'hasNextPage': more},
};

Map<String, dynamic> _anime(
  int id, {
  String type = 'ANIME',
  bool adult = false,
}) => {
  'id': id,
  'type': type,
  'title': {'english': 'Anime $id'},
  'isAdult': adult,
};

Map<String, dynamic> _character() => {
  'id': 7,
  'name': {'full': 'Test Character', 'native': 'キャラクター'},
  'image': {'large': 'https://s4.anilist.co/character.png'},
  'description': 'Public biography.\n~!Hidden ending.!~',
  'age': '27',
  'gender': 'Male',
  'bloodType': 'B',
  'dateOfBirth': {'month': 6, 'day': 26},
};
