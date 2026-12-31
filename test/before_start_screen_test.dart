import 'package:anime_tv/core/config/community_links.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/before_start_screen.dart';
import 'package:anime_tv/features/settings/presentation/language_selection_screen.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/streaming/presentation/playback_setup_check.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final language in AppLanguage.values) {
    for (final size in [const Size(960, 540), const Size(390, 844)]) {
      testWidgets('before-start guidance fits $size in ${language.code}', (
        tester,
      ) async {
        await _pump(tester, size: size, language: language);
        final ui = TetoLocalizations(language);
        for (final text in [
          'Before you start',
          BeforeStartScreen.introduction,
          'Debrid streaming',
          BeforeStartScreen.torrentDescription,
          'Direct torrent',
          StreamSourceSetupOptions.directDescription,
          'Local playback',
          BeforeStartScreen.libraryNote,
          'Need help?',
          'Have a configuration?',
          'You only need one streaming method to get started.',
          'Import settings',
          'Join Discord',
          'Check my setup',
          'Continue setup',
        ]) {
          expect(find.text(ui.text(text)), findsOneWidget);
          if (language.code != 'en') expect(ui.text(text), isNot(text));
        }
        expect(find.text(ui.text('Web extensions and add-ons')), findsNothing);
        double top(String text) =>
            tester.getTopLeft(find.text(ui.text(text))).dy;
        expect(top('Debrid streaming'), lessThan(top('Direct torrent')));
        expect(top('Direct torrent'), lessThan(top('Local playback')));
        final scroll = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('before-start-content')),
            matching: find.byType(Scrollable),
          ),
        );
        if (size.width > size.height) {
          expect(scroll.position.maxScrollExtent, 0);
        }
        expect(
          find.byKey(const ValueKey('before-start-continue')).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('before-start-back')).hitTestable(),
          findsOneWidget,
        );
        expect(find.byType(QrImageView), findsOneWidget);
        final importHeading = tester.getTopLeft(
          find.text(ui.text('Have a configuration?')),
        );
        expect(
          tester
              .getBottomLeft(
                find.byKey(const ValueKey('before-start-discord-qr')),
              )
              .dy,
          lessThan(importHeading.dy),
        );
        expect(
          tester
              .getBottomLeft(find.byKey(const ValueKey('before-start-discord')))
              .dy,
          lessThan(importHeading.dy),
        );
        expect(tester.takeException(), isNull);
        if (language == AppLanguage.english) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('before-start-capture')),
            'before-start-${size.width.toInt()}',
          );
        }
      });
    }
  }

  testWidgets('remote order follows help, import, Back and Continue', (
    tester,
  ) async {
    var continued = 0;
    var wentBack = 0;
    await _pump(
      tester,
      onContinue: () => continued++,
      onBack: () => wentBack++,
    );
    for (final label in ['import', 'setup-check', 'discord', 'qr', 'back']) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.before-start.$label',
      );
    }
    for (final label in [
      'qr',
      'discord',
      'setup-check',
      'import',
      'continue',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.before-start.$label',
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(continued, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(wentBack, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Discord opens only the same public invite encoded in the QR', (
    tester,
  ) async {
    Uri? opened;
    await _pump(
      tester,
      launcher: (uri) async {
        opened = uri;
        return true;
      },
    );
    await tester.tap(find.byKey(const ValueKey('before-start-discord')));
    await tester.pumpAndSettle();
    expect(opened.toString(), tetoTvDiscordInvite);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('setup check summarizes saved config without running providers', (
    tester,
  ) async {
    var reads = 0;
    await _pump(
      tester,
      setupSnapshot: () async {
        reads++;
        return (
          debridEnabled: true,
          directEnabled: false,
          savedDebrid: false,
          hasManifest: true,
          webEnabled: true,
          hasEnabledHttpAddon: true,
          hasLocalMedia: false,
        );
      },
    );
    expect(reads, 0);
    await tester.tap(find.byKey(const ValueKey('before-start-check-setup')));
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.text('Link a debrid account.'), findsOneWidget);
    expect(find.text('Web extensions and add-ons'), findsNothing);
    expect(find.text('Web extensions are enabled.'), findsNothing);
    expect(find.text('Manage sources'), findsOneWidget);
    expect(find.text('Manage media sources'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'setup.before-start.setup-check',
    );
  });

  testWidgets('devices without a browser retain QR and copy fallback', (
    tester,
  ) async {
    await _pump(tester, launcher: (_) async => false);
    await tester.tap(find.byKey(const ValueKey('before-start-discord')));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not open Discord. Scan the QR code or copy the invite.'),
      findsOneWidget,
    );
    expect(find.text('Copy Discord invite'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(
      find.byKey(const ValueKey('before-start-continue')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'introduction import offers downloader and file without finishing setup',
    (tester) async {
      await _pump(tester);
      await tester.tap(find.byKey(const ValueKey('before-start-import')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsBackupScreen), findsOneWidget);
      expect(find.text('Import with Downloader code'), findsOneWidget);
      expect(find.text('Import local backup'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('local-tools-back')));
      await tester.pumpAndSettle();
      expect(find.byType(BeforeStartScreen), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.before-start.import',
      );
      expect(
        await const FlutterSecureStorage().read(
          key: interfaceLanguageChosenStorageKey,
        ),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'language then introduction then normal setup; Back preserves language',
    (tester) async {
      await _pump(
        tester,
        child: const LanguageSelectionGate(child: Text('NORMAL SETUP')),
      );
      await tester.tap(find.byKey(const ValueKey('choose-language-en')));
      await tester.pumpAndSettle();
      expect(find.byType(BeforeStartScreen), findsOneWidget);
      expect(find.text('NORMAL SETUP'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Choose your language'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.language.en',
      );
      await tester.tap(find.byKey(const ValueKey('choose-language-en')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('before-start-continue')));
      await tester.pumpAndSettle();
      expect(find.text('NORMAL SETUP'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(
          key: initialSetupCompletedStorageKey,
        ),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'interrupted guidance cannot be migrated into completed language setup',
    () async {
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.setInterfaceLanguage(
        AppLanguage.spanish,
        completeChoice: false,
      );
      expect(controller.state.languageChoiceCompleted, isFalse);
      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.languageChoiceCompleted, isFalse);
      expect(restored.state.interfaceLanguage, AppLanguage.spanish);
      final audio = restored.state.preferredAudioLanguage;
      await restored.completeLanguageChoice();
      expect(restored.state.languageChoiceCompleted, isTrue);
      expect(restored.state.preferredAudioLanguage, audio);
    },
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(960, 540),
  AppLanguage language = AppLanguage.english,
  VoidCallback? onContinue,
  VoidCallback? onBack,
  Future<bool> Function(Uri)? launcher,
  Future<PlaybackSetupSnapshot> Function()? setupSnapshot,
  Widget? child,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (launcher != null)
          setupCommunityLauncherProvider.overrideWithValue(launcher),
        if (setupSnapshot != null)
          playbackSetupSnapshotProvider.overrideWith((_) => setupSnapshot()),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: language.locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: RepaintBoundary(
          key: const ValueKey('before-start-capture'),
          child: TvShortcuts(
            child:
                child ??
                BeforeStartScreen(
                  onContinue: onContinue ?? () {},
                  onBack: onBack ?? () {},
                ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
