import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.tetotv/android_tv');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  final encrypted = jsonEncode({
    'format': 'tetotv-settings-backup',
    'cipher': 'AES-256-GCM',
    'ciphertext': 'opaque',
  });
  test(
    'local settings file export sends encrypted data and a safe name only',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'exportSettingsBackup');
        expect(call.arguments, {
          'encryptedJson': encrypted,
          'suggestedName': 'TetoTV-Settings-Backup.json',
        });
        return true;
      });
      expect(
        await AndroidTvBridge.instance.exportSettingsBackup(
          encryptedJson: encrypted,
          suggestedName: 'TetoTV-Settings-Backup.json',
        ),
        isTrue,
      );
    },
  );
  test(
    'plaintext, wrong format and unsafe filename never reach native picker',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => fail('must not open picker'),
      );
      for (final value in [
        '{"token":"private"}',
        encrypted.replaceFirst('settings-backup', 'manga-backup'),
      ]) {
        await expectLater(
          AndroidTvBridge.instance.exportSettingsBackup(
            encryptedJson: value,
            suggestedName: 'backup.json',
          ),
          throwsFormatException,
        );
      }
      await expectLater(
        AndroidTvBridge.instance.exportSettingsBackup(
          encryptedJson: encrypted,
          suggestedName: '../backup.json',
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'explicitly tagged unprotected settings files reach the local picker',
    () async {
      final plain = jsonEncode({
        'format': 'tetotv-settings-backup',
        'version': 2,
        'protection': 'none',
        'data': <String, dynamic>{},
      });
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'exportSettingsBackup');
        expect((call.arguments as Map)['encryptedJson'], plain);
        return true;
      });
      expect(
        await AndroidTvBridge.instance.exportSettingsBackup(
          encryptedJson: plain,
          suggestedName: 'backup.json',
        ),
        isTrue,
      );
    },
  );
  test(
    'import cancellation is null, and oversized documents are rejected',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      expect(await AndroidTvBridge.instance.importSettingsBackup(), isNull);
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => 'x' * (24 * 1024 * 1024 + 1),
      );
      await expectLater(
        AndroidTvBridge.instance.importSettingsBackup(),
        throwsFormatException,
      );
    },
  );
  test('unsupported platform does not request file access', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => fail('must not open picker'),
    );
    await expectLater(
      AndroidTvBridge.instance.importSettingsBackup(),
      throwsA(isA<PlatformException>()),
    );
  });
  test(
    'native settings picker requests local-only transient document access',
    () {
      final source = File(
        'android/app/src/main/kotlin/dev/animetv/anime_tv/MainActivity.kt',
      ).readAsStringSync();
      expect(
        source,
        contains(
          '"importSettingsBackup" -> startMangaBackupPicker(result, encryptedJson = null, settingsBackup = true)',
        ),
      );
      expect(
        source,
        contains('if (settingsBackup) putExtra(Intent.EXTRA_LOCAL_ONLY, true)'),
      );
      final picker = source.substring(
        source.indexOf('private fun startMangaBackupPicker'),
        source.indexOf('private fun openExternalWebPage'),
      );
      expect(picker, contains('Intent.ACTION_CREATE_DOCUMENT'));
      expect(picker, contains('Intent.ACTION_OPEN_DOCUMENT'));
      expect(picker, isNot(contains('takePersistableUriPermission')));
      expect(picker, contains('"tetotv-settings-backup"'));
    },
  );
}
