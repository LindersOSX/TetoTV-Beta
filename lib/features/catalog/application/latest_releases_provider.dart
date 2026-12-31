import 'dart:async';

import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/catalog_refresh_coordinator.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final latestReleasesProvider = FutureProvider<LatestReleasePage>(
  (ref) => withCatalogRefresh(
    ref,
    () => ref.watch(catalogClientProvider).latestReleases(),
    releases: (page) => page.items.map((entry) => entry.anime.nextAiringAt),
  ),
);

class LatestReleaseListIds {
  const LatestReleaseListIds(
    this.ids, {
    required this.connected,
    required this.partial,
  });
  final Set<int> ids;
  final bool connected;
  final bool partial;
}

/// Uses the complete tracker lists, never Home's first twenty entries.
/// No title matching and no tracker credentials in public catalog requests.
final latestReleaseListIdsProvider =
    FutureProvider.autoDispose<LatestReleaseListIds>((ref) async {
      final client = ref.watch(catalogClientProvider);
      final lists = await Future.wait([
        for (final status in TrackingListStatus.values)
          ref.watch(trackingListProvider(status).future),
      ]);
      final connected = lists.any((list) => list.attempted.isNotEmpty);
      final partial = lists.any((list) => list.hasFailures);
      if (partial &&
          lists.every((list) => list.items.isEmpty) &&
          lists.any((list) => list.allAttemptedFailed)) {
        throw StateError('Tracker lists could not be refreshed.');
      }
      final ids = <int>{}, malIds = <int>{};
      for (final list in lists) {
        for (final item in list.items) {
          final id = item.anilistId, mal = item.malId;
          if (id != null && id > 0) {
            ids.add(id);
          } else if (mal != null && mal > 0) {
            malIds.add(mal);
          }
        }
      }
      if (malIds.isNotEmpty) {
        ids.addAll(await client.releaseIdsForMalIds(malIds));
      }
      return LatestReleaseListIds(
        Set.unmodifiable(ids),
        connected: connected,
        partial: partial,
      );
    });

final latestReleasesFeedProvider = StateNotifierProvider.autoDispose
    .family<LatestReleasesController, LatestReleasesState, LatestReleaseFilter>(
      (ref, filter) {
        final client = ref.watch(catalogClientProvider);
        final list = filter.myList
            ? ref.watch(latestReleaseListIdsProvider.future)
            : null;
        late LatestReleasesController controller;
        final lease = ref
            .watch(catalogRefreshCoordinatorProvider)
            .register(() => unawaited(controller.refresh()));
        ref.onDispose(lease.dispose);
        ref.onCancel(lease.pause);
        ref.onResume(lease.resume);
        controller = LatestReleasesController(
          load: (page, asOf) async => client.latestReleases(
            page: page,
            asOf: asOf,
            kind: filter.kind,
            mediaIds: list == null ? null : (await list).ids,
          ),
          onLoading: lease.loading,
          onLoaded: (state) => lease.loaded(
            releases: state.items.map((entry) => entry.anime.nextAiringAt),
          ),
        );
        Future.microtask(controller.refresh);
        return controller;
      },
    );

class LatestReleasesState {
  const LatestReleasesState({
    this.items = const [],
    this.loading = true,
    this.loadingMore = false,
    this.failed = false,
    this.moreFailed = false,
    this.hasNextPage = false,
    this.asOf,
  });
  final List<LatestRelease> items;
  final bool loading, loadingMore, failed, moreFailed, hasNextPage;
  final DateTime? asOf;
}

/// Refreshes retain visible cards and identity-based grid focus. Old requests
/// cannot replace a new filter, append to a new snapshot, or update after exit.
class LatestReleasesController extends StateNotifier<LatestReleasesState> {
  LatestReleasesController({
    required this.load,
    this.onLoading,
    this.onLoaded,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(const LatestReleasesState());
  final Future<LatestReleasePage> Function(int page, DateTime asOf) load;
  final void Function()? onLoading;
  final void Function(LatestReleasesState)? onLoaded;
  final DateTime Function() _now;
  bool _active = true, _refreshing = false;
  int _epoch = 0, _nextPage = 2;

  Future<void> refresh() async {
    if (!_active || _refreshing) return;
    _refreshing = true;
    final epoch = ++_epoch;
    final before = state;
    onLoading?.call();
    state = LatestReleasesState(
      items: before.items,
      loading: true,
      asOf: before.asOf,
    );
    try {
      final page = await load(1, _now().toUtc());
      if (!_active || epoch != _epoch) return;
      _nextPage = 2;
      state = LatestReleasesState(
        items: mergeLatestReleases(page.items, asOf: page.asOf),
        loading: false,
        hasNextPage: page.hasNextPage,
        asOf: page.asOf,
      );
    } catch (_) {
      if (!_active || epoch != _epoch) return;
      state = LatestReleasesState(
        items: before.items,
        loading: false,
        failed: true,
        hasNextPage: before.hasNextPage,
        asOf: before.asOf,
      );
    } finally {
      _refreshing = false;
      if (_active && epoch == _epoch) onLoaded?.call(state);
    }
  }

  Future<void> loadMore() async {
    if (!_active ||
        _refreshing ||
        state.loadingMore ||
        !state.hasNextPage ||
        state.asOf == null) {
      return;
    }
    final epoch = _epoch, before = state;
    onLoading?.call();
    state = LatestReleasesState(
      items: before.items,
      loading: false,
      loadingMore: true,
      hasNextPage: true,
      asOf: before.asOf,
    );
    try {
      final page = await load(_nextPage, before.asOf!);
      if (!_active || epoch != _epoch) return;
      _nextPage++;
      state = LatestReleasesState(
        items: mergeLatestReleases([
          ...before.items,
          ...page.items,
        ], asOf: before.asOf!),
        loading: false,
        hasNextPage: page.hasNextPage && _nextPage <= 20,
        asOf: before.asOf,
      );
    } catch (_) {
      if (!_active || epoch != _epoch) return;
      state = LatestReleasesState(
        items: before.items,
        loading: false,
        moreFailed: true,
        hasNextPage: true,
        asOf: before.asOf,
      );
    } finally {
      if (_active && epoch == _epoch) onLoaded?.call(state);
    }
  }

  @override
  void dispose() {
    _active = false;
    _epoch++;
    super.dispose();
  }
}
