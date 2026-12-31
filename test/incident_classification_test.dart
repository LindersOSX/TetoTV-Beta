import 'package:anime_tv/core/diagnostics/incident_classification.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'severity follows impact and framework errors do not prove process exit',
    () {
      for (final entry in {
        IncidentImpact.cosmetic: 'low',
        IncidentImpact.retryable: 'medium',
        IncidentImpact.blocked: 'high',
        IncidentImpact.unhandled: 'high',
      }.entries) {
        final error = IncidentClassification.error(entry.key);
        final parsed = IncidentClassification.fromReport(
          'platform',
          error.marker,
        );
        expect(parsed.type, 'error');
        expect(parsed.severity, entry.value);
        expect(parsed.impact, entry.key);
      }
      for (final kind in ['native', 'java', 'anr']) {
        final parsed = IncidentClassification.fromReport(
          kind,
          IncidentClassification.error(IncidentImpact.cosmetic).marker,
        );
        expect(parsed.type, 'crash');
        expect(parsed.severity, 'critical');
      }
    expect(IncidentClassification.fromReport('java', 'exit_context process_role=aniyomi_worker').severity, 'high');
    expect(IncidentClassification.fromReport('flutter', '').type, 'error');
      expect(
        IncidentClassification.fromReport(
          'platform',
          '',
          message: 'Handled playback error',
        ).severity,
        'medium',
      );
      expect(
        IncidentClassification.fromReport(
          'platform',
          'incident_v1 type=error severity=low handling=handled impact=blocked',
        ).severity,
        'high',
      );
    },
  );
  test(
    'diagnostic forwarding ignores routine events and reporting recursion',
    () {
      final received = <DiagnosticIncident>[];
      diagnosticIncidentListener = received.add;
      addTearDown(() => diagnosticIncidentListener = null);
      for (final component in [
        'flutter',
        'platform',
        'crash-report',
        'diagnostic-export',
        'telemetry',
      ]) {
        publishDiagnosticIncident(
          DiagnosticIncident(
            component: component,
            severity: 'error',
            message: 'failed',
          ),
        );
      }
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'provider-health',
          severity: 'warning',
          message: 'Provider recovered',
        ),
      );
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'stream-search',
          severity: 'info',
          message: 'No results',
        ),
      );
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'player',
          severity: 'debug',
          message: 'failed trace sample',
        ),
      );
      expect(received, isEmpty);
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'stream-preflight',
          severity: 'info',
          message: 'status=failed reason=timeout',
        ),
      );
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'service-request',
          severity: 'warning',
          message: 'AniList request failed',
        ),
      );
      publishDiagnosticIncident(
        const DiagnosticIncident(
          component: 'player-release',
          severity: 'error',
          message: 'Teardown did not complete',
        ),
      );
      expect(received, hasLength(3));
      diagnosticIncidentListener = (_) => throw StateError('listener failure');
      expect(() => publishDiagnosticIncident(received.first), returnsNormally);
    },
  );
}
