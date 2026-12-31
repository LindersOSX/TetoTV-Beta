import 'dart:convert';

import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:anime_tv/core/diagnostics/playback_performance_diagnostics.dart';
import 'package:anime_tv/core/diagnostics/playback_session_diagnostics.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows device projection retains technical version, not identity', () {
    expect(
      windowsDeviceDiagnostics(
        operatingSystemVersion:
            '"Windows 11 Pro" 10.0 (Build 26200) private-user-name',
        architecture: 'x86_64',
      ),
      {
        'platform': 'windows',
        'architecture': 'x86_64',
        'osMajor': 10,
        'osMinor': 0,
        'osBuild': 26200,
        'hardwareProbeStatus': 'not_probed',
        'decoderEvidence': 'playback_performance',
      },
    );
    final invalid = windowsDeviceDiagnostics(
      operatingSystemVersion: 'private-user-name',
      architecture: 'private-host-name',
    );
    expect(invalid['architecture'], 'unknown');
    expect(invalid.containsKey('osBuild'), isFalse);
    expect(jsonEncode(invalid), isNot(contains('private')));
  });

  test(
    'Windows support report identifies a desktop, not an unknown Android TV',
    () {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = previous);
      final report =
          jsonDecode(
                buildRedactedDiagnosticsText(
                  version: const AppVersionInfo(name: '1.0.84', code: 410084),
                  profile: const TvDeviceProfile.unknown(),
                  isTelevision: false,
                  diagnostics: const {},
                  generatedAt: DateTime.utc(2026, 10, 18),
                ),
              )
              as Map;
      expect(report['deviceClass'], 'desktop');
      final device = report['deviceCapabilities'] as Map;
      expect(device['platform'], 'windows');
      expect(
        device['architecture'],
        isIn(['x86_64', 'arm64', 'x86', 'unknown']),
      );
      expect(device['hardwareProbeStatus'], 'not_probed');
      expect(device.containsKey('sdk'), isFalse);
      expect(device.containsKey('codecs'), isFalse);
    },
  );

  test('session summaries use codec evidence from the same playback attempt', () {
    final now = DateTime.utc(2026, 10, 18, 3);
    const id = 'pbs-abcdefghijklmnopqrstuvwx';
    final events = [
      {
        'timestamp': now.toIso8601String(),
        'component': playbackSessionDiagnosticComponent,
        'context': {
          'session_id': id,
          'sequence': 1,
          'stage': 'stream_opened',
          'status': 'opened',
          'attempt': 2,
        },
      },
    ];
    Map<String, Object?> metrics(String sessionId, int attempt, String codec) {
      final accumulator = PlaybackPerformanceAccumulator(
        sessionId: sessionId,
        attempt: attempt,
        startedAt: now,
        sourceKind: 'torrent',
        requestedDecoder: 'hardware_adaptive',
      );
      accumulator.addSample({
        'timestamp': now.toIso8601String(),
        'elapsedMs': 0,
        'codec': codec,
        'activeHwdec': 'd3d11va-copy',
        'width': 1920,
        'height': 1080,
      });
      return accumulator.snapshot();
    }

    Map session(Map<String, Object?> value) =>
        (value['playbackSessions']! as List).single as Map;
    final wrongAttempt = metrics(id, 1, 'h264');
    final wrongSession = metrics('pbs-anotherSession12345678', 2, 'h264');
    final isolated = derivePlaybackSessionDiagnostics(
      events,
      performanceSnapshots: [wrongAttempt, wrongSession],
    );
    expect(session(isolated)['codec'], 'unknown');
    expect(session(isolated).containsKey('activeHwdec'), isFalse);

    final unverifiedAttempt = derivePlaybackSessionDiagnostics(
      [
        {
          ...events.single,
          'context': {...events.single['context']! as Map}..remove('attempt'),
        },
      ],
      performanceSnapshots: [wrongAttempt],
    );
    expect(session(unverifiedAttempt)['codec'], 'unknown');

    final snapshots = [wrongAttempt, metrics(id, 2, 'hevc'), wrongSession];
    final derived = derivePlaybackSessionDiagnostics(
      events,
      performanceSnapshots: snapshots,
    );
    expect(session(derived)['codec'], 'hevc');
    expect(session(derived)['activeHwdec'], 'd3d11va-copy');
    expect(session(derived)['metricsAttempt'], 2);
    expect(session(derived)['width'], 1920);
    expect(session(derived)['height'], 1080);
    // A hardware API is not a decoder implementation; do not conflate them.
    expect(session(derived)['decoderName'], 'unknown');
    expect(session(derived)['eventCount'], 1);

    // The crash-history attachment re-derives sessions: it must retain metrics.
    final attached = attachRecentCrashSummaries(
      {'diagnosticEvents': events, 'playbackPerformance': snapshots},
      [],
      now: now,
    );
    expect(session(attached)['codec'], 'hevc');
    expect(session(attached)['activeHwdec'], 'd3d11va-copy');
    expect(
      ((attached['playbackSessionComparison']! as Map)['working']
          as Map?)?['codec'],
      anyOf(isNull, 'hevc'),
    );
  });
}
