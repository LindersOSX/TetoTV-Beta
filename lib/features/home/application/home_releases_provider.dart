import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/catalog_refresh_coordinator.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/home/domain/home_release_suggestions.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum HomeReleaseNotice { none, connectTracker, buildTaste, partial }

class HomeReleases {
  const HomeReleases(
    this.items, {
    this.notice = HomeReleaseNotice.none,
    this.mode = HomeReleaseMode.all,
  });
  final List<LatestRelease> items;
  final HomeReleaseNotice notice;
  final HomeReleaseMode mode;
}

final _homeReleaseTrackerRefreshProvider = Provider.autoDispose<void>((ref) {
  final lease = ref.watch(catalogRefreshCoordinatorProvider).register(() {
    ref.invalidate(trackingListProvider);
    ref.invalidate(latestReleaseListIdsProvider);
    ref.invalidate(homeReleaseTasteProvider);
    ref.invalidateSelf();
  });
  lease.loaded();
  ref.onCancel(lease.pause);
  ref.onResume(lease.resume);
  ref.onDispose(lease.dispose);
});

/// Full lists rather than Home's truncated shelves. Dropped/low-rated titles
/// are excluded from suggestions, not treated as positive taste evidence.
final homeReleaseTasteProvider = FutureProvider.autoDispose<HomeReleaseTaste>((
  ref,
) async {
  final client = ref.watch(catalogClientProvider);
  var active = true;
  ref.onDispose(() => active = false);
  final listFutures = [
    for (final status in TrackingListStatus.values)
      ref.watch(trackingListProvider(status).future),
  ];
  final historyFuture = ref
      .watch(recentPlaybackProvider.future)
      .catchError((_) => const <PlaybackCheckpoint>[]);
  final idsFuture = ref
      .watch(latestReleaseListIdsProvider.future)
      .catchError(
        (_) => const LatestReleaseListIds({}, connected: false, partial: true),
      );
  final results = await Future.wait<Object>([
    Future.wait(listFutures),
    historyFuture,
    idsFuture,
  ]);
  final lists = results[0] as List<TrackingListResult>;
  // History can still provide taste if a tracker is temporarily unavailable.
  final history = results[1] as List<PlaybackCheckpoint>;
  final ids = results[2] as LatestReleaseListIds;
  if (!active) return const HomeReleaseTaste();
  final seeds = <int, double>{};
  final malSeeds = <int>{}, blockedMal = <int>{};
  final excluded = {...ids.ids};
  final blocked = <int>{};
  final tracked = lists.expand((list) => list.items).toList()
    ..sort((a, b) {
      final score = (b.tracked.score ?? 0).compareTo(a.tracked.score ?? 0);
      if (score != 0) return score;
      final updated = (b.tracked.updatedAt ?? DateTime(1970)).compareTo(
        a.tracked.updatedAt ?? DateTime(1970),
      );
      return updated != 0
          ? updated
          : a.tracked.mediaId.compareTo(b.tracked.mediaId);
    });
  for (final item in tracked) {
    final id = item.anilistId;
    final malId = item.malId;
    if (item.tracked.status == TrackingListStatus.dropped ||
        (item.tracked.score != null &&
            item.tracked.score! > 0 &&
            item.tracked.score! < 5)) {
      if (id != null) blocked.add(id);
      if (malId != null) blockedMal.add(malId);
      continue;
    }
    if (id == null || id <= 0) {
      if (malId != null && malId > 0) malSeeds.add(malId);
      continue;
    }
    excluded.add(id);
    final weight = switch (item.tracked.status) {
      TrackingListStatus.completed => 3.0,
      TrackingListStatus.watching => 2.5,
      _ => 1.0,
    };
    seeds.update(
      id,
      (old) => old > weight ? old : weight,
      ifAbsent: () => weight,
    );
  }
  // MAL list entries often have no AniList ID. Resolve stable IDs in one
  // bounded batch; never fall back to title guesses or skip MAL personalization.
  malSeeds.removeAll(blockedMal);
  var mappingPartial = false;
  if (malSeeds.isNotEmpty) {
    try {
      final mapped = await client.releaseIdsForMalIds(
        malSeeds.take(12).toSet(),
      );
      for (final id in mapped) {
        excluded.add(id);
        seeds.putIfAbsent(id, () => 2);
      }
    } catch (_) {
      mappingPartial = true;
    }
  }
  for (final entry in history) {
    if (entry.anilistMediaId <= 0) continue;
    excluded.add(entry.anilistMediaId);
    if (!blockedMal.contains(entry.malMediaId)) {
      seeds.putIfAbsent(entry.anilistMediaId, () => 2);
    }
  }
  seeds.removeWhere((id, _) => blocked.contains(id));
  final seedIds = seeds.keys.take(12).toList();
  final genres = <String, double>{};
  var failures = 0;
  // Bound background metadata work, including on TV/slow networks.
  for (var start = 0; active && start < seedIds.length; start += 3) {
    await Future.wait([
      for (final id in seedIds.skip(start).take(3))
        () async {
          try {
            final anime = await client.details(id);
            if (anime.isAdult) return;
            for (final genre
                in anime.genres.map((g) => g.toLowerCase()).toSet()) {
              genres.update(
                genre,
                (old) => old + seeds[id]!,
                ifAbsent: () => seeds[id]!,
              );
            }
          } catch (_) {
            failures++;
          }
        }(),
    ]);
  }
  if (seedIds.isNotEmpty && failures == seedIds.length) {
    throw StateError('Suggestion metadata is temporarily unavailable.');
  }
  return HomeReleaseTaste(
    genres: Map.unmodifiable(genres),
    excludedIds: Set.unmodifiable(excluded),
    partial:
        mappingPartial ||
        ids.partial ||
        failures > 0 ||
        lists.any((list) => list.hasFailures),
  );
});

