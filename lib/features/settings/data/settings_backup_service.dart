import 'dart:convert';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:anime_tv/features/manga/domain/manga_page_bookmark.dart';
import 'dart:isolate';
import 'dart:math';

import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'settings_extension_bundle.dart';
import 'settings_preset_merge.dart';

/// Explicit portable-key registry. Never export the whole secure store or DB.
/// In-flight pairings, device identities, Android grants and diagnostics stay
/// local. Exact extension identities travel only in the separately verified
/// executable bundle, never by copying the native approval preference file.
const portableSettingsKeys = <String>{
  'settings_selected_debrid_provider',
  'settings_selected_tracking_provider',
  'appearance_interface_language',
  'appearance_interface_language_chosen_v1',
  'appearance_caption_text_color',
  'appearance_caption_background_color',
  'appearance_caption_text_size',
  'appearance_caption_outline_color',
  'appearance_caption_outline_width',
  'appearance_caption_position_v1',
  'appearance_thumbnail_scale',
  'appearance_interface_scale',
  'appearance_content_density',
  'appearance_content_density_scale',
  'appearance_home_layout_compactness',
  'navigation_chrome_scale',
  'navigation_expand_labels_on_focus',
  'navigation_expand_labels_default_migration_2026_10_01',
  'appearance_reduce_motion',
  'appearance_blur_effects',
  'player_seek_back_seconds',
  'player_seek_forward_seconds',
  'input_use_built_in_keyboard',
  'streaming_debrid_enabled',
  'streaming_web_enabled',
  'player_auto_skip_intros',
  'player_auto_skip_outros',
  'player_show_filler_indicators',
  'appearance_home_layout',
  'navigation_show_search',
  'navigation_show_home',
  'navigation_show_my_list',
  'navigation_show_discover',
  'navigation_show_calendar',
  'navigation_show_settings',
  'navigation_top_bar_order',
  'navigation_settings_entry_placement',
  'navigation_chrome_size',
  'home_show_featured_hero',
  'home_show_poster_metadata',
  'home_show_card_subtitles',
  'tracking_episode_update_threshold',
  'tracking_playback_start_migration_1_0_80',
  'appearance_interface_mode',
  'audio_navigation_sounds',
  'audio_click_sounds',
  'navigation_default_landing_page',
  'player_preferred_engine',
  'player_media3_surface_view_enabled',
  'player_media3_surface_migration_2_0_77',
  'player_preferred_audio',
  'player_preferred_audio_language',
  'player_preferred_captions',
  'player_preferred_caption_language',
  'privacy_anonymous_crash_reporting',
  'privacy_anonymous_usage_count',
  'streaming_debrid_sort',
  'streaming_source_priority',
  'streaming_web_quality_preference',
  'streaming_auto_pick_source_enabled',
  'streaming_auto_pick_source_type',
  'streaming_auto_pick_quality',
  'streaming_auto_pick_audio',
  'navigation_show_watch_together',
  'streaming_auto_pick_source_priority_v2',
  'streaming_auto_pick_quality_priority_v2',
  'streaming_direct_torrent_enabled',
  'player_external_handoff_enabled',
  'player_external_default_package',
  'player_external_default_label',
  'navigation_show_downloads',
  'appearance_show_title_style',
  'notifications_calendar_sub_releases',
  'notifications_calendar_dub_releases',
  'streaming_offline_downloads_enabled',
  'downloads_default_view',
  'features_manga_reader_enabled',
  'title_language_preference',
  'appearance_theme_palette_v1',
  'home_shelves_v1',
  'home_shelves_v2',
  'home_shelves_v3',
  'home_shelf_order_v1',
  'home_resume_shelves_manual_v1',
  'home_release_mode_v1',
  'automatic_app_updates',
  'app_update_channel',
  'settings_developer_mode',
  'initial_setup_completed_v1',
  'local_profile_index_v1',
  'local_profile_active_v1',
  'tracking_profile_index_v1',
  'simkl_public_client_id',
  'user_torrent_source_manifest_urls',
  userHttpStreamAddonsStorageKey,
  'aniyomi_experimental_repositories_v1',
  'auth_broker_base_url',
  'real_debrid_access_token',
  'real_debrid_refresh_token',
  'real_debrid_oauth_client_id',
  'real_debrid_oauth_client_secret',
  'real_debrid_access_expiry',
  'torbox_api_token',
  'all_debrid_api_key',
  'premiumize_api_key',
  'discord_rich_presence_enabled',
  'discord_rich_presence_access_token',
  'discord_rich_presence_refresh_token',
  'discord_rich_presence_token_type',
  'discord_rich_presence_expires_at',
  'discord_rich_presence_scopes',
  'local_media_jellyfin_base_url',
  'local_media_jellyfin_server_name',
  'local_media_jellyfin_server_version',
  'local_media_jellyfin_user_id',
  'local_media_jellyfin_username',
  'local_media_jellyfin_access_token',
  'local_media_plex_base_url',
  'local_media_plex_access_token',
  'local_media_plex_server_name',
  'local_media_plex_machine_identifier',
  'local_media_plex_server_version',
};
const _mangaPreferenceSuffixes = <String>{
  'mode',
  'direction',
  'spread',
  'fit',
  'background',
  'gap',
  'preload',
  'cover_alone',
  'invert_spread',
  'tap_zones',
  'book_animation',
  'keep_awake',
  'discord_title',
  'side_padding',
  'webtoon_gap',
  'dim_amount',
  'warmth',
  'grayscale',
  'invert_colors',
  'page_number',
  'double_tap_zoom',
  'tap_zone_layout',
  'invert_tap_zones',
  'rotation',
  'trim_borders',
};
final _trackingKey = RegExp(
  r'^(anilist|myanimelist|kitsu|simkl)_(access_token|refresh_token|token_expires_at)$',
);
final _trackingProfile = RegExp(
  r'^tracking_profile_(anilist|myanimelist|kitsu|simkl)_(active|(anilist|myanimelist|kitsu|simkl)-[a-f0-9]{20}_(access|refresh|expires))$',
);
final _mangaHashedKey = RegExp(
  r'^(manga_reader_series_v1_|manga_cover_choice_v1_)[a-f0-9]{64}$',
);
bool isPortableSettingsKey(String key) =>
    portableSettingsKeys.contains(key) ||
    _trackingKey.hasMatch(key) ||
    _trackingProfile.hasMatch(key) ||
    _mangaHashedKey.hasMatch(key) ||
    (key.startsWith('manga_reader_v1_') &&
        _mangaPreferenceSuffixes.contains(key.substring(16))) ||
    RegExp(
      r'^manga_source_credential_v1_[A-Za-z0-9_.:-]{1,128}$',
    ).hasMatch(key);

