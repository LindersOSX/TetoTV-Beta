/// Already-redacted diagnostic failures. Kept dependency-free to avoid a
/// database/reporter import cycle. Delivery never blocks a SQLite transaction.
class DiagnosticIncident {
  const DiagnosticIncident({
    required this.component,
    required this.severity,
    required this.message,
    this.context,
  });
  final String component, severity, message;
  final Object? context;
}

void Function(DiagnosticIncident)? diagnosticIncidentListener;

void publishDiagnosticIncident(DiagnosticIncident incident) {
  final component = incident.component.toLowerCase();
  // Global hooks report the original exception separately. Reporting/export
  // failures must never recursively generate their own reports.
  if (component == 'flutter' ||
      component == 'platform' ||
      RegExp(
        r'diagnostic|crash-report|support-report|telemetry|reporting',
      ).hasMatch(component)) {
    return;
  }
  final failure =
      incident.severity == 'error' ||
      incident.severity == 'fatal' ||
      RegExp(
        r'\b(failed|failure|error|unavailable|timeout|invalid|incomplete)\b|timed out|could not|not enough',
        caseSensitive: false,
      ).hasMatch(incident.message);
  if (!failure || incident.severity == 'debug') return;
  try {
    diagnosticIncidentListener?.call(incident);
  } catch (_) {
    /* Never break diagnostics or the app. */
  }
}
