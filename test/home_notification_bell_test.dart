import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:anime_tv/core/notifications/app_notification.dart';
import 'package:anime_tv/core/notifications/app_notification_controller.dart';
import 'package:anime_tv/core/notifications/app_notification_store.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);

  for (final display in [const Size(360, 720), const Size(1280, 720)]) {
    testWidgets('download notification wraps and queues Install at $display', (
      tester,
    ) async {
      tester.view.physicalSize = display;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notifications = AppNotificationController(
        _MemoryNotificationStore([_notice()]),
      );
      await notifications.load();
      final initial = _readyUpdateState();
      final release = initial.release!;
      final completeNote =
          '${List.filled(5, 'Caption placement and update notifications are improved.').join(' ')} This final sentence stays readable.';
      final updates = _TestAppUpdateController(
        initial.copyWith(
          phase: AppUpdatePhase.downloading,
          progress: .42,
          downloadedPath: null,
          release: AppReleaseInfo(
            tagName: release.tagName,
            version: release.version,
            name: release.name,
            androidVersionCode: release.androidVersionCode,
            asset: release.asset,
            notes: '## Highlights\n- $completeNote',
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appNotificationControllerProvider.overrideWith(
              (_) => notifications,
            ),
            appUpdateControllerProvider.overrideWith((_) => updates),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => RepaintBoundary(
              key: ValueKey('notification-capture'),
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
            ),
            home: const Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: TetoNotificationBell(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TetoNotificationBell));
      await tester.pumpAndSettle();
      final note = tester.widget<Text>(find.text(completeNote));
      expect(note.maxLines, isNull);
      expect(note.overflow, isNot(TextOverflow.ellipsis));
      final install = find.byKey(
        ValueKey('notification-action-${_notice().id}'),
      );
      await tester.ensureVisible(install);
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(install));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(updates.state.installWhenReady, isTrue);
      expect(updates.installCalls, 0);
      await tester.tap(find.byType(TetoNotificationBell));
      await tester.pumpAndSettle();
      final cancel = find.text('Cancel queued install');
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      final cancelText = tester.widget<Text>(cancel);
      expect(cancelText.maxLines, isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('notification-capture')),
        'notification-queued-${display.width.toInt()}',
      );
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(updates.state.installWhenReady, isFalse);
      expect(updates.installCalls, 0);
      expect(notifications.state.unreadCount, 1);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('bell caps the visible badge but announces the exact count', (
    tester,
  ) async {
    final notifications = AppNotificationController(
      _MemoryNotificationStore([
        for (var index = 0; index < 100; index++)
          AppNotification(
            id: 'app-update:beta:${410042 + index}',
            kind: AppNotificationKind.appUpdate,
            title: 'TetoTV update ${index + 1}',
            body: 'Update available.',
            action: AppNotificationAction.openAppUpdates,
            createdAtUtc: DateTime.utc(
              2026,
              9,
              2,
            ).add(Duration(minutes: index)),
            targetVersion: '2.0.${65 + index}',
            targetVersionCode: 410042 + index,
            targetChannel: 'beta',
          ),
      ]),
    );
    await notifications.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: TetoNotificationBell()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('99+'), findsOneWidget);
    final semantics = tester.widget<Semantics>(
      find.byKey(const ValueKey('notification-bell-semantics')),
    );
    expect(
      semantics.properties.label,
      'Notifications, 100 unread notifications',
    );

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('update panel stays live, closes safely, and installs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _MemoryNotificationStore([_notice()]);
    final notifications = AppNotificationController(store);
    await notifications.load();
    final updates = _TestAppUpdateController(_readyUpdateState());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
          appUpdateControllerProvider.overrideWith((_) => updates),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: TetoNotificationBell(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byType(TetoNotificationBell)),
      const Size.square(52),
    );
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('notification-menu-surface')),
      findsOneWidget,
    );
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
    final installFocus = tester
        .widget<FocusableActionDetector>(
          find.descendant(
            of: find.byKey(ValueKey('notification-action-${_notice().id}')),
            matching: find.byType(FocusableActionDetector),
          ),
        )
        .focusNode!;
    final dismissFocus = tester
        .widget<FocusableActionDetector>(
          find.descendant(
            of: find.byKey(ValueKey('notification-dismiss-${_notice().id}')),
            matching: find.byType(FocusableActionDetector),
          ),
        )
        .focusNode!;
    expect(installFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(dismissFocus.hasFocus, isTrue);
    expect(
      notifications.state.unreadCount,
      1,
      reason: 'Opening the inbox must not dismiss its messages.',
    );

    updates.setTestState(
      _readyUpdateState().copyWith(
        phase: AppUpdatePhase.downloading,
        progress: .42,
        message: 'Downloading update…',
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('notification-update-progress')),
      findsOneWidget,
    );
    expect(find.text('Downloading update…'), findsOneWidget);

    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('notification-menu-surface')),
      findsOneWidget,
    );
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('notification-menu-surface')),
      findsNothing,
    );

    updates.setTestState(_readyUpdateState());
    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(
      updates.installCalls,
      1,
      reason:
          'requests=${updates.installRequestCalls} phase=${updates.state.phase} channel=${updates.state.updateChannel} current=${updates.state.currentVersion} path=${updates.state.downloadedPath}',
    );

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty inbox can manually check for updates', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notifications = AppNotificationController(
      _MemoryNotificationStore(const []),
    );
    await notifications.load();
    final updates = _TestAppUpdateController(
      const AppUpdateState(loaded: true, phase: AppUpdatePhase.idle),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
          appUpdateControllerProvider.overrideWith((_) => updates),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: TetoNotificationBell(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('notification-unread-badge')),
      findsNothing,
    );
    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    expect(find.text('You\'re all caught up'), findsOneWidget);
    expect(
      tester.widget(find.byKey(const ValueKey('notification-empty-state'))),
      isA<Padding>(),
      reason: 'An empty inbox does not add another card inside the dialog.',
    );
    await tester.tap(find.byKey(const ValueKey('notification-empty-check')));
    await tester.pumpAndSettle();
    expect(updates.checkCalls, 1);
    expect(updates.lastAutomatic, isFalse);
    expect(updates.lastLaunchInstaller, isFalse);

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('announcement renders as a notice without an update action', (
    tester,
  ) async {
    final notifications = AppNotificationController(
      _MemoryNotificationStore([
        AppNotification(
          id: 'app-announcement:${List.filled(64, 'a').join()}',
          kind: AppNotificationKind.announcement,
          title: 'TetoTV announcement',
          body: 'Maintenance is complete.',
          action: AppNotificationAction.none,
          createdAtUtc: DateTime.now().toUtc(),
        ),
      ]),
    );
    await notifications.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: TetoNotificationBell()),
        ),
      ),
    );
    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();

    expect(find.text('TetoTV announcement'), findsOneWidget);
    expect(find.text('Maintenance is complete.'), findsOneWidget);
    expect(find.text('NOTICE'), findsOneWidget);
    expect(find.text('Check'), findsNothing);
    expect(find.text('Install'), findsNothing);
  });

  testWidgets('activating a message durably dismisses it from the inbox', (
    tester,
  ) async {
    final announcement = _announcement('a', 'Tap to dismiss me.');
    final store = _MemoryNotificationStore([announcement]);
    final notifications = AppNotificationController(store);
    await notifications.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: TetoNotificationBell()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('notification-dismiss-${announcement.id}')),
    );
    await tester.pumpAndSettle();

    expect(notifications.state.unreadCount, 0);
    expect(notifications.state.inboxItems, isEmpty);
    expect(
      find.byKey(const ValueKey('notification-menu-surface')),
      findsNothing,
    );

    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    expect(find.text('You\'re all caught up'), findsOneWidget);
    expect(find.text('Tap to dismiss me.'), findsNothing);
  });

  testWidgets('tapping update copy dismisses it without hijacking Install', (
    tester,
  ) async {
    final notice = _notice();
    final store = _MemoryNotificationStore([notice]);
    final notifications = AppNotificationController(store);
    await notifications.load();
    final updates = _TestAppUpdateController(_readyUpdateState());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
          appUpdateControllerProvider.overrideWith((_) => updates),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: TetoNotificationBell()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();
    expect(find.text('Install'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('notification-message-${notice.id}')));
    await tester.pumpAndSettle();

    expect(updates.installCalls, 0);
    expect(notifications.state.inboxItems, isEmpty);
  });

  testWidgets('announcement cards stay D-pad focusable in a mixed inbox', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final first = _announcement('a', 'First announcement.');
    final second = _announcement('b', 'Second announcement.');
    final notifications = AppNotificationController(
      _MemoryNotificationStore([first, second, _notice()]),
    );
    await notifications.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appNotificationControllerProvider.overrideWith((_) => notifications),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: TetoNotificationBell(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TetoNotificationBell));
    await tester.pumpAndSettle();

    FocusableActionDetector detectorFor(String id) =>
        tester.widget<FocusableActionDetector>(
          find.ancestor(
            of: find.byKey(ValueKey('notification-item-$id')),
            matching: find.byType(FocusableActionDetector),
          ),
        );

    expect(detectorFor(first.id).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(detectorFor(second.id).focusNode?.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'open bell and badge expire announcements without network access',
    (tester) async {
      var now = DateTime.utc(2026, 10, 1, 12);
      final announcement = _announcement(
        'a',
        'This notice expires while the inbox is open.',
        createdAtUtc: now
            .subtract(appAnnouncementInboxLifetime)
            .add(const Duration(seconds: 1)),
      );
      final store = _MemoryNotificationStore([announcement]);
      final notifications = AppNotificationController(store, clock: () => now);
      addTearDown(() {
        if (notifications.mounted) notifications.dispose();
      });
      notifications.startExpiryMaintenance();
      await notifications.load();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appNotificationControllerProvider.overrideWith(
              (_) => notifications,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: TetoNotificationBell()),
          ),
        ),
      );
      await tester.tap(find.byType(TetoNotificationBell));
      await tester.pumpAndSettle();
      expect(find.text(announcement.body), findsOneWidget);
      expect(
        find.byKey(const ValueKey('notification-unread-badge')),
        findsOneWidget,
      );

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(announcement.body), findsNothing);
      expect(find.text('You\'re all caught up'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('notification-unread-badge')),
        findsNothing,
      );
      expect((await store.load()).single.readAtUtc, now);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('expiry pauses in background and rechecks locally on resume', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 10, 1, 12);
    final announcement = _announcement(
      'a',
      'Expires while the TV is suspended.',
      createdAtUtc: now
          .subtract(appAnnouncementInboxLifetime)
          .add(const Duration(seconds: 5)),
    );
    final store = _MemoryNotificationStore([announcement, _notice()]);
    final notifications = AppNotificationController(store, clock: () => now);
    addTearDown(() {
      if (notifications.mounted) notifications.dispose();
    });
    notifications.startExpiryMaintenance();
    await notifications.load();
    expect(notifications.state.unreadCount, 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    expect(notifications.state.unreadCount, 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(notifications.state.unreadCount, 1);
    expect(
      notifications.state.inboxItems.single.kind,
      AppNotificationKind.appUpdate,
    );
    expect((await store.load()).first.readAtUtc, now);
  });

  testWidgets('disposing notification maintenance cancels its expiry timer', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 10, 1, 12);
    final announcement = _announcement(
      'a',
      'No callbacks after disposal.',
      createdAtUtc: now
          .subtract(appAnnouncementInboxLifetime)
          .add(const Duration(seconds: 1)),
    );
    final store = _MemoryNotificationStore([announcement]);
    final notifications = AppNotificationController(store, clock: () => now);
    notifications.startExpiryMaintenance();
    await notifications.load();
    notifications.dispose();
    now = now.add(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    expect((await store.load()).single.isRead, isFalse);
    expect(tester.takeException(), isNull);
  });
}

