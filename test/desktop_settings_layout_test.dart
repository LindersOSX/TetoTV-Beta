import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Preferences extends SettingsPreferencesController {
  _Preferences() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(loaded: true);
  }
  @override
  Future<void> load() async {}
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final size in [
    const Size(640, 480),
    const Size(1200, 800),
    const Size(1920, 1080),
  ]) {
    testWidgets(
      'Desktop Settings keeps one ordered column at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          initialLocation: '/settings/accounts',
          routes: [
            GoRoute(path: '/', builder: (_, _) => const SizedBox()),
            GoRoute(
              path: '/settings/accounts',
              builder: (_, _) => const AccountsScreen(),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsPreferencesProvider.overrideWith((_) => _Preferences()),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
              builder: (_, child) =>
                  DesktopInteractionScope(enabled: true, child: child!),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-search-field')),
          findsOneWidget,
        );
        final theme = find.byKey(
          const ValueKey('appearance-theme-display-card'),
          skipOffstage: false,
        );
        final language = find.byKey(
          const ValueKey('appearance-language-titles-card'),
          skipOffstage: false,
        );
        final input = find.byKey(
          const ValueKey('appearance-input-feedback-card'),
          skipOffstage: false,
        );
        final themeRect = tester.getRect(theme);
        final languageRect = tester.getRect(language);
        final inputRect = tester.getRect(input);
        expect(themeRect.width, lessThanOrEqualTo(1000));
        expect(languageRect.left, themeRect.left);
        expect(inputRect.left, themeRect.left);
        expect(languageRect.top, greaterThan(themeRect.bottom));
        expect(inputRect.top, greaterThan(languageRect.bottom));
        expect(
          find.byKey(const ValueKey('windows-desktop-preferences')),
          findsNothing,
        );
        expect(find.text('On-screen keyboard'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('settings-area-playback')));
        await tester.pumpAndSettle();
        final captions = tester.getRect(
          find.byKey(
            const ValueKey('settings-card-playback-captions'),
            skipOffstage: false,
          ),
        );
        final player = tester.getRect(
          find.byKey(
            const ValueKey('settings-card-playback-player'),
            skipOffstage: false,
          ),
        );
        expect(captions.left, player.left);
        expect(player.top, greaterThan(captions.bottom));
        expect(
          find.byKey(const ValueKey('settings-media3-surface-view')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('settings-area-system')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-windows-controls')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-keyboard-shortcuts')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('windows-desktop-preferences')),
          findsOneWidget,
        );
        expect(find.byType(SelectionArea), findsWidgets);
        final scrollbars = tester.widgetList<Scrollbar>(find.byType(Scrollbar));
        expect(
          scrollbars.any((scrollbar) => scrollbar.thumbVisibility == true),
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
