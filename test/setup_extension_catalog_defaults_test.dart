import 'dart:async';

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_client.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/aniyomi/presentation/aniyomi_screen.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_continue_button.dart';
import 'package:anime_tv/features/settings/presentation/initial_setup_screen.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  testWidgets(
    'long setup catalog keeps Down in the grid; Continue installs then advances',
    (tester) async {
      final fixture = await _pump(
        tester,
        language: AppLanguage.english,
        size: const Size(960, 540),
        nativeConfigured: false,
        realSetup: true,
        webCount: 90,
      );
      expect(
        find.byKey(const ValueKey('setup-extension-selection-bar')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('setup-install-selected')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('setup-clear-selection')), findsNothing);
      final first = find.byKey(const ValueKey('setup-select-web-many.0'));
      await tester.ensureVisible(first);
      tester
          .widget<SourceCatalogSelectionTile>(first)
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Install & continue (1)'), findsOneWidget);
      for (var index = 3; index < 90; index += 3) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        final focused = find.byWidgetPredicate(
          (w) =>
              w is SourceCatalogSelectionTile &&
              (w.focusNode?.hasFocus ?? false),
        );
        expect(
          focused,
          findsOneWidget,
          reason: 'Down must stay in the grid at row $index.',
        );
        expect(
          tester.widget<SourceCatalogSelectionTile>(focused).key,
          ValueKey('setup-select-web-many.$index'),
        );
      }
      final button = tester.widget<SetupExtensionsContinueButton>(
        find.byKey(const ValueKey('setup-extensions-continue')),
      );
      for (
        var attempt = 0;
        attempt < 2 && !button.focusNode!.hasFocus;
        attempt++
      ) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(button.focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SourceCatalogSelectionTile>(
              find.byKey(const ValueKey('setup-select-web-many.87')),
            )
            .focusNode!
            .hasFocus,
        isTrue,
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('setup-defaults-capture')),
        'setup-continue-only-960',
      );
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Install selected extensions?'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Install & continue (1)'), findsOneWidget);
      expect(fixture.marketplace.installs, isEmpty);
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Install selected'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fixture.marketplace.installs, ['many.0']);
      expect(
        find.byKey(const ValueKey('setup-extensions-continue')),
        findsNothing,
      );
      expect(find.text('Accounts'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Continue with no selection skips installs; failed selection never advances',
    (tester) async {
      final fixture = await _pump(
        tester,
        language: AppLanguage.english,
        nativeConfigured: false,
        realSetup: true,
      );
      fixture.marketplace.failInstall = 'fixture.en';
      await tester.tap(
        find.byKey(const ValueKey('setup-select-web-fixture.en')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Install selected'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Close')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Install & continue (1)'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('setup-select-web-fixture.en')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Accounts'), findsOneWidget);
      expect(fixture.marketplace.installs, ['fixture.en']);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'audio badges and inclusive filters work across both setup catalogs',
    (tester) async {
      final fixture = await _pump(tester, language: AppLanguage.english);
      fixture.marketplace.seedAudio();
      fixture.native.seedAudio();
      await tester.pumpAndSettle();
      for (final filter in [
        SourceAudioFilter.sub,
        SourceAudioFilter.dub,
        SourceAudioFilter.both,
        SourceAudioFilter.notReported,
      ]) {
        final control = find.byKey(const ValueKey('source-audio-filter'));
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('source-audio-option-${filter.name}')),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).audioFilter,
          filter,
        );
        for (final support in SourceAudioSupport.values) {
          for (final technology in ['Aniyomi', 'Seanime']) {
            final name = find.text('$technology ${support.name}');
            if (filter.matches(support)) {
              await tester.ensureVisible(name);
              expect(name, findsOneWidget);
            } else {
              expect(name, findsNothing);
            }
          }
        }
        if (filter == SourceAudioFilter.both) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('setup-defaults-capture')),
            'source-audio-both-filter',
          );
        }
        expect(fixture.marketplace.state.installed, isEmpty);
        expect(fixture.native.state.approved, isEmpty);
      }
      final reset = find.byKey(const ValueKey('source-clear-filters'));
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).audioFilter,
        SourceAudioFilter.all,
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final language in AppLanguage.values) {
    testWidgets(
      'setup selects saved ${language.code} for both extension catalogs',
      (tester) async {
        await _pump(tester, language: language);
        expect(
          find.text(
            'Language: ${marketplaceCatalogLanguageLabel(language.code)}',
          ),
          findsOneWidget,
        );
        final native = tester.widget<AniyomiScreen>(find.byType(AniyomiScreen));
        expect(native.language, language.code);
        expect(
          find.text('Aniyomi ${language.code.toUpperCase()}'),
          findsOneWidget,
        );
        for (final other in AppLanguage.values.where(
          (value) => value != language,
        )) {
          expect(
            find.text('Aniyomi ${other.code.toUpperCase()}'),
            findsNothing,
          );
        }
        final seanime = find.text('Seanime ${language.code.toUpperCase()}');
        await tester.scrollUntilVisible(
          seanime,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(seanime, findsOneWidget);
        for (final other in AppLanguage.values.where(
          (value) => value != language,
        )) {
          expect(
            find.text('Seanime ${other.code.toUpperCase()}'),
            findsNothing,
          );
        }
        final card = find.ancestor(
          of: seanime,
          matching: find.byType(SourceCatalogCard),
        );
        expect(
          tester.getTopLeft(find.byType(AniyomiScreen)).dy,
          greaterThan(tester.getTopLeft(card).dy),
        );
        if (language == AppLanguage.english) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('setup-defaults-capture')),
            'setup-extensions-seanime-first',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('All languages is explicit and survives repository refresh', (
    tester,
  ) async {
    final fixture = await _pump(tester, language: AppLanguage.spanish);
    final languageButton = find.text('Language: Spanish');
    await tester.tap(languageButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All languages'));
    await tester.pumpAndSettle();
    expect(find.text('Language: All'), findsOneWidget);
    expect(
      tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).language,
      isNull,
    );
    expect(find.text('Aniyomi EN'), findsOneWidget);
    expect(find.text('Aniyomi ES'), findsOneWidget);
    fixture.native.refreshFixture();
    fixture.marketplace.refreshFixture();
    await tester.pumpAndSettle();
    expect(find.text('Language: All'), findsOneWidget);
    expect(
      tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).language,
      isNull,
    );
    expect(fixture.native.state.approved, isEmpty);
    expect(fixture.marketplace.state.installed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact setup keeps the default filter and Aniyomi selection usable',
    (tester) async {
      await _pump(
        tester,
        language: AppLanguage.english,
        size: const Size(360, 760),
      );
      expect(find.text('Language: English').hitTestable(), findsOneWidget);
      final install = find
          .descendant(
            of: find.byType(AniyomiScreen),
            matching: find.byType(SourceCatalogSelectionTile),
          )
          .first;
      await tester.ensureVisible(install);
      await tester.pumpAndSettle();
      expect(install.hitTestable(), findsOneWidget);
      final rect = tester.getRect(install);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('setup-defaults-capture')),
        'setup-extensions-aniyomi-phone',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'missing chosen language stays selected instead of leaking other languages',
    (tester) async {
      final fixture = await _pump(
        tester,
        language: AppLanguage.hindi,
        onlyEnglish: true,
      );
      expect(find.text('Language: Hindi'), findsOneWidget);
      expect(find.text('Aniyomi EN'), findsNothing);
      expect(find.text('Seanime EN'), findsNothing);
      expect(find.text('No extensions match this filter'), findsOneWidget);
      fixture.native.refreshFixture();
      await tester.pumpAndSettle();
      expect(find.text('Language: Hindi'), findsOneWidget);
      await tester.tap(find.text('Language: Hindi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All languages'));
      await tester.pumpAndSettle();
      expect(find.text('Language: All'), findsOneWidget);
      expect(find.text('Aniyomi EN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('setup follows a restored language until the user overrides it', (
    tester,
  ) async {
    final fixture = await _pump(tester, language: AppLanguage.english);
    await fixture.settings.setInterfaceLanguage(AppLanguage.german);
    await tester.pumpAndSettle();
    expect(find.text('Language: German'), findsOneWidget);
    expect(
      tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).language,
      'de',
    );
    await tester.tap(find.text('Language: German'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spanish'));
    await tester.pumpAndSettle();
    await fixture.settings.setInterfaceLanguage(AppLanguage.french);
    await tester.pumpAndSettle();
    expect(find.text('Language: Spanish'), findsOneWidget);
    expect(
      tester.widget<AniyomiScreen>(find.byType(AniyomiScreen)).language,
      'es',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Seanime-only setup does not invent an empty Aniyomi section', (
    tester,
  ) async {
    await _pump(tester, language: AppLanguage.english, nativeConfigured: false);
    expect(find.byType(AniyomiScreen), findsNothing);
    expect(find.text('Seanime EN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(360, 760), const Size(960, 540)]) {
    testWidgets('select both catalogs and install with one approval at $size', (
      tester,
    ) async {
      final fixture = await _pump(
        tester,
        language: AppLanguage.english,
        size: size,
      );
      final web = find.byKey(const ValueKey('setup-select-web-fixture.en'));
      final native = find
          .descendant(
            of: find.byType(AniyomiScreen),
            matching: find.byType(SourceCatalogSelectionTile),
          )
          .first;
      for (final card in [web, native]) {
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
      }
      expect(find.text('Install'), findsNothing);
      expect(
        find.byKey(const ValueKey('setup-extension-selection-bar')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('setup-clear-selection')), findsNothing);
      expect(find.text('Install & continue (2)'), findsOneWidget);
      expect(fixture.selection.selectedCount, 2);
      expect(fixture.marketplace.installs, isEmpty);
      expect(fixture.native.installs, isEmpty);
      final batch = find.byKey(const ValueKey('setup-extensions-continue'));
      expect(batch.hitTestable(), findsOneWidget);
      expect(tester.getRect(batch).bottom, lessThanOrEqualTo(size.height));
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('setup-defaults-capture')),
        'setup-batch-selected-${size.width.toInt()}',
      );
      await tester.tap(batch);
      await tester.pumpAndSettle();
      expect(find.text('Install selected extensions?'), findsOneWidget);
      expect(find.text('Verified signer (SHA-256)'), findsOneWidget);
      expect(fixture.native.inspections, hasLength(1));
      expect(fixture.native.installs, isEmpty);
      expect(fixture.marketplace.installs, isEmpty);
      expect(find.textContaining('Playback unavailable •'), findsNothing);
      final confirm = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Install selected'),
      );
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(fixture.marketplace.installs, ['fixture.en']);
      expect(fixture.native.installs, ['aniyomi:anime:test.fixture.en']);
      expect(fixture.selection.status, '2 installed');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('batch approval shows playback limitations per inspected APK', (
    tester,
  ) async {
    final fixture = await _pump(tester, language: AppLanguage.english);
    fixture.native.requiresLocalProxy = true;
    final native = find
        .descendant(
          of: find.byType(AniyomiScreen),
          matching: find.byType(SourceCatalogSelectionTile),
        )
        .first;
    await tester.ensureVisible(native);
    await tester.tap(native);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Playback unavailable •'), findsOneWidget);
    expect(fixture.native.installs, isEmpty);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
    );
    await tester.pumpAndSettle();
    expect(fixture.native.installs, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selection survives filters; individual tiles toggle without a clear-all footer',
    (tester) async {
      final fixture = await _pump(tester, language: AppLanguage.english);
      final web = find.byKey(const ValueKey('setup-select-web-fixture.en'));
      final tile = tester.widget<SourceCatalogSelectionTile>(web);
      tile.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 1);
      await tester.tap(find.text('Language: English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spanish'));
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 1);
      await tester.tap(
        find.byKey(const ValueKey('setup-select-web-fixture.es')),
      );
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 2);
      await tester.tap(
        find.byKey(const ValueKey('setup-select-web-fixture.es')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Language: Spanish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('setup-select-web-fixture.en')),
      );
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 0);
      expect(fixture.marketplace.installs, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancelling batch approval installs nothing', (tester) async {
    final fixture = await _pump(tester, language: AppLanguage.english);
    await tester.tap(find.byKey(const ValueKey('setup-select-web-fixture.en')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Cancel')),
    );
    await tester.pumpAndSettle();
    expect(fixture.marketplace.installs, isEmpty);
    expect(fixture.selection.selectedCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed extensions stay selected without blocking the others or duplicating installs',
    (tester) async {
      final fixture = await _pump(tester, language: AppLanguage.english);
      fixture.marketplace.seedAudio();
      fixture.marketplace.failInstall = 'audio.sub';
      fixture.marketplace.delayInstall = Completer<void>();
      await tester.pumpAndSettle();
      for (final id in ['audio.sub', 'audio.dub']) {
        final card = find.byKey(ValueKey('setup-select-web-$id'));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Install selected'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('setup-extensions-continue')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(fixture.marketplace.installs, hasLength(1));
      fixture.marketplace.delayInstall!.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('Some extensions could not be installed'),
        findsOneWidget,
      );
      expect(fixture.marketplace.installs, ['audio.sub', 'audio.dub']);
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Close')),
      );
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 1);
      expect(fixture.selection.status, '1 installed');
      fixture.marketplace.failInstall = null;
      fixture.marketplace.delayInstall = null;
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Install selected'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fixture.marketplace.installs, [
        'audio.sub',
        'audio.dub',
        'audio.sub',
      ]);
      expect(fixture.selection.status, '1 installed');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failed APK inspection never approves it and leaves it selected',
    (tester) async {
      final fixture = await _pump(tester, language: AppLanguage.english);
      fixture.native.failInspection = true;
      final native = find
          .descendant(
            of: find.byType(AniyomiScreen),
            matching: find.byType(SourceCatalogSelectionTile),
          )
          .first;
      await tester.ensureVisible(native);
      await tester.tap(native);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Install selected extensions?'), findsNothing);
      expect(
        find.text('Some extensions could not be installed'),
        findsOneWidget,
      );
      expect(fixture.native.installs, isEmpty);
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Close')),
      );
      await tester.pumpAndSettle();
      expect(fixture.selection.selectedCount, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('batch reports installed APKs whose source discovery failed', (
    tester,
  ) async {
    final fixture = await _pump(tester, language: AppLanguage.english);
    fixture.native.failDiscovery = true;
    final native = find
        .descendant(
          of: find.byType(AniyomiScreen),
          matching: find.byType(SourceCatalogSelectionTile),
        )
        .first;
    await tester.ensureVisible(native);
    await tester.tap(native);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Install selected'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Some extensions need attention'), findsOneWidget);
    expect(
      find.text(
        'Extension installed, but source discovery failed. Retry from Installed extensions.',
      ),
      findsOneWidget,
    );
    expect(fixture.native.installs, hasLength(1));
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Close')),
    );
    await tester.pumpAndSettle();
    expect(fixture.selection.selectedCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('APK trust cannot outlive runtime access revocation', (
    tester,
  ) async {
    final fixture = await _pump(tester, language: AppLanguage.english);
    final native = find
        .descendant(
          of: find.byType(AniyomiScreen),
          matching: find.byType(SourceCatalogSelectionTile),
        )
        .first;
    await tester.ensureVisible(native);
    await tester.tap(native);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-continue')));
    await tester.pumpAndSettle();
    await fixture.native.gateway.configure(false);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Install selected'),
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.native.installs, isEmpty);
    expect(find.text('Some extensions could not be installed'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Close')),
    );
    await tester.pumpAndSettle();
    expect(fixture.selection.selectedCount, 1);
    expect(tester.takeException(), isNull);
  });
}

Future<
  ({
    SettingsPreferencesController settings,
    _Native native,
    _Marketplace marketplace,
    SetupExtensionSelectionController selection,
  })
>
_pump(
  WidgetTester tester, {
  required AppLanguage language,
  Size size = const Size(1280, 900),
  bool onlyEnglish = false,
  bool nativeConfigured = true,
  bool realSetup = false,
  int webCount = 0,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    interfaceLanguageStorageKey: language.code,
    if (realSetup) ...{
      initialSetupStartedStorageKey: 'true',
      initialSetupStepStorageKey: 'extensions',
      initialSetupCompletedStorageKey: 'false',
    },
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final settings = SettingsPreferencesController(const FlutterSecureStorage());
  await settings.load();
  final languages = onlyEnglish ? [AppLanguage.english] : AppLanguage.values;
  final marketplace = _Marketplace(languages);
  if (webCount > 0) marketplace.seedMany(webCount);
  final gateway = _Gateway();
  final client = AniyomiRepositoryClient();
  addTearDown(client.dispose);
  addTearDown(gateway.dispose);
  final native = _Native(gateway, client, languages, nativeConfigured);
  final selection = SetupExtensionSelectionController();
  final continueFocus = FocusNode(debugLabel: 'fixture.continue');
  addTearDown(selection.dispose);
  addTearDown(continueFocus.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsPreferencesProvider.overrideWith((_) => settings),
        marketplaceControllerProvider.overrideWith((_) => marketplace),
        aniyomiEnabledProvider.overrideWithValue(true),
        aniyomiControllerProvider.overrideWith((_) => native),
        if (realSetup)
          setupExtensionsAvailableProvider.overrideWith((_) async => true),
        if (realSetup)
          deviceSetupProvider.overrideWith(
            (_) => DeviceSetupController(
              const FlutterSecureStorage(),
              loadProfile: () async => const TvDeviceProfile.unknown(),
              savePlayer: (_, _) async {},
            ),
          ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: RepaintBoundary(
          key: const ValueKey('setup-defaults-capture'),
          child: realSetup
              ? const InitialSetupScreen()
              : Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: SetupExtensionsContent(
                          selectionController: selection,
                          continueFocusNode: continueFocus,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: SetupExtensionsContinueButton(
                            key: const ValueKey('setup-extensions-continue'),
                            controller: selection,
                            focusNode: continueFocus,
                            onContinue: () {},
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    settings: settings,
    native: native,
    marketplace: marketplace,
    selection: selection,
  );
}

class _Marketplace extends MarketplaceController {
  _Marketplace(List<AppLanguage> languages)
    : super(
        AddonStore(TetoTvDatabase.instance),
        MarketplaceClient(AddonStore(TetoTvDatabase.instance)),
      ) {
    state = MarketplaceState(
      loading: false,
      catalog: [
        for (final language in languages)
          MarketplaceAddon(
            id: 'fixture.${language.code}',
            name: 'Seanime ${language.code.toUpperCase()}',
            description: 'Test source',
            author: 'TetoTV tests',
            manifestUri: Uri.parse(
              'https://repo.example/${language.code}.json',
            ),
            repositoryUrl: 'https://repo.example/catalog.json',
            language: 'javascript',
            type: 'onlinestream-provider',
            locale: language.code,
          ),
      ],
    );
  }
  void refreshFixture() =>
      state = state.copyWith(catalog: List.of(state.catalog));
  void seedMany(int count) => state = state.copyWith(
    catalog: [
      for (var i = 0; i < count; i++)
        MarketplaceAddon(
          id: 'many.$i',
          name: 'Source ${i.toString().padLeft(3, '0')}',
          description: 'Long catalog fixture',
          author: 'Tests',
          manifestUri: Uri.parse('https://repo.example/$i.json'),
          repositoryUrl: 'https://repo.example/catalog.json',
          language: 'javascript',
          type: 'onlinestream-provider',
          locale: 'en',
        ),
    ],
  );
  final installs = <String>[];
  String? failInstall;
  Completer<void>? delayInstall;
  @override
  Future<void> install(MarketplaceAddon addon) async {
    installs.add(addon.id);
    await delayInstall?.future;
    if (addon.id == failInstall) throw StateError('test-only failure');
    state = state.copyWith(
      installed: [
        ...state.installed.where((entry) => entry.manifest.id != addon.id),
        InstalledStreamingAddon(
          manifest: addon,
          payload: '',
          enabled: true,
          installedAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ],
    );
  }

  void seedAudio() => state = state.copyWith(
    catalog: [
      for (final support in SourceAudioSupport.values)
        MarketplaceAddon(
          id: 'audio.${support.name}',
          name: 'Seanime ${support.name}',
          description: 'Audio fixture',
          author: 'TetoTV tests',
          manifestUri: Uri.parse('https://repo.example/${support.name}.json'),
          repositoryUrl: 'https://repo.example/catalog.json',
          language: 'javascript',
          type: 'onlinestream-provider',
          locale: 'en',
          reportedAudioSupport: support,
        ),
    ],
  );
}

class _Native extends AniyomiController {
  _Native(
    AniyomiGateway gateway,
    AniyomiRepositoryClient client,
    List<AppLanguage> languages,
    bool configured,
  ) : super(
        gateway: gateway,
        client: client,
        storage: const FlutterSecureStorage(),
      ) {
    state = AniyomiState(
      available: true,
      repositories: [
        if (configured)
          AniyomiRepositoryEntry(
            Uri.parse('https://repo.example/index.json'),
            AniyomiMediaKind.anime,
          ),
      ],
      catalog: [
        if (configured)
          for (final language in languages)
            AniyomiRepositoryExtension(
              kind: AniyomiMediaKind.anime,
              packageName: 'test.fixture.${language.code}',
              name: 'Aniyomi ${language.code.toUpperCase()}',
              versionName: '1.0',
              versionCode: 1,
              extensionLib: '14',
              apkUri: Uri.parse('https://repo.example/${language.code}.apk'),
              iconUri: Uri.parse('https://repo.example/icon.png'),
              language: language.code,
              isNsfw: false,
              isTorrent: false,
              sources: const [],
            ),
      ],
    );
  }
  void refreshFixture() =>
      state = state.copyWith(catalog: List.of(state.catalog));
  final inspections = <String>[];
  final installs = <String>[];
  bool failInspection = false;
  bool failDiscovery = false;
  bool requiresLocalProxy = false;
  @override
  Future<Map<String, dynamic>> inspect(
    AniyomiRepositoryExtension extension,
  ) async {
    inspections.add(extension.identityKey);
    if (failInspection) throw StateError('test-only invalid signature');
    return {
      'inspectionId': extension.identityKey,
      'certificateSha256': 'a' * 64,
      'requiresLocalProxy': requiresLocalProxy,
    };
  }

  @override
  Future<void> approve(String inspectionId) async {
    installs.add(inspectionId);
    state = state.copyWith(
      approved: [
        ...state.approved,
        {'extensionId': inspectionId, 'kind': 'anime'},
      ],
      readiness: {
        if (failDiscovery)
          inspectionId: const AniyomiReadiness(AniyomiReadinessStage.failed),
      },
    );
  }

  void seedAudio() => state = state.copyWith(
    catalog: [
      for (final support in SourceAudioSupport.values)
        AniyomiRepositoryExtension(
          kind: AniyomiMediaKind.anime,
          packageName: 'test.audio.${support.name}',
          name: 'Aniyomi ${support.name}',
          versionName: '1.0',
          versionCode: 1,
          extensionLib: '14',
          apkUri: Uri.parse('https://repo.example/${support.name}.apk'),
          iconUri: Uri.parse('https://repo.example/icon.png'),
          language: 'en',
          isNsfw: false,
          isTorrent: false,
          sources: const [],
          reportedAudioSupport: support,
        ),
    ],
  );
}

class _Gateway extends AniyomiGateway {
  _Gateway() : super(supportedPlatform: false);
  @override
  bool get enabled => true;
}
