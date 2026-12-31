import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Uses the full Watching list, never playback checkpoints or local dismissals.
final trackerWatchingShelfProvider =
    Provider.autoDispose<AsyncValue<List<TrackerWatchingEntry>>>((ref) {
      return ref
          .watch(trackingListProvider(TrackingListStatus.watching))
          .whenData((result) => trackerWatchingEntries(result.items));
    });

/// An exact ID crosswalk, shared by mounted artwork and the open action.
final trackerWatchingAniListIdProvider = FutureProvider.autoDispose
    .family<int?, int>(
      (ref, malId) => ref.watch(catalogClientProvider).anilistIdForMal(malId),
    );

class TrackerWatchingEntry {
  const TrackerWatchingEntry(this.items);

  final List<HomeTrackedAnime> items;
  HomeTrackedAnime get primary => items.reduce(
    (left, right) =>
        right.tracked.progress > left.tracked.progress ? right : left,
  );
  int? get anilistId => items
      .map((item) => item.anilistId)
      .whereType<int>()
      .where((id) => id > 0)
      .firstOrNull;
  int? get malId => items
      .map((item) => item.malId)
      .whereType<int>()
      .where((id) => id > 0)
      .firstOrNull;
  int get completedEpisodes => primary.tracked.progress.clamp(0, 100000);
  int? get totalEpisodes => items
      .map((item) => item.tracked.totalEpisodes)
      .whereType<int>()
      .where((value) => value > 0)
      .firstOrNull;
  int? get nextEpisode =>
      totalEpisodes != null && completedEpisodes >= totalEpisodes!
      ? null
      : completedEpisodes + 1;
}

List<TrackerWatchingEntry> trackerWatchingEntries(
  Iterable<HomeTrackedAnime> source,
) {
  final groups = <List<HomeTrackedAnime>>[];
  for (final item in source) {
    if (item.tracked.status != TrackingListStatus.watching) continue;
    bool matches(HomeTrackedAnime other) =>
        (item.anilistId != null &&
            item.anilistId! > 0 &&
            item.anilistId == other.anilistId) ||
        (item.malId != null && item.malId! > 0 && item.malId == other.malId) ||
        (item.provider == other.provider &&
            item.tracked.mediaId == other.tracked.mediaId);
    // Merge every matching group, including an entry that bridges two IDs.
    final matching = groups.where((group) => group.any(matches)).toList();
    final merged = <HomeTrackedAnime>[
      item,
      ...matching.expand((group) => group),
    ];
    groups.removeWhere(matching.contains);
    groups.add(merged);
  }
  final entries = groups
      .map((group) => TrackerWatchingEntry(List.unmodifiable(group)))
      .where((entry) => entry.nextEpisode != null)
      .toList();
  entries.sort((left, right) {
    final leftDate = left.primary.tracked.updatedAt;
    final rightDate = right.primary.tracked.updatedAt;
    final byDate = leftDate == null
        ? (rightDate == null ? 0 : 1)
        : rightDate == null
        ? -1
        : rightDate.compareTo(leftDate);
    return byDate != 0
        ? byDate
        : left.primary.tracked.title.toLowerCase().compareTo(
            right.primary.tracked.title.toLowerCase(),
          );
  });
  return List.unmodifiable(entries);
}
