enum IncidentImpact {
  cosmetic,
  retryable,
  blocked,
  unhandled,
  processExit,
  notResponding,
  workerExit,
}

/// Impact assessment, not a diagnosis or an assertion that Flutter terminated.
class IncidentClassification {
  const IncidentClassification(
    this.type,
    this.severity,
    this.handling,
    this.impact,
  );
  final String type, severity, handling;
  final IncidentImpact impact;

  factory IncidentClassification.error(
    IncidentImpact impact, {
    String handling = 'handled',
  }) => IncidentClassification(
    'error',
    switch (impact) {
      IncidentImpact.cosmetic => 'low',
      IncidentImpact.retryable => 'medium',
      _ => 'high',
    },
    handling,
    impact,
  );

  String get marker =>
      'incident_v1 type=$type severity=$severity handling=$handling impact=${impact.name}';
  Map<String, Object?> toJson() => {
    'reportType': type,
    'severity': severity,
    'handling': handling,
    'impact': impact.name,
    'severityBasis': 'observed_impact_rules_v1',
  };

  static IncidentClassification fromReport(
    String kind,
    String stack, {
    String message = '',
  }) {
    // A client-supplied annotation can never downgrade a confirmed OS exit.
    if (kind == 'native' || kind == 'java') {
      if (RegExp(r'\bprocess_role=aniyomi_worker\b').hasMatch(stack)) {
        return const IncidentClassification(
          'crash',
          'high',
          'isolated_worker',
          IncidentImpact.workerExit,
        );
      }
      return const IncidentClassification(
        'crash',
        'critical',
        'process_exit',
        IncidentImpact.processExit,
      );
    }
    if (kind == 'anr') {
      return const IncidentClassification(
        'crash',
        'critical',
        'not_responding',
        IncidentImpact.notResponding,
      );
    }
    final match = RegExp(
      r'^incident_v1 type=error severity=(low|medium|high) handling=(handled|unhandled|observed) impact=(cosmetic|retryable|blocked|unhandled)$',
      multiLine: true,
    ).firstMatch(stack);
    if (match != null) {
      final result = IncidentClassification.error(
        IncidentImpact.values.byName(match.group(3)!),
        handling: match.group(2)!,
      );
      if (result.severity == match.group(1)) return result;
    }
    if (message.startsWith('Handled ')) {
      return IncidentClassification.error(IncidentImpact.retryable);
    }
    return IncidentClassification.error(
      IncidentImpact.unhandled,
      handling: 'unhandled',
    );
  }
}
