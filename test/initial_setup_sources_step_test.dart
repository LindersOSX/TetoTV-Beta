import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/discord/application/discord_account_link_resolver.dart';
import 'package:anime_tv/features/marketplace/application/source_pairing_controller.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/domain/source_pairing.dart';
import 'package:anime_tv/features/marketplace/presentation/source_pairing_dialog.dart';
import 'package:anime_tv/features/settings/presentation/initial_setup_screen.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/torbox_settings_controller.dart';
import 'package:anime_tv/features/settings/application/all_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_privacy_details_dialog.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/settings/presentation/setup_credential_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/data/real_debrid_client.dart';
import 'package:anime_tv/features/streaming/data/real_debrid_models.dart';
import 'package:anime_tv/features/streaming/data/torbox_client.dart';
import 'package:anime_tv/features/streaming/data/torbox_models.dart';
import 'package:anime_tv/features/streaming/data/all_debrid_client.dart';
import 'package:anime_tv/features/streaming/data/all_debrid_models.dart';
import 'package:anime_tv/features/streaming/data/premiumize_client.dart';
import 'package:anime_tv/features/streaming/data/premiumize_models.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    for (final enabled in [true, false]) {
      testWidgets(
        'extension step is conditional, reversible and fits $size: $enabled',
        (tester) async {
          await _pumpSetup(tester, size, extensionStep: enabled);
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          if (enabled) {
            expect(
              find.text('Install extensions').hitTestable(),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('source-tab-browse')),
              findsNothing,
            );
            expect(find.text('Add manually'), findsNothing);
            expect(find.text('Continue').hitTestable(), findsOneWidget);
            expect(
              await const FlutterSecureStorage().read(
                key: initialSetupStepStorageKey,
              ),
              'extensions',
            );
            await captureSetupSourcesWidget(
              tester,
              find.byKey(const ValueKey('setup-test-capture')),
              'onboarding-extensions-${size.width.toInt()}',
            );
            await tester.tap(find.text('Continue'));
            await tester.pumpAndSettle();
          }
          expect(
            find.text('Connect your accounts').hitTestable(),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const ValueKey('setup-method-back')));
          await tester.pumpAndSettle();
          expect(
            find
                .text(enabled ? 'Install extensions' : 'Set up streaming')
                .hitTestable(),
            findsOneWidget,
          );
          if (enabled) {
            await tester.tap(find.byKey(const ValueKey('setup-method-back')));
            await tester.pumpAndSettle();
            expect(find.text('Set up streaming').hitTestable(), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final enabled in [true, false]) {
    testWidgets(
      'resuming the extension checkpoint respects saved repositories: $enabled',
      (tester) async {
        await _pumpSetup(
          tester,
          const Size(960, 540),
          extensionStep: enabled,
          savedValues: {initialSetupStepStorageKey: 'extensions'},
        );
        expect(
          find
              .text(enabled ? 'Install extensions' : 'Connect your accounts')
              .hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final code in ['en', 'es', 'pt', 'fr', 'hi', 'de']) {
    testWidgets('extension setup fits and remains navigable on TV in $code', (
      tester,
    ) async {
      await _pumpSetup(
        tester,
        const Size(960, 540),
        extensionStep: true,
        locale: Locale(code),
        savedValues: {initialSetupStepStorageKey: 'extensions'},
      );
      final ui = TetoLocalizations.of(
        tester.element(find.byType(InitialSetupScreen)),
      );
      expect(
        find.text(ui.text('Install extensions')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text(ui.text('Continue')).hitTestable(), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'setup.continue');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);
      expect(find.text(ui.text('Install')).hitTestable(), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
  for (final service in DebridService.values) {
    testWidgets('setup manual ${service.name} key is validated and saved', (
      tester,
    ) async {
      final probe = _AccountProbe();
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        overrides: _providerOverrides(probe),
      );
      await tester.tap(find.text(service.displayName));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.qr_code_rounded), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('setup-debrid-manual')));
      await tester.pumpAndSettle();
      final dialog = tester.widget<SetupCredentialDialog>(
        find.byType(SetupCredentialDialog),
      );
      expect(dialog.providerName, service.displayName);
      expect(dialog.tracking, isFalse);
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('setup-credential-input')),
      );
      expect(input.obscureText, isTrue);
      input.controller.text = ' fixture-secret-key ';
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(probe.calls, 1);
      expect(
        await const FlutterSecureStorage().read(key: service.tokenStorageKey),
        'fixture-secret-key',
      );
      expect(find.byType(SetupCredentialDialog), findsNothing);
      expect(
        find.text('Account verified. Your debrid library is ready.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('setup exposes manual sources and tracker access-token entry', (
    tester,
  ) async {
    await _pumpSetup(tester, const Size(960, 540), isTelevision: true);
    expect(find.byKey(const ValueKey('setup-sources-manual')), findsOneWidget);
    expect(find.text('Marketplace'), findsNothing);
    await _goToStep(tester, 'Connect your accounts');
    for (final name in ['AniList', 'MAL', 'Kitsu', 'SIMKL']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setup-tracker-manual')));
      await tester.pumpAndSettle();
      final dialog = tester.widget<SetupCredentialDialog>(
        find.byType(SetupCredentialDialog),
      );
      expect(dialog.providerName, name);
      expect(dialog.tracking, isTrue);
      expect(
        find.text(
          name == 'Kitsu'
              ? 'For Kitsu, enter your access token, refresh token, and expiry time. QR sign-in is still available.'
              : 'Enter an access token from your tracking account. Do not enter your password. QR sign-in is still available.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Connect your accounts').hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    for (final service in DebridService.values) {
      testWidgets(
        'streaming phone Left reaches ${service.displayName} QR linking at $size',
        (tester) async {
          await _pumpSetup(
            tester,
            size,
            isTelevision: true,
            savedValues: {'settings_selected_debrid_provider': service.slug},
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(InitialSetupScreen)),
          );
          final before = container.read(settingsPreferencesProvider);
          final phone = find.ancestor(
            of: find.text('Add with phone'),
            matching: find.byType(TvFocusable),
          );
          final qr = find.ancestor(
            of: find.byIcon(Icons.qr_code_rounded),
            matching: find.byType(TvFocusable),
          );
          expect(phone, findsOneWidget);
          expect(qr, findsOneWidget);
          FocusNode nodeFor(Finder control) => tester
              .widget<FocusableActionDetector>(
                find.descendant(
                  of: control,
                  matching: find.byType(FocusableActionDetector),
                ),
              )
              .focusNode!;
          final phoneNode = nodeFor(phone);
          final qrNode = nodeFor(qr);
          phoneNode.requestFocus();
          await tester.pumpAndSettle();
          for (var attempt = 0; attempt < 3; attempt++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
            await tester.pumpAndSettle();
            expect(FocusManager.instance.primaryFocus, same(qrNode));
            expect(qr.hitTestable(), findsOneWidget);
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
            await tester.pumpAndSettle();
            expect(FocusManager.instance.primaryFocus, same(phoneNode));
          }
          expect(container.read(settingsPreferencesProvider), same(before));
          expect(find.byType(SourcePairingDialog), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final service in DebridService.values) {
    testWidgets(
      'streaming phone Left waits safely while ${service.displayName} is checking',
      (tester) async {
        final probe = _AccountProbe()..gate = Completer<void>();
        await _pumpSetup(
          tester,
          const Size(960, 540),
          isTelevision: true,
          savedValues: {
            'settings_selected_debrid_provider': service.slug,
            service.tokenStorageKey: 'fixture-secret-token',
          },
          overrides: _providerOverrides(probe),
        );
        final phone = find.ancestor(
          of: find.text('Add with phone'),
          matching: find.byType(TvFocusable),
        );
        final phoneNode = tester
            .widget<FocusableActionDetector>(
              find.descendant(
                of: phone,
                matching: find.byType(FocusableActionDetector),
              ),
            )
            .focusNode!;
        phoneNode.requestFocus();
        await tester.pumpAndSettle();
        expect(find.text('Checking connection…'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, same(phoneNode));
        probe.gate!.complete();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.debrid.connect',
        );
        expect(probe.calls, 1);
        expect(find.byType(SourcePairingDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets('setup options have uniform clean buttons at $size', (
      tester,
    ) async {
      await _pumpSetup(
        tester,
        size,
        isTelevision: size.width > size.height,
        isBetaBuild: true,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      final before = container.read(settingsPreferencesProvider);
      for (final (heading, labels) in [
        (
          'Set up streaming',
          ['Real-Debrid', 'TorBox', 'AllDebrid', 'Premiumize'],
        ),
        ('Connect your accounts', ['AniList', 'MAL', 'Kitsu', 'SIMKL']),
        ('Choose your playback defaults', ['Dubbed', 'Subtitled']),
        ('One last choice', ['Do not send', 'Allow error reports']),
      ]) {
        await _goToStep(tester, heading);
        expect(find.byIcon(Icons.add_rounded), findsNothing);
        final rectangles = <Rect>[];
        for (final label in labels) {
          final control = find.ancestor(
            of: find.text(label),
            matching: find.byType(TvFocusable),
          );
          final widget = tester.widget<TvFocusable>(control);
          expect(widget.focusScale, 1);
          expect(widget.showFocusContrastKeyline, isFalse);
          rectangles.add(tester.getRect(control));
        }
        for (final rect in rectangles.skip(1)) {
          expect(rect.width, closeTo(rectangles.first.width, .01));
          expect(rect.height, closeTo(rectangles.first.height, .01));
        }
        final selected = find.ancestor(
          of: find.text(
            heading == 'One last choice' ? 'Allow error reports' : labels.first,
          ),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected == true,
          ),
        );
        expect(selected, findsOneWidget);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('setup-test-capture')),
          'setup-${heading.split(' ').first.toLowerCase()}-${size.width.toInt()}',
        );
      }
      expect(container.read(settingsPreferencesProvider), same(before));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, locale) in [
    (const Size(960, 540), const Locale('en')),
    (const Size(1280, 720), const Locale('en')),
    (const Size(390, 844), const Locale('en')),
    for (final code in ['es', 'pt', 'fr', 'hi', 'de'])
      (const Size(960, 540), Locale(code)),
  ]) {
    testWidgets(
      'setup remote edges follow visible controls at $size in $locale',
      (tester) async {
        await _pumpSetup(
          tester,
          size,
          locale: locale,
          isTelevision: size.width > size.height,
          isBetaBuild: true,
        );
        await _goToStep(tester, 'Connect your accounts');
        final container = ProviderScope.containerOf(
          tester.element(find.byType(InitialSetupScreen)),
        );
        final before = container.read(settingsPreferencesProvider);
        final ui = TetoLocalizations.of(
          tester.element(find.byType(InitialSetupScreen)),
        );
        Future<FocusNode> hover(String text) async {
          expect(find.text(ui.text(text)), findsOneWidget);
          final control = find.ancestor(
            of: find.text(ui.text(text)),
            matching: find.byType(TvFocusable),
          );
          final detector = find.descendant(
            of: control,
            matching: find.byType(FocusableActionDetector),
          );
          final node = tester
              .widget<FocusableActionDetector>(detector)
              .focusNode!;
          if (size.width < size.height) await tester.ensureVisible(control);
          node.requestFocus();
          await tester.pumpAndSettle();
          return node;
        }

        expect(find.byType(SetupContentCard), findsNWidgets(2));
        await hover('SIMKL');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.kitsu',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.simkl',
        );
        await hover('AniList');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.kitsu',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.step.1.first-choice',
        );
        await hover('MAL');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.simkl',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.manual',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.simkl',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.myAnimeList',
        );
        for (final tracker in ['Kitsu', 'SIMKL']) {
          final trackerNode = await hover(tracker);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            tracker == 'SIMKL'
                ? 'setup.accounts.manual'
                : 'setup.accounts.connect',
          );
          expect(
            find
                .text(
                  ui.text(
                    tracker == 'SIMKL' ? 'Add manually' : 'Connect AniList',
                  ),
                )
                .hitTestable(),
            findsOneWidget,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pumpAndSettle();
          expect(FocusManager.instance.primaryFocus, same(trackerNode));
          expect(find.text(ui.text('Connect your accounts')), findsOneWidget);
          expect(
            tester.widget<PageView>(find.byType(PageView)).controller!.page,
            closeTo(OnDeviceSetupStep.accounts.index, .001),
          );
        }
        // Crossing action columns must not restore the last tracker visited.
        await hover('SIMKL');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.connect',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.kitsu',
        );
        await hover('Kitsu');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.manual',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.simkl',
        );
        await hover('Link Discord (optional)');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.myAnimeList',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.accounts.discord',
        );
        for (final key in [
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowRight,
        ]) {
          await hover('Link Discord (optional)');
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'setup.continue',
          );
          expect(find.text(ui.text('Continue')).hitTestable(), findsOneWidget);
        }
        expect(container.read(settingsPreferencesProvider), same(before));
        await _goToStep(tester, 'Choose your playback defaults');
        for (final label in ['Romaji', 'Skip outros']) {
          await hover(label);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'setup.continue',
          );
          expect(
            tester.widget<PageView>(find.byType(PageView)).controller!.page,
            closeTo(OnDeviceSetupStep.playback.index, .001),
          );
          expect(
            find.text(ui.text('Choose your playback defaults')),
            findsOneWidget,
          );
        }
        await _goToStep(tester, 'One last choice');
        expect(find.byType(SetupContentCard), findsNWidgets(2));
        await hover('More info');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.continue',
        );
        expect(find.text(ui.text('Finish')).hitTestable(), findsOneWidget);
        await hover('Opt out');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.continue',
        );
        expect(find.text(ui.text('Finish')).hitTestable(), findsOneWidget);
        expect(find.byType(SetupPrivacyDetailsDialog), findsNothing);
        expect(container.read(settingsPreferencesProvider), same(before));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (step, heading) in [
    (OnDeviceSetupStep.streaming, 'Set up streaming'),
    (OnDeviceSetupStep.accounts, 'Connect your accounts'),
    (OnDeviceSetupStep.playback, 'Choose your playback defaults'),
    (OnDeviceSetupStep.customize, 'Make TetoTV yours'),
    (OnDeviceSetupStep.privacy, 'One last choice'),
  ]) {
    testWidgets('resumes ${step.name} with the right remote focus', (
      tester,
    ) async {
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        savedValues: {initialSetupStepStorageKey: step.name},
      );
      expect(find.text(heading).hitTestable(), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        step == OnDeviceSetupStep.customize
            ? 'setup.continue'
            : 'setup.step.${step.index > 1 ? step.index - 1 : step.index}.first-choice',
      );
      const storage = FlutterSecureStorage();
      expect(await storage.read(key: initialSetupCompletedStorageKey), isNull);
      if (step.index > 0) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          await storage.read(key: initialSetupStepStorageKey),
          step == OnDeviceSetupStep.accounts
              ? 'streaming'
              : OnDeviceSetupStep.values[step.index - 1].name,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'account setup explains current tracking timing without changing it',
    (tester) async {
      await _pumpSetup(tester, const Size(960, 540), isTelevision: true);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      final controller = container.read(settingsPreferencesProvider.notifier);
      await _goToStep(tester, 'Connect your accounts');
      for (final timing in TrackerUpdateThreshold.values) {
        await controller.setTrackerUpdateThreshold(timing);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Tracking updates: ${timing.displayName}. Change this anytime in Settings.',
          ),
          findsOneWidget,
        );
        expect(
          container.read(settingsPreferencesProvider).trackerUpdateThreshold,
          timing,
        );
      }
    },
  );

  testWidgets(
    'privacy details preserve optional reporting choices and support remote reading',
    (tester) async {
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        isBetaBuild: true,
      );
      await _goToStep(tester, 'One last choice');
      await tester.tap(find.text('Do not send'));
      await tester.tap(find.text('Opt out'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      final before = container.read(settingsPreferencesProvider);
      expect(find.text(setupCrashReportingDetails), findsNothing);
      await tester.tap(find.byKey(const ValueKey('setup-privacy-more-info')));
      await tester.pumpAndSettle();
      expect(find.text(setupCrashReportingDetails), findsOneWidget);
      expect(find.text(setupBetaCountDetails), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.privacy.close',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.privacy.reading',
      );
      final scroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('setup-privacy-details-scroll')),
          )
          .controller!;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        scroll.offset,
        scroll.position.maxScrollExtent == 0 ? 0 : greaterThan(0),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.privacy.close',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SetupPrivacyDetailsDialog), findsNothing);
      expect(container.read(settingsPreferencesProvider), same(before));
      expect(tester.takeException(), isNull);
    },
  );

  for (final service in DebridService.values) {
    testWidgets(
      '${service.displayName} verifies saved credentials and supports a safe retry',
      (tester) async {
        final probe = _AccountProbe()
          ..failure = StateError(
            'fixture-secret-token https://private.invalid',
          );
        await _pumpSetup(
          tester,
          const Size(960, 540),
          isTelevision: true,
          savedValues: {
            'settings_selected_debrid_provider': service.slug,
            service.tokenStorageKey: 'fixture-secret-token',
          },
          overrides: _providerOverrides(probe),
        );
        expect(probe.calls, 1);
        expect(find.textContaining('Account verified'), findsNothing);
        expect(
          find.textContaining('Could not verify this account'),
          findsOneWidget,
        );
        expect(find.textContaining('fixture-secret-token'), findsNothing);
        expect(find.textContaining('https://private.invalid'), findsNothing);
        expect(find.text('Reconnect ${service.displayName}'), findsOneWidget);
        final action = find.descendant(
          of: find.byKey(const ValueKey('setup-debrid-check')),
          matching: find.byType(TvFocusable),
        );
        tester.widget<TvFocusable>(action).focusNode!.requestFocus();
        await tester.pump();
        probe.failure = null;
        probe.gate = Completer<void>();
        await tester.tap(find.text('Retry connection'));
        await tester.pumpAndSettle();
        expect(probe.calls, 2);
        expect(find.text('Checking connection…'), findsOneWidget);
        expect(tester.widget<TvFocusable>(action).enabled, isFalse);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'setup.debrid.check',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 250));
        expect(probe.calls, 2);
        probe.gate!.complete();
        await tester.pumpAndSettle();
        expect(
          find.text('Account verified. Your debrid library is ready.'),
          findsOneWidget,
        );
        expect(find.text('Check connection'), findsOneWidget);
        expect(tester.widget<TvFocusable>(action).enabled, isTrue);
        const storage = FlutterSecureStorage();
        expect(
          await storage.read(key: service.tokenStorageKey),
          'fixture-secret-token',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('unavailable Discord never blocks the account-step focus path', (
    tester,
  ) async {
    await _pumpSetup(
      tester,
      const Size(960, 540),
      isTelevision: true,
      discordAvailable: false,
    );
    await _goToStep(tester, 'Connect your accounts');
    final connect = find.ancestor(
      of: find.text('Connect AniList'),
      matching: find.byType(TvFocusable),
    );
    tester.widget<TvFocusable>(connect).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'setup.continue');
    expect(find.text('Discord unavailable on this device'), findsOneWidget);
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      closeTo(OnDeviceSetupStep.accounts.index, .001),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pending debrid verification never claims success or blocks Continue',
    (tester) async {
      final probe = _AccountProbe()..gate = Completer<void>();
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        savedValues: {
          'settings_selected_debrid_provider': 'torbox',
          torBoxTokenStorageKey: 'fixture',
        },
        overrides: _providerOverrides(probe),
      );
      expect(find.text('Checking connection…'), findsOneWidget);
      expect(find.textContaining('Account verified'), findsNothing);
      expect(find.text('Continue').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Connect your accounts').hitTestable(), findsOneWidget);
      probe.gate!.complete();
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.step.1.first-choice',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching providers during retry keeps their connection states separate',
    (tester) async {
      final probe = _AccountProbe()..failure = StateError('Fixture offline');
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        savedValues: {
          'settings_selected_debrid_provider': 'torbox',
          torBoxTokenStorageKey: 'fixture',
        },
        overrides: _providerOverrides(probe),
      );
      probe.failure = null;
      probe.gate = Completer<void>();
      await tester.tap(find.text('Retry connection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AllDebrid'));
      await tester.pumpAndSettle();
      expect(find.text('Checking connection…'), findsNothing);
      expect(find.text('Connect AllDebrid'), findsOneWidget);
      final connectAction = find.ancestor(
        of: find.text('Connect AllDebrid'),
        matching: find.byType(TvFocusable),
      );
      expect(tester.widget<TvFocusable>(connectAction).enabled, isTrue);
      probe.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Account verified'), findsNothing);
      await tester.tap(find.text('TorBox'));
      await tester.pumpAndSettle();
      expect(
        find.text('Account verified. Your debrid library is ready.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
    testWidgets('streaming and Beta privacy fit in $code on a 960x540 TV', (
      tester,
    ) async {
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        isBetaBuild: true,
        locale: Locale(code),
      );
      final ui = TetoLocalizations.of(
        tester.element(find.byType(InitialSetupScreen)),
      );
      for (final label in [
        'Your debrid library',
        'Connect Real-Debrid',
        'Add with phone',
        'Add manually',
      ]) {
        expect(find.text(ui.text(label)).hitTestable(), findsOneWidget);
      }
      await _goToStep(tester, 'One last choice');
      for (final label in [
        'Do not send',
        'Allow error reports',
        'Count me in',
        'Opt out',
        'More info',
      ]) {
        expect(find.text(ui.text(label)).hitTestable(), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('setup-privacy-more-info')));
      await tester.pumpAndSettle();
      expect(find.text(ui.text(setupCrashReportingDetails)), findsOneWidget);
      expect(find.text(ui.text(setupBetaCountDetails)), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('setup saves audio and automatic skip preferences', (
    tester,
  ) async {
    await _pumpSetup(tester, const Size(1280, 720));
    await _goToStep(tester, 'Choose your playback defaults');

    expect(find.text('Preferred player'), findsNothing);
    expect(find.text('Audio & subtitle default'), findsOneWidget);
    expect(find.text('Anime title language'), findsOneWidget);
    expect(find.text('Automatic skipping'), findsOneWidget);

    await tester.tap(find.text('Subtitled'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Romaji'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip intros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip outros'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(InitialSetupScreen)),
    );
    final preferences = container.read(settingsPreferencesProvider);
    expect(preferences.preferredPlayer, PreferredPlayer.media3);
    expect(preferences.media3SurfaceViewEnabled, isTrue);
    expect(preferences.preferredAudio, PlaybackAudioPreference.sub);
    expect(
      container.read(titleLanguagePreferenceProvider),
      TitleLanguagePreference.romaji,
    );
    expect(preferences.autoSkipIntros, isTrue);
    expect(preferences.autoSkipOutros, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'fresh setup defaults to TetoTV keyboard and saves D-pad choice',
    (tester) async {
      await _pumpSetup(tester, const Size(1280, 720));
      await _goToStep(tester, 'Choose your playback defaults');

      expect(find.text('Text input'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      expect(
        container.read(settingsPreferencesProvider).useBuiltInKeyboard,
        isTrue,
      );

      await tester.tap(find.text('Device keyboard'));
      await tester.pumpAndSettle();

      expect(
        container.read(settingsPreferencesProvider).useBuiltInKeyboard,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'customization guide explains Settings without changing choices',
    (tester) async {
      await _pumpSetup(tester, const Size(1280, 720));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      final controller = container.read(settingsPreferencesProvider.notifier);
      await controller.setMangaReaderEnabled(false);
      await controller.setShowHero(false);
      await controller.setShowDiscover(false);
      await controller.setHomeLayout(HomeLayout.compact);
      await controller.setNavigationChromeSize(NavigationChromeSize.large);
      final preferencesBefore = container.read(settingsPreferencesProvider);

      await _goToStep(tester, 'Make TetoTV yours');
      expect(find.text('Make TetoTV yours'), findsOneWidget);
      expect(find.text('Display Studio'), findsOneWidget);
      expect(find.text('Theme Studio'), findsOneWidget);
      expect(find.text('Caption Studio'), findsOneWidget);
      expect(find.text('Settings → Theme & display'), findsNWidgets(2));
      expect(find.text('Settings → Closed captions'), findsOneWidget);
      expect(find.text('Manga reader'), findsNothing);
      expect(find.text('Manga Preview requires Developer Mode.'), findsNothing);
      expect(
        container.read(appUpdateControllerProvider).developerMode,
        isFalse,
      );
      expect(find.text('Enable'), findsNothing);
      expect(find.text('Disable'), findsNothing);
      // Entering and leaving this informational step must not overwrite the
      // user's existing layout, navigation, or reader preferences.
      expect(
        container.read(settingsPreferencesProvider),
        same(preferencesBefore),
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsPreferencesProvider),
        same(preferencesBefore),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV setup fits every step in its streaming-first order at 960x540',
    (tester) async {
      await _pumpSetup(tester, const Size(960, 540), isTelevision: true);
      for (final (index, heading, labels) in [
        (
          0,
          'Set up streaming',
          [
            'Debrid provider',
            'Your debrid library',
            'Your sources',
            'Add with phone',
            'Add manually',
          ],
        ),
        (
          1,
          'Connect your accounts',
          ['Anime list', 'AniList', 'MAL', 'Discord presence'],
        ),
        (
          2,
          'Choose your playback defaults',
          [
            'Audio & subtitle default',
            'Subtitled',
            'Anime title language',
            'Romaji',
            'Device keyboard',
            'Skip outros',
          ],
        ),
        (
          3,
          'Make TetoTV yours',
          [
            'Display Studio',
            'Theme Studio',
            'Caption Studio',
            'Home layout, poster sizes, and navigation.',
            'Subtitle size, style, and background.',
          ],
        ),
        (
          4,
          'One last choice',
          [
            'Anonymous crash and error reports',
            'Do not send',
            'Allow error reports',
            'More info',
            'Finish',
          ],
        ),
      ]) {
        await _goToStep(tester, heading);
        expect(
          find.byKey(const ValueKey('setup-tv-fit-without-scroll')),
          findsWidgets,
        );
        expect(find.byType(SingleChildScrollView), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          index == 3 ? 'setup.continue' : 'setup.step.$index.first-choice',
        );
        for (final label in labels) {
          expect(
            find.text(label).hitTestable(),
            findsOneWidget,
            reason: '$label on $heading',
          );
        }
        expect(tester.takeException(), isNull, reason: heading);
        if (index == 0) {
          expect(
            find.textContaining('not affiliated with TetoTV'),
            findsOneWidget,
          );
          expect(
            find.textContaining('active paid subscription'),
            findsOneWidget,
          );
          expect(
            find.textContaining('No torrent manifests are needed'),
            findsOneWidget,
          );
        }
        if (index == 3) {
          final heights = [
            for (final title in [
              'Display Studio',
              'Theme Studio',
              'Caption Studio',
            ])
              tester.getSize(find.byKey(ValueKey('setup-guide-$title'))).height,
          ];
          expect(
            heights.toSet().length,
            1,
            reason: 'studio cards match in height',
          );
          expect(find.text('Navigation & logo size'), findsNothing);
          expect(find.text('Featured hero'), findsNothing);
        }
      }
    },
  );

  testWidgets('remote Select continues directly from the customization guide', (
    tester,
  ) async {
    await _pumpSetup(tester, const Size(960, 540), isTelevision: true);
    await _goToStep(tester, 'Make TetoTV yours');

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'setup.continue');
    for (final title in ['Display Studio', 'Theme Studio', 'Caption Studio']) {
      // These are guides, not hidden interactive settings.
      final guide = find.byKey(ValueKey('setup-guide-$title'));
      expect(
        find.descendant(of: guide, matching: find.byType(Focus)),
        findsNothing,
      );
      expect(
        find.descendant(of: guide, matching: find.byType(GestureDetector)),
        findsNothing,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('One last choice'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'setup.step.4.first-choice',
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Make TetoTV yours'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'setup.continue');
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(1280, 720),
    const Size(1920, 1080),
    const Size(360, 800),
  ]) {
    testWidgets('customization guide fits $size without layout errors', (
      tester,
    ) async {
      await _pumpSetup(tester, size, isTelevision: size.width >= 960);
      await _goToStep(tester, 'Make TetoTV yours');
      for (final title in [
        'Display Studio',
        'Theme Studio',
        'Caption Studio',
      ]) {
        final guide = find.byKey(ValueKey('setup-guide-$title'));
        if (size.width < 960) {
          await tester.ensureVisible(guide);
          await tester.pumpAndSettle();
        }
        expect(find.text(title).hitTestable(), findsOneWidget);
      }
      expect(find.text('Continue').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
    testWidgets('TV customization guide fits in $code at 960x540', (
      tester,
    ) async {
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        locale: Locale(code),
      );
      final context = tester.element(find.byType(InitialSetupScreen));
      final ui = TetoLocalizations.of(context);
      await _goToStep(tester, 'Make TetoTV yours');
      for (final title in [
        'Display Studio',
        'Theme Studio',
        'Caption Studio',
      ]) {
        expect(find.text(ui.text(title)).hitTestable(), findsOneWidget);
      }
      expect(find.text(ui.text('Continue')).hitTestable(), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'setup.continue');
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('setup clearly discloses default-on crash reports and Discord', (
    tester,
  ) async {
    final discord = await _pumpSetup(tester, const Size(1280, 720));

    await _goToStep(tester, 'Connect your accounts');

    expect(find.text('Connect your accounts'), findsOneWidget);
    expect(find.text('Enable live count'), findsNothing);
    expect(find.textContaining('live viewer'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(InitialSetupScreen)),
    );
    expect(
      container
          .read(settingsPreferencesProvider)
          .anonymousCrashReportingEnabled,
      isTrue,
    );

    await tester.tap(find.text('Link Discord (optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Discord age requirement'), findsOneWidget);
    expect(discord.authenticateCalls, 0);
    await tester.tap(find.byKey(const ValueKey('discord-age-confirm')));
    await tester.pumpAndSettle();
    expect(discord.authenticateCalls, 1);
    expect(find.text('Discord linked and enabled'), findsOneWidget);

    await _goToStep(tester, 'One last choice');
    expect(find.text('One last choice'), findsOneWidget);
    expect(find.text('Do not send'), findsOneWidget);
    expect(find.text('Allow error reports'), findsOneWidget);
    expect(
      find.textContaining('start enabled on new installs'),
      findsOneWidget,
    );
    await tester.tap(find.text('Do not send'));
    await tester.pumpAndSettle();
    expect(
      container
          .read(settingsPreferencesProvider)
          .anonymousCrashReportingEnabled,
      isFalse,
    );
  });

  testWidgets('Beta setup offers a default-on anonymous count opt-out', (
    tester,
  ) async {
    await _pumpSetup(tester, const Size(960, 540), isBetaBuild: true);
    for (var step = 0; step < 4; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    expect(
      find.text('Anonymous Beta live count').hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Count me in').hitTestable(), findsOneWidget);
    expect(find.text('Opt out').hitTestable(), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(InitialSetupScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).anonymousUsageCountEnabled,
      isTrue,
    );
    await tester.tap(find.text('Opt out'));
    await tester.pumpAndSettle();
    expect(
      container.read(settingsPreferencesProvider).anonymousUsageCountEnabled,
      isFalse,
    );
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV setup opens device pairing without launching a browser', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/setup',
          builder: (context, state) => const InitialSetupScreen(),
        ),
        GoRoute(
          path: '/pair/discord',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('TV DISCORD PAIRING'))),
        ),
      ],
    );
    addTearDown(router.dispose);
    final discord = await _pumpSetup(
      tester,
      const Size(1280, 720),
      isTelevision: true,
      router: router,
    );

    await _goToStep(tester, 'Connect your accounts');
    await tester.tap(find.text('Link Discord (optional)'));
    await tester.pumpAndSettle();

    expect(find.text('TV DISCORD PAIRING'), findsOneWidget);
    expect(discord.authenticateCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('setup repairs a stale Fire TV flag before Discord linking', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/setup',
          builder: (context, state) => const InitialSetupScreen(),
        ),
        GoRoute(
          path: '/pair/discord',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('TV DISCORD PAIRING'))),
        ),
      ],
    );
    addTearDown(router.dispose);
    final discord = await _pumpSetup(
      tester,
      const Size(1280, 720),
      isTelevision: false,
      nativeCategory: AndroidDeviceCategory.television,
      router: router,
    );

    await _goToStep(tester, 'Connect your accounts');
    await tester.tap(find.text('Link Discord (optional)'));
    await tester.pumpAndSettle();

    expect(find.text('TV DISCORD PAIRING'), findsOneWidget);
    expect(discord.authenticateCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV setup keeps Debrid and sources together before accounts', (
    tester,
  ) async {
    await _pumpSetup(tester, const Size(960, 540), isTelevision: true);

    await _goToStep(tester, 'Set up streaming');

    _expectSourcesStep(tester, isTelevision: true);
    expect(find.byIcon(Icons.qr_code_rounded), findsOneWidget);
    expect(find.byIcon(Icons.phone_android_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Add with phone'));
    await tester.pumpAndSettle();
    expect(find.byType(SourcePairingDialog), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Connect your accounts'), findsOneWidget);
  });

  for (final size in const [Size(360, 800), Size(800, 360)]) {
    testWidgets(
      'Sources setup step fits phone ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        await _pumpSetup(tester, size);
        await _goToStep(tester, 'Set up streaming');

        _expectSourcesStep(tester, isTelevision: false);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'setup scans quietly and only shows actionable compatibility advice',
    (tester) async {
      await _pumpSetup(tester, const Size(1280, 720));
      await _goToStep(tester, 'Choose your playback defaults');

      final container = ProviderScope.containerOf(
        tester.element(find.byType(InitialSetupScreen)),
      );
      final deviceSetup =
          container.read(deviceSetupProvider.notifier)
              as _StaticDeviceSetupController;
      expect(deviceSetup.scanCalls, 1);
      expect(find.text('Playback compatibility'), findsNothing);
      expect(find.text('H.264 / AVC'), findsNothing);

      expect(find.text('Choose your playback defaults'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('setup-compatibility-warning')),
        findsOneWidget,
      );
      expect(find.textContaining('1080p H.264'), findsOneWidget);
      expect(find.textContaining('AV1/HEVC'), findsNothing);
    },
  );

  testWidgets('modern TVs do not get a compatibility warning', (tester) async {
    await _pumpSetup(
      tester,
      const Size(1280, 720),
      deviceProfile: const TvDeviceProfile(
        manufacturer: 'Example',
        model: 'TV',
        sdk: 35,
        abis: ['arm64-v8a'],
        displayModes: [],
        hdrTypes: [],
        codecs: [
          TvCodecCapability(
            name: 'hardware.avc',
            mime: 'video/avc',
            hardware: true,
          ),
        ],
        audioOutputs: [],
      ),
    );

    await _goToStep(tester, 'Choose your playback defaults');
    expect(
      find.byKey(const ValueKey('setup-compatibility-warning')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'first choice owns initial focus and remote Back returns a step',
    (tester) async {
      await _pumpSetup(tester, const Size(960, 540), isTelevision: true);

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.step.0.first-choice',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Connect your accounts'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Set up streaming'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Leave setup?'), findsOneWidget);
      expect(find.text('Keep setting up'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV setup Back action and remote Back return to the method chooser',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/setup/start',
        routes: [
          GoRoute(
            path: '/setup/start',
            builder: (context, state) => const Scaffold(
              body: Center(
                child: Text(
                  'SETUP METHOD CHOOSER',
                  key: ValueKey('setup-method-destination'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/setup',
            builder: (context, state) =>
                const InitialSetupScreen(returnToMethodChoice: true),
          ),
        ],
      );
      addTearDown(router.dispose);
      await _pumpSetup(
        tester,
        const Size(960, 540),
        isTelevision: true,
        router: router,
      );

      router.push('/setup?from=method-choice');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('setup-method-back')), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'setup.step.0.first-choice',
      );

      await tester.tap(find.byKey(const ValueKey('setup-method-back')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('setup-method-destination')),
        findsOneWidget,
      );

      router.push('/setup?from=method-choice');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('setup-method-destination')),
        findsOneWidget,
      );
      expect(find.text('Leave setup?'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Back exit never waits for the quiet device scan', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final delayedDeviceSetup = _DelayedDeviceSetupController();
    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: '/setup',
          builder: (context, state) => const InitialSetupScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceSetupProvider.overrideWith((_) => delayedDeviceSetup),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    expect(delayedDeviceSetup.state.loading, isTrue);

    expect(find.text('Set up later'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave setup'));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
    const storage = FlutterSecureStorage();
    expect(await storage.read(key: initialSetupCompletedStorageKey), 'true');
    delayedDeviceSetup.completeScan(_legacyDeviceProfile);
    await tester.pump();
    await tester.pump();
    expect(delayedDeviceSetup.markCompletedCalls, 1);
    expect(delayedDeviceSetup.state.previouslyCompleted, isTrue);

    delayedDeviceSetup.persistWhenReady();
    await tester.pump();
    expect(delayedDeviceSetup.markCompletedCalls, 1);
  });

  testWidgets('Finish persists a known report that arrives after navigation', (
    tester,
  ) async {
    final delayedDeviceSetup = _DelayedDeviceSetupController();
    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: '/setup',
          builder: (context, state) => const InitialSetupScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await _pumpSetup(
      tester,
      const Size(960, 540),
      router: router,
      deviceSetupController: delayedDeviceSetup,
    );

    for (var index = 0; index < 4; index++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(delayedDeviceSetup.markCompletedCalls, 0);

    delayedDeviceSetup.completeScan(_legacyDeviceProfile);
    await tester.pump();
    await tester.pump();
    expect(delayedDeviceSetup.markCompletedCalls, 1);
  });

  testWidgets('a late unknown report persists no calibration', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final delayedDeviceSetup = _DelayedDeviceSetupController();
    final router = GoRouter(
      initialLocation: '/setup',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: '/setup',
          builder: (context, state) => const InitialSetupScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceSetupProvider.overrideWith((_) => delayedDeviceSetup),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave setup'));
    await tester.pumpAndSettle();
    delayedDeviceSetup.completeScan(const TvDeviceProfile.unknown());
    await tester.pump();
    await tester.pump();

    expect(delayedDeviceSetup.markCompletedCalls, 0);
    expect(delayedDeviceSetup.state.previouslyCompleted, isFalse);
  });
}

Future<void> _goToStep(WidgetTester tester, String heading) async {
  final ui = TetoLocalizations.of(
    tester.element(find.byType(InitialSetupScreen)),
  );
  for (var attempt = 0; attempt < 5; attempt++) {
    if (find.text(ui.text(heading)).hitTestable().evaluate().isNotEmpty) return;
    await tester.tap(find.text(ui.text('Continue')));
    await tester.pumpAndSettle();
  }
  fail('Setup did not reach $heading');
}

const _legacyDeviceProfile = TvDeviceProfile(
  manufacturer: 'Example',
  model: 'Legacy TV',
  sdk: 33,
  abis: ['arm64-v8a'],
  displayModes: [],
  hdrTypes: [],
  codecs: [],
  audioOutputs: [],
);

Future<_SetupDiscordPlatform> _pumpSetup(
  WidgetTester tester,
  Size size, {
  bool isTelevision = false,
  bool isBetaBuild = false,
  bool discordAvailable = true,
  Locale locale = const Locale('en'),
  AndroidDeviceCategory? nativeCategory,
  TvDeviceProfile deviceProfile = const TvDeviceProfile(
    manufacturer: 'Example',
    model: 'Legacy TV',
    sdk: 33,
    abis: ['arm64-v8a'],
    displayModes: [],
    hdrTypes: [],
    codecs: [],
    audioOutputs: [],
  ),
  DeviceSetupController? deviceSetupController,
  GoRouter? router,
  bool extensionStep = false,
  Map<String, String> savedValues = const {},
  List<Override> overrides = const [],
}) async {
  FlutterSecureStorage.setMockInitialValues({
    initialSetupStartedStorageKey: 'true',
    userTorrentSourceManifestsStorageKey:
        '["https://one.example/manifest.json",'
        '"https://two.example/manifest.json",'
        '"https://three.example/manifest.json"]',
    ...savedValues,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final marketplace = _StaticMarketplaceController(
    MarketplaceState(
      repositories: [
        AddonRepository(
          url: 'https://one.example/marketplace.json',
          updatedAt: DateTime(2026),
        ),
        AddonRepository(
          url: 'https://two.example/marketplace.json',
          updatedAt: DateTime(2026),
        ),
      ],
      loading: false,
      catalog: extensionStep
          ? [
              for (final name in ['Anime source', 'Web source', 'Manga source'])
                MarketplaceAddon(
                  id: name.toLowerCase().replaceAll(' ', '.'),
                  name: name,
                  description: 'A source from your configured repository.',
                  author: 'TetoTV test fixture',
                  manifestUri: Uri.parse('https://one.example/provider.json'),
                  repositoryUrl: 'https://one.example/marketplace.json',
                  language: 'javascript',
                  type: name.startsWith('Manga')
                      ? 'manga-provider'
                      : 'onlinestream-provider',
                  locale: 'en',
                ),
            ]
          : const [],
    ),
  );
  final pairing = _StaticSourcePairingController();
  final deviceSetup =
      deviceSetupController ?? _StaticDeviceSetupController(deviceProfile);
  final discord = _SetupDiscordPlatform(available: discordAvailable);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        marketplaceControllerProvider.overrideWith((_) => marketplace),
        aniyomiEnabledProvider.overrideWithValue(false),
        setupExtensionsAvailableProvider.overrideWith(
          (_) async => extensionStep,
        ),
        sourcePairingControllerProvider.overrideWith((_) => pairing),
        deviceSetupProvider.overrideWith((_) => deviceSetup),
        discordPresencePlatformProvider.overrideWithValue(discord),
        isTelevisionProvider.overrideWithValue(isTelevision),
        isInstalledBetaBuildProvider.overrideWithValue(isBetaBuild),
        discordAccountLinkResolverProvider.overrideWithValue(
          DiscordAccountLinkResolver(
            () async =>
                nativeCategory ??
                (isTelevision
                    ? AndroidDeviceCategory.television
                    : AndroidDeviceCategory.mobile),
          ),
        ),
        ...overrides,
      ],
      child: router == null
          ? MaterialApp(
              theme: AppTheme.dark,
              locale: locale,
              supportedLocales: TetoLocalizations.supportedLocales,
              localizationsDelegates: const [
                TetoLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: const RepaintBoundary(
                key: ValueKey('setup-test-capture'),
                child: InitialSetupScreen(),
              ),
            )
          : MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return discord;
}

void _expectSourcesStep(WidgetTester tester, {required bool isTelevision}) {
  expect(find.text('Set up streaming'), findsOneWidget);
  expect(find.text('Your sources'), findsOneWidget);
  expect(find.text(StreamSourceSetupNotice.message), findsOneWidget);
  expect(
    find.text('Only add sources you trust and are authorized to use.'),
    findsOneWidget,
  );
  expect(find.text('Repositories: 2 · Manifests: 3'), findsOneWidget);
  expect(find.text('Add with phone'), findsOneWidget);
  expect(find.text('Add manually'), findsOneWidget);
  expect(find.byKey(const ValueKey('setup-debrid-manual')), findsOneWidget);
  expect(find.text('Set up later'), findsNothing);
  expect(find.byKey(const ValueKey('setup-method-back')), findsNothing);
  expect(find.text('Back'), findsNothing);
  expect(find.text('Continue'), findsOneWidget);
}

class _StaticMarketplaceController extends MarketplaceController {
  _StaticMarketplaceController(MarketplaceState initial)
    : this._(AddonStore(TetoTvDatabase.instance), initial);

  _StaticMarketplaceController._(AddonStore store, MarketplaceState initial)
    : super(store, MarketplaceClient(store)) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

List<Override> _providerOverrides(_AccountProbe probe) => [
  realDebridClientFactoryProvider.overrideWithValue(
    (_) => _SetupRealDebridClient(probe),
  ),
  torBoxClientFactoryProvider.overrideWithValue(
    (_) => _SetupTorBoxClient(probe),
  ),
  allDebridClientFactoryProvider.overrideWithValue(
    (_) => _SetupAllDebridClient(probe),
  ),
  premiumizeClientFactoryProvider.overrideWithValue(
    (_) => _SetupPremiumizeClient(probe),
  ),
];

class _AccountProbe {
  int calls = 0;
  Object? failure;
  Completer<void>? gate;

  Future<T> read<T>(T account) async {
    calls++;
    if (gate case final pending?) await pending.future;
    if (failure case final error?) throw error;
    return account;
  }
}

class _SetupRealDebridClient extends RealDebridClient {
  _SetupRealDebridClient(this.probe) : super(token: 'fixture');
  final _AccountProbe probe;
  @override
  Future<RealDebridAccount> account() => probe.read(
    const RealDebridAccount(id: 1, username: 'Fixture', type: 'premium'),
  );
}

class _SetupTorBoxClient extends TorBoxClient {
  _SetupTorBoxClient(this.probe) : super(token: 'fixture');
  final _AccountProbe probe;
  @override
  Future<TorBoxAccount> account() => probe.read(
    const TorBoxAccount(
      id: 1,
      email: 'fixture@example.test',
      plan: 2,
      isSubscribed: true,
    ),
  );
}

class _SetupAllDebridClient extends AllDebridClient {
  _SetupAllDebridClient(this.probe) : super(token: 'fixture');
  final _AccountProbe probe;
  @override
  Future<AllDebridAccount> account() => probe.read(
    const AllDebridAccount(
      username: 'Fixture',
      email: 'fixture@example.test',
      isPremium: true,
    ),
  );
}

class _SetupPremiumizeClient extends PremiumizeClient {
  _SetupPremiumizeClient(this.probe) : super(token: 'fixture');
  final _AccountProbe probe;
  @override
  Future<PremiumizeAccount> account() => probe.read(
    PremiumizeAccount(
      customerId: 'fixture',
      limitUsed: 0,
      boosterPoints: 0,
      premiumUntil: DateTime.utc(2099),
    ),
  );
}

class _StaticSourcePairingController extends SourcePairingController {
  _StaticSourcePairingController()
    : super(
        () async => null,
        (_) => throw UnimplementedError(),
        (_) async => const SourceImportSummary(),
      );

  @override
  Future<void> start() async {
    state = const SourcePairingState(
      stage: SourcePairingStage.failed,
      message: 'Pairing fixture',
    );
  }
}

class _StaticDeviceSetupController extends DeviceSetupController {
  _StaticDeviceSetupController(this.profile)
    : super(const FlutterSecureStorage());

  final TvDeviceProfile profile;
  int scanCalls = 0;

  @override
  Future<void> scan() async {
    scanCalls++;
    state = DeviceSetupState(report: buildDeviceCalibrationReport(profile));
  }

  @override
  Future<void> markCompleted() async {
    state = state.copyWith(previouslyCompleted: true);
  }
}

class _DelayedDeviceSetupController extends DeviceSetupController {
  _DelayedDeviceSetupController() : this._(Completer<TvDeviceProfile>());

  _DelayedDeviceSetupController._(this._scanCompleter)
    : super(
        const FlutterSecureStorage(),
        loadProfile: () => _scanCompleter.future,
      );

  final Completer<TvDeviceProfile> _scanCompleter;
  int markCompletedCalls = 0;

  @override
  Future<void> markCompleted() async {
    markCompletedCalls++;
    state = state.copyWith(previouslyCompleted: true);
  }

  void completeScan(TvDeviceProfile profile) =>
      _scanCompleter.complete(profile);
}

class _SetupDiscordPlatform implements DiscordPresencePlatform {
  _SetupDiscordPlatform({this.available = true});
  final bool available;
  int authenticateCalls = 0;

  @override
  Stream<DiscordBridgeEvent> get events => const Stream.empty();

  @override
  Future<DiscordTokenBundle> authenticate() async {
    authenticateCalls++;
    return DiscordTokenBundle(
      accessToken: 'access-token',
      refreshToken: 'refresh-token',
      tokenType: 0,
      expiresAt: DateTime.now().add(const Duration(days: 7)),
      scopes: 'openid sdk.social_layer_presence',
    );
  }

  @override
  Future<void> cancelAuthentication() async {}

  @override
  Future<void> connect(DiscordTokenBundle token) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<DiscordTokenBundle> refreshToken(String refreshToken) =>
      throw UnimplementedError();

  @override
  Future<bool> revoke(String token) async => true;

  @override
  Future<Map<Object?, Object?>> sdkInfo() async => {
    'available': available,
    'status': 'disconnected',
    'version': '1.10.18369',
  };
}
