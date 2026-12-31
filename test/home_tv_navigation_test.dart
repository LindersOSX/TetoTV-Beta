import 'dart:ui' as ui;
import 'dart:io';

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/icon_label_alignment.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/features/catalog/application/anime_title_logo_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/discover_screen.dart';
import 'package:anime_tv/features/catalog/presentation/search_screen.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/home/presentation/home_screen.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/presentation/my_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

LatestReleasePage _latestFixture(List<AnimeSummary> titles) {
  final now = DateTime.now();
  return LatestReleasePage(
    items: [
      for (final anime in titles)
        LatestRelease(
          anime: anime,
          releasedAt: now.subtract(const Duration(hours: 1)),
          kind: LatestReleaseKind.episodes,
          episode: 1,
        ),
    ],
    hasNextPage: false,
    asOf: now,
  );
}

void main() {
  for (final size in [
    const Size(360, 740),
    const Size(844, 390),
    const Size(1280, 720),
  ]) {
    testWidgets('release selector and header fit at $size with large text', (
      tester,
    ) async {
      await _pumpFeaturedHomeHero(
        tester,
        viewport: size,
        isTelevision: size.width > 900,
        textScale: 1.5,
        preferences: const SettingsPreferences(
          showHero: false,
          loaded: true,
          interfaceLanguage: AppLanguage.german,
        ),
        hero: const AnimeSummary(
          id: 501,
          title: 'Featured',
          description: '',
          episodes: 12,
          score: 8,
        ),
        seasonal: const [
          AnimeSummary(
            id: 502,
            title: 'Fresh release',
            description: '',
            episodes: 12,
            score: 8,
          ),
        ],
      );
      final mode = find.byKey(const ValueKey('home-latest-mode'));
      await tester.ensureVisible(mode);
      await tester.pumpAndSettle();
      expect(mode, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('home-release-mode-suggestions')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Home release mode remains usable when My lists is disconnected',
    (tester) async {
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(960, 540),
        isTelevision: true,
        preferences: const SettingsPreferences(showHero: false, loaded: true),
        hero: const AnimeSummary(
          id: 501,
          title: 'Featured',
          description: '',
          episodes: 12,
          score: 8,
        ),
        seasonal: const [
          AnimeSummary(
            id: 502,
            title: 'Fresh release',
            description: '',
            episodes: 12,
            score: 8,
          ),
        ],
      );
      await tester.pumpAndSettle();
      final mode = find.byKey(const ValueKey('home-latest-mode'));
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-release-mode-myLists')));
      await tester.pumpAndSettle();
      expect(
        find.text('Link an anime tracker to see releases from your lists.'),
        findsOneWidget,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      expect(container.read(homeReleaseModeProvider), HomeReleaseMode.myLists);
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-release-mode-all')));
      await tester.pumpAndSettle();
      expect(find.text('Fresh release'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.latest-releases.mode',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('home.shelf.'),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.latest-releases.mode',
      );
      expect(tester.takeException(), isNull);
    },
  );
  const capture = bool.fromEnvironment('TETOTV_HOME_CONTROL_VISUAL_QA');
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const qaFont = String.fromEnvironment('TETOTV_HOME_QA_FONT_FILE');
    await (FontLoader('TetoHomeControlsQA')..addFont(
          qaFont.isEmpty
              ? rootBundle.load('assets/fonts/NotoSans-Regular.ttf')
              : File(qaFont).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final size in const [
    Size(960, 540),
    Size(1280, 720),
    Size(1920, 1080),
  ]) {
    testWidgets(
      'Featured aligns with the bell and hero copy moves up at $size',
      (tester) async {
        await _pumpFeaturedHomeHero(
          tester,
          viewport: size,
          isTelevision: true,
          textScale: 1,
          theme: AppTheme.dark.copyWith(
            textTheme: AppTheme.dark.textTheme.apply(
              fontFamily: 'TetoHomeControlsQA',
            ),
          ),
          preferences: const SettingsPreferences(
            interfaceMode: InterfaceMode.television,
            showHero: true,
            loaded: true,
          ),
          hero: const AnimeSummary(
            id: 880,
            title: 'Featured layout',
            description: '',
            episodes: 12,
            score: 8,
            format: 'TV',
            status: 'RELEASING',
            seasonYear: 2026,
          ),
        );
        await tester.pumpAndSettle();

        final hero = tester.getRect(find.byKey(const ValueKey('home-hero')));
        final bell = tester.getRect(
          find.byKey(const ValueKey('home-notification-bell')),
        );
        final featured = tester.getRect(
          find.byKey(const ValueKey('home-hero-featured-label')),
        );
        final title = tester.getRect(
          find.byKey(const ValueKey('hero-title-880')),
        );
        final watch = tester.getRect(
          find.byKey(const ValueKey('home-hero-watch-now')),
        );
        final myList = tester.getRect(
          find.byKey(const ValueKey('home-hero-my-list')),
        );
        expect(featured.center.dy, closeTo(bell.center.dy, .01));
        expect(title.top, hero.top + 56);
        expect(featured.bottom, lessThan(title.top));
        expect(
          watch.bottom,
          closeTo(hero.bottom - (hero.height < 380 ? 18 : 28), .01),
        );
        expect(myList.height, watch.height);
        expect(myList.center.dy, watch.center.dy);
        expect(find.byKey(const ValueKey('home-header-search')), findsNothing);
        expect(tester.takeException(), isNull);
        if (capture) {
          await expectLater(
            find.byType(Scaffold).first,
            matchesGoldenFile(
              '../build/qa/home-header-hero-${size.width.toInt()}.png',
            ),
          );
        }
      },
    );
  }

  for (final size in const [Size(960, 540), Size(1920, 1080)]) {
    for (final scale in const [1.0, 1.5]) {
      for (final builtInKeyboard in const [true, false]) {
        testWidgets(
          'Home hero labels stay centered without header Search at $size, scale=$scale, Teto keyboard=$builtInKeyboard',
          (tester) async {
            await _pumpFeaturedHomeHero(
              tester,
              viewport: size,
              isTelevision: true,
              textScale: scale,
              theme: AppTheme.dark.copyWith(
                textTheme: AppTheme.dark.textTheme.apply(
                  fontFamily: 'TetoHomeControlsQA',
                ),
              ),
              preferences: SettingsPreferences(
                interfaceMode: InterfaceMode.television,
                showHero: true,
                useBuiltInKeyboard: builtInKeyboard,
                loaded: true,
              ),
              hero: const AnimeSummary(
                id: 88,
                title: 'Black Clover Season 2',
                description: '',
                episodes: 12,
                score: 8,
              ),
            );
            await tester.pumpAndSettle();
            for (final control in const [
              (key: 'home-hero-watch-now', label: 'Watch now'),
              (key: 'home-hero-my-list', label: 'My List'),
            ]) {
              final button = find.byKey(ValueKey(control.key));
              final label = find.descendant(
                of: button,
                matching: find.text(control.label),
              );
              final icon = find.descendant(
                of: button,
                matching: find.byType(Icon),
              );
              expect(
                tester.getRect(label).center.dy,
                closeTo(
                  tester.getRect(button).center.dy +
                      iconLabelVerticalOffset(
                        tester.element(label),
                        tester.widget<Text>(label).style!,
                      ),
                  .01,
                ),
              );
              expect(
                tester.getRect(icon).center.dy,
                closeTo(tester.getRect(button).center.dy, .01),
              );
              expect(
                await _visibleInkCenter(tester, label),
                closeTo(await _visibleInkCenter(tester, icon), 1.2),
                reason:
                    'Visible letters must align with the icon, not just '
                    'the paragraph box.',
              );
              expect(tester.widget<Text>(label).style?.height, 1);
              expect(
                tester.widget<Text>(label).style?.leadingDistribution,
                TextLeadingDistribution.even,
              );
            }
            expect(
              find.byKey(const ValueKey('home-header-search')),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
            if (capture && scale == 1) {
              await expectLater(
                find.byType(Scaffold).first,
                matchesGoldenFile(
                  '../build/qa/home-control-optical-${size.width.toInt()}-'
                  '${builtInKeyboard ? 'teto' : 'device'}.png',
                ),
              );
            }
          },
        );
      }
    }
  }

  testWidgets(
    'Spanish hero measures the Title Language result without translating it',
    (tester) async {
      const selectedTitle =
          'The legendary heroine returns to the forgotten kingdom to recover '
          'every lost memory before the stars disappear and a new adventure '
          'begins beyond the final horizon';
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(960, 540),
        isTelevision: true,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          interfaceLanguage: AppLanguage.spanish,
          showTitleStyle: ShowTitleStyle.englishLogo,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 81,
          title: selectedTitle,
          description: '',
          episodes: 12,
          score: 8.8,
        ),
      );
      await tester.pumpAndSettle();
      final titleSlot = find.byKey(const ValueKey('hero-title-81'));
      final text = find.descendant(
        of: titleSlot,
        matching: find.text(selectedTitle),
      );
      expect(text, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.widget<Text>(text).maxLines, isNull);
      final slot = tester.getRect(titleSlot);
      final rendered = tester.getRect(text);
      expect(slot.height, greaterThan(102));
      expect(slot.contains(rendered.topLeft), isTrue);
      expect(
        slot.contains(rendered.bottomRight - const Offset(.1, .1)),
        isTrue,
      );
      expect(
        rendered.bottom,
        lessThanOrEqualTo(tester.getRect(find.text('8.8')).top),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Spanish Home localizes UI copy but preserves media titles', (
    tester,
  ) async {
    await _pumpFeaturedHomeHero(
      tester,
      viewport: const Size(1280, 720),
      isTelevision: true,
      preferences: const SettingsPreferences(
        interfaceMode: InterfaceMode.television,
        interfaceLanguage: AppLanguage.spanish,
        showHero: false,
        showCardSubtitles: true,
        loaded: true,
      ),
      hero: const AnimeSummary(
        id: 81,
        title: 'Hero',
        description: '',
        episodes: 1,
        score: null,
      ),
      seasonal: const [
        AnimeSummary(
          id: 82,
          title: 'Original seasonal title',
          description: '',
          episodes: 4,
          score: null,
        ),
      ],
      recent: [
        PlaybackCheckpoint(
          anilistMediaId: 83,
          title: 'Original history title',
          episode: 2,
          position: const Duration(minutes: 3),
          duration: const Duration(minutes: 24),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
    await tester.pumpAndSettle();
    final poster = find.byKey(const ValueKey('home-poster-card-82'));
    final history = find.byKey(const ValueKey('home-continue-card-83'));
    expect(
      find.descendant(
        of: poster,
        matching: find.text('Original seasonal title'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: poster, matching: find.text('Episodio 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: history,
        matching: find.text('Original history title'),
      ),
      findsOneWidget,
    );
    expect(find.text('Título de temporada'), findsNothing);
    expect(find.text('Título del historial'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed Home shelf exposes a reachable remote Retry', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
      'home_shelves_v2': 'recentlyReleased',
      'home_shelf_order_v1': 'recentlyReleased',
      homeResumeShelvesManualStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _RailSettingsController(
              const SettingsPreferences(
                interfaceMode: InterfaceMode.television,
                showHero: true,
                loaded: true,
              ),
            ),
          ),
          trendingAnimeProvider.overrideWith(
            (_) async => const [
              AnimeSummary(
                id: 77,
                title: 'Featured',
                description: '',
                episodes: 1,
                score: null,
              ),
            ],
          ),
          seasonalAnimeProvider.overrideWith((_) async => const []),
          latestReleasesProvider.overrideWith((_) async {
            attempts++;
            if (attempts == 1) throw StateError('Offline');
            return _latestFixture(const []);
          }),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => const []),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    final notices = tester.widgetList<Container>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.key.toString().contains('home-shelf-notice-'),
      ),
    );
    expect(notices, isNotEmpty);
    expect(notices.every((notice) => notice.decoration == null), isTrue);
    final hero = tester.widget<TvFocusable>(
      find.descendant(
        of: find.byKey(const ValueKey('home-hero-watch-now')),
        matching: find.byType(TvFocusable),
      ),
    );
    hero.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.recently-released.retry',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.recently-released.retry',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Retry'), findsNothing);
    expect(
      find.text('View all'),
      findsOneWidget,
      reason:
          'An empty first page must still allow opening the full release filters.',
    );
    expect(tester.takeException(), isNull);
  });

  test('Modern Layout rail metrics scale on common TV canvases', () {
    const expectedWidths = <int, List<double>>{
      960: [48, 60, 72],
      1280: [48, 60, 72],
      1680: [48, 60, 72],
    };

    for (final MapEntry(key: viewport, value: widths)
        in expectedWidths.entries) {
      final metrics = [
        for (final size in NavigationChromeSize.values)
          homeNavigationRailMetrics(size),
      ];
      expect(metrics.map((value) => value.width), widths);
      expect([
        for (final size in NavigationChromeSize.values)
          homeNavigationRailWidth(viewport.toDouble(), size),
      ], widths);
      expect(metrics[0].logoSize, lessThan(metrics[1].logoSize));
      expect(metrics[1].logoSize, lessThan(metrics[2].logoSize));
      expect(metrics[0].actionWidth, lessThan(metrics[1].actionWidth));
      expect(metrics[1].actionWidth, lessThan(metrics[2].actionWidth));
      for (final value in metrics) {
        expect(value.width, greaterThan(value.logoSize));
        expect(value.logoSize, greaterThan(value.actionWidth));
        expect((value.width - value.logoSize) / 2, value.actionGap + 2);
      }
    }
  });

  testWidgets('large short rail keeps Settings fixed below scrolled actions', (
    tester,
  ) async {
    final activeFocusNode = FocusNode(debugLabel: 'short-rail.home');
    addTearDown(activeFocusNode.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trackingAccountsControllerProvider.overrideWith(
            (_) => _StaticTrackingAccountsController(
              const TrackingAccountsState(),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 100,
                height: 230,
                child: HomeSideNavigation(
                  preferences: const SettingsPreferences(loaded: true),
                  metrics: homeNavigationRailMetrics(
                    NavigationChromeSize.large,
                  ),
                  activeFocusNode: activeFocusNode,
                  autofocusActive: true,
                  onExitRight: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var index = 0; index < 8; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.navigation.settings',
    );
    final scrollFinder = find.byKey(
      const ValueKey('home-navigation-actions-scroll'),
    );
    final scrollView = tester.widget<SingleChildScrollView>(scrollFinder);
    final viewportRect = tester.getRect(scrollFinder);
    final railRect = tester.getRect(
      find.byKey(const ValueKey('main-navigation')),
    );
    final settingsRect = tester.getRect(
      find.byKey(const ValueKey('main-nav-settings')),
    );
    expect(scrollView.controller!.offset, greaterThan(0));
    expect(settingsRect.top, greaterThanOrEqualTo(viewportRect.bottom));
    expect(settingsRect.bottom, lessThanOrEqualTo(railRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home rail background, divider, and content inset follow chrome size',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = _RailSettingsController(
        const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          showHero: false,
          expandNavigationLabelsOnFocus: false,
          loaded: true,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => settings),
            trendingAnimeProvider.overrideWith((_) async => const []),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith((_) async => const []),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.byKey(const ValueKey('home-header-search')), findsNothing);
      expect(
        find.byKey(const ValueKey('home-notification-bell')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home-profile-switcher')), findsNothing);

      final measuredWidths = <double>[];
      for (final size in NavigationChromeSize.values) {
        await settings.setNavigationChromeSize(size);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final expected = homeNavigationRailMetrics(size);
        final railFinder = find.byKey(const ValueKey('main-navigation'));
        final rail = tester.widget<AnimatedContainer>(railFinder);
        final decoration = rail.decoration! as BoxDecoration;
        final border = decoration.border! as Border;
        final contentRegion = tester.widget<Positioned>(
          find.byKey(const ValueKey('home-tv-content-region')),
        );

        measuredWidths.add(tester.getSize(railFinder).width);
        expect(tester.getSize(railFinder).width, expected.width);
        expect(contentRegion.left, expected.width);
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('home-scroll-content')))
              .dx,
          expected.width,
        );
        expect(border.right.style, BorderStyle.solid);
        expect(border.right.width, greaterThan(0));
        expect(
          tester.getCenter(find.byKey(const ValueKey('main-nav-wordmark'))).dx,
          (expected.width - border.right.width) / 2,
        );
        expect(
          tester.getCenter(find.byKey(const ValueKey('main-nav-home'))).dx,
          (expected.width - border.right.width) / 2,
        );
      }

      expect(measuredWidths[0], lessThan(measuredWidths[1]));
      expect(measuredWidths[1], lessThan(measuredWidths[2]));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('normalized 1080p TV canvas keeps fallback hero in bounds', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trendingAnimeProvider.overrideWith((_) async => const []),
          seasonalAnimeProvider.overrideWith((_) async => const []),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => const []),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byKey(const ValueKey('home-hero')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('medium Home canvas keeps the hero within its bounds', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trendingAnimeProvider.overrideWith(
            (_) async => const [
              AnimeSummary(
                id: 1,
                title: 'A deliberately long featured title for medium screens',
                description:
                    'A longer description verifies the hero remains clipped and '
                    'laid out correctly on the default widget-test canvas.',
                episodes: 24,
                score: 8.6,
                season: 'SPRING',
                seasonYear: 2026,
                format: 'TV',
                status: 'RELEASING',
              ),
            ],
          ),
          seasonalAnimeProvider.overrideWith((_) async => const []),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => const []),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byKey(const ValueKey('home-hero')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'featured TV hero always uses text and preserves D-pad navigation',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final logoRequests = <TitleLanguagePreference>[];
      const hero = AnimeSummary(
        id: 314,
        title: 'Fallback featured title',
        titleEnglish: 'English featured title',
        titleRomaji: 'Romaji featured title',
        description: 'A featured description that stays inside the hero copy.',
        episodes: 10,
        score: 8.7,
        format: 'TV',
        status: 'RELEASING',
        seasonYear: 2026,
        durationMinutes: 24,
        genres: ['Action', 'Psychological'],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith(
              (_) => _RailSettingsController(
                const SettingsPreferences(
                  interfaceMode: InterfaceMode.television,
                  showHero: true,
                  showTitleStyle: ShowTitleStyle.englishLogo,
                  expandNavigationLabelsOnFocus: false,
                  loaded: true,
                ),
              ),
            ),
            titleLanguagePreferenceProvider.overrideWith(
              (_) => _StaticTitleLanguageController(
                TitleLanguagePreference.english,
              ),
            ),
            animeTitleLogoProvider.overrideWith((_, request) async {
              logoRequests.add(request.titleLanguage);
              return null;
            }),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _StaticTrackingAccountsController(
                const TrackingAccountsState(
                  profiles: {
                    TrackingProvider.anilist: TrackingAccountProfile(
                      provider: TrackingProvider.anilist,
                      username: 'Featured profile',
                    ),
                  },
                ),
              ),
            ),
            trendingAnimeProvider.overrideWith((_) async => const [hero]),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith((_) async => const []),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      final heroFinder = find.byKey(const ValueKey('home-hero'));
      final headerFinder = find.byKey(const ValueKey('home-fixed-profile'));
      final titleFinder = find.byKey(const ValueKey('hero-title-314'));
      final featuredFinder = find.byKey(
        const ValueKey('home-hero-featured-label'),
      );
      final watchFinder = find.byKey(const ValueKey('home-hero-watch-now'));
      final listFinder = find.byKey(const ValueKey('home-hero-my-list'));

      expect(find.text('FEATURED'), findsOneWidget);
      expect(find.text('Watch now'), findsOneWidget);
      expect(find.text('My List'), findsOneWidget);
      expect(find.text('More info'), findsNothing);
      expect(find.byKey(const ValueKey('home-hero-more-info')), findsNothing);
      expect(logoRequests, isEmpty);
      expect(find.byKey(const ValueKey('hero-title-text-314')), findsOneWidget);
      expect(find.text('English featured title'), findsOneWidget);
      expect(find.text(hero.description), findsNothing);
      expect(find.byKey(const ValueKey('hero-description-314')), findsNothing);

      final screenRect = Offset.zero & tester.view.physicalSize;
      final heroRect = tester.getRect(heroFinder);
      final headerRect = tester.getRect(headerFinder);
      final continueHeadingRect = tester.getRect(
        find.text('Continue watching'),
      );
      // The TV hero stays cinematic without consuming most of a 720p
      // viewport. Shelves begin immediately after it rather than inheriting
      // an extra vertical gap.
      expect(heroRect.height, closeTo(345.6, .01));
      expect(continueHeadingRect.top - heroRect.bottom, lessThanOrEqualTo(.01));
      expect(screenRect.contains(heroRect.topLeft), isTrue);
      expect(
        screenRect.contains(heroRect.bottomRight - const Offset(.1, .1)),
        isTrue,
      );
      expect(screenRect.contains(headerRect.topLeft), isTrue);
      expect(
        screenRect.contains(headerRect.bottomRight - const Offset(.1, .1)),
        isTrue,
      );
      expect(headerRect.overlaps(tester.getRect(featuredFinder)), isFalse);
      expect(headerRect.overlaps(tester.getRect(titleFinder)), isFalse);
      for (final action in [watchFinder, listFinder]) {
        final actionRect = tester.getRect(action);
        expect(heroRect.contains(actionRect.topLeft), isTrue);
        expect(
          heroRect.contains(actionRect.bottomRight - const Offset(.1, .1)),
          isTrue,
        );
      }
      expect(
        tester.getRect(watchFinder).right,
        lessThan(tester.getRect(listFinder).left),
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.hero-my-list',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.hero-my-list',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.navigation.home',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'featured Home hero keeps Romaji text without requesting logo artwork',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final logoRequests = <TitleLanguagePreference>[];
      const hero = AnimeSummary(
        id: 2718,
        title: 'Generic fallback title',
        titleEnglish: 'English localized title',
        titleRomaji: 'Romaji localized title',
        description: 'Localized fallback description.',
        episodes: 12,
        score: 8.1,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith(
              (_) => _RailSettingsController(
                const SettingsPreferences(
                  interfaceMode: InterfaceMode.television,
                  showHero: true,
                  showTitleStyle: ShowTitleStyle.englishLogo,
                  loaded: true,
                ),
              ),
            ),
            titleLanguagePreferenceProvider.overrideWith(
              (_) => _StaticTitleLanguageController(
                TitleLanguagePreference.romaji,
              ),
            ),
            animeTitleLogoProvider.overrideWith((_, request) async {
              logoRequests.add(request.titleLanguage);
              return null;
            }),
            trendingAnimeProvider.overrideWith((_) async => const [hero]),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith((_) async => const []),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      final titleFinder = find.byKey(const ValueKey('hero-title-2718'));
      expect(logoRequests, isEmpty);
      expect(find.text('Romaji localized title'), findsOneWidget);
      expect(find.text('English localized title'), findsNothing);
      expect(
        find.byKey(const ValueKey('hero-title-text-2718')),
        findsOneWidget,
      );
      expect(find.text(hero.description), findsNothing);
      final titleRect = tester.getRect(titleFinder);
      final heroRect = tester.getRect(find.byKey(const ValueKey('home-hero')));
      expect(titleRect.width, closeTo(1280 * .5, .01));
      expect(titleRect.right, lessThan(heroRect.left + heroRect.width * .58));
      expect(titleRect.height, lessThan(heroRect.height * .3));
      expect(heroRect.contains(titleRect.topLeft), isTrue);
      expect(
        heroRect.contains(titleRect.bottomRight - const Offset(.1, .1)),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Continue Watching applies Title Language to a matching local checkpoint',
    (tester) async {
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(1280, 720),
        isTelevision: true,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 1,
          title: 'Featured fixture',
          description: '',
          episodes: null,
          score: null,
        ),
        titlePreference: TitleLanguagePreference.romaji,
        recent: [
          PlaybackCheckpoint(
            anilistMediaId: 4242,
            episode: 3,
            title: 'Stale checkpoint title',
            position: const Duration(minutes: 8),
            duration: const Duration(minutes: 24),
            updatedAt: DateTime(2026, 9, 7),
          ),
        ],
        tracking: const TrackingHomeData(
          watching: [
            HomeTrackedAnime(
              tracked: TrackedAnime(
                mediaId: 4242,
                title: 'Canonical tracking title',
                titleEnglish: 'English Continue title',
                titleRomaji: 'Romaji Continue title',
                status: TrackingListStatus.watching,
                progress: 3,
              ),
              provider: TrackingProvider.anilist,
              anilistId: 4242,
              coverImageUrl: null,
            ),
          ],
          planToWatch: [],
          completed: [],
        ),
      );

      final card = find.byKey(const ValueKey('home-continue-card-4242'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('Romaji Continue title')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text('English Continue title'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text('Stale checkpoint title'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV featured hero wraps a long title at the same size without truncation',
    (tester) async {
      const longTitle =
          'The Legendary Hero Is Reborn as the Last Guardian of the Forgotten '
          'Kingdom Beyond the End of the World and Must Gather Every Ancient '
          'Relic Before the Stars Disappear Forever from the Northern Sky';
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(960, 540),
        isTelevision: true,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 1618,
          title: longTitle,
          description: 'A long-title television regression fixture.',
          episodes: 24,
          score: 8.8,
          format: 'TV',
          status: 'RELEASING',
          seasonYear: 2026,
          durationMinutes: 24,
          genres: ['Adventure', 'Fantasy'],
        ),
      );

      final titleSlot = find.byKey(const ValueKey('hero-title-1618'));
      final currentTitle = find.byKey(const ValueKey('hero-title-text-1618'));
      final titleText = find.descendant(
        of: currentTitle,
        matching: find.text(longTitle),
      );
      expect(titleText, findsOneWidget);
      expect(
        find.descendant(of: currentTitle, matching: find.byType(FittedBox)),
        findsNothing,
      );
      final textWidget = tester.widget<Text>(titleText);
      expect(textWidget.maxLines, isNull);
      expect(textWidget.overflow, TextOverflow.visible);
      expect(
        tester.renderObject<RenderParagraph>(titleText).didExceedMaxLines,
        isFalse,
      );

      final slotRect = tester.getRect(titleSlot);
      final renderedTextRect = tester.getRect(titleText);
      final heroRect = tester.getRect(find.byKey(const ValueKey('home-hero')));
      final metadataRect = tester.getRect(find.text('8.8'));
      final labelRect = tester.getRect(find.text('Releasing'));
      final actionRect = tester.getRect(
        find.byKey(const ValueKey('home-hero-watch-now')),
      );
      expect(slotRect.height, greaterThan(102));
      expect(slotRect.width, closeTo(960 * .5, .01));
      expect(slotRect.right, lessThan(heroRect.left + heroRect.width * .58));
      expect(find.byKey(const ValueKey('hero-art-1618')), findsOneWidget);
      expect(slotRect.contains(renderedTextRect.topLeft), isTrue);
      expect(
        slotRect.contains(renderedTextRect.bottomRight - const Offset(.1, .1)),
        isTrue,
      );
      expect(renderedTextRect.bottom, lessThanOrEqualTo(metadataRect.top));
      expect(metadataRect.bottom, lessThanOrEqualTo(labelRect.top));
      expect(labelRect.bottom, lessThan(actionRect.top));
      expect(heroRect.height, closeTo(300 + slotRect.height - 102, .01));
      for (final action in const [
        ValueKey('home-hero-watch-now'),
        ValueKey('home-hero-my-list'),
      ]) {
        final actionRect = tester.getRect(find.byKey(action));
        expect(heroRect.contains(actionRect.topLeft), isTrue);
        expect(
          heroRect.contains(actionRect.bottomRight - const Offset(.1, .1)),
          isTrue,
        );
      }
      expect(tester.takeException(), isNull);

      const shortTitle = 'Short TV Title';
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(960, 540),
        isTelevision: true,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 1619,
          title: shortTitle,
          description: 'A short-title comparison fixture.',
          episodes: null,
          score: null,
        ),
      );

      final shortTitleText = find.text(shortTitle);
      expect(shortTitleText, findsOneWidget);
      expect(
        tester.widget<Text>(shortTitleText).style?.fontSize,
        textWidget.style?.fontSize,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('hero-title-1619'))).height,
        102,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('home-hero'))).height,
        300,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('hero-title-text-1619')),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compact non-TV hero keeps the existing full two-line title treatment',
    (tester) async {
      const compactTitle = 'A Compact Tablet Featured Title';
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(540, 960),
        isTelevision: false,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.phone,
          homeLayout: HomeLayout.compact,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 2026,
          title: compactTitle,
          description: 'A compact-width regression fixture.',
          episodes: 12,
          score: 8.2,
        ),
      );

      final titleSlot = find.byKey(const ValueKey('hero-title-2026'));
      final currentTitle = find.byKey(const ValueKey('hero-title-text-2026'));
      final titleText = find.descendant(
        of: currentTitle,
        matching: find.text(compactTitle),
      );

      expect(titleText, findsOneWidget);
      expect(
        find.descendant(
          of: currentTitle,
          matching: find.byKey(const ValueKey('home-hero-title-fit')),
        ),
        findsNothing,
      );
      final textWidget = tester.widget<Text>(titleText);
      expect(textWidget.maxLines, 2);
      expect(textWidget.overflow, TextOverflow.ellipsis);
      expect(
        tester.renderObject<RenderParagraph>(titleText).didExceedMaxLines,
        isFalse,
      );
      expect(tester.getSize(titleSlot), const Size(478, 80));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'landscape tablet Home uses the TV hero with touch-sized rail actions',
    (tester) async {
      const tabletTitle = 'The Apothecary Diaries';
      await _pumpFeaturedHomeHero(
        tester,
        viewport: const Size(1200, 800),
        isTelevision: false,
        preferences: const SettingsPreferences(
          interfaceMode: InterfaceMode.automatic,
          showHero: true,
          loaded: true,
        ),
        hero: const AnimeSummary(
          id: 2048,
          title: tabletTitle,
          description: 'A tablet regression fixture.',
          episodes: 24,
          score: 8.9,
        ),
      );

      final titleSlot = find.byKey(const ValueKey('hero-title-2048'));
      final currentTitle = find.byKey(const ValueKey('hero-title-text-2048'));
      final titleText = find.descendant(
        of: currentTitle,
        matching: find.text(tabletTitle),
      );

      expect(titleText, findsOneWidget);
      expect(
        find.descendant(
          of: currentTitle,
          matching: find.byKey(const ValueKey('home-hero-title-fit')),
        ),
        findsNothing,
      );
      final textWidget = tester.widget<Text>(titleText);
      expect(textWidget.maxLines, isNull);
      expect(textWidget.overflow, TextOverflow.visible);
      expect(
        tester.renderObject<RenderParagraph>(titleText).didExceedMaxLines,
        isFalse,
      );
      expect(find.byKey(const ValueKey('main-navigation')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('phone-bottom-navigation')),
        findsNothing,
      );
      expect(tester.getSize(titleSlot), const Size(600, 102));
      expect(
        tester.getSize(find.byKey(const ValueKey('main-nav-home'))).height,
        greaterThanOrEqualTo(44),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV home uses explicit shelf movement and restores the selected card',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 8, 20);
      final checkpoints = [
        PlaybackCheckpoint(
          anilistMediaId: 101,
          episode: 3,
          title: 'First show',
          position: const Duration(minutes: 4),
          duration: const Duration(minutes: 24),
          updatedAt: now,
        ),
        PlaybackCheckpoint(
          anilistMediaId: 202,
          episode: 7,
          title: 'Second show',
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 24),
          updatedAt: now.subtract(const Duration(minutes: 1)),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trendingAnimeProvider.overrideWith(
              (_) async => const [
                AnimeSummary(
                  id: 1,
                  title: 'Featured',
                  description: 'Featured description',
                  episodes: 12,
                  score: 8.4,
                ),
              ],
            ),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith((_) async => checkpoints),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.0',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.1',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Watch history.item.1',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.1',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.navigation.home',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.0',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home reveals a far remembered column before changing shelves', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 8, 20);
    final checkpoints = [
      for (var index = 0; index < 18; index++)
        PlaybackCheckpoint(
          anilistMediaId: 1000 + index,
          episode: index + 1,
          title: 'Far shelf show $index',
          position: const Duration(minutes: 5),
          duration: const Duration(minutes: 24),
          updatedAt: now.subtract(Duration(minutes: index)),
        ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trendingAnimeProvider.overrideWith(
            (_) async => const [
              AnimeSummary(
                id: 1,
                title: 'Featured',
                description: 'Featured description',
                episodes: 12,
                score: 8.4,
              ),
            ],
          ),
          seasonalAnimeProvider.overrideWith((_) async => const []),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => checkpoints),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.notifications',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    for (var index = 0; index < 12; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.shelf.Continue watching.item.12',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.shelf.Watch history.item.12',
    );
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);

    final homeScrollView = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey('home-scroll-content')),
    );
    final offsetBeforeRailReturn = homeScrollView.controller!.offset;
    expect(offsetBeforeRailReturn, greaterThan(0));

    // Move back to the left edge, then leave the shelf for the rail. Returning
    // to navigation must not restore the featured hero or reset the Home
    // viewport when focus came from a lower shelf.
    for (var index = 0; index < 12; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'home.navigation.home',
    );
    expect(
      homeScrollView.controller!.offset,
      closeTo(offsetBeforeRailReturn, .5),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Modern bell and profile header stays at the top with predictable focus',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 8, 20);
      final settings = _RailSettingsController(
        const SettingsPreferences(
          interfaceMode: InterfaceMode.television,
          loaded: true,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => settings),
            trackingAccountsControllerProvider.overrideWith(
              (_) => _StaticTrackingAccountsController(
                const TrackingAccountsState(
                  profiles: {
                    TrackingProvider.anilist: TrackingAccountProfile(
                      provider: TrackingProvider.anilist,
                      username: 'Fixed profile',
                    ),
                  },
                ),
              ),
            ),
            trendingAnimeProvider.overrideWith(
              (_) async => const [
                AnimeSummary(
                  id: 1,
                  title: 'Featured',
                  description: 'Featured description',
                  episodes: 12,
                  score: 8.4,
                ),
              ],
            ),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith(
              (_) async => [
                for (var index = 0; index < 5; index++)
                  PlaybackCheckpoint(
                    anilistMediaId: 100 + index,
                    episode: index + 1,
                    title: 'History show $index',
                    position: const Duration(minutes: 5),
                    duration: const Duration(minutes: 24),
                    updatedAt: now.subtract(Duration(minutes: index)),
                  ),
              ],
            ),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final scrollFinder = find.byKey(const ValueKey('home-scroll-content'));
      final scrollView = tester.widget<SingleChildScrollView>(scrollFinder);
      final controller = scrollView.controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));

      final profileFinder = find.byKey(const ValueKey('home-fixed-profile'));
      final searchFinder = find.byKey(const ValueKey('home-header-search'));
      final switcherFinder = find.byKey(
        const ValueKey('home-profile-switcher'),
      );
      final notificationFinder = find.byKey(
        const ValueKey('home-notification-bell'),
      );
      expect(searchFinder, findsNothing);
      expect(notificationFinder, findsOneWidget);
      expect(switcherFinder, findsOneWidget);
      final profileName = find.descendant(
        of: switcherFinder,
        matching: find.text('Fixed profile'),
      );
      final profileChevron = find.descendant(
        of: switcherFinder,
        matching: find.byIcon(Icons.arrow_drop_down_rounded),
      );
      expect(profileName, findsNothing);
      expect(profileChevron, findsNothing);
      expect(find.byKey(const ValueKey('teto-profile-username')), findsNothing);
      expect(find.byKey(const ValueKey('teto-profile-chevron')), findsNothing);
      final switcherRect = tester.getRect(switcherFinder);
      final notificationRect = tester.getRect(notificationFinder);
      expect(notificationRect.right, lessThan(switcherRect.left));
      expect(notificationRect.size, const Size.square(52));
      expect(switcherRect.size, const Size(52, 52));
      expect(switcherRect.right, 1280 - 22);
      expect(
        (notificationRect.center.dy - switcherRect.center.dy).abs(),
        lessThan(.5),
      );

      final avatar = tester.widget<Container>(
        find.byKey(const ValueKey('main-nav-profile-avatar-anilist')),
      );
      final avatarDecoration = avatar.decoration! as BoxDecoration;
      final avatarForeground = avatar.foregroundDecoration! as BoxDecoration;
      expect(avatarDecoration.shape, BoxShape.rectangle);
      expect(avatarDecoration.borderRadius, BorderRadius.circular(10));
      expect(avatarDecoration.border, isNull);
      expect(avatarForeground.borderRadius, BorderRadius.circular(10));
      final bellDecoration =
          tester
                  .widget<Container>(
                    find.byKey(const ValueKey('notification-bell-surface')),
                  )
                  .decoration!
              as BoxDecoration;
      expect(avatarForeground.border, bellDecoration.border);
      expect(avatarForeground.borderRadius, bellDecoration.borderRadius);
      expect(
        tester.getSize(
          find.byKey(const ValueKey('main-nav-profile-avatar-anilist')),
        ),
        const Size.square(44),
      );
      expect(
        tester.getSize(
          find.descendant(
            of: find.byKey(const ValueKey('notification-bell-surface')),
            matching: find.byType(DecoratedBox),
          ),
        ),
        const Size.square(44),
      );
      final avatarRect = tester.getRect(
        find.byKey(const ValueKey('main-nav-profile-avatar-anilist')),
      );
      expect(
        (avatarRect.center.dx - switcherRect.center.dx).abs(),
        lessThan(.5),
      );
      expect(
        (avatarRect.center.dy - switcherRect.center.dy).abs(),
        lessThan(.5),
      );
      void expectFlushProfileOutline() {
        final outline = find.descendant(
          of: switcherFinder,
          matching: find.byType(AnimatedContainer),
        );
        final surface = tester.widget<AnimatedContainer>(outline);
        final decoration = surface.foregroundDecoration! as BoxDecoration;
        expect(decoration.borderRadius, BorderRadius.circular(10));
        expect(
          tester.getRect(outline),
          tester.getRect(
            find.byKey(const ValueKey('main-nav-profile-avatar-anilist')),
          ),
        );
        expect(tester.getSize(outline), const Size.square(44));
      }

      expectFlushProfileOutline();

      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      await pointer.moveTo(avatarRect.center);
      await tester.pump(const Duration(milliseconds: 150));
      expectFlushProfileOutline();
      await pointer.removePointer();

      final notificationControl = tester.widget<TvFocusable>(
        find.descendant(
          of: notificationFinder,
          matching: find.byType(TvFocusable),
        ),
      );
      notificationControl.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.profile-switcher',
      );
      await tester.pump(const Duration(milliseconds: 150));
      expectFlushProfileOutline();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.navigation.home',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'home.watch-now');

      final fixedProfileTop = tester.getTopLeft(profileFinder).dy;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      expect(controller.offset, greaterThan(0));
      expect(profileFinder, findsNothing);

      await settings.setInterfaceMode(InterfaceMode.phone);
      await tester.pumpAndSettle();
      controller.jumpTo(0);
      await tester.pump();
      expect(profileFinder, findsNothing);
      await settings.setInterfaceMode(InterfaceMode.television);
      await tester.pump();
      expect(controller.offset, closeTo(0, .5));
      expect(tester.getTopLeft(profileFinder).dy, fixedProfileTop);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Classic Layout restores the horizontal Home navigation', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = _RailSettingsController(
      const SettingsPreferences(
        interfaceMode: InterfaceMode.phone,
        showHero: false,
        loaded: true,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith((_) => settings),
          trackingAccountsControllerProvider.overrideWith(
            (_) => _StaticTrackingAccountsController(
              const TrackingAccountsState(
                profiles: {
                  TrackingProvider.anilist: TrackingAccountProfile(
                    provider: TrackingProvider.anilist,
                    username: 'Classic profile',
                  ),
                },
              ),
            ),
          ),
          trendingAnimeProvider.overrideWith((_) async => const []),
          seasonalAnimeProvider.overrideWith((_) async => const []),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => const []),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(HomeSideNavigation), findsNothing);
    expect(find.byType(MainNavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('home-fixed-profile')), findsNothing);
    expect(
      find.byKey(const ValueKey('main-nav-profile-summary')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Modern Home, Search, Discover, and My List share poster size', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const anime = AnimeSummary(
      id: 404,
      title: 'Shared poster geometry',
      description: '',
      episodes: 12,
      score: 8,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _RailSettingsController(),
          ),
          trendingAnimeProvider.overrideWith((_) async => const []),
          seasonalAnimeProvider.overrideWith((_) async => const [anime]),
          latestReleasesProvider.overrideWith(
            (_) async => _latestFixture(const [anime]),
          ),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          recentPlaybackProvider.overrideWith((_) async => const []),
          dismissedContinueWatchingProvider.overrideWith(
            (_) async => const <int>{},
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final homeSize = tester.getSize(
      find.byKey(const ValueKey('home-poster-card-404')),
    );
    final homeArtworkSize = tester.getSize(
      find.byKey(const ValueKey('home-artwork-404')),
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _RailSettingsController(),
          ),
          catalogClientProvider.overrideWithValue(
            _ImmediateSearchCatalog(const [anime]),
          ),
        ],
        child: const MaterialApp(
          home: SearchScreen(initialQuery: 'shared poster'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final searchCard = find
        .ancestor(
          of: find.text('Shared poster geometry'),
          matching: find.byType(TvFocusable),
        )
        .first;
    final searchSize = tester.getSize(searchCard);
    final searchArtworkSize = tester.getSize(
      find.descendant(of: searchCard, matching: find.byType(NetworkArtwork)),
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _RailSettingsController(),
          ),
          catalogClientProvider.overrideWithValue(
            _ImmediateSearchCatalog(const [anime]),
          ),
        ],
        child: const MaterialApp(home: DiscoverScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final discoverCard = find
        .ancestor(
          of: find.text('Shared poster geometry'),
          matching: find.byType(TvFocusable),
        )
        .first;
    final discoverSize = tester.getSize(discoverCard);
    final discoverArtworkSize = tester.getSize(
      find.descendant(of: discoverCard, matching: find.byType(NetworkArtwork)),
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _RailSettingsController(),
          ),
          trackingListProvider(TrackingListStatus.watching).overrideWith(
            (_) async => const TrackingListResult(
              items: [
                HomeTrackedAnime(
                  tracked: TrackedAnime(
                    mediaId: 404,
                    title: 'Shared poster geometry',
                    status: TrackingListStatus.watching,
                    progress: 3,
                    totalEpisodes: 12,
                  ),
                  provider: TrackingProvider.anilist,
                  anilistId: 404,
                  coverImageUrl: null,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: MyListScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final myListSize = tester.getSize(
      find.byKey(const ValueKey('my-list-poster-card-404')),
    );

    expect(homeSize.width, closeTo(searchSize.width, .01));
    expect(homeSize.height, closeTo(searchSize.height, .01));
    expect(homeSize.width, closeTo(discoverSize.width, .01));
    expect(homeSize.height, closeTo(discoverSize.height, .01));
    expect(homeArtworkSize.width, closeTo(searchArtworkSize.width, .01));
    expect(homeArtworkSize.height, closeTo(searchArtworkSize.height, .01));
    expect(homeArtworkSize.width, closeTo(discoverArtworkSize.width, .01));
    expect(homeArtworkSize.height, closeTo(discoverArtworkSize.height, .01));
    expect(homeSize.width, closeTo(myListSize.width, .01));
    expect(homeSize.height, closeTo(myListSize.height, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'hidden hero and Home icon focus the nearest visible rail action',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
        'home_show_featured_hero': 'false',
        'navigation_show_home': 'false',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trendingAnimeProvider.overrideWith((_) async => const []),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith(
              (_) async => [
                PlaybackCheckpoint(
                  anilistMediaId: 909,
                  episode: 2,
                  title: 'Rail focus fixture',
                  position: const Duration(minutes: 5),
                  duration: const Duration(minutes: 24),
                  updatedAt: DateTime(2026, 8, 20),
                ),
              ],
            ),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const ValueKey('main-nav-home')), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.0',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.navigation.home',
      );
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.navigation.home',
      );
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an empty customized rail returns shelf focus to the Home header',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
        'home_show_featured_hero': 'false',
        'navigation_show_home': 'false',
        'navigation_show_search': 'false',
        'navigation_show_my_list': 'false',
        'navigation_show_discover': 'false',
        'navigation_show_calendar': 'false',
        'navigation_show_watch_together': 'false',
        'features_manga_reader_enabled': 'false',
        'navigation_show_downloads': 'false',
        'navigation_settings_entry_placement': 'profileMenu',
      });
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trackingAccountsControllerProvider.overrideWith(
              (_) => _StaticTrackingAccountsController(
                const TrackingAccountsState(),
              ),
            ),
            localProfilesControllerProvider.overrideWith(
              (_) => _StaticLocalProfilesController(
                const LocalProfilesState(
                  profiles: [
                    LocalProfile(
                      id: 'localprofile000001',
                      displayName: 'TetoFan',
                    ),
                  ],
                  activeProfileId: 'localprofile000001',
                ),
              ),
            ),
            trendingAnimeProvider.overrideWith((_) async => const []),
            seasonalAnimeProvider.overrideWith((_) async => const []),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            recentPlaybackProvider.overrideWith(
              (_) async => [
                PlaybackCheckpoint(
                  anilistMediaId: 910,
                  episode: 2,
                  title: 'Empty rail fixture',
                  position: const Duration(minutes: 5),
                  duration: const Duration(minutes: 24),
                  updatedAt: DateTime(2026, 8, 20),
                ),
              ],
            ),
            dismissedContinueWatchingProvider.overrideWith(
              (_) async => const <int>{},
            ),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      for (final key in const [
        'main-nav-home',
        'main-nav-search',
        'main-nav-my-list',
        'main-nav-discover',
        'main-nav-calendar',
        'main-nav-watch-together',
        'main-nav-manga',
        'main-nav-downloads',
        'main-nav-settings',
      ]) {
        expect(find.byKey(ValueKey(key)), findsNothing);
      }
      expect(
        tester.getSize(
          find.byKey(const ValueKey('main-nav-profile-avatar-local')),
        ),
        const Size.square(44),
      );
      final localOutline = find.descendant(
        of: find.byKey(const ValueKey('main-nav-profile-summary')),
        matching: find.byType(AnimatedContainer),
      );
      expect(
        tester.getRect(localOutline),
        tester.getRect(
          find.byKey(const ValueKey('main-nav-profile-avatar-local')),
        ),
      );
      final localAvatar = tester.widget<Container>(
        find.byKey(const ValueKey('main-nav-profile-avatar-local')),
      );
      final localForeground =
          localAvatar.foregroundDecoration! as BoxDecoration;
      final bellDecoration =
          tester
                  .widget<Container>(
                    find.byKey(const ValueKey('notification-bell-surface')),
                  )
                  .decoration!
              as BoxDecoration;
      expect(localForeground.border, bellDecoration.border);
      expect(localForeground.borderRadius, bellDecoration.borderRadius);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.shelf.Continue watching.item.0',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'home.notifications',
      );
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
}

/// Rasterize the real font rather than asserting only its line-box geometry.
Future<double> _visibleInkCenter(WidgetTester tester, Finder widget) async {
  final richText = find.descendant(of: widget, matching: find.byType(RichText));
  final editableText = find.descendant(
    of: widget,
    matching: find.byElementPredicate(
      (element) =>
          element is RenderObjectElement &&
          element.renderObject is RenderEditable,
    ),
  );
  final render = tester.renderObject(
    richText.evaluate().isNotEmpty
        ? richText.first
        : editableText.evaluate().isNotEmpty
        ? editableText.first
        : widget,
  );
  final TextPainter painter;
  if (render is RenderParagraph) {
    painter = TextPainter(
      text: render.text,
      textDirection: render.textDirection,
      textScaler: render.textScaler,
      textHeightBehavior: render.textHeightBehavior,
      strutStyle: render.strutStyle,
      locale: render.locale,
      maxLines: render.maxLines,
    );
  } else if (render is RenderEditable) {
    painter = TextPainter(
      text: render.text,
      textDirection: render.textDirection,
      textScaler: render.textScaler,
      strutStyle: render.strutStyle,
      locale: render.locale,
      maxLines: 1,
    );
  } else {
    throw StateError('Expected a label or editable text, got $render');
  }
  painter.layout(maxWidth: (render as RenderBox).size.width);
  const pixelScale = 4.0;
  const margin = 16.0;
  // Compare the letter body to the icon. A y/g descender should not move the
  // whole label's baseline up relative to another label without descenders.
  final isIcon = tester.widget(widget) is Icon;
  final baseline = painter.computeLineMetrics().first.baseline;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelScale);
  painter.paint(canvas, const Offset(margin, margin));
  final picture = recorder.endRecording();
  final image = (await tester.runAsync(
    () => picture.toImage(
      ((painter.width + margin * 2) * pixelScale).ceil(),
      ((painter.height + margin * 2) * pixelScale).ceil(),
    ),
  ))!;
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  var first = image.height;
  var last = -1;
  for (var y = 0; y < image.height; y++) {
    if (!isIcon && y >= (baseline + margin) * pixelScale) continue;
    for (var x = 0; x < image.width; x++) {
      if (bytes.getUint8((y * image.width + x) * 4 + 3) > 64) {
        if (y < first) first = y;
        if (y > last) last = y;
      }
    }
  }
  image.dispose();
  picture.dispose();
  painter.dispose();
  expect(
    last,
    greaterThanOrEqualTo(first),
    reason: 'Font must render real ink',
  );
  return render
      .localToGlobal(Offset(0, (first + last + 1) / (2 * pixelScale) - margin))
      .dy;
}

Future<void> _pumpFeaturedHomeHero(
  WidgetTester tester, {
  required Size viewport,
  required bool isTelevision,
  required SettingsPreferences preferences,
  required AnimeSummary hero,
  List<AnimeSummary> seasonal = const [],
  List<PlaybackCheckpoint> recent = const [],
  TrackingHomeData tracking = const TrackingHomeData(
    watching: [],
    planToWatch: [],
    completed: [],
  ),
  TitleLanguagePreference titlePreference = TitleLanguagePreference.english,
  double textScale = 1,
  ThemeData? theme,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    initialSetupCompletedStorageKey: 'true',
  });
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isTelevisionProvider.overrideWithValue(isTelevision),
        settingsPreferencesProvider.overrideWith(
          (_) => _RailSettingsController(preferences),
        ),
        titleLanguagePreferenceProvider.overrideWith(
          (_) => _StaticTitleLanguageController(titlePreference),
        ),
        trendingAnimeProvider.overrideWith((_) async => [hero]),
        seasonalAnimeProvider.overrideWith((_) async => seasonal),
        latestReleasesProvider.overrideWith(
          (_) async => _latestFixture(seasonal),
        ),
        animeTitleLogoProvider.overrideWith((_, _) async => null),
        trackingHomeProvider.overrideWith((_) async => tracking),
        recentPlaybackProvider.overrideWith((_) async => recent),
        dismissedContinueWatchingProvider.overrideWith(
          (_) async => const <int>{},
        ),
      ],
      child: MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        locale: preferences.interfaceLanguage.locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

class _RailSettingsController extends SettingsPreferencesController {
  _RailSettingsController([
    SettingsPreferences initial = const SettingsPreferences(
      showHero: false,
      loaded: true,
    ),
  ]) : super(const FlutterSecureStorage()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _StaticTitleLanguageController extends TitleLanguagePreferenceController {
  _StaticTitleLanguageController(TitleLanguagePreference initial)
    : super(const FlutterSecureStorage()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _StaticTrackingAccountsController extends TrackingAccountsController {
  _StaticTrackingAccountsController(TrackingAccountsState initial)
    : super(
        _TrackingAccountsRef(),
        TrackingTokenService(const FlutterSecureStorage()),
      ) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _StaticLocalProfilesController extends LocalProfilesController {
  _StaticLocalProfilesController(LocalProfilesState initial)
    : super(LocalProfileService(const FlutterSecureStorage())) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _ImmediateSearchCatalog extends AniListCatalogClient {
  _ImmediateSearchCatalog(this.results);

  final List<AnimeSummary> results;

  @override
  Future<List<AnimeSummary>> search(String term, {int page = 1}) async =>
      results;

  @override
  Future<List<AnimeSummary>> discover(
    CatalogFilters filters, {
    int page = 1,
  }) async => results;
}

class _TrackingAccountsRef extends Fake implements Ref {}
