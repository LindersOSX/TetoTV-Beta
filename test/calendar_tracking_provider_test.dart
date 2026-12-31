import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/catalog/application/calendar_tracking_provider.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

HomeTrackedAnime _planned(int id, TrackingProvider provider) =>
    HomeTrackedAnime(
      tracked: TrackedAnime(
        mediaId: id,
        title: 'Planned $id',
        status: TrackingListStatus.planToWatch,
        progress: 0,
      ),
      provider: provider,
      anilistId: id,
      coverImageUrl: null,
    );

void main() {
  test(
    'calendar includes Planning beyond Home limits from all trackers',
    () async {
      final planned = [
        for (var id = 1; id <= 80; id++)
          _planned(id, TrackingProvider.values[(id - 1) % 4]),
      ];
      final container = ProviderContainer(
        overrides: [
          trackingListProvider(
            TrackingListStatus.watching,
          ).overrideWith((_) async => const TrackingListResult(items: [])),
          trackingListProvider(
            TrackingListStatus.planToWatch,
          ).overrideWith((_) async => TrackingListResult(items: planned)),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(calendarTrackingProvider.future);
      expect(result.planToWatch, hasLength(80));
      expect(result.planToWatch.last.anilistId, 80);
      expect(result.completed, isEmpty);
    },
  );

  test(
    'list changes automatically refresh the followed calendar titles',
    () async {
      var planned = [_planned(42, TrackingProvider.myAnimeList)];
      final container = ProviderContainer(
        overrides: [
          trackingListProvider(
            TrackingListStatus.watching,
          ).overrideWith((_) async => const TrackingListResult(items: [])),
          trackingListProvider(
            TrackingListStatus.planToWatch,
          ).overrideWith((_) async => TrackingListResult(items: planned)),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        calendarTrackingProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      expect(
        (await container.read(calendarTrackingProvider.future)).planToWatch,
        hasLength(1),
      );
      planned = [...planned, _planned(43, TrackingProvider.anilist)];
      container.invalidate(
        trackingListProvider(TrackingListStatus.planToWatch),
      );
      expect(
        (await container.read(calendarTrackingProvider.future)).planToWatch,
        hasLength(2),
      );
    },
  );
}
