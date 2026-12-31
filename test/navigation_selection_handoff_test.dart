import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final pointer in [false, true]) {
    for (final destination in [
      TopNavigationDestination.search,
      TopNavigationDestination.discover,
      TopNavigationDestination.myList,
      TopNavigationDestination.settings,
    ]) {
      testWidgets(
        'selecting Home from ${destination.name} with ${pointer ? 'tap' : 'remote'} keeps the returned sidebar closed',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 720);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final router = GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const _NavigationPage(
                  destination: TopNavigationDestination.home,
                ),
              ),
              for (final entry in const {
                '/search': TopNavigationDestination.search,
                '/discover': TopNavigationDestination.discover,
                '/my-list': TopNavigationDestination.myList,
                '/settings/accounts': TopNavigationDestination.settings,
              }.entries)
                GoRoute(
                  path: entry.key,
                  builder: (_, _) => _NavigationPage(destination: entry.value),
                ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp.router(
                theme: AppTheme.dark,
                routerConfig: router,
              ),
            ),
          );
          await tester.pumpAndSettle();

          _navigationNode(tester, destination).requestFocus();
          await tester.pumpAndSettle();
          expect(_drawerOpacity(tester), 1);
          if (pointer) {
            await tester.tap(find.byKey(_navigationKey(destination)));
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          }
          await tester.pumpAndSettle();
          expect(find.text('${destination.name} content'), findsOneWidget);
          expect(_drawerOpacity(tester), 0);

          _navigationNode(tester, TopNavigationDestination.home).requestFocus();
          await tester.pumpAndSettle();
          expect(_drawerOpacity(tester), 1);
          if (pointer) {
            await tester.tap(find.byKey(const ValueKey('main-nav-home')));
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          }
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/');
          expect(_drawerOpacity(tester), 0);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'navigation-test-content-home',
          );

          // Closing after selection must not disable normal reopening later.
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
          await tester.pumpAndSettle();
          expect(_drawerOpacity(tester), 1);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(_drawerOpacity(tester), 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

Key _navigationKey(TopNavigationDestination destination) => ValueKey(
  'main-nav-${destination == TopNavigationDestination.myList ? 'my-list' : destination.name}',
);

FocusNode _navigationNode(
  WidgetTester tester,
  TopNavigationDestination destination,
) => tester
    .widget<FocusableActionDetector>(
      find
          .descendant(
            of: find.byKey(_navigationKey(destination)),
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    )
    .focusNode!;

double _drawerOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.byKey(const ValueKey('main-nav-expanded-label-home')),
    )
    .opacity;

class _NavigationPage extends StatefulWidget {
  const _NavigationPage({required this.destination});
  final TopNavigationDestination destination;

  @override
  State<_NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<_NavigationPage> {
  late final _contentFocus = FocusNode(
    debugLabel: 'navigation-test-content-${widget.destination.name}',
  );
  final _activeFocus = FocusNode();

  @override
  void dispose() {
    _contentFocus.dispose();
    _activeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        Center(
          child: Focus(
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _activeFocus.requestFocus();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextButton(
              autofocus: true,
              focusNode: _contentFocus,
              onPressed: () {},
              child: Text('${widget.destination.name} content'),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: HomeSideNavigation(
            preferences: const SettingsPreferences(
              loaded: true,
              expandNavigationLabelsOnFocus: true,
            ),
            activeDestination: widget.destination,
            activeFocusNode: _activeFocus,
            metrics: homeNavigationRailMetrics(NavigationChromeSize.medium),
            onExitRight: _contentFocus.requestFocus,
            onHomePressed: widget.destination == TopNavigationDestination.home
                ? () {}
                : null,
          ),
        ),
      ],
    ),
  );
}