/// Shared presets never replace identities, credentials or their destinations.
/// Keep this separate from the full-backup registry: local/Wi-Fi transfers can
/// still restore accounts after explicit review.
bool isConfigurationSettingsKey(String key) =>
    isPortableSettingsKey(key) &&
    key != userHttpStreamAddonsStorageKey &&
    !_trackingKey.hasMatch(key) &&
    !_trackingProfile.hasMatch(key) &&
    !key.startsWith('manga_source_credential_v1_') &&
    !key.startsWith('local_profile_') &&
    !key.startsWith('tracking_profile_') &&
    !key.startsWith('real_debrid_') &&
    !key.startsWith('discord_rich_presence_') &&
    !key.startsWith('local_media_jellyfin_') &&
    !key.startsWith('local_media_plex_') &&
    !const {
      'initial_setup_completed_v1',
      'appearance_interface_language_chosen_v1',
      'torbox_api_token',
      'all_debrid_api_key',
      'premiumize_api_key',
      'auth_broker_base_url',
      'settings_selected_debrid_provider',
      'settings_selected_tracking_provider',
    }.contains(key);

class SettingsBackupException implements Exception {
  const SettingsBackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum SettingsBackupLinkKind {
  animeRepositories,
  mangaRepositories,
  webRepositories,
  torrentManifests,
  mangaCatalogs,
}

/// Display-only repository/source address. Never exposes a backup's account
/// fields, executable payloads, userinfo, URL queries or fragments.
class SettingsBackupSourceLink {
  const SettingsBackupSourceLink({required this.kind, required this.url});
  final SettingsBackupLinkKind kind;
  final String url;
}

/// The UI exposes counts/flags and explicit repository/source addresses only.
/// The credential-bearing payload stays private and must never be included in
/// telemetry, diagnostics, clipboard or logs.
class SettingsBackupPreview {
  SettingsBackupPreview._(
    this._data, {
    this.preservesExistingAccounts = false,
    this.keepsExistingPreferences = false,
  });
  final Map<String, dynamic> _data;
  final bool preservesExistingAccounts;
  final bool keepsExistingPreferences;

  /// A downloaded preset is an overlay, not an account migration. Discard any
  /// incoming account fields before review, not just when applying the import.
  SettingsBackupPreview asConfiguration({
    bool keepExistingPreferences = false,
  }) => SettingsBackupPreview._(
    {
      ..._data,
      'settings': {
        for (final entry in _settings.entries)
          if (isConfigurationSettingsKey(entry.key)) entry.key: entry.value,
      },
    },
    preservesExistingAccounts: true,
    keepsExistingPreferences: keepExistingPreferences,
  );
  Map<String, String> get _settings =>
      Map<String, String>.from(_data['settings'] as Map);
  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(
    _data['createdAt'] as int,
    isUtc: true,
  );
  int get settingsCount => (_data['settings'] as Map).length;
  int get seriesCount => (_data['series'] as List).length;
  int get sourceCount => repositoryLinks.length;
  int get reinstallCount => (_data['addons'] as List).length;
  late final List<SettingsBackupSourceLink> repositoryLinks =
      _readRepositoryLinks();

  List<SettingsBackupSourceLink> _readRepositoryLinks() {
    final links = <String, SettingsBackupSourceLink>{};
    void add(
      Object? value,
      SettingsBackupLinkKind kind, {
      bool manifest = false,
    }) {
      final uri = safePublicHttpsUri(value);
      if (uri == null ||
          (manifest && !uri.path.toLowerCase().endsWith('/manifest.json'))) {
        return;
      }
      final url =
          uri.toString().split(RegExp(r'[?#]')).first +
          (uri.hasQuery ? '?…' : '');
      links.putIfAbsent(
        '$kind|$url',
        () => SettingsBackupSourceLink(kind: kind, url: url),
      );
    }

    List<dynamic> storedList(
      String key,
      int limit, {
      bool rejectExcess = false,
    }) {
      try {
        final text = _settings[key];
        if (text == null) return const [];
        final decoded = jsonDecode(text);
        return decoded is List && (!rejectExcess || decoded.length <= limit)
            ? decoded.take(limit).toList(growable: false)
            : const [];
      } on FormatException {
        return const [];
      }
    }

    for (final item in storedList(
      'aniyomi_experimental_repositories_v1',
      20,
      rejectExcess: true,
    )) {
      if (item is! Map) continue;
      final kind = switch (item['kind']) {
        'anime' => SettingsBackupLinkKind.animeRepositories,
        'manga' => SettingsBackupLinkKind.mangaRepositories,
        _ => null,
      };
      if (kind != null) add(item['url'], kind);
    }
    for (final url in storedList('user_torrent_source_manifest_urls', 32)) {
      add(url, SettingsBackupLinkKind.torrentManifests, manifest: true);
    }
    for (final raw in _data['sources'] as List) {
      final row = raw as Map;
      final kind = switch (row['kind']) {
        'repository' => SettingsBackupLinkKind.mangaRepositories,
        'opds1' || 'opds2' => SettingsBackupLinkKind.mangaCatalogs,
        _ => null,
      };
      if (kind != null) add(row['url'], kind);
    }
    for (final raw in _data['repositories'] as List) {
      add((raw as Map)['url'], SettingsBackupLinkKind.webRepositories);
    }
    for (final raw in _data['addons'] as List) {
      add(
        (raw as Map)['repository_url'],
        SettingsBackupLinkKind.webRepositories,
      );
    }
    for (final raw in _extensions?['marketplace'] as List? ?? const []) {
      add(
        (raw as Map)['row']['repository_url'],
        SettingsBackupLinkKind.webRepositories,
      );
    }
    return List.unmodifiable(
      links.values.toList()..sort((left, right) {
        final kind = left.kind.index.compareTo(right.kind.index);
        return kind != 0 ? kind : left.url.compareTo(right.url);
      }),
    );
  }

