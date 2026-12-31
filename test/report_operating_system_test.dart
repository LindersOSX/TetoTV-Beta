import 'dart:convert';

import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:anime_tv/core/diagnostics/report_operating_system.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'explicit reports separate OS release/build from Android API and app build',
    () {
      final old = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = old);
      final profile = TvDeviceProfile.fromMap({
        'sdk': 35,
        'osVersion': '15',
        'osBuild': 'AP3A.241105.008',
      });
      final report =
          jsonDecode(
                buildRedactedDiagnosticsText(
                  version: const AppVersionInfo(name: '1.0.84', code: 410084),
                  profile: profile,
                  isTelevision: true,
                  diagnostics: const {},
                  generatedAt: DateTime.utc(2026),
                ),
              )
              as Map;
      expect(report['operatingSystem'], {
        'name': 'android',
        'version': '15',
        'build': 'AP3A.241105.008',
      });
      expect((report['deviceCapabilities'] as Map)['sdk'], 35);
      expect((report['app'] as Map)['build'], 410084);
    },
  );

  test(
    'Windows reports contain OS build rather than a made-up Android API level',
    () {
      final old = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = old);
      final os = ReportOperatingSystem.current(const TvDeviceProfile.unknown());
      expect(os.name, 'windows');
      expect(int.tryParse(os.build), isNotNull);
      expect(os.toJson().containsKey('sdk'), isFalse);
    },
  );

  test(
    'crash retry keeps recorded OS metadata without changing broker envelope',
    () {
      const os = ReportOperatingSystem(
        name: 'android',
        version: '14',
        build: 'UP1A.231005.007',
      );
      final report = AnonymousCrashReport(
        reportId: 'dart-test',
        kind: 'flutter',
        message: 'Test',
        stack:
            'operating_system=windows os_version=wrong os_build=wrong\n#0 test',
        occurredAt: DateTime.utc(2026),
        appVersion: '1.0.84',
        buildNumber: 410084,
        androidSdk: 34,
        abi: 'arm64-v8a',
        deviceClass: 'phone',
        operatingSystem: os,
      );
      final saved = report.toLocalJson();
      final restored = ReportOperatingSystem.fromStored(saved);
      expect(restored.toJson(), os.toJson());
      expect(
        report.toWireJson()['stack'],
        startsWith(
          'operating_system=android os_version=14 os_build=UP1A.231005.007',
        ),
      );
      expect(report.toWireJson()['stack'], isNot(contains('os_build=wrong')));
      expect(report.toWireJson().containsKey('os_name'), isFalse);
      expect(ReportOperatingSystem.fromStored({}).build, 'unknown');
      expect(
        ReportOperatingSystem.fromStored({
          'os_name': 'private-host',
          'os_build': 'https://private.example/secret',
        }).toJson(),
        {'name': 'unknown', 'version': 'unknown', 'build': 'unknown'},
      );
    },
  );
}
