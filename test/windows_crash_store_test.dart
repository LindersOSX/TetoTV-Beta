import 'dart:convert';
import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/diagnostics/report_operating_system.dart';
import 'package:anime_tv/core/diagnostics/windows_crash_store.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final native = <String, Object?>{
    'exceptionCode': 0xc0000005,
    'occurredAtMs': 1800000000000,
    'appVersion': '1.0.84',
    'buildNumber': 410084,
    'osVersion': '10.0',
    'osBuild': '26100',
  };
  test('Public short native version is not discarded or relabeled as Beta', () {
    final report = windowsNativeCrashReport({
      ...native,
      'appVersion': '1.89',
      'buildNumber': 410089,
    });
    expect(report!['app_version'], '1.89');
    expect(report['build_number'], 410089);
  });
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, null);
    WindowsCrashStore.recoveredNativeCrash.value = false;
  });
  test('Windows wire schema does not masquerade as an Android phone', () {
    final report = AnonymousCrashReport(
      reportId: 'dart-123456789',
      kind: 'native',
      message: 'Crash',
      stack: 'safe',
      occurredAt: DateTime.utc(2026, 10, 18),
      appVersion: '1.0.84',
      buildNumber: 410084,
      androidSdk: 0,
      abi: 'x86_64',
      deviceClass: 'desktop',
      operatingSystem: const ReportOperatingSystem(
        name: 'windows',
        version: '10.0',
        build: '26100',
      ),
    );
    expect(report.toWireJson()['schema_version'], 2);
    expect(report.toWireJson()['device_class'], 'desktop');
    expect(report.toWireJson()['os_build'], '26100');
    expect(report.toWireJson(), isNot(contains('android_sdk')));
  });
  test(
    'Native evidence keeps capture-time OS/build and excludes arbitrary fields',
    () {
      final report = windowsNativeCrashReport({
        ...native,
        'account': 'private',
        'path': r'C:\Private\video',
      });
      expect(report?['os_build'], '26100');
      expect(report?['build_number'], 410084);
      expect(jsonEncode(report), isNot(contains('Private')));
      expect(jsonEncode(report), contains('0xc0000005'));
      expect(
        windowsNativeCrashReport({...native, 'exceptionCode': -1}),
        isNull,
      );
      expect(
        windowsNativeCrashReport({...native, 'appVersion': 'injected name'}),
        isNull,
      );
    },
  );
  test(
    'Opt-in persists encrypted evidence before native acknowledgement, opt-out erases it',
    () async {
      const storage = FlutterSecureStorage();
      var enabled = false;
      var acknowledged = false;
      messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (
        call,
      ) async {
        if (call.method == 'setNativeCrashCapture') {
          enabled = (call.arguments as Map)['enabled'] as bool;
          return true;
        }
        if (call.method == 'pendingNativeCrash') {
          expect(enabled, isTrue);
          return native;
        }
        if (call.method == 'acknowledgeNativeCrash') {
          expect(
            await storage.read(key: WindowsCrashStore.pendingKey),
            isNotNull,
          );
          acknowledged = true;
        }
        return null;
      });
      final store = WindowsCrashStore();
      final safe = windowsNativeCrashReport(native)!;
      expect(await store.store(safe), isFalse);
      await store.setEnabled(true);
      expect(acknowledged, isTrue);
      expect(WindowsCrashStore.recoveredNativeCrash.value, isTrue);
      expect((await store.pending())?['os_build'], '26100');
      expect(
        await store.store({...safe, 'report_id': 'dart-other123'}),
        isFalse,
      );
      await store.acknowledge('wrong-report-id');
      expect(await store.pending(), isNotNull);
      await store.acknowledge(safe['report_id'] as String);
      expect(await store.pending(), isNull);
      expect((await store.history())['summaries'], hasLength(1));
      await store.setEnabled(false);
      expect(enabled, isFalse);
      expect(await store.pending(), isNull);
      expect((await store.history())['summaries'], isEmpty);
    },
  );
  test('Revalidation strips credential strings and unknown fields', () {
    final safe = windowsNativeCrashReport(native)!;
    final report = normalizeWindowsCrashReport({
      ...safe,
      'message': 'token=secret https://private.test/api',
      'account': 'secret',
    });
    expect(jsonEncode(report), isNot(contains('secret')));
    expect(jsonEncode(report), isNot(contains('private.test')));
    expect(report, isNot(contains('account')));
  });
}