AppNotification _announcement(
  String hashCharacter,
  String body, {
  DateTime? createdAtUtc,
}) => AppNotification(
  id: 'app-announcement:${List.filled(64, hashCharacter).join()}',
  kind: AppNotificationKind.announcement,
  title: 'TetoTV announcement',
  body: body,
  action: AppNotificationAction.none,
  createdAtUtc: createdAtUtc ?? DateTime.now().toUtc(),
);

AppNotification _notice() => AppNotification(
  id: 'app-update:beta:410042',
  kind: AppNotificationKind.appUpdate,
  title: 'TetoTV 2.0.65 Beta is available',
  body: 'A new Beta update is ready to install from TetoTV settings.',
  action: AppNotificationAction.openAppUpdates,
  createdAtUtc: DateTime.utc(2026, 9, 2),
  targetVersion: '2.0.65',
  targetVersionCode: 410042,
  targetChannel: 'beta',
);

AppUpdateState _readyUpdateState() => AppUpdateState(
  loaded: true,
  phase: AppUpdatePhase.ready,
  currentVersion: '2.0.64+410041',
  latestVersion: '2.0.65',
  downloadedPath: 'C:/tests/TetoTV-v2.0.65-universal.apk',
  updateChannel: AppUpdateChannel.beta,
  message: 'TetoTV 2.0.65 Beta is ready to install.',
  release: AppReleaseInfo(
    tagName: 'v2.0.65',
    version: '2.0.65',
    name: 'TetoTV 2.0.65',
    androidVersionCode: 410042,
    asset: const AppReleaseAsset(
      name: 'TetoTV-v2.0.65-universal.apk',
      apiUrl: 'https://api.github.com/example',
      publicUrl: 'https://github.com/example',
      size: 1,
    ),
  ),
);

