import 'dart:convert';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  const storage = FlutterSecureStorage();
  late Database db;
  late _Extensions native;
  late SettingsBackupService service;
  final row = <String, Object?>{
    'id': 'fixture',
    'repository_url': 'https://example.com/repo.json',
    'manifest_json': jsonEncode({
      'id': 'fixture',
      'name': 'Fixture',
      'manifestURI': 'https://example.com/manifest.json',
      'language': 'javascript',
      'type': 'anime',
      'version': '1.0.0',
    }),
    'payload': 'function provider() { return "test-only"; }',
    'enabled': 1,
    'installed_at': 1,
    'updated_at': 2,
  };
  final apk = base64Encode([1, 2, 3, 4]); // Bridge mock only, never executable.
  Map<String, dynamic> data() => {
    'version': 2,
    'createdAt': 1,
    'settings': {'anilist_access_token': 'new-account'},
    'series': [],
    'mangaPreferences': [],
    'sources': [],
    'repositories': [],
    'addons': [
      {
        'id': 'fixture',
        'repository_url': 'https://example.com/repo.json',
        'enabled': 1,
      },
    ],
    'extensionBundle': <String, dynamic>{
      'native': [
        {
          'apk': apk,
          'identity': {
            'kind': 'anime',
            'packageName': 'fixture.extension',
            'extensionId': 'aniyomi:anime:fixture.extension',
            'versionCode': 1,
            'certificateSha256': 'a' * 64,
            'apkSha256': sha256.convert([1, 2, 3, 4]).toString(),
          },
        },
      ],
      'marketplace': [
        PortableExtensionBundle.marketplaceEntry(
          Map<String, Object?>.from(row),
        ),
      ],
    },
  };
  SettingsBackupPreview preview() =>
      SettingsBackupCodec.decodeLocal(SettingsBackupCodec.encodeLocal(data()));
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      'anilist_access_token': 'old-account',
    });
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await createMangaTables(db);
    await db.execute(
      'CREATE TABLE series_preferences(anilist_media_id INTEGER PRIMARY KEY, preferences_json TEXT, updated_at INTEGER)',
    );
    await db.execute(
      'CREATE TABLE addon_repositories(url TEXT PRIMARY KEY, enabled INTEGER, is_default INTEGER, updated_at INTEGER)',
    );
    await db.execute(
      'CREATE TABLE installed_addons(id TEXT PRIMARY KEY, manifest_json TEXT, payload TEXT, enabled INTEGER, repository_url TEXT, installed_at INTEGER, updated_at INTEGER)',
    );
    native = _Extensions((data()['extensionBundle'] as Map)['native'] as List);
    service = SettingsBackupService(
      storage: storage,
      database: () async => db,
      extensions: native,
    );
  });
  tearDown(() async => db.close());
  test(
    'Android backup restores accounts and verified APK/script bundles on Windows',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await storage.write(
        key: 'desktop_discord_rich_presence_enabled',
        value: 'false',
      );
      final incoming = data();
      incoming['settings'] = {
        'anilist_access_token': 'transferred-anilist',
        'real_debrid_access_token': 'transferred-debrid',
        'appearance_interface_language': 'es',
        'appearance_caption_text_size': '18',
        'player_preferred_engine': 'media3',
        'streaming_direct_torrent_enabled': 'true',
        'player_external_handoff_enabled': 'true',
        'discord_rich_presence_access_token': 'android-discord-not-for-pc',
        'discord_rich_presence_enabled': 'true',
      };
      final imported = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal(incoming),
      );
      expect(imported.androidExtensionCount, 1);
      expect(imported.forWindowsImport().androidExtensionCount, 1);
      expect(imported.forWindowsImport().hasDiscord, isFalse);
      final desktop = SettingsBackupService(
        storage: storage,
        database: () async => db,
        extensions: native,
      );
      // Device-specific player/Discord preferences stay separate while the
      // native bridge independently re-verifies imported APKs and approvals.
      await desktop.stage(imported, approveExtensions: true);
      expect(
        await desktop.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'transferred-anilist',
      );
      expect(
        await storage.read(key: 'real_debrid_access_token'),
        'transferred-debrid',
      );
      expect(await storage.read(key: 'appearance_interface_language'), 'es');
      expect(await storage.read(key: 'appearance_caption_text_size'), '18');
      expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
      expect(
        await storage.read(key: 'streaming_direct_torrent_enabled'),
        'false',
      );
      expect(
        await storage.read(key: 'player_external_handoff_enabled'),
        'false',
      );
      expect(
        await storage.read(key: 'discord_rich_presence_access_token'),
        isNull,
      );
      expect(
        await storage.read(key: 'desktop_discord_rich_presence_enabled'),
        'false',
      );
      expect(
        (await db.query('installed_addons')).single['payload'],
        row['payload'],
      );
      expect(native.prepares, 1);
      expect(native.commits, 1);
      native.installedEntries = (data()['extensionBundle'] as Map)['native'] as List;
      // The resulting Windows export still decodes using the same shared format.
      final roundTrip = SettingsBackupCodec.decodeLocal(
        await desktop.exportLocal(),
      );
      expect(roundTrip.androidExtensionCount, 1);
      expect(roundTrip.extensionNames, ['fixture.extension', 'fixture']);
      expect(roundTrip.hasDiscord, isFalse);
    },
  );
  test(
    'review includes a bundled extension repository even without reinstall hints',
    () {
      final custom = {...data(), 'addons': [], 'repositories': []};
      final imported = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal(custom),
      );
      expect(
        imported.repositoryLinks.single.kind,
        SettingsBackupLinkKind.webRepositories,
      );
      expect(
        imported.repositoryLinks.single.url,
        'https://example.com/repo.json',
      );
    },
  );
  test('preview describes actual included programs', () {
    expect(preview().hasExecutables, isTrue);
    expect(preview().extensionCount, 2);
    expect(preview().extensionNames, ['fixture.extension', 'fixture']);
  });
  test(
    'export preserves APK identities and exact marketplace payload',
    () async {
      native.installedEntries = native.entries;
      await db.insert('installed_addons', row);
      final exported = jsonDecode(await service.exportLocal()) as Map;
      final payload = exported['data'] as Map;
      expect(payload['version'], 2);
      final bundle = payload['extensionBundle'] as Map;
      expect(bundle['native'], native.entries);
      expect(
        (bundle['marketplace'] as List).single['row']['payload'],
        row['payload'],
      );
      expect(
        SettingsBackupCodec.decodeLocal(jsonEncode(exported)).extensionCount,
        2,
      );
    },
  );
  test('explicit approval is required before native staging', () async {
    await expectLater(
      service.stage(preview()),
      throwsA(isA<SettingsBackupException>()),
    );
    expect(native.prepares, 0);
    expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
  });
  test(
    'staging neither approves code nor puts executable bytes in secure preferences',
    () async {
      await service.stage(preview(), approveExtensions: true);
      final pending = await storage.read(key: SettingsBackupService.pendingKey);
      expect(pending, isNot(contains(apk)));
      expect(pending, isNot(contains(row['payload'] as String)));
      expect(pending, isNot(contains('extensionBundle')));
      expect(native.commits, 0);
      expect(await db.query('installed_addons'), isEmpty);
    },
  );
  test(
    'restart restores exact script, enabled state and verified APK trust',
    () async {
      await service.stage(preview(), approveExtensions: true);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect((await db.query('installed_addons')).single, row);
      expect(native.commits, 1);
      expect(native.discards, 1);
      expect(await storage.read(key: 'anilist_access_token'), 'new-account');
      expect(
        await storage.read(key: SettingsBackupService.extensionsRestoredKey),
        'true',
      );
      expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
      expect(await db.query('settings_extension_imports'), isEmpty);
    },
  );
  test('cancel does not enable plugins or replace logins', () async {
    await service.stage(preview(), approveExtensions: true);
    await service.cancelPending();
    expect(native.commits, 0);
    expect(native.discards, 1);
    expect(await service.applyPendingAtStartup(), SettingsRestoreResult.none);
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
  });
  for (final version in ['1.0.0', '1.1.0']) {
    test(
      'preset keeps installed script $version and newer native trust',
      () async {
        final current = {
          ...row,
          'manifest_json': jsonEncode({
            ...jsonDecode(row['manifest_json']! as String) as Map,
            'version': version,
          }),
          'payload': 'function provider() { return "personal"; }',
          'enabled': 0,
        };
        await db.insert('installed_addons', current);
        native.installedEntries = [
          for (final entry in native.entries)
            {
              ...entry as Map,
              'identity': {...entry['identity'] as Map, 'versionCode': 2},
            },
        ];
        await service.stage(
          preview().asConfiguration(),
          approveExtensions: true,
        );
        expect(native.prepares, 0);
        expect(
          await service.applyPendingAtStartup(),
          SettingsRestoreResult.restored,
        );
        expect((await db.query('installed_addons')).single, current);
        expect(native.commits, 0);
        expect(await storage.read(key: 'anilist_access_token'), 'old-account');
      },
    );
  }
  test(
    'preset adds missing plugins and upgrades only older owned scripts',
    () async {
      await db.insert('installed_addons', {
        ...row,
        'manifest_json': jsonEncode({
          ...jsonDecode(row['manifest_json']! as String) as Map,
          'version': '0.9.0',
        }),
        'enabled': 0,
        'installed_at': 5,
      });
      await db.insert('installed_addons', {
        ...row,
        'id': 'personal',
        'payload': 'personal',
      });
      await service.stage(preview().asConfiguration(), approveExtensions: true);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect((await db.query('installed_addons')).length, 2);
      final upgraded = (await db.query(
        'installed_addons',
        where: 'id = ?',
        whereArgs: ['fixture'],
      )).single;
      expect(upgraded['payload'], row['payload']);
      expect(upgraded['enabled'], 0);
      expect(upgraded['installed_at'], 5);
      expect(native.prepares, 1);
      expect(native.commits, 1);
    },
  );
  test('preset cannot hijack a plugin from a different repository', () async {
    final current = {
      ...row,
      'repository_url': 'https://personal.example/repo.json',
    };
    await db.insert('installed_addons', current);
    await service.stage(preview().asConfiguration(), approveExtensions: true);
    expect(
      await service.applyPendingAtStartup(),
      SettingsRestoreResult.restored,
    );
    expect((await db.query('installed_addons')).single, current);
    expect(native.commits, 1);
  });
  test('signature rejection leaves accounts and plugin DB unchanged', () async {
    native.failPrepare = true;
    await expectLater(
      service.stage(preview(), approveExtensions: true),
      throwsA(isA<SettingsBackupException>()),
    );
    expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
    expect(await db.query('installed_addons'), isEmpty);
    expect(native.commits, 0);
  });
  test(
    'native commit interruption retries before normal startup resumes',
    () async {
      native.failCommit = true;
      await service.stage(preview().asConfiguration(), approveExtensions: true);
      await expectLater(service.applyPendingAtStartup(), throwsStateError);
      expect(
        await storage.read(key: configurationAppliedNoticeStorageKey),
        isNull,
      );
      expect(
        await storage.read(key: SettingsBackupService.journalKey),
        isNotNull,
      );
      expect(native.discards, 0);
      native.failCommit = false;
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(native.commits, 2);
      expect(
        SettingsConfigAppliedNotice.decode(
          await storage.read(key: configurationAppliedNoticeStorageKey),
        ),
        isNotNull,
      );
      expect((await db.query('installed_addons')).length, 1);
      expect(await storage.read(key: SettingsBackupService.journalKey), isNull);
    },
  );
  test(
    'different repository cannot overwrite an installed plugin identity',
    () async {
      await db.insert('installed_addons', {
        ...row,
        'repository_url': 'https://other.example/repo.json',
      });
      await service.stage(preview(), approveExtensions: true);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.rolledBack,
      );
      expect(native.commits, 0);
      expect(await storage.read(key: 'anilist_access_token'), 'old-account');
      expect(
        (await db.query('installed_addons')).single['repository_url'],
        'https://other.example/repo.json',
      );
    },
  );
  for (final target in [
    'APK bytes',
    'script bytes',
    'duplicate plugin',
    'unexpected field',
  ]) {
    test('rejects tampered $target before staging', () {
      final payload = data();
      final bundle = payload['extensionBundle'] as Map;
      switch (target) {
        case 'APK bytes':
          (bundle['native'] as List).single['apk'] = base64Encode([5, 6, 7]);
        case 'script bytes':
          (bundle['marketplace'] as List).single['row']['payload'] = 'tampered';
        case 'duplicate plugin':
          (bundle['marketplace'] as List).add(
            (bundle['marketplace'] as List).single,
          );
        case 'unexpected field':
          bundle['trustAllFutureSigners'] = true;
      }
      expect(
        () => SettingsBackupCodec.encodeLocal(payload),
        throwsA(isA<SettingsBackupException>()),
      );
      expect(native.prepares, 0);
    });
  }
}

class _Extensions implements SettingsExtensionBridge {
  _Extensions(this.entries);
  final List<dynamic> entries;
  List<dynamic> installedEntries = [];
  var prepares = 0, commits = 0, discards = 0;
  var failPrepare = false, failCommit = false;
  @override
  Future<List<Map<String, dynamic>>> exportNative() async => installedEntries
      .map((entry) => Map<String, dynamic>.from(entry as Map))
      .toList();
  @override
  Future<String?> prepareNative(List<dynamic> value) async {
    prepares++;
    if (failPrepare) throw StateError('fixture signature rejected');
    expect(value, entries);
    return 'a' * 32;
  }

  @override
  Future<void> commitNative(String token) async {
    expect(token, 'a' * 32);
    commits++;
    if (failCommit) {
      throw StateError('fixture interrupted after database commit');
    }
  }

  @override
  Future<void> discardNative(String token) async {
    discards++;
  }
}
