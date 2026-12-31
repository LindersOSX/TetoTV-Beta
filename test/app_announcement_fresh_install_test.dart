import 'package:anime_tv/core/notifications/app_notification.dart';
import 'package:anime_tv/core/notifications/app_notification_store.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  final firstLaunch = DateTime.utc(2026, 10, 6, 12);
  AppNotification notice(String id, DateTime time) => AppNotification(
    id: id,
    kind: AppNotificationKind.announcement,
    title: 'TetoTV announcement',
    body: 'Fixture notice',
    action: AppNotificationAction.none,
    createdAtUtc: time,
  );
  Future<Database> open({DateTime? cutoff}) async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 16,
        onCreate: (db, _) =>
            createAppNotificationsTable(db, announcementsNotBeforeUtc: cutoff),
      ),
    );
    addTearDown(db.close);
    return db;
  }

  test(
    'fresh installs ignore old announcements but receive new ones and updates',
    () async {
      final db = await open(cutoff: firstLaunch);
      final store = AppNotificationStore(TetoTvDatabase.forTesting(db));
      final old = notice(
        'old',
        firstLaunch.subtract(const Duration(seconds: 1)),
      );
      final current = notice('at-launch', firstLaunch);
      final later = notice('new', firstLaunch.add(const Duration(minutes: 1)));
      await store.upsert(
        AppNotification(
          id: 'update',
          kind: AppNotificationKind.appUpdate,
          title: 'App update',
          body: 'Update fixture',
          action: AppNotificationAction.openAppUpdates,
          createdAtUtc: old.createdAtUtc,
          targetVersionCode: 410063,
          targetVersion: '1.0.83',
          targetChannel: 'beta',
        ),
      );
      await store.syncAnnouncements([old, current, later]);
      expect(
        (await store.load()).map((item) => item.id),
        unorderedEquals(['update', 'at-launch', 'new']),
      );
      await store.markRead(later.id, later.createdAtUtc);
      // Reinitialization and subsequent refreshes cannot move the cutoff forward
      // or resurrect old notices or dismissed new notices.
      await createAppNotificationsTable(
        db,
        announcementsNotBeforeUtc: firstLaunch.add(const Duration(days: 1)),
      );
      final restarted = AppNotificationStore(TetoTvDatabase.forTesting(db));
      await restarted.syncAnnouncements([old, current, later]);
      final restored = await restarted.load();
      expect(
        restored.map((item) => item.id),
        unorderedEquals(['update', 'at-launch', 'new']),
      );
      expect(restored.singleWhere((item) => item.id == 'new').isRead, isTrue);
      expect(
        (await db.query('app_announcement_delivery')).single['not_before'],
        firstLaunch.millisecondsSinceEpoch,
      );
    },
  );

  test(
    'schema 15 upgrades preserve existing notices and their unread state',
    () async {
      final db = await open();
      await db.execute('DROP TABLE app_announcement_delivery');
      final store = AppNotificationStore(TetoTvDatabase.forTesting(db));
      final old = notice('old', firstLaunch.subtract(const Duration(days: 1)));
      final read = notice(
        'read',
        firstLaunch.subtract(const Duration(hours: 1)),
      );
      await store.upsert(old);
      await store.upsert(read);
      await store.markRead(read.id, firstLaunch);
      await upgradeTetoTvDatabaseSchema(db, 15, 16);
      await store.syncAnnouncements([old, read]);
      final items = await store.load();
      expect(items, hasLength(2));
      expect(items.singleWhere((item) => item.id == 'old').isRead, isFalse);
      expect(items.singleWhere((item) => item.id == 'read').isRead, isTrue);
      expect(
        (await db.query('app_announcement_delivery')).single['not_before'],
        isNull,
      );
      await upgradeTetoTvDatabaseSchema(db, 15, 16);
      expect(await store.load(), hasLength(2));
    },
  );
}
