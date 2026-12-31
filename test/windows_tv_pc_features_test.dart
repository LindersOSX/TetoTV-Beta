import 'dart:convert';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_preferences_panel.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/presentation/search_screen.dart';
import 'package:anime_tv/features/player/presentation/desktop_playback_shortcuts.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Settings extends SettingsPreferencesController {
  _Settings() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(loaded: true, useBuiltInKeyboard: true);
  }
  @override
  Future<void> load() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  test(
    'Old desktop preference does not restore the rejected Windows UI',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      FlutterSecureStorage.setMockInitialValues({
        desktopPreferencesStorageKey: jsonEncode({
          'tvMode': false,
          'uiScale': 1.25,
        }),
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(desktopPreferencesProvider.notifier).load();
      expect(container.read(isTelevisionProvider), isTrue);
      expect(
        container.read(adaptiveUiTargetProvider),
        AdaptiveUiTarget.television,
      );
      expect(container.read(windowsUiScaleProvider), 1.25);
    },
  );

  testWidgets(
    'Windows keeps the TV shell and offers right-click and Menu-key actions',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var open = 0, manage = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: DesktopInteractionScope(
              enabled: false,
              child: TetoTopLevelShell(
                preferences: const SettingsPreferences(loaded: true),
                activeDestination: TopNavigationDestination.myList,
                firstContentFocusNode: focus,
                builder: (_, layout) {
                  expect(layout.usesPhoneBottomNavigation, isFalse);
                  return Center(
                    child: DesktopContextMenu(
                      actions: [
                        DesktopMenuAction(
                          'Manage show',
                          Icons.bookmark_outline,
                          () => manage++,
                        ),
                      ],
                      child: TvFocusable(
                        focusNode: focus,
                        onPressed: () => open++,
                        child: const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('Existing TV card'),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('desktop-frame')), findsNothing);
      expect(find.byKey(const ValueKey('main-navigation')), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Existing TV card')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(open, 0);
      await tester.tap(find.text('Manage show'));
      await tester.pumpAndSettle();
      expect(manage, 1);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Manage show'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('Full Windows playback shortcuts work in the TV layout', (
    tester,
  ) async {
    var play = 0, mute = 0, seek = 0, volume = 0.0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: DesktopInteractionScope(
            enabled: false,
            child: DesktopPlaybackShortcuts(
              onToggle: () => play++,
              onMute: () => mute++,
              onSeek: (v) => seek += v,
              onVolume: (v) => volume += v,
              child: const Scaffold(
                body: Focus(autofocus: true, child: Text('TV player')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect([play, mute, seek, volume], [1, 1, 1, 5]);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets(
    'Ctrl+F opens and edits the existing TV search, Ctrl+comma opens Settings',
    (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: Focus(autofocus: true, child: Text('TV home')),
            ),
          ),
          GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
          GoRoute(
            path: '/settings/accounts',
            builder: (_, _) => const Scaffold(body: Text('TV settings')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => _Settings()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark,
            routerConfig: router,
            builder: (_, child) => DesktopInteractionScope(
              enabled: false,
              child: DesktopWindowShortcuts(child: child!),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/search');
      expect(find.byType(TvTextInput), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop-frame')), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).readOnly,
        isFalse,
      );
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'search_input');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('TV settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('Windows controls do not expose any desktop layout options', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: DesktopPreferencesPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('windows-tv-mode-toggle')), findsNothing);
    expect(find.text('Poster size'), findsNothing);
    expect(find.byKey(const ValueKey('windows-close-to-tray')), findsOneWidget);
    expect(find.text('Interface size'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: windows);
}