  Map? get _extensions => _data['extensionBundle'] as Map?;
  int get androidExtensionCount =>
      (_extensions?['native'] as List? ?? const []).length;

  /// Explicitly reviewed desktop imports keep portable JavaScript extensions
  /// but never pass Android executable packages to a Windows installer.
  SettingsBackupPreview withoutAndroidExecutables() => SettingsBackupPreview._(
    {
      ..._data,
      if (_extensions != null)
        'extensionBundle': {..._extensions!, 'native': <dynamic>[]},
    },
    preservesExistingAccounts: preservesExistingAccounts,
    keepsExistingPreferences: keepsExistingPreferences,
  );

  /// Android and Windows share the backup schema, accounts and portable source
  /// code. Device-specific permissions, Android player choices and Discord
  /// OAuth are not Windows capabilities. Desktop sharing remains local opt-in.
  SettingsBackupPreview forWindowsImport() {
    final settings = {
      for (final entry in _settings.entries)
        if (!entry.key.startsWith('discord_rich_presence_'))
          entry.key: entry.value,
    };
    if (settings.containsKey('player_preferred_engine')) {
      settings['player_preferred_engine'] = 'mpv';
    }
    if (settings.containsKey('player_external_handoff_enabled')) {
      settings['player_external_handoff_enabled'] = 'false';
    }
    if (settings.containsKey('streaming_direct_torrent_enabled')) {
      settings['streaming_direct_torrent_enabled'] = 'false';
    }
    return SettingsBackupPreview._(
      {..._data, 'settings': settings},
      preservesExistingAccounts: preservesExistingAccounts,
      keepsExistingPreferences: keepsExistingPreferences,
    );
  }

  bool get hasExecutables => extensionCount > 0;
  int get extensionCount => _extensions == null
      ? 0
      : (_extensions!['native'] as List).length +
            (_extensions!['marketplace'] as List).length;
  List<String> get extensionNames => [
    for (final raw in _extensions?['native'] as List? ?? const [])
      (raw as Map)['identity']['packageName'] as String,
    for (final raw in _extensions?['marketplace'] as List? ?? const [])
      (raw as Map)['row']['id'] as String,
  ];
  bool get hasDiscord =>
      _settings['discord_rich_presence_access_token']?.isNotEmpty == true;
  bool get enablesDirectPeers =>
      _settings['streaming_direct_torrent_enabled'] == 'true';
  bool get enablesReporting =>
      _settings['privacy_anonymous_crash_reporting'] == 'true' ||
      _settings['privacy_anonymous_usage_count'] == 'true';
  bool get hasHttpServers => const [
    'local_media_jellyfin_base_url',
    'local_media_plex_base_url',
  ].any((k) => _settings[k]?.startsWith('http:') == true);
  bool get hasAccountServerOverride =>
      _settings['auth_broker_base_url']?.isNotEmpty == true;
}

class SettingsBackupCodec {
  static const format = 'tetotv-settings-backup';
  static const iterations = 600000;
  static const maximumPlaintextBytes = 16 * 1024 * 1024;
  static const maximumEnvelopeBytes = 24 * 1024 * 1024;
  static const _aad = '$format|1|AES-256-GCM|PBKDF2-HMAC-SHA256|600000';

  /// Explicitly unprotected portable file. Never describe this as encrypted.
  static String encodeLocal(Map<String, dynamic> data) {
    validate(data);
    return jsonEncode({
      'format': format,
      'version': 2,
      'protection': 'none',
      'data': data,
    });
  }

  static bool isUnprotected(String envelope) {
    if (utf8.encode(envelope).length > maximumEnvelopeBytes) {
      throw const SettingsBackupException('The backup file is too large.');
    }
    try {
      final value = jsonDecode(envelope);
      return value is Map && value['protection'] == 'none';
    } catch (_) {
      throw const SettingsBackupException(
        'This backup is damaged or unsupported. Nothing was changed.',
      );
    }
  }

  static SettingsBackupPreview decodeLocal(String envelope) {
    try {
      if (!isUnprotected(envelope)) throw const FormatException();
      final value = jsonDecode(envelope);
      _keys(value, {'format', 'version', 'protection', 'data'});
      if (value['format'] != format || value['version'] != 2) {
        throw const FormatException();
      }
      validate(value['data']);
      return SettingsBackupPreview._(
        Map<String, dynamic>.from(value['data'] as Map),
      );
    } catch (_) {
      throw const SettingsBackupException(
        'This backup contains invalid or unsupported settings. Nothing was changed.',
      );
    }
  }

  /// The 256-bit key arrives out-of-band in the receiver's QR/link. It is
  /// never included in the HTTP request or persisted as a backup password.
  static Future<String> encryptTransfer(
    Map<String, dynamic> data,
    SecretKey key,
    String session,
  ) async {
    validate(data);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: key,
      nonce: _random(12),
      aad: utf8.encode('tetotv-local-transfer|1|data|$session'),
    );
    return jsonEncode({
      'format': 'tetotv-local-transfer',
      'version': 1,
      'session': session,
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'ciphertext': base64Encode(box.cipherText),
    });
  }

