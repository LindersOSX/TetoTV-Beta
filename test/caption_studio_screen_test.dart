import 'dart:convert';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:sqflite/sqflite.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/caption_studio_screen.dart';
import 'package:anime_tv/features/player/presentation/caption_preview_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadSetupCaptureFonts);

  testWidgets(
    'series scope saves captions without modifying global defaults and can switch to global',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (_) async => null,
        writeValue: (_, _) async {},
        deleteValue: (_) async {},
      );
      await controller.load();
      final database = _CaptionDatabase()
        ..preferences = const SeriesPlaybackPreferences(
          subtitleTrackPreference: CaptionTrackPreference.signsAndSongs,
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => controller),
            tetoTvDatabaseProvider.overrideWithValue(database),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const CaptionStudioScreen(
              seriesMediaId: 42,
              seriesTitle: 'Fixture series',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('caption-studio-scope-series')),
        findsOneWidget,
      );
      final mode = find.byKey(const ValueKey('caption-studio-default-mode'));
      tester
          .widget<DropdownButtonFormField<PreferredCaptionMode>>(mode)
          .onChanged!(PreferredCaptionMode.disabled);
      await tester.pumpAndSettle();
      final apply = find.byKey(const ValueKey('caption-studio-apply'));
      await tester.scrollUntilVisible(
        apply,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(database.preferences.captionSettings!.mode, 'disabled');
      expect(database.preferences.captionScope, CaptionPreferenceScope.series);
      expect(
        database.preferences.subtitleTrackPreference,
        CaptionTrackPreference.signsAndSongs,
      );
      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.automatic,
      );
      // Change only the save destination. The same chosen Off preference becomes
      // global, and this show is explicitly opted back into global defaults.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('caption-studio-scope-series')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      tester
          .widget<DropdownButtonFormField<CaptionPreferenceScope>>(
            find.byKey(const ValueKey('caption-studio-scope-series')),
          )
          .onChanged!(CaptionPreferenceScope.global);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        apply,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(database.preferences.captionScope, CaptionPreferenceScope.global);
      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.disabled,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'position presets and manual height preview before Apply and reset',
    (tester) async {
      final controller = await _pumpStudio(tester);
      final selector = find.byKey(
        const ValueKey('caption-studio-position-original'),
      );
      await tester.scrollUntilVisible(
        selector,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Top').last);
      await tester.pumpAndSettle();
      CaptionPosition previewPosition() => tester
          .widget<CaptionPreviewScene>(find.byType(CaptionPreviewScene))
          .preferences
          .captionPosition;
      expect(previewPosition().preset, CaptionPositionPreset.top);
      expect(controller.state.captionPosition.enabled, isFalse);
      final slider = find.descendant(
        of: find.byKey(const ValueKey('caption-studio-position-slider')),
        matching: find.byType(Slider),
      );
      tester.widget<Slider>(slider).onChanged!(28);
      await tester.pumpAndSettle();
      expect(previewPosition().preset, CaptionPositionPreset.custom);
      expect(previewPosition().safePercent, 28);
      expect(controller.state.captionPosition.enabled, isFalse);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('caption-studio-capture')),
        'caption-studio-position-tv',
      );
      final apply = find.byKey(const ValueKey('caption-studio-apply'));
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(controller.state.captionPosition, previewPosition());
      await tester.tap(find.byKey(const ValueKey('caption-studio-reset')));
      await tester.pumpAndSettle();
      expect(previewPosition(), const CaptionPosition());
      expect(
        controller.state.captionPosition.enabled,
        isTrue,
        reason: 'Reset is a preview until Apply.',
      );
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(controller.state.captionPosition, const CaptionPosition());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact caption mode keeps the studio layout clear on TV', (
    tester,
  ) async {
    await _pumpStudio(tester);
    expect(
      find.byKey(const ValueKey('caption-studio-default-mode')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('caption-studio-mode-automatic')),
      findsNothing,
    );
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('caption-studio-capture')),
      'caption-studio-compact-default-mode',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('HUD Studio keeps the captured playback frame while editing', (
    tester,
  ) async {
    final controller = await _pumpStudio(tester);
    final frame = Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: CaptionStudioScreen(
            playerOverride: PreferredPlayer.mpv,
            playbackFrame: frame,
            playbackViewport: const Size(960, 540),
            videoFit: BoxFit.cover,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final preview = tester.widget<CaptionPreviewScene>(
      find.byType(CaptionPreviewScene),
    );
    expect(preview.playbackFrame, same(frame));
    expect(preview.playbackViewport, const Size(960, 540));
    expect(preview.videoFit, BoxFit.cover);
    expect(find.text('Sample scene'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CaptionPreviewScene>(find.byType(CaptionPreviewScene))
          .playbackFrame,
      same(frame),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'HUD studio previews the active engine without changing the preferred engine',
    (tester) async {
      final controller = await _pumpStudio(tester);
      final preferred = controller.state.preferredPlayer;
      final active = preferred == PreferredPlayer.media3
          ? PreferredPlayer.mpv
          : PreferredPlayer.media3;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: CaptionStudioScreen(playerOverride: active),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CaptionPreviewScene>(find.byType(CaptionPreviewScene))
            .preferences
            .preferredPlayer,
        active,
      );
      expect(controller.state.preferredPlayer, preferred);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'caption mode uses one compact selector with predictable remote focus',
    (tester) async {
      final controller = await _pumpStudio(tester);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.default-mode',
      );
      final mode = find.byKey(const ValueKey('caption-studio-default-mode'));
      expect(mode, findsOneWidget);
      expect(
        find.byKey(const ValueKey('caption-studio-mode-enabled')),
        findsNothing,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: mode, matching: find.text('On')),
        findsOneWidget,
      );
      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.automatic,
        reason: 'preview is not persisted before Apply',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.language',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.text-color',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.background',
      );
      for (final label in [
        'caption-studio.outline-color',
        'caption-studio.outline-width',
      ]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus?.debugLabel, label);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.text-size',
      );
      for (final label in [
        'caption-studio.position-preset',
        'caption-studio.position-height',
      ]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus?.debugLabel, label);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.apply',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.enabled,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'color picker is remote navigable and cancel keeps the current color',
    (tester) async {
      await _pumpStudio(tester);
      final tile = find.byKey(const ValueKey('caption-studio-text-color'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-color.preset-${0xFFFFFFFF}',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-color.preset-${0xFFFFF1D6}',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('#FFF1D6'), findsOneWidget);
      for (
        var index = 0;
        index < 6 &&
            FocusManager.instance.primaryFocus?.debugLabel !=
                'caption-color.exact';
        index++
      ) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-color.exact',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-color.cancel',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('caption-studio-color-picker')),
        findsNothing,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'caption-studio.text-color',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('caption-preview-text')))
            .style
            ?.color,
        Colors.white,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'background picker preserves exact transparency and shows its current swatch',
    (tester) async {
      await _pumpStudio(tester);
      final tile = find.byKey(
        const ValueKey('caption-studio-background-color'),
      );
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('caption-studio-background-exact-color')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('caption-studio-exact-color-input')),
        '#66112233',
      );
      await tester.tap(
        find.byKey(const ValueKey('caption-studio-use-exact-color')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('caption-studio-use-color')));
      await tester.pumpAndSettle();
      final swatch = tester.widget<Container>(
        find.byKey(const ValueKey('caption-studio-background-swatch')),
      );
      expect(
        (swatch.decoration as BoxDecoration).color,
        const Color(0x66112233),
      );
      expect(find.text('#66112233'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('TV Down visits position controls before Apply or Reset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => null,
      writeValue: (key, value) async {},
      deleteValue: (key) async {},
    );
    await controller.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const RepaintBoundary(
            key: ValueKey('caption-studio-capture'),
            child: CaptionStudioScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-size-slider')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final sizeFocus = tester
        .widget<Focus>(
          find
              .descendant(
                of: find.byKey(const ValueKey('caption-studio-size-slider')),
                matching: find.byType(Focus),
              )
              .first,
        )
        .focusNode!;
    sizeFocus.requestFocus();
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'caption-studio.reset',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'caption-studio.position-height',
    );
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'caption-studio.apply',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('caption colors and size preview before Apply and persist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stored = <String, String>{};
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => stored[key],
      writeValue: (key, value) async => stored[key] = value,
      deleteValue: (key) async => stored.remove(key),
    );
    await controller.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const CaptionStudioScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CaptionStudioScreen)),
    );
    expect(
      find.byKey(const ValueKey('caption-studio-preview')),
      findsOneWidget,
    );
    expect(container.read(settingsPreferencesProvider).captionTextSize, 34);

    Future<void> reveal(String key) async {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    const gold = 0xFFFFC857;
    const navy = 0xDD10233D;
    const outlineColor = 0xFF2979FF;
    expect(
      find.byKey(const ValueKey('caption-studio-color-picker')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('caption-studio-color-$gold')),
      findsNothing,
    );
    await reveal('caption-studio-text-color');
    await tester.tap(find.byKey(const ValueKey('caption-studio-text-color')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('caption-studio-color-${0xFF2979FF}')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('caption-studio-color-$gold')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-use-color')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('caption-preview-text')))
          .style
          ?.color,
      const Color(gold),
    );
    await reveal('caption-studio-background-color');
    await tester.tap(
      find.byKey(const ValueKey('caption-studio-background-color')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-color-$navy')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-use-color')));
    await tester.pumpAndSettle();
    expect(
      (tester
                  .widget<DecoratedBox>(
                    find.byKey(const ValueKey('caption-preview-background')),
                  )
                  .decoration
              as BoxDecoration)
          .color,
      const Color(navy),
    );
    await reveal('caption-studio-outline-color');
    await tester.tap(
      find.byKey(const ValueKey('caption-studio-outline-color')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('caption-studio-color-$outlineColor')),
    );
    await tester.tap(find.byKey(const ValueKey('caption-studio-use-color')));
    await tester.pumpAndSettle();
    await reveal('caption-studio-outline-slider');
    tester
        .widget<Slider>(
          find.descendant(
            of: find.byKey(const ValueKey('caption-studio-outline-slider')),
            matching: find.byType(Slider),
          ),
        )
        .onChanged!(4.5);
    await tester.pumpAndSettle();
    final outline = tester.widget<Text>(
      find.byKey(const ValueKey('caption-preview-outline')),
    );
    expect(outline.style!.foreground!.color.toARGB32(), outlineColor);
    expect(outline.style!.foreground!.strokeWidth, 4.5);
    expect(controller.state.captionOutlineWidth, 2.5);
    await reveal('caption-studio-size-slider');
    final slider = find.descendant(
      of: find.byKey(const ValueKey('caption-studio-size-slider')),
      matching: find.byType(Slider),
    );
    tester.widget<Slider>(slider).onChanged!(43);
    await tester.pump();
    expect(container.read(settingsPreferencesProvider).captionTextSize, 34);

    await reveal('caption-studio-apply');
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('caption-studio-actions')),
        matching: find.byType(ListView),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('caption-studio-apply')));
    await tester.pumpAndSettle();
    final saved = container.read(settingsPreferencesProvider);
    expect(saved.captionTextColor, gold);
    expect(saved.captionBackgroundColor, navy);
    expect(saved.captionTextSize, 43);
    expect(stored['appearance_caption_text_size'], '43.0');
    expect(stored['appearance_caption_outline_color'], '$outlineColor');
    expect(stored['appearance_caption_outline_width'], '4.5');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV arrows adjust caption font size one step', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => null,
      writeValue: (key, value) async {},
      deleteValue: (key) async {},
    );
    await controller.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const CaptionStudioScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-size-slider')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final focus = tester.widget<Focus>(
      find
          .descendant(
            of: find.byKey(const ValueKey('caption-studio-size-slider')),
            matching: find.byType(Focus),
          )
          .first,
    );
    focus.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Text size  34'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Text size  35'), findsOneWidget);
    for (var step = 0; step < 24; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }
    expect(find.text('Text size  12'), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.descendant(
        of: find.byKey(const ValueKey('caption-studio-size-slider')),
        matching: find.byType(Slider),
      ),
    );
    expect(slider.min, 12);
    expect(slider.value, 12);
    expect(tester.takeException(), isNull);
  });

  testWidgets('caption studio accepts an exact text color and previews it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => null,
      writeValue: (key, value) async {},
      deleteValue: (key) async {},
    );
    await controller.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const CaptionStudioScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(
      const ValueKey('caption-studio-text-exact-color'),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-text-color')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('caption-studio-text-color')));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('caption-studio-exact-color-input')),
      '#2979FF',
    );
    await tester.tap(
      find.byKey(const ValueKey('caption-studio-use-exact-color')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-use-color')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('caption-preview-text')))
          .style
          ?.color,
      const Color(0xFF2979FF),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone caption studio keeps preview and controls in bounds', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => null,
      writeValue: (key, value) async {},
      deleteValue: (key) async {},
    );
    await controller.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const CaptionStudioScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('caption-studio-preview')),
      findsOneWidget,
    );
    final selector = find.byKey(
      const ValueKey('caption-studio-position-original'),
    );
    await tester.scrollUntilVisible(
      selector,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raised').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CaptionPreviewScene>(find.byType(CaptionPreviewScene))
          .preferences
          .captionPosition
          .preset,
      CaptionPositionPreset.raised,
    );
    final position = find.byKey(
      const ValueKey('caption-studio-position-slider'),
    );
    await tester.ensureVisible(position);
    await tester.pumpAndSettle();
    await captureSetupSourcesWidget(
      tester,
      find
          .ancestor(
            of: find.byType(CaptionStudioScreen),
            matching: find.byType(RepaintBoundary),
          )
          .first,
      'caption-studio-position-phone',
    );
    expect(tester.takeException(), isNull);
  });
}

class _CaptionDatabase extends TetoTvDatabase {
  _CaptionDatabase() : super.forTesting(_UnusedCaptionSqlite());
  SeriesPlaybackPreferences preferences = const SeriesPlaybackPreferences();
  @override
  Future<SeriesPlaybackPreferences> seriesPreferences(int mediaId) async =>
      preferences;
  @override
  Future<void> saveSeriesPreferences(
    int mediaId,
    SeriesPlaybackPreferences value,
  ) async {
    preferences = value;
  }
}

class _UnusedCaptionSqlite implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<SettingsPreferencesController> _pumpStudio(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = SettingsPreferencesController(
    const FlutterSecureStorage(),
    readValue: (_) async => null,
    writeValue: (_, _) async {},
    deleteValue: (_) async {},
  );
  await controller.load();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [settingsPreferencesProvider.overrideWith((_) => controller)],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const RepaintBoundary(
          key: ValueKey('caption-studio-capture'),
          child: CaptionStudioScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}
