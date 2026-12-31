import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/language_selection_screen.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  testWidgets(
    'an applied config hides import throughout Language and Before you start',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        configurationSetupPendingStorageKey: 'true',
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const LanguageSelectionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('language-import-settings')),
        findsNothing,
      );
      final last = FocusManager.instance.rootScope.descendants.firstWhere(
        (node) =>
            node.debugLabel == 'setup.language.${AppLanguage.values.last.code}',
      );
      last.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(last.hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('choose-language-en')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('before-start-import')), findsNothing);
      expect(find.text('Have a configuration?'), findsNothing);
      expect(
        find.byKey(const ValueKey('before-start-discord')),
        findsOneWidget,
      );
      final continueNode = FocusManager.instance.rootScope.descendants
          .firstWhere(
            (node) => node.debugLabel == 'setup.before-start.continue',
          );
      continueNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.before-start.discord',
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final size in [const Size(360, 740), const Size(1280, 720)]) {
    testWidgets(
      'language import is reachable and cancellable at $size without completing setup',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const LanguageSelectionGate(
                child: Text('main app sentinel'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('language-import-settings'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byType(SettingsBackupScreen), findsOneWidget);
        expect(find.text('Import local backup'), findsOneWidget);
        expect(find.text('Import with Downloader code'), findsOneWidget);
        expect(find.text('Export settings & accounts'), findsNothing);
        expect(find.text('main app sentinel'), findsNothing);
        expect(
          await storage.read(key: interfaceLanguageChosenStorageKey),
          isNull,
        );
        if (size.width > 700) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byKey(const ValueKey('local-tools-back')));
        }
        await tester.pumpAndSettle();
        expect(find.byType(LanguageSelectionScreen), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.language.import',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          startsWith('setup.language.'),
        );
        final context = tester.element(find.byType(LanguageSelectionScreen));
        final container = ProviderScope.containerOf(context);
        expect(
          container.read(settingsPreferencesProvider).languageChoiceCompleted,
          isFalse,
        );
        for (final language in AppLanguage.values) {
          expect(find.text(language.nativeName), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'last language row Down highlights import and Up returns to the same column',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const LanguageSelectionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Use the screen's explicit nodes rather than selecting a language.
      final last = FocusManager.instance.rootScope.descendants.firstWhere(
        (n) => n.debugLabel == 'setup.language.${AppLanguage.values.last.code}',
      );
      last.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.language.import',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, last);
    },
  );
}
