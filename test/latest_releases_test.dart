import 'dart:async';

import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/catalog_refresh_coordinator.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 10, 19, 12);
AnimeSummary _anime(
  int id, {
  String format = 'TV',
  bool adult = false,
  String status = 'RELEASING',
}) => AnimeSummary(
  id: id,
  title: 'Title $id',
  description: '',
  episodes: null,
  score: null,
  format: format,
  status: status,
  isAdult: adult,
  startDate: DateTime.utc(1996, 1, 8),
);
LatestRelease _release(int id, {int hours = 1, int episode = 1200}) =>
    LatestRelease(
      anime: _anime(id),
      releasedAt: _now.subtract(Duration(hours: hours)),
      kind: LatestReleaseKind.episodes,
      episode: episode,
    );

void main() {
  testWidgets(
    'visible feed refreshes in five minutes and catches up once after sleep',
    (tester) async {
      var now = _now;
      final coordinator = CatalogRefreshCoordinator(now: () => now);
      final client = _RefreshingReleaseClient();
      final container = ProviderContainer(
        overrides: [
          catalogRefreshCoordinatorProvider.overrideWithValue(coordinator),
          catalogClientProvider.overrideWithValue(client),
        ],
      );
      final subscription = container.listen(
        latestReleasesFeedProvider(defaultLatestReleaseFilter),
        (_, _) {},
      );
      await tester.pump();
      expect(client.requests, 1);
      now = now.add(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));
      expect(client.requests, 2);
      expect(
        container
            .read(latestReleasesFeedProvider(defaultLatestReleaseFilter))
            .items
            .single
            .episode,
        2,
      );
      coordinator.setForeground(false);
      now = now.add(const Duration(hours: 8));
      await tester.pump(const Duration(hours: 8));
      expect(client.requests, 2);
      coordinator.setForeground(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(client.requests, 3);
      subscription.close();
      await tester.pump();
      now = now.add(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));
      expect(
        client.requests,
        3,
        reason: 'Unobserved feeds do not poll in the background.',
      );
      container.dispose();
      coordinator.dispose();
    },
  );
  test(
    'My List includes every status and titles beyond Home’s first twenty',
    () async {
      final statuses = <TrackingListStatus>{};
      final container = ProviderContainer(
        overrides: [
          catalogClientProvider.overrideWithValue(
            _client((_) => throw StateError('No ID lookup needed')),
          ),
          for (final status in TrackingListStatus.values)
            trackingListProvider(status).overrideWith((_) async {
              statuses.add(status);
              return TrackingListResult(
                items: [
                  for (var index = 1; index <= 25; index++)
                    HomeTrackedAnime(
                      tracked: TrackedAnime(
                        mediaId: status.index * 100 + index,
                        title: 'Title $index',
                        status: status,
                        progress: 0,
                      ),
                      provider: TrackingProvider.anilist,
                      anilistId: status.index * 100 + index,
                      coverImageUrl: null,
                    ),
                ],
                attempted: const {TrackingProvider.anilist},
              );
            }),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(latestReleaseListIdsProvider.future);
      expect(statuses, TrackingListStatus.values.toSet());
      expect(result.ids, hasLength(125));
      expect(result.ids, containsAll([25, 125, 225, 325, 425]));
      expect(result.connected, true);
      expect(result.partial, false);
    },
  );
  test(
    'failed trackers do not turn My List into a false empty result',
    () async {
      final container = ProviderContainer(
        overrides: [
          catalogClientProvider.overrideWithValue(
            _client((_) => throw StateError('No public query')),
          ),
          for (final status in TrackingListStatus.values)
            trackingListProvider(status).overrideWith(
              (_) async => TrackingListResult(
                items: const [],
                attempted: const {TrackingProvider.anilist},
                failures: {TrackingProvider.anilist: StateError('Offline')},
              ),
            ),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(latestReleaseListIdsProvider.future),
        throwsStateError,
      );
    },
  );
  test(
    'old ongoing shows use episode airtime, not their original premiere',
    () {
      final result = mergeLatestReleases([_release(235)], asOf: _now);
      expect(result.single.anime.startDate!.year, 1996);
      expect(result.single.episode, 1200);
    },
  );
  test('newest first, deterministic ties and one newest episode per title', () {
    final result = mergeLatestReleases([
      _release(3, hours: 5),
      _release(1, hours: 1),
      _release(2, hours: 1),
      _release(3, hours: 2, episode: 1201),
    ], asOf: _now);
    expect(result.map((item) => item.anime.id), [1, 2, 3]);
    expect(result.last.episode, 1201);
  });
  test(
    'future, adult, unreleased, invalid episodes and old entries are excluded',
    () {
      final result = mergeLatestReleases([
        _release(1, hours: -1),
        _release(2, hours: 31 * 24),
        _release(3, episode: 0),
        _release(4, episode: 100001),
        LatestRelease(
          anime: _anime(5, adult: true),
          releasedAt: _now,
          kind: LatestReleaseKind.episodes,
        ),
        LatestRelease(
          anime: _anime(6, status: 'NOT_YET_RELEASED'),
          releasedAt: _now,
          kind: LatestReleaseKind.movies,
        ),
        _release(7),
      ], asOf: _now);
      expect(result.map((item) => item.anime.id), [7]);
    },
  );
  test('an exact airing is not replaced by a date-only premiere', () {
    final exact = _release(1, hours: 2, episode: 3);
    final premiere = LatestRelease(
      anime: exact.anime,
      releasedAt: _now,
      kind: LatestReleaseKind.episodes,
      dateOnly: true,
    );
    for (final items in [
      [exact, premiere],
      [premiere, exact],
    ]) {
      expect(mergeLatestReleases(items, asOf: _now).single, same(exact));
    }
  });
  test('format filters distinguish episodes, movies and specials', () {
    final movie = LatestRelease(
      anime: _anime(2, format: 'MOVIE'),
      releasedAt: _now,
      kind: LatestReleaseKind.movies,
      dateOnly: true,
    );
    final special = LatestRelease(
      anime: _anime(3, format: 'OVA'),
      releasedAt: _now,
      kind: LatestReleaseKind.specials,
      dateOnly: true,
    );
    expect(
      mergeLatestReleases(
        [_release(1), movie, special],
        asOf: _now,
        kind: LatestReleaseKind.movies,
      ),
      [movie],
    );
    expect(LatestRelease.kindFor(special.anime), LatestReleaseKind.specials);
  });
  test(
    'source route selects the released episode and preserves canonical identity',
    () {
      final route = Uri.parse(_release(235, episode: 1200).sourceRoute);
      expect(route.path, '/resolve');
      expect(route.queryParameters['anilistId'], '235');
      expect(route.queryParameters['episode'], '1200');
      expect(route.queryParameters['status'], 'RELEASING');
      final movie = LatestRelease(
        anime: _anime(2, format: 'MOVIE'),
        releasedAt: _now,
        kind: LatestReleaseKind.movies,
        dateOnly: true,
      );
      expect(Uri.parse(movie.sourceRoute).queryParameters['episode'], '1');
    },
  );
  test(
    'catalog queries recent airings descending and never trending/seasonal',
    () async {
      Map? variables;
      final client = _client((request) {
        final body = request.data as Map;
        variables = body['variables'] as Map;
        expect(body['query'], contains('sort: TIME_DESC'));
        expect(body['query'], isNot(contains('POPULARITY_DESC')));
        expect(body['query'], contains('mediaId_in: \$ids'));
        return _response(
          episodes: [_schedule(235, episode: 1200)],
          premieres: [
            _media(
              4,
              format: 'MOVIE',
              date: {'year': 2026, 'month': 10, 'day': 18},
            ),
          ],
        );
      });
      final page = await client.latestReleases();
      expect(page.items.map((item) => item.anime.id), [235, 4]);
      expect(page.items.first.dateOnly, false);
      expect(page.items.last.dateOnly, true);
      expect(variables!['formats'], ['MOVIE', 'SPECIAL', 'OVA']);
      // Explicit null makes AniList's list-filter resolvers return HTTP 500.
      expect(variables!.containsKey('ids'), false);
      expect(variables!['to'], _now.millisecondsSinceEpoch ~/ 1000 + 1);
    },
  );
  test('partial or invalid premiere dates are not invented', () async {
    final client = _client(
      (_) => _response(
        premieres: [
          _media(1, format: 'MOVIE', date: {'year': 2026}),
          _media(2, format: 'MOVIE', date: {'year': 2026, 'month': 10}),
          _media(
            3,
            format: 'MOVIE',
            date: {'year': 2026, 'month': 2, 'day': 31},
          ),
          _media(
            4,
            format: 'MOVIE',
            date: {'year': 2026, 'month': 10, 'day': 18},
          ),
        ],
      ),
    );
    expect((await client.latestReleases()).items.map((item) => item.anime.id), [
      4,
    ]);
  });
  test(
    'My List is applied to the server query and checked on responses',
    () async {
      final client = _client((request) {
        expect((request.data as Map)['variables']['ids'], [12, 235]);
        return _response(episodes: [_schedule(235), _schedule(99)]);
      });
      expect(
        (await client.latestReleases(
          mediaIds: {235, 12},
        )).items.single.anime.id,
        235,
      );
    },
  );
  test(
    'empty My List performs no catalog request and does not fall back to all',
    () async {
      final client = _client(
        (_) => throw StateError('Must not request all shows'),
      );
      final page = await client.latestReleases(mediaIds: {});
      expect(page.items, isEmpty);
      expect(page.hasNextPage, false);
    },
  );
  test('movie-only query avoids schedules and requests only movies', () async {
    final client = _client((request) {
      final variables = (request.data as Map)['variables'];
      expect(variables['airings'], false);
      expect(variables['formats'], ['MOVIE']);
      return {
        'premieres': {
          'pageInfo': {'hasNextPage': false},
          'media': [],
        },
      };
    });
    expect(
      (await client.latestReleases(kind: LatestReleaseKind.movies)).items,
      isEmpty,
    );
  });
  test(
    'paging retains snapshot and either catalog connection can have more',
    () async {
      final client = _client((request) {
        expect((request.data as Map)['variables']['page'], 2);
        return _response(episodes: [_schedule(235)], morePremieres: true);
      });
      final page = await client.latestReleases(page: 2, asOf: _now);
      expect(page.asOf, _now);
      expect(page.hasNextPage, true);
      await expectLater(client.latestReleases(page: 21), throwsArgumentError);
    },
  );
  test(
    'MAL-only mapping is bounded, exact and shared by subsequent requests',
    () async {
      var calls = 0;
      final client = _client((request) {
        calls++;
        expect((request.data as Map)['variables']['ids'], [21, 42]);
        return {
          'Page': {
            'media': [
              {'id': 2100, 'idMal': 21},
              {'id': 4200, 'idMal': 42},
              {'id': 9999, 'idMal': 99},
            ],
          },
        };
      });
      expect(await client.releaseIdsForMalIds({42, 21}), {2100, 4200});
      expect(await client.releaseIdsForMalIds({42}), {4200});
      expect(calls, 1);
    },
  );
  test(
    'controller pages without overlapping loads or losing the chosen episode',
    () async {
      final calls = <int>[];
      final second = Completer<LatestReleasePage>();
      final controller = LatestReleasesController(
        now: () => _now,
        load: (page, asOf) async {
          expect(asOf, _now);
          calls.add(page);
          if (page == 2) return second.future;
          return LatestReleasePage(
            items: [_release(235)],
            hasNextPage: true,
            asOf: asOf,
          );
        },
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      final pending = controller.loadMore();
      await controller.loadMore();
      expect(calls, [1, 2]);
      expect(controller.state.items.single.episode, 1200);
      second.complete(
        LatestReleasePage(
          items: [_release(5, hours: 5)],
          hasNextPage: false,
          asOf: _now,
        ),
      );
      await pending;
      expect(controller.state.items.map((item) => item.anime.id), [235, 5]);
      expect(controller.state.hasNextPage, false);
    },
  );
  test('failed refresh retains cards and exposes a retry state', () async {
    var fail = false;
    final controller = LatestReleasesController(
      now: () => _now,
      load: (_, asOf) async {
        if (fail) throw StateError('Offline');
        return LatestReleasePage(
          items: [_release(235)],
          hasNextPage: true,
          asOf: asOf,
        );
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    fail = true;
    await controller.refresh();
    expect(controller.state.failed, true);
    expect(controller.state.items.single.anime.id, 235);
    expect(controller.state.loading, false);
  });
  test('late page cannot append into a refreshed snapshot', () async {
    final second = Completer<LatestReleasePage>();
    var loads = 0;
    final controller = LatestReleasesController(
      now: () => _now,
      load: (page, asOf) async {
        if (page == 2) return second.future;
        loads++;
        return LatestReleasePage(
          items: [_release(loads)],
          hasNextPage: true,
          asOf: asOf,
        );
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    final pending = controller.loadMore();
    await controller.refresh();
    second.complete(
      LatestReleasePage(items: [_release(99)], hasNextPage: false, asOf: _now),
    );
    await pending;
    expect(controller.state.items.single.anime.id, 2);
  });
  test('disposal ignores an in-flight response', () async {
    final response = Completer<LatestReleasePage>();
    final controller = LatestReleasesController(
      load: (_, _) => response.future,
    );
    final pending = controller.refresh();
    controller.dispose();
    response.complete(
      LatestReleasePage(items: [], hasNextPage: false, asOf: _now),
    );
    await pending;
  });
}

Map<String, dynamic> _media(
  int id, {
  String format = 'TV',
  Map<String, int>? date,
}) => {
  'id': id,
  'idMal': id,
  'title': {'english': 'Title $id'},
  'format': format,
  'status': 'RELEASING',
  'isAdult': false,
  'startDate': date ?? {'year': 1996, 'month': 1, 'day': 8},
};
Map<String, dynamic> _schedule(int id, {int episode = 1}) => {
  'episode': episode,
  'airingAt':
      _now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
  'media': _media(id),
};
Map<String, dynamic> _response({
  List<Map<String, dynamic>> episodes = const [],
  List<Map<String, dynamic>> premieres = const [],
  bool morePremieres = false,
}) => {
  'episodes': {
    'pageInfo': {'hasNextPage': false},
    'airingSchedules': episodes,
  },
  'premieres': {
    'pageInfo': {'hasNextPage': morePremieres},
    'media': premieres,
  },
};
AniListCatalogClient _client(
  Map<String, dynamic> Function(RequestOptions) respond,
) => AniListCatalogClient(
  now: () => _now,
  dio: Dio(BaseOptions(baseUrl: 'https://graphql.anilist.co'))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {'data': respond(options)},
            ),
          );
        },
      ),
    ),
);

class _RefreshingReleaseClient extends AniListCatalogClient {
  int requests = 0;
  @override
  Future<LatestReleasePage> latestReleases({
    int page = 1,
    DateTime? asOf,
    LatestReleaseKind kind = LatestReleaseKind.all,
    Set<int>? mediaIds,
  }) async {
    requests++;
    return LatestReleasePage(
      items: [
        LatestRelease(
          anime: _anime(235),
          releasedAt: asOf!,
          kind: LatestReleaseKind.episodes,
          episode: requests,
        ),
      ],
      hasNextPage: false,
      asOf: asOf,
    );
  }
}
