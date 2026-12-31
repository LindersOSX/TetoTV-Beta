import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/anime_details_screen.dart';
import 'package:anime_tv/features/player/presentation/player_route_exit.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final entry in [
    'initial',
    'go',
    'pushReplacement',
    'push',
    'released-player-root',
  ]) {
    for (final input in ['arrow', 'system-back']) {
      testWidgets('details Back works after $entry using $input', (
        tester,
      ) async {
        _setViewport(tester);
        ReleasedPlayerRouteExit? exitResult;
        final router = _router(
          initialLocation: entry == 'initial'
              ? '/anime/57'
              : entry == 'released-player-root'
              ? '/player'
              : '/search',
          onPlayerExit: (result) => exitResult = result,
        );
        addTearDown(router.dispose);
        await _pumpApp(tester, router);
        switch (entry) {
          case 'go':
            router.go('/anime/57');
          case 'pushReplacement':
            unawaited(router.pushReplacement<void>('/anime/57'));
          case 'push':
            unawaited(router.push<void>('/anime/57'));
          case 'released-player-root':
            await tester.tap(find.text('Finish native cleanup'));
        }
        await tester.pumpAndSettle();
        if (entry == 'released-player-root') {
          expect(exitResult, ReleasedPlayerRouteExit.fallback);
          expect(find.text('Closing player'), findsNothing);
        }
        expect(find.byType(AnimeDetailsScreen), findsOneWidget);
        expect(router.canPop(), entry == 'push');
        await _back(tester, input);
        expect(find.byType(AnimeDetailsScreen), findsNothing);
        expect(
          find.text(entry == 'push' ? 'Search catalog' : 'Home catalog'),
          findsOneWidget,
        );
        expect(
          router.routeInformationProvider.value.uri.path,
          entry == 'push' ? '/search' : '/',
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('mobile details Back also handles an initial details route', (
    tester,
  ) async {
    _setViewport(tester, size: const Size(390, 844));
    final router = _router();
    addTearDown(router.dispose);
    await _pumpApp(tester, router, television: false);
    await tester.tap(find.byType(TetoBackButton));
    await tester.pumpAndSettle();
    expect(find.text('Home catalog'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final input in ['arrow', 'system-back']) {
    testWidgets('failed details load can return from a root route by $input', (
      tester,
    ) async {
      _setViewport(tester);
      final router = _router();
      addTearDown(router.dispose);
      await _pumpApp(
        tester,
        router,
        loadDetails: () async => throw StateError('Catalog unavailable'),
      );
      expect(find.text('Could not load anime'), findsOneWidget);
      await _back(tester, input);
      expect(find.text('Home catalog'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Back during a pending root details load returns to catalog', (
    tester,
  ) async {
    _setViewport(tester);
    final pending = Completer<AnimeSummary>();
    final router = _router();
    addTearDown(router.dispose);
    await _pumpApp(
      tester,
      router,
      loadDetails: () => pending.future,
      settle: false,
    );
    await _back(tester, 'system-back');
    expect(find.text('Home catalog'), findsOneWidget);
    pending.complete(_anime);
    await tester.pumpAndSettle();
    expect(find.byType(AnimeDetailsScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back closes browser and its number pad before root details', (
    tester,
  ) async {
    _setViewport(tester);
    final router = _router();
    addTearDown(router.dispose);
    await _pumpApp(tester, router);
    await tester.tap(find.byKey(const ValueKey('episode-browser-prompt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('episode-manual-selector')));
    await tester.pumpAndSettle();
    expect(find.byType(TvKeyboardDialog), findsOneWidget);
    await _back(tester, 'system-back');
    expect(find.byType(TvKeyboardDialog), findsNothing);
    expect(find.byKey(const ValueKey('episode-browser-page')), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/anime/57');
    await _back(tester, 'system-back');
    expect(find.byKey(const ValueKey('episode-browser-page')), findsNothing);
    expect(find.byType(AnimeDetailsScreen), findsOneWidget);
    final browseFocus = tester
        .widget<FocusableActionDetector>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('episode-browser-prompt')),
                matching: find.byType(FocusableActionDetector),
              )
              .first,
        )
        .focusNode;
    expect(browseFocus?.hasFocus, isTrue);
    await _back(tester, 'arrow');
    expect(find.text('Home catalog'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More Info dismissal does not exit initial details', (
    tester,
  ) async {
    _setViewport(tester);
    final router = _router();
    addTearDown(router.dispose);
    await _pumpApp(tester, router);
    await tester.tap(find.byKey(const ValueKey('anime-details-more')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('anime-details-more-menu')),
      findsOneWidget,
    );
    await _back(tester, 'system-back');
    expect(find.byKey(const ValueKey('anime-details-more-menu')), findsNothing);
    expect(find.byType(AnimeDetailsScreen), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/anime/57');
    await _back(tester, 'system-back');
    expect(find.text('Home catalog'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late details Back never closes a newer dialog', (tester) async {
    _setViewport(tester);
    final router = _router();
    addTearDown(router.dispose);
    await _pumpApp(tester, router);
    final oldBack = tester.widget<TetoBackButton>(find.byType(TetoBackButton));
    final context = tester.element(find.byType(AnimeDetailsScreen));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(content: Text('Newer dialog')),
      ),
    );
    await tester.pumpAndSettle();
    oldBack.onPressed!();
    await tester.pumpAndSettle();
    expect(find.text('Newer dialog'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/anime/57');
    await _back(tester, 'system-back');
    await _back(tester, 'arrow');
    expect(find.text('Home catalog'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

const _anime = AnimeSummary(
  id: 57,
  title: 'Party navigation test',
  description: '',
  episodes: 12,
  score: null,
  staff: [AnimePerson(id: 1, name: 'Director')],
);

void _setViewport(WidgetTester tester, {Size size = const Size(960, 540)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

GoRouter _router({
  String initialLocation = '/anime/57',
  ValueChanged<ReleasedPlayerRouteExit>? onPlayerExit,
}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const Scaffold(body: Text('Home catalog')),
    ),
    GoRoute(
      path: '/search',
      builder: (_, _) => const Scaffold(body: Text('Search catalog')),
    ),
    GoRoute(
      path: '/anime/:id',
      builder: (_, _) => const AnimeDetailsScreen(animeId: 57),
    ),
    GoRoute(
      path: '/player',
      builder: (context, _) => PopScope<void>(
        canPop: false,
        child: Scaffold(
          body: Column(
            children: [
              const Text('Closing player'),
              TextButton(
                onPressed: () => unawaited(
                  exitReleasedPlayerRoute(
                    releaseCompleted: true,
                    route: ModalRoute.of(context)!,
                    navigator: Navigator.of(context),
                    router: GoRouter.of(context),
                    fallbackLocation: '/anime/57',
                  ).then((result) => onPlayerExit?.call(result)),
                ),
                child: const Text('Finish native cleanup'),
              ),
            ],
          ),
        ),
      ),
    ),
  ],
);

Future<void> _pumpApp(
  WidgetTester tester,
  GoRouter router, {
  bool television = true,
  Future<AnimeSummary> Function()? loadDetails,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isTelevisionProvider.overrideWithValue(television),
        animeDetailsProvider.overrideWith(
          (_, _) => loadDetails?.call() ?? Future.value(_anime),
        ),
        trackingHomeProvider.overrideWith(
          (_) async => const TrackingHomeData(
            watching: [],
            planToWatch: [],
            completed: [],
          ),
        ),
        settingsPreferencesProvider.overrideWith((_) => _LoadedPreferences()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _back(WidgetTester tester, String input) async {
  if (input == 'arrow') {
    tester
        .widget<TetoBackButton>(find.byType(TetoBackButton))
        .focusNode
        ?.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  } else {
    await tester.binding.handlePopRoute();
  }
  await tester.pumpAndSettle();
}

class _LoadedPreferences extends SettingsPreferencesController {
  _LoadedPreferences() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(
      loaded: true,
      debridStreamsEnabled: false,
      webStreamsEnabled: false,
    );
  }

  @override
  Future<void> load() async {}
}
