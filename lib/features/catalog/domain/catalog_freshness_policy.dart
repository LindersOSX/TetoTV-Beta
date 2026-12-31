import 'package:anime_tv/features/catalog/domain/anime_summary.dart';

const catalogRefreshInterval = Duration(minutes: 5);

DateTime nextCatalogRefresh(DateTime loadedAt, Iterable<DateTime?> releases) {
  var due = loadedAt.add(catalogRefreshInterval);
  for (final release in releases) {
    if (release != null && release.isAfter(loadedAt) && release.isBefore(due)) {
      due = release;
    }
  }
  // Rebuild date-dependent queries when a long-running session crosses midnight.
  final midnight = loadedAt.isUtc
      ? DateTime.utc(loadedAt.year, loadedAt.month, loadedAt.day + 1)
      : DateTime(loadedAt.year, loadedAt.month, loadedAt.day + 1);
  return midnight.isBefore(due) ? midnight : due;
}

Iterable<DateTime?> catalogReleaseTimes(Iterable<AnimeSummary> anime) sync* {
  for (final item in anime) {
    yield item.nextAiringAt;
    // A date-only start is a refresh cue, never proof a stream is available.
    yield item.startDate;
  }
}

/// Public catalog responses only. Limit traversal and expire cached schedules
/// at their actual next-airing boundary, not thirty minutes afterwards.
Duration catalogResponseCacheAge(Map<String, dynamic> data, DateTime now) {
  final releases = <DateTime>[];
  final pending = <Object?>[data];
  var visited = 0;
  while (pending.isNotEmpty && visited++ < 20000) {
    final value = pending.removeLast();
    if (value is Map) {
      final next = value['nextAiringEpisode'];
      final seconds = next is Map ? next['airingAt'] : null;
      if (seconds is int && seconds > 0 && seconds < 10000000000) {
        final release = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
        if (!release.isAfter(now)) return Duration.zero;
        releases.add(release);
      }
      final scheduled = value['airingAt'];
      if (value['episode'] is int &&
          scheduled is int &&
          scheduled > 0 &&
          scheduled < 10000000000) {
        releases.add(DateTime.fromMillisecondsSinceEpoch(scheduled * 1000));
      }
      pending.addAll(value.values);
    } else if (value is List) {
      pending.addAll(value);
    }
  }
  return nextCatalogRefresh(now, releases).difference(now);
}
