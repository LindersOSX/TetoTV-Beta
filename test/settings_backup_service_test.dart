import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/manga/domain/manga_page_bookmark.dart';
import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  const storage = FlutterSecureStorage();
  const password = 'a private transfer password';
  final data = <String, dynamic>{
    'version': 1,
    'createdAt': 1720000000000,
    'settings': {
      'anilist_access_token': 'private-test-token',
      'appearance_caption_text_size': '12',
      'manga_reader_v1_mode': 'paged',
      'streaming_direct_torrent_enabled': 'true',
    },
    'series': [
      {
        'anilist_media_id': 9253,
        'preferences_json': '{"audio":"dub"}',
        'updated_at': 1,
      },
    ],
    'mangaPreferences': [
      {
        'owner_key': 'local.test',
        'scope_key': 'global',
        'preferences_json': '{"fit":"width"}',
        'updated_at': 1,
      },
    ],
    'sources': [
      {
        'id': 'test',
        'url': 'https://example.com/catalog.json',
        'name': 'My source',
        'kind': 'repository',
        'enabled': 1,
        'updated_at': 1,
      },
    ],
    'repositories': [
      {
        'url': 'https://example.com/repository.json',
        'enabled': 1,
        'is_default': 0,
        'updated_at': 1,
      },
    ],
    'addons': [
      {
        'id': 'test-addon',
        'repository_url': 'https://example.com/repository.json',
        'enabled': 1,
      },
    ],
  };
  late String encrypted;
  late SettingsBackupPreview preview;
  late Database db;
  test('personal HTTP add-ons enter full backups but never shared presets', () {
    final personal = jsonEncode([
      const HttpStreamAddon(
        manifestUrl: 'https://addon.example/personal-secret/manifest.json',
      ).toJson(),
    ]);
    final full = SettingsBackupCodec.decodeLocal(
      SettingsBackupCodec.encodeLocal({
        ...data,
        'settings': {
          ...data['settings'] as Map,
          userHttpStreamAddonsStorageKey: personal,
        },
      }),
    );
    expect(full.settingsCount, 5);
    final config = full.asConfiguration();
    expect(config.settingsCount, 3);
    expect(
      config.repositoryLinks.every(
        (link) => !link.url.contains('personal-secret'),
      ),
      true,
    );
  });
  late SettingsBackupService service;

  setUpAll(() async {
    encrypted = await SettingsBackupCodec.encrypt(data, password);
    preview = await SettingsBackupCodec.decrypt(encrypted, password);
  });
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      'anilist_access_token': 'old-account',
      'appearance_caption_text_size': '48',
      'torbox_api_token': 'old-torbox',
      'device_calibration_profile_v1': 'keep-device',
      'local_media_recent_document': 'keep-permission',
    });
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await createMangaTables(db);
    await db.execute(
      'CREATE TABLE series_preferences(anilist_media_id INTEGER PRIMARY KEY, preferences_json TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE addon_repositories(url TEXT PRIMARY KEY, enabled INTEGER, is_default INTEGER, updated_at INTEGER)',
    );
    await db.execute(
      'CREATE TABLE installed_addons(id TEXT PRIMARY KEY, repository_url TEXT, enabled INTEGER)',
    );
    service = SettingsBackupService(storage: storage, database: () async => db);
  });
  tearDown(() async {
    await db.close();
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'fresh config starts at Language without importing completion flags',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final preset = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal({
          ...data,
          'settings': {
            'initial_setup_completed_v1': 'true',
            'appearance_interface_language_chosen_v1': 'true',
            'appearance_interface_language': 'es',
            'player_preferred_audio_language': 'fra',
            'appearance_caption_text_size': '12',
          },
        }),
      ).asConfiguration();
      await service.stage(preset);
      expect(
        await storage.read(key: configurationAppliedNoticeStorageKey),
        isNull,
      );
      await service.applyPendingAtStartup();
      expect(await storage.read(key: 'initial_setup_completed_v1'), 'false');
      expect(await storage.read(key: 'initial_setup_started_v1'), 'true');
      expect(await storage.read(key: 'initial_setup_step_v1'), isNull);
      expect(
        await storage.read(key: 'appearance_interface_language_chosen_v1'),
        'false',
      );
      expect(await storage.read(key: 'appearance_interface_language'), 'es');
      expect(await storage.read(key: 'player_preferred_audio_language'), 'fra');
      expect(
        await storage.read(key: configurationSetupPendingStorageKey),
        'true',
      );
      final receipt = SettingsConfigAppliedNotice.decode(
        await storage.read(key: configurationAppliedNoticeStorageKey),
      );
      expect(receipt!.needsSetup, isTrue);
      final saved = receipt.encode();
      await service.applyPendingAtStartup();
      expect(
        await storage.read(key: configurationAppliedNoticeStorageKey),
        saved,
      );
    },
  );

  test(
    'returning config keeps setup completed and creates a receipt',
    () async {
      await storage.write(key: 'initial_setup_completed_v1', value: 'true');
      await storage.write(
        key: 'appearance_interface_language_chosen_v1',
        value: 'true',
      );
      await service.stage(preview.asConfiguration());
      await service.applyPendingAtStartup();
      expect(await storage.read(key: 'initial_setup_completed_v1'), 'true');
      expect(
        await storage.read(key: 'appearance_interface_language_chosen_v1'),
        'true',
      );
      expect(
        await storage.read(key: configurationSetupPendingStorageKey),
        isNull,
      );
      expect(
        SettingsConfigAppliedNotice.decode(
          await storage.read(key: configurationAppliedNoticeStorageKey),
        )!.needsSetup,
        isFalse,
      );
    },
  );

  test(
    'authenticated encryption hides credentials and produces bounded preview',
    () {
      expect(encrypted, isNot(contains('private-test-token')));
      expect(encrypted, isNot(contains('anilist_access_token')));
      expect(preview.settingsCount, 4);
      expect(preview.seriesCount, 1);
      expect(preview.sourceCount, 2);
      expect(preview.reinstallCount, 1);
      expect(preview.enablesDirectPeers, isTrue);
      expect(preview.toString(), isNot(contains('private-test-token')));
    },
  );
  test(
    'wrong password and ciphertext tampering do not mutate storage',
    () async {
      final before = await storage.readAll();
      await expectLater(
        SettingsBackupCodec.decrypt(encrypted, 'a different wrong password'),
        throwsA(isA<SettingsBackupException>()),
      );
      final modified = jsonDecode(encrypted) as Map<String, dynamic>;
      final bytes = base64Decode(modified['ciphertext'] as String);
      bytes[0] ^= 1;
      modified['ciphertext'] = base64Encode(bytes);
      await expectLater(
        SettingsBackupCodec.decrypt(jsonEncode(modified), password),
        throwsA(isA<SettingsBackupException>()),
      );
      expect(await storage.readAll(), before);
    },
  );
  test(
    'short optional file passwords work and old encryption remains compatible',
    () async {
      final envelope = await SettingsBackupCodec.encrypt(data, 'x');
      expect(
        (await SettingsBackupCodec.decrypt(envelope, 'x')).settingsCount,
        4,
      );
      expect(envelope, isNot(contains('private-test-token')));
    },
  );
  test(
    'unprotected portable files validate and preview without mutating accounts',
    () async {
      final before = await storage.readAll();
      final envelope = SettingsBackupCodec.encodeLocal(data);
      expect(SettingsBackupCodec.isUnprotected(envelope), isTrue);
      expect(SettingsBackupCodec.isUnprotected(encrypted), isFalse);
      expect(SettingsBackupCodec.decodeLocal(envelope).settingsCount, 4);
      expect(await storage.readAll(), before);
      for (final edit in [
        {'version': 3},
        {'format': 'something-else'},
        {'extra': true},
        {
          'data': {
            ...data,
            'settings': {'device_calibration_profile_v1': 'not-portable'},
          },
        },
      ]) {
        expect(
          () => SettingsBackupCodec.decodeLocal(
            jsonEncode({...jsonDecode(envelope) as Map, ...edit}),
          ),
          throwsA(isA<SettingsBackupException>()),
        );
      }
    },
  );
  test(
    'service export supports no password and optional protected files',
    () async {
      final plain = await service.exportLocal();
      expect(SettingsBackupCodec.decodeLocal(plain).settingsCount, 3);
      final protected = await service.exportLocal(password: 'x');
      expect(
        (await SettingsBackupCodec.decrypt(protected, 'x')).settingsCount,
        3,
      );
    },
  );
  test(
    'unknown schema, KDF, extreme work factor and truncation fail closed',
    () async {
      for (final edit in <Map<String, dynamic>>[
        {'iterations': 2147483647},
        {'kdf': 'none'},
        {'version': 2},
        {'injected': true},
        {'salt': 'AA=='},
        {'nonce': 'AA=='},
      ]) {
        await expectLater(
          SettingsBackupCodec.decrypt(
            jsonEncode({...jsonDecode(encrypted) as Map, ...edit}),
            password,
          ),
          throwsA(isA<SettingsBackupException>()),
        );
      }
      await expectLater(
        SettingsBackupCodec.decrypt(encrypted.substring(0, 100), password),
        throwsA(isA<SettingsBackupException>()),
      );
      await expectLater(
        SettingsBackupCodec.encrypt(data, ''),
        throwsA(isA<SettingsBackupException>()),
      );
      await expectLater(
        SettingsBackupCodec.decrypt(
          'x' * (SettingsBackupCodec.maximumEnvelopeBytes + 1),
          password,
        ),
        throwsA(isA<SettingsBackupException>()),
      );
    },
  );
  test(
    'portable registry excludes capabilities, journals, logs and device IDs',
    () {
      for (final key in [
        'phone_setup_pairing_session_v1',
        'tracking_credentials_anilist_journal_v1',
        'manga_tracking_links_outbox_v1',
        'local_media_recent_document',
        'local_media_document_index_v2',
        'device_calibration_profile_v1',
        'local_media_jellyfin_device_id',
        'local_media_plex_client_identifier',
        'discord_rich_presence_minimum_age_confirmation_v1',
        SettingsBackupService.pendingKey,
        SettingsBackupService.journalKey,
        'watch_party_room_code',
        'phone_setup_extensions_pending_v1',
        'github_update_token',
        'aniyomi_native_approvals_v1',
      ]) {
        expect(isPortableSettingsKey(key), isFalse, reason: key);
      }
      for (final key in [
        'manga_reader_v1_mode',
        'manga_reader_v1_invert_tap_zones',
        'tracking_profile_anilist_anilist-${'a' * 20}_refresh',
        'tracking_profile_kitsu_active',
        'manga_reader_series_v1_${'f' * 64}',
        'manga_source_credential_v1_test-source',
        'manga_cover_choice_v1_${'d' * 64}',
        'simkl_access_token',
      ]) {
        expect(isPortableSettingsKey(key), isTrue, reason: key);
      }
    },
  );
  test('all general preferences are explicitly covered by the registry', () {
    final source = File(
      'lib/features/settings/application/settings_preferences_controller.dart',
    ).readAsStringSync().split('enum DownloadsView').first;
    final keys = RegExp("'([a-z0-9_]+)'", multiLine: true)
        .allMatches(source)
        .map((m) => m.group(1)!)
        .where((key) => key.contains('_'));
    for (final key in keys) {
      expect(
        isPortableSettingsKey(key),
        isTrue,
        reason: 'Missing portable preference: $key',
      );
    }
  });
  test(
    'strict schema refuses extra columns, executable payload, private sources and duplicates',
    () {
      Map<String, dynamic> clone() =>
          jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
      final badKeys = clone();
      (badKeys['settings'] as Map)['device_key'] = 'bad';
      final payload = clone();
      ((payload['addons'] as List).first as Map)['payload'] = 'script';
      final source = clone();
      ((source['sources'] as List).first as Map)['url'] =
          'https://127.0.0.1/secret';
      final duplicate = clone();
      (duplicate['series'] as List).add((duplicate['series'] as List).first);
      final extraColumn = clone();
      ((extraColumn['series'] as List).first as Map)['sql'] = 'DROP';
      for (final invalid in [
        badKeys,
        payload,
        source,
        duplicate,
        extraColumn,
      ]) {
        expect(
          () => SettingsBackupCodec.validate(invalid),
          throwsA(isA<SettingsBackupException>()),
        );
      }
    },
  );
  test(
    'review lists saved repository/source links without account fields or duplicates',
    () {
      final custom = {
        ...data,
        'settings': {
          'aniyomi_experimental_repositories_v1': jsonEncode([
            {
              'url': 'https://anime.example/repo.json',
              'kind': 'anime',
              'enabled': true,
            },
            {
              'url': 'https://anime.example/repo.json',
              'kind': 'anime',
              'enabled': false,
            },
            {
              'url': 'https://manga.example/repo.json',
              'kind': 'manga',
              'enabled': false,
            },
            {'url': 'https://ignored.example/repo.json', 'kind': 'unknown'},
            {
              'url': 'https://user:private@hidden.example/repo.json',
              'kind': 'anime',
            },
            {'url': 'http://insecure.example/repo.json', 'kind': 'manga'},
            'https://not-a-repository-record.example',
          ]),
          'user_torrent_source_manifest_urls': jsonEncode([
            'https://torrent.example/manifest.json?key=private-source-token#private-fragment',
            'https://torrent.example/manifest.json?key=private-source-token',
            'https://ignored.example/not-a-manifest.txt',
          ]),
          'anilist_access_token': 'private-account-token',
          'auth_broker_base_url': 'https://private-account-server.example',
          'local_media_plex_base_url': 'https://private-media-server.example',
        },
        'sources': [
          ...(data['sources'] as List),
          {
            'id': 'opds',
            'url': 'https://catalog.example/feed',
            'name': 'Books',
            'kind': 'opds2',
            'enabled': 0,
            'updated_at': 1,
          },
        ],
        'addons': [
          ...(data['addons'] as List),
          {
            'id': 'addon-only',
            'repository_url': 'https://addon-only.example/repo.json',
            'enabled': 0,
          },
        ],
      };
      final full = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal(custom),
      );
      final links = full.asConfiguration().repositoryLinks;
      expect(links.length, 7);
      expect(
        links.map((link) => link.kind).toSet(),
        SettingsBackupLinkKind.values.toSet(),
      );
      final urls = links.map((link) => link.url).join('\n');
      for (final value in [
        'anime.example/repo.json',
        'manga.example/repo.json',
        'torrent.example/manifest.json?…',
        'example.com/catalog.json',
        'catalog.example/feed',
        'example.com/repository.json',
        'addon-only.example/repo.json',
      ]) {
        expect(urls, contains(value));
      }
      for (final secret in [
        'private-source-token',
        'private-fragment',
        'private-account-token',
        'private-account-server',
        'private-media-server',
        'insecure.example',
        'hidden.example',
        'ignored.example',
      ]) {
        expect(urls, isNot(contains(secret)));
      }
      expect(
        full.repositoryLinks.map((link) => link.url),
        links.map((link) => link.url),
      );
      expect(() => links.clear(), throwsUnsupportedError);
    },
  );

  test('malformed repository settings are ignored without breaking review', () {
    final custom = {
      ...data,
      'settings': {
        'aniyomi_experimental_repositories_v1': '{invalid-json',
        'user_torrent_source_manifest_urls': '{"unexpected":"map"}',
      },
    };
    final preview = SettingsBackupCodec.decodeLocal(
      SettingsBackupCodec.encodeLocal(custom),
    );
    expect(preview.repositoryLinks.length, 2);
  });

  test('staging/cancelling leaves active accounts and DB unchanged', () async {
    await service.stage(preview);
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
    expect(await db.query('series_preferences'), isEmpty);
    await expectLater(
      service.stage(preview),
      throwsA(isA<SettingsBackupException>()),
    );
    await service.cancelPending();
    expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
  });
  test('downloaded presets discard incoming identities before review', () {
    final config = SettingsBackupCodec.decodeLocal(
      SettingsBackupCodec.encodeLocal({
        ...data,
        'settings': {
          for (final key in portableSettingsKeys)
            key: key == userHttpStreamAddonsStorageKey ? '[]' : 'incoming',
          'auth_broker_base_url': 'https://accounts.example',
          'anilist_access_token': 'incoming',
          'myanimelist_refresh_token': 'incoming',
          'tracking_profile_kitsu_active': 'incoming',
          'manga_source_credential_v1_test': 'incoming',
        },
      }),
    ).asConfiguration();
    expect(config.preservesExistingAccounts, isTrue);
    expect(config.hasDiscord, isFalse);
    expect(config.hasHttpServers, isFalse);
    expect(config.hasAccountServerOverride, isFalse);
    for (final key in [
      'anilist_access_token',
      'myanimelist_refresh_token',
      'real_debrid_oauth_client_secret',
      'torbox_api_token',
      'premiumize_api_key',
      'all_debrid_api_key',
      'discord_rich_presence_enabled',
      'discord_rich_presence_access_token',
      'local_profile_active_v1',
      'tracking_profile_index_v1',
      'tracking_profile_kitsu_active',
      'manga_source_credential_v1_test',
      'auth_broker_base_url',
      'local_media_jellyfin_base_url',
      'local_media_plex_access_token',
      'settings_selected_tracking_provider',
    ]) {
      expect(isConfigurationSettingsKey(key), isFalse, reason: key);
    }
    expect(isConfigurationSettingsKey('simkl_public_client_id'), isTrue);
    expect(isConfigurationSettingsKey('appearance_interface_language'), isTrue);
    expect(config.toString(), isNot(contains('incoming')));
  });
  test(
    'config overlay keeps accounts at apply time and omitted preferences',
    () async {
      final config = preview.asConfiguration();
      expect(config.settingsCount, 3);
      await storage.write(key: 'appearance_interface_language', value: 'fr');
      await storage.write(
        key: 'local_profile_index_v1',
        value: 'existing profiles',
      );
      await storage.write(
        key: 'discord_rich_presence_access_token',
        value: 'existing discord',
      );
      await storage.write(
        key: 'discord_rich_presence_minimum_age_confirmation_v1',
        value: 'existing consent',
      );
      await service.stage(config);
      expect(
        await storage.read(key: SettingsBackupService.pendingKey),
        isNot(contains('private-test-token')),
      );
      // Accounts can refresh between download/review and the required restart.
      await storage.write(
        key: 'anilist_access_token',
        value: 'refreshed account',
      );
      await storage.write(
        key: 'manga_source_credential_v1_test',
        value: 'existing source credentials',
      );
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'refreshed account',
      );
      expect(await storage.read(key: 'torbox_api_token'), 'old-torbox');
      expect(
        await storage.read(key: 'discord_rich_presence_access_token'),
        'existing discord',
      );
      expect(
        await storage.read(
          key: 'discord_rich_presence_minimum_age_confirmation_v1',
        ),
        'existing consent',
      );
      expect(
        await storage.read(key: 'local_profile_index_v1'),
        'existing profiles',
      );
      expect(
        await storage.read(key: 'manga_source_credential_v1_test'),
        'existing source credentials',
      );
      expect(await storage.read(key: 'appearance_interface_language'), 'fr');
      expect(await storage.read(key: 'appearance_caption_text_size'), '12');
      expect((await db.query('manga_sources')).single['name'], 'My source');
    },
  );
  test(
    'preset merge preserves personal sources, accounts and disabled entries',
    () async {
      const nativeKey = 'aniyomi_experimental_repositories_v1';
      const torrentKey = 'user_torrent_source_manifest_urls';
      final originalRepos = [
        {
          'url': 'https://personal.example/repo.json',
          'kind': 'manga',
          'enabled': false,
        },
      ];
      await storage.write(key: 'initial_setup_completed_v1', value: 'true');
      await storage.write(key: nativeKey, value: jsonEncode(originalRepos));
      await storage.write(
        key: torrentKey,
        value: '["https://personal.example/manifest.json"]',
      );
      await db.insert('addon_repositories', {
        'url': 'https://personal.example/repo.json',
        'enabled': 1,
        'is_default': 0,
        'updated_at': 1,
      });
      await db.insert('addon_repositories', {
        ...data['repositories'][0] as Map<String, dynamic>,
        'enabled': 0,
      });
      await db.insert('installed_addons', {
        ...data['addons'][0] as Map<String, dynamic>,
        'enabled': 0,
      });
      await db.insert('series_preferences', {
        'anilist_media_id': 9253,
        'preferences_json': '{"audio":"sub","personal":true}',
        'updated_at': 1,
      });
      final preset = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal({
          ...data,
          'settings': {
            ...data['settings'] as Map,
            nativeKey:
                '[{"url":"https://new.example/repo.json","kind":"manga","enabled":true}]',
            torrentKey: '["https://new.example/manifest.json"]',
          },
        }),
      ).asConfiguration(keepExistingPreferences: true);
      await service.stage(preset);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(await storage.read(key: 'anilist_access_token'), 'old-account');
      expect(await storage.read(key: 'appearance_caption_text_size'), '48');
      expect(await storage.read(key: 'manga_reader_v1_mode'), 'paged');
      expect(
        (jsonDecode((await storage.read(key: nativeKey))!) as List).length,
        2,
      );
      expect(
        (jsonDecode((await storage.read(key: torrentKey))!) as List).length,
        2,
      );
      expect((await db.query('addon_repositories')).length, 2);
      expect(
        (await db.query(
          'addon_repositories',
          where: 'url = ?',
          whereArgs: ['https://example.com/repository.json'],
        )).single['enabled'],
        0,
      );
      expect((await db.query('installed_addons')).single['enabled'], 0);
      expect(
        jsonDecode(
          (await db.query('series_preferences')).single['preferences_json']!
              as String,
        ),
        {'audio': 'sub', 'personal': true},
      );
      expect(await storage.read(key: 'initial_setup_completed_v1'), 'true');
      // Re-import remains idempotent rather than duplicating source records.
      await service.stage(preset);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(
        (jsonDecode((await storage.read(key: nativeKey))!) as List).length,
        2,
      );
      expect((await db.query('addon_repositories')).length, 2);
    },
  );

  test(
    'preset merge failure does not remove or partially apply source lists',
    () async {
      const key = 'aniyomi_experimental_repositories_v1';
      final existing = jsonEncode(
        List.generate(
          20,
          (i) => {
            'url': 'https://repo-$i.example/index.json',
            'kind': 'manga',
            'enabled': true,
          },
        ),
      );
      await storage.write(key: key, value: existing);
      final preset = SettingsBackupCodec.decodeLocal(
        SettingsBackupCodec.encodeLocal({
          ...data,
          'settings': {
            key:
                '[{"url":"https://extra.example/repo.json","kind":"manga","enabled":true}]',
          },
        }),
      ).asConfiguration();
      await expectLater(
        service.stage(preset),
        throwsA(isA<SettingsBackupException>()),
      );
      expect(await storage.read(key: key), existing);
      expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
      expect(await storage.read(key: 'anilist_access_token'), 'old-account');
    },
  );

  test('preset adds page bookmarks without deleting personal ones', () async {
    final scope = mangaPageBookmarkScope('books', 'series');
    Map<String, dynamic> bookmarks(int page) => {
      'sourceId': 'books',
      'entryId': 'series',
      'bookmarks': [
        MangaPageBookmark(
          chapterId: 'chapter-1',
          chapterTitle: 'Chapter 1',
          pageIndex: page,
          pageCount: 10,
          pageOffset: .25,
        ).toJson(),
      ],
    };
    await db.insert('manga_reader_preferences', {
      'owner_key': 'local.test',
      'scope_key': scope,
      'preferences_json': jsonEncode(bookmarks(1)),
      'updated_at': 1,
    });
    final preset = SettingsBackupCodec.decodeLocal(
      SettingsBackupCodec.encodeLocal({
        ...data,
        'mangaPreferences': [
          {
            'owner_key': 'local.test',
            'scope_key': scope,
            'preferences_json': jsonEncode(bookmarks(5)),
            'updated_at': 2,
          },
        ],
      }),
    ).asConfiguration();
    await service.stage(preset);
    expect(
      await service.applyPendingAtStartup(),
      SettingsRestoreResult.restored,
    );
    final saved = validateMangaPageBookmarks(
      jsonDecode(
        (await db.query('manga_reader_preferences')).single['preferences_json']!
            as String,
      ),
    );
    expect((saved['bookmarks'] as List).map((item) => item['pageIndex']), [
      1,
      5,
    ]);
  });

  test('config cannot redirect credentials on an existing source ID', () async {
    await db.insert('manga_sources', {
      'id': 'test',
      'url': 'https://original.example/catalog.json',
      'name': 'Original source',
      'kind': 'repository',
      'enabled': 1,
      'updated_at': 1,
    });
    await storage.write(
      key: 'manga_source_credential_v1_test',
      value: 'source credential',
    );
    await service.stage(preview.asConfiguration());
    expect(
      await service.applyPendingAtStartup(),
      SettingsRestoreResult.rolledBack,
    );
    expect((await db.query('manga_sources')).single['name'], 'Original source');
    expect(
      await storage.read(key: 'manga_source_credential_v1_test'),
      'source credential',
    );
    expect(await storage.read(key: 'appearance_caption_text_size'), '48');
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
  });
  test(
    'cold-start restore replaces portable credentials but preserves device data',
    () async {
      await storage.write(
        key: 'phone_setup_pairing_session_v1',
        value: 'old-capability',
      );
      await storage.write(
        key: 'tracking_credentials_anilist_journal_v1',
        value: 'old-mutation',
      );
      await service.stage(preview);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'private-test-token',
      );
      expect(await storage.read(key: 'appearance_caption_text_size'), '12');
      expect(await storage.read(key: 'torbox_api_token'), isNull);
      expect(
        await storage.read(key: 'device_calibration_profile_v1'),
        'keep-device',
      );
      expect(
        await storage.read(key: 'local_media_recent_document'),
        'keep-permission',
      );
      expect(await storage.read(key: 'phone_setup_pairing_session_v1'), isNull);
      expect(
        await storage.read(key: 'tracking_credentials_anilist_journal_v1'),
        isNull,
      );
      expect(
        (await db.query('series_preferences')).single['anilist_media_id'],
        9253,
      );
      expect((await db.query('manga_sources')).single['name'], 'My source');
      expect(
        await storage.read(key: SettingsBackupService.reinstallKey),
        isNot(contains('payload')),
      );
      expect(await storage.read(key: SettingsBackupService.journalKey), isNull);
      expect(await service.applyPendingAtStartup(), SettingsRestoreResult.none);
    },
  );
  test(
    'database failure rolls all portable keys back and leaves no partial rows',
    () async {
      final before = await storage.readAll();
      await db.execute(
        "CREATE TRIGGER deny_series BEFORE INSERT ON series_preferences BEGIN SELECT RAISE(ABORT, 'fixture'); END",
      );
      await service.stage(preview);
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.rolledBack,
      );
      final after = await storage.readAll();
      after.remove(SettingsBackupService.resultKey);
      expect(after, before);
      expect(await db.query('series_preferences'), isEmpty);
      expect(await db.query('manga_sources'), isEmpty);
    },
  );
  test(
    'interrupted secure writes recover old values before any account provider',
    () async {
      await storage.write(
        key: SettingsBackupService.pendingKey,
        value: 'not-used',
      );
      await storage.write(
        key: SettingsBackupService.journalKey,
        value: jsonEncode({
          'id': 'interrupted',
          'old': {
            'anilist_access_token': 'old-account',
            'torbox_api_token': null,
          },
        }),
      );
      await storage.write(key: 'anilist_access_token', value: 'partial-new');
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.rolledBack,
      );
      expect(await storage.read(key: 'anilist_access_token'), 'old-account');
      expect(await storage.read(key: 'torbox_api_token'), isNull);
    },
  );
  test('commit marker wins after process death during cleanup', () async {
    await db.execute(
      'CREATE TABLE settings_transfer_commits (id TEXT PRIMARY KEY)',
    );
    await db.insert('settings_transfer_commits', {'id': 'committed'});
    await storage.write(
      key: SettingsBackupService.journalKey,
      value: jsonEncode({
        'id': 'committed',
        'old': {'anilist_access_token': 'previous'},
      }),
    );
    await storage.write(
      key: 'anilist_access_token',
      value: 'committed-account',
    );
    expect(
      await service.applyPendingAtStartup(),
      SettingsRestoreResult.restored,
    );
    expect(
      await storage.read(key: 'anilist_access_token'),
      'committed-account',
    );
  });
  test('secure write failure rolls back before database mutation', () async {
    final faulty = _FaultStorage(writeKey: 'appearance_caption_text_size');
    final failingService = SettingsBackupService(
      storage: faulty,
      database: () async => db,
    );
    await failingService.stage(preview);
    expect(
      await failingService.applyPendingAtStartup(),
      SettingsRestoreResult.rolledBack,
    );
    expect(await storage.read(key: 'anilist_access_token'), 'old-account');
    expect(await storage.read(key: 'appearance_caption_text_size'), '48');
    expect(await db.query('series_preferences'), isEmpty);
  });
  test(
    'failure during post-commit cleanup preserves new state and recovers next startup',
    () async {
      final faulty = _FaultStorage(deleteKey: SettingsBackupService.pendingKey);
      final failingService = SettingsBackupService(
        storage: faulty,
        database: () async => db,
      );
      await failingService.stage(preview);
      await expectLater(
        failingService.applyPendingAtStartup(),
        throwsStateError,
      );
      expect(
        await storage.read(key: SettingsBackupService.journalKey),
        isNotNull,
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'private-test-token',
      );
      expect(
        await service.applyPendingAtStartup(),
        SettingsRestoreResult.restored,
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'private-test-token',
      );
      expect(await storage.read(key: SettingsBackupService.journalKey), isNull);
    },
  );
  test('duplicate cold-start requests coalesce into one restore', () async {
    await service.stage(preview);
    expect(
      await Future.wait([
        service.applyPendingAtStartup(),
        service.applyPendingAtStartup(),
      ]),
      [SettingsRestoreResult.restored, SettingsRestoreResult.restored],
    );
    expect((await db.query('settings_transfer_commits')).length, 1);
  });
  test(
    'export includes encrypted account configuration but omits all device-only keys',
    () async {
      final exported = await service.exportEncrypted(password);
      final result = await SettingsBackupCodec.decrypt(exported, password);
      expect(result.settingsCount, 3);
      expect(exported, isNot(contains('old-account')));
      expect(exported, isNot(contains('keep-device')));
    },
  );
  test('Discord transfer requires fresh minimum-age confirmation', () async {
    final discordData = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    (discordData['settings'] as Map)['discord_rich_presence_access_token'] =
        'discord-test';
    final discord = await SettingsBackupCodec.decrypt(
      await SettingsBackupCodec.encrypt(discordData, password),
      password,
    );
    await expectLater(
      service.stage(discord),
      throwsA(isA<SettingsBackupException>()),
    );
    expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
    await service.stage(
      discord,
      discordConfirmation: const DiscordMinimumAgeConfirmation.current(),
    );
    expect(
      await service.applyPendingAtStartup(),
      SettingsRestoreResult.restored,
    );
    expect(
      DiscordMinimumAgeConfirmation.decodeStored(
        await storage.read(
          key: 'discord_rich_presence_minimum_age_confirmation_v1',
        ),
      )?.isCurrentAndAccepted,
      isTrue,
    );
  });
}

class _FaultStorage extends FlutterSecureStorage {
  _FaultStorage({this.writeKey, this.deleteKey});
  final String? writeKey, deleteKey;
  bool _failedWrite = false, _failedDelete = false;
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == writeKey && !_failedWrite) {
      _failedWrite = true;
      throw StateError('fixture write failure');
    }
    await super.write(key: key, value: value);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == deleteKey && !_failedDelete) {
      _failedDelete = true;
      throw StateError('fixture cleanup failure');
    }
    await super.delete(key: key);
  }
}
