import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:anime_tv/features/settings/presentation/display_studio_screen.dart';
import 'package:anime_tv/features/settings/presentation/caption_studio_screen.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/streaming/data/real_debrid_models.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  const androidChannel = MethodChannel('dev.tetotv/android_tv');

  Future<void> openHomeShelves(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(AccountsScreen))).push(
      MaterialPageRoute<void>(builder: (_) => const DisplayStudioScreen()),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('display-studio-home-shelves'));
    await tester.scrollUntilVisible(
      entry,
      240,
      scrollable: find
          .descendant(
            of: find.byType(DisplayStudioScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('display-studio-shelf-tracking')),
      findsOneWidget,
    );
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, null);
  });

  for (final layout in <(String, Size)>[
    ('expanded', const Size(1280, 720)),
    ('compact', const Size(390, 844)),
  ]) {
    testWidgets('Classic Settings restores noninitial Back on ${layout.$1}', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = layout.$2;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith(
              (_) => _ClassicSettingsController(),
            ),
          ],
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      expect(find.byKey(const ValueKey('main-navigation')), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.customization.first',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'accounts.back');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.customization.first',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('D-pad traverses Appearance and switches to Services', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.area.appearance',
    );
    for (final expected in const [
      'accounts.settings-section.theme-display',
      'accounts.customization.first',
      'accounts.customization.home-content.featured',
      'accounts.customization.reset',
      'accounts.settings-section.language-titles',
      'accounts.app-language',
      'accounts.title-language',
      'accounts.show-title-style',
      'accounts.settings-section.input-feedback',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    final appearanceTab = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('settings-area-appearance')),
    );
    appearanceTab.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.area.playback',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.area.services',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.debrid-streaming',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.debrid.provider',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.debrid.connect',
    );
    expect(
      find.byKey(const ValueKey('settings-debrid-stream-sort')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-stream-source-priority')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-web-stream-quality')),
      findsOneWidget,
    );
  });

  testWidgets(
    'TV Settings keep the rail and use the polished single-list tabs',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _SettingsProfileController(),
            ),
          ],
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('main-nav-settings')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('settings-area-downloads')),
        findsNothing,
      );
      // The expanded rail now displays destination names by default. The
      // Settings page still has no duplicate heading above its TV tabs.
      expect(find.text('Settings'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('main-navigation')),
          matching: find.text('Settings'),
        ),
        findsOneWidget,
      );
      expect(find.text('APPEARANCE'), findsNothing);
      expect(find.text('Expand all'), findsNothing);
      expect(find.text('Collapse all'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('settings-toggle-all-sections')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('settings-search-field')),
        findsOneWidget,
      );

      final appearanceTab = find.byKey(
        const ValueKey('settings-area-appearance'),
      );
      expect(
        find.descendant(
          of: appearanceTab,
          matching: find.byIcon(Icons.palette_rounded),
        ),
        findsNothing,
      );
      final appearanceLabel = find.descendant(
        of: appearanceTab,
        matching: find.text('Appearance'),
      );
      expect(tester.widget<Text>(appearanceLabel).style?.fontSize, 16);
      final activeTabSurfaces = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: appearanceTab,
              matching: find.byType(AnimatedContainer),
            ),
          )
          .where(
            (widget) =>
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).gradient != null,
          );
      expect(activeTabSurfaces, hasLength(1));
      final activeDecoration =
          activeTabSurfaces.single.decoration! as BoxDecoration;
      final activeGradient = activeDecoration.gradient! as LinearGradient;
      expect(activeGradient.begin, Alignment.bottomCenter);
      expect(activeGradient.end, Alignment.topCenter);
      expect(activeDecoration.border!.bottom.width, 3);

      expect(find.text('Theme & display'), findsOneWidget);
      expect(find.text('Navigation'), findsNothing);
      expect(find.text('Home screen'), findsNothing);
      expect(find.text('Theme Studio'), findsOneWidget);
      expect(find.text('Title language'), findsOneWidget);
      expect(find.text('Show title style'), findsOneWidget);
      expect(find.text('Menu order'), findsNothing);
      expect(find.text('Display Studio'), findsOneWidget);
      expect(find.text('Poster metadata'), findsNothing);
      expect(find.text('Continue watching'), findsNothing);

      final themeStudioFocusable = find.descendant(
        of: find.byKey(const ValueKey('open-theme-studio')),
        matching: find.byType(TvFocusable),
      );
      final titleLanguageFocusable = find.descendant(
        of: find.byKey(const ValueKey('settings-appearance-title-language')),
        matching: find.byType(TvFocusable),
      );
      final themeStudioRect = tester.getRect(themeStudioFocusable);
      final titleLanguageRect = tester.getRect(titleLanguageFocusable);
      expect(
        titleLanguageRect.top - themeStudioRect.bottom,
        greaterThanOrEqualTo(5),
        reason: 'TV focus glows need a clear lane between Settings options.',
      );

      final themeCard = tester.getRect(
        find.byKey(const ValueKey('appearance-theme-display-card')),
      );
      final inputCard = tester.getRect(
        find.byKey(const ValueKey('appearance-input-feedback-card')),
      );
      expect((inputCard.left - themeCard.left).abs(), lessThan(1));
      expect((inputCard.width - themeCard.width).abs(), lessThan(1));
      expect(inputCard.top, greaterThan(themeCard.bottom));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('TV Settings toolbar and collapsible headers follow D-pad order', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isTelevisionProvider.overrideWithValue(true),
          trackingAccountsControllerProvider.overrideWith(
            (_) => _SettingsProfileController(),
          ),
        ],
        child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    FocusNode focusFor(Finder keyed) {
      final root = tester.widget(keyed);
      if (root is TvTextInput) return root.focusNode!;
      if (root is TvFocusable) return root.focusNode!;
      final nested = find.descendant(
        of: keyed,
        matching: find.byType(TvFocusable),
      );
      expect(nested, findsOneWidget);
      return tester.widget<TvFocusable>(nested).focusNode!;
    }

    final search = find.byKey(const ValueKey('settings-search-field'));
    final toggleAll = find.byKey(
      const ValueKey('settings-toggle-all-sections'),
    );
    final profile = find.byKey(const ValueKey('top-level-fixed-profile'));
    final notification = find.byKey(
      const ValueKey('top-level-fixed-notification'),
    );
    final appearance = find.byKey(const ValueKey('settings-area-appearance'));
    final themeHeader = find.byKey(
      const ValueKey('settings-section-toggle-theme-display'),
    );
    final displayHeader = find.byKey(
      const ValueKey('settings-section-toggle-input-feedback'),
    );
    final firstThemeRow = find.byKey(const ValueKey('open-theme-studio'));

    final searchFocus = focusFor(search);
    final toggleAllFocus = focusFor(toggleAll);
    final profileFocus = focusFor(profile);
    final notificationFocus = focusFor(notification);
    final appearanceFocus = focusFor(appearance);
    final themeHeaderFocus = focusFor(themeHeader);
    final displayHeaderFocus = focusFor(displayHeader);
    final firstThemeRowFocus = focusFor(firstThemeRow);
    final settingsRailDetector = find.descendant(
      of: find.byKey(const ValueKey('main-nav-settings')),
      matching: find.byType(FocusableActionDetector),
    );
    final settingsRailFocus = tester
        .widget<FocusableActionDetector>(settingsRailDetector)
        .focusNode!;

    settingsRailFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(appearanceFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(settingsRailFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(appearanceFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'accounts.search');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.sections.toggle-all',
    );
    expect(toggleAllFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(searchFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(appearanceFocus.hasFocus, isTrue);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'accounts.search');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(notificationFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(profileFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(notificationFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(toggleAllFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(appearanceFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(themeHeaderFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(firstThemeRowFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(themeHeaderFocus.hasFocus, isTrue);

    final settingsList = tester.widget<ListView>(
      find.byKey(const ValueKey('settings-content-list')),
    );
    settingsList.controller!.jumpTo(240);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('settings-search-field')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(appearanceFocus.hasFocus, isTrue);
    expect(settingsList.controller!.offset, 0);
    expect(find.byKey(const ValueKey('settings-search-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-toggle-all-sections')),
      findsOneWidget,
    );

    // Expanded section headers are part of the same linear TV list. UP
    // from Input & feedback must return to Language & titles' final row rather
    // than skipping over it to the previous section header.
    displayHeaderFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.show-title-style',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(displayHeaderFocus.hasFocus, isTrue);

    toggleAllFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Expand all'), findsOneWidget);
    themeHeaderFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.language-titles',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(displayHeaderFocus.hasFocus, isTrue);

    themeHeaderFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-theme-display')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(firstThemeRowFocus.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'TV Settings search opens the matching area and focuses its setting',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'input_use_built_in_keyboard': 'false',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _SettingsProfileController(),
            ),
          ],
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      final search = find.byKey(const ValueKey('settings-search-field'));
      final toggleAll = find.byKey(
        const ValueKey('settings-toggle-all-sections'),
      );
      final profile = find.byKey(const ValueKey('top-level-fixed-profile'));
      expect(search, findsOneWidget);
      expect(toggleAll, findsOneWidget);
      expect(profile, findsOneWidget);

      final searchRect = tester.getRect(search);
      expect(searchRect.width, greaterThan(searchRect.height * 3));
      expect(tester.getRect(toggleAll).left, greaterThan(searchRect.right));
      expect(
        tester.getRect(profile).left,
        greaterThan(tester.getRect(toggleAll).right),
      );

      final editable = find.descendant(
        of: search,
        matching: find.byType(EditableText),
      );
      expect(editable, findsOneWidget);
      await tester.tap(editable);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(editable, 'Watch Party');
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('settings-search-result-navigation-watch-party'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          const ValueKey(
            'settings-search-result-libraries-features-watch-party',
          ),
        ),
        findsOneWidget,
      );

      await tester.enterText(editable, 'Diagnostics');
      await tester.pumpAndSettle();

      final result = find.byKey(
        const ValueKey(
          'settings-search-result-privacy-diagnostics-diagnostics',
        ),
      );
      final visibleResultKeys = find
          .byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'settings-search-result-',
                ),
          )
          .evaluate()
          .map((element) => element.widget.key)
          .toList();
      expect(
        result,
        findsOneWidget,
        reason: 'Visible results: $visibleResultKeys',
      );
      await tester.tap(result);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('settings-card-system-privacy-diagnostics')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('settings-section-content-privacy-diagnostics'),
        ),
        findsOneWidget,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.system.diagnostics',
      );

      await tester.tap(editable);
      await tester.pumpAndSettle();
      await tester.enterText(editable, 'Preferred CC');
      await tester.pumpAndSettle();
      final captionResult = find.byKey(
        const ValueKey('settings-search-result-closed-captions-preferred-cc'),
      );
      expect(captionResult, findsOneWidget);
      await tester.tap(captionResult);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-section-content-closed-captions')),
        findsOneWidget,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.captions.preference',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV Settings search sizes results to the field and targets Home shelves',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'input_use_built_in_keyboard': 'false',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _SettingsProfileController(),
            ),
          ],
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      final search = find.byKey(const ValueKey('settings-search-field'));
      final editable = find.descendant(
        of: search,
        matching: find.byType(EditableText),
      );
      await tester.tap(editable);
      await tester.pumpAndSettle();
      await tester.enterText(editable, 'Home shelves');
      await tester.pumpAndSettle();

      final result = find.byKey(
        const ValueKey('settings-search-result-theme-display-home-shelves'),
      );
      expect(result, findsOneWidget);
      final dropdown = find.ancestor(
        of: result,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ConstrainedBox &&
              widget.constraints.maxHeight >= 120 &&
              widget.constraints.maxHeight <= 330,
        ),
      );
      expect(dropdown, findsOneWidget);
      expect(
        (tester.getRect(dropdown).width - tester.getRect(search).width).abs(),
        lessThanOrEqualTo(1),
      );

      final resultFocusable = find.descendant(
        of: result,
        matching: find.byType(TvFocusable),
      );
      expect(resultFocusable, findsOneWidget);
      tester.widget<TvFocusable>(resultFocusable).focusNode!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      expect(result, findsNothing);
      expect(tester.widget<TvTextInput>(search).controller.text, isEmpty);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );

      await tester.tap(editable);
      await tester.pumpAndSettle();
      await tester.enterText(editable, 'Home shelves');
      await tester.pumpAndSettle();
      final refreshedResult = find.byKey(
        const ValueKey('settings-search-result-theme-display-home-shelves'),
      );
      expect(refreshedResult, findsOneWidget);
      await tester.tap(refreshedResult);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('open-display-studio')), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.customization.home-content.featured',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV Settings profile Down closes search results before entering tabs',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'input_use_built_in_keyboard': 'false',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _SettingsProfileController(),
            ),
          ],
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      final search = find.byKey(const ValueKey('settings-search-field'));
      final editable = find.descendant(
        of: search,
        matching: find.byType(EditableText),
      );
      await tester.tap(editable);
      await tester.pumpAndSettle();
      await tester.enterText(editable, 'Diagnostics');
      await tester.pumpAndSettle();

      final result = find.byKey(
        const ValueKey(
          'settings-search-result-privacy-diagnostics-diagnostics',
        ),
      );
      expect(result, findsOneWidget);

      final profile = find.byKey(const ValueKey('top-level-fixed-profile'));
      final profileFocusable = find.descendant(
        of: profile,
        matching: find.byType(TvFocusable),
      );
      tester.widget<TvFocusable>(profileFocusable).focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      expect(result, findsNothing);
      expect(tester.widget<TvTextInput>(search).controller.text, isEmpty);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('TV Settings sections collapse alone or all together', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [isTelevisionProvider.overrideWithValue(true)],
        child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    const sectionSlugs = ['theme-display', 'language-titles', 'input-feedback'];
    for (final slug in sectionSlugs) {
      expect(
        find.byKey(ValueKey('settings-section-toggle-$slug')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('settings-section-content-$slug')),
        findsOneWidget,
      );
    }

    final toggleAll = find.byKey(
      const ValueKey('settings-toggle-all-sections'),
    );
    expect(
      find.descendant(of: toggleAll, matching: find.text('Collapse all')),
      findsOneWidget,
    );
    await tester.tap(toggleAll);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: toggleAll, matching: find.text('Expand all')),
      findsOneWidget,
    );
    for (final slug in sectionSlugs) {
      expect(
        find.byKey(ValueKey('settings-section-content-$slug')),
        findsNothing,
      );
    }
    expect(find.text('Theme & display'), findsOneWidget);
    expect(find.text('Home screen'), findsNothing);
    expect(find.byKey(const ValueKey('open-display-studio')), findsNothing);
    expect(find.text('Navigation'), findsNothing);

    final themeToggle = find.byKey(
      const ValueKey('settings-section-toggle-theme-display'),
    );
    await tester.tap(themeToggle);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-theme-display')),
      findsOneWidget,
    );
    expect(find.text('Title language'), findsNothing);
    final languageToggle = find.byKey(
      const ValueKey('settings-section-toggle-language-titles'),
    );
    await tester.tap(languageToggle);
    await tester.pumpAndSettle();
    expect(find.text('Title language'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('appearance-home-screen-card')),
      findsNothing,
    );

    await tester.tap(toggleAll);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: toggleAll, matching: find.text('Collapse all')),
      findsOneWidget,
    );
    for (final slug in sectionSlugs) {
      expect(
        find.byKey(ValueKey('settings-section-content-$slug')),
        findsOneWidget,
      );
    }

    await tester.tap(themeToggle);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-theme-display')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('open-display-studio')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-area-playback')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-closed-captions')),
      findsOneWidget,
      reason: 'Collapsing Appearance must not collapse another Settings tab.',
    );
    expect(
      find.byKey(const ValueKey('settings-section-content-player-controls')),
      findsOneWidget,
    );

    await tester.tap(toggleAll);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-closed-captions')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('settings-section-content-player-controls')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('settings-area-appearance')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-content-theme-display')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('settings-appearance-home-shelves')),
      findsNothing,
      reason: 'The removed Home Shelves card must not reappear on tab changes.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone Settings keep the existing direct layout', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [isTelevisionProvider.overrideWithValue(false)],
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-search-field')), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-toggle-all-sections')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('settings-section-toggle-theme-display')),
      findsNothing,
    );
    expect(find.text('Theme Studio'), findsOneWidget);
    expect(find.text('Title language'), findsOneWidget);
    expect(find.text('Show title style'), findsOneWidget);
    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-preferred-audio-language')),
      findsOneWidget,
    );
    expect(find.text('Preferred audio language'), findsOneWidget);
    expect(find.byKey(const ValueKey('open-caption-studio')), findsOneWidget);
    expect(find.text('Caption Studio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preferred subtitle language updates and restores', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget buildSettings() => ProviderScope(
      overrides: [isTelevisionProvider.overrideWithValue(false)],
      child: const MaterialApp(home: AccountsScreen()),
    );

    await tester.pumpWidget(buildSettings());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.byType(AccountsScreen))).push(
      MaterialPageRoute<void>(builder: (_) => const CaptionStudioScreen()),
    );
    await tester.pumpAndSettle();
    final languageRow = find.byKey(
      const ValueKey('caption-studio-language-eng'),
    );
    await tester.tap(languageRow);
    await tester.pumpAndSettle();
    final spanish = find.text('Spanish');
    await tester.ensureVisible(spanish);
    await tester.pumpAndSettle();
    await tester.tap(spanish);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-apply')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-apply')));
    await tester.pumpAndSettle();

    var container = ProviderScope.containerOf(
      tester.element(find.byType(CaptionStudioScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).preferredCaptionLanguage,
      'spa',
    );
    expect(
      container.read(settingsPreferencesProvider).preferredCaptionMode,
      PreferredCaptionMode.automatic,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-language-spa')),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('caption-studio-language-spa')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(buildSettings());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(AccountsScreen))).push(
      MaterialPageRoute<void>(builder: (_) => const CaptionStudioScreen()),
    );
    await tester.pumpAndSettle();

    container = ProviderScope.containerOf(
      tester.element(find.byType(CaptionStudioScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).preferredCaptionLanguage,
      'spa',
    );
    expect(
      find.byKey(const ValueKey('caption-studio-language-spa')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Preferred CC selector updates and restores the saved setting', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget buildSettings() => ProviderScope(
      overrides: [isTelevisionProvider.overrideWithValue(false)],
      child: const MaterialApp(home: AccountsScreen()),
    );

    await tester.pumpWidget(buildSettings());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.byType(AccountsScreen))).push(
      MaterialPageRoute<void>(builder: (_) => const CaptionStudioScreen()),
    );
    await tester.pumpAndSettle();
    final enabled = find.byKey(const ValueKey('caption-studio-default-mode'));
    await tester.tap(enabled);
    await tester.pumpAndSettle();
    await tester.tap(find.text('On').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('caption-studio-apply')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('caption-studio-apply')));
    await tester.pumpAndSettle();

    var container = ProviderScope.containerOf(
      tester.element(find.byType(CaptionStudioScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).preferredCaptionMode,
      PreferredCaptionMode.enabled,
    );
    await tester.scrollUntilVisible(
      enabled,
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<PreferredCaptionMode>>(enabled)
          .initialValue,
      PreferredCaptionMode.enabled,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(buildSettings());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(AccountsScreen))).push(
      MaterialPageRoute<void>(builder: (_) => const CaptionStudioScreen()),
    );
    await tester.pumpAndSettle();

    container = ProviderScope.containerOf(
      tester.element(find.byType(CaptionStudioScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).preferredCaptionMode,
      PreferredCaptionMode.enabled,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<PreferredCaptionMode>>(
            find.byKey(const ValueKey('caption-studio-default-mode')),
          )
          .initialValue,
      PreferredCaptionMode.enabled,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings option rows exit Left through the active Settings rail item',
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
            home: const TvShortcuts(child: AccountsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'top-level.active-navigation',
      );
      final settingsAction = find.byKey(const ValueKey('main-nav-settings'));
      expect(settingsAction, findsOneWidget);
      final settingsFocusable = find.descendant(
        of: settingsAction,
        matching: find.byType(FocusableActionDetector),
      );
      expect(settingsFocusable, findsOneWidget);
      expect(
        tester
            .widget<FocusableActionDetector>(settingsFocusable)
            .focusNode
            ?.hasFocus,
        isTrue,
      );

      // Settings is already the active destination.  Activating its rail
      // item must restore this screen's content focus, not push a duplicate
      // AccountsScreen route with a second, competing focus graph.
      await tester.tap(settingsAction);
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );

      // Once the list is scrolled, the fixed search header is intentionally
      // removed. Re-activating Settings keeps the active area selected.
      final settingsList = tester.widget<ListView>(
        find.byKey(const ValueKey('settings-content-list')),
      );
      settingsList.controller!.jumpTo(240);
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('top-level-fixed-profile')),
        findsNothing,
      );
      await tester.tap(settingsAction);
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
      expect(settingsList.controller!.offset, 0);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.appearance',
      );
      expect(
        find.byKey(const ValueKey('settings-search-field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('settings-toggle-all-sections')),
        findsOneWidget,
      );
      // UP from the selected area focuses Search after the active Settings
      // action has restored the list and its fixed tools.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(settingsList.controller!.offset, 0);
      expect(
        find.byKey(const ValueKey('settings-search-field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('settings-toggle-all-sections')),
        findsOneWidget,
      );
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'accounts.search');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Auto Pick controls are opt-in, conditional, and D-pad ordered', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(
      const ValueKey('settings-auto-pick-source-enabled'),
      skipOffstage: false,
    );
    expect(toggle, findsOneWidget);
    expect(
      container.read(settingsPreferencesProvider).autoPickSourceEnabled,
      isFalse,
    );
    expect(
      find.byKey(const ValueKey('settings-auto-pick-source-priority')),
      findsNothing,
    );

    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(
      container.read(settingsPreferencesProvider).autoPickSourceEnabled,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('settings-auto-pick-source-priority')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-auto-pick-quality-priority')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-auto-pick-audio')),
      findsOneWidget,
    );
    expect(find.text('Local library'), findsOneWidget);

    final toggleFocusable = tester.widget<TvFocusable>(
      find.descendant(of: toggle, matching: find.byType(TvFocusable)),
    );
    toggleFocusable.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.auto-pick-source',
    );
    expect(
      find.byKey(const ValueKey('inline-section-toggle-source-priority')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('inline-section-toggle-quality-priority')),
      findsOneWidget,
    );

    for (final expected in [
      'accounts.streaming.auto-pick-source.debrid',
      'accounts.streaming.auto-pick-source.web',
      'accounts.streaming.auto-pick-source.yourMedia',
      'accounts.streaming.auto-pick-quality',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    for (final expected in [
      'accounts.streaming.auto-pick-quality.p2160',
      'accounts.streaming.auto-pick-quality.p1080',
      'accounts.streaming.auto-pick-quality.p720',
      'accounts.streaming.auto-pick-quality.p480',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    final qualityHeader = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('inline-section-toggle-quality-priority')),
    );
    qualityHeader.focusNode!.requestFocus();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.auto-pick-quality',
    );
    expect(
      find.byKey(const ValueKey('auto-pick-priority-p2160')),
      findsNothing,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.auto-pick-audio',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.libraries-features',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.local-media',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.watch-together',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.local-media',
    );

    await tester.tap(
      find.byKey(
        const ValueKey('auto-pick-priority-earlier-AutoPickSourcePriority.web'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(settingsPreferencesProvider).autoPickSourcePriority.first,
      AutoPickSourcePriority.web,
    );

    final promoteYourMedia = find.byKey(
      const ValueKey(
        'auto-pick-priority-earlier-AutoPickSourcePriority.yourMedia',
      ),
    );
    await tester.tap(promoteYourMedia);
    await tester.pumpAndSettle();
    await tester.tap(promoteYourMedia);
    await tester.pumpAndSettle();
    expect(
      container.read(settingsPreferencesProvider).autoPickSourcePriority.first,
      AutoPickSourcePriority.yourMedia,
    );
    expect(
      container.read(settingsPreferencesProvider).autoPickSourceType,
      AutoPickSourceType.any,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('source controls move Down through the single-list card', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();

    for (final transition in const [
      ('accounts.streaming.debrid', 'accounts.streaming.web'),
      ('accounts.streaming.web', 'accounts.streaming.direct-torrent'),
      ('accounts.streaming.direct-torrent', 'accounts.streaming.marketplace'),
      ('accounts.streaming.marketplace', 'accounts.streaming.debrid-sort'),
    ]) {
      final debugLabel = transition.$1;
      final focusableFinder = find.byWidgetPredicate(
        (widget) =>
            widget is TvFocusable && widget.focusNode?.debugLabel == debugLabel,
        skipOffstage: false,
      );
      expect(focusableFinder, findsOneWidget);
      await tester.ensureVisible(focusableFinder);
      await tester.pumpAndSettle();
      final focusable = tester.widget<TvFocusable>(focusableFinder);
      focusable.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        transition.$2,
        reason: '$debugLabel should move to the next visible source control.',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'offline downloads master switch hides manager and navigation customization',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-area-downloads')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('main-nav-settings')),
        findsOneWidget,
        reason: 'Settings must keep the persistent TV navigation rail visible.',
      );
      await tester.tap(find.text('Services'));
      await tester.pumpAndSettle();

      final toggle = find.byKey(
        const ValueKey('settings-offline-downloads-toggle'),
        skipOffstage: false,
      );
      expect(toggle, findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('settings-download-manager-button'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(
        container.read(settingsPreferencesProvider).offlineDownloadsEnabled,
        isFalse,
      );
      expect(
        container
            .read(settingsPreferencesProvider)
            .isTopNavigationDestinationVisible(
              TopNavigationDestination.downloads,
            ),
        isFalse,
      );
      expect(
        find.byKey(
          const ValueKey('settings-download-manager-button'),
          skipOffstage: false,
        ),
        findsNothing,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.streaming.offline-downloads',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.settings-section.streaming-privacy',
        reason:
            'The last Libraries & features row must continue to the final section header.',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.settings-section.streaming-privacy',
        reason: 'Down must stop on the final Services section header.',
      );

      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(AccountsScreen))).push(
        MaterialPageRoute<void>(builder: (_) => const DisplayStudioScreen()),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('display-studio-menu-downloads')),
        findsNothing,
      );
      expect(
        container.read(settingsPreferencesProvider).showDownloads,
        isTrue,
        reason: 'the navigation preference must survive the feature opt-out',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final layout in <(String, Size)>[
    ('TV', const Size(1280, 720)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets(
      'Media, Watch Party and Manga settings stay available outside Developer Mode on ${layout.$1}',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.physicalSize = layout.$2;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: AccountsScreen())),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AccountsScreen)),
        );
        await tester.tap(find.text('Services'));
        await tester.pumpAndSettle();
        for (
          var scroll = 0;
          scroll < 16 &&
              find
                  .byKey(const ValueKey('settings-watch-party-toggle'))
                  .evaluate()
                  .isEmpty;
          scroll++
        ) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -450));
          await tester.pumpAndSettle();
        }

        expect(find.text('Local, Jellyfin & Plex sources'), findsOneWidget);
        expect(find.text('Manage sources'), findsWidgets);
        expect(
          find.byKey(const ValueKey('settings-card-services-features')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('settings-card-services-features')),
            matching: find.text('Watch Party'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-watch-party-toggle')),
          findsOneWidget,
        );
        expect(find.text('Manga reader'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-manga-reader-toggle')),
          findsOneWidget,
          reason:
              'The core Manga preference is available without Developer Mode.',
        );
        expect(
          container.read(settingsPreferencesProvider).mangaReaderEnabled,
          isTrue,
          reason: 'Manga is enabled by default.',
        );
        expect(
          container.read(appUpdateControllerProvider).developerMode,
          isFalse,
        );
        expect(container.read(mangaFeatureAvailableProvider), isTrue);
        expect(
          find.text(
            'Available in navigation with your library, sources, downloads, and reader settings.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Turn on Experimental options in System'),
          findsNothing,
        );
        final mangaToggle = find.byKey(
          const ValueKey('settings-manga-reader-toggle'),
        );
        await tester.ensureVisible(mangaToggle);
        await tester.pumpAndSettle();
        await tester.tap(mangaToggle);
        await tester.pumpAndSettle();
        expect(
          container.read(settingsPreferencesProvider).mangaReaderEnabled,
          isFalse,
        );
        expect(container.read(mangaFeatureAvailableProvider), isFalse);
        await tester.tap(mangaToggle);
        await tester.pumpAndSettle();
        expect(
          container.read(settingsPreferencesProvider).mangaReaderEnabled,
          isTrue,
        );
        expect(container.read(mangaFeatureAvailableProvider), isTrue);
        expect(
          find.byKey(const ValueKey('settings-offline-downloads-toggle')),
          findsOneWidget,
          reason: 'Offline download controls belong in Services.',
        );
        expect(
          find.byKey(const ValueKey('settings-area-downloads')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Home shelves open in their own customization menu', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Home shelves'), findsNothing);
    expect(find.text('Continue watching'), findsNothing);
    await openHomeShelves(tester);
    expect(find.text('Continue watching'), findsNWidgets(2));
    expect(find.text('Watch history'), findsOneWidget);
    expect(find.text('Latest releases'), findsOneWidget);
    expect(find.text('Trending now'), findsOneWidget);
    expect(find.text('Plan to watch'), findsOneWidget);
    expect(find.text('Airing soon'), findsOneWidget);
    expect(find.text('Recently completed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings uses the saved Theme Studio palette', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final palette = AppThemePalette.fromSeeds(
      background: const Color(0xFF102030),
      surface: const Color(0xFF203040),
      accent: const Color(0xFF00CC88),
      primaryText: const Color(0xFFF0FAFF),
      mutedText: const Color(0xFFA0B8C8),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkFor(palette),
          home: const AccountsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      palette.background,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedContainer &&
            widget.decoration is BoxDecoration &&
            ((widget.decoration! as BoxDecoration).border as Border?)
                    ?.bottom
                    .color ==
                palette.accentBright,
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color == palette.surface,
      ),
      findsWidgets,
    );
    expect(find.text('Display Studio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home shelf rows toggle visibility and reorder in place', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await openHomeShelves(tester);

    final trackingShelf = find.byKey(
      const ValueKey('display-studio-shelf-tracking'),
    );
    await tester.ensureVisible(trackingShelf);
    tester
        .widget<Switch>(
          find.descendant(of: trackingShelf, matching: find.byType(Switch)),
        )
        .onChanged!(false);
    await tester.pumpAndSettle();
    expect(
      container.read(homeShelfPreferencesProvider),
      contains(HomeShelf.tracking),
    );
    expect(
      tester
          .widget<Switch>(
            find.descendant(of: trackingShelf, matching: find.byType(Switch)),
          )
          .value,
      isFalse,
    );

    tester
        .widgetList<IconButton>(
          find.descendant(
            of: find.byKey(const ValueKey('display-studio-shelf-history')),
            matching: find.byType(IconButton),
          ),
        )
        .first
        .onPressed!();
    await tester.pumpAndSettle();
    expect(container.read(homeShelfOrderProvider).first, HomeShelf.tracking);
    await tester.tap(find.byKey(const ValueKey('display-studio-apply')));
    await tester.pumpAndSettle();
    expect(
      container.read(homeShelfOrderProvider).take(3),
      orderedEquals([
        HomeShelf.tracking,
        HomeShelf.history,
        HomeShelf.trackerWatching,
      ]),
    );
    expect(
      container.read(homeShelfPreferencesProvider),
      isNot(contains(HomeShelf.tracking)),
    );
    expect(tester.takeException(), isNull);
  });

  Future<void> selectSettingsArea(WidgetTester tester, String area) async {
    final tab = find.byKey(ValueKey('settings-area-$area'));
    for (var attempt = 0; attempt < 4 && tab.evaluate().isEmpty; attempt++) {
      final tabs = find.ancestor(
        of: find.byKey(const ValueKey('settings-area-appearance')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ListView && widget.scrollDirection == Axis.horizontal,
        ),
      );
      await tester.drag(tabs, const Offset(-260, 0));
      await tester.pumpAndSettle();
    }
    final focusable = tester.widget<TvFocusable>(tab);
    focusable.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  testWidgets('Appearance dashboard starts expanded and is D-pad ordered', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Expand all'), findsNothing);
    expect(find.text('Collapse all'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-toggle-all-sections')),
      findsOneWidget,
    );
    for (final label in const [
      'Theme Studio',
      'App language',
      'Title language',
      'Show title style',
      'Display Studio',
      'Reset appearance and navigation',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.area.appearance',
    );
    for (final expected in const [
      'accounts.settings-section.theme-display',
      'accounts.customization.first',
      'accounts.customization.home-content.featured',
      'accounts.customization.reset',
      'accounts.settings-section.language-titles',
      'accounts.app-language',
      'accounts.title-language',
      'accounts.show-title-style',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.input-feedback',
      reason: 'The consolidated Appearance list proceeds to Input & feedback.',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'top-level.active-navigation',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV settings no longer mount duplicate display rows', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('appearance-display-options-card')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('appearance-navigation-card')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('open-display-studio')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Appearance keeps direct dashboard and advanced controls', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    for (final key in const [
      ValueKey('appearance-theme-display-card'),
      ValueKey('appearance-input-feedback-card'),
    ]) {
      expect(find.byKey(key), findsOneWidget);
    }
    expect(find.text('Theme Studio'), findsOneWidget);
    expect(find.byKey(const ValueKey('open-theme-studio')), findsOneWidget);
    expect(find.textContaining('Classic Layout'), findsNothing);
    expect(find.text('Title language'), findsOneWidget);
    expect(find.text('Show title style'), findsOneWidget);
    expect(find.text('Display options'), findsNothing);
    expect(find.text('Input & feedback'), findsOneWidget);
    expect(find.text('Home shelves'), findsNothing);
    expect(find.text('Default landing page'), findsNothing);
    expect(find.text('On-screen keyboard'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Title language')).dy,
      greaterThan(tester.getTopLeft(find.text('Theme Studio')).dy),
    );
    expect(find.text('Expand all'), findsNothing);
    expect(find.text('Collapse all'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Playback starts expanded with polished collapsible cards', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('inline-section-toggle-closed-captions')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('inline-section-toggle-player-controls')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('settings-section-toggle-closed-captions')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-section-toggle-player-controls')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-section-content-closed-captions')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-section-content-player-controls')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('open-caption-studio')), findsOneWidget);
    expect(find.text('Default player'), findsOneWidget);

    final playbackTab = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('settings-area-playback')),
    );
    playbackTab.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.closed-captions',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.captions.preference',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.player-controls',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.captions.preference',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.closed-captions',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.area.playback',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Appearance keeps input controls below the consolidated display entry',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(960, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      final settingsList = find.byWidgetPredicate(
        (widget) =>
            widget is ListView && widget.scrollDirection == Axis.vertical,
      );
      expect(settingsList, findsOneWidget);
      final list = tester.state<ScrollableState>(
        find.descendant(of: settingsList, matching: find.byType(Scrollable)),
      );
      final before = list.position.pixels;
      final keyboard = find.text('On-screen keyboard');
      await tester.ensureVisible(keyboard);
      await tester.pumpAndSettle();
      expect(list.position.pixels, greaterThan(before));
      expect(find.text('Display options'), findsNothing);
      expect(find.text('Input & feedback'), findsOneWidget);
      expect(find.text('Home shelves'), findsNothing);
      expect(find.text('On-screen keyboard'), findsOneWidget);
      expect(find.text('Watch history'), findsNothing);
      expect(find.byKey(const ValueKey('open-display-studio')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Reset appearance continues to Language and exits Left to Settings rail',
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
            home: const TvShortcuts(child: AccountsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final resetButton = find
          .ancestor(
            of: find.text('Reset appearance and navigation'),
            matching: find.byType(TvFocusable),
          )
          .first;
      await tester.ensureVisible(resetButton);
      final resetFocus = tester.widget<TvFocusable>(resetButton).focusNode!;
      resetFocus.requestFocus();
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.customization.reset',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.settings-section.language-titles',
      );

      resetFocus.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'top-level.active-navigation',
      );
      final settingsAction = find.byKey(const ValueKey('main-nav-settings'));
      final settingsFocusable = find.descendant(
        of: settingsAction,
        matching: find.byType(FocusableActionDetector),
      );
      expect(
        tester
            .widget<FocusableActionDetector>(settingsFocusable)
            .focusNode
            ?.hasFocus,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home shelf customization remains reachable on a TV', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await openHomeShelves(tester);

    for (final shelf in HomeShelf.values) {
      expect(
        find.byKey(ValueKey('display-studio-shelf-${shelf.name}')),
        findsOneWidget,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Home shelves'),
      -200,
      scrollable: find
          .descendant(
            of: find.byType(DisplayStudioScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Home shelves'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('display-studio-shelf-tracking')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('display-studio-home-shelves')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('D-pad reaches the bottom AniList save action on a TV canvas', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Optional private-repository token'), findsNothing);
    expect(find.text('Read-only GitHub token'), findsNothing);

    await selectSettingsArea(tester, 'accounts');
    for (final key in [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.anilist.save',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Calendar notification choices are D-pad ordered and focusable', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    await selectSettingsArea(tester, 'accounts');
    for (final key in [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.tracking.sub-notifications',
    );
    expect(
      find.byKey(const ValueKey('settings-sub-episode-notifications')),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    expect(
      container
          .read(settingsPreferencesProvider)
          .subEpisodeNotificationsEnabled,
      isTrue,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.tracking.dub-notifications',
    );
    expect(
      find.byKey(const ValueKey('settings-dub-episode-notifications')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.discord-rich-presence',
      reason:
          'The last notification row must continue to the final section header.',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.discord-rich-presence',
      reason: 'Down stops when the final section has no available action.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Title language moves Down to Show title style', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Title language'), findsOneWidget);
    final languageControl = tester.widget<TvFocusable>(
      find.descendant(
        of: find.byKey(const ValueKey('settings-appearance-title-language')),
        matching: find.byType(TvFocusable),
      ),
    );
    final languageFocus = languageControl.focusNode!;
    languageFocus.requestFocus();
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.title-language',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.show-title-style',
    );
    final titleStyleControl = tester.widget<TvFocusable>(
      find.descendant(
        of: find.byKey(const ValueKey('settings-appearance-show-title-style')),
        matching: find.byType(TvFocusable),
      ),
    );
    expect(titleStyleControl.focusNode?.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.title-language',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Romaji').last);
    await tester.pumpAndSettle();
    expect(find.text('Romaji'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('provider selector only shows the chosen debrid configuration', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Advanced: personal token'), findsNothing);
    expect(find.text('TorBox API token'), findsNothing);

    await selectSettingsArea(tester, 'services');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.debrid-streaming',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('Advanced: personal token'), findsNothing);
    expect(find.text('Connect by QR'), findsOneWidget);
    expect(find.text('Debrid provider'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Advanced: personal token'), findsNothing);
    expect(find.text('TorBox API token'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('D-pad reaches automatic and manual update controls', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    await selectSettingsArea(tester, 'system');
    for (final expected in const [
      'accounts.settings-section.device-support',
      'accounts.system.setup',
      'accounts.system.calibration',
      'accounts.settings-section.app-updates',
      'accounts.updates.automatic',
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, expected);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.check',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.automatic',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.app-updates',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.calibration',
      reason:
          'UP from App updates must select the final row of Device & support.',
    );
    // The new linear graph lands on the final Device & support row above;
    // three DOWN presses return to the update check row (section header,
    // automatic updates, then check for updates).
    for (var index = 0; index < 3; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.check',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.channel',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.experimental-options',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.experimental-features',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.community',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord-qr',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.donation-qr',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.donate',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.storage-reset',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.backup-transfer',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.clear-cache',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.reset-app',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.about-legal',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.privacy',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.legal',
    );
    expect(find.text('Third-party notices'), findsOneWidget);
    expect(
      find.textContaining('AI-assisted development tools'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Down at the final Diagnostics row keeps TV focus visible', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await selectSettingsArea(tester, 'system');
    final diagnostics = find.byWidgetPredicate(
      (widget) =>
          widget is TvFocusable &&
          widget.focusNode?.debugLabel == 'accounts.system.diagnostics',
    );
    await tester.scrollUntilVisible(
      diagnostics,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    tester.widget<TvFocusable>(diagnostics).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.diagnostics',
    );
  });

  testWidgets(
    'visible Experimental options toggle persists the existing mode',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, (call) async {
            if (call.method == 'getAppVersion') {
              return <String, Object?>{
                'versionName': '1.0.0',
                'versionCode': 10000,
              };
            }
            return null;
          });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: AccountsScreen())),
      );
      await tester.pumpAndSettle();

      await selectSettingsArea(tester, 'system');
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'accounts.area.system',
      );
      for (var index = 0; index < 10; index++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AccountsScreen)),
      );
      expect(
        container.read(appUpdateControllerProvider).developerMode,
        isFalse,
        reason: 'Repeated System activations no longer unlock hidden features.',
      );
      final experimentalToggle = find.byKey(
        const ValueKey('settings-experimental-features-toggle'),
      );
      final experimentalFocusable = find.descendant(
        of: experimentalToggle,
        matching: find.byType(TvFocusable),
      );
      tester
          .widget<TvFocusable>(experimentalFocusable)
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final storage = const FlutterSecureStorage();
        for (var attempt = 0; attempt < 50; attempt++) {
          if (await storage.read(key: developerModeStorageKey) == 'true') {
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
      });
      await tester.pumpAndSettle();

      expect(container.read(appUpdateControllerProvider).developerMode, isTrue);
      expect(find.text('Experimental update tools'), findsOneWidget);
      expect(find.text('Update channel'), findsOneWidget);
      expect(find.text('Public'), findsOneWidget);
      expect(find.text('Load release history'), findsOneWidget);
      expect(
        find.textContaining(
          'Android only installs the same or a higher build code',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Older Android builds require a backup and reinstall.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('install an older or newer signed build'),
        findsNothing,
      );
      expect(find.textContaining('Beta key'), findsNothing);
      expect(find.textContaining('Installed version:'), findsOneWidget);
      expect(find.textContaining('Build:'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(key: developerModeStorageKey),
        'true',
      );

      tester
          .widget<TvFocusable>(experimentalFocusable)
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final storage = const FlutterSecureStorage();
        for (var attempt = 0; attempt < 50; attempt++) {
          if (await storage.read(key: developerModeStorageKey) == null) return;
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
      });
      await tester.pumpAndSettle();

      expect(
        container.read(appUpdateControllerProvider).developerMode,
        isFalse,
      );
      expect(find.text('Experimental update tools'), findsNothing);
      expect(find.text('Update channel'), findsNWidgets(2));
      expect(
        await const FlutterSecureStorage().read(key: developerModeStorageKey),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('legacy Beta key is removed and key controls stay hidden', (
    tester,
  ) async {
    const betaKey = 'beta_test_access_key_0123456789abcdef';
    FlutterSecureStorage.setMockInitialValues({
      developerModeStorageKey: 'true',
      'beta_update_access_key': betaKey,
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, (call) async {
          if (call.method == 'getAppVersion') {
            return <String, Object?>{
              'versionName': '1.0.0',
              'versionCode': 410001,
            };
          }
          return null;
        });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await selectSettingsArea(tester, 'system');

    expect(find.text('Load release history'), findsOneWidget);
    expect(find.textContaining('Beta key'), findsNothing);
    expect(find.text(betaKey), findsNothing);
    expect(find.textContaining(betaKey), findsNothing);
    expect(
      await const FlutterSecureStorage().read(key: 'beta_update_access_key'),
      isNull,
    );
    for (var index = 0; index < 7; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.channel',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.release-history',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('System settings expose a remote-selectable Discord invite QR', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await selectSettingsArea(tester, 'system');

    expect(find.byType(QrImageView, skipOffstage: false), findsNWidgets(2));
    expect(
      find.text('https://discord.gg/juC6k7d4WY', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('https://ko-fi.com/lindowsosx', skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('Discord Rich Presence', skipOffstage: false),
      findsNothing,
    );
    expect(
      find.text('Double-click or press OK twice to copy', skipOffstage: false),
      findsNothing,
    );
    final discordTitle = find.text(
      'Join the TetoTV Discord',
      skipOffstage: false,
    );
    final donationTitle = find.text('Support TetoTV', skipOffstage: false);
    final discordRect = tester.getRect(discordTitle);
    final donationRect = tester.getRect(donationTitle);
    expect(donationRect.top, greaterThan(discordRect.bottom));
    final qrCodes = find.byType(QrImageView, skipOffstage: false);
    final discordQrRect = tester.getRect(qrCodes.at(0));
    final donationQrRect = tester.getRect(qrCodes.at(1));
    expect(discordRect.left, greaterThan(discordQrRect.right));
    expect(donationRect.left, greaterThan(donationQrRect.right));
    expect(donationQrRect.top, greaterThan(discordQrRect.bottom));

    for (var index = 0; index < 11; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord-qr',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.donation-qr',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.donate',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Accounts expose Discord Rich Presence actions', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'discord_rich_presence_access_token': 'test-access',
      'discord_rich_presence_refresh_token': 'test-refresh',
      'discord_rich_presence_token_type': '1',
      'discord_rich_presence_expires_at': DateTime.now()
          .add(const Duration(days: 7))
          .millisecondsSinceEpoch
          .toString(),
      'discord_rich_presence_scopes': 'openid sdk.social_layer_presence',
      'discord_rich_presence_enabled': 'true',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isTelevisionProvider.overrideWithValue(true),
          discordPresencePlatformProvider.overrideWithValue(
            const _SettingsDiscordFocusPlatform(),
          ),
        ],
        child: const MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();

    final discordActions = find.byKey(
      const ValueKey('discord-presence-actions'),
      skipOffstage: false,
    );
    expect(discordActions, findsOneWidget);

    await tester.ensureVisible(discordActions);
    await tester.pumpAndSettle();
    expect(tester.getSize(discordActions).width, greaterThan(0));

    final primaryAction = find.byWidgetPredicate(
      (widget) =>
          widget is TvFocusable &&
          widget.focusNode?.debugLabel == 'accounts.system.discord-presence',
    );
    final unlinkAction = find.byWidgetPredicate(
      (widget) =>
          widget is TvFocusable &&
          widget.focusNode?.debugLabel == 'accounts.system.discord-unlink',
    );
    expect(primaryAction, findsOneWidget);
    expect(unlinkAction, findsOneWidget);
    await tester.ensureVisible(primaryAction);
    tester.widget<TvFocusable>(primaryAction).focusNode!.requestFocus();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord-unlink',
      reason: 'TV Discord actions must form one vertical list.',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.system.discord-presence',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone System community and support keep their QR codes', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [isTelevisionProvider.overrideWithValue(false)],
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();

    expect(find.byType(QrImageView, skipOffstage: false), findsNWidgets(2));
    expect(
      find.text(
        'Scan the code with your phone, or select the invite below to copy it.',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Scan with your phone to open the official TetoTV Ko-fi page',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Storage actions fit phones and Clear cache preserves app data', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? method;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, (call) async {
          method = call.method;
          if (call.method == 'clearAppCache') return 1536;
          return null;
        });

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    final clear = find.byKey(
      const ValueKey('storage-clear-cache'),
      skipOffstage: false,
    );
    final reset = find.byKey(
      const ValueKey('storage-reset-app'),
      skipOffstage: false,
    );
    expect(clear, findsOneWidget);
    expect(reset, findsOneWidget);
    expect(
      tester.getTopLeft(reset).dy,
      greaterThan(tester.getTopLeft(clear).dy),
      reason: 'Storage actions stack on a narrow phone without clipping.',
    );

    await tester.scrollUntilVisible(
      clear,
      500,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(method, 'clearAppCache');
    expect(find.text('Cleared 1.5 KB of temporary files.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reset requires two confirmations with safe cancel focus', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var resetCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, (call) async {
          if (call.method == 'resetApplicationData') {
            resetCalls++;
            return true;
          }
          return null;
        });

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    final resetAction = find.byKey(
      const ValueKey('storage-reset-app'),
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(
      resetAction,
      500,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(resetAction);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reset-warning-dialog')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reset-warning-dialog')), findsNothing);
    expect(resetCalls, 0, reason: 'Enter activates the focused safe action.');
    await tester.tap(resetAction);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-warning-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reset-final-dialog')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reset-final-dialog')), findsNothing);
    expect(resetCalls, 0, reason: 'The second dialog also defaults to cancel.');
    await tester.tap(resetAction);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-warning-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-final-confirm')));
    await tester.pumpAndSettle();
    expect(resetCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected debrid traversal only targets visible controls', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      developerModeStorageKey: 'true',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, (call) async {
          if (call.method == 'getAppVersion') {
            return <String, Object?>{
              'versionName': '1.0.1',
              'versionCode': 410002,
            };
          }
          return null;
        });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          realDebridSettingsControllerProvider.overrideWith(
            (_) => _ConnectedRealDebridController(),
          ),
        ],
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await selectSettingsArea(tester, 'services');
    for (final key in [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.debrid.connect',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.sources-stream-order',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.debrid',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.sources-stream-order',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.debrid.connect',
      reason:
          'UP from Sources & stream order must select the final row of the expanded Debrid section.',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.debrid.provider',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.debrid-streaming',
    );

    expect(find.byKey(const ValueKey('settings-area-downloads')), findsNothing);
    Finder localMediaButton() => find.byWidgetPredicate(
      (widget) =>
          widget is TvFocusable &&
          widget.focusNode?.debugLabel == 'accounts.streaming.local-media',
    );
    for (
      var scroll = 0;
      scroll < 20 && localMediaButton().evaluate().isEmpty;
      scroll++
    ) {
      await tester.drag(
        find.byKey(const ValueKey('settings-content-list')),
        const Offset(0, -450),
      );
      await tester.pumpAndSettle();
    }
    expect(localMediaButton(), findsOneWidget);
    tester.widget<TvFocusable>(localMediaButton()).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.watch-together',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.manga-reader',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.offline-downloads',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.manga-reader',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.download-manager',
    );
    expect(
      find.byKey(const ValueKey('settings-download-manager-button')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.settings-section.streaming-privacy',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('organized settings sections fit a narrow mobile screen', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Appearance'), findsWidgets);
    expect(find.text('Playback'), findsOneWidget);
    expect(find.text('Services'), findsOneWidget);
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-area-downloads')), findsNothing);
    expect(find.text('Customize'), findsNothing);
    expect(
      find.byKey(const ValueKey('appearance-theme-display-card')),
      findsOneWidget,
    );
    expect(find.text('10-foot layout'), findsNothing);
    expect(find.text('Denser handheld layout'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    expect(
      container
          .read(settingsPreferencesProvider)
          .anonymousCrashReportingEnabled,
      isTrue,
    );
    final scaffold = find.byType(Scaffold).first;
    expect(tester.getTopLeft(scaffold), Offset.zero);
    expect(tester.getSize(scaffold), const Size(390, 844));
    expect(
      tester.widget<SafeArea>(find.byType(SafeArea).first).minimum,
      const EdgeInsets.symmetric(horizontal: 16),
      reason:
          'Settings controls need a responsive side inset on narrow screens.',
    );
    expect(tester.takeException(), isNull);

    await selectSettingsArea(tester, 'system');
    expect(
      find.text(
        'Manage this device, updates, diagnostics, privacy, storage, and legal information.',
      ),
      findsOneWidget,
    );
    final crashToggle = find.text(
      'Automatic error and crash reports',
      skipOffstage: false,
    );
    expect(crashToggle, findsOneWidget);
    await tester.ensureVisible(crashToggle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(crashToggle);
    await tester.pumpAndSettle();
    expect(
      container
          .read(settingsPreferencesProvider)
          .anonymousCrashReportingEnabled,
      isFalse,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('switching Settings tabs starts the new tab at the top', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [isTelevisionProvider.overrideWithValue(false)],
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final settingsList = find.byKey(const ValueKey('settings-content-list'));
    final scrollable = find.descendant(
      of: settingsList,
      matching: find.byType(Scrollable),
    );
    final scrollState = tester.state<ScrollableState>(scrollable.first);
    expect(scrollState.position.maxScrollExtent, greaterThan(0));
    scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
    await tester.pump();
    expect(scrollState.position.pixels, greaterThan(0));

    await tester.tap(
      find.byKey(const ValueKey('settings-area-services')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(scrollState.position.pixels, 0);
    expect(
      find.byKey(const ValueKey('settings-card-services-debrid')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'navigation bar can be ordered and hidden without losing access',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(AccountsScreen))).push(
        MaterialPageRoute<void>(builder: (_) => const DisplayStudioScreen()),
      );
      await tester.pumpAndSettle();
      Future<void> reveal(String key) async {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey(key)),
          240,
          scrollable: find
              .descendant(
                of: find.byType(DisplayStudioScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      await reveal('display-studio-menu-order');
      await tester.tap(find.byKey(const ValueKey('display-studio-menu-order')));
      await tester.pumpAndSettle();
      await reveal('display-studio-menu-home');
      tester
          .widget<Switch>(
            find.descendant(
              of: find.byKey(const ValueKey('display-studio-menu-home')),
              matching: find.byType(Switch),
            ),
          )
          .onChanged!(false);
      await tester.pump();

      await reveal('display-studio-menu-search');
      tester
          .widgetList<IconButton>(
            find.descendant(
              of: find.byKey(const ValueKey('display-studio-menu-search')),
              matching: find.byType(IconButton),
            ),
          )
          .last
          .onPressed!();
      await tester.pump();

      await reveal('display-studio-menu-settings');
      tester
          .widget<Switch>(
            find.descendant(
              of: find.byKey(const ValueKey('display-studio-menu-settings')),
              matching: find.byType(Switch),
            ),
          )
          .onChanged!(false);
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DisplayStudioScreen)),
      );
      expect(container.read(settingsPreferencesProvider).showSettings, isTrue);
      await reveal('display-studio-apply');
      await tester.tap(find.byKey(const ValueKey('display-studio-apply')));
      await tester.pumpAndSettle();
      expect(container.read(settingsPreferencesProvider).topNavigationOrder, [
        TopNavigationDestination.home,
        TopNavigationDestination.myList,
        TopNavigationDestination.search,
        TopNavigationDestination.discover,
        TopNavigationDestination.calendar,
        TopNavigationDestination.watchTogether,
        TopNavigationDestination.manga,
        TopNavigationDestination.downloads,
        TopNavigationDestination.settings,
      ]);

      expect(container.read(settingsPreferencesProvider).showHome, isFalse);
      expect(container.read(settingsPreferencesProvider).showSettings, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('filler labels setting is TV-focusable and updates globally', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: TvShortcuts(child: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();

    final fillerLabel = find.text('Filler episode labels', skipOffstage: false);
    expect(fillerLabel, findsOneWidget);
    await tester.ensureVisible(fillerLabel);
    await tester.pumpAndSettle();
    expect(
      find.ancestor(of: fillerLabel, matching: find.byType(TvFocusable)),
      findsOneWidget,
    );

    await tester.tap(fillerLabel);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    expect(
      container.read(settingsPreferencesProvider).showFillerIndicators,
      isFalse,
    );
    expect(find.text('Filler episode labels'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('device keyboard stays closed while D-pad reaches Debrid results', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'input_use_built_in_keyboard': 'false',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();

    await selectSettingsArea(tester, 'services');
    for (final key in [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.torbox.token',
    );
    expect(tester.testTextInput.isVisible, isFalse);

    for (var index = 0; index < 7; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.streaming.debrid-sort',
    );
    expect(tester.testTextInput.isVisible, isFalse);

    for (var index = 0; index < 6; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.torbox.save',
      reason:
          'UP from Sources & stream order should enter the final visible Debrid row.',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.torbox.token',
    );
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.takeException(), isNull);
  });
}

class _ConnectedRealDebridController extends RealDebridSettingsController {
  _ConnectedRealDebridController()
    : super(const FlutterSecureStorage(), (_) => throw UnimplementedError()) {
    state = const RealDebridSettingsState(
      hasSavedToken: true,
      account: RealDebridAccount(
        id: 1,
        username: 'connected-user',
        type: 'premium',
      ),
    );
  }

  @override
  Future<void> load() async {}
}

class _SettingsProfileController extends TrackingAccountsController {
  _SettingsProfileController()
    : super(
        _SettingsTrackingRef(),
        TrackingTokenService(const FlutterSecureStorage()),
      ) {
    state = const TrackingAccountsState(
      usernames: {TrackingProvider.anilist: 'Settings viewer'},
      profiles: {
        TrackingProvider.anilist: TrackingAccountProfile(
          provider: TrackingProvider.anilist,
          username: 'Settings viewer',
        ),
      },
    );
  }

  @override
  Future<void> load() async {}
}

class _SettingsTrackingRef extends Fake implements Ref {}

class _ClassicSettingsController extends SettingsPreferencesController {
  _ClassicSettingsController() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(
      interfaceMode: InterfaceMode.phone,
      loaded: true,
    );
  }

  @override
  Future<void> load() async {}
}

class _SettingsDiscordFocusPlatform implements DiscordPresencePlatform {
  const _SettingsDiscordFocusPlatform();

  @override
  Stream<DiscordBridgeEvent> get events => const Stream.empty();

  @override
  Future<Map<Object?, Object?>> sdkInfo() async => const {
    'available': true,
    'status': 'disconnected',
    'version': 'test',
  };

  @override
  Future<DiscordTokenBundle> authenticate() => throw UnimplementedError();

  @override
  Future<void> cancelAuthentication() async {}

  @override
  Future<DiscordTokenBundle> refreshToken(String refreshToken) =>
      throw UnimplementedError();

  @override
  Future<void> connect(DiscordTokenBundle token) async {}

  @override
  Future<bool> revoke(String token) async => true;

  @override
  Future<void> disconnect() async {}
}
