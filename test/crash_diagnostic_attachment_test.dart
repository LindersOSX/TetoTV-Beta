import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/diagnostics/crash_diagnostic_attachment.dart';
import 'package:anime_tv/core/diagnostics/diagnostics_exporter.dart';
import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'one overall reporting choice persists; obsolete format choice is ignored',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'privacy_advanced_crash_diagnostics': 'false',
      });
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.setAnonymousCrashReportingEnabled(true);
      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.anonymousCrashReportingEnabled, isTrue);
      await restored.setAnonymousCrashReportingEnabled(false);
      await controller.load();
      expect(controller.state.anonymousCrashReportingEnabled, isFalse);
      await controller.setAnonymousCrashReportingEnabled(true);
      expect(controller.state.anonymousCrashReportingEnabled, isTrue);
    },
  );

  test(
    'reporting automatically collects advanced diagnostics without a mode choice',
    () async {
      final client = _Client();
      var collections = 0;
      final reporter = AnonymousCrashReporter(
        client,
        _Platform(),
        diagnosticsCollector: (trigger) async {
          collections++;
          return _attachment(trigger);
        },
      )..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.record(kind: 'flutter', error: StateError('synthetic'));
      expect(collections, 1);
      expect(
        client.reports.single.toWireJson(),
        contains('advanced_diagnostics'),
      );
    },
  );

  test(
    'advanced payload is redacted, correlated and never copied to native pending storage',
    () async {
      final client = _Client();
      final platform = _Platform();
      final reporter = AnonymousCrashReporter(
        client,
        platform,
        diagnosticsCollector: (trigger) async => _attachment(trigger),
      )..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.record(kind: 'flutter', error: StateError('synthetic'));
      final report = client.reports.single;
      final payload = jsonDecode(report.advancedDiagnostics!) as Map;
      expect((payload['crashContext'] as Map)['eventId'], report.reportId);
      expect((payload['crashContext'] as Map)['kind'], 'flutter');
      expect(
        (payload['crashContext'] as Map)['message'],
        contains('synthetic'),
      );
      expect((payload['crashContext'] as Map)['stack'], isA<String>());
      expect(
        (payload['crashContext'] as Map)['collectionStage'],
        'current_process',
      );
      expect((payload['advanced'] as Map)['aniyomi']['sourceCount'], 2);
      expect(report.advancedDiagnostics, isNot(contains('never-share-secret')));
      expect(report.advancedDiagnostics, isNot(contains('private.example')));
      expect(platform.stored.single, isNot(contains('advanced_diagnostics')));
      expect(platform.acknowledged, [report.reportId]);
    },
  );

  test(
    'recovered crash retains old build while attachment identifies new collector build',
    () async {
      final platform = _Platform()
        ..pendingReport = {
          'report_id': 'native-synthetic-pending',
          'kind': 'java',
          'message': 'synthetic',
          'stack': '',
          'occurred_at': '2026-11-12T12:00:00Z',
          'app_version': '1.0.87',
          'build_number': 410087,
        };
      final client = _Client();
      final reporter = AnonymousCrashReporter(
        client,
        platform,
        diagnosticsCollector: (trigger) async => _attachment(trigger),
      )..setEnabled(true);
      addTearDown(reporter.dispose);
      await pumpEventQueue(times: 30);
      final report = client.reports.single;
      expect(report.appVersion, '1.0.87');
      final payload = jsonDecode(report.advancedDiagnostics!) as Map;
      expect((payload['app'] as Map)['build'], 410088);
      expect((payload['crashContext'] as Map)['buildNumber'], 410087);
      expect(
        (payload['crashContext'] as Map)['collectionStage'],
        'recovered_report',
      );
      expect(
        (payload['crashContext'] as Map)['runtimeAtCrashGuaranteed'],
        isFalse,
      );
    },
  );

  for (final timeout in [false, true]) {
    test(
      'collection ${timeout ? 'timeout' : 'failure'} cannot lose a crash or expose errors',
      () async {
        final client = _Client();
        final reporter = AnonymousCrashReporter(
          client,
          _Platform(),
          diagnosticsTimeout: const Duration(milliseconds: 5),
          diagnosticsCollector: (trigger) => timeout
              ? Completer<String>().future
              : Future.error(StateError('never-share-secret')),
        )..setEnabled(true);
        addTearDown(reporter.dispose);
        await reporter.record(kind: 'flutter', error: StateError('synthetic'));
        final payload =
            jsonDecode(client.reports.single.advancedDiagnostics!) as Map;
        expect(payload['advanced'], {
          'available': false,
          'reason': timeout ? 'collection_timed_out' : 'collection_failed',
        });
        expect(
          (payload['crashContext'] as Map)['message'],
          contains('synthetic'),
        );
        expect(
          client.reports.single.advancedDiagnostics,
          isNot(contains('never-share-secret')),
        );
      },
    );
  }

  test('disabled reporting never collects or uploads diagnostics', () async {
    var collections = 0;
    final client = _Client();
    final reporter = AnonymousCrashReporter(
      client,
      _Platform(),
      diagnosticsCollector: (trigger) async {
        collections++;
        return _attachment(trigger);
      },
    )..setEnabled(false);
    addTearDown(reporter.dispose);
    final task = reporter.record(
      kind: 'flutter',
      error: StateError('synthetic'),
    );
    await task;
    expect(collections, 0);
    expect(client.reports, isEmpty);
  });

  test(
    'disabling all crash reporting while collecting prevents upload',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final client = _Client();
      final platform = _Platform();
      final reporter = AnonymousCrashReporter(
        client,
        platform,
        diagnosticsCollector: (trigger) async {
          started.complete();
          await release.future;
          return _attachment(trigger);
        },
      )..setEnabled(true);
      addTearDown(reporter.dispose);
      final task = reporter.record(
        kind: 'flutter',
        error: StateError('synthetic'),
      );
      await started.future;
      reporter.setEnabled(false);
      release.complete();
      await task;
      await pumpEventQueue();
      expect(client.reports, isEmpty);
      expect(platform.pendingReport, isNull);
    },
  );

  test(
    'network failure retains crash; retry always includes advanced context',
    () async {
      final platform = _Platform();
      final first = _Client()..fail = true;
      final reporter = AnonymousCrashReporter(
        first,
        platform,
        diagnosticsCollector: (trigger) async => _attachment(trigger),
      )..setEnabled(true);
      await reporter.record(kind: 'flutter', error: StateError('synthetic'));
      final id = first.reports.single.reportId;
      expect(platform.pendingReport, isNotNull);
      reporter.dispose();
      final retry = _Client();
      final next = AnonymousCrashReporter(retry, platform)..setEnabled(true);
      addTearDown(next.dispose);
      await pumpEventQueue(times: 30);
      expect(retry.reports.single.reportId, id);
      final payload =
          jsonDecode(retry.reports.single.advancedDiagnostics!) as Map;
      expect(payload['reportMode'], 'advanced');
      expect(payload['advanced'], {
        'available': false,
        'reason': 'collector_unavailable',
      });
      expect(
        (payload['crashContext'] as Map)['message'],
        contains('synthetic'),
      );
      expect(platform.pendingReport, isNull);
    },
  );

  test(
    'receiver errors never silently downgrade to a basic-only report',
    () async {
      for (final status in [400, 413, 503]) {
        final adapter = _Adapter(status);
        final dio = Dio(
          BaseOptions(
            baseUrl: 'https://example.invalid',
            validateStatus: (code) => code == 202,
          ),
        )..httpClientAdapter = adapter;
        final client = BrokerAnonymousCrashReportClient(dio: dio);
        final report = AnonymousCrashReport(
          reportId: 'synthetic-12345678',
          kind: 'java',
          message: 'synthetic',
          stack: '',
          occurredAt: DateTime.utc(2026, 11, 13),
          appVersion: '1.0.88',
          buildNumber: 410088,
          androidSdk: 37,
          abi: 'arm64-v8a',
          deviceClass: 'phone',
          advancedDiagnostics: '{}',
        );
        await expectLater(client.send(report), throwsA(isA<DioException>()));
        expect(adapter.bodies, hasLength(1));
        expect(adapter.bodies.single, contains('advanced_diagnostics'));
        dio.close();
      }
    },
  );

  for (final invalid in ['not json', '[]', '{}', 'x' * 480001]) {
    test(
      'invalid or oversized collector data retains crash in advanced format (${invalid.substring(0, invalid.length.clamp(0, 12))})',
      () async {
        final client = _Client();
        final reporter = AnonymousCrashReporter(
          client,
          _Platform(),
          diagnosticsCollector: (_) async => invalid,
        )..setEnabled(true);
        addTearDown(reporter.dispose);
        await reporter.record(kind: 'flutter', error: StateError('synthetic'));
        final payload =
            jsonDecode(client.reports.single.advancedDiagnostics!) as Map;
        expect(payload['reportMode'], 'advanced');
        expect(payload['advanced'], {
          'available': false,
          'reason': 'collection_failed',
        });
        expect(
          (payload['crashContext'] as Map)['message'],
          contains('synthetic'),
        );
      },
    );
  }

  test('manual exports accept only bounded advanced reports', () {
    final report = buildRedactedDiagnosticsText(
      version: _version,
      profile: _profile,
      isTelevision: true,
      diagnostics: {},
      generatedAt: DateTime.now(),
      advancedContext: {'settings': {}},
    );
    expect(() => validateAdvancedDiagnosticsExport(report), returnsNormally);
    for (final invalid in [
      'not JSON',
      '[]',
      '{}',
      '{"schema":"tetotv-explicit-diagnostics-v3","reportMode":"standard"}',
      'x' * 480001,
    ]) {
      expect(
        () => validateAdvancedDiagnosticsExport(invalid),
        throwsFormatException,
      );
    }
  });
}

