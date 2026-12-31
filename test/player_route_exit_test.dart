import 'dart:async';

import 'package:anime_tv/features/player/presentation/player_route_exit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final entry in ['push', 'pushReplacement', 'go', 'initial']) {
    testWidgets('released player exits safely after $entry navigation', (
      tester,
    ) async {
      final key = GlobalKey<_PlayerState>();
      final router = _router(key, initialPlayer: entry == 'initial');
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      if (entry != 'initial') {
        switch (entry) {
          case 'push':
            unawaited(router.push<void>('/player'));
          case 'pushReplacement':
            unawaited(router.pushReplacement<void>('/player'));
          case 'go':
            router.go('/player');
        }
      }
      await tester.pumpAndSettle();
      final route = ModalRoute.of(key.currentState!.context)!;
      expect(route.popDisposition, RoutePopDisposition.doNotPop);
      final exit = key.currentState!.exit(released: true);
      await tester.pumpAndSettle();
      expect(
        await exit,
        entry == 'push'
            ? ReleasedPlayerRouteExit.popped
            : ReleasedPlayerRouteExit.fallback,
      );
      expect(find.text('Closing player'), findsNothing);
      expect(
        find.text(entry == 'push' ? 'Home' : 'Show details'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pending native release cannot pop or use a fallback', (
    tester,
  ) async {
    final key = GlobalKey<_PlayerState>();
    final router = _router(key, initialPlayer: true);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(
      await key.currentState!.exit(released: false),
      ReleasedPlayerRouteExit.unsafe,
    );
    await tester.pumpAndSettle();
    expect(find.text('Closing player'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/player');
  });

  testWidgets('a covered player is removed without popping the newer dialog', (
    tester,
  ) async {
    final key = GlobalKey<_PlayerState>();
    final router = _router(key);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    unawaited(router.push<void>('/player'));
    await tester.pumpAndSettle();
    final state = key.currentState!;
    unawaited(
      showDialog<void>(
        context: state.context,
        builder: (_) => const AlertDialog(content: Text('New dialog')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      await state.exit(released: true),
      ReleasedPlayerRouteExit.removedUnderAnotherRoute,
    );
    await tester.pumpAndSettle();
    expect(find.text('New dialog'), findsOneWidget);
    Navigator.of(tester.element(find.text('New dialog'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Closing player'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a root covered by a dialog can retry after it closes', (
    tester,
  ) async {
    final key = GlobalKey<_PlayerState>();
    final router = _router(key, initialPlayer: true);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final state = key.currentState!;
    unawaited(
      showDialog<void>(
        context: state.context,
        builder: (_) => const AlertDialog(content: Text('New dialog')),
      ),
    );
    await tester.pumpAndSettle();
    expect(await state.exit(released: true), ReleasedPlayerRouteExit.blocked);
    expect(find.text('New dialog'), findsOneWidget);
    Navigator.of(tester.element(find.text('New dialog'))).pop();
    await tester.pumpAndSettle();
    final retry = state.exit(released: true);
    await tester.pumpAndSettle();
    expect(await retry, ReleasedPlayerRouteExit.fallback);
    expect(find.text('Show details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late exit from an old route never closes the new player', (
    tester,
  ) async {
    final key = GlobalKey<_PlayerState>();
    final router = _router(key, initialPlayer: true);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final context = key.currentState!.context;
    final route = ModalRoute.of(context)!;
    final navigator = Navigator.of(context);
    unawaited(router.pushReplacement<void>('/new-player'));
    await tester.pumpAndSettle();
    expect(
      await exitReleasedPlayerRoute(
        releaseCompleted: true,
        route: route,
        navigator: navigator,
        router: router,
        fallbackLocation: '/anime/100',
      ),
      ReleasedPlayerRouteExit.alreadyRemoved,
    );
    await tester.pumpAndSettle();
    expect(find.text('New player'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/new-player');
  });

  testWidgets(
    'plain Navigator root reports blocked instead of a false success',
    (tester) async {
      final key = GlobalKey<_PlayerState>();
      await tester.pumpWidget(MaterialApp(home: _Player(key: key)));
      await tester.pumpAndSettle();
      expect(
        await key.currentState!.exit(released: true),
        ReleasedPlayerRouteExit.blocked,
      );
      expect(find.text('Closing player'), findsOneWidget);
    },
  );
}

GoRouter _router(GlobalKey<_PlayerState> key, {bool initialPlayer = false}) =>
    GoRouter(
      initialLocation: initialPlayer ? '/player' : '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/player',
          builder: (_, _) => _Player(key: key),
        ),
        GoRoute(
          path: '/anime/:id',
          builder: (_, _) => const Scaffold(body: Text('Show details')),
        ),
        GoRoute(
          path: '/new-player',
          builder: (_, _) => const Scaffold(body: Text('New player')),
        ),
      ],
    );

class _Player extends StatefulWidget {
  const _Player({super.key});

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  Future<ReleasedPlayerRouteExit> exit({required bool released}) =>
      exitReleasedPlayerRoute(
        releaseCompleted: released,
        route: ModalRoute.of(context)!,
        navigator: Navigator.of(context),
        router: GoRouter.maybeOf(context),
        fallbackLocation: '/anime/100',
      );

  @override
  Widget build(BuildContext context) => const PopScope<void>(
    canPop: false,
    child: Scaffold(body: Text('Closing player')),
  );
}
