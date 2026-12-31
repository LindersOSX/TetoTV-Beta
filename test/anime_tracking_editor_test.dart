import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/tracking/application/anime_tracking_editor_service.dart';
import 'package:anime_tv/features/tracking/data/anilist_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/kitsu_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/myanimelist_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/simkl_api_client.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final provider in TrackingProvider.values) {
    test(
      '${provider.displayName} editor reads the active user avatar without writes',
      () async {
        final repo = EditorTestRepository();
        var reads = 0;
        final profile = TrackingAccountProfile(
          provider: provider,
          username: 'CurrentUser',
          avatarUrl: 'https://example.com/${provider.slug}.png',
        );
        final service = AnimeTrackingEditorService(
          tokens: EditorTestTokens(providers: TrackingProvider.values.toSet()),
          factory: (_, _) => repo,
          loadProfile: (requestedProvider, token) async {
            expect(requestedProvider, provider);
            expect(token, 'token-${provider.slug}');
            reads++;
            return profile;
          },
        );
        final session = await service.open(
          provider,
          const TrackingMediaIds(
            anilistId: 101,
            malId: 202,
            kitsuId: 303,
            simklId: 404,
          ),
        );
        expect(session.username, 'CurrentUser');
        expect(session.accountProfile, same(profile));
        expect(reads, 1);
        expect(repo.writes, isEmpty);
      },
    );
  }

  test(
    'avatar lookup failure preserves score editing and the verified username',
    () async {
      final repo = EditorTestRepository();
      final service = AnimeTrackingEditorService(
        tokens: EditorTestTokens(),
        factory: (_, _) => repo,
        loadProfile: (_, _) async => throw StateError('Offline'),
      );
      final session = await service.open(
        TrackingProvider.anilist,
        const TrackingMediaIds(anilistId: 101),
      );
      expect(session.username, 'AniListUser');
      expect(session.accountProfile, isNull);
      expect(session.state.score, 7);
      expect(repo.writes, isEmpty);
      await session.setScore(8);
      expect(repo.writes, ['score:8.0']);
    },
  );

  test('a profile from a different service is never displayed', () async {
    final service = AnimeTrackingEditorService(
      tokens: EditorTestTokens(),
      factory: (_, _) => EditorTestRepository(),
      loadProfile: (_, _) async => const TrackingAccountProfile(
        provider: TrackingProvider.myAnimeList,
        username: 'WrongUser',
        avatarUrl: 'https://example.com/wrong.png',
      ),
    );
    final session = await service.open(
      TrackingProvider.anilist,
      const TrackingMediaIds(anilistId: 101),
    );
    expect(session.accountProfile, isNull);
    expect(session.username, 'AniListUser');
  });

  test(
    'switching accounts during an avatar lookup rejects the stale session',
    () async {
      final tokens = EditorTestTokens();
      final repo = EditorTestRepository();
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => repo,
        loadProfile: (_, _) async {
          tokens.profile = 'different-profile';
          return const TrackingAccountProfile(
            provider: TrackingProvider.anilist,
            username: 'OldUser',
            avatarUrl: 'https://example.com/old.png',
          );
        },
      );
      await expectLater(
        service.open(
          TrackingProvider.anilist,
          const TrackingMediaIds(anilistId: 101),
        ),
        throwsStateError,
      );
      expect(repo.writes, isEmpty);
    },
  );

  for (final format in [
    'POINT_100',
    'POINT_10_DECIMAL',
    'POINT_10',
    'POINT_5',
    'POINT_3',
  ]) {
    test('AniList $format accepts only native scale values', () {
      final scale = AnimeScoreScale.anilist(format);
      scale.validate(scale.minimum);
      scale.validate(scale.maximum);
      scale.validate(null);
      expect(
        () => scale.validate(scale.maximum + scale.step),
        throwsArgumentError,
      );
      expect(
        () => scale.validate(scale.minimum - scale.step),
        throwsArgumentError,
      );
      expect(() => scale.validate(double.nan), throwsArgumentError);
      expect(scale.adjacent(scale.maximum, 1), scale.maximum);
      expect(scale.adjacent(scale.minimum, -1), scale.minimum);
    });
  }
  test('score stepping is exact and faces have meaningful labels', () {
    final scale = AnimeScoreScale.anilist('POINT_10_DECIMAL');
    double? score;
    for (var i = 0; i < 83; i++) {
      score = scale.adjacent(score, 1);
    }
    expect(score, 8.3);
    expect(AnimeScoreScale.anilist('POINT_3').display(3), 'Happy');
    expect(() => AnimeScoreScale.ten.validate(8.5), throwsArgumentError);
    AnimeScoreScale.kitsu.validate(8.5);
    expect(() => AnimeScoreScale.kitsu.validate(8.25), throwsArgumentError);
  });

  test(
    'AniList reads chosen scale/current status and writes only native score',
    () async {
      final writes = <RequestOptions>[];
      final dio = _dio((request) {
        final query = (request.data as Map)['query'] as String;
        if (query.contains('Viewer')) {
          return {
            'data': {
              'Viewer': {
                'id': 7,
                'mediaListOptions': {'scoreFormat': 'POINT_100'},
              },
            },
          };
        }
        if (query.contains('SaveMediaListEntry')) {
          writes.add(request);
          return {
            'data': {
              'SaveMediaListEntry': {'id': 88},
            },
          };
        }
        expect((request.data as Map)['variables'], {
          'mediaId': 101,
          'userId': 7,
          'format': 'POINT_100',
        });
        return {
          'data': {
            'Page': {
              'mediaList': [
                {'status': 'PLANNING', 'score': 83},
              ],
            },
          },
        };
      });
      final repository = AniListTrackingRepository(
        accessToken: 'test',
        dio: dio,
      );
      const ids = TrackingMediaIds(anilistId: 101);
      final state = await repository.readAnimeEditor(ids);
      expect(state.status, TrackingListStatus.planToWatch);
      expect(state.score, 83);
      await repository.updateAnimeScore(
        ids: ids,
        score: 86,
        expectedScale: state.scale,
      );
      await repository.updateAnimeScore(
        ids: ids,
        score: null,
        expectedScale: state.scale,
      );
      expect((writes.first.data as Map)['variables'], {
        'mediaId': 101,
        'score': 86,
      });
      expect((writes.last.data as Map)['variables'], {
        'mediaId': 101,
        'score': 0,
      });
      expect((writes.first.data as Map)['query'], isNot(contains('progress')));
      expect((writes.first.data as Map)['query'], isNot(contains('status:')));
      await expectLater(
        repository.updateAnimeScore(
          ids: ids,
          score: 8,
          expectedScale: AnimeScoreScale.ten,
        ),
        throwsStateError,
      );
      expect(writes, hasLength(2));
    },
  );

  test(
    'MAL reads only selected entry and validates integer rating/clear',
    () async {
      final writes = <RequestOptions>[];
      final repository = MyAnimeListTrackingRepository(
        accessToken: 'test',
        dio: _dio((request) {
          if (request.method == 'GET') {
            return {
              'my_list_status': {
                'status': 'completed',
                'score': 8,
                'num_episodes_watched': 12,
              },
            };
          }
          writes.add(request);
          return {};
        }),
      );
      const ids = TrackingMediaIds(malId: 202);
      final state = await repository.readAnimeEditor(ids);
      expect(state.status, TrackingListStatus.completed);
      expect(state.score, 8);
      await repository.updateAnimeScore(
        ids: ids,
        score: 9,
        expectedScale: state.scale,
      );
      await repository.updateAnimeScore(
        ids: ids,
        score: null,
        expectedScale: state.scale,
      );
      expect(writes.map((item) => item.data), [
        {'score': 9},
        {'score': 0},
      ]);
      await expectLater(
        repository.updateAnimeScore(
          ids: ids,
          score: 8.5,
          expectedScale: state.scale,
        ),
        throwsArgumentError,
      );
      expect(writes, hasLength(2));
    },
  );

  test(
    'Kitsu reads ratingTwenty and rating patch leaves status/progress alone',
    () async {
      final writes = <RequestOptions>[];
      final repository = KitsuTrackingRepository(
        accessToken: 'test',
        dio: _dio((request) {
          if (request.path == '/users') {
            return {
              'data': [
                {'type': 'users', 'id': '7'},
              ],
            };
          }
          if (request.method == 'GET') {
            return {
              'data': [
                {
                  'type': 'libraryEntries',
                  'id': '42',
                  'attributes': {
                    'status': 'current',
                    'ratingTwenty': 17,
                    'progress': 4,
                  },
                },
              ],
            };
          }
          writes.add(request);
          return {};
        }),
      );
      const ids = TrackingMediaIds(kitsuId: 9);
      final state = await repository.readAnimeEditor(ids);
      expect(state.score, 8.5);
      expect(state.status, TrackingListStatus.watching);
      await repository.updateAnimeScore(
        ids: ids,
        score: 9.5,
        expectedScale: state.scale,
      );
      await repository.updateAnimeScore(
        ids: ids,
        score: null,
        expectedScale: state.scale,
      );
      expect((writes.first.data as Map)['data']['attributes'], {
        'ratingTwenty': 19,
      });
      expect((writes.last.data as Map)['data']['attributes'], {
        'ratingTwenty': null,
      });
    },
  );

  test(
    'SIMKL rate/unrate uses canonical shows IDs, not history removal',
    () async {
      final requests = <RequestOptions>[];
      final client = SimklApiClient(
        accessToken: 'test',
        clientId: 'client',
        appVersion: '2.0.78',
        dio: _dio((request) {
          requests.add(request);
          return {
            request.path.endsWith('/remove') ? 'deleted' : 'added': {
              'shows': 1,
            },
            'not_found': {'movies': [], 'shows': []},
          };
        }),
      );
      await client.setAnimeRating(ids: SimklMediaIds(simkl: 44), rating: 8);
      await client.setAnimeRating(ids: SimklMediaIds(simkl: 44));
      expect(requests.first.path, '/sync/ratings');
      expect(requests.last.path, '/sync/ratings/remove');
      expect(requests.first.data, {
        'shows': [
          {
            'ids': {'simkl': 44},
            'rating': 8,
          },
        ],
      });
      expect(requests.last.data, {
        'shows': [
          {
            'ids': {'simkl': 44},
          },
        ],
      });
    },
  );

  test('Kitsu editor cannot recreate an entry removed before Save', () async {
    final writes = <RequestOptions>[];
    final repository = KitsuTrackingRepository(
      accessToken: 'test',
      dio: _dio((request) {
        if (request.path == '/users') {
          return {
            'data': [
              {'type': 'users', 'id': '7'},
            ],
          };
        }
        if (request.method == 'GET') return {'data': <Object>[]};
        writes.add(request);
        return {};
      }),
    );
    await expectLater(
      repository.updateAnimeScore(
        ids: const TrackingMediaIds(kitsuId: 9),
        score: 8,
        expectedScale: AnimeScoreScale.kitsu,
      ),
      throwsStateError,
    );
    expect(writes, isEmpty);
  });

  test(
    'editor blocks stale account writes and never creates entries on read',
    () async {
      final tokens = EditorTestTokens();
      final repo = EditorTestRepository();
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => repo,
      );
      final session = await service.open(
        TrackingProvider.anilist,
        const TrackingMediaIds(anilistId: 101),
      );
      expect(repo.writes, isEmpty);
      await session.setScore(8);
      expect(repo.writes, ['score:8.0']);
      tokens.profile = 'different-profile';
      await expectLater(session.setScore(9), throwsStateError);
      await expectLater(
        session.setStatus(TrackingListStatus.completed),
        throwsStateError,
      );
      await expectLater(session.remove(), throwsStateError);
      expect(repo.writes, hasLength(1));
    },
  );

  test(
    'an absent show needs explicit status before score and no guessed IDs',
    () async {
      final repo = EditorTestRepository(status: null);
      final service = AnimeTrackingEditorService(
        tokens: EditorTestTokens(),
        factory: (_, _) => repo,
      );
      final session = await service.open(
        TrackingProvider.anilist,
        const TrackingMediaIds(anilistId: 101),
      );
      await expectLater(session.setScore(8), throwsStateError);
      expect(repo.writes, isEmpty);
      await session.setStatus(TrackingListStatus.watching);
      await session.read();
      await session.setScore(8);
      expect(repo.writes, ['status:watching', 'score:8.0']);
      expect(repo.mediaId, 101);
    },
  );

  test(
    'verified usernames work for every linked tracker without network',
    () async {
      final tokens = EditorTestTokens(
        providers: TrackingProvider.values.toSet(),
      );
      var lookups = 0;
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => EditorTestRepository(),
        loadUsername: (_, _) async {
          lookups++;
          return 'Network name';
        },
      );
      final names = await service.cachedUsernames(
        await service.linkedProviders(),
      );
      for (final provider in TrackingProvider.values) {
        expect(names[provider], '${provider.displayName}User');
        final session = await service.open(
          provider,
          const TrackingMediaIds(
            anilistId: 101,
            malId: 202,
            kitsuId: 303,
            simklId: 404,
          ),
        );
        expect(session.username, '${provider.displayName}User');
      }
      expect(lookups, 0);
    },
  );

  test(
    'identity fallback is read-only and ignores other saved accounts',
    () async {
      final tokens = EditorTestTokens()..profile = null;
      var lookups = 0;
      final repo = EditorTestRepository();
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => repo,
        loadUsername: (provider, token) async {
          expect(provider, TrackingProvider.anilist);
          expect(token, 'token-anilist');
          lookups++;
          return ' CurrentUser ';
        },
      );
      expect(
        await service.cachedUsernames([TrackingProvider.anilist]),
        isEmpty,
      );
      final session = await service.open(
        TrackingProvider.anilist,
        const TrackingMediaIds(anilistId: 101),
      );
      expect(session.username, 'CurrentUser');
      expect(lookups, 1);
      expect(repo.writes, isEmpty);
    },
  );

  test(
    'identity lookup failure does not block editing or expose stale names',
    () async {
      final tokens = EditorTestTokens()..profile = null;
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => EditorTestRepository(),
        loadUsername: (_, _) async => throw StateError('Offline'),
      );
      final session = await service.open(
        TrackingProvider.anilist,
        const TrackingMediaIds(anilistId: 101),
      );
      expect(session.username, isNull);
      expect(session.state.score, 7);
    },
  );

  test(
    'account changes during identity lookup reject the whole stale session',
    () async {
      final tokens = EditorTestTokens()..profile = null;
      final service = AnimeTrackingEditorService(
        tokens: tokens,
        factory: (_, _) => EditorTestRepository(),
        loadUsername: (_, _) async {
          tokens.profile = 'different-profile';
          return 'OldUser';
        },
      );
      await expectLater(
        service.open(
          TrackingProvider.anilist,
          const TrackingMediaIds(anilistId: 101),
        ),
        throwsStateError,
      );
    },
  );
}

