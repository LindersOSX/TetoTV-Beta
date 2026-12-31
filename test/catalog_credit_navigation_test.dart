import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_collection_screen.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/catalog/presentation/character_details_screen.dart';
import 'package:anime_tv/features/catalog/presentation/credits_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/catalog_credits_capture.dart';

void main() {
  setUpAll(loadCreditsCaptureFonts);
  for (final link in [
    (key: 'studio-71', path: '/studio/71', title: 'Studio & Co'),
    (key: 'staff-81', path: '/staff/81', title: 'Test Director'),
    (key: 'voice-7-82', path: '/staff/82', title: 'Test Voice Actor'),
    (key: 'character-7', path: '/character/7', title: 'Test Character'),
    (key: 'character-8', path: '/character/8', title: 'Unvoiced Character'),
  ]) {
    testWidgets(
      '${link.key} opens its own page with remote Select and restores focus on Back',
      (tester) async {
        final router = await _pump(tester);
        final finder = find.byKey(ValueKey(link.key));
        final node = _focusNode(tester, finder);
        node.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          link.path,
        );
        expect(find.text(link.title), findsOneWidget);
        if (link.path.startsWith('/staff')) {
          expect(find.text('Voice or production credit'), findsOneWidget);
        }
        await tester.tap(find.byType(TetoBackButton));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/credits',
        );
        expect(node.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Down from character highlights its voice actor, not another character',
    (tester) async {
      await _pump(tester);
      _focusNode(
        tester,
        find.byKey(const ValueKey('character-7')),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        _focusNode(tester, find.byKey(const ValueKey('voice-7-82'))).hasFocus,
        isTrue,
      );
    },
  );

  testWidgets(
    'character profile shows basic facts and hides spoilers until selected',
    (tester) async {
      await _pump(tester, initial: '/character/7');
      expect(find.text('27'), findsOneWidget);
      expect(find.text('June 26'), findsOneWidget);
      expect(find.text('Public biography.'), findsOneWidget);
      expect(find.textContaining('Hidden ending.'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('character-spoilers')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hidden ending.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('character-spoilers')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hidden ending.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(360, 640),
    const Size(1280, 720),
    const Size(960, 540),
  ]) {
    for (final initial in ['/credits', '/character/7', '/staff/82']) {
      testWidgets(
        '$initial fits ${size.width}x${size.height} with larger text',
        (tester) async {
          await _pump(tester, size: size, initial: initial, textScale: 1.3);
        },
      );
    }
  }

  testWidgets('birthday locale loads bundled date data without a year', (
    tester,
  ) async {
    await _pump(tester, initial: '/character/7', locale: const Locale('es'));
    expect(find.text('26 de junio'), findsOneWidget);
    expect(find.textContaining('2000'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing character biography has a clean empty state', (
    tester,
  ) async {
    await _pump(tester, initial: '/character/8');
    expect(find.text('No biography available yet.'), findsOneWidget);
    expect(find.text('Age'), findsNothing);
    expect(find.text('Show spoilers'), findsNothing);
  });

  testWidgets(
    'character lookup failure offers retry and never exposes raw errors',
    (tester) async {
      final client = _CreditsClient()..failCharacter = true;
      await _pump(tester, initial: '/character/7', client: client);
      expect(find.text('Could not load character'), findsOneWidget);
      expect(find.textContaining('private upstream details'), findsNothing);
      client.failCharacter = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Test Character'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('load more merges duplicate credits and opens anime details', (
    tester,
  ) async {
    final client = _CreditsClient();
    final router = await _pump(tester, initial: '/staff/82', client: client);
    await tester.tap(find.byKey(const ValueKey('credits-load-more')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CatalogGrid>(find.byType(CatalogGrid))
          .items
          .map((anime) => anime.id),
      [101, 102],
    );
    expect(find.text('Load more'), findsNothing);
    expect(client.requestedPages, [1, 2]);
    await tester.tap(find.text('Another credit'));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/anime/102',
    );
  });

  testWidgets('pagination failure preserves shows and retries the same page', (
    tester,
  ) async {
    final client = _CreditsClient()..failNextPage = true;
    await _pump(tester, initial: '/staff/82', client: client);
    await tester.tap(find.byKey(const ValueKey('credits-load-more')));
    await tester.pumpAndSettle();
    expect(find.text('Voice or production credit'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    client.failNextPage = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(client.requestedPages, [1, 2, 2]);
    expect(find.text('Another credit'), findsOneWidget);
  });

  testWidgets('leaving during load more does not update a disposed screen', (
    tester,
  ) async {
    final pending = Completer<CatalogCreditsPage>();
    final client = _CreditsClient()..pendingPage = pending;
    await _pump(tester, initial: '/staff/82', client: client);
    await tester.tap(find.byKey(const ValueKey('credits-load-more')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete(const CatalogCreditsPage(items: []));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote traversal scrolls through cast rows into staff', (
    tester,
  ) async {
    await _pump(
      tester,
      anime: AnimeSummary(
        id: 77,
        title: 'Long credits',
        description: '',
        episodes: 12,
        score: null,
        characters: [
          for (var id = 1; id <= 12; id++)
            AnimeCharacter(
              id: id,
              name: 'Character $id',
              role: 'MAIN',
              voiceActor: AnimePerson(id: 80 + id, name: 'Voice $id'),
            ),
        ],
        staff: const [AnimePerson(id: 200, name: 'Director at the bottom')],
      ),
      size: const Size(960, 540),
    );
    _focusNode(
      tester,
      find.byKey(const ValueKey('character-1')),
    ).requestFocus();
    await tester.pump();
    for (var step = 0; step < 20; step++) {
      if (_focusNode(
        tester,
        find.byKey(const ValueKey('staff-200')),
      ).hasFocus) {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      _focusNode(tester, find.byKey(const ValueKey('staff-200'))).hasFocus,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('staff-200')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'long character biography opens the remote-readable description panel',
    (tester) async {
      final client = _CreditsClient()
        ..profileOverride = CatalogCharacterDetails(
          id: 7,
          name: 'Test Character',
          description: List.filled(
            40,
            'A short piece of basic character information.',
          ).join('\n'),
        );
      await _pump(tester, initial: '/character/7', client: client);
      final arrow = find.byKey(const ValueKey('synopsis-expand'));
      tester.widget<TvFocusable>(arrow).focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('synopsis-reader-panel')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('synopsis-reader-panel')), findsNothing);
      expect(tester.widget<TvFocusable>(arrow).focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('credits visual snapshots', (tester) async {
    if (!captureCreditsUi) return;
    for (final shot in [
      (initial: '/credits', size: const Size(1280, 720), name: 'cast-tv'),
      (
        initial: '/character/7',
        size: const Size(1280, 720),
        name: 'character-tv',
      ),
      (
        initial: '/character/7',
        size: const Size(390, 844),
        name: 'character-phone',
      ),
    ]) {
      await _pump(tester, initial: shot.initial, size: shot.size);
      await captureCreditsWidget(tester, shot.name);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}

FocusNode _focusNode(WidgetTester tester, Finder parent) => tester
    .widget<TvFocusable>(
      find.descendant(of: parent, matching: find.byType(TvFocusable)),
    )
    .focusNode!;

Future<GoRouter> _pump(
  WidgetTester tester, {
  String initial = '/credits',
  Size size = const Size(1280, 720),
  double textScale = 1,
  Locale locale = const Locale('en'),
  _CreditsClient? client,
  AnimeSummary? anime,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/credits',
        builder: (_, _) => const CreditsScreen(mediaId: 77),
      ),
      GoRoute(
        path: '/character/:id',
        builder: (_, state) => CharacterDetailsScreen(
          characterId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/staff/:id',
        builder: (_, state) => CatalogCollectionScreen(
          id: int.parse(state.pathParameters['id']!),
          name: state.uri.queryParameters['name'] ?? 'Test Voice Actor',
          type: CatalogCollectionType.staff,
        ),
      ),
      GoRoute(
        path: '/studio/:id',
        builder: (_, state) => CatalogCollectionScreen(
          id: int.parse(state.pathParameters['id']!),
          name: state.uri.queryParameters['name'] ?? 'Studio',
          type: CatalogCollectionType.studio,
        ),
      ),
      GoRoute(
        path: '/anime/:id',
        builder: (_, state) =>
            Scaffold(body: Text('Anime ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogClientProvider.overrideWithValue(client ?? _CreditsClient()),
        animeDetailsProvider(77).overrideWith(
          (_) async =>
              anime ??
              const AnimeSummary(
                id: 77,
                title: 'Example anime',
                description: '',
                episodes: null,
                score: null,
                studios: [AnimeStudio(id: 71, name: 'Studio & Co')],
                staff: [AnimePerson(id: 81, name: 'Test Director')],
                characters: [
                  AnimeCharacter(
                    id: 7,
                    name: 'Test Character',
                    role: 'MAIN',
                    voiceActor: AnimePerson(id: 82, name: 'Test Voice Actor'),
                  ),
                  AnimeCharacter(
                    id: 8,
                    name: 'Unvoiced Character',
                    role: 'SUPPORTING',
                  ),
                ],
              ),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark,
        routerConfig: router,
        locale: locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => RepaintBoundary(
          key: const ValueKey('credits-capture'),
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
  await tester.pumpAndSettle();
  return router;
}

class _CreditsClient extends AniListCatalogClient {
  CatalogCharacterDetails? profileOverride;
  bool failCharacter = false;
  bool failNextPage = false;
  final requestedPages = <int>[];
  Completer<CatalogCreditsPage>? pendingPage;

  @override
  Future<CatalogCharacterDetails> characterDetails(int id) async {
    if (failCharacter) throw StateError('private upstream details');
    if (profileOverride != null) return profileOverride!;
    return id == 8
        ? const CatalogCharacterDetails(id: 8, name: 'Unvoiced Character')
        : const CatalogCharacterDetails(
            id: 7,
            name: 'Test Character',
            age: '27',
            gender: 'Male',
            birthMonth: 6,
            birthDay: 26,
            description: 'Public biography.\n~!Hidden ending.!~',
          );
  }

  @override
  Future<CatalogCreditsPage> staffAnimePage(int staffId, {int page = 1}) async {
    requestedPages.add(page);
    if (page > 1 && pendingPage != null) return pendingPage!.future;
    if (page > 1 && failNextPage) throw StateError('private upstream details');
    return CatalogCreditsPage(
      items: [
        const AnimeSummary(
          id: 101,
          title: 'Voice or production credit',
          description: '',
          episodes: null,
          score: null,
        ),
        if (page > 1)
          const AnimeSummary(
            id: 102,
            title: 'Another credit',
            description: '',
            episodes: null,
            score: null,
          ),
      ],
      hasNextPage: page == 1,
    );
  }

  @override
  Future<CatalogCreditsPage> studioAnimePage(
    int studioId, {
    int page = 1,
  }) async => const CatalogCreditsPage(
    items: [
      AnimeSummary(
        id: 103,
        title: 'Studio production',
        description: '',
        episodes: null,
        score: null,
      ),
    ],
  );
}