const _version = AppVersionInfo(name: '1.0.88', code: 410088);
const _profile = TvDeviceProfile(
  manufacturer: 'Fixture',
  model: 'TV',
  sdk: 37,
  abis: ['arm64-v8a'],
  displayModes: [],
  hdrTypes: [],
  codecs: [],
  audioOutputs: [],
);
String _attachment(CrashDiagnosticTrigger trigger) =>
    buildRedactedDiagnosticsText(
      version: _version,
      profile: _profile,
      isTelevision: true,
      diagnostics: {},
      generatedAt: DateTime.now(),
      automaticCrashContext: trigger.toJson(),
      advancedContext: {
        'aniyomi': {'sourceCount': 2},
        'settings': {'accessToken': 'never-share-secret'},
        'sourceUrl': 'https://private.example/synthetic',
      },
    );

class _Client implements AnonymousCrashReportClient {
  bool fail = false;
  final reports = <AnonymousCrashReport>[];
  @override
  Future<void> send(AnonymousCrashReport report) async {
    reports.add(report);
    if (fail) throw StateError('offline');
  }
}

class _Platform implements AnonymousCrashPlatform {
  bool enabled = false;
  Map<String, Object?>? pendingReport;
  final stored = <Map<String, Object?>>[];
  final acknowledged = <String>[];
  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  Future<bool> store(Map<String, Object?> value) async {
    if (!enabled) return false;
    stored.add(value);
    pendingReport = value;
    return true;
  }

  @override
  Future<Map<String, Object?>?> pending() async => pendingReport;
  @override
  Future<void> acknowledge(String id) async {
    acknowledged.add(id);
    pendingReport = null;
  }

  @override
  Future<void> clear() async {
    pendingReport = null;
  }

  @override
  Future<AppVersionInfo> appVersion() async => _version;
  @override
  Future<TvDeviceProfile> deviceProfile() async => _profile;
  @override
  Future<bool> isTelevision() async => true;
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.firstStatus);
  final int firstStatus;
  final bodies = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    bodies.add(options.data.toString());
    return ResponseBody.fromString(
      '{}',
      bodies.length == 1 ? firstStatus : 202,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