Dio _dio(Map<String, dynamic> Function(RequestOptions) body) =>
    Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: request,
                statusCode: 200,
                data: body(request),
              ),
            );
          },
        ),
      );

class EditorTestTokens extends TrackingTokenService {
  EditorTestTokens({
    this.providers = const {
      TrackingProvider.anilist,
      TrackingProvider.myAnimeList,
    },
  }) : super(const FlutterSecureStorage());
  final Set<TrackingProvider> providers;
  String? profile = 'first-profile';
  @override
  Future<String?> accessToken(TrackingProvider provider) async =>
      providers.contains(provider) ? 'token-${provider.slug}' : null;
  @override
  Future<String?> verifiedActiveProfileId(
    TrackingProvider provider,
    String token,
  ) async => profile;

  @override
  Future<List<StoredTrackingProfile>> savedProfiles() async => [
    for (final provider in TrackingProvider.values)
      StoredTrackingProfile(
        id: 'first-profile',
        provider: provider,
        username: '${provider.displayName}User',
      ),
  ];
}

class EditorTestRepository
    implements TrackingRepository, AnimeTrackingEditorRepository {
  EditorTestRepository({
    this.status = TrackingListStatus.watching,
    this.score = 7,
    this.scale = AnimeScoreScale.ten,
  });
  final writes = <String>[];
  TrackingListStatus? status;
  double? score;
  AnimeScoreScale scale;
  bool failScoreAfterWrite = false;
  int? mediaId;
  @override
  Future<AnimeTrackingEditorState> readAnimeEditor(
    TrackingMediaIds ids,
  ) async =>
      AnimeTrackingEditorState(scale: scale, status: status, score: score);
  @override
  Future<void> updateAnimeScore({
    required TrackingMediaIds ids,
    required double? score,
    required AnimeScoreScale expectedScale,
  }) async {
    writes.add('score:$score');
    this.score = score;
    if (failScoreAfterWrite) throw StateError('Could not confirm the score.');
  }

  @override
  Future<void> updateStatus({
    required int mediaId,
    required TrackingListStatus status,
  }) async {
    this.mediaId = mediaId;
    this.status = status;
    writes.add('status:${status.name}');
  }

  @override
  Future<void> removeFromList({required int mediaId}) async {
    writes.add('remove');
    status = null;
    score = null;
  }

  @override
  Future<List<TrackedAnime>> list(TrackingListStatus status) async => [];
  @override
  Future<int?> currentProgress(int mediaId) async => 4;
  @override
  Future<void> updateProgress({
    required int mediaId,
    required int completedEpisodes,
  }) async => throw StateError('The editor must never send episode progress.');
}
