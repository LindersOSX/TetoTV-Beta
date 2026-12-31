import 'dart:convert';

import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_audio_support_cache.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  Map<String, dynamic> approval() => {
    'extensionId': 'aniyomi:anime:org.example.fixture',
    'kind': 'anime',
    'apkSha256': 'a' * 64,
    'certificateSha256': 'b' * 64,
  };
  test(
    'cache identity requires the approved APK and signer, not a display name',
    () {
      final original = approval();
      final key = AniyomiAudioSupportCache.identity(
        original,
        '9223372036854775807',
      );
      expect(key, isNotNull);
      expect(
        AniyomiAudioSupportCache.identity({
          ...original,
          'apkSha256': 'c' * 64,
        }, '9223372036854775807'),
        isNot(key),
      );
      expect(
        AniyomiAudioSupportCache.identity({
          ...original,
          'certificateSha256': 'd' * 64,
        }, '9223372036854775807'),
        isNot(key),
      );
      expect(
        AniyomiAudioSupportCache.identity(
          {...original}..remove('apkSha256'),
          '1',
        ),
        isNull,
      );
      expect(
        AniyomiAudioSupportCache.identity({...original, 'kind': 'manga'}, '1'),
        isNull,
      );
      expect(
        AniyomiAudioSupportCache.identity(original, 'https://example.com'),
        isNull,
      );
    },
  );
  test('known and unknown results persist but expire conservatively', () async {
    var now = DateTime.utc(2026, 10, 28);
    final cache = AniyomiAudioSupportCache(storage, now: () => now);
    final key = AniyomiAudioSupportCache.identity(approval(), '1')!;
    await cache.write(key, SourceAudioSupport.both);
    final reopened = AniyomiAudioSupportCache(storage, now: () => now);
    expect(await reopened.read(key), SourceAudioSupport.both);
    now = now.add(const Duration(days: 8));
    expect(await reopened.read(key), isNull);
    await cache.write(key, SourceAudioSupport.notReported);
    expect(await cache.read(key), SourceAudioSupport.notReported);
    now = now.add(const Duration(days: 2));
    expect(await cache.read(key), isNull);
  });
  test(
    'corrupt values and future timestamps cannot invent capabilities',
    () async {
      final now = DateTime.utc(2026, 10, 28);
      final key = AniyomiAudioSupportCache.identity(approval(), '1')!;
      for (final raw in [
        '{broken',
        '[]',
        jsonEncode({
          key: [
            'both',
            now.add(const Duration(days: 1)).millisecondsSinceEpoch,
          ],
        }),
        jsonEncode({
          key: ['English', now.millisecondsSinceEpoch],
        }),
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          AniyomiAudioSupportCache.storageKey: raw,
        });
        expect(
          await AniyomiAudioSupportCache(storage, now: () => now).read(key),
          isNull,
        );
      }
    },
  );
}