  static Future<SettingsBackupPreview> decryptTransfer(
    String envelope,
    SecretKey key,
    String session,
  ) async {
    try {
      if (utf8.encode(envelope).length > maximumEnvelopeBytes) {
        throw const FormatException();
      }
      final value = jsonDecode(envelope);
      _keys(value, {
        'format',
        'version',
        'session',
        'nonce',
        'mac',
        'ciphertext',
      });
      if (value['format'] != 'tetotv-local-transfer' ||
          value['version'] != 1 ||
          value['session'] != session) {
        throw const FormatException();
      }
      final nonce = base64Decode(value['nonce'] as String);
      final mac = base64Decode(value['mac'] as String);
      final ciphertext = base64Decode(value['ciphertext'] as String);
      if (nonce.length != 12 ||
          mac.length != 16 ||
          ciphertext.isEmpty ||
          ciphertext.length > maximumPlaintextBytes) {
        throw const FormatException();
      }
      final plaintext = await AesGcm.with256bits().decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
        aad: utf8.encode('tetotv-local-transfer|1|data|$session'),
      );
      final data = jsonDecode(utf8.decode(plaintext));
      validate(data);
      return SettingsBackupPreview._(Map<String, dynamic>.from(data as Map));
    } catch (_) {
      throw const SettingsBackupException(
        'The transfer could not be verified. Nothing was changed.',
      );
    }
  }

  static Future<String> encrypt(
    Map<String, dynamic> data,
    String password,
  ) async {
    _password(password);
    validate(data);
    return Isolate.run(() async {
      final salt = _random(16);
      final nonce = _random(12);
      final key = await _derive(password, salt);
      final box = await AesGcm.with256bits().encrypt(
        utf8.encode(jsonEncode(data)),
        secretKey: key,
        nonce: nonce,
        aad: utf8.encode(_aad),
      );
      return jsonEncode({
        'format': format,
        'version': 1,
        'cipher': 'AES-256-GCM',
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': iterations,
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'mac': base64Encode(box.mac.bytes),
        'ciphertext': base64Encode(box.cipherText),
      });
    });
  }

  static Future<SettingsBackupPreview> decrypt(
    String envelope,
    String password,
  ) async {
    _password(password);
    if (utf8.encode(envelope).length > maximumEnvelopeBytes) {
      throw const SettingsBackupException('The backup file is too large.');
    }
    try {
      final data = await Isolate.run(() async {
        final value = jsonDecode(envelope);
        _keys(value, {
          'format',
          'version',
          'cipher',
          'kdf',
          'iterations',
          'salt',
          'nonce',
          'mac',
          'ciphertext',
        });
        if (value['format'] != format ||
            value['version'] != 1 ||
            value['cipher'] != 'AES-256-GCM' ||
            value['kdf'] != 'PBKDF2-HMAC-SHA256' ||
            value['iterations'] != iterations) {
          throw const FormatException();
        }
        final salt = base64Decode(value['salt'] as String);
        final nonce = base64Decode(value['nonce'] as String);
        final mac = base64Decode(value['mac'] as String);
        final ciphertext = base64Decode(value['ciphertext'] as String);
        if (salt.length != 16 ||
            nonce.length != 12 ||
            mac.length != 16 ||
            ciphertext.length > maximumPlaintextBytes ||
            ciphertext.isEmpty) {
          throw const FormatException();
        }
        final plaintext = await AesGcm.with256bits().decrypt(
          SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
          secretKey: await _derive(password, salt),
          aad: utf8.encode(_aad),
        );
        final parsed = jsonDecode(utf8.decode(plaintext));
        validate(parsed);
        return parsed as Map<String, dynamic>;
      });
      return SettingsBackupPreview._(data);
    } catch (_) {
      throw const SettingsBackupException(
        'The password is incorrect, or this backup is damaged or unsupported. Nothing was changed.',
      );
    }
  }

  static void validate(Object? data) {
    try {
      _keys(data, {
        'version',
        'createdAt',
        'settings',
        'series',
        'mangaPreferences',
        'sources',
        'repositories',
        'addons',
        if (data is Map && data['version'] == 2) 'extensionBundle',
      });
      final map = data as Map;
      if (!const {1, 2}.contains(map['version']) ||
          map['createdAt'] is! int ||
          (map['createdAt'] as int) < 0 ||
          (map['createdAt'] as int) > 4102444800000 ||
          utf8.encode(jsonEncode(map)).length > maximumPlaintextBytes) {
        throw const FormatException();
      }
      if (map['version'] == 2) {
        PortableExtensionBundle.validate(map['extensionBundle']);
      }
      final settings = map['settings'];
      if (settings is! Map || settings.length > 4000) {
        throw const FormatException();
      }
      for (final entry in settings.entries) {
        if (entry.key == userHttpStreamAddonsStorageKey &&
            entry.value is String) {
          decodeHttpStreamAddons(entry.value as String);
        }
        if (entry.key is! String ||
            !isPortableSettingsKey(entry.key as String) ||
            entry.value is! String ||
            (entry.value as String).length > 65536 ||
            (entry.value as String).contains('\u0000')) {
          throw const FormatException();
        }
        if (entry.key == 'auth_broker_base_url') {
          final uri = Uri.tryParse(entry.value as String);
          if (uri == null ||
              safePublicHttpsUri(entry.value) == null ||
              uri.hasQuery ||
              uri.hasFragment) {
            throw const FormatException();
          }
        }
      }
      for (final table in [
        'series',
        'mangaPreferences',
        'sources',
        'repositories',
        'addons',
      ]) {
        final rows = map[table];
        if (rows is! List || rows.length > 4000) throw const FormatException();
        final identities = <String>{};
        for (final row in rows) {
          final schema = _tableColumns[table]!;
          _keys(row, schema);
          for (final key in schema) {
            final value = (row as Map)[key];
            if (key == 'enabled' || key == 'is_default') {
              if (value is! int ||
                  (value != 0 && value != 1) ||
                  (key == 'is_default' && value != 0)) {
                throw const FormatException();
              }
            } else if (key == 'updated_at' || key == 'anilist_media_id') {
              if (value is! int ||
                  value < 0 ||
                  value > (key == 'updated_at' ? 4102444800000 : 2147483647) ||
                  (key == 'anilist_media_id' && value == 0)) {
                throw const FormatException();
              }
            } else {
              if (value is! String ||
                  value.isEmpty ||
                  value.length >
                      (key == 'preferences_json'
                          ? 65536
                          : key == 'url' || key == 'repository_url'
                          ? 2048
                          : key == 'id' ||
                                key == 'owner_key' ||
                                key == 'scope_key'
                          ? 128
                          : key == 'kind'
                          ? 64
                          : 256) ||
                  value.contains('\u0000')) {
                throw const FormatException();
              }
              if (key == 'url' || key == 'repository_url') {
                if (safePublicHttpsUri(value) == null) {
                  throw const FormatException();
                }
              }
              if (key == 'preferences_json' && jsonDecode(value) is! Map) {
                throw const FormatException();
              }
              if (table == 'mangaPreferences' &&
                  key == 'preferences_json' &&
                  (row['scope_key'] as String).startsWith('page_bookmarks.')) {
                final data = validateMangaPageBookmarks(jsonDecode(value));
                if (row['scope_key'] !=
                    mangaPageBookmarkScope(
                      data['sourceId'] as String,
                      data['entryId'] as String,
                    )) {
                  throw const FormatException();
                }
              }
            }
          }
          final identity = switch (table) {
            'series' => row['anilist_media_id'].toString(),
            'mangaPreferences' => jsonEncode([
              row['owner_key'],
              row['scope_key'],
            ]),
            'repositories' => row['url'] as String,
            _ => row['id'] as String,
          };
          if (!identities.add(identity)) throw const FormatException();
        }
      }
    } catch (_) {
      throw const SettingsBackupException(
        'This backup contains invalid or unsupported settings. Nothing was changed.',
      );
    }
  }

  static void _password(String password) {
    if (password.isEmpty || password.length > 1024) {
      throw const SettingsBackupException(
        'Enter a password of up to 1024 characters, or use the password-free transfer.',
      );
    }
  }

  static Future<SecretKey> _derive(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  static List<int> _random(int count) {
    final random = Random.secure();
    return List.generate(count, (_) => random.nextInt(256));
  }

  static void _keys(Object? value, Set<String> keys) {
    if (value is! Map ||
        value.length != keys.length ||
        value.keys.any((k) => !keys.contains(k))) {
      throw const FormatException();
    }
  }
}