class _TestAppUpdateController extends AppUpdateController {
  _TestAppUpdateController(AppUpdateState initial)
    : super(
        const FlutterSecureStorage(),
        _UnusedReleaseSource(),
        () async => initial.currentVersion,
        () async => const [],
        () async => Directory.systemTemp,
        (_) async => '',
      ) {
    state = initial;
  }

  int checkCalls = 0;
  int installCalls = 0;
  int installRequestCalls = 0;
  bool? lastAutomatic;
  bool? lastLaunchInstaller;

  void setTestState(AppUpdateState value) => state = value;

  @override
  Future<void> load() async {}

  @override
  Future<void> requestInstallWhenReady({
    AppReleaseInfo? expectedRelease,
  }) async {
    installRequestCalls++;
    await super.requestInstallWhenReady(expectedRelease: expectedRelease);
  }

  @override
  Future<void> checkForUpdates({
    bool automatic = false,
    bool launchInstaller = false,
    bool downloadAvailable = true,
  }) async {
    checkCalls++;
    lastAutomatic = automatic;
    lastLaunchInstaller = launchInstaller;
  }

  @override
  Future<void> installDownloadedUpdate() async {
    installCalls++;
  }
}

class _UnusedReleaseSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw UnimplementedError();

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) => throw UnimplementedError();
}

class _MemoryNotificationStore extends AppNotificationStore {
  _MemoryNotificationStore(List<AppNotification> seed)
    : _items = List.of(seed),
      super(TetoTvDatabase.instance);

  List<AppNotification> _items;

  @override
  Future<List<AppNotification>> load() async => List.unmodifiable(_items);

  @override
  Future<void> markRead(String id, DateTime readAtUtc) async {
    _items = [
      for (final item in _items)
        item.id == id ? item.copyWith(readAtUtc: readAtUtc) : item,
    ];
  }

  @override
  Future<void> markAllRead(DateTime readAtUtc) async {
    _items = [for (final item in _items) item.copyWith(readAtUtc: readAtUtc)];
  }
}
