import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/presentation/keyboard_shortcuts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(AppLanguage language, Widget child) => ProviderScope(
  child: MaterialApp(
    theme: AppTheme.dark,
    locale: language.locale,
    supportedLocales: TetoLocalizations.supportedLocales,
    localizationsDelegates: const [
      TetoLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  ),
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final language in AppLanguage.values) {
    final strings = TetoLocalizations(language);
    testWidgets(
      '${language.code} shared context menus localize raw app keys without changing metadata',
      (tester) async {
        tester.view.physicalSize = const Size(640, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var copied = 0;
        await tester.pumpWidget(
          _app(
            language,
            Scaffold(
              body: Center(
                child: DesktopContextMenu(
                  actions: [
                    DesktopMenuAction('Open details', Icons.info, () {}),
                    DesktopMenuAction(
                      'Manage / tracking options',
                      Icons.bookmark,
                      () {},
                    ),
                    DesktopMenuAction('Open / resume', Icons.play_arrow, () {}),
                    DesktopMenuAction(
                      'Show in File Explorer',
                      Icons.folder,
                      () {},
                    ),
                    DesktopMenuAction(
                      'Copy title',
                      Icons.copy,
                      () => copied++,
                      shortcut: 'Ctrl+C',
                    ),
                  ],
                  child: const SizedBox(
                    width: 240,
                    height: 60,
                    child: Text('Provider title Ω 日本語'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Provider title Ω 日本語'),
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
        for (final key in [
          'Open details',
          'Manage / tracking options',
          'Open / resume',
          'Show in File Explorer',
          'Copy title',
        ]) {
          expect(find.text(strings.text(key)), findsOneWidget);
        }
        expect(find.text('Provider title Ω 日本語'), findsOneWidget);
        expect(find.text('Ctrl+C'), findsOneWidget);
        await tester.tap(find.text(strings.text('Copy title')));
        await tester.pumpAndSettle();
        expect(copied, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
    testWidgets(
      '${language.code} Windows shortcuts search and conflicts are localized',
      (tester) async {
        tester.view.physicalSize = const Size(640, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _app(language, const KeyboardShortcutsScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.text(strings.text('Keyboard shortcuts')), findsOneWidget);
        final search = find.byKey(const ValueKey('keyboard-shortcut-search'));
        await tester.enterText(
          search,
          strings.text(DesktopShortcutAction.mute.label),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shortcut-edit-mute')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          find.text(
            strings.text('Already used for {action}.', {
              'action': strings.text(DesktopShortcutAction.playPause.label),
            }),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('shortcut-capture-save')),
              )
              .onPressed,
          isNull,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        // Canonical English searches continue working alongside translated labels.
        await tester.enterText(search, 'Mute');
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('shortcut-edit-mute')),
          findsOneWidget,
        );
        await tester.enterText(search, 'not-a-shortcut');
        await tester.pumpAndSettle();
        expect(
          find.text(strings.text('No matching shortcuts.')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
