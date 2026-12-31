import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/catalog_refresh_coordinator.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_freshness_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'refresh deadline uses exact airtime, a five-minute cap and midnight',
    () {
      final now = DateTime.utc(2026, 10, 18, 12);
      expect(nextCatalogRefresh(now, []), now.add(catalogRefreshInterval));
      expect(
        nextCatalogRefresh(now, [now.add(const Duration(seconds: 12))]),
        now.add(const Duration(seconds: 12)),
      );
      expect(
        nextCatalogRefresh(now, [now.subtract(const Duration(seconds: 1))]),
        now.add(catalogRefreshInterval),
      );
      expect(
        nextCatalogRefresh(DateTime.utc(2026, 10, 18, 23, 59), []),
        DateTime.utc(2026, 10, 19),
      );
      expect(
        catalogResponseCacheAge({
          'Media': {
            'nextAiringEpisode': {
              'airingAt':
                  now.add(const Duration(seconds: 12)).millisecondsSinceEpoch ~/
                  1000,
            },
          },
        }, now),
        const Duration(seconds: 12),
      );
      expect(
        catalogResponseCacheAge({
          'Media': {
            'nextAiringEpisode': {
              'airingAt': now.millisecondsSinceEpoch ~/ 1000,
            },
          },
        }, now),
        Duration.zero,
      );
    },
  );

  testWidgets(
    'unobserved provider families do not poll and catch up when reopened',
    (tester) async {
      var now = DateTime.utc(2026, 10, 18, 12);
      final coordinator = CatalogRefreshCoordinator(now: () => now);
      final client = _ReleaseClient(release: now.add(const Duration(days: 1)));
      final container = ProviderContainer(
        overrides: [
          catalogRefreshCoordinatorProvider.overrideWithValue(coordinator),
          catalogClientProvider.overrideWithValue(client),
        ],
      );
      var subscription = container.listen(animeDetailsProvider(1), (_, _) {});
      await tester.pump();
      expect(client.detailsRequests, 1);
      subscription.close();
      await tester.pump();
      now = now.add(const Duration(hours: 1));
      await tester.pump(const Duration(hours: 1));
      expect(client.detailsRequests, 1);
      subscription = container.listen(animeDetailsProvider(1), (_, _) {});
      await tester.pump(const Duration(milliseconds: 1));
      expect(client.detailsRequests, 2);
      subscription.close();
      container.dispose();
      coordinator.dispose();
    },
  );

  testWidgets(
    'lease pauses offscreen and refreshes once after sleep, with no overlap',
    (tester) async {
      var now = DateTime.utc(2026, 10, 18, 12);
      final coordinator = CatalogRefreshCoordinator(now: () => now);
      var refreshes = 0;
      final lease = coordinator.register(() => refreshes++);
      lease.loaded(releases: [now.add(const Duration(seconds: 10))]);
      coordinator.setForeground(false);
      now = now.add(const Duration(hours: 8));
      await tester.pump(const Duration(hours: 8));
      expect(refreshes, 0);
      coordinator.setForeground(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(refreshes, 1);
      // Until the new request completes there must not be another invalidation.
      now = now.add(const Duration(minutes: 10));
      await tester.pump(const Duration(minutes: 10));
      expect(refreshes, 1);
      lease.loaded();
      lease.pause();
      now = now.add(catalogRefreshInterval);
      await tester.pump(catalogRefreshInterval);
      expect(refreshes, 1);
      lease.resume();
      await tester.pump(const Duration(milliseconds: 1));
      expect(refreshes, 2);
      lease.dispose();
      coordinator.dispose();
    },
  );

  testWidgets(
    'airtime updates observed shelves and details without restarting or moving focus',
    (tester) async {
      var now = DateTime.utc(2026, 10, 18, 12);
      final coordinator = CatalogRefreshCoordinator(now: () => now);
      final client = _ReleaseClient(
        release: now.add(const Duration(seconds: 10)),
      );
      final container = ProviderContainer(
        overrides: [
          catalogRefreshCoordinatorProvider.overrideWithValue(coordinator),
          catalogClientProvider.overrideWithValue(client),
        ],
      );
      final focus = FocusNode();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: CatalogRefreshScope(
              child: Consumer(
                builder: (context, ref, _) {
                  final shelf = ref.watch(seasonalAnimeProvider).valueOrNull;
                  final details = ref
                      .watch(animeDetailsProvider(1))
                      .valueOrNull;
                  return Column(
                    children: [
                      Text(
                        'Shelf ${shelf?.first.nextAiringEpisode} Details ${details?.nextAiringEpisode}',
                      ),
                      TextButton(
                        focusNode: focus,
                        onPressed: () {},
                        child: const Text('Keep focus'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Shelf 2 Details 2'), findsOneWidget);
      focus.requestFocus();
      await tester.pump();
      now = now.add(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('Shelf 3 Details 3'), findsOneWidget);
      expect(client.detailsRequests, 2);
      expect(client.seasonalRequests, 2);
      expect(focus.hasFocus, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(hours: 8));
      await tester.pump(const Duration(hours: 8));
      expect(client.detailsRequests, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(client.detailsRequests, 3);
      expect(client.seasonalRequests, 3);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      coordinator.dispose();
      focus.dispose();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );
}

class _ReleaseClient extends AniListCatalogClient {
  _ReleaseClient({required this.release});
  final DateTime release;
  int detailsRequests = 0;
  int seasonalRequests = 0;
  AnimeSummary _anime(int requests) => AnimeSummary(
    id: 1,
    title: 'Release fixture',
    description: '',
    episodes: 12,
    score: 8,
    status: 'RELEASING',
    nextAiringEpisode: requests == 1 ? 2 : 3,
    nextAiringAt: requests == 1
        ? release
        : release.add(const Duration(days: 7)),
  );
  @override
  Future<AnimeSummary> details(int id) async => _anime(++detailsRequests);
  @override
  Future<List<AnimeSummary>> seasonal({DateTime? now, int page = 1}) async => [
    _anime(++seasonalRequests),
  ];
}
