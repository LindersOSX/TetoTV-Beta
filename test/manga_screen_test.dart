import 'dart:async';
import 'dart:io';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';

import 'package:anime_tv/app/router.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/manga/data/aniyomi_manga_backend.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/manga/application/manga_acquisition_controller.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_acquisition_service.dart';
import 'package:anime_tv/features/manga/data/manga_catalog_client.dart';
import 'package:anime_tv/features/manga/data/manga_local_storage.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_source_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_screen.dart';
import 'package:anime_tv/features/manga/presentation/manga_chapter_sheet.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_screen.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_shelf.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/presentation/marketplace_screen.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as path;
import 'support/setup_sources_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadSetupCaptureFonts);

  testWidgets('Manga has no duplicate source-management tab or buttons', (
    tester,
  ) async {
    _setViewport(tester, const Size(960, 540));
    addTearDown(() => _resetViewport(tester));
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
    );
    for (final section in ['library', 'browse', 'downloads']) {
      await tester.tap(find.byKey(ValueKey('manga-section-$section')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('manga-section-sources')), findsNothing);
      expect(
        find.byKey(const ValueKey('manga-manage-extensions')),
        findsNothing,
      );
      expect(find.text('Manage sources'), findsNothing);
      expect(find.text('Manage extensions'), findsNothing);
      expect(find.text('Add source'), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty Manga Browse gives Settings guidance without duplicate controls',
    (tester) async {
      _setViewport(tester, const Size(960, 540));
      addTearDown(() => _resetViewport(tester));
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
      );
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Add manga sources in Settings → Manage sources. No sources are bundled.',
        ),
        findsOneWidget,
      );
      expect(find.text('Choose a catalog'), findsNothing);
      expect(find.byType(MarketplaceScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets(
    'main Manga Browse includes ready Aniyomi sources in the shared picker',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final gateway = AniyomiGateway(supportedPlatform: false);
      addTearDown(gateway.dispose);
      final source = AniyomiMangaBackend(
        gateway: gateway,
        isAvailable: () => true,
        source: const AniyomiRuntimeSource(
          extensionId: 'aniyomi:manga:fixture.atsumaru',
          id: '123',
          name: 'Atsumaru',
          kind: AniyomiMediaKind.manga,
          language: 'en',
        ),
      );
      final extensions = _TestMangaExtensionController(
        MangaExtensionState(nativeProviders: [source]),
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
        extensions: extensions,
      );
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      expect(find.text('Atsumaru'), findsNothing);
      expect(find.byKey(const ValueKey('manga-source-filter')), findsOneWidget);
      expect(find.text('All sources'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
      await tester.pumpAndSettle();
      expect(find.text('Atsumaru'), findsOneWidget);
      expect(find.text('EN · Aniyomi'), findsOneWidget);
      await tester.tap(find.text('Atsumaru'));
      await tester.pumpAndSettle();
      expect(extensions.state.selectedProviderId, source.id);
      expect(tester.takeException(), isNull);
    },
  );

  tearDown(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('TV Browse keeps many sources behind one compact picker', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final gateway = AniyomiGateway(supportedPlatform: false);
    addTearDown(gateway.dispose);
    final sources = _nativeMangaFixtures(gateway, 30);
    final extensions = _TestMangaExtensionController(
      MangaExtensionState(nativeProviders: sources),
    );
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
      extensions: extensions,
    );
    final browse = find.byKey(const ValueKey('manga-section-browse'));
    await tester.tap(browse);
    await tester.pumpAndSettle();
    tester.widget<TvFocusable>(browse).focusNode!.requestFocus();
    await tester.pump();
    expect(find.text('All sources'), findsOneWidget);
    expect(find.text('30 sources ready'), findsOneWidget);
    expect(find.text('Reader source 01'), findsNothing);
    expect(find.text('Manga extensions'), findsNothing);
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-visual-capture')),
      'manga-browse-compact-tv',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.content.first',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.section.browse',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.search');
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await _pressMangaKey(tester, LogicalKeyboardKey.select);
    expect(find.byKey(const ValueKey('manga-source-dialog')), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.source.choice.0',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.source.choice.1',
    );
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-visual-capture')),
      'manga-source-picker-tv',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.select);
    expect(extensions.state.selectedProviderId, sources.first.id);
    expect(find.byKey(const ValueKey('manga-source-dialog')), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.content.first',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV results use one source filter and bounded cover navigation', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final gateway = AniyomiGateway(supportedPlatform: false);
    addTearDown(gateway.dispose);
    final sources = _nativeMangaFixtures(gateway, 11);
    final extensions = _RecordingMangaExtensionController(
      MangaExtensionState(
        nativeProviders: sources,
        query: 'Steins',
        results: [
          for (var i = 0; i < 9; i++)
            MangaExtensionTitle(
              providerId: sources.first.id,
              providerName: sources.first.name,
              id: 'title.$i',
              title: 'Manga title ${i + 1}',
              language: 'en',
            ),
        ],
      ),
    );
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
      extensions: extensions,
    );
    final browse = find.byKey(const ValueKey('manga-section-browse'));
    await tester.tap(browse);
    await tester.pumpAndSettle();
    tester.widget<TvFocusable>(browse).focusNode!.requestFocus();
    await tester.pump();
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-visual-capture')),
      'manga-results-compact-tv',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.browse.first-result',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.content.first',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    final bottomFocus = FocusManager.instance.primaryFocus;
    for (var i = 0; i < 4; i++) {
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      expect(FocusManager.instance.primaryFocus, bottomFocus);
    }
    // Return through the rows; page controls scroll back into view on focus.
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('manga-source-choice-${sources.first.id}')),
    );
    await tester.pumpAndSettle();
    expect(extensions.searchQueries, ['Steins']);
    expect(extensions.state.selectedProviderId, sources.first.id);
    expect(find.text('Reader source 01'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
    await tester.pumpAndSettle();
    await _pressMangaKey(tester, LogicalKeyboardKey.escape);
    expect(extensions.searchQueries, ['Steins']);
    expect(extensions.state.selectedProviderId, sources.first.id);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.content.first',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.refresh');
    await _pressMangaKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(extensions.searchQueries, ['Steins', 'Steins']);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
    await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('manga-source-choice-all')));
    await tester.pumpAndSettle();
    expect(extensions.searchQueries, ['Steins', 'Steins', 'Steins']);
    expect(extensions.state.selectedProviderId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search chrome scrolls away and D-pad returns through lazy result rows',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final extensions = _TestMangaExtensionController(
        MangaExtensionState(
          providers: [_mangaExtensionAddon()],
          query: 'Manga',
          results: [
            for (var i = 0; i < 50; i++)
              MangaExtensionTitle(
                providerId: 'manga.fixture',
                providerName: 'Fixture Manga',
                id: 'title.$i',
                title: 'Manga title $i',
              ),
          ],
        ),
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
        extensions: extensions,
      );
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<CustomScrollView>(
            find.byKey(const ValueKey('manga-extension-results')),
          )
          .controller!;
      final filter = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('manga-source-filter')),
      );
      filter.focusNode!.requestFocus();
      await tester.pump();
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.browse.first-result',
      );
      for (var i = 0; i < 12; i++) {
        await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(scroll.offset, greaterThan(500));
      expect(
        find.byKey(const ValueKey('manga-section-browse')).hitTestable(),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('manga-source-filter')).hitTestable(),
        findsNothing,
      );
      final lastFocus = FocusManager.instance.primaryFocus;
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      expect(FocusManager.instance.primaryFocus, lastFocus);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-visual-capture')),
        'manga-results-scrolled-tv',
      );
      for (var i = 0; i < 12; i++) {
        await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
        if (filter.focusNode!.hasFocus) break;
      }
      expect(filter.focusNode!.hasFocus, isTrue);
      expect(
        find.byKey(const ValueKey('manga-source-filter')).hitTestable(),
        findsOneWidget,
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.section.browse',
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.search');
      expect(
        scroll.offset,
        closeTo(0, 1),
        reason:
            'Focus reveal may leave a subpixel offset, but the header must be back at the top.',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact manga source picker fits phones and enlarged TV text', (
    tester,
  ) async {
    final gateway = AniyomiGateway(supportedPlatform: false);
    addTearDown(gateway.dispose);
    for (final viewport in [const Size(390, 844), const Size(960, 540)]) {
      _setViewport(tester, viewport);
      final extensions = _TestMangaExtensionController(
        MangaExtensionState(nativeProviders: _nativeMangaFixtures(gateway, 50)),
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: viewport.width > 600,
        extensions: extensions,
        textScale: viewport.width > 600 ? 1.3 : 1,
        locale: viewport.width > 600 ? const Locale('de') : const Locale('en'),
      );
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 50; i++) {
        await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.source.choice.50',
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.source.choice.50',
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.source.choice.49',
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.select);
      await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.source.choice.49',
      );
      if (viewport.width > 600) {
        expect(find.text('Suchquelle'), findsOneWidget);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('manga-visual-capture')),
          'manga-source-picker-german-large',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    _resetViewport(tester);
  });

  testWidgets(
    'profile replacement during title lookup cannot open a stale chapter sheet',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final lookup = Completer<bool>();
      final old = _TestMangaExtensionController(
        MangaExtensionState(
          providers: [_mangaExtensionAddon()],
          results: [
            MangaExtensionTitle(
              providerId: 'manga.fixture',
              providerName: 'Fixture',
              id: 'title',
              title: 'Old profile title',
            ),
          ],
        ),
        libraryLookup: lookup.future,
      );
      var selected = old;
      final scope = ProviderContainer(
        overrides: [
          ..._overrides(
            _TestMangaHubController(MangaHubState()),
            isTelevision: true,
          ),
          mangaExtensionControllerProvider.overrideWith((_) => selected),
        ],
      );
      addTearDown(scope.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TvShortcuts(child: MangaScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Old profile title'));
      await tester.pump();
      selected = _TestMangaExtensionController(MangaExtensionState());
      scope.invalidate(mangaExtensionControllerProvider);
      await tester.pump();
      lookup.complete(false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('manga-chapter-scroll')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('TV Manga starts on Library and arrows stay in the tab row', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.section.library',
    );
    for (final section in ['browse', 'downloads']) {
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.section.$section',
      );
    }
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.section.downloads',
    );
    for (final section in ['browse', 'library']) {
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.section.$section',
      );
    }
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'top-level.active-navigation',
    );
    await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.section.library',
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets(
      'Left from Manga tab, searches and filters focuses Manga rail at $size',
      (tester) async {
        _setViewport(tester, size);
        addTearDown(() => _resetViewport(tester));
        await _pumpScreen(
          tester,
          _TestMangaHubController(MangaHubState()),
          isTelevision: true,
        );
        for (final label in [
          'manga.section.library',
          'manga.content.first',
          'manga.library.filters',
        ]) {
          final node = FocusManager.instance.rootScope.descendants.singleWhere(
            (node) => node.debugLabel == label,
          );
          node.requestFocus();
          await tester.pumpAndSettle();
          await _pressMangaKey(tester, LogicalKeyboardKey.arrowLeft);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'top-level.active-navigation',
          );
          final active = tester.widget<TvFocusable>(
            find.descendant(
              of: find.byKey(const ValueKey('main-nav-manga')),
              matching: find.byType(TvFocusable),
            ),
          );
          expect(active.focusNode?.hasFocus, isTrue);
        }
        await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
        await tester.pumpAndSettle();
        final search = FocusManager.instance.rootScope.descendants.singleWhere(
          (node) => node.debugLabel == 'manga.search',
        );
        search.requestFocus();
        await tester.pumpAndSettle();
        await _pressMangaKey(tester, LogicalKeyboardKey.arrowLeft);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'top-level.active-navigation',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final layout in [
    (const Size(960, 540), 1.0),
    (const Size(1280, 720), 1.0),
    (const Size(840, 540), 1.4),
  ]) {
    for (final builtInKeyboard in [true, false]) {
      for (final populated in [false, true]) {
        testWidgets(
          'TV Manga Library reaches every wrapped control at ${layout.$1}, scale=${layout.$2}, Teto keyboard=$builtInKeyboard, populated=$populated',
          (tester) async {
            _setViewport(tester, layout.$1);
            addTearDown(() => _resetViewport(tester));
            await _pumpScreen(
              tester,
              _TestMangaHubController(
                MangaHubState(
                  library: [
                    if (populated)
                      MangaLibraryEntry(
                        ownerKey: 'focus-test',
                        sourceId: 'source',
                        entryId: 'entry',
                        title: 'Library title',
                        metadata: const {},
                        updatedAt: DateTime.utc(2026),
                      ),
                  ],
                ),
              ),
              isTelevision: true,
              libraryStore: _LibraryFocusStore(),
              useBuiltInKeyboard: builtInKeyboard,
              textScale: layout.$2,
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.content.first',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.library.filters',
            );
            if (!populated && builtInKeyboard && layout.$2 == 1) {
              await captureSetupSourcesWidget(
                tester,
                find.byKey(const ValueKey('manga-visual-capture')),
                'manga-library-controls-${layout.$1.width.toInt()}',
              );
            }
            await _pressMangaKey(tester, LogicalKeyboardKey.select);
            final reached = <String>{};
            for (var row = 0; row < 7; row++) {
              final node = FocusManager.instance.primaryFocus!;
              reached.add(node.debugLabel!);
              final control = node.context!
                  .findAncestorWidgetOfExactType<TvFocusable>()!;
              final animated = tester.widget<AnimatedContainer>(
                find.descendant(
                  of: find.byWidget(control),
                  matching: find.byType(AnimatedContainer),
                ),
              );
              expect(
                (animated.foregroundDecoration! as BoxDecoration)
                    .border!
                    .top
                    .color,
                AppColors.focusRing,
              );
              final rect = tester.getRect(find.byWidget(node.context!.widget));
              expect(rect.bottom, lessThanOrEqualTo(layout.$1.height + 1));
              expect(rect.top, greaterThanOrEqualTo(0));
              if (row < 6) {
                await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
              }
            }
            expect(
              reached,
              containsAll([
                'manga.library.sort',
                'manga.library.category',
                'manga.library.status',
                'manga.library.updates',
                'manga.library.downloaded',
                'manga.library.filters.clear',
                'manga.library.filters.done',
              ]),
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.select);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.library.filters',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowRight);
            await _pressMangaKey(tester, LogicalKeyboardKey.select);
            expect(find.text('Check chapter updates'), findsOneWidget);
            expect(find.text('Backup & restore'), findsOneWidget);
            expect(find.text('Manage sources'), findsOneWidget);
            await _pressMangaKey(tester, LogicalKeyboardKey.escape);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.library.tools',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              populated
                  ? 'manga.library.shelf.library.item.0'
                  : 'manga.library.browse',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.library.filters',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.content.first',
            );
            await _pressMangaKey(tester, LogicalKeyboardKey.arrowUp);
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'manga.section.library',
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('real /manga route shows the empty profile-local Library', (
    tester,
  ) async {
    _setViewport(tester, const Size(390, 844));
    addTearDown(() => _resetViewport(tester));
    addTearDown(() => appRouter.go('/'));
    final controller = _TestMangaHubController(MangaHubState());

    appRouter.go('/manga');
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(controller, isTelevision: false),
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: appRouter,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(appRouter.routeInformationProvider.value.uri.path, '/manga');
    expect(find.byKey(const ValueKey('manga-library')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Your manga library is empty'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('manga-library-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Your manga library is empty'), findsOneWidget);
    expect(find.text('Search library'), findsWidgets);
    expect(find.text('DEVELOPER PREVIEW'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Browse chooses an added catalog then shows publication cards', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final source = _source();
    final publication = MangaPublication(
      identifier: 'urn:test:volume-one',
      title: 'Volume One',
      authors: const <MangaContributor>[
        MangaContributor(name: 'Example Author'),
      ],
      languages: const <String>['en'],
      subjects: const <String>['Adventure'],
    );
    final feed = MangaCatalogFeed(
      protocol: MangaSourceProtocol.opds2,
      documentUri: source.uri,
      title: 'My OPDS shelf',
      publications: <MangaPublication>[publication],
    );
    final controller = _TestMangaHubController(
      MangaHubState(sources: <StoredMangaSource>[source]),
      feeds: <String, MangaCatalogFeed>{source.id: feed},
    );
    await _pumpScreen(tester, controller, isTelevision: true);

    await tester.tap(
      find.byKey(const ValueKey('manga-section-browse')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.byKey(const ValueKey('manga-source-picker')), findsOneWidget);
    expect(find.text('Choose a catalog'), findsOneWidget);
    expect(find.text('Only sources you add are shown here.'), findsOneWidget);
    expect(
      find.byKey(ValueKey('manga-open-source-${source.id}')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(ValueKey('manga-open-source-${source.id}')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('My OPDS shelf'), findsOneWidget);
    expect(find.text('Volume One'), findsOneWidget);
    expect(find.text('Example Author'), findsOneWidget);
    expect(
      find.byKey(
        ValueKey('manga-publication-${mangaPublicationStableId(publication)}'),
      ),
      findsOneWidget,
    );
    expect(controller.selectedSourceIds, <String>[source.id]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Browse presents enabled extensions and progressive extension results',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final extension = _TestMangaExtensionController(
        MangaExtensionState(
          providers: [_mangaExtensionAddon()],
          query: 'Frieren',
          searching: true,
          results: [
            MangaExtensionTitle(
              providerId: 'manga.fixture',
              providerName: 'Fixture Manga',
              id: 'title.1',
              title: 'Frieren Test Result',
              language: 'en',
            ),
          ],
        ),
        chapterFixtures: const [
          MangaExtensionChapter(
            id: 'chapter.1',
            title: 'Chapter 1: The Journey',
            chapter: '1',
            index: 0,
          ),
        ],
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
        extensions: extension,
      );

      await tester.tap(
        find.byKey(const ValueKey('manga-section-browse')),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 220));

      expect(
        find.byKey(const ValueKey('manga-extension-results')),
        findsOneWidget,
      );
      expect(find.text('Results for “Frieren”'), findsOneWidget);
      expect(find.textContaining('result(s) so far'), findsOneWidget);
      expect(find.text('Frieren Test Result'), findsOneWidget);
      expect(find.text('Fixture Manga • EN'), findsOneWidget);
      expect(find.text('All sources'), findsOneWidget);
      expect(find.text('Manage extensions'), findsNothing);

      await tester.tap(find.text('Frieren Test Result'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        find.byKey(const ValueKey('manga-chapter-scroll')),
        findsOneWidget,
      );
      expect(find.text('Chapter 1: The Journey'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('manga-chapter-download-chapter.1')),
        findsOneWidget,
      );
      expect(find.text('Add to library'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final layout in [
    (size: const Size(1280, 720), television: true),
    (size: const Size(390, 844), television: false),
  ]) {
    testWidgets(
      'source picker follows app language on ${layout.television ? 'TV' : 'phone'}',
      (tester) async {
        _setViewport(tester, layout.size);
        addTearDown(() => _resetViewport(tester));
        final gateway = AniyomiGateway(supportedPlatform: false);
        addTearDown(gateway.dispose);
        final matching = _nativeMangaFixtures(gateway, 2);
        final french = AniyomiMangaBackend(
          gateway: gateway,
          isAvailable: () => true,
          source: const AniyomiRuntimeSource(
            extensionId: 'aniyomi:manga:fixture.french',
            id: '999',
            name: 'French-only source',
            kind: AniyomiMediaKind.manga,
            language: 'fr',
          ),
        );
        final extension = _TestMangaExtensionController(
          MangaExtensionState(nativeProviders: [...matching, french]),
        );
        await _pumpScreen(
          tester,
          _TestMangaHubController(MangaHubState()),
          isTelevision: layout.television,
          extensions: extension,
        );
        await tester.tap(
          find.byKey(const ValueKey('manga-section-browse')),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.text('Searching sources in English'), findsOneWidget);
        expect(find.text('2 sources ready'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('manga-source-filter')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(
          find.byKey(const ValueKey('manga-source-dialog')),
          findsOneWidget,
        );
        for (final source in matching) {
          expect(
            find.byKey(ValueKey('manga-source-choice-${source.id}')),
            findsOneWidget,
          );
        }
        expect(
          find.byKey(ValueKey('manga-source-choice-${french.id}')),
          findsNothing,
        );
        if (layout.television) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'manga.source.choice.1',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Browse explains when installed sources do not match the app language',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final extension = _TestMangaExtensionController(
        MangaExtensionState(
          providers: [_mangaExtensionAddon()],
          searchLanguage: AppLanguage.german,
        ),
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
        extensions: extension,
      );
      await tester.tap(
        find.byKey(const ValueKey('manga-section-browse')),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        find.text('No manga sources for your app language'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Add a matching source in Manage sources'),
        findsOneWidget,
      );
      expect(find.text('No manga sources'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('grouped search asks for a source before opening chapters', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final extension = _TestMangaExtensionController(
      MangaExtensionState(
        providers: [_mangaExtensionAddon()],
        query: 'Shared title',
        results: [
          MangaExtensionTitle(
            providerId: 'manga.fixture',
            providerName: 'First source',
            id: 'a',
            title: 'Shared title',
            language: 'en',
          ),
          MangaExtensionTitle(
            providerId: 'second.fixture',
            providerName: 'Second source',
            id: 'b',
            title: 'Shared title',
            language: 'en',
          ),
          MangaExtensionTitle(
            providerId: 'es.fixture',
            providerName: 'Spanish source',
            id: 'c',
            title: 'Shared title',
            language: 'es',
          ),
        ],
      ),
      chapterFixtures: const [
        MangaExtensionChapter(
          id: 'chapter.1',
          title: 'Chapter 1',
          chapter: '1',
          index: 0,
        ),
      ],
    );
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
      extensions: extension,
    );
    await tester.tap(
      find.byKey(const ValueKey('manga-section-browse')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 sources · EN'), findsOneWidget);
    expect(find.text('Spanish source • ES'), findsOneWidget);
    await tester.tap(find.text('2 sources · EN'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a source'), findsOneWidget);
    expect(find.byKey(const ValueKey('manga-chapter-scroll')), findsNothing);
    await tester.tap(find.text('Second source · EN\nShared title'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('manga-chapter-scroll')), findsOneWidget);
    expect(find.text('Second source • EN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reader Back returns to the same chapter sheet and result focus',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final fixture = _OfflineContinueFixture();
      final title = MangaExtensionTitle(
        providerId: 'manga.fixture',
        providerName: 'Fixture Manga',
        id: 'offline-title',
        title: 'Chapter return test',
        language: 'en',
      );
      final extension = _ChapterReturnExtensionController(
        MangaExtensionState(
          providers: [_mangaExtensionAddon()],
          query: 'Return',
          results: [title],
        ),
        chapterFixtures: const [
          MangaExtensionChapter(
            id: 'chapter-1',
            title: 'Chapter 1',
            index: 0,
            chapter: '1',
          ),
        ],
      );
      await _pumpScreen(
        tester,
        _TestMangaHubController(MangaHubState()),
        isTelevision: true,
        extensions: extension,
        acquisitions: _RecordingMangaAcquisitionController(
          MangaAcquisitionState(isInitializing: false),
          completedRequest: fixture.reader,
        ),
        readerBuilder: (context, request) => Scaffold(
          body: TextButton(
            onPressed: () => context.pop(),
            child: Text('Return from ${request.chapterTitle}'),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('manga-section-browse')));
      await tester.pumpAndSettle();
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      final resultFocus = FocusManager.instance.primaryFocus!;
      await _pressMangaKey(tester, LogicalKeyboardKey.contextMenu);
      expect(find.text('Chapters'), findsOneWidget);
      expect(find.text('Add to library'), findsOneWidget);
      await _pressMangaKey(tester, LogicalKeyboardKey.escape);
      expect(FocusManager.instance.primaryFocus, resultFocus);
      await tester.longPress(
        find.byKey(
          ValueKey(
            'manga-extension-title-${title.providerId}-${title.id.hashCode}',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _pressMangaKey(tester, LogicalKeyboardKey.select);
      expect(
        find.byKey(const ValueKey('manga-chapter-scroll')),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byType(MangaChapterSheet)),
        const Size(1280, 720),
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      if (FocusManager.instance.primaryFocus?.debugLabel ==
          'manga.chapters.continue') {
        await _pressMangaKey(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.chapter-1.0',
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.select);
      final returnButton = find.text(
        'Return from ${fixture.reader.chapterTitle}',
      );
      expect(returnButton, findsOneWidget);
      await tester.tap(returnButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('manga-chapter-scroll')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('manga-chapter-read-chapter-1')),
        findsOneWidget,
      );
      await _pressMangaKey(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(const ValueKey('manga-chapter-scroll')), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.browse.first-result',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Download starts a real acquisition and exposes the active job', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final source = _source();
    final pageUri = Uri.parse('https://catalog.example/pages/1.png');
    final publication = MangaPublication(
      identifier: 'urn:test:download',
      title: 'Downloadable Volume',
      readingOrder: <MangaCatalogLink>[
        MangaCatalogLink(uri: pageUri, mediaType: 'image/png'),
      ],
    );
    final reader = _readerRequest(
      sourceId: source.id,
      publicationId: mangaPublicationStableId(publication),
      chapterId: mangaPublicationStableId(publication),
      title: publication.title,
      pageUri: pageUri,
    );
    final hub = _TestMangaHubController(
      MangaHubState(
        sources: <StoredMangaSource>[source],
        selectedSource: source,
        selectedFeed: MangaCatalogFeed(
          protocol: MangaSourceProtocol.opds2,
          documentUri: source.uri,
          title: 'Download catalog',
          publications: <MangaPublication>[publication],
        ),
      ),
      readerRequest: reader,
    );
    final fixture = await tester.runAsync(() async {
      final created = await _WidgetAcquisitionFixture.create();
      await created.controller.initialize();
      return created;
    });
    expect(fixture, isNotNull);
    final acquisitionFixture = fixture!;
    addTearDown(acquisitionFixture.dispose);
    await _pumpScreen(
      tester,
      hub,
      isTelevision: true,
      acquisitions: acquisitionFixture.controller,
    );
    await tester.tap(
      find.byKey(const ValueKey('manga-section-browse')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(
      find.byKey(
        ValueKey('manga-publication-${mangaPublicationStableId(publication)}'),
      ),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    final downloadButton = find.ancestor(
      of: find.text('Download'),
      matching: find.byType(TvFocusable),
    );
    expect(downloadButton, findsOneWidget);
    await tester.ensureVisible(downloadButton);
    await tester.pump();
    await tester.tap(downloadButton);
    await tester.pump();
    await _pumpUntil(
      tester,
      () => find
          .descendant(
            of: find.byKey(const ValueKey('manga-download-list')),
            matching: find.text('Downloadable Volume'),
          )
          .evaluate()
          .isNotEmpty,
    );
    final downloadList = find.byKey(const ValueKey('manga-download-list'));
    expect(downloadList, findsOneWidget);

    expect(find.byKey(const ValueKey('manga-downloads')), findsOneWidget);
    expect(
      find.descendant(
        of: downloadList,
        matching: find.text('Downloadable Volume'),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(of: downloadList, matching: find.text('Pause')),
      findsOneWidget,
    );
    await _pumpUntil(
      tester,
      () => acquisitionFixture.transport.requests.isNotEmpty,
    );
    expect(acquisitionFixture.transport.requests, <Uri>[pageUri]);
    expect(
      acquisitionFixture.controller.state.jobs.single.status,
      anyOf(
        MangaDownloadJobStatus.resolving,
        MangaDownloadJobStatus.downloading,
      ),
    );

    acquisitionFixture.transport.body.add(_pngBytes);
    unawaited(acquisitionFixture.transport.body.close());
    await _pumpUntil(
      tester,
      () =>
          acquisitionFixture.controller.state
              .job(acquisitionFixture.controller.state.jobs.single.id)
              ?.status ==
          MangaDownloadJobStatus.completed,
    );
    expect(tester.takeException(), isNull);
  });

  for (final sourceState in ['missing', 'disabled']) {
    testWidgets(
      'Library Continue opens a verified local chapter with its extension $sourceState',
      (tester) async {
        _setViewport(tester, const Size(1280, 720));
        addTearDown(() => _resetViewport(tester));
        final fixture = _OfflineContinueFixture();
        final store = _OfflineContinueStore(fixture);
        final extension = _OfflineOnlyExtensionController(
          disabled: sourceState == 'disabled',
        );
        final hub = _TestMangaHubController(
          MangaHubState(library: [fixture.entry]),
        );
        final downloads = _RecordingMangaAcquisitionController(
          MangaAcquisitionState(isInitializing: false, jobs: [fixture.job]),
          completedRequest: fixture.reader,
        );
        MangaReaderRequest? opened;
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
            GoRoute(
              path: MangaReaderScreen.routePath,
              builder: (_, state) {
                opened = state.extra! as MangaReaderRequest;
                return const Scaffold(body: Text('offline-library-reader'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ..._overrides(
                hub,
                isTelevision: true,
                acquisitions: downloads,
                extensions: extension,
              ),
              mangaOwnerKeyProvider.overrideWith((_) async => 'owner.test'),
              mangaStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final continueCard = find.byWidgetPredicate(
          (widget) =>
              widget is TvFocusable &&
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'manga-continue-',
              ),
        );
        await tester.ensureVisible(continueCard);
        await tester.tap(continueCard);
        await tester.pumpAndSettle();
        expect(find.text('offline-library-reader'), findsOneWidget);
        expect(downloads.openedJobIds, [fixture.job.id]);
        expect(hub.resumedRequests, [fixture.reader]);
        expect(opened, same(fixture.reader));
        expect(
          opened!.pages.every(
            (page) => page.resource is MangaTrustedLocalPageResource,
          ),
          isTrue,
        );
        expect(
          store.reads,
          containsAll([
            'history',
            'latest',
            'snapshots',
            'completed downloads',
          ]),
        );
        expect(store.owners, everyElement('owner.test'));
        expect(
          extension.providerCalls,
          isEmpty,
          reason:
              'Offline Continue must not consult provider identity, chapter lists, or page resolution.',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Library Continue rejects a profile switch during verified local chapter lookup',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final fixture = _OfflineContinueFixture();
      final store = _OfflineContinueStore(fixture);
      final extension = _OfflineOnlyExtensionController();
      final verification = Completer<void>();
      final downloads = _RecordingMangaAcquisitionController(
        MangaAcquisitionState(isInitializing: false, jobs: [fixture.job]),
        completedRequest: fixture.reader,
        completedWait: verification.future,
      );
      final originalHub = _TestMangaHubController(
        MangaHubState(library: [fixture.entry]),
      );
      var selectedHub = originalHub;
      var selectedOwner = 'owner.test';
      final scope = ProviderContainer(
        overrides: [
          ..._overrides(
            originalHub,
            isTelevision: true,
            acquisitions: downloads,
            extensions: extension,
          ).skip(1),
          mangaHubControllerProvider.overrideWith((_) => selectedHub),
          mangaOwnerKeyProvider.overrideWith((_) async => selectedOwner),
          mangaStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(scope.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
          GoRoute(
            path: MangaReaderScreen.routePath,
            builder: (_, _) =>
                const Scaffold(body: Text('offline-library-reader')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final continueCard = find.byWidgetPredicate(
        (widget) =>
            widget is TvFocusable &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'manga-continue-',
            ),
      );
      await tester.ensureVisible(continueCard);
      await tester.tap(continueCard);
      await tester.pump();
      expect(downloads.openedJobIds, [fixture.job.id]);
      selectedOwner = 'owner.other';
      selectedHub = _TestMangaHubController(MangaHubState());
      scope.invalidate(mangaOwnerKeyProvider);
      scope.invalidate(mangaHubControllerProvider);
      await tester.pump();
      verification.complete();
      await tester.pumpAndSettle();
      expect(find.text('offline-library-reader'), findsNothing);
      expect(originalHub.resumedRequests, isEmpty);
      expect(selectedHub.resumedRequests, isEmpty);
      expect(extension.providerCalls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Manga home follows live downloads and its shelf opens verified offline pages',
    (tester) async {
      _setViewport(tester, const Size(1280, 720));
      addTearDown(() => _resetViewport(tester));
      final fixture = _OfflineContinueFixture();
      final store = _OfflineContinueStore(fixture);
      final extension = _OfflineOnlyExtensionController();
      final downloads = _RecordingMangaAcquisitionController(
        MangaAcquisitionState(isInitializing: false),
        completedRequest: fixture.reader,
      );
      final hub = _TestMangaHubController(
        MangaHubState(library: [fixture.entry], downloads: [fixture.job]),
      );
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
          GoRoute(
            path: MangaReaderScreen.routePath,
            builder: (_, _) =>
                const Scaffold(body: Text('offline-shelf-reader')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(
              hub,
              isTelevision: true,
              acquisitions: downloads,
              extensions: extension,
            ),
            mangaStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final offlineShelf = find.byWidgetPredicate(
        (widget) => widget is MangaLibraryShelf && widget.id == 'downloaded',
      );
      expect(
        offlineShelf,
        findsNothing,
        reason: 'The live empty queue replaces a stale hub download snapshot.',
      );
      downloads.replaceJobs([fixture.job]);
      await tester.pumpAndSettle();
      expect(offlineShelf, findsOneWidget);
      downloads.replaceJobs([]);
      await tester.pumpAndSettle();
      expect(offlineShelf, findsNothing);
      downloads.replaceJobs([fixture.job]);
      await tester.pumpAndSettle();
      final card = find.descendant(
        of: offlineShelf,
        matching: find.byType(TvFocusable),
      );
      tester.state<MangaLibraryShelfState>(offlineShelf).requestFocus();
      await tester.pumpAndSettle();
      expect(card.hitTestable(), findsOneWidget);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('offline-shelf-reader'), findsOneWidget);
      expect(downloads.openedJobIds, [fixture.job.id]);
      expect(hub.resumedRequests, [fixture.reader]);
      expect(extension.providerCalls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('completed download card opens the local reader request', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final job = _downloadJob(
      id: 'completed-job',
      status: MangaDownloadJobStatus.completed,
      pageCount: 1,
      completedPages: 1,
    );
    final reader = _readerRequest(
      sourceId: job.sourceId,
      publicationId: job.entryId,
      chapterId: job.chapterId,
      title: job.seriesTitle,
      pageUri: Uri.parse('https://catalog.example/page.png'),
    );
    final acquisitions = _RecordingMangaAcquisitionController(
      MangaAcquisitionState(
        isInitializing: false,
        jobs: <MangaDownloadJob>[job],
      ),
      completedRequest: reader,
    );
    final hub = _TestMangaHubController(MangaHubState());
    final router = GoRouter(
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
        GoRoute(
          path: MangaReaderScreen.routePath,
          builder: (_, _) => const Scaffold(body: Text('reader-target')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(
          hub,
          isTelevision: true,
          acquisitions: acquisitions,
        ),
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(
      find.byKey(const ValueKey('manga-section-downloads')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 180));
    await tester.tap(find.text('Read'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(acquisitions.openedJobIds, <String>['completed-job']);
    expect(hub.resumedRequests, <MangaReaderRequest>[reader]);
    expect(find.text('reader-target'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final delayedStage in ['local verification', 'progress restore']) {
    testWidgets(
      'profile change during $delayedStage cannot launch an old reader',
      (tester) async {
        _setViewport(tester, const Size(1280, 720));
        addTearDown(() => _resetViewport(tester));
        final wait = Completer<void>();
        final job = _downloadJob(
          id: 'completed-job',
          status: MangaDownloadJobStatus.completed,
          pageCount: 1,
          completedPages: 1,
        );
        final reader = _readerRequest(
          sourceId: job.sourceId,
          publicationId: job.entryId,
          chapterId: job.chapterId,
          title: job.seriesTitle,
          pageUri: Uri.parse('https://catalog.example/page.png'),
        );
        final acquisitions = _RecordingMangaAcquisitionController(
          MangaAcquisitionState(isInitializing: false, jobs: [job]),
          completedRequest: reader,
          completedWait: delayedStage == 'local verification'
              ? wait.future
              : null,
        );
        final oldHub = _TestMangaHubController(
          MangaHubState(),
          resumeWait: delayedStage == 'progress restore' ? wait.future : null,
        );
        var currentHub = oldHub;
        final container = ProviderContainer(
          overrides: [
            ..._overrides(
              oldHub,
              isTelevision: true,
              acquisitions: acquisitions,
            ).skip(1),
            mangaHubControllerProvider.overrideWith((_) => currentHub),
          ],
        );
        addTearDown(container.dispose);
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
            GoRoute(
              path: MangaReaderScreen.routePath,
              builder: (_, _) => const Scaffold(body: Text('reader-target')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('manga-section-downloads')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Read'));
        await tester.pump();
        expect(acquisitions.openedJobIds, ['completed-job']);
        if (delayedStage == 'progress restore') {
          expect(oldHub.resumedRequests, [reader]);
        }
        currentHub = _TestMangaHubController(MangaHubState());
        container.invalidate(mangaHubControllerProvider);
        await tester.pump();
        wait.complete();
        await tester.pumpAndSettle();
        expect(find.text('reader-target'), findsNothing);
        expect(currentHub.resumedRequests, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('download cards invoke cancel retry and delete callbacks', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final active = _downloadJob(
      id: 'active-job',
      status: MangaDownloadJobStatus.downloading,
      pageCount: 2,
    );
    final failed = _downloadJob(
      id: 'failed-job',
      status: MangaDownloadJobStatus.failed,
      errorMessage: 'The source timed out.',
    );
    final acquisitions = _RecordingMangaAcquisitionController(
      MangaAcquisitionState(
        isInitializing: false,
        jobs: <MangaDownloadJob>[active, failed],
      ),
    );
    await _pumpScreen(
      tester,
      _TestMangaHubController(MangaHubState()),
      isTelevision: true,
      acquisitions: acquisitions,
    );
    await tester.tap(
      find.byKey(const ValueKey('manga-section-downloads')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 180));

    await tester.tap(find.byTooltip('Cancel'), warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.text('Retry'), warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.byTooltip('Delete download'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.tap(
      find.widgetWithText(FilledButton, 'Delete'),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 220));

    expect(acquisitions.cancelledJobIds, <String>['active-job']);
    expect(acquisitions.retriedJobIds, <String>['failed-job']);
    expect(acquisitions.deletedJobIds, <String>['failed-job']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('source removal cleans downloads before deleting hub rows', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 720));
    addTearDown(() => _resetViewport(tester));
    final events = <String>[];
    final source = _source();
    final hub = _TestMangaHubController(
      MangaHubState(sources: <StoredMangaSource>[source]),
      removalEvents: events,
    );
    final acquisitions = _RecordingMangaAcquisitionController(
      MangaAcquisitionState(isInitializing: false),
      removalEvents: events,
    );
    await _pumpScreen(
      tester,
      hub,
      isTelevision: true,
      acquisitions: acquisitions,
    );
    GoRouter.of(
      tester.element(find.byType(MangaScreen)),
    ).push('/settings/marketplace');
    await tester.pumpAndSettle();
    expect(find.byType(MarketplaceScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byTooltip('Remove source', skipOffstage: false),
      220,
      scrollable: find
          .descendant(
            of: find.byType(MarketplaceScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byTooltip('Remove source').first,
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byType(TetoConfirmationDialog), findsOneWidget);
    expect(events, isEmpty);
    // The safe initial action must cancel without deleting any local data.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(events, isEmpty);
    await tester.tap(find.byTooltip('Remove source').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(TetoPanelButton, 'Remove'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(events, <String>['cleanup:${source.id}', 'hub:${source.id}']);
    expect(tester.takeException(), isNull);
  });

  for (final layout in <({String name, Size size, bool television})>[
    (name: 'phone portrait', size: const Size(390, 844), television: false),
    (name: 'television', size: const Size(1280, 720), television: true),
  ]) {
    testWidgets('${layout.name} Manga layout has no overflow', (tester) async {
      _setViewport(tester, layout.size);
      addTearDown(() => _resetViewport(tester));
      final source = _source();
      final publication = MangaPublication(
        identifier: 'urn:test:responsive',
        title: 'A deliberately long but bounded manga title for layout testing',
        authors: const <MangaContributor>[
          MangaContributor(name: 'A Long Example Author Name'),
        ],
      );
      final feed = MangaCatalogFeed(
        protocol: MangaSourceProtocol.opds2,
        documentUri: source.uri,
        title: 'Responsive catalog',
        subtitle: 'Only the user-added catalog is represented here.',
        publications: <MangaPublication>[publication],
      );
      final controller = _TestMangaHubController(
        MangaHubState(
          sources: <StoredMangaSource>[source],
          selectedSource: source,
          selectedFeed: feed,
        ),
      );
      await _pumpScreen(tester, controller, isTelevision: layout.television);

      await tester.tap(
        find.byKey(const ValueKey('manga-section-browse')),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 240));

      expect(find.byKey(const ValueKey('manga-browse')), findsOneWidget);
      expect(find.text('Responsive catalog'), findsOneWidget);
      expect(
        find.byKey(
          ValueKey(
            'manga-publication-${mangaPublicationStableId(publication)}',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey(
            layout.television ? 'main-navigation' : 'phone-bottom-navigation',
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

List<Override> _overrides(
  _TestMangaHubController controller, {
  required bool isTelevision,
  bool developerMode = true,
  MangaAcquisitionController? acquisitions,
  MangaExtensionController? extensions,
  MarketplaceController? marketplace,
  MangaStore? libraryStore,
  bool useBuiltInKeyboard = true,
}) => <Override>[
  mangaHubControllerProvider.overrideWith((_) => controller),
  if (libraryStore != null) mangaStoreProvider.overrideWithValue(libraryStore),
  if (extensions != null)
    mangaExtensionControllerProvider.overrideWith((_) => extensions),
  mangaAcquisitionControllerProvider.overrideWith(
    (_) =>
        acquisitions ??
        _RecordingMangaAcquisitionController(
          MangaAcquisitionState(isInitializing: false),
        ),
  ),
  marketplaceControllerProvider.overrideWith(
    (_) =>
        marketplace ??
        _TestMarketplaceController(const MarketplaceState(loading: false)),
  ),
  settingsPreferencesProvider.overrideWith(
    (_) => _TestSettingsController(
      isTelevision: isTelevision,
      useBuiltInKeyboard: useBuiltInKeyboard,
    ),
  ),
  appUpdateControllerProvider.overrideWith(
    (_) => _TestAppUpdateController(developerMode: developerMode),
  ),
  isTelevisionProvider.overrideWithValue(isTelevision),
  aniyomiEnabledProvider.overrideWithValue(false),
  userTorrentSourcesControllerProvider.overrideWith(
    (_) => _EmptyTorrentSources(),
  ),
  mangaSynopsisClientProvider.overrideWith((_) => _NoPublicMetadata()),
];

class _NoPublicMetadata extends MangaSynopsisClient {
  @override
  Future<Uri?> lookupArtwork(MangaExtensionTitle title) async => null;
}

Future<void> _pumpScreen(
  WidgetTester tester,
  _TestMangaHubController controller, {
  required bool isTelevision,
  bool developerMode = true,
  MangaAcquisitionController? acquisitions,
  MangaExtensionController? extensions,
  MarketplaceController? marketplace,
  MangaStore? libraryStore,
  bool useBuiltInKeyboard = true,
  double textScale = 1,
  Locale locale = const Locale('en'),
  Widget Function(BuildContext, MangaReaderRequest)? readerBuilder,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const MangaScreen()),
      GoRoute(
        path: MangaReaderScreen.routePath,
        builder: (context, state) =>
            readerBuilder?.call(context, state.extra! as MangaReaderRequest) ??
            const Scaffold(body: Text('Reader fixture')),
      ),
      GoRoute(
        path: '/settings/marketplace',
        builder: (_, _) => const MarketplaceScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(
        controller,
        isTelevision: isTelevision,
        developerMode: developerMode,
        acquisitions: acquisitions,
        extensions: extensions,
        marketplace: marketplace,
        libraryStore: libraryStore,
        useBuiltInKeyboard: useBuiltInKeyboard,
      ),
      child: MaterialApp.router(
        theme: AppTheme.dark,
        locale: locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: router,
        builder: (context, child) => RepaintBoundary(
          key: const ValueKey('manga-visual-capture'),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: TvShortcuts(child: child!),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 240));
}

Future<void> _pressMangaKey(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

class _LibraryFocusStore extends MangaStore {
  @override
  Future<List<MangaReadingProgress>> latestProgressForOwner(
    String ownerKey,
  ) async => [];
}

class _EmptyTorrentSources extends UserTorrentSourcesController {
  _EmptyTorrentSources() : super(const FlutterSecureStorage()) {
    state = const UserTorrentSourcesState(loaded: true);
  }
  @override
  Future<void> load() async {}
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
}

void _resetViewport(WidgetTester tester) {
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
}

StoredMangaSource _source() => StoredMangaSource(
  id: 'source.test',
  uri: Uri.parse('https://catalog.example/opds'),
  name: 'My added catalog',
  kind: StoredMangaSourceKind.opds2,
  updatedAt: DateTime.utc(2026, 9, 1),
);

InstalledStreamingAddon _mangaExtensionAddon() => InstalledStreamingAddon(
  manifest: MarketplaceAddon(
    id: 'manga.fixture',
    name: 'Fixture Manga',
    description: 'Manga screen fixture',
    author: 'TetoTV tests',
    manifestUri: Uri.parse('https://example.test/manga.json'),
    repositoryUrl: 'https://example.test/marketplace.json',
    language: 'javascript',
    type: 'manga-provider',
    locale: 'en',
  ),
  payload: 'class Provider {}',
  enabled: true,
  installedAt: DateTime.utc(2026, 9, 1),
  updatedAt: DateTime.utc(2026, 9, 1),
);

class _TestMarketplaceController extends MarketplaceController {
  factory _TestMarketplaceController(MarketplaceState initial) {
    final store = AddonStore(TetoTvDatabase.instance);
    return _TestMarketplaceController._(store, initial);
  }

  _TestMarketplaceController._(AddonStore store, MarketplaceState initial)
    : super(store, MarketplaceClient(store)) {
    state = initial;
  }

  final List<String> addedRepositoryInputs = [];
  final List<String> installedAddonIds = [];

  @override
  Future<void> load() async {}

  @override
  Future<void> refresh({bool refreshNetwork = true}) async {}

  @override
  Future<BulkSourceAddResult> addRepositories(String input) async {
    addedRepositoryInputs.add(input);
    return const BulkSourceAddResult(added: 1, duplicates: 0, rejected: []);
  }

  @override
  Future<void> install(MarketplaceAddon addon) async {
    installedAddonIds.add(addon.id);
    state = state.copyWith(
      installed: [
        ...state.installed.where(
          (item) => !marketplaceAddonIdsMatch(item.manifest.id, addon.id),
        ),
        InstalledStreamingAddon(
          manifest: addon,
          payload: 'class Provider {}',
          enabled: true,
          installedAt: DateTime.utc(2026, 9, 1),
          updatedAt: DateTime.utc(2026, 9, 1),
        ),
      ],
    );
  }
}

class _TestMangaExtensionController extends MangaExtensionController {
  _TestMangaExtensionController(
    MangaExtensionState initial, {
    this.chapterFixtures = const [],
    this.libraryLookup,
  }) : super(
         addonStore: AddonStore(TetoTvDatabase.instance),
         mangaStore: MangaStore(),
         identityStore: _MemoryMangaExtensionIdentityStore(),
         ownerKey: () async => 'owner.test',
       ) {
    state = initial;
  }

  final List<MangaExtensionChapter> chapterFixtures;
  final Future<bool>? libraryLookup;

  @override
  Future<List<MangaExtensionChapter>> chapters(
    MangaExtensionTitle title, {
    String? expectedOwnerKey,
    WebProviderCancellation? cancellation,
  }) async => chapterFixtures;

  @override
  Future<bool> isInLibrary(MangaExtensionTitle title) async =>
      libraryLookup == null ? false : await libraryLookup!;
}

class _RecordingMangaExtensionController extends _TestMangaExtensionController {
  _RecordingMangaExtensionController(super.initial);
  final searchQueries = <String>[];
  @override
  Future<bool> search(String value) async {
    searchQueries.add(value);
    state = state.copyWith(query: value, searching: false);
    return true;
  }
}

class _ChapterReturnExtensionController extends _TestMangaExtensionController {
  _ChapterReturnExtensionController(super.initial, {super.chapterFixtures});

  @override
  Future<List<MangaReadingProgress>> chapterHistory(
    MangaExtensionTitle title,
  ) async => const [];

  @override
  Future<MangaReadingProgress?> lastRead(MangaExtensionTitle title) async =>
      null;
}

List<AniyomiMangaBackend> _nativeMangaFixtures(
  AniyomiGateway gateway,
  int count,
) => [
  for (var i = 0; i < count; i++)
    AniyomiMangaBackend(
      gateway: gateway,
      isAvailable: () => true,
      source: AniyomiRuntimeSource(
        extensionId: 'aniyomi:manga:fixture.$i',
        id: '$i',
        name: 'Reader source ${(i + 1).toString().padLeft(2, '0')}',
        kind: AniyomiMediaKind.manga,
        language: 'en',
      ),
    ),
];

class _OfflineOnlyExtensionController extends _TestMangaExtensionController {
  _OfflineOnlyExtensionController({bool disabled = false})
    : super(
        MangaExtensionState(
          providers: disabled
              ? [
                  InstalledStreamingAddon(
                    manifest: _mangaExtensionAddon().manifest,
                    payload: 'class Provider {}',
                    enabled: false,
                    installedAt: DateTime.utc(2026, 9, 5),
                    updatedAt: DateTime.utc(2026, 9, 5),
                  ),
                ]
              : const [],
        ),
      );

  final providerCalls = <String>[];

  Never _reject(String stage) {
    providerCalls.add(stage);
    throw StateError('Offline regression: provider access is forbidden.');
  }

  @override
  Future<MangaExtensionTitle?> openLibraryEntry(
    MangaLibraryEntry entry,
  ) async => _reject('identity');

  @override
  Future<List<MangaExtensionChapter>> chapters(
    MangaExtensionTitle title, {
    String? expectedOwnerKey,
    WebProviderCancellation? cancellation,
  }) async => _reject('chapters');

  @override
  Future<MangaReaderRequest> buildReaderRequest(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    List<MangaExtensionChapter>? chapterList,
  }) async => _reject('pages');
}

class _OfflineContinueFixture {
  final sourceId = mangaExtensionSourceId('manga.fixture');
  final entryId = mangaExtensionEntryId('manga.fixture', 'offline-title');
  String chapterId(int number) => mangaExtensionChapterId(
    'manga.fixture',
    'offline-title',
    'chapter-$number',
  );
  late final entry = MangaLibraryEntry(
    ownerKey: 'owner.test',
    sourceId: sourceId,
    entryId: entryId,
    title: 'Offline library manga',
    metadata: const {
      'kind': 'seanime-manga-extension',
      'providerId': 'manga.fixture',
    },
    updatedAt: DateTime.utc(2026, 9, 5),
  );
  late final history = [
    for (var n = 1; n <= 2; n++)
      MangaReadingProgress(
        ownerKey: 'owner.test',
        sourceId: sourceId,
        entryId: entryId,
        chapterId: chapterId(n),
        chapterNumber: n.toDouble(),
        pageIndex: n == 1 ? 2 : 1,
        pageOffset: n == 1 ? 0 : .35,
        pageCount: 3,
        completed: n == 1,
        updatedAt: DateTime.utc(2026, 9, 5, 0, n),
      ),
  ];
  late final snapshots = [
    for (var n = 1; n <= 3; n++)
      MangaChapterSnapshot(
        chapterId: chapterId(n),
        title: 'Chapter $n',
        ordinal: n - 1,
        chapterNumber: n.toDouble(),
      ),
  ];
  late final job = MangaDownloadJob(
    id: mangaExtensionDownloadJobId(sourceId, entryId, chapterId(2)),
    sourceId: sourceId,
    entryId: entryId,
    chapterId: chapterId(2),
    seriesTitle: entry.title,
    chapterLabel: 'Chapter 2',
    status: MangaDownloadJobStatus.completed,
    relativeDirectory: 'jobs/offline-verified',
    pageCount: 3,
    completedPages: 3,
    receivedBytes: 128,
    queuePosition: 0,
    retryCount: 0,
    createdAt: DateTime.utc(2026, 9, 5),
    updatedAt: DateTime.utc(2026, 9, 5),
  );
  // The acquisition-controller seam returns an already verified local request;
  // this routing test never opens a file, socket, or real database.
  late final reader = MangaReaderRequest(
    sourceId: sourceId,
    publicationId: entryId,
    chapterId: chapterId(2),
    seriesTitle: entry.title,
    chapterTitle: 'Chapter 2',
    chapterNumber: 2,
    pages: [
      for (var index = 0; index < 3; index++)
        MangaReaderPage(
          id: 'page-$index',
          index: index,
          resource: MangaTrustedLocalPageResource(
            area: MangaLocalStorageArea.downloadedPages,
            relativePath: 'jobs/offline-verified/page-$index.png',
          ),
        ),
    ],
  );
}

class _OfflineContinueStore extends MangaStore {
  _OfflineContinueStore(this.fixture)
    : super(
        databaseProvider: () async => throw StateError(
          'Offline Continue regression must never use the real database.',
        ),
      );
  final _OfflineContinueFixture fixture;
  final reads = <String>[];
  final owners = <String>[];

  @override
  Future<List<MangaReadingProgress>> latestProgressForOwner(
    String ownerKey,
  ) async {
    owners.add(ownerKey);
    return ownerKey == fixture.entry.ownerKey ? [fixture.history.last] : [];
  }

  @override
  Future<List<MangaReadingProgress>> chapterProgressForEntry({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async {
    reads.add('history');
    owners.add(ownerKey);
    expect(sourceId, fixture.sourceId);
    expect(entryId, fixture.entryId);
    return fixture.history;
  }

  @override
  Future<MangaReadingProgress?> progress({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async {
    reads.add('latest');
    owners.add(ownerKey);
    expect(sourceId, fixture.sourceId);
    expect(entryId, fixture.entryId);
    return fixture.history.last;
  }

  @override
  Future<List<MangaChapterSnapshot>> chapterSnapshots({
    required String ownerKey,
    required String sourceId,
    required String entryId,
    bool includeUnavailable = true,
  }) async {
    reads.add('snapshots');
    owners.add(ownerKey);
    expect(sourceId, fixture.sourceId);
    expect(entryId, fixture.entryId);
    return fixture.snapshots;
  }

  @override
  Future<List<MangaDownloadJob>> downloadJobs({
    MangaDownloadJobStatus? status,
    int limit = 500,
  }) async {
    expect(status, MangaDownloadJobStatus.completed);
    reads.add('completed downloads');
    return [fixture.job];
  }
}

class _MemoryMangaExtensionIdentityStore
    implements MangaExtensionIdentityStore {
  final Map<String, String> _values = {};

  String _key(String ownerKey, String sourceId, String entryId) =>
      '$ownerKey\n$sourceId\n$entryId';

  @override
  Future<void> delete({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async {
    _values.remove(_key(ownerKey, sourceId, entryId));
  }

  @override
  Future<String?> read({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async => _values[_key(ownerKey, sourceId, entryId)];

  @override
  Future<void> write({
    required String ownerKey,
    required String sourceId,
    required String entryId,
    required String mangaId,
  }) async {
    _values[_key(ownerKey, sourceId, entryId)] = mangaId;
  }
}

class _TestMangaHubController extends MangaHubController {
  _TestMangaHubController(
    MangaHubState initial, {
    this.feeds = const <String, MangaCatalogFeed>{},
    this.readerRequest,
    this.resumeWait,
    this.removalEvents,
  }) : super(
         client: MangaCatalogClient(
           credentials: MangaSourceCredentialStore(
             const FlutterSecureStorage(),
           ),
         ),
         credentials: MangaSourceCredentialStore(const FlutterSecureStorage()),
         store: MangaStore(),
         ownerKey: () async => 'owner.test',
       ) {
    state = initial;
  }

  final Map<String, MangaCatalogFeed> feeds;
  final MangaReaderRequest? readerRequest;
  final Future<void>? resumeWait;
  final List<String>? removalEvents;
  final List<String> selectedSourceIds = <String>[];
  final List<MangaReaderRequest> resumedRequests = <MangaReaderRequest>[];

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> selectSource(String sourceId) async {
    selectedSourceIds.add(sourceId);
    final matches = state.sources.where((source) => source.id == sourceId);
    final feed = feeds[sourceId];
    if (matches.isEmpty || feed == null) return false;
    state = state.copyWith(
      selectedSource: matches.first,
      selectedFeed: feed,
      breadcrumbs: const <MangaCatalogBreadcrumb>[],
      query: '',
      clearError: true,
    );
    return true;
  }

  @override
  void setQuery(String value) {
    state = state.copyWith(query: value, clearError: true);
  }

  @override
  Future<MangaReaderRequest> buildReaderRequest(
    MangaPublication publication, {
    String? chapterId,
    String? chapterTitle,
    double? chapterNumber,
  }) async {
    final request = readerRequest;
    if (request != null) return request;
    return super.buildReaderRequest(
      publication,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      chapterNumber: chapterNumber,
    );
  }

  @override
  Future<MangaReaderRequest> applySavedProgress(
    MangaReaderRequest request,
  ) async {
    resumedRequests.add(request);
    if (resumeWait != null) await resumeWait;
    return request;
  }

  @override
  Future<bool> removeSource(String sourceId) async {
    removalEvents?.add('cleanup:$sourceId');
    removalEvents?.add('hub:$sourceId');
    state = state.copyWith(
      sources: state.sources.where((source) => source.id != sourceId),
      clearError: true,
    );
    return true;
  }
}

class _RecordingMangaAcquisitionController extends MangaAcquisitionController {
  _RecordingMangaAcquisitionController(
    MangaAcquisitionState initial, {
    this.completedRequest,
    this.completedWait,
    this.removalEvents,
  }) : super(service: Completer<MangaAcquisitionService>().future) {
    state = initial;
  }

  final MangaReaderRequest? completedRequest;
  final Future<void>? completedWait;
  final List<String>? removalEvents;
  final List<String> openedJobIds = <String>[];
  final List<String> cancelledJobIds = <String>[];
  final List<String> retriedJobIds = <String>[];
  final List<String> deletedJobIds = <String>[];
  void replaceJobs(List<MangaDownloadJob> jobs) =>
      state = state.copyWith(jobs: jobs);

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<MangaReaderRequest?> openCompleted(String jobId) async {
    openedJobIds.add(jobId);
    if (completedWait != null) await completedWait;
    return completedRequest;
  }

  @override
  Future<void> cancel(String jobId) async => cancelledJobIds.add(jobId);

  @override
  Future<MangaAcquisitionOperation> resume(
    String jobId, {
    VoidCallback? validateAdmission,
  }) {
    validateAdmission?.call();
    retriedJobIds.add(jobId);
    return Future<MangaAcquisitionOperation>.error(
      const MangaAcquisitionException(
        MangaAcquisitionFailureCode.invalidRequest,
        'Reconnect to retry.',
      ),
    );
  }

  @override
  Future<void> delete(String jobId) async => deletedJobIds.add(jobId);

  @override
  Future<int> removeDownloadsForSource(String sourceId) async {
    removalEvents?.add('cleanup:$sourceId');
    return 0;
  }
}

class _WidgetAcquisitionFixture {
  _WidgetAcquisitionFixture({
    required this.root,
    required this.controller,
    required this.transport,
  });

  final Directory root;
  final MangaAcquisitionController controller;
  final _ControlledMangaTransport transport;

  static Future<_WidgetAcquisitionFixture> create() async {
    final root = await Directory.systemTemp.createTemp('manga-screen-get-');
    final persistence = _WidgetMangaPersistence();
    final transport = _ControlledMangaTransport();
    final service = MangaAcquisitionService.withDependencies(
      persistence: persistence,
      storageRoots: MangaStorageRoots(
        downloadedPages: await Directory(
          path.join(root.path, 'downloaded'),
        ).create(),
        extractedArchives: await Directory(
          path.join(root.path, 'extracted'),
        ).create(),
      ),
      transport: transport,
      validateTarget: (_) async {},
    );
    return _WidgetAcquisitionFixture(
      root: root,
      controller: MangaAcquisitionController(
        service: Future<MangaAcquisitionService>.value(service),
      ),
      transport: transport,
    );
  }

  Future<void> dispose() async {
    if (!transport.body.isClosed) await transport.body.close();
    if (await root.exists()) await root.delete(recursive: true);
  }
}

class _WidgetMangaPersistence implements MangaAcquisitionPersistence {
  final Map<String, MangaDownloadJob> jobs = <String, MangaDownloadJob>{};
  final Map<String, Map<int, MangaDownloadPage>> pageRows =
      <String, Map<int, MangaDownloadPage>>{};

  @override
  Future<void> clearPages(String jobId) async => pageRows.remove(jobId);

  @override
  Future<void> deleteJob(String jobId) async => jobs.remove(jobId);

  @override
  Future<MangaDownloadJob?> job(String jobId) async => jobs[jobId];

  @override
  Future<List<MangaDownloadJob>> listJobs() async =>
      jobs.values.toList(growable: false);

  @override
  Future<List<MangaDownloadPage>> pages(String jobId) async {
    final result = pageRows[jobId]?.values.toList() ?? <MangaDownloadPage>[];
    result.sort((first, second) => first.pageIndex.compareTo(second.pageIndex));
    return result;
  }

  @override
  Future<void> putJob(MangaDownloadJob job) async => jobs[job.id] = job;

  @override
  Future<void> putPage(MangaDownloadPage page) async {
    pageRows.putIfAbsent(
      page.jobId,
      () => <int, MangaDownloadPage>{},
    )[page.pageIndex] = page;
  }
}

class _ControlledMangaTransport implements MangaAcquisitionTransport {
  final StreamController<List<int>> body =
      StreamController<List<int>>.broadcast();
  final List<Uri> requests = <Uri>[];

  @override
  Future<MangaAcquisitionHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
    required MangaAcquisitionCancellationToken cancellation,
  }) async {
    requests.add(uri);
    return MangaAcquisitionHttpResponse(
      statusCode: HttpStatus.ok,
      headers: const <String, String>{
        HttpHeaders.contentTypeHeader: 'image/png',
      },
      body: body.stream,
    );
  }
}

MangaReaderRequest _readerRequest({
  required String sourceId,
  required String publicationId,
  required String chapterId,
  required String title,
  required Uri pageUri,
}) => MangaReaderRequest(
  sourceId: sourceId,
  publicationId: publicationId,
  chapterId: chapterId,
  seriesTitle: title,
  chapterTitle: title,
  pages: <MangaReaderPage>[
    MangaReaderPage(
      id: 'page-1',
      index: 0,
      resource: MangaRemotePageResource(uri: pageUri),
      isCover: true,
    ),
  ],
);

MangaDownloadJob _downloadJob({
  required String id,
  required MangaDownloadJobStatus status,
  int? pageCount,
  int completedPages = 0,
  String? errorMessage,
}) {
  final now = DateTime.utc(2026, 9, 1, 12);
  return MangaDownloadJob(
    id: id,
    sourceId: 'source.test',
    entryId: 'publication.test',
    chapterId: 'chapter.test',
    seriesTitle: 'Test Download $id',
    chapterLabel: 'Chapter 1',
    status: status,
    relativeDirectory: 'jobs/$id',
    pageCount: pageCount,
    completedPages: completedPages,
    receivedBytes: 0,
    queuePosition: 0,
    retryCount: 0,
    errorMessage: errorMessage,
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 100 && !condition(); attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(condition(), isTrue, reason: 'Expected widget state did not appear.');
}

class _TestSettingsController extends SettingsPreferencesController {
  _TestSettingsController({
    required bool isTelevision,
    bool useBuiltInKeyboard = true,
  }) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      interfaceMode: isTelevision
          ? InterfaceMode.automatic
          : InterfaceMode.phone,
      loaded: true,
      useBuiltInKeyboard: useBuiltInKeyboard,
    );
  }

  @override
  Future<void> load() async {}
}

class _TestAppUpdateController extends AppUpdateController {
  _TestAppUpdateController({bool developerMode = true})
    : super(
        const FlutterSecureStorage(),
        _UnusedReleaseSource(),
        () async => '2.0.0',
        () async => const <String>[],
        () async => Directory.systemTemp,
        (_) async => '',
      ) {
    state = AppUpdateState(loaded: true, developerMode: developerMode);
  }

  @override
  Future<void> load() async {}
}

class _UnusedReleaseSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw UnimplementedError();

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) => throw UnimplementedError();
}

const List<int> _pngBytes = <int>[
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  0x00,
  0x00,
  0x00,
  0x0d,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
];
