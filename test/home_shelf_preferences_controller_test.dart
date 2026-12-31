import 'dart:async';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'unlinked default shows Continue Watching, linked default shows My List',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final controller = HomeShelfPreferencesController(
        const FlutterSecureStorage(),
      );
      addTearDown(controller.dispose);
      await controller.setTrackerLinked(false);
      expect(controller.state, contains(HomeShelf.tracking));
      expect(controller.state, isNot(contains(HomeShelf.trackerWatching)));
      await controller.toggle(HomeShelf.history);
      await controller.setTrackerLinked(true);
      expect(controller.state, isNot(contains(HomeShelf.tracking)));
      expect(controller.state, contains(HomeShelf.trackerWatching));
      expect(controller.state, isNot(contains(HomeShelf.history)));
      await controller.setTrackerLinked(false);
      expect(controller.state, contains(HomeShelf.tracking));
      expect(controller.state, isNot(contains(HomeShelf.trackerWatching)));
      expect(controller.state, isNot(contains(HomeShelf.history)));
    },
  );

  test(
    'users can enable both resume shelves and retain them after restart',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = HomeShelfPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.setTrackerLinked(true);
      await controller.toggle(HomeShelf.tracking);
      expect(
        controller.state,
        containsAll([HomeShelf.tracking, HomeShelf.trackerWatching]),
      );
      final restored = HomeShelfPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.setTrackerLinked(true);
      expect(
        restored.state,
        containsAll([HomeShelf.tracking, HomeShelf.trackerWatching]),
      );
      await restored.setTrackerLinked(false);
      await restored.setTrackerLinked(true);
      expect(
        restored.state,
        containsAll([HomeShelf.tracking, HomeShelf.trackerWatching]),
      );
    },
  );

  for (final linked in [false, true]) {
    test(
      'explicit resume disable survives account changes and restart (linked=$linked)',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        const storage = FlutterSecureStorage();
        final controller = HomeShelfPreferencesController(storage);
        addTearDown(controller.dispose);
        await controller.setTrackerLinked(linked);
        await controller.toggle(
          linked ? HomeShelf.trackerWatching : HomeShelf.tracking,
        );
        final restored = HomeShelfPreferencesController(storage);
        addTearDown(restored.dispose);
        await restored.setTrackerLinked(!linked);
        expect(restored.state, isNot(contains(HomeShelf.tracking)));
        expect(restored.state, isNot(contains(HomeShelf.trackerWatching)));
      },
    );
  }

  test(
    'reset restores automatic defaults for the current account linkage',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = HomeShelfPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.setTrackerLinked(true);
      await controller.toggle(HomeShelf.tracking);
      await controller.toggle(HomeShelf.history);
      await controller.reset();
      expect(controller.state, isNot(contains(HomeShelf.tracking)));
      expect(controller.state, contains(HomeShelf.trackerWatching));
      expect(controller.state, contains(HomeShelf.history));
      expect(
        await storage.read(key: homeResumeShelvesManualStorageKey),
        isNull,
      );
      final restored = HomeShelfPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.setTrackerLinked(false);
      expect(restored.state, contains(HomeShelf.tracking));
      expect(restored.state, isNot(contains(HomeShelf.trackerWatching)));
    },
  );

  test('manual resume choice wins against a delayed preference load', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final pending = Completer<String?>();
    final controller = HomeShelfPreferencesController(
      const FlutterSecureStorage(),
      readValue: (_) => pending.future,
    );
    addTearDown(controller.dispose);
    final linkage = controller.setTrackerLinked(true);
    await controller.toggle(HomeShelf.trackerWatching);
    pending.complete(HomeShelf.values.map((shelf) => shelf.name).join(','));
    await linkage;
    expect(controller.state, contains(HomeShelf.tracking));
    expect(controller.state, isNot(contains(HomeShelf.trackerWatching)));
  });

  test('an intentionally empty shelf set stays empty after restart', () async {
    FlutterSecureStorage.setMockInitialValues({
      'home_shelves_v3': '',
      homeResumeShelvesManualStorageKey: 'true',
    });
    final controller = HomeShelfPreferencesController(
      const FlutterSecureStorage(),
    );
    addTearDown(controller.dispose);
    await controller.setTrackerLinked(true);
    expect(controller.state, isEmpty);
    await controller.setTrackerLinked(false);
    expect(controller.state, isEmpty);
  });

  test(
    'disposing during linkage storage loading does not publish stale state',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final pending = Completer<String?>();
      final controller = HomeShelfPreferencesController(
        const FlutterSecureStorage(),
        readValue: (_) => pending.future,
      );
      final loading = controller.setTrackerLinked(true);
      controller.dispose();
      pending.complete('tracking');
      await loading;
    },
  );

  for (final tracker in TrackingProvider.values) {
    test(
      '${tracker.displayName} credential counts as linked even with an offline account',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          tracker.tokenStorageKey: 'test-token',
        });
        final container = ProviderContainer(
          overrides: [
            trackingAccountsControllerProvider.overrideWith(
              _OfflineAccounts.new,
            ),
          ],
        );
        addTearDown(container.dispose);
        expect(
          await container.read(homeHasLinkedTrackerProvider.future),
          isTrue,
        );
      },
    );
  }

  test(
    'account changes update automatic shelves without overwriting manual choices',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          trackingAccountsControllerProvider.overrideWith(_OfflineAccounts.new),
        ],
      );
      addTearDown(container.dispose);
      container.listen(homeShelfPreferencesProvider, (_, _) {});
      final controller = container.read(homeShelfPreferencesProvider.notifier);
      Future<void> settle() async {
        await container.read(homeHasLinkedTrackerProvider.future);
        await controller.load();
        await Future<void>.delayed(Duration.zero);
      }

      await settle();
      expect(controller.state, contains(HomeShelf.tracking));
      expect(controller.state, isNot(contains(HomeShelf.trackerWatching)));
      final accounts =
          container.read(trackingAccountsControllerProvider.notifier)
              as _OfflineAccounts;
      await storage.write(
        key: TrackingProvider.kitsu.tokenStorageKey,
        value: 'test-token',
      );
      accounts.signal();
      await settle();
      expect(controller.state, isNot(contains(HomeShelf.tracking)));
      expect(controller.state, contains(HomeShelf.trackerWatching));
      await controller.toggle(HomeShelf.tracking);
      await storage.delete(key: TrackingProvider.kitsu.tokenStorageKey);
      accounts.signal();
      await settle();
      expect(
        controller.state,
        containsAll([HomeShelf.tracking, HomeShelf.trackerWatching]),
      );
    },
  );

  test('Home shelf visibility and order persist independently', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final visibility = HomeShelfPreferencesController(storage);
    final order = HomeShelfOrderController(storage);

    await visibility.toggle(HomeShelf.history);
    await order.move(HomeShelf.tracking, 2);

    final restoredVisibility = HomeShelfPreferencesController(storage);
    final restoredOrder = HomeShelfOrderController(storage);
    await restoredVisibility.load();
    await restoredOrder.load();

    expect(restoredVisibility.state, isNot(contains(HomeShelf.history)));
    expect(restoredOrder.state.take(3), [
      HomeShelf.trackerWatching,
      HomeShelf.history,
      HomeShelf.tracking,
    ]);
  });

  test(
    'legacy shelf choices keep the previously fixed release shelf',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'home_shelves_v1': 'tracking,trending',
      });
      final controller = HomeShelfPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state, contains(HomeShelf.tracking));
      expect(controller.state, contains(HomeShelf.trending));
      expect(controller.state, contains(HomeShelf.recentlyReleased));
      expect(controller.state, isNot(contains(HomeShelf.history)));
    },
  );

  test('new shelves are appended when restoring an older order', () async {
    FlutterSecureStorage.setMockInitialValues({
      'home_shelf_order_v1': 'trending,tracking',
    });
    final controller = HomeShelfOrderController(const FlutterSecureStorage());

    await controller.load();

    expect(controller.state.take(2), [HomeShelf.trending, HomeShelf.tracking]);
    expect(controller.state.toSet(), HomeShelf.values.toSet());
  });

  test('a shelf toggle made during load is never overwritten', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final readCompleter = Completer<String?>();
    var reads = 0;
    final controller = HomeShelfPreferencesController(
      const FlutterSecureStorage(),
      readValue: (_) {
        reads++;
        return readCompleter.future;
      },
    );

    final firstLoad = controller.load();
    final duplicateLoad = controller.load();
    await controller.toggle(HomeShelf.history);
    readCompleter.complete(
      HomeShelf.values.map((shelf) => shelf.name).join(','),
    );
    await Future.wait([firstLoad, duplicateLoad]);

    expect(reads, 1, reason: 'simultaneous loads should be coalesced');
    expect(controller.state, isNot(contains(HomeShelf.history)));
  });

  test('a shelf move made during load is never overwritten', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final readCompleter = Completer<String?>();
    final controller = HomeShelfOrderController(
      const FlutterSecureStorage(),
      readValue: (_) => readCompleter.future,
    );

    final load = controller.load();
    await controller.move(HomeShelf.tracking, 1);
    readCompleter.complete('trending,tracking');
    await load;

    expect(controller.state.take(2), [
      HomeShelf.trackerWatching,
      HomeShelf.tracking,
    ]);
  });

  test(
    'v2 upgrades enable My List once, preserving an explicit later disable',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'home_shelves_v2': 'tracking,trending',
      });
      const storage = FlutterSecureStorage();
      final controller = HomeShelfPreferencesController(storage);
      await controller.load();
      expect(controller.state, {
        HomeShelf.tracking,
        HomeShelf.trending,
        HomeShelf.trackerWatching,
      });
      await controller.toggle(HomeShelf.trackerWatching);
      final restored = HomeShelfPreferencesController(storage);
      await restored.load();
      expect(restored.state, {HomeShelf.tracking, HomeShelf.trending});
    },
  );
}

class _OfflineAccounts extends TrackingAccountsController {
  _OfflineAccounts(Ref ref)
    : super(ref, TrackingTokenService(const FlutterSecureStorage())) {
    signal();
  }

  void signal() {
    state = TrackingAccountsState(
      errors: {
        for (final provider in TrackingProvider.values) provider: 'Offline',
      },
    );
  }

  @override
  Future<void> load() async {}
}
