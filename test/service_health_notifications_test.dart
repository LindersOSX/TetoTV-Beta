import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/network/service_health_monitor.dart';
import 'package:anime_tv/core/notifications/app_notification.dart';
import 'package:anime_tv/core/notifications/app_notification_controller.dart';
import 'package:anime_tv/core/notifications/app_notification_store.dart';
import 'package:anime_tv/core/notifications/service_health_messages.dart';
import 'package:anime_tv/core/notifications/service_health_notice.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('durable health inbox', () {
    late Database db;
    late AppNotificationStore store;
    late AppNotificationController controller;
    var now = DateTime.utc(2026, 10, 22);
    setUp(() async {
      now = DateTime.utc(2026, 10, 22);
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          onCreate: (db, _) => createAppNotificationsTable(db),
          version: 1,
        ),
      );
      store = AppNotificationStore(TetoTvDatabase.forTesting(db));
      controller = AppNotificationController(store, clock: () => now);
    });
    tearDown(() async {
      controller.dispose();
      await db.close();
    });

    test(
      'successful requests after restart clear a persisted incident once',
      () async {
        final old = _event(now);
        await controller.syncServiceHealth(old);
        controller.dispose();
        controller = AppNotificationController(store, clock: () => now);
        now = now.add(const Duration(minutes: 2));
        final recovered = await controller.syncServiceHealth(
          _event(now, recovered: true),
        );
        expect(recovered?.id, old.notificationId);
        expect(recovered?.title, contains('responding again'));
        expect(
          await controller.syncServiceHealth(_event(now, recovered: true)),
          isNull,
        );
        expect(await store.load(), hasLength(1));
      },
    );

    test(
      'one notice, duplicate suppression, recovery updates same row',
      () async {
        final event = _event(now);
        final notice = await controller.syncServiceHealth(event);
        expect(notice?.kind, AppNotificationKind.serviceStatus);
        expect(await controller.syncServiceHealth(event), isNull);
        final recovered = await controller.syncServiceHealth(
          _event(now, recovered: true),
        );
        expect(recovered?.id, notice!.id);
        expect(recovered?.title, contains('responding again'));
        expect(await store.load(), hasLength(1));
        expect(controller.state.unreadCount, 1);
      },
    );

    test(
      'dismissal and cooldown survive restart; new incident after cooldown',
      () async {
        final event = _event(now);
        await controller.syncServiceHealth(event);
        await controller.dismiss(event.notificationId);
        controller.dispose();
        controller = AppNotificationController(store, clock: () => now);
        expect(
          await controller.syncServiceHealth(_event(now, recovered: true)),
          isNull,
        );
        expect(controller.state.inboxItems, isEmpty);
        now = now.add(const Duration(minutes: 10));
        expect(await controller.syncServiceHealth(_event(now)), isNull);
        now = now.add(const Duration(minutes: 21));
        expect(await controller.syncServiceHealth(_event(now)), isNotNull);
        expect(controller.state.inboxItems, hasLength(1));
        expect(await store.load(), hasLength(1));
      },
    );

    test(
      'unrelated recovery, offline multi-service burst and expiry',
      () async {
        expect(
          await controller.syncServiceHealth(_event(now, recovered: true)),
          isNull,
        );
        await controller.syncServiceHealth(
          _event(now, failure: ServiceHealthResult.connectionFailure),
        );
        expect(
          await controller.syncServiceHealth(
            _event(
              now,
              service: MonitoredService.anilist,
              failure: ServiceHealthResult.connectionFailure,
            ),
          ),
          isNull,
        );
        expect(controller.state.inboxItems, hasLength(1));
        now = now.add(const Duration(days: 1));
        await controller.load();
        expect(controller.state.inboxItems, isEmpty);
      },
    );

    test(
      'remote announcement refresh does not delete service messages',
      () async {
        await controller.syncServiceHealth(_event(now));
        await store.syncAnnouncements([]);
        expect(
          (await store.load()).single.kind,
          AppNotificationKind.serviceStatus,
        );
      },
    );
  });

  test(
    'v16 migration preserves old read rows and announcement cutoff',
    () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 16,
          onCreate: (db, _) async {
            await db.execute('''CREATE TABLE app_notifications (
            id TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('app_update', 'announcement')),
            title TEXT NOT NULL, body TEXT NOT NULL, action TEXT NOT NULL,
            target_version TEXT, target_version_code INTEGER, target_channel TEXT,
            created_at INTEGER NOT NULL, read_at INTEGER)''');
            await createAppAnnouncementDeliveryTable(
              db,
              announcementsNotBeforeUtc: DateTime.utc(2026),
            );
            await db.insert('app_notifications', {
              'id': 'retained',
              'kind': 'announcement',
              'title': 'Existing',
              'body': 'Keep',
              'action': 'none',
              'created_at': 1,
              'read_at': 2,
            });
          },
        ),
      );
      addTearDown(db.close);
      await upgradeTetoTvDatabaseSchema(db, 16, 17);
      final store = AppNotificationStore(TetoTvDatabase.forTesting(db));
      final old = (await store.load()).single;
      expect(old.id, 'retained');
      expect(old.readAtUtc?.millisecondsSinceEpoch, 2);
      expect(
        (await db.query('app_announcement_delivery')).single['not_before'],
        DateTime.utc(2026).millisecondsSinceEpoch,
      );
      await store.upsert(_notice(_event(DateTime.utc(2026, 10, 22))));
      expect(await store.load(), hasLength(2));
    },
  );

  for (final language in AppLanguage.values) {
    for (final width in [320.0, 960.0]) {
      testWidgets(
        'notice wraps in ${language.code} at $width without stealing focus',
        (tester) async {
          tester.view.physicalSize = Size(width, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var now = DateTime.utc(2026, 10, 22);
          final monitor = ServiceHealthMonitor(now: () => now);
          addTearDown(monitor.dispose);
          final node = FocusNode();
          addTearDown(node.dispose);
          var taps = 0;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                serviceHealthNoticeProvider.overrideWith(
                  (_) => ServiceHealthNoticeController(
                    monitor: monitor,
                    save: (event) async => _notice(event),
                  ),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.dark,
                locale: language.locale,
                supportedLocales: TetoLocalizations.supportedLocales,
                localizationsDelegates: const [
                  TetoLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 600),
                    textScaler: const TextScaler.linear(1.5),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Scaffold(
                        body: Center(
                          child: TextButton(
                            focusNode: node,
                            autofocus: true,
                            onPressed: () => taps++,
                            child: const Text('Playback controls'),
                          ),
                        ),
                      ),
                      const ServiceHealthNoticeOverlay(),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          monitor.observe(
            MonitoredService.torbox,
            ServiceHealthResult.serverFailure,
            requestSequence: monitor.startRequest(),
          );
          now = now.add(const Duration(seconds: 4));
          monitor.observe(
            MonitoredService.torbox,
            ServiceHealthResult.serverFailure,
            requestSequence: monitor.startRequest(),
          );
          await tester.pump();
          await tester.pump();
          expect(
            find.byKey(const ValueKey('service-health-notice')),
            findsOneWidget,
          );
          expect(node.hasFocus, isTrue);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Playback controls'));
          expect(taps, 1);
          await tester.pump(const Duration(seconds: 8));
          expect(
            find.byKey(const ValueKey('service-health-notice')),
            findsNothing,
          );
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('background events saved but not toasted or replayed on resume', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 10, 22);
    final monitor = ServiceHealthMonitor(now: () => now);
    addTearDown(monitor.dispose);
    var saved = 0;
    final controller = ServiceHealthNoticeController(
      monitor: monitor,
      save: (event) async {
        saved++;
        return _notice(event);
      },
    );
    addTearDown(controller.dispose);
    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    monitor.observe(
      MonitoredService.torbox,
      ServiceHealthResult.serverFailure,
      requestSequence: monitor.startRequest(),
    );
    now = now.add(const Duration(seconds: 4));
    monitor.observe(
      MonitoredService.torbox,
      ServiceHealthResult.serverFailure,
      requestSequence: monitor.startRequest(),
    );
    await tester.pump();
    expect(saved, 1);
    expect(controller.state, isNull);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(controller.state, isNull);
  });
}

ServiceHealthEvent _event(
  DateTime now, {
  bool recovered = false,
  MonitoredService service = MonitoredService.torbox,
  ServiceHealthResult failure = ServiceHealthResult.serverFailure,
}) => ServiceHealthEvent(
  service: service,
  incidentAtUtc: now,
  observedAtUtc: now,
  failure: failure,
  recovered: recovered,
);
AppNotification _notice(ServiceHealthEvent event) => AppNotification(
  id: event.notificationId,
  kind: AppNotificationKind.serviceStatus,
  title: serviceHealthTitle(event),
  body: serviceHealthBody(event),
  action: AppNotificationAction.none,
  createdAtUtc: event.incidentAtUtc,
);
