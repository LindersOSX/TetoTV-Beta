import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/manga/application/manga_tracking_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MangaReadingShelfData {
  const MangaReadingShelfData({
    this.items = const [],
    this.errors = const {},
    this.hasMore = false,
  });
  final List<MangaTrackerReadingItem> items;
  final Map<TrackingProvider, String> errors;
  final bool hasMore;
}

final mangaReadingShelfProvider = FutureProvider.autoDispose
    .family<MangaReadingShelfData, int>((ref, maximum) async {
      final available = ref.watch(mangaFeatureAvailableProvider);
      final accounts = ref.watch(trackingAccountsControllerProvider);
      final ownerFuture = ref.watch(mangaOwnerKeyProvider.future);
      if (!available ||
          !accounts.isConnected(TrackingProvider.anilist) &&
              !accounts.isConnected(TrackingProvider.myAnimeList)) {
        return const MangaReadingShelfData();
      }
      final controller = ref.watch(mangaTrackingControllerProvider);
      final owner = await ownerFuture;
      final items = <MangaTrackerReadingItem>[];
      final errors = <TrackingProvider, String>{};
      var hasMore = false;
      for (final provider in [
        TrackingProvider.anilist,
        TrackingProvider.myAnimeList,
      ]) {
        if (!accounts.isConnected(provider)) continue;
        try {
          final result = await controller.readingList(
            provider,
            maximum: maximum,
          );
          if (await ref.read(mangaOwnerKeyProvider.future) != owner) {
            throw StateError('Profile changed.');
          }
          items.addAll(result.items);
          hasMore = hasMore || result.hasMore;
        } catch (_) {
          errors[provider] =
              'Reading list unavailable. Reconnect the account or refresh to retry.';
        }
      }
      return MangaReadingShelfData(
        items: List.unmodifiable(items),
        errors: Map.unmodifiable(errors),
        hasMore: hasMore,
      );
    });
