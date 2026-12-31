import 'dart:async';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_client.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/presentation/marketplace_screen.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/setup_sources_capture.dart';

void main() {
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets(
      'onboarding catalog searches all repositories and keeps explicit trust at $size',
      (tester) async {
        final fixture = await _pump(
          tester,
          setupMode: true,
          size: size,
          webCatalog: true,
          mangaEnabled: true,
          installed: false,
        );
        expect(find.text('Manage sources'), findsNothing);
        expect(find.byKey(const ValueKey('source-tab-browse')), findsNothing);
        expect(find.text('Add manually'), findsNothing);
        expect(fixture.approvals, isEmpty);
        await tester.tap(find.text('Language: English'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All languages'));
        await tester.pumpAndSettle();
        final search = tester.widget<TvTextInput>(find.byType(TvTextInput));
        search.controller.text = 'Otra';
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Otra fuente'),
          180,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Otra fuente'), findsOneWidget);
        expect(find.text('Ani source'), findsNothing);
        search.controller.clear();
        await tester.pumpAndSettle();
        final label = find.text('Ani source');
        await tester.scrollUntilVisible(
          label,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        final card = find.ancestor(
          of: label,
          matching: find.byType(SourceCatalogCard),
        );
        final selection = find.ancestor(
          of: card,
          matching: find.byType(SourceCatalogSelectionTile),
        );
        final detector = find
            .descendant(
              of: selection,
              matching: find.byType(FocusableActionDetector),
            )
            .first;
        tester
            .widget<FocusableActionDetector>(detector)
            .focusNode!
            .requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(fixture.selection.selectedCount, 1);
        unawaited(fixture.selection.installSelected());
        await tester.pumpAndSettle();
        expect(find.text('Install selected extensions?'), findsOneWidget);
        expect(fixture.approvals, isEmpty);
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Install selected'),
          ),
        );
        await tester.pumpAndSettle();
        expect(fixture.approvals, ['test-inspection']);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'source setup guidance is concise and plugin steps are explicit',
    (tester) async {
      final fixture = await _pump(tester, installed: false);
      expect(find.text(StreamSourceSetupNotice.title), findsOneWidget);
      expect(find.text(StreamSourceSetupNotice.message), findsOneWidget);
      final notice = find.byKey(const ValueKey('manage-stream-source-notice'));
      expect(
        find.descendant(of: notice, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      await tester.tap(find.text('Add manually'));
      await tester.pumpAndSettle();
      expect(
        find.text(StreamSourceSetupNotice.pluginInstructions),
        findsOneWidget,
      );
      expect(find.text('Torrent manifest'), findsOneWidget);
      expect(find.text('HTTP stream add-on'), findsOneWidget);
      expect(fixture.approvals, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty source notice is unframed and keeps Browse reachable', (
    tester,
  ) async {
    final fixture = await _pump(tester, installed: false);
    final notice = find.byKey(const ValueKey('manage-sources-empty-panel'));
    await tester.scrollUntilVisible(
      notice,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.widget(notice), isA<Padding>());
    expect(
      find.descendant(of: notice, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    final nativeNotice = find.byKey(const ValueKey('aniyomi-source-notice'));
    await tester.scrollUntilVisible(
      nativeNotice,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.widget<Container>(nativeNotice).decoration, isNull);
    await tester.ensureVisible(find.text('Browse'));
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    expect(find.text('Aniyomi extensions'), findsOneWidget);
    expect(fixture.approvals, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Manga filter explains an anime-only repository instead of an empty result',
    (tester) async {
      final fixture = await _pump(
        tester,
        tab: ManageSourcesTab.browse,
        mangaEnabled: true,
        extensionCount: 3,
      );
      await tester.tap(find.byKey(const ValueKey('source-type-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Manga'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(
          'No manga repositories enabled. Add a manga repository with Add manually, or enable one in Repositories.',
        ),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('No extensions match this filter'), findsNothing);
      expect(fixture.approvals, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'large catalogs paginate and restore focus to their first result',
    (tester) async {
      final fixture = await _pump(
        tester,
        tab: ManageSourcesTab.browse,
        extensionCount: 75,
        size: const Size(960, 540),
      );
      expect(find.text('75 matching extensions'), findsOneWidget);
      expect(find.text('Page 1 of 3'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Next'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Page 2 of 3'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'Extensions: first result',
      );
      expect(fixture.approvals, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Up stays in a long source list rather than jumping to Search', (
    tester,
  ) async {
    await _pump(tester, extensionCount: 18, size: const Size(960, 540));
    final last = find.text('Source 17');
    await tester.scrollUntilVisible(
      last,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    // Up follows the same column through the three-card TV rows.
    final actions = find.widgetWithText(
      FocusableActionDetector,
      'Revoke approval',
    );
    final node = tester
        .widget<FocusableActionDetector>(actions.last)
        .focusNode!;
    node.requestFocus();
    await tester.pumpAndSettle();
    for (var i = 14; i >= 2; i -= 3) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      final expected = find.widgetWithText(
        FocusableActionDetector,
        'Revoke approval',
      );
      final nodes = tester
          .widgetList<FocusableActionDetector>(expected)
          .toList();
      expect(
        nodes[i].focusNode!.hasFocus,
        isTrue,
        reason: 'Up should visit Source $i, not Search.',
      );
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'extension filters apply without trusting or installing anything',
    (tester) async {
      final fixture = await _pump(tester, tab: ManageSourcesTab.browse);
      await tester.tap(find.byKey(const ValueKey('extension-filters')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('extension-filter-installed')),
      );
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      expect(find.text('1 matching extensions'), findsOneWidget);
      expect(find.text('Ani source'), findsOneWidget);
      expect(find.text('Otra fuente'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('source-clear-filters')));
      await tester.pumpAndSettle();
      expect(find.text('2 matching extensions'), findsOneWidget);
      expect(fixture.approvals, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  setUpAll(loadSetupCaptureFonts);
  testWidgets('installed sources use three equal TV cards per row', (
    tester,
  ) async {
    await _pump(tester, extensionCount: 3, size: const Size(960, 540));
    await tester.scrollUntilVisible(
      find.text('Source 0'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    final cards = [
      for (var i = 0; i < 3; i++)
        tester.getRect(
          find.ancestor(
            of: find.text('Source $i'),
            matching: find.byType(SourceCatalogCard),
          ),
        ),
    ];
    expect(cards.map((rect) => rect.top).toSet(), hasLength(1));
    for (final card in cards.skip(1)) {
      expect(card.width, closeTo(cards.first.width, .001));
    }
    expect(cards.last.right, lessThanOrEqualTo(960));
    expect(tester.takeException(), isNull);
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('source-hub-capture')),
      'installed-three-column-960',
    );
  });
  for (final size in [
    const Size(960, 540),
    const Size(1280, 720),
    const Size(390, 844),
  ]) {
    for (final tab in ManageSourcesTab.values) {
      testWidgets('unified source hub ${tab.name} fits $size', (tester) async {
        final fixture = await _pump(tester, tab: tab, size: size);
        expect(find.text('Manage sources'), findsOneWidget);
        expect(find.text('Add sources with phone'), findsOneWidget);
        expect(find.text('Aniyomi • Experimental'), findsNothing);
        expect(
          find.byType(Scaffold),
          findsOneWidget,
          reason: 'Extensions must be inline, not another screen.',
        );
        if (tab == ManageSourcesTab.repositories) {
          await tester.scrollUntilVisible(
            find.text('https://ani.example.com/index.json'),
            250,
            scrollable: find.byType(Scrollable).last,
          );
        } else {
          await tester.scrollUntilVisible(
            find.text(
              tab == ManageSourcesTab.installed ? 'Ani source' : 'Ani source',
            ),
            250,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await tester.pumpAndSettle();
        expect(fixture.approvals, isEmpty);
        expect(tester.takeException(), isNull);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('source-hub-capture')),
          'unified-sources-${tab.name}-${size.width.toInt()}',
        );
      });
    }
  }
  testWidgets('Aniyomi uses the shared search and language filter', (
    tester,
  ) async {
    final fixture = await _pump(tester, tab: ManageSourcesTab.browse);
    expect(find.byType(TvTextInput), findsOneWidget);
    expect(find.byKey(const ValueKey('aniyomi-language-filter')), findsNothing);
    tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.text =
        'Ani source';
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ani source').last,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Otra fuente'), findsNothing);
    tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.clear();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Language: All'));
    await tester.tap(find.text('Language: All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spanish'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Otra fuente'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Ani source'), findsNothing);
    expect(fixture.approvals, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('switching source tabs returns content to the top', (
    tester,
  ) async {
    await _pump(
      tester,
      tab: ManageSourcesTab.repositories,
      size: const Size(960, 540),
    );
    final content = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('https://ani.example.com/index.json'),
      250,
      scrollable: content,
    );
    expect(
      tester.state<ScrollableState>(content).position.pixels,
      greaterThan(0),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('source-tab-browse')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('source-tab-browse')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('source-tab-browse')));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(content).position.pixels, 0);
    expect(tester.takeException(), isNull);
  });

  for (final tab in [ManageSourcesTab.installed, ManageSourcesTab.browse]) {
    testWidgets('${tab.name} header scrolls away and remote Up restores it', (
      tester,
    ) async {
      await _pump(
        tester,
        tab: tab,
        extensionCount: 18,
        size: const Size(960, 540),
      );
      await tester.scrollUntilVisible(
        find.text('Source 17'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      final header = find.text('Manage sources', skipOffstage: false);
      final search = find.byType(TvTextInput, skipOffstage: false);
      expect(tester.getRect(header).bottom, lessThan(0));
      expect(tester.getRect(search).bottom, lessThan(0));
      final lastCard = find.ancestor(
        of: find.text('Source 17'),
        matching: find.byType(SourceCatalogCard),
      );
      tester
          .widgetList<FocusableActionDetector>(
            find.descendant(
              of: lastCard,
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .last
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      for (var move = 0; move < 30; move++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        if (tester.getRect(header).top >= 0) break;
      }
      expect(tester.getRect(header).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(search).bottom, lessThan(540));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('source type filters Web Streams and Manga without installing', (
    tester,
  ) async {
    final fixture = await _pump(
      tester,
      tab: ManageSourcesTab.browse,
      mangaEnabled: true,
      webCatalog: true,
    );
    await tester.tap(find.byKey(const ValueKey('source-type-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Manga'));
    await tester.pumpAndSettle();
    expect(find.text('1 matching extensions'), findsOneWidget);
    expect(find.text('Manga fixture'), findsOneWidget);
    expect(find.text('Seanime manga fixture'), findsOneWidget);
    expect(find.text('Seanime stream fixture'), findsNothing);
    expect(find.text('Ani source'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('source-type-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Web Streams'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('2 matching extensions'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('2 matching extensions'), findsOneWidget);
    expect(find.text('Manga fixture'), findsNothing);
    expect(find.text('Seanime manga fixture'), findsNothing);
    expect(find.text('Seanime stream fixture'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('source-clear-filters')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('source-clear-filters')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('3 matching extensions'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('3 matching extensions'), findsOneWidget);
    expect(fixture.approvals, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'one Aniyomi chooser groups anime and manga; repository tags are visible',
    (tester) async {
      await _pump(
        tester,
        tab: ManageSourcesTab.repositories,
        mangaEnabled: true,
      );
      expect(find.text('Seanime'), findsOneWidget);
      expect(find.text('Aniyomi'), findsOneWidget);
      final toggle = find.byKey(
        const ValueKey(
          'aniyomi-repository-toggle-anime:https://ani.example.com/index.json',
        ),
      );
      expect(toggle, findsOneWidget);
      await tester.tap(find.text('Add manually'));
      await tester.pumpAndSettle();
      expect(find.text('Aniyomi repository'), findsOneWidget);
      expect(find.text('Aniyomi manga repository'), findsNothing);
      await tester.tap(find.text('Aniyomi repository'));
      await tester.pumpAndSettle();
      expect(find.text('Manga'), findsOneWidget);
      expect(find.text('Web Streams'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Aniyomi TV catalog lays out three entries in the same row', (
    tester,
  ) async {
    await _pump(
      tester,
      tab: ManageSourcesTab.browse,
      mangaEnabled: true,
      size: const Size(960, 540),
    );
    final cards = find.byType(SourceCatalogCard);
    expect(cards, findsNWidgets(3));
    final rectangles = [
      for (var i = 0; i < 3; i++) tester.getRect(cards.at(i)),
    ];
    expect(rectangles.map((rect) => rect.top).toSet(), hasLength(1));
    expect(rectangles[1].left, greaterThan(rectangles[0].right));
    expect(rectangles[2].left, greaterThan(rectangles[1].right));
    expect(rectangles[2].right, lessThanOrEqualTo(960));
    expect(rectangles.map((rect) => rect.height).toSet(), hasLength(1));
    expect(
      rectangles.first.height,
      lessThanOrEqualTo(166),
      reason: 'Uniform browse cards reserve one audio-badge row.',
    );
    expect(find.text('ani.example.com'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('installed extensions are searchable by their displayed name', (
    tester,
  ) async {
    await _pump(tester);
    final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
    input.controller.text = 'Ani source';
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Revoke approval'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Revoke approval'), findsOneWidget);
    input.controller.text = 'unrelated title';
    await tester.pumpAndSettle();
    expect(find.text('Ani source'), findsNothing);
    expect(find.text('Revoke approval'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('remote activates inline trust and does not auto-install', (
    tester,
  ) async {
    final fixture = await _pump(tester, tab: ManageSourcesTab.browse);
    final label = find.text('Ani source');
    await tester.scrollUntilVisible(
      label,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    final card = find.ancestor(
      of: label,
      matching: find.byType(SourceCatalogCard),
    );
    final detector = find
        .descendant(of: card, matching: find.byType(FocusableActionDetector))
        .first;
    tester.widget<FocusableActionDetector>(detector).focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Trust this extension?'), findsOneWidget);
    expect(fixture.approvals, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Trust and install'));
    await tester.pumpAndSettle();
    expect(fixture.approvals, ['test-inspection']);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'holding Down at the last inline action never wraps to the header',
    (tester) async {
      await _pump(tester);
      final label = find.text('Revoke approval');
      await tester.scrollUntilVisible(
        label,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      final detector = find
          .ancestor(of: label, matching: find.byType(FocusableActionDetector))
          .first;
      final focus = tester.widget<FocusableActionDetector>(detector).focusNode!;
      focus.requestFocus();
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'manual add offers Aniyomi inside the shared chooser, no Manga while disabled',
    (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Add manually'));
      await tester.pumpAndSettle();
      expect(find.text('Torrent manifest'), findsOneWidget);
      expect(find.text('Seanime repository'), findsOneWidget);
      expect(find.text('Aniyomi repository'), findsOneWidget);
      expect(find.text('Aniyomi manga repository'), findsNothing);
      await tester.tap(find.text('Aniyomi repository'));
      await tester.pumpAndSettle();
      expect(find.text('Repository URL'), findsOneWidget);
      expect(find.text('Web Streams'), findsOneWidget);
      expect(find.text('Manga'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<_AniFixture> _pump(
  WidgetTester tester, {
  ManageSourcesTab tab = ManageSourcesTab.installed,
  Size size = const Size(1280, 720),
  bool setupMode = false,
  int extensionCount = 1,
  bool mangaEnabled = false,
  bool webCatalog = false,
  bool installed = true,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fixture = _AniFixture(
    extensionCount: extensionCount,
    mangaEnabled: mangaEnabled,
    installed: installed,
  );
  addTearDown(fixture.selection.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        aniyomiEnabledProvider.overrideWithValue(true),
        aniyomiMangaEnabledProvider.overrideWithValue(mangaEnabled),
        mangaFeatureAvailableProvider.overrideWithValue(mangaEnabled),
        aniyomiControllerProvider.overrideWith((_) => fixture),
        marketplaceControllerProvider.overrideWith(
          (_) => _WebFixture(withCatalog: webCatalog),
        ),
        userTorrentSourcesControllerProvider.overrideWith(
          (_) => _TorrentFixture(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: RepaintBoundary(
          key: const ValueKey('source-hub-capture'),
          child: TvShortcuts(
            child: MarketplaceScreen(
              initialTab: tab,
              setupMode: setupMode,
              setupSelectionController: setupMode ? fixture.selection : null,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fixture;
}

class _WebFixture extends MarketplaceController {
  _WebFixture({bool withCatalog = false})
    : super(
        AddonStore(TetoTvDatabase.instance),
        MarketplaceClient(AddonStore(TetoTvDatabase.instance)),
      ) {
    state = MarketplaceState(
      loading: false,
      catalog: withCatalog
          ? [
              for (final manga in [true, false])
                MarketplaceAddon(
                  id: 'web.${manga ? 'manga' : 'anime'}',
                  name: manga
                      ? 'Seanime manga fixture'
                      : 'Seanime stream fixture',
                  description: 'A compact source description.',
                  author: 'TetoTV tests',
                  manifestUri: Uri.parse('https://web.example.com/source.json'),
                  repositoryUrl: 'https://web.example.com/marketplace.json',
                  language: 'javascript',
                  type: manga ? 'manga-provider' : 'onlinestream-provider',
                  locale: 'en',
                ),
            ]
          : const [],
      repositories: [
        AddonRepository(
          url: 'https://web.example.com/marketplace.json',
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );
  }
  @override
  Future<void> load() async {}
}

class _TorrentFixture extends UserTorrentSourcesController {
  _TorrentFixture() : super(const FlutterSecureStorage()) {
    state = const UserTorrentSourcesState(
      loaded: true,
      manifestUrls: ['https://torrent.example.com/manifest.json'],
    );
  }
}

class _TestGateway extends AniyomiGateway {
  _TestGateway() : super(supportedPlatform: false);
  @override
  bool get enabled => true;
  @override
  void check(int generation) {}
}

class _AniFixture extends AniyomiController {
  final selection = SetupExtensionSelectionController();
  _AniFixture({
    int extensionCount = 1,
    bool mangaEnabled = false,
    bool installed = true,
  }) : super(
         gateway: _TestGateway(),
         client: AniyomiRepositoryClient(),
         storage: const FlutterSecureStorage(),
       ) {
    state = AniyomiState(
      available: true,
      repositories: [
        AniyomiRepositoryEntry(
          Uri.parse('https://ani.example.com/index.json'),
          AniyomiMediaKind.anime,
        ),
      ],
      catalog: [
        _extension('Ani source', 'en'),
        _extension('Otra fuente', 'es'),
        if (mangaEnabled)
          _extension(
            'Manga fixture',
            'en',
            packageName: 'test.manga.en',
            kind: AniyomiMediaKind.manga,
          ),
      ],
      approved: [
        if (installed)
          {
            'extensionId': 'aniyomi:anime:test.ani.en',
            'packageName': 'test.ani.en',
            'kind': 'anime',
          },
      ],
      readiness: {
        'aniyomi:anime:test.ani.en': const AniyomiReadiness(
          AniyomiReadinessStage.ready,
          sourceCount: 1,
        ),
      },
    );
    if (extensionCount > 1) {
      state = state.copyWith(
        catalog: [
          for (var i = 0; i < extensionCount; i++)
            _extension('Source $i', 'en', packageName: 'test.source$i'),
        ],
        approved: [
          for (var i = 0; i < extensionCount; i++)
            {
              'extensionId': 'aniyomi:anime:test.source$i',
              'packageName': 'test.source$i',
              'kind': 'anime',
            },
        ],
        readiness: {
          for (var i = 0; i < extensionCount; i++)
            'aniyomi:anime:test.source$i': const AniyomiReadiness(
              AniyomiReadinessStage.ready,
              sourceCount: 1,
            ),
        },
      );
    }
  }
  final approvals = <String>[];
  @override
  Future<Map<String, dynamic>> inspect(
    AniyomiRepositoryExtension extension,
  ) async => {'inspectionId': 'test-inspection', 'certificateSha256': 'a' * 64};
  @override
  Future<void> approve(String inspectionId) async =>
      approvals.add(inspectionId);
}

AniyomiRepositoryExtension _extension(
  String name,
  String language, {
  String? packageName,
  AniyomiMediaKind kind = AniyomiMediaKind.anime,
}) => AniyomiRepositoryExtension(
  kind: kind,
  packageName: packageName ?? 'test.ani.$language',
  name: name,
  versionName: '1.0',
  versionCode: 1,
  extensionLib: kind == AniyomiMediaKind.manga ? '1.4' : '14',
  apkUri: Uri.parse('https://ani.example.com/extension.apk'),
  iconUri: Uri.parse('https://ani.example.com/icon.png'),
  language: language,
  isNsfw: false,
  isTorrent: false,
  sources: const [],
);
