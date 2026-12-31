import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:anime_tv/features/settings/presentation/language_selection_screen.dart';
import 'package:anime_tv/features/settings/presentation/settings_config_applied_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const storage = FlutterSecureStorage();
  for (final size in [const Size(360, 740), const Size(1280, 720)]) {
    for (final fresh in [true, false]) {
      testWidgets(
        'config receipt is acknowledged once; fresh=$fresh at $size',
        (tester) async {
          FlutterSecureStorage.setMockInitialValues({
            configurationAppliedNoticeStorageKey: SettingsConfigAppliedNotice(
              id: 'local-receipt',
              needsSetup: fresh,
            ).encode(),
            if (fresh) configurationSetupPendingStorageKey: 'true',
            initialSetupCompletedStorageKey: (!fresh).toString(),
            if (fresh) initialSetupStartedStorageKey: 'true',
            interfaceLanguageStorageKey: 'es',
            interfaceLanguageChosenStorageKey: (!fresh).toString(),
            'player_preferred_audio_language': 'fra',
            'player_preferred_caption_language': 'deu',
            'appearance_caption_text_size': '12',
          });
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final container = ProviderContainer();
          addTearDown(container.dispose);
          Widget app() => UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (_, child) => SettingsConfigAppliedGate(
                child: LanguageSelectionGate(child: child!),
              ),
              home: const Scaffold(body: Text('normal app')),
            ),
          );
          await tester.pumpWidget(app());
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('config-applied-dialog')),
            findsOneWidget,
          );
          expect(find.text('normal app'), findsNothing);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'config-applied.continue',
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(
            await storage.read(key: configurationAppliedNoticeStorageKey),
            isNotNull,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(
            await storage.read(key: configurationAppliedNoticeStorageKey),
            isNull,
          );
          expect(
            find.byKey(const ValueKey('config-applied-dialog')),
            findsNothing,
          );
          if (fresh) {
            expect(find.byType(LanguageSelectionScreen), findsOneWidget);
            expect(
              find.byKey(const ValueKey('language-import-settings')),
              findsNothing,
            );
            expect(
              container.read(settingsPreferencesProvider).interfaceLanguage,
              AppLanguage.spanish,
            );
            expect(
              container
                  .read(settingsPreferencesProvider)
                  .languageChoiceCompleted,
              isFalse,
            );
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'setup.language.es',
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            expect(
              container
                  .read(settingsPreferencesProvider)
                  .preferredAudioLanguage,
              'fra',
            );
            expect(
              container
                  .read(settingsPreferencesProvider)
                  .preferredCaptionLanguage,
              'deu',
            );
            expect(
              container.read(settingsPreferencesProvider).captionTextSize,
              12,
            );
            await container.read(setupProgressProvider.notifier).load();
            expect(container.read(setupProgressProvider).completed, isFalse);
            expect(
              find.byKey(const ValueKey('before-start-screen')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('before-start-import')),
              findsNothing,
            );
            expect(find.text('Have a configuration?'), findsNothing);
            await tester.tap(
              find.byKey(const ValueKey('before-start-continue')),
            );
            await tester.pumpAndSettle();
            expect(
              container
                  .read(settingsPreferencesProvider)
                  .preferredAudioLanguage,
              'fra',
            );
            expect(
              container
                  .read(settingsPreferencesProvider)
                  .preferredCaptionLanguage,
              'deu',
            );
          }
          expect(find.text('normal app'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(app());
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('config-applied-dialog')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
