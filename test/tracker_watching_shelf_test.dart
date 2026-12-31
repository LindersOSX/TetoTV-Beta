import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/home/application/tracker_watching_shelf_provider.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Watching selects next completed episode, including zero progress', () {
    final entries = trackerWatchingEntries([
      _item(progress: 0),
      _item(ani: 2, progress: 5),
    ]);
    expect(entries.map((entry) => entry.nextEpisode), [1, 6]);
  });
  test(
    'all four trackers merge by stable IDs, taking highest remote progress',
    () {
      final entries = trackerWatchingEntries([
        _item(provider: TrackingProvider.anilist, ani: 1, progress: 3),
        _item(
          provider: TrackingProvider.myAnimeList,
          ani: null,
          mal: 10,
          progress: 6,
        ),
        _item(provider: TrackingProvider.kitsu, ani: 1, mal: 10, progress: 4),
        _item(
          provider: TrackingProvider.simkl,
          ani: null,
          mal: 10,
          progress: 5,
        ),
      ]);
      expect(entries, hasLength(1));
      expect(entries.single.items, hasLength(4));
      expect(entries.single.anilistId, 1);
      expect(entries.single.malId, 10);
      expect(entries.single.completedEpisodes, 6);
      expect(entries.single.nextEpisode, 7);
    },
  );
  test('identical titles are not guessed to be the same series', () {
    expect(
      trackerWatchingEntries([_item(ani: 1), _item(ani: 2)]),
      hasLength(2),
    );
  });
  test(
    'completed, planned, and caught-up finite series have no next episode',
    () {
      expect(
        trackerWatchingEntries([
          _item(ani: 1, status: TrackingListStatus.completed),
          _item(ani: 2, status: TrackingListStatus.planToWatch),
          _item(ani: 3, progress: 12),
          _item(ani: 4, progress: 20),
        ]),
        isEmpty,
      );
    },
  );
  test('unknown episode totals and negative progress stay safe', () {
    final entries = trackerWatchingEntries([_item(progress: -1, total: null)]);
    expect(entries.single.nextEpisode, 1);
    expect(entries.single.totalEpisodes, isNull);
  });
  test(
    'recent tracker updates sort first and lists are not capped at twenty',
    () {
      final entries = trackerWatchingEntries([
        for (var id = 1; id <= 30; id++)
          _item(ani: id, date: DateTime.utc(2026, 10, id)),
      ]);
      expect(entries, hasLength(30));
      expect(entries.first.anilistId, 30);
    },
  );
}

HomeTrackedAnime _item({
  TrackingProvider provider = TrackingProvider.anilist,
  int? ani = 1,
  int? mal,
  int progress = 1,
  int? total = 12,
  TrackingListStatus status = TrackingListStatus.watching,
  DateTime? date,
}) => HomeTrackedAnime(
  coverImageUrl: null,
  provider: provider,
  anilistId: ani,
  malId: mal,
  tracked: TrackedAnime(
    mediaId: ani ?? mal ?? 77,
    title: 'Same title',
    status: status,
    progress: progress,
    totalEpisodes: total,
    updatedAt: date,
  ),
);
