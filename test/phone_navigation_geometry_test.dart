import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final width in [320.0, 390.0, 752.0]) {
    testWidgets(
      'phone navigation retains button geometry after route selection at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 840);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Widget bar(TopNavigationDestination active) => Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: PhoneBottomNavigation(
              preferences: const SettingsPreferences(loaded: true),
              activeDestination: active,
            ),
          ),
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => bar(TopNavigationDestination.home),
            ),
            GoRoute(
              path: '/discover',
              builder: (_, _) => bar(TopNavigationDestination.discover),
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
        final keys = ['main-nav-home', 'main-nav-my-list', 'main-nav-discover'];
        final rects = {
          for (final key in keys)
            key: tester.getRect(find.byKey(ValueKey(key))),
        };
        final scroll = tester
            .widget<SingleChildScrollView>(
              find.byKey(const ValueKey('phone-bottom-navigation-scroll')),
            )
            .controller!;
        final offset = scroll.offset;
        await tester.tap(find.byKey(const ValueKey('main-nav-discover')));
        await tester.pumpAndSettle();
        for (final key in keys) {
          expect(tester.getRect(find.byKey(ValueKey(key))), rects[key]);
        }
        expect(
          tester
              .widget<SingleChildScrollView>(
                find.byKey(const ValueKey('phone-bottom-navigation-scroll')),
              )
              .controller!
              .offset,
          offset,
        );
        final scales = tester.widgetList<AnimatedScale>(
          find.descendant(
            of: find.byKey(const ValueKey('main-nav-discover')),
            matching: find.byType(AnimatedScale),
          ),
        );
        expect(scales, isNotEmpty);
        expect(scales.every((scale) => scale.scale == 1), isTrue);
        router.go('/');
        await tester.pumpAndSettle();
        for (final key in keys) {
          expect(tester.getRect(find.byKey(ValueKey(key))), rects[key]);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'overflowing phone strip preserves its scroll offset across routes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Widget bar(TopNavigationDestination active) => Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PhoneBottomNavigation(
            preferences: const SettingsPreferences(loaded: true),
            activeDestination: active,
          ),
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => bar(TopNavigationDestination.home),
          ),
          GoRoute(
            path: '/discover',
            builder: (_, _) => bar(TopNavigationDestination.discover),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('phone-bottom-navigation-scroll')),
          )
          .controller!;
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      final desired = scroll.position.maxScrollExtent / 2;
      scroll.jumpTo(desired);
      await tester.pumpAndSettle();
      router.go('/discover');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SingleChildScrollView>(
              find.byKey(const ValueKey('phone-bottom-navigation-scroll')),
            )
            .controller!
            .offset,
        desired,
      );
    },
  );
}