final homeReleasesProvider = FutureProvider.autoDispose<HomeReleases>((
  ref,
) async {
  final mode = ref.watch(homeReleaseModeProvider);
  var active = true;
  ref.onDispose(() => active = false);
  if (mode == HomeReleaseMode.all) {
    return HomeReleases((await ref.watch(latestReleasesProvider.future)).items);
  }
  ref.watch(_homeReleaseTrackerRefreshProvider);
  // Register dependencies before awaiting, and never fetch private lists in
  // All releases mode. Changing modes disposes the old request's subscription.
  final client = ref.watch(catalogClientProvider);
  final idsFuture = mode == HomeReleaseMode.myLists
      ? ref.watch(latestReleaseListIdsProvider.future)
      : null;
  final tasteFuture = mode == HomeReleaseMode.suggestions
      ? ref.watch(homeReleaseTasteProvider.future)
      : null;
  final candidatesFuture = mode == HomeReleaseMode.suggestions
      ? ref.watch(latestReleasesProvider.future)
      : null;
  return withCatalogRefresh(ref, () async {
    if (idsFuture != null) {
      final ids = await idsFuture;
      if (!ids.connected) {
        return const HomeReleases(
          [],
          notice: HomeReleaseNotice.connectTracker,
          mode: HomeReleaseMode.myLists,
        );
      }
      final page = await client.latestReleases(mediaIds: ids.ids);
      return HomeReleases(
        mergeLatestReleases(
          page.items.where((item) => ids.ids.contains(item.anime.id)),
          asOf: page.asOf,
        ),
        mode: HomeReleaseMode.myLists,
        notice: ids.partial
            ? HomeReleaseNotice.partial
            : HomeReleaseNotice.none,
      );
    }
    final results = await Future.wait<Object>([
      tasteFuture!,
      candidatesFuture!,
    ]);
    final taste = results[0] as HomeReleaseTaste;
    if (taste.genres.isEmpty) {
      if (taste.partial) {
        throw StateError('Personalization is temporarily unavailable.');
      }
      return const HomeReleases(
        [],
        notice: HomeReleaseNotice.buildTaste,
        mode: HomeReleaseMode.suggestions,
      );
    }
    var page = results[1] as LatestReleasePage;
    final asOf = page.asOf;
    final candidates = [...page.items];
    for (
      var number = 2;
      active && page.hasNextPage && number <= 3 && candidates.length < 120;
      number++
    ) {
      try {
        page = await client.latestReleases(page: number, asOf: asOf);
      } catch (_) {
        // Keep valid first-page suggestions when an optional later page fails.
        return HomeReleases(
          suggestHomeReleases(candidates, taste, asOf: asOf),
          mode: HomeReleaseMode.suggestions,
          notice: HomeReleaseNotice.partial,
        );
      }
      candidates.addAll(page.items);
    }
    return HomeReleases(
      suggestHomeReleases(candidates, taste, asOf: asOf),
      mode: HomeReleaseMode.suggestions,
      notice: taste.partial
          ? HomeReleaseNotice.partial
          : HomeReleaseNotice.none,
    );
  }, releases: (result) => result.items.map((item) => item.anime.nextAiringAt));
});
