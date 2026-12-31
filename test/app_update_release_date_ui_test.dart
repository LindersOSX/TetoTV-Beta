import 'dart:io';

import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/presentation/app_release_reinstall_guide.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final version in ['2.0.80+410060', '1.0.81+410061']) {
    testWidgets('Updates explains temporary migration on $version', (
      tester,
    ) async {
      await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          currentVersion: version,
          updateChannel: AppUpdateChannel.beta,
        ),
      );
      expect(
        find.byKey(const ValueKey('app-version-numbering-notice')),
        findsOneWidget,
      );
      expect(find.textContaining('1.x.x Beta'), findsOneWidget);
      expect(
        find.textContaining('accounts and settings are kept'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final version in ['2.0.79+410056', '1.0.80+410057']) {
    testWidgets('Updates explains the numbering transition on $version', (
      tester,
    ) async {
      await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          currentVersion: version,
          updateChannel: AppUpdateChannel.beta,
        ),
      );
      expect(
        find.byKey(const ValueKey('app-version-numbering-notice')),
        findsOneWidget,
      );
      expect(find.text('New version numbering'), findsOneWidget);
      expect(find.textContaining('1.0.80 Beta'), findsOneWidget);
      expect(find.textContaining('1.0.78 Beta'), findsNothing);
      expect(find.textContaining('not an older release'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Public Updates shows its release date beside the version', (
    tester,
  ) async {
    final release = _release(
      '1.0.2',
      releasedAtUtc: DateTime.utc(2026, 8, 16, 19, 24),
    );
    await _pumpSystemUpdates(
      tester,
      AppUpdateState(
        phase: AppUpdatePhase.upToDate,
        currentVersion: '1.0.2+410001',
        latestVersion: release.version,
        release: release,
        updateChannel: AppUpdateChannel.public,
      ),
    );

    expect(find.text('TetoTV 1.0.2+410001 • Aug 16, 2026'), findsOneWidget);
    expect(find.textContaining('Latest 1.0.2 • Aug 16, 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an available renumbered Beta offers a focused Download action', (
    tester,
  ) async {
    final release = _release('1.0.80');
    final controller = await _pumpSystemUpdates(
      tester,
      AppUpdateState(
        phase: AppUpdatePhase.available,
        currentVersion: '2.0.79+410056',
        latestVersion: release.version,
        release: release,
        automaticUpdates: false,
        updateChannel: AppUpdateChannel.beta,
      ),
    );
    expect(find.text('Download update'), findsOneWidget);
    expect(find.text('Check for updates'), findsNothing);
    await tester.ensureVisible(find.text('Download update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download update'));
    await tester.pumpAndSettle();
    expect(controller.downloadRequests, 1);
    expect(controller.checkRequests, 0);
    expect(controller.launchInstallerRequested, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final code in <int?>[null, 410056]) {
    testWidgets('1.0.80 does not advertise older 2.0.79 (build=$code)', (
      tester,
    ) async {
      final release = _release(
        '2.0.79',
        androidVersionCode: code,
        notes: 'Obsolete transition release notes.',
      );
      await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          phase: AppUpdatePhase.upToDate,
          currentVersion: '1.0.80+410057',
          latestVersion: release.version,
          release: release,
          updateChannel: AppUpdateChannel.beta,
          message: code == null
              ? null
              : 'Your installed build is newer than the latest published Beta release.',
        ),
      );
      expect(
        find.byKey(const ValueKey('app-update-latest-version-and-date')),
        findsNothing,
      );
      expect(find.text('WHAT’S NEW'), findsNothing);
      expect(find.text('Obsolete transition release notes.'), findsNothing);
      expect(find.textContaining('Latest 2.0.79'), findsNothing);
      if (code != null) {
        expect(find.textContaining('installed build is newer'), findsOneWidget);
      }
      expect(find.text('Install update'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final target in ['1.0.80', '2.0.79']) {
    testWidgets(
      'history calls $target with a higher Android code a newer release',
      (tester) async {
        final next = _release(target, androidVersionCode: 410057);
        await _pumpSystemUpdates(
          tester,
          AppUpdateState(
            currentVersion: '2.0.79+410056',
            release: next,
            latestVersion: target,
            releaseHistory: [next],
            updateChannel: AppUpdateChannel.beta,
            developerMode: true,
          ),
        );
        final row = find.text('$target Beta');
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text(
              'Newer release • package and signature checked before install',
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('Currently installed'), findsNothing);
        expect(find.textContaining('Older release •'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Beta Updates and release history show release dates', (
    tester,
  ) async {
    final latest = _release(
      '2.0.10',
      releasedAtUtc: DateTime.utc(2026, 8, 20, 2, 5),
    );
    final previous = _release(
      '2.0.9',
      releasedAtUtc: DateTime.utc(2026, 8, 12, 17, 30),
    );
    await _pumpSystemUpdates(
      tester,
      AppUpdateState(
        phase: AppUpdatePhase.available,
        currentVersion: '2.0.9+410000',
        latestVersion: latest.version,
        release: latest,
        updateChannel: AppUpdateChannel.beta,
        developerMode: true,
        releaseHistory: [latest, previous],
      ),
    );

    expect(
      find.textContaining('Latest 2.0.10 Beta • Aug 20, 2026'),
      findsWidgets,
    );
    final latestHistoryEntry = find.text('2.0.10 Beta • Aug 20, 2026');
    expect(latestHistoryEntry, findsOneWidget);
    await tester.ensureVisible(latestHistoryEntry);
    await tester.pumpAndSettle();
    await tester.tap(latestHistoryEntry);
    await tester.pumpAndSettle();
    expect(find.text('2.0.9 Beta • Aug 12, 2026'), findsOneWidget);
    expect(
      find.text('Installed version: 2.0.9 • Aug 12, 2026'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Load release history opens the release picker after fetching', (
    tester,
  ) async {
    final latest = _release(
      '2.0.10',
      releasedAtUtc: DateTime.utc(2026, 8, 20, 2, 5),
    );
    final previous = _release(
      '2.0.9',
      releasedAtUtc: DateTime.utc(2026, 8, 12, 17, 30),
    );
    await _pumpSystemUpdates(
      tester,
      AppUpdateState(
        currentVersion: '2.0.10+410010',
        latestVersion: latest.version,
        release: latest,
        updateChannel: AppUpdateChannel.beta,
        developerMode: true,
      ),
      releaseHistoryOnRefresh: [latest, previous],
    );

    for (var index = 0; index < 16; index++) {
      if (FocusManager.instance.primaryFocus?.debugLabel ==
          'accounts.updates.release-history') {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'accounts.updates.release-history',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Choose a compatible signed release'),
      ),
      findsOneWidget,
    );
    expect(find.text('2.0.10 Beta • Aug 20, 2026'), findsWidgets);
    expect(find.text('2.0.9 Beta • Aug 12, 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing GitHub dates leave the version label clean', (
    tester,
  ) async {
    final release = _release('1.0.2');
    await _pumpSystemUpdates(
      tester,
      AppUpdateState(
        phase: AppUpdatePhase.upToDate,
        currentVersion: '1.0.2+410001',
        latestVersion: release.version,
        release: release,
      ),
    );

    expect(find.text('TetoTV 1.0.2+410001'), findsOneWidget);
    expect(find.textContaining('Jan 1, 1970'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'lower Android builds open a reinstall guide without requesting installation',
    (tester) async {
      final installed = _release('2.0.10', androidVersionCode: 410010);
      final blocked = _release('2.0.9', androidVersionCode: 410009);
      final controller = await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          phase: AppUpdatePhase.upToDate,
          currentVersion: '2.0.10+410010',
          latestVersion: installed.version,
          release: installed,
          updateChannel: AppUpdateChannel.beta,
          developerMode: true,
          releaseHistory: [installed, blocked],
        ),
      );

      final installedRelease = find.text('2.0.10 Beta');
      await tester.ensureVisible(installedRelease);
      await tester.pumpAndSettle();
      await tester.tap(installedRelease);
      await tester.pumpAndSettle();
      expect(find.text('2.0.9 Beta'), findsOneWidget);
      expect(
        find.text('Older Android build • backup and reinstall required'),
        findsOneWidget,
      );

      await tester.tap(find.text('2.0.9 Beta'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('app-release-reinstall-guide')),
        findsOneWidget,
        reason: 'Older builds should explain the supported reinstall path.',
      );
      expect(controller.downloadRequests, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'release history D-pad focus scrolls through older releases and opens their guide',
    (tester) async {
      final releases = List.generate(
        15,
        (index) =>
            _release('2.0.${20 - index}', androidVersionCode: 410020 - index),
      );
      await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          phase: AppUpdatePhase.upToDate,
          currentVersion: '2.0.20+410020',
          latestVersion: releases.first.version,
          release: releases.first,
          updateChannel: AppUpdateChannel.beta,
          developerMode: true,
          releaseHistory: releases,
        ),
      );

      final installedRelease = find.text('2.0.20 Beta');
      await tester.ensureVisible(installedRelease);
      await tester.pumpAndSettle();
      await tester.tap(installedRelease);
      await tester.pumpAndSettle();

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'settings.selection.Choose a compatible signed release.0',
      );
      for (var index = 1; index < releases.length; index++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }

      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'settings.selection.Choose a compatible signed release.14',
      );
      final dialogScrollable = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Scrollable),
      );
      expect(dialogScrollable, findsOneWidget);
      final scrollState = tester.state<ScrollableState>(dialogScrollable);
      expect(scrollState.position.pixels, greaterThan(0));

      final lastRelease = find.text('2.0.6 Beta');
      expect(lastRelease, findsOneWidget);
      final blockedReleaseControl = tester.widget<TvFocusable>(
        find.ancestor(of: lastRelease, matching: find.byType(TvFocusable)),
      );
      expect(blockedReleaseControl.enabled, isTrue);
      final releaseRect = tester.getRect(lastRelease);
      final scrollRect = tester.getRect(dialogScrollable);
      expect(releaseRect.top, greaterThanOrEqualTo(scrollRect.top));
      expect(releaseRect.bottom, lessThanOrEqualTo(scrollRect.bottom));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('app-release-reinstall-guide')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reinstall guide offers backup and the selected official release page',
    (tester) async {
      Uri? opened;
      final older = _release('1.0.85', androidVersionCode: 410085);
      final controller = await _pumpSystemUpdates(
        tester,
        AppUpdateState(
          currentVersion: '1.0.86+410086',
          updateChannel: AppUpdateChannel.beta,
          developerMode: true,
          releaseHistory: [older],
        ),
        releaseLauncher: (uri) async {
          opened = uri;
          return true;
        },
      );
      await tester.ensureVisible(find.text('1.0.85 Beta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1.0.85 Beta'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('1.0.85 Beta'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Uninstalling removes local app data'),
        findsOneWidget,
      );
      expect(controller.downloadRequests, 0);
      await tester.tap(find.text('Back up settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsBackupScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('local-tools-back')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('app-release-reinstall-guide')),
        findsOneWidget,
      );
      await tester.tap(find.text('Open release page'));
      await tester.pumpAndSettle();
      expect(
        opened.toString(),
        'https://github.com/LindersOSX/TetoTV-Beta/releases/tag/v1.0.85',
      );
      expect(controller.downloadRequests, 0);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<_FixedAppUpdateController> _pumpSystemUpdates(
  WidgetTester tester,
  AppUpdateState state, {
  List<AppReleaseInfo>? releaseHistoryOnRefresh,
  Future<bool> Function(Uri)? releaseLauncher,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = _FixedAppUpdateController(
    state,
    releaseHistoryOnRefresh: releaseHistoryOnRefresh,
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appUpdateControllerProvider.overrideWith((_) => controller),
        if (releaseLauncher != null)
          releaseReinstallLauncherProvider.overrideWithValue(releaseLauncher),
      ],
      child: const MaterialApp(home: AccountsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('System'));
  await tester.pumpAndSettle();
  return controller;
}

AppReleaseInfo _release(
  String version, {
  DateTime? releasedAtUtc,
  int? androidVersionCode,
  String notes = '',
}) => AppReleaseInfo(
  tagName: 'v$version',
  version: version,
  name: 'TetoTV $version',
  releasedAtUtc: releasedAtUtc,
  androidVersionCode: androidVersionCode,
  notes: notes,
  asset: AppReleaseAsset(
    name: 'TetoTV-v$version-universal.apk',
    apiUrl:
        'https://api.github.com/repos/LindersOSX/TetoTV-Beta/releases/assets/1',
    publicUrl:
        'https://github.com/LindersOSX/TetoTV-Beta/releases/download/'
        'v$version/TetoTV-v$version-universal.apk',
    size: 2 * 1024 * 1024,
  ),
);

class _FixedAppUpdateController extends AppUpdateController {
  _FixedAppUpdateController(
    AppUpdateState fixedState, {
    this.releaseHistoryOnRefresh,
  }) : super(
         const FlutterSecureStorage(),
         _UnusedReleaseSource(),
         () async => fixedState.currentVersion,
         () async => const [],
         () async => Directory.systemTemp,
         (_) async => '',
       ) {
    state = fixedState;
  }

  final List<AppReleaseInfo>? releaseHistoryOnRefresh;
  int downloadRequests = 0;
  int checkRequests = 0;
  bool launchInstallerRequested = false;

  @override
  Future<void> downloadUpdate({
    AppReleaseInfo? release,
    AppReleaseSource? releaseSource,
    bool launchInstaller = false,
  }) async {
    downloadRequests++;
    launchInstallerRequested = launchInstaller;
  }

  @override
  Future<void> checkForUpdates({
    bool automatic = false,
    bool launchInstaller = false,
    bool downloadAvailable = true,
  }) async {
    checkRequests++;
  }

  @override
  Future<void> refreshReleaseHistory() async {
    final releases = releaseHistoryOnRefresh;
    if (releases == null) return;
    state = state.copyWith(releaseHistory: releases);
  }
}

class _UnusedReleaseSource extends AppReleaseSource {
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) =>
      throw UnimplementedError();

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) => throw UnimplementedError();
}
