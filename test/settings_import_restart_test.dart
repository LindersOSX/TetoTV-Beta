import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/features/settings/application/settings_import_restart.dart';
import 'package:anime_tv/features/settings/presentation/settings_import_restart_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => loadSetupCaptureFonts(force: true));
  const androidChannel = MethodChannel('dev.tetotv/android_tv');
  const windowsChannel = MethodChannel('dev.tetotv/windows');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(androidChannel, null);
    messenger.setMockMethodCallHandler(windowsChannel, null);
  });

  Future<void> open(
    WidgetTester tester, {
    required Future<void> Function() restart,
    Future<bool> Function()? cancel,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SettingsImportRestartPanel(
              restart: restart,
              cancel: cancel ?? () async => false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
  }

  testWidgets('counts five seconds and requests exactly one restart', (
    tester,
  ) async {
    var restarts = 0;
    await open(
      tester,
      restart: () async {
        restarts++;
      },
    );
    expect(find.text('Import ready. Restarting in 5 seconds…'), findsOneWidget);
    for (var seconds = 4; seconds >= 1; seconds--) {
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text('Import ready. Restarting in $seconds seconds…'),
        findsOneWidget,
      );
      expect(restarts, 0);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(restarts, 1);
    expect(find.text('Restarting TetoTV…'), findsOneWidget);
    expect(find.text('Cancel pending import'), findsNothing);
    await tester.pump(const Duration(seconds: 20));
    expect(restarts, 1);
  });

  testWidgets('restart now cancels the countdown and cannot double-submit', (
    tester,
  ) async {
    var restarts = 0;
    final pending = Completer<void>();
    await open(
      tester,
      restart: () {
        restarts++;
        return pending.future;
      },
    );
    await tester.tap(find.text('Restart now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(restarts, 1);
    expect(find.text('Restart now'), findsNothing);
    pending.complete();
    await tester.pump();
  });

  testWidgets('cancel stops countdown before asynchronous removal completes', (
    tester,
  ) async {
    var restarts = 0;
    final cancellation = Completer<bool>();
    await open(
      tester,
      restart: () async {
        restarts++;
      },
      cancel: () => cancellation.future,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.text('Cancel pending import'));
    await tester.pump(const Duration(seconds: 10));
    expect(restarts, 0);
    cancellation.complete(true);
    await tester.pump();
  });

  testWidgets('failed cancellation never silently restarts', (tester) async {
    var restarts = 0;
    await open(
      tester,
      restart: () async {
        restarts++;
      },
    );
    await tester.tap(find.text('Cancel pending import'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(restarts, 0);
    expect(find.text('Retry restart'), findsOneWidget);
  });

  testWidgets('restart error keeps retry and cancel available', (tester) async {
    var restarts = 0;
    await open(
      tester,
      restart: () async {
        restarts++;
        throw StateError('private error');
      },
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(restarts, 1);
    expect(find.text('Retry restart'), findsOneWidget);
    expect(find.text('Cancel pending import'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(restarts, 1);
    await tester.tap(find.text('Retry restart'));
    await tester.pump();
    expect(restarts, 2);
  });

  testWidgets(
    'background pauses and foreground gets a fresh visible countdown',
    (tester) async {
      var restarts = 0;
      await open(
        tester,
        restart: () async {
          restarts++;
        },
      );
      await tester.pump(const Duration(seconds: 4));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 20));
      expect(restarts, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(
        find.text('Import ready. Restarting in 5 seconds…'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
      expect(restarts, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(restarts, 1);
    },
  );

  testWidgets('leaving import screen disposes the timer', (tester) async {
    var restarts = 0;
    await open(
      tester,
      restart: () async {
        restarts++;
      },
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    expect(restarts, 0);
  });

  test('Android requests real relaunch, never SystemNavigator.pop', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(androidChannel, (call) async {
      calls.add(call.method);
      return true;
    });
    await restartForSettingsImport();
    expect(calls, ['restartApplication']);
  });

  test(
    'Windows requests a replacement after successful lifecycle cleanup',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(windowsChannel, (call) async {
        calls.add(call.method);
        // Invalid/absent placement must not write to the real user directory.
        return call.method == 'restartApplication' ? true : null;
      });
      var cleaned = false;
      final unregister = WindowsLifecycle.instance.register(
        onClose: () async {
          cleaned = true;
          return true;
        },
        onSuspend: () async {},
      );
      addTearDown(unregister);
      await restartForSettingsImport();
      expect(cleaned, isTrue);
      expect(calls, ['getWindowPlacement', 'restartApplication']);
    },
  );

  test('Windows refused cleanup does not launch or close the app', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(windowsChannel, (call) async {
      calls.add(call.method);
      return null;
    });
    final unregister = WindowsLifecycle.instance.register(
      onClose: () async => false,
      onSuspend: () async {},
    );
    addTearDown(unregister);
    await expectLater(restartForSettingsImport(), throwsStateError);
    expect(calls, ['getWindowPlacement']);
  });

  test(
    'an unaccepted or unavailable restart is surfaced, not closed',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      for (final accepted in [false, null]) {
        messenger.setMockMethodCallHandler(
          androidChannel,
          (_) async => accepted,
        );
        await expectLater(restartForSettingsImport(), throwsStateError);
      }
      messenger.setMockMethodCallHandler(
        androidChannel,
        (_) async => throw PlatformException(code: 'RESTART_FAILED'),
      );
      await expectLater(
        restartForSettingsImport(),
        throwsA(isA<PlatformException>()),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await expectLater(restartForSettingsImport(), throwsUnsupportedError);
    },
  );

  test('native handoff preserves cold-start import ordering and safety', () {
    final android = File(
      'android/app/src/main/kotlin/dev/animetv/anime_tv/MainActivity.kt',
    ).readAsStringSync();
    final restartBranch = android.substring(
      android.indexOf('"restartApplication"'),
      android.indexOf('"exportSettingsExtensions"'),
    );
    expect(restartBranch, contains('recreate()'));
    expect(restartBranch, isNot(contains('killProcess(')));
    expect(restartBranch, isNot(contains('finish()')));
    final windows = File('windows/runner/teto_restart.cpp').readAsStringSync();
    expect(windows, contains('PROC_THREAD_ATTRIBUTE_HANDLE_LIST'));
    expect(windows, contains('WaitForSingleObject(previous, 30000)'));
    expect(windows, contains('CreateProcessW(executable.c_str()'));
    final main = File('windows/runner/main.cpp').readAsStringSync();
    expect(
      main.indexOf('WaitForPreviousProcess'),
      lessThan(main.indexOf('flutter::DartProject')),
    );
    final dart = File('lib/main.dart').readAsStringSync();
    expect(
      dart.indexOf('applyPendingAtStartup()'),
      lessThan(dart.lastIndexOf('runApp(')),
    );
  });
}
