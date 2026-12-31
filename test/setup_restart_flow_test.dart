import 'dart:io';
import 'dart:ui' as ui;

import 'package:anime_tv/app/router.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:anime_tv/features/settings/presentation/initial_setup_screen.dart';
import 'package:anime_tv/features/settings/presentation/language_selection_screen.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/settings/presentation/setup_method_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _capture = bool.fromEnvironment('CAPTURE_SETUP_POLISH');
const _storage = FlutterSecureStorage();

class _TestApp extends ConsumerWidget {
  const _TestApp(this.boundaryKey);
  final GlobalKey boundaryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    theme: AppTheme.dark,
    locale: ref.watch(settingsPreferencesProvider).interfaceLanguage.locale,
    supportedLocales: TetoLocalizations.supportedLocales,
    localizationsDelegates: const [
      TetoLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    routerConfig: appRouter,
    builder: (context, child) => RepaintBoundary(
      key: boundaryKey,
      child: TvShortcuts(
        child: LanguageSelectionGate(child: child ?? const SizedBox.shrink()),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_capture) {
    setUpAll(() async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      await (FontLoader(
        'Roboto',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
      await (FontLoader('TetoDevanagari')
            ..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf')))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
  }
  tearDownAll(() {
    appRouter.dispose();
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });

  testWidgets(
    'Settings reruns real setup from language without clearing data',
    (tester) async {
      for (final size in const [
        Size(960, 540),
        Size(1280, 720),
        Size(390, 844),
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          interfaceLanguageStorageKey: 'en',
          interfaceLanguageChosenStorageKey: 'true',
          initialSetupCompletedStorageKey: 'true',
          'player_preferred_engine': 'mpv',
          'player_preferred_audio_language': 'jpn',
          'player_preferred_caption_language': 'ita',
          'player_preferred_captions': 'disabled',
          'fixture_unrelated_preference': 'preserve',
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final container = ProviderContainer(
          overrides: [isInstalledBetaBuildProvider.overrideWithValue(true)],
        );
        await container.read(setupProgressProvider.notifier).load();
        await container.read(settingsPreferencesProvider.notifier).load();
        final boundaryKey = GlobalKey();
        appRouter.go('/settings/accounts');
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _TestApp(boundaryKey),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AccountsScreen), findsOneWidget);

        // Exercise the actual Settings action and production route builder,
        // not a test-only copy of their routing behavior.
        final system = find.byKey(const ValueKey('settings-area-system'));
        for (
          var attempt = 0;
          attempt < 4 && system.evaluate().isEmpty;
          attempt++
        ) {
          final tabs = find.ancestor(
            of: find.byKey(const ValueKey('settings-area-appearance')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is ListView &&
                  widget.scrollDirection == Axis.horizontal,
            ),
          );
          await tester.drag(tabs, const Offset(-260, 0));
          await tester.pumpAndSettle();
        }
        tester.widget<TvFocusable>(system).focusNode!.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        for (
          var attempt = 0;
          attempt < 3 &&
              FocusManager.instance.primaryFocus?.debugLabel !=
                  'accounts.system.setup';
          attempt++
        ) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'accounts.system.setup',
        );
        final saved = await _storage.readAll();
        final preferences = container.read(settingsPreferencesProvider);
        expect(preferences.preferredPlayer, PreferredPlayer.mpv);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<SetupMethodScreen>(find.byType(SetupMethodScreen))
              .startWithLanguage,
          isTrue,
        );
        expect(appRouter.canPop(), isTrue);
        expect(find.byType(LanguageSelectionScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('setup-method-screen')), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.language.en',
        );
        expect(await _storage.readAll(), saved);
        expect(container.read(settingsPreferencesProvider), same(preferences));
        expect(find.byType(SetupBackdrop), findsOneWidget);
        await _captureScreen(
          tester,
          boundaryKey,
          'language-${size.width.toInt()}',
        );

        // Back cancels this rerun; it must not reopen first-run onboarding.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(AccountsScreen), findsOneWidget);
        expect(find.byType(LanguageSelectionScreen), findsNothing);
        expect(await _storage.readAll(), saved);

        await tester.ensureVisible(
          find.byKey(const ValueKey('settings-run-setup-again')),
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-run-setup-again')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('choose-language-en')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('before-start-screen')),
          findsOneWidget,
        );
        await _captureScreen(
          tester,
          boundaryKey,
          'before-start-${size.width.toInt()}',
        );
        await tester.tap(find.byKey(const ValueKey('before-start-continue')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('setup-method-screen')),
          findsOneWidget,
        );
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup-method.tv',
        );
        expect(find.byType(SetupBackdrop), findsOneWidget);
        await _captureScreen(
          tester,
          boundaryKey,
          'method-${size.width.toInt()}',
        );

        await tester.tap(find.byKey(const ValueKey('setup-method-tv')));
        await tester.pumpAndSettle();
        expect(find.byType(InitialSetupScreen), findsOneWidget);
        expect(find.byType(SetupBackdrop), findsOneWidget);
        expect(
          await _storage.read(key: initialSetupCompletedStorageKey),
          'true',
        );
        expect(
          await _storage.read(key: 'fixture_unrelated_preference'),
          'preserve',
        );
        await _captureScreen(
          tester,
          boundaryKey,
          'streaming-${size.width.toInt()}',
        );
        expect(find.text('Set up streaming'), findsOneWidget);
        for (final page in [
          'Connect your accounts',
          'Choose your playback defaults',
          'Make TetoTV yours',
        ]) {
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          expect(find.text(page), findsOneWidget);
          await _captureScreen(
            tester,
            boundaryKey,
            '${page == 'Connect your accounts'
                ? 'accounts'
                : page == 'Choose your playback defaults'
                ? 'playback'
                : 'guide'}-${size.width.toInt()}',
          );
        }
        expect(find.text('Make TetoTV yours'), findsOneWidget);
        await _captureScreen(
          tester,
          boundaryKey,
          'guide-${size.width.toInt()}',
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await _captureScreen(
          tester,
          boundaryKey,
          'privacy-${size.width.toInt()}',
        );
        final privacyInfo = find.byKey(
          const ValueKey('setup-privacy-more-info'),
        );
        await tester.ensureVisible(privacyInfo);
        await tester.tap(privacyInfo);
        await tester.pumpAndSettle();
        await _captureScreen(
          tester,
          boundaryKey,
          'privacy-details-${size.width.toInt()}',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size startup flow');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        container.dispose();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}

Future<void> _captureScreen(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
  if (!_capture) return;
  await tester.runAsync(
    () => precacheImage(
      const AssetImage('assets/branding/tetotv_icon.png'),
      key.currentContext!,
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = await Directory(
        'build/setup-polish-visuals',
      ).create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
