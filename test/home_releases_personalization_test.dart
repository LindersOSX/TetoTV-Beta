import 'dart:async';

import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/catalog_refresh_coordinator.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/home/application/home_releases_provider.dart';
import 'package:anime_tv/features/home/domain/home_release_suggestions.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 10, 30, 12);
LatestRelease _release(
  int id, {
  List<String> genres = const ['Mystery'],
  int hours = 1,
  bool adult = false,
}) => LatestRelease(
  anime: AnimeSummary(
    id: id,
    title: 'Title $id',
    description: '',
    episodes: 12,
    score: 8,
    genres: genres,
    isAdult: adult,
  ),
  releasedAt: _now.subtract(Duration(hours: hours)),
  kind: LatestReleaseKind.episodes,
  episode: 3,
);
LatestReleasePage _page(List<LatestRelease> items, {bool more = false}) =>
    LatestReleasePage(items: items, hasNextPage: more, asOf: _now);
HomeTrackedAnime _tracked(
  int id, {
  bool mal = false,
  TrackingListStatus status = TrackingListStatus.watching,
  double score = 0,
}) => HomeTrackedAnime(
  tracked: TrackedAnime(
    mediaId: id,
    title: 'Tracked $id',
    status: status,
    progress: 1,
    score: score,
  ),
  provider: mal ? TrackingProvider.myAnimeList : TrackingProvider.anilist,
  anilistId: mal ? null : id,
  malId: mal ? id : null,
  coverImageUrl: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'release preference defaults, persists and travels in configuration exports',
    () async {
      const storage = FlutterSecureStorage();
      final first = HomeReleaseModeController(storage);
      addTearDown(first.dispose);
      await first.load();
      expect(first.state, HomeReleaseMode.all);
      await first.setMode(HomeReleaseMode.suggestions);
      final second = HomeReleaseModeController(storage);
      addTearDown(second.dispose);
      await second.load();
      expect(second.state, HomeReleaseMode.suggestions);
      expect(portableSettingsKeys, contains(homeReleaseModeStorageKey));
      final config = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal({
          'version': 1,
          'createdAt': _now.millisecondsSinceEpoch,
          'settings': {homeReleaseModeStorageKey: 'suggestions'},
          'series': [],
          'mangaPreferences': [],
          'sources': [],
          'repositories': [],
          'addons': [],
        }),
      ).asConfiguration();
      expect(config.settingsCount, 1);
    },
  );

  test('unknown preference safely falls back to All releases', () async {
    FlutterSecureStorage.setMockInitialValues({
      homeReleaseModeStorageKey: 'not-a-mode',
    });
    final controller = HomeReleaseModeController(const FlutterSecureStorage());
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.state, HomeReleaseMode.all);
  });

  test('a slow saved preference cannot overwrite a new choice', () async {
    final stored = Completer<String?>();
    final controller = HomeReleaseModeController(
      const FlutterSecureStorage(),
      readValue: (_) => stored.future,
    );
    addTearDown(controller.dispose);
    final loading = controller.load();
    await controller.setMode(HomeReleaseMode.myLists);
    stored.complete('suggestions');
    await loading;
    expect(controller.state, HomeReleaseMode.myLists);
  });

  testWidgets('a late response cannot replace a newly selected mode', (
    tester,
  ) async {
    final client = _DelayedClient();
    final controller = HomeReleaseModeController(const FlutterSecureStorage());
    await controller.setMode(HomeReleaseMode.myLists);
    final container = ProviderContainer(
      overrides: [
        homeReleaseModeProvider.overrideWith((_) => controller),
        catalogClientProvider.overrideWithValue(client),
        latestReleaseListIdsProvider.overrideWith(
          (_) async =>
              const LatestReleaseListIds({2}, connected: true, partial: false),
        ),
        latestReleasesProvider.overrideWith((_) async => _page([_release(5)])),
      ],
    );
    final sub = container.listen(homeReleasesProvider, (_, _) {});
    await tester.pump();
    await controller.setMode(HomeReleaseMode.all);
    await tester.pump(Duration.zero);
    await container.read(homeReleasesProvider.future);
    client.pending.complete(_page([_release(2)]));
    await tester.pump(Duration.zero);
    expect(
      container.read(homeReleasesProvider).value!.mode,
      HomeReleaseMode.all,
    );
    expect(
      container.read(homeReleasesProvider).value!.items.single.anime.id,
      5,
    );
    sub.close();
    await tester.pump(Duration.zero);
    container.dispose();
    await tester.pump(Duration.zero);
  });

  test(
    'suggestions use actual shared genres, exclude lists/adult/future/old releases and deduplicate',
    () {
      final result = suggestHomeReleases(
        [
          _release(1),
          _release(2, genres: ['Comedy']),
          _release(3, adult: true),
          _release(4, hours: -1),
          _release(5, hours: 800),
          _release(6, genres: ['Mystery', 'Drama']),
          _release(7, hours: 3),
          _release(7, hours: 4),
        ],
        const HomeReleaseTaste(genres: {'mystery': 3}, excludedIds: {1}),
        asOf: _now,
      );
      expect(result.map((item) => item.anime.id), [7, 6]);
      expect(result.first.releasedAt, _now.subtract(const Duration(hours: 3)));
      expect(
        suggestHomeReleases(
          [_release(1)],
          const HomeReleaseTaste(),
          asOf: _now,
        ),
        isEmpty,
      );
    },
  );

  test('All releases never loads private lists or taste', () async {
    final container = ProviderContainer(
      overrides: [
        latestReleasesProvider.overrideWith((_) async => _page([_release(2)])),
        latestReleaseListIdsProvider.overrideWith(
          (_) => throw StateError('must not load private list'),
        ),
        homeReleaseTasteProvider.overrideWith(
          (_) => throw StateError('must not load taste'),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      (await container.read(homeReleasesProvider.future)).items.single.anime.id,
      2,
    );
  });

  test(
    'My lists queries complete stable identities, not the first global page',
    () async {
      final client = _Client();
      final ids = Set<int>.from(List.generate(90, (i) => i + 1));
      final container = await _container(
        HomeReleaseMode.myLists,
        client,
        ids: LatestReleaseListIds(ids, connected: true, partial: true),
      );
      final result = await container.read(homeReleasesProvider.future);
      expect(client.requests.single.ids, ids);
      expect(result.notice, HomeReleaseNotice.partial);
      expect(result.items.single.anime.id, 2);
    },
  );

  test(
    'My lists without a linked tracker explains linking, not generic releases',
    () async {
      final client = _Client();
      final container = await _container(
        HomeReleaseMode.myLists,
        client,
        ids: const LatestReleaseListIds({}, connected: false, partial: false),
      );
      final result = await container.read(homeReleasesProvider.future);
      expect(result.notice, HomeReleaseNotice.connectTracker);
      expect(result.items, isEmpty);
      expect(client.requests, isEmpty);
    },
  );

  test('Suggestions show an honest empty state without taste', () async {
    final client = _Client();
    final container = await _container(
      HomeReleaseMode.suggestions,
      client,
      taste: const HomeReleaseTaste(),
    );
    final result = await container.read(homeReleasesProvider.future);
    expect(result.notice, HomeReleaseNotice.buildTaste);
    expect(result.items, isEmpty);
  });

  test(
    'Suggestions use a bounded candidate pool and retain date evidence',
    () async {
      final client = _Client(alwaysMore: true);
      final container = await _container(
        HomeReleaseMode.suggestions,
        client,
        taste: const HomeReleaseTaste(genres: {'mystery': 2}, excludedIds: {2}),
      );
      final result = await container.read(homeReleasesProvider.future);
      expect(client.requests.map((r) => r.page), [1, 2, 3]);
      expect(client.requests.skip(1).every((r) => r.asOf == _now), isTrue);
      expect(result.items.map((r) => r.anime.id), [3, 4]);
      expect(
        result.items.every(
          (r) => r.releasedAt == _now.subtract(const Duration(hours: 1)),
        ),
        isTrue,
      );
    },
  );

  test(
    'An optional page outage keeps first-page suggestions with partial notice',
    () async {
      final client = _Client(alwaysMore: true, failMore: true);
      final container = await _container(
        HomeReleaseMode.suggestions,
        client,
        taste: const HomeReleaseTaste(genres: {'mystery': 2}),
      );
      final result = await container.read(homeReleasesProvider.future);
      expect(result.items.single.anime.id, 2);
      expect(result.notice, HomeReleaseNotice.partial);
    },
  );

  test(
    'MAL-only and unrated entries build taste; dropped and low-rated ones do not',
    () async {
      final client = _Client();
      final container = ProviderContainer(
        overrides: [
          catalogClientProvider.overrideWithValue(client),
          latestReleaseListIdsProvider.overrideWith(
            (_) async => const LatestReleaseListIds(
              {10, 11, 12},
              connected: true,
              partial: false,
            ),
          ),
          trackingListProvider.overrideWith(
            (_, status) async => TrackingListResult(
              items: switch (status) {
                TrackingListStatus.watching => [
                  _tracked(10),
                  _tracked(100, mal: true),
                ],
                TrackingListStatus.dropped => [_tracked(11, status: status)],
                TrackingListStatus.completed => [
                  _tracked(12, status: status, score: 2),
                ],
                _ => [],
              },
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => []),
        ],
      );
      addTearDown(container.dispose);
      final taste = await container.read(homeReleaseTasteProvider.future);
      expect(client.malRequests.single, {100});
      expect(client.detailsRequested.toSet(), {10, 1100});
      expect(taste.genres['mystery'], 4.5);
      expect(taste.excludedIds, containsAll([10, 11, 12, 1100]));
    },
  );

  test(
    'local watch history supports suggestions without linked accounts; metadata work is capped',
    () async {
      final client = _Client();
      final container = ProviderContainer(
        overrides: [
          catalogClientProvider.overrideWithValue(client),
          latestReleaseListIdsProvider.overrideWith(
            (_) async => const LatestReleaseListIds(
              {},
              connected: false,
              partial: false,
            ),
          ),
          trackingListProvider.overrideWith(
            (_, _) async => const TrackingListResult(items: []),
          ),
          recentPlaybackProvider.overrideWith(
            (_) async => List.generate(
              30,
              (i) => PlaybackCheckpoint(
                anilistMediaId: i + 1,
                episode: 1,
                title: 'Local',
                position: const Duration(minutes: 2),
                duration: const Duration(minutes: 24),
                updatedAt: _now,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final taste = await container.read(homeReleaseTasteProvider.future);
      expect(client.detailsRequested.length, 12);
      expect(taste.excludedIds.length, 30);
      expect(taste.genres, isNotEmpty);
    },
  );

  testWidgets('active personalized row refreshes after five minutes', (
    tester,
  ) async {
    var now = _now;
    final coordinator = CatalogRefreshCoordinator(now: () => now);
    final client = _Client();
    final container = await _container(
      HomeReleaseMode.myLists,
      client,
      coordinator: coordinator,
    );
    final sub = container.listen(homeReleasesProvider, (_, _) {});
    await tester.pump();
    expect(client.requests.length, 1);
    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(client.requests.length, greaterThan(1));
    sub.close();
    await tester.pump(Duration.zero);
    container.dispose();
    coordinator.dispose();
    await tester.pump(Duration.zero);
  });
}

Future<ProviderContainer> _container(
  HomeReleaseMode mode,
  _Client client, {
  LatestReleaseListIds ids = const LatestReleaseListIds(
    {2},
    connected: true,
    partial: false,
  ),
  HomeReleaseTaste taste = const HomeReleaseTaste(),
  CatalogRefreshCoordinator? coordinator,
}) async {
  final controller = HomeReleaseModeController(const FlutterSecureStorage());
  await controller.setMode(mode);
  final container = ProviderContainer(
    overrides: [
      homeReleaseModeProvider.overrideWith((_) => controller),
      catalogClientProvider.overrideWithValue(client),
      latestReleaseListIdsProvider.overrideWith((_) async => ids),
      homeReleaseTasteProvider.overrideWith((_) async => taste),
      if (coordinator != null)
        catalogRefreshCoordinatorProvider.overrideWithValue(coordinator),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

class _Client extends AniListCatalogClient {
  _Client({this.alwaysMore = false, this.failMore = false});
  final bool alwaysMore, failMore;
  final requests = <({int page, Set<int>? ids, DateTime? asOf})>[];
  final malRequests = <Set<int>>[];
  final detailsRequested = <int>[];
  @override
  Future<LatestReleasePage> latestReleases({
    int page = 1,
    DateTime? asOf,
    LatestReleaseKind kind = LatestReleaseKind.all,
    Set<int>? mediaIds,
  }) async {
    requests.add((page: page, ids: mediaIds, asOf: asOf));
    if (failMore && page > 1) throw StateError('fixture outage');
    return _page(
      mediaIds?.isEmpty == true ? [] : [_release(page + 1)],
      more: alwaysMore,
    );
  }

  @override
  Future<Set<int>> releaseIdsForMalIds(Set<int> malIds) async {
    malRequests.add(malIds);
    return malIds.map((id) => id + 1000).toSet();
  }

  @override
  Future<AnimeSummary> details(int id) async {
    detailsRequested.add(id);
    return _release(id).anime;
  }
}

class _DelayedClient extends _Client {
  final pending = Completer<LatestReleasePage>();
  @override
  Future<LatestReleasePage> latestReleases({
    int page = 1,
    DateTime? asOf,
    LatestReleaseKind kind = LatestReleaseKind.all,
    Set<int>? mediaIds,
  }) => pending.future;
}