const _tableColumns = <String, Set<String>>{
  'series': {'anilist_media_id', 'preferences_json', 'updated_at'},
  'mangaPreferences': {
    'owner_key',
    'scope_key',
    'preferences_json',
    'updated_at',
  },
  'sources': {'id', 'url', 'name', 'kind', 'enabled', 'updated_at'},
  'repositories': {'url', 'enabled', 'is_default', 'updated_at'},
  // Legacy reinstallation hints. Version-2 data carries verified programs in
  // extensionBundle; version-1 backups remain compatible without any programs.
  'addons': {'id', 'repository_url', 'enabled'},
};

enum SettingsRestoreResult { none, restored, rolledBack }

/// Restore runs only at cold startup, before account controllers or network
/// providers. A secure rollback journal plus SQLite commit marker makes a
/// process death recoverable without booting with a mixed set of accounts.
class SettingsBackupService {
  SettingsBackupService({
    required this.storage,
    required this.database,
    this.extensions,
    this.allowPluginTransfers = true,
  });
  final FlutterSecureStorage storage;
  final Future<Database> Function() database;
  final SettingsExtensionBridge? extensions;
  final bool allowPluginTransfers;

  SettingsBackupPreview reviewPreview(SettingsBackupPreview preview) {
    if (allowPluginTransfers) return preview;
    final data = {
      ...preview._data,
      'version': 1,
      'sources': <dynamic>[],
      'repositories': <dynamic>[],
      'addons': <dynamic>[],
      'settings': {
        for (final entry in preview._settings.entries)
          if (entry.key != 'aniyomi_experimental_repositories_v1')
            entry.key: entry.value,
      },
    }..remove('extensionBundle');
    return SettingsBackupPreview._(
      data,
      preservesExistingAccounts: preview.preservesExistingAccounts,
      keepsExistingPreferences: preview.keepsExistingPreferences,
    );
  }
  static const pendingKey = 'settings_transfer_pending_v1';
  static const journalKey = 'settings_transfer_journal_v1';
  static const resultKey = 'settings_transfer_result_v1';
  static const configurationResultKey = 'settings_config_restored_v1';
  static const reinstallKey = 'settings_transfer_reinstall_v1';
  static const extensionsRestoredKey =
      'settings_transfer_extensions_restored_v1';
  static const _discordConsentKey =
      'discord_rich_presence_minimum_age_confirmation_v1';
  static Future<SettingsRestoreResult>? _startupRestore;

  Future<String> exportEncrypted(String password) async {
    return SettingsBackupCodec.encrypt(await _capture(), password);
  }

  Future<String> exportLocal({String? password}) async {
    final data = await _capture();
    return password == null || password.isEmpty
        ? SettingsBackupCodec.encodeLocal(data)
        : SettingsBackupCodec.encrypt(data, password);
  }

  Future<String> exportForTransfer(SecretKey key, String session) async =>
      SettingsBackupCodec.encryptTransfer(await _capture(), key, session);

  Future<Map<String, dynamic>> _capture() async {
    final first = await _captureSettings();
    final db = await database();
    final exportPlugins = allowPluginTransfers && extensions != null;
    final data = await db.transaction(
      (tx) async => <String, dynamic>{
        'version': exportPlugins ? 2 : 1,
        'createdAt': DateTime.now().toUtc().millisecondsSinceEpoch,
        'settings': first,
        'series': await tx.query('series_preferences'),
        'mangaPreferences': await tx.query('manga_reader_preferences'),
        'sources': await tx.query('manga_sources'),
        'repositories': await tx.query(
          'addon_repositories',
          where: 'is_default = 0',
        ),
        'addons': await tx.query(
          'installed_addons',
          columns: ['id', 'repository_url', 'enabled'],
        ),
        if (exportPlugins)
          'extensionBundle': {
            'native': <dynamic>[],
            'marketplace': [
              for (final row in await tx.query('installed_addons'))
                PortableExtensionBundle.marketplaceEntry(row),
            ],
          },
      },
    );
    if (exportPlugins) {
      try {
        (data['extensionBundle'] as Map)['native'] = await extensions!
            .exportNative();
      } catch (_) {
        throw const SettingsBackupException(
          'Extensions could not be exported safely. Nothing was sent.',
        );
      }
    }
    final second = await _captureSettings();
    if (!_same(first, second)) {
      throw const SettingsBackupException(
        'Account settings changed during export. Wait a moment and try again.',
      );
    }
    SettingsBackupCodec.validate(data);
    return data;
  }

