import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Calendar follows the complete linked lists, not Home's twenty-item shelves.
/// Watching these providers also updates airings immediately after list edits,
/// playback tracking, or an account refresh without another calendar refresh.
final calendarTrackingProvider = FutureProvider<TrackingHomeData>((ref) async {
  final lists = await Future.wait([
    ref.watch(trackingListProvider(TrackingListStatus.watching).future),
    ref.watch(trackingListProvider(TrackingListStatus.planToWatch).future),
  ]);
  if (lists.every((list) => list.allAttemptedFailed)) {
    throw StateError('The connected tracker lists could not be loaded.');
  }
  return TrackingHomeData(
    watching: lists[0].items,
    planToWatch: lists[1].items,
    completed: const [],
  );
});
