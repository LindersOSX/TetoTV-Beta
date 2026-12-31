import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/application/season_download_controller.dart';
import 'package:anime_tv/features/downloads/application/season_download_source_resolver.dart';
import 'package:anime_tv/features/downloads/data/dio_download_transfer_client.dart';
import 'package:anime_tv/features/downloads/data/download_repository.dart';
import 'package:anime_tv/features/downloads/data/offline_download_storage.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/downloads/domain/season_download_plan.dart';
import 'package:anime_tv/features/downloads/presentation/download_manager_screen.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _captureDownloads = bool.fromEnvironment('TETOTV_DOWNLOADS_VISUAL_QA');

void main() {
  setUpAll(() async {
    if (!_captureDownloads) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'TetoDownloadsQA',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final size in [
    const Size(390, 844),
    const Size(960, 540),
    const Size(1920, 1080),
  ]) {
    testWidgets(
      'Windows folder toolbar fits $size',
      (tester) async {
        await _pumpDownloads(tester, size: size);
        expect(
          find.byKey(const ValueKey('downloads-directory')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'search filters Local and Debrid independently without reloading history',
    (tester) async {
      var loads = 0;
      final controller = _SeededDownloadsController([
        _job('one', 'Chainsaw Man', quality: '1080P'),
        _job('two', 'DAN DA DAN', quality: '2160P'),
      ]);
      await _pumpDownloads(
        tester,
        manager: controller,
        onDebridLoad: () => loads++,
        entries: [
          const DebridDownloadEntry(
            DebridAccountHistoryItem(
              id: 'one',
              name: '[Group] Chainsaw.Man.S01.1080P',
              service: DebridService.torBox,
              ready: false,
            ),
            'account',
          ),
          const DebridDownloadEntry(
            DebridAccountHistoryItem(
              id: 'two',
              name: 'DAN.DA.DAN.2160P',
              service: DebridService.torBox,
              ready: false,
            ),
            'account',
          ),
        ],
      );
      TvTextInput field() =>
          tester.widget(find.byKey(const ValueKey('downloads-search')));
      field().controller.text = 'CHAINSAW man 1080p';
      await tester.pumpAndSettle();
      expect(find.text('Chainsaw Man • Episode 1'), findsOneWidget);
      expect(find.text('DAN DA DAN • Episode 1'), findsNothing);
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(controller.resumed, ['one']);
      field().controller.text = 'none';
      await tester.pumpAndSettle();
      expect(find.text('No downloads match your search.'), findsOneWidget);
      expect(find.text('No offline episodes yet'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
      await tester.pumpAndSettle();
      expect(field().controller.text, isEmpty);
      field().controller.text = 'dan 2160p';
      await tester.pumpAndSettle();
      expect(find.text('DAN.DA.DAN.2160P'), findsOneWidget);
      expect(find.textContaining('[Group]'), findsNothing);
      field().controller.text = 'missing';
      await tester.pumpAndSettle();
      expect(find.text('No downloads match your search.'), findsOneWidget);
      expect(find.textContaining('Connect a Debrid account'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('downloads-clear-search')));
      await tester.pumpAndSettle();
      expect(find.textContaining('[Group]'), findsOneWidget);
      expect(loads, 1);
      await tester.tap(find.byKey(const ValueKey('downloads-local-tab')));
      await tester.pumpAndSettle();
      expect(field().controller.text, 'none');
      await tester.tap(find.byKey(const ValueKey('downloads-clear-search')));
      await tester.pumpAndSettle();
      expect(find.text('DAN DA DAN • Episode 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tap changes only this visit; touch hold saves default for next visit',
    (tester) async {
      final settings = _EnabledDownloadsSettingsController();
      await _pumpDownloads(tester, settings: settings);
      final debrid = find.byKey(const ValueKey('downloads-debrid-tab'));
      await tester.tap(debrid);
      await tester.pumpAndSettle();
      expect(settings.state.defaultDownloadsView, DownloadsView.local);
      await tester.longPress(debrid);
      await tester.pumpAndSettle();
      expect(settings.state.defaultDownloadsView, DownloadsView.debrid);
      expect(
        await const FlutterSecureStorage().read(key: 'downloads_default_view'),
        'debrid',
      );
      expect(
        find.descendant(of: debrid, matching: find.text('Default')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      final restored = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );
      await restored.load();
      await _pumpDownloads(tester, settings: restored);
      await tester.pumpAndSettle();
      expect(find.textContaining('Connect a Debrid account'), findsOneWidget);
      expect(find.text('No offline episodes yet'), findsNothing);
      await tester.longPress(find.byKey(const ValueKey('downloads-local-tab')));
      await tester.pumpAndSettle();
      expect(restored.state.defaultDownloadsView, DownloadsView.local);
      expect(find.text('No offline episodes yet'), findsOneWidget);
    },
  );

  testWidgets(
    'remote hold saves default once and empty Debrid Down stays on the tab',
    (tester) async {
      final settings = _EnabledDownloadsSettingsController();
      await _pumpDownloads(
        tester,
        settings: settings,
        jobs: [_job('one', 'One')],
      );
      final tab = tester.widget<FocusableActionDetector>(
        find.descendant(
          of: find.byKey(const ValueKey('downloads-debrid-tab')),
          matching: find.byType(FocusableActionDetector),
        ),
      );
      tab.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 700));
      expect(settings.state.defaultDownloadsView, DownloadsView.local);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(settings.state.defaultDownloadsView, DownloadsView.debrid);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'downloads.debrid',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'downloads.refresh',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'downloads.search',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final configuration in [
    (size: const Size(960, 540), television: true, compact: false),
    (size: const Size(800, 600), television: true, compact: true),
    (size: const Size(400, 700), television: false, compact: false),
  ]) {
    for (final builtInKeyboard in [true, false]) {
      testWidgets(
        'Downloads explicit toolbar navigation $configuration, built-in=$builtInKeyboard',
        (tester) async {
          await _pumpDownloads(
            tester,
            size: configuration.size,
            television: configuration.television,
            settings: _EnabledDownloadsSettingsController(
              homeLayout: configuration.compact
                  ? HomeLayout.compact
                  : HomeLayout.cinematic,
              useBuiltInKeyboard: builtInKeyboard,
            ),
          );
          await _focusControl(tester, 'downloads-refresh');
          await _pressDirection(tester, LogicalKeyboardKey.arrowDown);
          expect(_focusedLabel, 'downloads.search');
          await _pressDirection(tester, LogicalKeyboardKey.arrowLeft);
          expect(_focusedLabel, 'downloads.debrid');
          await _pressDirection(tester, LogicalKeyboardKey.arrowLeft);
          expect(_focusedLabel, 'downloads.local');
          await _pressDirection(tester, LogicalKeyboardKey.arrowLeft);
          expect(
            _focusedLabel,
            configuration.compact
                ? 'downloads.navigation'
                : 'top-level.active-navigation',
          );
          await _focusControl(tester, 'downloads-local-tab');
          await _pressDirection(tester, LogicalKeyboardKey.arrowRight);
          expect(_focusedLabel, 'downloads.debrid');
          await _pressDirection(tester, LogicalKeyboardKey.arrowRight);
          expect(_focusedLabel, 'downloads.search');
          await _pressDirection(tester, LogicalKeyboardKey.arrowUp);
          expect(_focusedLabel, 'downloads.refresh');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final debrid in [false, true]) {
    testWidgets(
      'Down from every toolbar control enters first download ($debrid)',
      (tester) async {
        final manager = _SeededDownloadsController([_job('first', 'First')]);
        await _pumpDownloads(
          tester,
          television: true,
          manager: manager,
          // A season Cancel action must not replace the first downloaded item.
          season: const SeasonDownloadState(
            phase: SeasonDownloadPhase.running,
            total: 2,
            processed: 1,
          ),
          entries: [_debridEntry('first')],
        );
        if (debrid) {
          await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
          await tester.pumpAndSettle();
        }
        for (final key in _toolbarContentExits) {
          await _focusControl(tester, key);
          await _pressDirection(tester, LogicalKeyboardKey.arrowDown);
          expect(_focusedLabel, 'downloads.content.first', reason: key);
          await _pressDirection(tester, LogicalKeyboardKey.arrowUp);
          expect(_focusedLabel, 'downloads.search');
        }
        expect(manager.resumed, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Down returns to lazy first download after scrolling ($debrid)',
      (tester) async {
        await _pumpDownloads(
          tester,
          television: true,
          jobs: List.generate(50, (i) => _job('$i', 'Show $i')),
          entries: List.generate(50, (i) => _debridEntry('$i')),
        );
        if (debrid) {
          await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
          await tester.pumpAndSettle();
        }
        final first = find.byKey(
          ValueKey(debrid ? 'debrid-download:torbox:0' : 'local-download:0'),
        );
        await tester.drag(find.byType(ListView), const Offset(0, -1600));
        await tester.pumpAndSettle();
        expect(first, findsNothing);
        await _focusControl(tester, 'downloads-search');
        await _pressDirection(tester, LogicalKeyboardKey.arrowDown);
        expect(_focusedLabel, 'downloads.content.first');
        expect(first, findsOneWidget);
        final rect = tester.getRect(first);
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(720));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final scenario in [
    'local empty',
    'local filtered',
    'local season only',
    'debrid empty',
    'debrid filtered',
    'debrid loading',
    'debrid error',
  ]) {
    testWidgets('Down leaves toolbar focus unchanged with $scenario', (
      tester,
    ) async {
      final filtered = scenario.endsWith('filtered');
      final loading = Completer<DebridDownloadsSnapshot>();
      await _pumpDownloads(
        tester,
        television: true,
        jobs: filtered ? [_job('first', 'First')] : const [],
        entries: filtered ? [_debridEntry('first')] : const [],
        season: scenario == 'local season only'
            ? const SeasonDownloadState(
                phase: SeasonDownloadPhase.running,
                total: 2,
              )
            : const SeasonDownloadState(),
        loadDebrid: scenario == 'debrid loading'
            ? () => loading.future
            : scenario == 'debrid error'
            ? () async => throw StateError('Account history unavailable')
            : null,
      );
      if (scenario.startsWith('debrid')) {
        await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }
      if (filtered) {
        tester
                .widget<TvTextInput>(
                  find.byKey(const ValueKey('downloads-search')),
                )
                .controller
                .text =
            'no match';
        await tester.pump();
      }
      for (final key in _toolbarContentExits) {
        await _focusControl(tester, key);
        final before = FocusManager.instance.primaryFocus;
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, same(before), reason: key);
      }
      if (scenario == 'debrid loading') {
        loading.complete(const DebridDownloadsSnapshot());
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(960, 540), const Size(400, 700)]) {
    testWidgets('Downloads search toolbar fits $size', (tester) async {
      await _pumpDownloads(tester, size: size);
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('downloads-search')),
              )
              .controller
              .text =
          'long search text';
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(960, 540), const Size(1920, 1080)]) {
    testWidgets('compact Downloads header and cards fit on TV at $size', (
      tester,
    ) async {
      await _pumpDownloads(
        tester,
        size: size,
        television: true,
        jobs: [_job('local', 'A locally saved show')],
        entries: List.generate(
          12,
          (i) => DebridDownloadEntry(
            DebridAccountHistoryItem(
              id: '$i',
              name: i == 0
                  ? '[Tsundere] Chaos;Head [BDRip h264 1920x1080 10bit FLAC]'
                  : 'Downloaded show $i',
              service: DebridService.torBox,
              ready: false,
            ),
            'account',
          ),
        ),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('downloads-heading'))).top,
        closeTo(20, .01),
      );
      final refresh = find.byKey(const ValueKey('downloads-refresh'));
      final bell = find.byKey(const ValueKey('top-level-fixed-notification'));
      expect(
        tester.getRect(refresh).right,
        lessThan(tester.getRect(bell).left),
      );
      final localCard = find.byKey(const ValueKey('local-download:local'));
      expect(tester.getSize(localCard).height, lessThan(180));

      await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
      await tester.pumpAndSettle();
      final firstCard = find.byKey(const ValueKey('debrid-download:torbox:0'));
      expect(tester.getSize(firstCard).height, inInclusiveRange(64, 80));
      expect(tester.getRect(firstCard).top, lessThan(220));
      if (_captureDownloads) {
        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile(
            '../build/qa/compact-downloads-${size.width.toInt()}.png',
          ),
        );
      }
      final last = find.byKey(const ValueKey('debrid-download:torbox:11'));
      await tester.scrollUntilVisible(
        last,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        refresh,
        findsOneWidget,
        reason: 'Refresh stays available while browsing',
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final enabled in [false, true]) {
    testWidgets(
      'Home Downloads shows Local/Debrid regardless of Experimental ($enabled)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        FlutterSecureStorage.setMockInitialValues({
          developerModeStorageKey: '$enabled',
        });
        addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
        final updates = AppUpdateController(
          const FlutterSecureStorage(),
          _UnusedReleaseSource(),
          () async => '2.0.78+410055',
          () async => const ['arm64-v8a'],
          () async => Directory.systemTemp,
          (_) async => 'unused',
        );
        await updates.load();
        final settings = _EnabledDownloadsSettingsController();
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: MainNavigationBar(
                  active: MainNavigationDestination.home,
                  preferences: settings.state,
                ),
              ),
            ),
            GoRoute(
              path: '/downloads',
              builder: (_, _) => const DownloadManagerScreen(),
            ),
          ],
        );
        addTearDown(router.dispose);
        var historyLoads = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appUpdateControllerProvider.overrideWith((_) => updates),
              settingsPreferencesProvider.overrideWith((_) => settings),
              downloadManagerProvider.overrideWith(
                (_) => _SeededDownloadsController(const []),
              ),
              seasonDownloadControllerProvider.overrideWith(
                (_) => _SeededSeasonController(const SeasonDownloadState()),
              ),
              debridDownloadsProvider.overrideWith((_) async {
                historyLoads++;
                return const DebridDownloadsSnapshot();
              }),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('main-nav-downloads')));
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/downloads');
        expect(find.text('No offline episodes yet'), findsOneWidget);
        final local = find.byKey(const ValueKey('downloads-local-tab'));
        final debrid = find.byKey(const ValueKey('downloads-debrid-tab'));
        expect(local, findsOneWidget);
        expect(debrid, findsOneWidget);
        expect(historyLoads, 0);
        await tester.tap(debrid);
        await tester.pumpAndSettle();
        expect(historyLoads, 1);
        expect(find.textContaining('Connect a Debrid account'), findsOneWidget);
        await updates.setDeveloperMode(!enabled);
        await tester.pumpAndSettle();
        expect(local, findsOneWidget);
        expect(debrid, findsOneWidget);
        expect(find.textContaining('Connect a Debrid account'), findsOneWidget);
        expect(historyLoads, 1);
        await tester.tap(local);
        await tester.pumpAndSettle();
        expect(find.text('No offline episodes yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Downloads tabs are visible normally and Debrid loads only when opened',
    (tester) async {
      var loads = 0;
      await _pumpDownloads(tester, onDebridLoad: () => loads++);
      expect(find.byKey(const ValueKey('downloads-local-tab')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('downloads-debrid-tab')),
        findsOneWidget,
      );
      expect(loads, 0);
      await tester.tap(find.byKey(const ValueKey('downloads-debrid-tab')));
      await tester.pumpAndSettle();
      expect(loads, 1);
      expect(find.textContaining('Connect a Debrid account'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('downloads-local-tab')));
      await tester.pumpAndSettle();
      expect(find.text('No offline episodes yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Left from Downloads Refresh focuses the first job action', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 8, 24);
    await _pumpDownloads(
      tester,
      jobs: [
        DownloadJob(
          id: 'first-download',
          anilistMediaId: 1,
          episode: 1,
          seriesTitle: 'First download',
          sourceLabel: 'Web stream',
          transport: DownloadTransport.https,
          status: DownloadJobStatus.completed,
          relativePath: 'first-download/media.mkv',
          expectedBytes: 1,
          receivedBytes: 1,
          queuePosition: 0,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    await _expectRefreshLeftTargetsFirstContent(tester);
  });

  testWidgets('Left from Downloads Refresh focuses the season action', (
    tester,
  ) async {
    await _pumpDownloads(
      tester,
      season: const SeasonDownloadState(
        phase: SeasonDownloadPhase.running,
        total: 2,
        processed: 1,
      ),
    );

    await _expectRefreshLeftTargetsFirstContent(
      tester,
      expectedLabel: 'downloads.content.helper',
    );
  });

  testWidgets('Left from empty Downloads Refresh returns to navigation', (
    tester,
  ) async {
    await _pumpDownloads(tester);

    expect(find.text('No offline episodes yet'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'downloads.refresh');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'top-level.active-navigation',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled offline downloads redirect a direct manager route', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/downloads',
      routes: [
        GoRoute(
          path: '/downloads',
          builder: (_, _) => const DownloadManagerScreen(),
        ),
        GoRoute(
          path: '/settings/accounts',
          builder: (_, _) => const Scaffold(body: Text('SETTINGS TARGET')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _DisabledDownloadsSettingsController(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SETTINGS TARGET'), findsOneWidget);
    expect(find.text('Downloads'), findsNothing);
  });

  testWidgets(
    'direct manager route waits for the persisted master switch before initialization',
    (tester) async {
      final settings = _PendingDownloadsSettingsController();
      var managerInitializations = 0;
      final router = GoRouter(
        initialLocation: '/downloads',
        routes: [
          GoRoute(
            path: '/downloads',
            builder: (_, _) => const DownloadManagerScreen(),
          ),
          GoRoute(
            path: '/settings/accounts',
            builder: (_, _) => const Scaffold(body: Text('SETTINGS TARGET')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith((_) => settings),
            downloadManagerProvider.overrideWith((_) {
              managerInitializations++;
              return _SeededDownloadsController(const []);
            }),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();

      expect(managerInitializations, 0);
      expect(find.text('Downloads'), findsNothing);

      settings.finishLoading(enabled: false);
      await tester.pumpAndSettle();

      expect(managerInitializations, 0);
      expect(find.text('SETTINGS TARGET'), findsOneWidget);
      expect(find.text('Downloads'), findsNothing);
    },
  );
}

Future<void> _pumpDownloads(
  WidgetTester tester, {
  List<DownloadJob> jobs = const [],
  SeasonDownloadState season = const SeasonDownloadState(),
  bool libraryEnabled = true,
  VoidCallback? onDebridLoad,
  SettingsPreferencesController? settings,
  _SeededDownloadsController? manager,
  List<DebridDownloadEntry> entries = const [],
  Future<DebridDownloadsSnapshot> Function()? loadDebrid,
  Size size = const Size(1280, 720),
  bool television = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adaptiveUiTargetProvider.overrideWithValue(
          television ? AdaptiveUiTarget.television : AdaptiveUiTarget.mobile,
        ),
        settingsPreferencesProvider.overrideWith(
          (_) => settings ?? _EnabledDownloadsSettingsController(),
        ),
        downloadManagerProvider.overrideWith(
          (_) => manager ?? _SeededDownloadsController(jobs),
        ),
        seasonDownloadControllerProvider.overrideWith(
          (_) => _SeededSeasonController(season),
        ),
        downloadLibraryEnabledProvider.overrideWithValue(libraryEnabled),
        debridDownloadsProvider.overrideWith((ref) async {
          onDebridLoad?.call();
          if (loadDebrid != null) return loadDebrid();
          return DebridDownloadsSnapshot(
            connected: entries.isEmpty ? 0 : 1,
            entries: entries,
          );
        }),
      ],
      child: MaterialApp(
        theme: _captureDownloads
            ? AppTheme.dark.copyWith(
                textTheme: AppTheme.dark.textTheme.apply(
                  fontFamily: 'TetoDownloadsQA',
                ),
              )
            : AppTheme.dark,
        home: const DownloadManagerScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

const _toolbarContentExits = [
  'downloads-local-tab',
  'downloads-debrid-tab',
  'downloads-search',
];

String? get _focusedLabel => FocusManager.instance.primaryFocus?.debugLabel;

Future<void> _focusControl(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  final node = key == 'downloads-search'
      ? tester.widget<TvTextInput>(finder).focusNode!
      : tester
            .widget<FocusableActionDetector>(
              find.descendant(
                of: finder,
                matching: find.byType(FocusableActionDetector),
              ),
            )
            .focusNode!;
  node.requestFocus();
  await tester.pump();
}

Future<void> _pressDirection(
  WidgetTester tester,
  LogicalKeyboardKey key,
) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump();
}

DebridDownloadEntry _debridEntry(String id) => DebridDownloadEntry(
  DebridAccountHistoryItem(
    id: id,
    name: 'Downloaded show $id',
    service: DebridService.torBox,
    ready: false,
  ),
  'account',
);

Future<void> _expectRefreshLeftTargetsFirstContent(
  WidgetTester tester, {
  String expectedLabel = 'downloads.content.first',
}) async {
  final refresh = tester.widget<FocusableActionDetector>(
    find.descendant(
      of: find.byKey(const ValueKey('downloads-refresh')),
      matching: find.byType(FocusableActionDetector),
    ),
  );
  refresh.focusNode!.requestFocus();
  await tester.pump();
  expect(FocusManager.instance.primaryFocus?.debugLabel, 'downloads.refresh');

  await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
  await tester.pump();
  expect(FocusManager.instance.primaryFocus?.debugLabel, expectedLabel);
  expect(tester.takeException(), isNull);
}

class _SeededDownloadsController extends DownloadManagerController {
  _SeededDownloadsController(List<DownloadJob> jobs)
    : super(
        repository: DownloadRepository(),
        storage: OfflineDownloadStorage(),
        transferClient: DioDownloadTransferClient(),
        autoInitialize: false,
      ) {
    state = DownloadManagerState(jobs: jobs, initialized: true);
  }

  final resumed = <String>[];
  @override
  Future<void> resume(String id) async => resumed.add(id);
}

DownloadJob _job(String id, String title, {String? quality}) => DownloadJob(
  id: id,
  anilistMediaId: 1,
  episode: 1,
  seriesTitle: title,
  sourceLabel: 'Web stream',
  quality: quality,
  transport: DownloadTransport.https,
  status: DownloadJobStatus.paused,
  relativePath: '$id/media.mkv',
  queuePosition: 0,
  createdAt: DateTime.utc(2026, 10, 3),
  updatedAt: DateTime.utc(2026, 10, 3),
);

class _SeededSeasonController extends SeasonDownloadController {
  _SeededSeasonController(SeasonDownloadState initial)
    : super.withActions(
        initializeDownloads: _noop,
        existingEpisodes: (_) async => const {},
        enqueueDownload: (_) => _noop(),
        pinCatalog: (_) => _noop(),
        saveEpisodeMetadata: (_) => _noop(),
        sourceResolver: const _UnusedSeasonResolver(),
      ) {
    state = initial;
  }
}

class _DisabledDownloadsSettingsController
    extends SettingsPreferencesController {
  _DisabledDownloadsSettingsController() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(
      loaded: true,
      offlineDownloadsEnabled: false,
    );
  }

  @override
  Future<void> load() async {}
}

class _EnabledDownloadsSettingsController
    extends SettingsPreferencesController {
  _EnabledDownloadsSettingsController({
    HomeLayout homeLayout = HomeLayout.cinematic,
    bool useBuiltInKeyboard = true,
  }) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      loaded: true,
      offlineDownloadsEnabled: true,
      homeLayout: homeLayout,
      useBuiltInKeyboard: useBuiltInKeyboard,
    );
  }

  @override
  Future<void> load() async {}
}

class _PendingDownloadsSettingsController
    extends SettingsPreferencesController {
  _PendingDownloadsSettingsController() : super(const FlutterSecureStorage()) {
    state = const SettingsPreferences(
      loaded: false,
      offlineDownloadsEnabled: true,
    );
  }

  void finishLoading({required bool enabled}) {
    state = SettingsPreferences(loaded: true, offlineDownloadsEnabled: enabled);
  }

  @override
  Future<void> load() async {}
}

class _UnusedSeasonResolver implements SeasonEpisodeDownloadResolver {
  const _UnusedSeasonResolver();

  @override
  Future<bool> directTorrentAvailable() async => false;

  @override
  Future<ResolvedSeasonDownload?> resolve({
    required SeasonDownloadPlan plan,
    required EpisodeReference episode,
    required SeasonDownloadAffinity affinity,
  }) async => null;
}

Future<void> _noop() async {}

class _UnusedReleaseSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw StateError('Opening Downloads must not check for app updates.');

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) => throw StateError('Opening Downloads must not download app updates.');
}
