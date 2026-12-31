import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/catalog/application/anime_title_logo_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/home/presentation/home_screen.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final realHome in [false, true]) {
    for (final pointer in [false, true]) {
      testWidgets(
        'Settings receives remote focus after ${pointer ? 'pointer' : 'remote'} rail selection from ${realHome ? 'real' : 'minimal'} Home',
        (tester) async {
          FlutterSecureStorage.setMockInitialValues({
            initialSetupCompletedStorageKey: 'true',
          });
          tester.view.physicalSize = const Size(960, 540);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final router = GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) =>
                    realHome ? const HomeScreen() : const _Home(),
              ),
              GoRoute(
                path: '/settings/accounts',
                builder: (_, _) => const AccountsScreen(),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isTelevisionProvider.overrideWith((_) => true),
                settingsPreferencesProvider.overrideWith(
                  (_) => _Preferences(useBuiltInKeyboard: !pointer),
                ),
                trendingAnimeProvider.overrideWith(
                  (_) async => const [
                    AnimeSummary(
                      id: 9253,
                      title: 'Steins;Gate',
                      description: '',
                      episodes: 24,
                      score: 9,
                    ),
                  ],
                ),
                seasonalAnimeProvider.overrideWith((_) async => const []),
                animeTitleLogoProvider.overrideWith((_, _) async => null),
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
              child: MaterialApp.router(
                theme: AppTheme.dark,
                routerConfig: router,
                builder: (_, child) => TvShortcuts(child: child!),
              ),
            ),
          );
          await tester.pumpAndSettle();
          _navigationNode(tester, 'settings').requestFocus();
          await tester.pumpAndSettle();
          if (pointer) {
            await tester.tap(find.byKey(const ValueKey('main-nav-settings')));
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.select);
          }
          await tester.pumpAndSettle();
          expect(find.byType(AccountsScreen), findsOneWidget);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.appearance',
          );
          // A route/platform focus reset must not leave Settings on a scope
          // with no highlighted control. Autofocus has already run by now.
          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.appearance',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.settings-section.theme-display',
          );
          final sectionHeader = find.byKey(
            const ValueKey('settings-section-toggle-theme-display'),
          );
          tester
              .widget<FocusableActionDetector>(
                find.descendant(
                  of: sectionHeader,
                  matching: find.byType(FocusableActionDetector),
                ),
              )
              .onShowHoverHighlight!(true);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.customization.first',
          );
          final headerRing = tester.widget<AnimatedContainer>(
            find.descendant(
              of: sectionHeader,
              matching: find.byType(AnimatedContainer),
            ),
          );
          expect(
            (headerRing.foregroundDecoration! as BoxDecoration)
                .border!
                .top
                .color,
            Colors.transparent,
            reason: 'An expanded section must not retain a stale hover ring.',
          );
          // The nested settings list can also be left on an empty scope.
          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.appearance',
          );
          for (var move = 0; move < 2; move++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pumpAndSettle();
          }
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.customization.first',
          );

          final dialogFocus = FocusNode(debugLabel: 'settings-test.dialog');
          addTearDown(dialogFocus.dispose);
          final settingsContext = tester.element(find.byType(AccountsScreen));
          final dialog = showDialog<void>(
            context: settingsContext,
            builder: (context) => AlertDialog(
              content: TextButton(
                autofocus: true,
                focusNode: dialogFocus,
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close test dialog'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(dialogFocus.hasPrimaryFocus, isTrue);
          dialogFocus.unfocus();
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            isNot(startsWith('accounts.')),
            reason: 'Settings recovery must never take focus from a dialog.',
          );
          dialogFocus.requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          await dialog;
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.customization.first',
          );

          // The original sidebar fix must still survive returning to Home.
          _navigationNode(tester, 'home').requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/');
          if (!realHome) {
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'home.content',
            );
          }
          expect(
            tester
                .widget<AnimatedOpacity>(
                  find.byKey(const ValueKey('main-nav-expanded-label-home')),
                )
                .opacity,
            0,
          );

          _navigationNode(tester, 'settings').requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.appearance',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.playback',
          );
          // Unrelated rebuilds cannot reset an intentional selection.
          final container = ProviderScope.containerOf(
            tester.element(find.byType(AccountsScreen)),
          );
          await container
              .read(settingsPreferencesProvider.notifier)
              .setNavigationSounds(false);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.playback',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

FocusNode _navigationNode(WidgetTester tester, String destination) => tester
    .widget<FocusableActionDetector>(
      find
          .descendant(
            of: find.byKey(ValueKey('main-nav-$destination')),
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    )
    .focusNode!;

class _Preferences extends SettingsPreferencesController {
  _Preferences({required bool useBuiltInKeyboard})
    : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      loaded: true,
      useBuiltInKeyboard: useBuiltInKeyboard,
    );
  }

  @override
  Future<void> load() async {}
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  final _content = FocusNode(debugLabel: 'home.content');

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        Center(
          child: TextButton(
            autofocus: true,
            focusNode: _content,
            onPressed: () {},
            child: const Text('Home content'),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: HomeSideNavigation(
            preferences: const SettingsPreferences(loaded: true),
            activeDestination: TopNavigationDestination.home,
            metrics: homeNavigationRailMetrics(NavigationChromeSize.medium),
            onExitRight: _content.requestFocus,
          ),
        ),
      ],
    ),
  );
}