  Future<Map<String, String>> _captureSettings() async {
    final all = await storage.readAll();
    if (all.keys.any(
      (k) => k.startsWith('tracking_credentials_') && k.endsWith('_journal_v1'),
    )) {
      throw const SettingsBackupException(
        'An account update is in progress. Wait a moment and try again.',
      );
    }
    return {
      for (final entry in all.entries)
        if (isPortableSettingsKey(entry.key)) entry.key: entry.value,
    };
  }

  Future<void> stage(
    SettingsBackupPreview preview, {
    DiscordMinimumAgeConfirmation? discordConfirmation,
    bool approveExtensions = false,
  }) async {
    preview = reviewPreview(preview);
    if (PlatformCapabilities.windows) preview = preview.forWindowsImport();
    SettingsBackupCodec.validate(preview._data);
    if (preview.hasExecutables && (!approveExtensions || extensions == null)) {
      throw const SettingsBackupException(
        'Review and approve the included extension code before importing.',
      );
    }
    if (preview.hasDiscord &&
        discordConfirmation?.isCurrentAndAccepted != true) {
      throw const SettingsBackupException(
        'Confirm the Discord age requirement before importing this account.',
      );
    }
    if (await storage.read(key: journalKey) != null ||
        await storage.read(key: pendingKey) != null) {
      throw const SettingsBackupException(
        'A settings import is already pending. Close and reopen TetoTV first.',
      );
    }
    if (preview.preservesExistingAccounts) {
      try {
        mergePresetSettings(
          preview._settings,
          await storage.readAll(),
          keepExistingPreferences: preview.keepsExistingPreferences,
        );
      } catch (_) {
        throw const SettingsBackupException(
          'Source lists could not be merged safely. Check repository limits and saved source settings. Nothing was imported.',
        );
      }
    }
    final id = base64UrlEncode(SettingsBackupCodec._random(18));
    final data = Map<String, dynamic>.from(preview._data);
    String? extensionImportId;
    if (preview.hasExecutables) {
      final db = await database();
      await _ensureExtensionJobs(db);
      String? token;
      try {
        final incoming = preview._extensions!['native'] as List;
        final native = preview.preservesExistingAccounts && incoming.isNotEmpty
            ? nativePresetAdditions(incoming, await extensions!.exportNative())
            : incoming;
        token = native.isEmpty ? null : await extensions!.prepareNative(native);
        await db.insert('settings_extension_imports', {
          'id': id,
          'marketplace_json': jsonEncode(preview._extensions!['marketplace']),
          'native_token': token,
        });
        extensionImportId = id;
      } catch (_) {
        if (token != null) await extensions!.discardNative(token);
        throw const SettingsBackupException(
          'Extension verification failed. Nothing was imported.',
        );
      }
    }
    // Executable bytes stay in private artifact/DB storage, not Android's
    // encrypted preference XML or the secure account rollback journal.
    data.remove('extensionBundle');
    data['version'] = 1;
    try {
      await storage.write(
        key: pendingKey,
        value: jsonEncode({
          'id': id,
          'data': data,
          'extensionImportId': ?extensionImportId,
          if (preview.preservesExistingAccounts) 'configurationOnly': true,
          if (preview.keepsExistingPreferences) 'keepExistingPreferences': true,
          'discordConfirmation': preview.hasDiscord
              ? discordConfirmation!.toJson()
              : null,
        }),
      );
    } catch (_) {
      if (extensionImportId != null) {
        await _discardExtensionJob(extensionImportId);
      }
      rethrow;
    }
  }

  Future<void> cancelPending() async {
    if (await storage.read(key: journalKey) != null) {
      throw const SettingsBackupException(
        'The import has already started. Reopen TetoTV to finish recovery.',
      );
    }
    final pending = await storage.read(key: pendingKey);
    final extensionId = pending == null
        ? null
        : (jsonDecode(pending) as Map)['extensionImportId'] as String?;
    await storage.delete(key: pendingKey);
    if (extensionId != null) await _discardExtensionJob(extensionId);
  }

  Future<SettingsRestoreResult> applyPendingAtStartup() => _startupRestore ??=
      _applyPendingAtStartup().whenComplete(() => _startupRestore = null);

