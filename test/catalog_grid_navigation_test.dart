import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final caption in const [
    (language: 'en', enabled: true, label: '19 episodes'),
    (language: 'es', enabled: true, label: '19 episodios'),
    (language: 'en', enabled: false, label: '19 episodes'),
  ]) {
    testWidgets(
      'episode captions localize known totals only: ${caption.language}, enabled=${caption.enabled}',
      (tester) async {
        await _pumpCatalogWidget(
          tester,
          MaterialApp(
            locale: Locale(caption.language),
            supportedLocales: const [Locale('en'), Locale('es')],
            localizationsDelegates: const [
              TetoLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: CatalogGrid(
                autofocus: false,
                showEpisodeCounts: caption.enabled,
                titlePreference: TitleLanguagePreference.romaji,
                items: const [
                  AnimeSummary(
                    id: 201,
                    title: 'Known total',
                    description: '',
                    episodes: 19,
                    score: null,
                  ),
                  AnimeSummary(
                    id: 202,
                    title: 'Unknown total',
                    description: '',
                    episodes: null,
                    score: null,
                  ),
                  AnimeSummary(
                    id: 203,
                    title: 'No announced episodes',
                    description: '',
                    episodes: 0,
                    score: null,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final counts = find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              RegExp(
                r'^(?:\d+|null) (?:episodes|episodios)$',
              ).hasMatch(widget.data ?? ''),
        );
        expect(counts, caption.enabled ? findsOneWidget : findsNothing);
        expect(
          find.text(caption.label),
          caption.enabled ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final width in [640.0, 1200.0]) {
    for (final withBadges in [false, true]) {
      testWidgets(
        'poster frames stay uniform with mixed titles and badges=$withBadges at ${width}px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await _pumpCatalogWidget(
            tester,
            MaterialApp(
              home: Scaffold(
                body: CatalogGrid(
                  autofocus: false,
                  items: const [
                    AnimeSummary(
                      id: 101,
                      title: 'Short',
                      description: '',
                      episodes: 12,
                      score: 8,
                      status: 'FINISHED',
                    ),
                    AnimeSummary(
                      id: 102,
                      title:
                          'A much longer anime title that wraps onto two lines',
                      description: '',
                      episodes: 24,
                      score: null,
                      status: 'RELEASING',
                    ),
                    AnimeSummary(
                      id: 103,
                      title: 'Medium length title',
                      description: '',
                      episodes: 1,
                      score: 9,
                    ),
                  ],
                  titlePreference: TitleLanguagePreference.romaji,
                  showEpisodeCounts: true,
                  itemBadgeText: withBadges
                      ? (anime) =>
                            anime.id == 102 ? '#2 · Movie · Sequel' : null
                      : null,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('12 episodes'), findsOneWidget);
          expect(
            find.text('24 episodes'),
            withBadges ? findsNothing : findsOneWidget,
          );
          expect(find.text('1 episodes'), findsOneWidget);
          expect(find.text('null episodes'), findsNothing);
          final artworks = find.byType(NetworkArtwork);
          expect(artworks, findsNWidgets(3));
          final sizes = [
            for (var index = 0; index < 3; index++)
              tester.getSize(artworks.at(index)),
          ];
          for (final size in sizes.skip(1)) {
            expect(size.width, closeTo(sizes.first.width, .01));
            expect(size.height, closeTo(sizes.first.height, .01));
          }
          final bottoms = [
            for (var index = 0; index < 3; index++)
              tester.getBottomLeft(artworks.at(index)).dy,
          ];
          expect(bottoms[1], closeTo(bottoms.first, .01));
          expect(bottoms[2], closeTo(bottoms.first, .01));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  final items = [
    for (var index = 0; index < 5; index++)
      AnimeSummary(
        id: index + 1,
        title: 'Boundary result ${index + 1}',
        description: '',
        episodes: 12,
        score: 8,
      ),
  ];

  for (final testCase in const [
    (width: 168.0, expectedIndex: 1, expectedColumns: 1),
    (width: 169.0, expectedIndex: 2, expectedColumns: 2),
  ]) {
    testWidgets('D-pad rows match the max-extent sliver at '
        '${testCase.width}px (${testCase.expectedColumns} columns)', (
      tester,
    ) async {
      await _pumpCatalogWidget(
        tester,
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: testCase.width,
                height: 700,
                child: CatalogGrid(
                  items: items,
                  titlePreference: TitleLanguagePreference.romaji,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'catalog.result.0',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'catalog.result.${testCase.expectedIndex}',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('held horizontal input is throttled without leaking traversal', (
    tester,
  ) async {
    await _pumpCatalogWidget(
      tester,
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 700,
            child: CatalogGrid(
              items: [
                ...items,
                for (var index = 5; index < 12; index++)
                  AnimeSummary(
                    id: index + 1,
                    title: 'Repeat result ${index + 1}',
                    description: '',
                    episodes: 12,
                    score: 8,
                  ),
              ],
              titlePreference: TitleLanguagePreference.romaji,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.1');

    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.1');

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.2');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning from details restores the exact catalog card', (
    tester,
  ) async {
    late final GoRouter router;
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SizedBox(
              width: 640,
              height: 700,
              child: CatalogGrid(
                items: items,
                titlePreference: TitleLanguagePreference.romaji,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/anime/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Details ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await _pumpCatalogWidget(tester, MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.1');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Details 2'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reordered result keeps focus on the same media identity', (
    tester,
  ) async {
    final hostKey = GlobalKey<_DynamicCatalogHostState>();
    await _pumpCatalogWidget(
      tester,
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 700,
            child: _DynamicCatalogHost(key: hostKey, initialItems: items),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.2');

    hostKey.currentState!.replaceItems([
      items[2],
      items[0],
      items[1],
      items[3],
      items[4],
    ]);
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.0');
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a result shrink focuses the nearest surviving card', (
    tester,
  ) async {
    final hostKey = GlobalKey<_DynamicCatalogHostState>();
    await _pumpCatalogWidget(
      tester,
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 700,
            child: _DynamicCatalogHost(key: hostKey, initialItems: items),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.4');

    hostKey.currentState!.replaceItems(items.take(2).toList());
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'catalog.result.1');
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);
    expect(tester.takeException(), isNull);
  });
}

// Poster audio/metadata overlays consume the same app providers as production.
Future<void> _pumpCatalogWidget(WidgetTester tester, Widget child) =>
    tester.pumpWidget(ProviderScope(child: child));

class _DynamicCatalogHost extends StatefulWidget {
  const _DynamicCatalogHost({required this.initialItems, super.key});

  final List<AnimeSummary> initialItems;

  @override
  State<_DynamicCatalogHost> createState() => _DynamicCatalogHostState();
}

class _DynamicCatalogHostState extends State<_DynamicCatalogHost> {
  late List<AnimeSummary> items = widget.initialItems;

  void replaceItems(List<AnimeSummary> value) {
    setState(() => items = value);
  }

  @override
  Widget build(BuildContext context) => CatalogGrid(
    items: items,
    titlePreference: TitleLanguagePreference.romaji,
  );
}
