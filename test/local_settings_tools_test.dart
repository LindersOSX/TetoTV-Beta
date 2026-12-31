import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/catalogs/local_tools_strings.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/test_apk_downloader.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/settings/presentation/test_apk_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bridge = MethodChannel('dev.tetotv/android_tv');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temporary;
  var exports = 0, imports = 0, inspections = 0, installs = 0;
  var compatible = true;
  var signerMatches = true;
  var version = 410067;
  var downloaded = 0;
  var installResult = 'launched';
  var installStatus = 'pending';
  String? importedDocument;
  String? exportedDocument;
  final backupEnvelope = jsonEncode({
    'format': 'tetotv-settings-backup',
    'cipher': 'AES-256-GCM',
    'ciphertext': 'opaque',
  });
  setUpAll(loadSetupCaptureFonts);
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('tetotv-tools-ui-');
    FlutterSecureStorage.setMockInitialValues({});
    exports = 0;
    importedDocument = null;
    exportedDocument = null;
    imports = 0;
    inspections = 0;
    installs = 0;
    downloaded = 0;
    installResult = 'launched';
    installStatus = 'pending';
    compatible = true;
    signerMatches = true;
    version = 410067;
    messenger.setMockMethodCallHandler(paths, (_) async => temporary.path);
    messenger.setMockMethodCallHandler(bridge, (call) async {
      if (call.method == 'exportSettingsBackup') {
        exports++;
        exportedDocument = (call.arguments as Map)['encryptedJson'] as String;
        return true;
      }
      if (call.method == 'importSettingsBackup') {
        imports++;
        return importedDocument;
      }
      if (call.method == 'inspectApk') {
        inspections++;
        return {
          'compatible': compatible,
          'signerMatches': signerMatches,
          'versionCode': version,
          'installedVersionCode': 410066,
        };
      }
      if (call.method == 'installTestApk') {
        installs++;
        return installResult;
      }
      if (call.method == 'getTestApkInstallStatus') return installStatus;
      return null;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(bridge, null);
    FlutterSecureStorage.setMockInitialValues({});
    await temporary.delete(recursive: true);
  });
  Widget app(
    Widget child, {
    bool experimental = true,
    double scale = 1,
  }) => ProviderScope(
    overrides: [
      appUpdateControllerProvider.overrideWith((_) => _Updates(experimental)),
      settingsBackupServiceProvider.overrideWith(
        (_) => _Backup(backupEnvelope),
      ),
      testApkDownloaderFactoryProvider.overrideWithValue(
        () => TestApkDownloader(
          request: (_) async {
            downloaded++;
            return TestApkResponse(200, const {
              'content-length': '8',
            }, Stream.value([0x50, 0x4b, 3, 4, 5, 6, 7, 8]));
          },
        ),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: RepaintBoundary(key: const ValueKey('tools-capture'), child: child),
    ),
  );
  Future<void> visible(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  Future<void> download(WidgetTester tester) async {
    tester
            .widget<TvTextInput>(find.byKey(const ValueKey('test-apk-code')))
            .controller
            .text =
        '9743043';
    await visible(tester, find.text('Download & install'));
    await tester.runAsync(() async {
      await tester.tap(find.text('Download & install'));
      // Real temporary-file I/O can outlast a fixed 200 ms when the full suite
      // is compiling in parallel. Wait for the mocked terminal bridge action,
      // without weakening the inspections/installation assertions below.
      final clock = Stopwatch()..start();
      while (clock.elapsed < const Duration(seconds: 5) &&
          (inspections == 0 ||
              (compatible &&
                  signerMatches &&
                  version >= 410066 &&
                  installs == 0))) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(Duration.zero);
    });
    if (installResult == 'committed') {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
  }

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(1280, 720),
  ]) {
    for (final backup in [true, false]) {
      toolWidgets(
        '${backup ? 'backup' : 'test APK'} fits ${size.width}×${size.height}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            app(
              backup ? const SettingsBackupScreen() : const TestApkScreen(),
              scale: size.width == 320 ? 1.4 : 1,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final action = find.text(
            backup ? 'Export settings & accounts' : 'Download & install',
          );
          await visible(tester, action);
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('tools-capture')),
            '${backup ? 'backup' : 'test-apk'}-${size.width.toInt()}x${size.height.toInt()}',
          );
        },
      );
    }
  }
  toolWidgets('experimental gate blocks input and network when disabled', (
    tester,
  ) async {
    await tester.pumpWidget(app(const TestApkScreen(), experimental: false));
    await tester.pumpAndSettle();
    expect(find.byType(TvTextInput), findsNothing);
    expect(find.text('Download & install'), findsNothing);
    expect(downloaded, 0);
  });
  toolWidgets(
    'TV remote reaches the numeric code and download without opening a keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(const TestApkScreen()));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test-apk.code');
      expect(find.byType(TextField), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test-apk.action');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test-apk.code');
      expect(downloaded, 0);
    },
  );
  toolWidgets('TV remote reaches backup actions and readable details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const SettingsBackupScreen()));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.action');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TetoPanelButton>()
          ?.action
          .label,
      'Export settings & accounts',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<TetoPanelButton>()
          ?.action
          .label,
      'Import with Downloader code',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Backup details'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(exports, 0);
    expect(imports, 0);
  });
  toolWidgets(
    'valid APK automatically opens Android installation after inspection',
    (tester) async {
      await tester.pumpWidget(app(const TestApkScreen()));
      await tester.pumpAndSettle();
      await download(tester);
      expect(inspections, 1);
      expect(installs, 1);
      expect(find.text('Install test APK?'), findsNothing);
      expect(
        find.text(
          'Installer opened. Complete or cancel the installation in Android.',
        ),
        findsOneWidget,
      );
    },
  );
  toolWidgets(
    'submitting the code downloads and installs without a second action',
    (tester) async {
      await tester.pumpWidget(app(const TestApkScreen()));
      await tester.pumpAndSettle();
      final field = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('test-apk-code')),
      );
      field.controller.text = '9743043';
      await tester.runAsync(() async {
        field.onSubmitted!('9743043');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(downloaded, 1);
      expect(inspections, 1);
      expect(installs, 1);
      expect(find.text('Install test APK?'), findsNothing);
    },
  );
  toolWidgets(
    'scrolled test APK page keeps Back visible and reachable from code',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(const TestApkScreen(), scale: 1.4));
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('local-tools-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      final code = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('test-apk-code')),
      );
      code.focusNode!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test-apk.back');
      final back = find.byKey(const ValueKey('local-tools-back'));
      expect(back.hitTestable(), findsOneWidget);
      expect(tester.getRect(back).top, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    },
  );
  toolWidgets(
    'a committed self-update waits for Android and exposes retry on failure',
    (tester) async {
      installResult = 'committed';
      await tester.pumpWidget(app(const TestApkScreen()));
      await tester.pumpAndSettle();
      await download(tester);
      expect(installs, 1);
      expect(find.text('Install APK'), findsNothing);
      expect(find.text('Installation completed.'), findsNothing);
      installStatus = 'failed';
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 2100));
      });
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Android did not install the APK. Retry or check installation permissions.',
        ),
        findsOneWidget,
      );
      expect(find.text('Install APK'), findsOneWidget);
      expect(installs, 1);
    },
  );
  toolWidgets(
    'leaving a pending self-update disposes polling without another install',
    (tester) async {
      installResult = 'committed';
      await tester.pumpWidget(app(const TestApkScreen()));
      await tester.pumpAndSettle();
      await download(tester);
      expect(installs, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
      expect(installs, 1);
      expect(tester.takeException(), isNull);
    },
  );
  for (final invalid in ['signature', 'compatibility', 'downgrade']) {
    toolWidgets(
      '$invalid APK cannot open installer and cached file is removed',
      (tester) async {
        signerMatches = invalid != 'signature';
        compatible = invalid != 'compatibility';
        version = invalid == 'downgrade' ? 1 : 410067;
        await tester.pumpWidget(app(const TestApkScreen()));
        await tester.pumpAndSettle();
        await download(tester);
        expect(inspections, 1);
        expect(installs, 0);
        expect(find.text('Install APK'), findsNothing);
        expect(temporary.listSync(recursive: true).whereType<File>(), isEmpty);
      },
    );
  }
  toolWidgets(
    'backup password is masked, mismatch does not export and cancel clears it',
    (tester) async {
      await tester.pumpWidget(app(const SettingsBackupScreen()));
      await tester.pumpAndSettle();
      await visible(tester, find.text('Export settings & accounts'));
      await tester.tap(find.text('Export settings & accounts'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-password')), findsNothing);
      await visible(tester, find.text('Password protection: Off'));
      await tester.tap(find.text('Password protection: Off'));
      await tester.pumpAndSettle();
      final password = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('backup-password')),
      );
      final confirm = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('backup-confirm-password')),
      );
      expect(password.obscureText, isTrue);
      expect(confirm.obscureText, isTrue);
      password.controller.text = 'private-passphrase';
      confirm.controller.text = 'not-the-same';
      await visible(tester, find.text('Save encrypted backup'));
      await tester.tap(find.text('Save encrypted backup'));
      await tester.pumpAndSettle();
      expect(exports, 0);
      expect(find.text('The backup passwords do not match.'), findsOneWidget);
      await visible(tester, find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-password')), findsNothing);
    },
  );
  toolWidgets(
    'backup export saves encrypted envelope only and import cancellation is harmless',
    (tester) async {
      await tester.pumpWidget(app(const SettingsBackupScreen()));
      await tester.pumpAndSettle();
      await visible(tester, find.text('Export settings & accounts'));
      await tester.tap(find.text('Export settings & accounts'));
      await tester.pumpAndSettle();
      await visible(tester, find.text('Password protection: Off'));
      await tester.tap(find.text('Password protection: Off'));
      await tester.pumpAndSettle();
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('backup-password')),
              )
              .controller
              .text =
          'private-passphrase';
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('backup-confirm-password')),
              )
              .controller
              .text =
          'private-passphrase';
      await visible(tester, find.text('Save encrypted backup'));
      await tester.tap(find.text('Save encrypted backup'));
      await tester.pumpAndSettle();
      expect(exports, 1);
      await visible(tester, find.text('Import local backup'));
      await tester.tap(find.text('Import local backup'));
      await tester.pumpAndSettle();
      expect(imports, 1);
      expect(find.byKey(const ValueKey('backup-password')), findsNothing);
    },
  );
  toolWidgets(
    'password-free file export warns and cancellation changes nothing',
    (tester) async {
      await tester.pumpWidget(app(const SettingsBackupScreen()));
      await tester.pumpAndSettle();
      await visible(tester, find.text('Export settings & accounts'));
      await tester.tap(find.text('Export settings & accounts'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-password')), findsNothing);
      await visible(tester, find.text('Save local backup'));
      await tester.tap(find.text('Save local backup'));
      await tester.pumpAndSettle();
      expect(find.text('Save without password protection?'), findsOneWidget);
      expect(exports, 0);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(exports, 0);
      await visible(tester, find.text('Save local backup'));
      await tester.tap(find.text('Save local backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save unprotected file'));
      await tester.pumpAndSettle();
      expect(exports, 1);
      expect(SettingsBackupCodec.isUnprotected(exportedDocument!), isTrue);
    },
  );
  toolWidgets(
    'unprotected local file goes to review without a password or mutation',
    (tester) async {
      importedDocument = SettingsBackupCodec.encodeLocal(_portableFixture);
      await tester.pumpWidget(app(const SettingsBackupScreen()));
      await tester.pumpAndSettle();
      await visible(tester, find.text('Import local backup'));
      await tester.tap(find.text('Import local backup'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-password')), findsNothing);
      expect(find.text('Import settings'), findsOneWidget);
      expect(find.text('Import mode: Merge preset'), findsOneWidget);
      expect(find.text('Preset preferences: Apply'), findsOneWidget);
      await visible(tester, find.text('Preset preferences: Apply'));
      await tester.tap(find.text('Preset preferences: Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Preset preferences: Keep current'), findsOneWidget);
      await visible(tester, find.text('Import mode: Merge preset'));
      await tester.tap(find.text('Import mode: Merge preset'));
      await tester.pumpAndSettle();
      expect(find.text('Import mode: Restore backup'), findsOneWidget);
      expect(find.text('Preset preferences: Keep current'), findsNothing);
      await tester.tap(find.text('Import mode: Restore backup'));
      await tester.pumpAndSettle();
      expect(find.text('Import mode: Merge preset'), findsOneWidget);
      expect(find.text('Preset preferences: Keep current'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(
          key: SettingsBackupService.pendingKey,
        ),
        isNull,
      );
    },
  );
  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(960, 540),
  ]) {
    toolWidgets(
      'preset merge goes directly from review to countdown at $size with enlarged text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        importedDocument = SettingsBackupCodec.encodeLocal(_portableFixture);
        await tester.pumpWidget(app(const SettingsBackupScreen(), scale: 1.4));
        await tester.pumpAndSettle();
        await visible(tester, find.text('Import local backup'));
        await tester.tap(find.text('Import local backup'));
        await tester.pumpAndSettle();
        expect(find.text('Import mode: Merge preset'), findsOneWidget);
        await visible(tester, find.text('Import settings'));
        await tester.tap(find.text('Import settings'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Apply config and keep accounts?'), findsNothing);
        expect(
          find.text('Import ready. Restarting in 5 seconds…'),
          findsOneWidget,
        );
        expect(
          await const FlutterSecureStorage().read(
            key: SettingsBackupService.pendingKey,
          ),
          isNotNull,
        );
        await visible(tester, find.text('Cancel pending import'));
        await tester.tap(find.text('Cancel pending import'));
        await tester.pumpAndSettle();
        expect(
          await const FlutterSecureStorage().read(
            key: SettingsBackupService.pendingKey,
          ),
          isNull,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  toolWidgets('old encrypted backup still requests its original password', (
    tester,
  ) async {
    importedDocument = backupEnvelope;
    await tester.pumpWidget(app(const SettingsBackupScreen()));
    await tester.pumpAndSettle();
    await visible(tester, find.text('Import local backup'));
    await tester.tap(find.text('Import local backup'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-password')), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: SettingsBackupService.pendingKey,
      ),
      isNull,
    );
  });
  toolWidgets('full backup restoration still confirms account replacement', (
    tester,
  ) async {
    importedDocument = SettingsBackupCodec.encodeLocal(_portableFixture);
    await tester.pumpWidget(app(const SettingsBackupScreen()));
    await tester.pumpAndSettle();
    await visible(tester, find.text('Import local backup'));
    await tester.tap(find.text('Import local backup'));
    await tester.pumpAndSettle();
    await visible(tester, find.text('Import mode: Merge preset'));
    await tester.tap(find.text('Import mode: Merge preset'));
    await tester.pumpAndSettle();
    await visible(tester, find.text('Import settings'));
    await tester.tap(find.text('Import settings'));
    await tester.pumpAndSettle();
    expect(find.text('Replace settings and saved accounts?'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-import-countdown')),
      findsNothing,
    );
    expect(
      await const FlutterSecureStorage().read(
        key: SettingsBackupService.pendingKey,
      ),
      isNull,
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Import mode: Restore backup'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: SettingsBackupService.pendingKey,
      ),
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  test('new local tools are translated with matching named placeholders', () {
    final pattern = RegExp(r'\{[A-Za-z][A-Za-z0-9_]*\}');
    for (final locale in AppLanguage.values.where(
      (l) => l != AppLanguage.english,
    )) {
      final messages = localToolsTranslations[locale.code]!;
      for (final entry in messages.entries) {
        expect(entry.value, isNotEmpty);
        expect(
          pattern.allMatches(entry.value).map((m) => m[0]).toSet(),
          pattern.allMatches(entry.key).map((m) => m[0]).toSet(),
        );
        expect(TetoLocalizations(locale).text(entry.key), entry.value);
      }
    }
  });
}

void toolWidgets(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(
    description,
    body,
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

class _Backup extends SettingsBackupService {
  _Backup(this.envelope)
    : super(
        storage: const FlutterSecureStorage(),
        database: () => throw StateError('UI test must not read database'),
      );
  final String envelope;
  @override
  Future<String> exportEncrypted(String password) async => envelope;
  @override
  Future<String> exportLocal({String? password}) async =>
      password == null || password.isEmpty
      ? SettingsBackupCodec.encodeLocal(_portableFixture)
      : envelope;
}

const _portableFixture = <String, dynamic>{
  'version': 1,
  'createdAt': 1720000000000,
  'settings': {'anilist_access_token': 'fixture-only-token'},
  'series': [],
  'mangaPreferences': [],
  'sources': [],
  'repositories': [],
  'addons': [],
};

class _Updates extends AppUpdateController {
  _Updates(bool enabled)
    : super(
        const FlutterSecureStorage(),
        _UnusedSource(),
        () async => '1.0.82+410066',
        () async => [],
        () async => Directory.systemTemp,
        (_) async => 'launched',
      ) {
    state = AppUpdateState(
      loaded: true,
      developerMode: enabled,
      currentVersion: '1.0.82+410066',
    );
  }
}

class _UnusedSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw UnimplementedError();
  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) => throw UnimplementedError();
}