  Future<SettingsRestoreResult> _applyPendingAtStartup() async {
    final journalText = await storage.read(key: journalKey);
    final pendingText = await storage.read(key: pendingKey);
    if (journalText == null && pendingText == null) {
      return SettingsRestoreResult.none;
    }
    final db = await database();
    await db.execute(
      'CREATE TABLE IF NOT EXISTS settings_transfer_commits (id TEXT PRIMARY KEY)',
    );
    if (journalText != null) {
      final journal = jsonDecode(journalText) as Map<String, dynamic>;
      final id = journal['id'] as String;
      final committed = (await db.query(
        'settings_transfer_commits',
        where: 'id = ?',
        whereArgs: [id],
      )).isNotEmpty;
      if (!committed) {
        await _writeSettings(Map<String, String?>.from(journal['old'] as Map));
      }
      await _finish(
        committed
            ? SettingsRestoreResult.restored
            : SettingsRestoreResult.rolledBack,
      );
      return committed
          ? SettingsRestoreResult.restored
          : SettingsRestoreResult.rolledBack;
    }
    final pending = jsonDecode(pendingText!) as Map<String, dynamic>;
    final originalData = pending['data'];
    SettingsBackupCodec.validate(originalData);
    final id = pending['id'] as String;
    var preview = reviewPreview(
      SettingsBackupPreview._(Map<String, dynamic>.from(originalData as Map)),
    );
    final data = preview._data;
    final configurationOnly = pending['configurationOnly'] == true;
    if (configurationOnly) {
      preview = preview.asConfiguration(
        keepExistingPreferences: pending['keepExistingPreferences'] == true,
      );
    }
    final all = await storage.readAll();
    // Config imports never write account keys at all. Tokens refreshed since
    // review stay untouched and are not copied into the rollback journal.
    final next = <String, String?>{};
    try {
      next.addAll(
        configurationOnly
            ? mergePresetSettings(
                preview._settings,
                all,
                keepExistingPreferences: preview.keepsExistingPreferences,
              )
            : preview._settings,
      );
    } catch (_) {
      await _finish(SettingsRestoreResult.rolledBack);
      return SettingsRestoreResult.rolledBack;
    }
    final configurationNeedsSetup =
        configurationOnly && all['initial_setup_completed_v1'] != 'true';
    if (configurationNeedsSetup) {
      // A publisher's onboarding flags must never skip the receiver's setup.
      // Keep imported choices, but confirm Language and link local accounts.
      next.addAll({
        'initial_setup_completed_v1': 'false',
        'initial_setup_started_v1': 'true',
        'appearance_interface_language_chosen_v1': 'false',
        configurationSetupPendingStorageKey: 'true',
      });
    }
    if (preview.hasDiscord) {
      next[_discordConsentKey] = DiscordMinimumAgeConfirmation.parseExact(
        pending['discordConfirmation'],
      ).encodeForStorage();
    }
    if (allowPluginTransfers) next[reinstallKey] = jsonEncode(data['addons']);
    final keys = {
      if (!configurationOnly)
        ...all.keys.where(
          (key) =>
              isPortableSettingsKey(key) &&
              (allowPluginTransfers ||
                  key != 'aniyomi_experimental_repositories_v1'),
        ),
      if (!configurationOnly) configurationSetupPendingStorageKey,
      ...next.keys,
    };
    // Pairing capabilities expire. Tracker mutations are cleared for a full
    // account restore only; config overlays leave existing account work alone.
    keys.addAll(
      all.keys.where(
        (key) =>
            key == 'phone_setup_pairing_session_v1' ||
            key == 'initial_setup_started_v1' ||
            key == 'initial_setup_step_v1' ||
            key == 'phone_setup_extensions_pending_v1' ||
            (!configurationOnly &&
                (key == 'manga_tracking_links_outbox_v1' ||
                    (key.startsWith('tracking_credentials_') &&
                        key.endsWith('_journal_v1')))),
      ),
    );
    final old = {for (final key in keys) key: all[key]};
    // Full backups replace portable state; configuration overlays keep omitted
    // preferences and all current accounts. Local capabilities still expire.
    for (final key in keys) {
      next.putIfAbsent(key, () => null);
    }
    await storage.write(
      key: journalKey,
      value: jsonEncode({
        'id': id,
        'old': old,
        if (configurationOnly) 'configurationOnly': true,
        if (configurationNeedsSetup) 'configurationNeedsSetup': true,
        if (pending['extensionImportId'] != null)
          'extensionImportId': pending['extensionImportId'],
      }),
    );
    var committed = false;
    try {
      await _writeSettings(next);
      await db.transaction((tx) async {
        for (final pair in const {
          'series': 'series_preferences',
          'mangaPreferences': 'manga_reader_preferences',
          'sources': 'manga_sources',
          'repositories': 'addon_repositories',
        }.entries) {
          // Preserve source FK identity/history: upsert rows, never REPLACE/delete.
          for (final raw in data[pair.key] as List) {
            final row = Map<String, Object?>.from(raw as Map);
            final primary = switch (pair.key) {
              'series' => ['anilist_media_id'],
              'mangaPreferences' => ['owner_key', 'scope_key'],
              'sources' => ['id'],
              _ => ['url'],
            };
            final where = primary.map((k) => '$k = ?').join(' AND ');
            final values = primary.map((k) => row[k]).toList();
            if (configurationOnly && pair.key == 'sources') {
              final existing = await tx.query(
                pair.value,
                where: where,
                whereArgs: values,
              );
              // Do not retarget saved source credentials to a new destination.
              if (existing.isNotEmpty &&
                  (existing.single['url'] != row['url'] ||
                      existing.single['kind'] != row['kind'])) {
                throw const SettingsBackupException(
                  'A source conflicts with an existing source. Nothing was imported.',
                );
              }
            }
            final existing = await tx.query(
              pair.value,
              where: where,
              whereArgs: values,
            );
            if (existing.isEmpty) {
              await tx.insert(pair.value, row);
            } else {
              if (configurationOnly) {
                if (pair.key == 'sources' || pair.key == 'repositories') {
                  continue;
                }
                final before =
                    jsonDecode(existing.single['preferences_json']! as String)
                        as Map;
                final after =
                    jsonDecode(row['preferences_json']! as String) as Map;
                if (pair.key == 'mangaPreferences' &&
                    (row['scope_key']! as String).startsWith(
                      'page_bookmarks.',
                    )) {
                  final oldMarks = validateMangaPageBookmarks(before);
                  final newMarks = validateMangaPageBookmarks(after);
                  if (oldMarks['sourceId'] != newMarks['sourceId'] ||
                      oldMarks['entryId'] != newMarks['entryId']) {
                    throw const FormatException();
                  }
                  final marks = <String, dynamic>{};
                  for (final raw in [
                    ...oldMarks['bookmarks'] as List,
                    ...newMarks['bookmarks'] as List,
                  ]) {
                    marks.putIfAbsent(
                      MangaPageBookmark.fromJson(raw).key,
                      () => raw,
                    );
                  }
                  row['preferences_json'] = jsonEncode(
                    validateMangaPageBookmarks({
                      ...oldMarks,
                      'bookmarks': marks.values.toList(),
                    }),
                  );
                } else {
                  row['preferences_json'] = jsonEncode(
                    preview.keepsExistingPreferences
                        ? {...after, ...before}
                        : {...before, ...after},
                  );
                }
              }
              await tx.update(pair.value, row, where: where, whereArgs: values);
            }
          }
        }
        for (final raw in data['addons'] as List) {
          if (configurationOnly) continue;
          final hint = raw as Map;
          await tx.update(
            'installed_addons',
            {'enabled': hint['enabled']},
            where: 'id = ? AND repository_url = ?',
            whereArgs: [hint['id'], hint['repository_url']],
          );
        }
        final extensionId = pending['extensionImportId'] as String?;
        if (allowPluginTransfers && extensionId != null) {
          final job = await _extensionJob(tx, extensionId);
          final entries =
              jsonDecode(job['marketplace_json']! as String) as List;
          PortableExtensionBundle.validate({
            'native': [],
            'marketplace': entries,
          });
          for (final entry in entries) {
            final row = Map<String, Object?>.from((entry as Map)['row'] as Map);
            final previous = await tx.query(
              'installed_addons',
              where: 'id = ? COLLATE NOCASE',
              whereArgs: [row['id']],
            );
            if (configurationOnly && previous.isNotEmpty) {
              if (!marketplacePresetIsUpgrade(previous.single, row)) continue;
              row['enabled'] = previous.single['enabled'];
              row['installed_at'] = previous.single['installed_at'];
            }
            if (previous.any(
              (item) => item['repository_url'] != row['repository_url'],
            )) {
              throw const SettingsBackupException(
                'An extension belongs to a different repository. Nothing was imported.',
              );
            }
            await tx.delete(
              'installed_addons',
              where: 'id = ? COLLATE NOCASE',
              whereArgs: [row['id']],
            );
            await tx.insert('installed_addons', row);
          }
        }
        await tx.insert('settings_transfer_commits', {'id': id});
      });
      committed = true;
      await _finish(SettingsRestoreResult.restored);
      return SettingsRestoreResult.restored;
    } catch (_) {
      if (committed) rethrow; // Recovery sees the marker; never undo only half.
      // A database response can fail after its commit reached disk. Resolve
      // that ambiguity before attempting a secure-storage rollback.
      if ((await db.query(
        'settings_transfer_commits',
        where: 'id = ?',
        whereArgs: [id],
      )).isNotEmpty) {
        await _finish(SettingsRestoreResult.restored);
        return SettingsRestoreResult.restored;
      }
      await _writeSettings(old);
      await _finish(SettingsRestoreResult.rolledBack);
      return SettingsRestoreResult.rolledBack;
    }
  }

