import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/diagnostics/windows_crash_store.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_prompt_preferences.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/app_update_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  const capture = bool.fromEnvironment('TETOTV_UPDATE_PROMPT_VISUAL_QA');
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!capture) return;
    await (FontLoader(
      'TetoUpdateQA',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  const storage = FlutterSecureStorage();

  test('dismiss survives restart but never hides a newer release', () async {
    final choices = AppUpdatePromptPreferences(storage);
    expect(await choices.shouldPrompt('beta:v1:1:1'), isTrue);
    await choices.dismiss('beta:v1:1:1');
    final restarted = AppUpdatePromptPreferences(storage);
    expect(await restarted.shouldPrompt('beta:v1:1:1'), isFalse);
    expect(await restarted.shouldPrompt('beta:v2:2:2'), isTrue);
    expect(await restarted.shouldPrompt('public:v1:1:1'), isTrue);
  });
  test(
    'reminder survives restart for 24h, without snoozing newer releases',
    () async {
      var now = DateTime.utc(2026, 10, 9);
      final choices = AppUpdatePromptPreferences(storage, now: () => now);
      await choices.remindLater('first');
      now = now.add(const Duration(hours: 23));
      final restarted = AppUpdatePromptPreferences(storage, now: () => now);
      expect(await restarted.shouldPrompt('first'), isFalse);
      expect(await restarted.shouldPrompt('second'), isTrue);
      now = now.add(const Duration(hours: 1));
      expect(await restarted.shouldPrompt('first'), isTrue);
      expect(await choices.shouldPrompt('first'), isTrue);
    },
  );
  test(
    'one prompt per launch and malformed storage does not break launch',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        AppUpdatePromptPreferences.storageKey: 'bad json',
      });
      final choices = AppUpdatePromptPreferences(storage);
      expect(await choices.shouldPrompt('first'), isTrue);
      choices.markShown('first');
      expect(await choices.shouldPrompt('first'), isFalse);
    },
  );
  test('already installed or downgraded releases are never advertised', () {
    expect(
      updatePromptHasRelease(
        _state().copyWith(currentVersion: '1.0.84+410064'),
      ),
      isFalse,
    );
    expect(
      updatePromptHasRelease(
        _state().copyWith(currentVersion: '1.0.83+410063'),
      ),
      isFalse,
    );
    expect(updatePromptHasRelease(_state()), isTrue);
    expect(
      updatePromptHasRelease(_state().copyWith(phase: AppUpdatePhase.upToDate)),
      isFalse,
    );
  });

  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets(
      'launch popup fits $size with enlarged text on custom landing',
      (tester) async {
        await _pump(tester, size: size);
        expect(find.byKey(const ValueKey('app-update-prompt')), findsOneWidget);
        expect(find.text('Update'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
        expect(find.text('Remind me later'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (capture) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              '../build/qa/update-prompt-${size.width.toInt()}.png',
            ),
          );
        }
        await tester.tap(find.byKey(const ValueKey('update-remind-later')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets('TV remote can reach Update, Remind later, and Dismiss', (
    tester,
  ) async {
    final fixture = await _pump(tester);
    expect(Focus.of(tester.element(find.text('Update'))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('Remind me later'))).hasFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('Dismiss'))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
    expect(
      await AppUpdatePromptPreferences(
        storage,
      ).shouldPrompt(updatePromptReleaseKey(_state())),
      isFalse,
    );
    expect(fixture.updates.installs, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'Update downloads and opens installer only after explicit approval',
    (tester) async {
      final fixture = await _pump(tester);
      expect(fixture.updates.downloads, 0);
      expect(fixture.updates.installs, 0);
      await tester.tap(find.byKey(const ValueKey('update-now')));
      await tester.pumpAndSettle();
      expect(fixture.updates.downloads, 1);
      expect(fixture.updates.installs, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'automatic download can be dismissed without launching installer',
    (tester) async {
      final pending = Completer<void>();
      final fixture = await _pump(
        tester,
        automatic: true,
        downloadGate: pending.future,
      );
      expect(fixture.updates.downloads, 1);
      await tester.tap(find.byKey(const ValueKey('update-dismiss')));
      await tester.pumpAndSettle();
      pending.complete();
      await tester.pumpAndSettle();
      expect(fixture.updates.installs, 0);
      expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('launch prompt defers playback, then appears on a safe page', (
    tester,
  ) async {
    final fixture = await _pump(tester, initial: '/player');
    expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
    fixture.router.go('/my-list');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-update-prompt')), findsOneWidget);
    expect(fixture.updates.checks, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('launch prompt waits for setup and an existing dialog', (
    tester,
  ) async {
    final fixture = await _pump(tester, setupCompleted: false);
    expect(fixture.updates.checks, 0);
    expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
    unawaited(
      showDialog<void>(
        context: fixture.router.routerDelegate.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(title: Text('Existing dialog')),
      ),
    );
    await tester.pumpAndSettle();
    await fixture.setup.complete();
    await tester.pumpAndSettle();
    expect(fixture.updates.checks, 1);
    expect(find.text('Existing dialog'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
    fixture.router.routerDelegate.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-update-prompt')), findsOneWidget);
    expect(fixture.updates.checks, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('TV remote scrolls long update notes without trapping focus', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(640, 360),
      notes: List.generate(
        8,
        (index) =>
            '- Improvement $index keeps the home screen and TV remote '
            'navigation responsive, with clearer artwork and playback controls.',
      ).join('\n'),
    );
    final notes = find.byKey(const ValueKey('update-release-notes'));
    final focusable = tester.widget<TvFocusable>(notes);
    final notesScroll = find.descendant(
      of: notes,
      matching: find.byType(SingleChildScrollView),
    );
    final scrollView = tester.widget<SingleChildScrollView>(notesScroll);
    expect(scrollView.controller!.position.maxScrollExtent, greaterThan(0));
    final focus = Focus.of(tester.element(notesScroll));
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(scrollView.controller!.offset, greaterThan(0));
    scrollView.controller!.jumpTo(
      scrollView.controller!.position.maxScrollExtent,
    );
    expect(
      focusable.onKeyEvent!(
        focus,
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.arrowDown,
          logicalKey: LogicalKeyboardKey.arrowDown,
          timeStamp: Duration.zero,
        ),
      ),
      KeyEventResult.ignored,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('offline launch does not show a broken update prompt', (
    tester,
  ) async {
    final fixture = await _pump(tester, offline: true);
    expect(fixture.updates.checks, 1);
    expect(find.byKey(const ValueKey('app-update-prompt')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final reportingEnabled in [false, true]) {
    testWidgets(
      'Windows recovery describes reporting enabled=$reportingEnabled',
      (tester) async {
        WindowsCrashStore.recoveredNativeCrash.value = true;
        addTearDown(() => WindowsCrashStore.recoveredNativeCrash.value = false);
        await _pump(tester, offline: true, crashReporting: reportingEnabled);
        expect(find.text('TetoTV recovered after a crash'), findsOneWidget);
        expect(
          find.textContaining(
            reportingEnabled
                ? 'advanced diagnostics'
                : 'Automatic crash reporting is off.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('minimal Windows crash report'),
          findsNothing,
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('TetoTV recovered after a crash'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

AppUpdateState _state({
  bool automatic = false,
  String? notes,
}) => AppUpdateState(
  loaded: true,
  phase: AppUpdatePhase.available,
  currentVersion: '1.0.82+410062',
  updateChannel: AppUpdateChannel.beta,
  automaticUpdates: automatic,
  release: AppReleaseInfo(
    tagName: 'v1.0.83',
    version: '1.0.83',
    androidVersionCode: 410063,
    name: 'TetoTV 1.0.83',
    notes:
        notes ??
        '- A cleaner home screen with tracker progress.\n- Improved TV navigation.',
    asset: const AppReleaseAsset(
      name: 'TetoTV.apk',
      apiUrl: 'https://api.github.com/asset',
      publicUrl: 'https://github.com/test/TetoTV.apk',
      size: 1,
    ),
  ),
);

Future<({GoRouter router, _Updates updates, _Setup setup})> _pump(
  WidgetTester tester, {
  Size size = const Size(960, 540),
  String initial = '/my-list',
  bool automatic = false,
  bool offline = false,
  bool setupCompleted = true,
  bool crashReporting = false,
  String? notes,
  Future<void>? downloadGate,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final updates = _Updates(
    _state(automatic: automatic, notes: notes),
    offline: offline,
    gate: downloadGate,
  );
  final setup = _Setup(completed: setupCompleted);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      for (final path in ['/', '/my-list', '/player'])
        GoRoute(
          path: path,
          builder: (_, _) => const Scaffold(body: Text('App content')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appUpdateControllerProvider.overrideWith((_) => updates),
        settingsPreferencesProvider.overrideWith(
          (_) => _Settings(crashReporting),
        ),
        setupProgressProvider.overrideWith((_) => setup),
      ],
      child: MaterialApp.router(
        theme: const bool.fromEnvironment('TETOTV_UPDATE_PROMPT_VISUAL_QA')
            ? AppTheme.dark.copyWith(
                textTheme: AppTheme.dark.textTheme.apply(
                  fontFamily: 'TetoUpdateQA',
                ),
              )
            : AppTheme.dark,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: AppUpdatePromptScope(router: router, child: child!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, updates: updates, setup: setup);
}

class _Settings extends SettingsPreferencesController {
  _Settings(bool crashReporting) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      loaded: true,
      languageChoiceCompleted: true,
      anonymousCrashReportingEnabled: crashReporting,
    );
  }
}

class _Setup extends SetupProgressController {
  _Setup({bool completed = true}) : super(const FlutterSecureStorage()) {
    state = SetupProgressState(loaded: true, completed: completed);
  }
  @override
  Future<void> complete({bool installExtensions = false}) async {
    state = SetupProgressState(
      loaded: true,
      completed: true,
      extensionInstallPending: installExtensions,
    );
  }
}

class _Updates extends AppUpdateController {
  _Updates(AppUpdateState initial, {this.offline = false, this.gate})
    : super(
        const FlutterSecureStorage(),
        _UnusedSource(),
        () async => initial.currentVersion,
        () async => [],
        () async => Directory.systemTemp,
        (_) async => '',
      ) {
    state = initial;
  }
  final bool offline;
  final Future<void>? gate;
  int downloads = 0, installs = 0, checks = 0;
  @override
  Future<String?> takeInstalledReleaseNotes() async => null;
  @override
  Future<void> checkForUpdates({
    bool automatic = false,
    bool launchInstaller = false,
    bool downloadAvailable = true,
  }) async {
    checks++;
    if (offline) {
      state = state.copyWith(phase: AppUpdatePhase.error, release: null);
    }
  }

  @override
  Future<void> downloadUpdate({
    AppReleaseInfo? release,
    AppReleaseSource? releaseSource,
    bool launchInstaller = false,
  }) async {
    downloads++;
    state = state.copyWith(phase: AppUpdatePhase.downloading, progress: .5);
    if (gate != null) await gate;
    state = state.copyWith(
      phase: AppUpdatePhase.ready,
      downloadedPath: 'verified.apk',
      progress: 1,
    );
  }

  @override
  Future<void> installDownloadedUpdate() async {
    installs++;
  }
}

class _UnusedSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw UnimplementedError();
  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) => throw UnimplementedError();
}
