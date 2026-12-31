import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/settings_preset_merge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const localFixture = String.fromEnvironment('TETOTV_LOCAL_PRESET_FIXTURE');
  test(
    'owner-supplied preset validates and merges without replacing personal sources',
    () async {
      final text = await File(localFixture).readAsString();
      final preview = SettingsBackupCodec.decodeLocal(text).asConfiguration();
      final data = (jsonDecode(text) as Map)['data'] as Map;
      expect(preview.hasExecutables, isTrue);
      final settings = Map<String, String>.from(data['settings'] as Map);
      final merged = mergePresetSettings(settings, {
        'aniyomi_experimental_repositories_v1':
            '[{"url":"https://personal.example/repo.json","kind":"manga","enabled":false}]',
        'user_torrent_source_manifest_urls':
            '["https://personal.example/manifest.json"]',
      }, keepExistingPreferences: false);
      expect(
        (jsonDecode(merged['aniyomi_experimental_repositories_v1']!) as List)
            .first['url'],
        'https://personal.example/repo.json',
      );
      expect(
        (jsonDecode(merged['user_torrent_source_manifest_urls']!) as List)
            .first,
        'https://personal.example/manifest.json',
      );
      final native = (data['extensionBundle'] as Map)['native'] as List;
      final current = Map<String, dynamic>.from(native.first as Map);
      current['identity'] = {
        ...current['identity'] as Map,
        'versionCode': ((current['identity'] as Map)['versionCode'] as int) + 1,
      };
      // No APK is installed or executed: verify only the merge plan and hashes.
      expect(
        nativePresetAdditions(native, [current]).length,
        native.length - 1,
      );
    },
    skip: localFixture.isEmpty,
  );

  const native = 'aniyomi_experimental_repositories_v1';
  const torrent = 'user_torrent_source_manifest_urls';
  Map<String, Object> repo(
    String name, {
    bool enabled = true,
    String kind = 'manga',
  }) => {
    'url': 'https://$name.example/repo.json',
    'kind': kind,
    'enabled': enabled,
  };
  for (final keep in [false, true]) {
    test(
      'preset source union keeps existing choices; keep preferences=$keep',
      () {
        final merged = mergePresetSettings(
          {
            'appearance_caption_text_size': '12',
            'player_preferred_audio_language': 'spa',
            native: jsonEncode([repo('shared'), repo('new')]),
            torrent: jsonEncode([
              'https://shared.example/manifest.json',
              'https://new.example/manifest.json',
            ]),
          },
          {
            'appearance_caption_text_size': '30',
            native: jsonEncode([
              repo('personal'),
              repo('shared', enabled: false),
            ]),
            torrent: jsonEncode([
              'https://personal.example/manifest.json',
              'https://shared.example/manifest.json',
            ]),
          },
          keepExistingPreferences: keep,
        );
        final repositories = jsonDecode(merged[native]!) as List;
        expect(repositories, [
          repo('personal'),
          repo('shared', enabled: false),
          repo('new'),
        ]);
        expect(jsonDecode(merged[torrent]!), [
          'https://personal.example/manifest.json',
          'https://shared.example/manifest.json',
          'https://new.example/manifest.json',
        ]);
        expect(merged['appearance_caption_text_size'], keep ? isNull : '12');
        expect(merged['player_preferred_audio_language'], 'spa');
        final repeated = mergePresetSettings(merged, {
          ...merged,
        }, keepExistingPreferences: keep);
        expect(jsonDecode(repeated[native]!), repositories);
      },
    );
  }
  test('empty preset source lists never remove personal sources', () {
    final merged = mergePresetSettings(
      {native: '[]', torrent: '[]'},
      {
        native: jsonEncode([repo('personal')]),
        torrent: '["https://personal.example/manifest.json"]',
      },
      keepExistingPreferences: false,
    );
    expect((jsonDecode(merged[native]!) as List).length, 1);
    expect((jsonDecode(merged[torrent]!) as List).length, 1);
  });
  test('native repository identity includes kind', () {
    final merged = mergePresetSettings(
      {
        native: jsonEncode([repo('same', kind: 'anime')]),
      },
      {
        native: jsonEncode([repo('same')]),
      },
      keepExistingPreferences: false,
    );
    expect((jsonDecode(merged[native]!) as List).length, 2);
  });
  test('malformed or overflowing source unions fail without truncation', () {
    for (final existing in [
      '{invalid}',
      jsonEncode([
        {'url': 'https://127.0.0.1/repo.json', 'kind': 'manga'},
      ]),
      jsonEncode(List.generate(20, (i) => repo('existing-$i'))),
    ]) {
      expect(
        () => mergePresetSettings(
          {
            native: jsonEncode([repo('new')]),
          },
          {native: existing},
          keepExistingPreferences: false,
        ),
        throwsFormatException,
      );
    }
  });
}