  Future<void> _writeSettings(Map<String, String?> values) async {
    for (final entry in values.entries) {
      if (entry.value == null) {
        await storage.delete(key: entry.key);
      } else {
        await storage.write(key: entry.key, value: entry.value);
      }
    }
  }

  Future<void> _finish(SettingsRestoreResult result) async {
    final pending =
        await storage.read(key: journalKey) ??
        await storage.read(key: pendingKey);
    final extensionId = pending == null
        ? null
        : (jsonDecode(pending) as Map)['extensionImportId'] as String?;
    if (allowPluginTransfers &&
        result == SettingsRestoreResult.restored &&
        extensionId != null) {
      final job = await _extensionJob(await database(), extensionId);
      final token = job['native_token'] as String?;
      if (token != null) {
        if (extensions == null) {
          throw const SettingsBackupException(
            'Extension restore is unavailable. Reopen TetoTV to retry.',
          );
        }
        // Idempotent native verification/approval runs AFTER the DB commit and
        // BEFORE clearing the recovery marker or starting extension providers.
        await extensions!.commitNative(token);
      }
    }
    await storage.write(key: resultKey, value: result.name);
    if (result == SettingsRestoreResult.restored &&
        pending != null &&
        (jsonDecode(pending) as Map)['configurationOnly'] == true) {
      await storage.write(key: configurationResultKey, value: 'true');
      final metadata = jsonDecode(pending) as Map;
      await storage.write(
        key: configurationAppliedNoticeStorageKey,
        value: SettingsConfigAppliedNotice(
          id: metadata['id'] as String,
          needsSetup: metadata['configurationNeedsSetup'] == true,
        ).encode(),
      );
    } else {
      await storage.delete(key: configurationResultKey);
    }
    await storage.write(
      key: extensionsRestoredKey,
      value:
          (allowPluginTransfers &&
                  result == SettingsRestoreResult.restored &&
                  extensionId != null)
              .toString(),
    );
    // Journal is cleared last: interrupted cleanup remains recoverable.
    await storage.delete(key: pendingKey);
    await storage.delete(key: journalKey);
    if (extensionId != null) await _discardExtensionJob(extensionId);
  }

  Future<void> _ensureExtensionJobs(Database db) => db.execute('''
    CREATE TABLE IF NOT EXISTS settings_extension_imports (
      id TEXT PRIMARY KEY, marketplace_json TEXT NOT NULL, native_token TEXT
    )
  ''');

  Future<Map<String, Object?>> _extensionJob(
    DatabaseExecutor db,
    String id,
  ) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{24}$').hasMatch(id)) {
      throw const FormatException();
    }
    final rows = await db.query(
      'settings_extension_imports',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.length != 1) {
      throw const FormatException('Missing extension restore');
    }
    return rows.single;
  }

  Future<void> _discardExtensionJob(String id) async {
    // Best-effort artifact cleanup only after pending/recovery markers clear.
    // A cleanup interruption never rolls back a successfully committed import.
    try {
      final db = await database();
      final job = await _extensionJob(db, id);
      final token = job['native_token'] as String?;
      if (token != null) await extensions?.discardNative(token);
      await db.delete(
        'settings_extension_imports',
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (_) {
      /* private, non-executing staging artifact remains */
    }
  }

  static bool _same(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
}
