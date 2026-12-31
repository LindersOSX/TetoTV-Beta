import 'dart:convert';
import 'package:anime_tv/core/diagnostics/incident_classification.dart';

/// Captured crash identity is distinct from the app/runtime collecting context.
class CrashDiagnosticTrigger {
  const CrashDiagnosticTrigger({
    required this.eventId,
    required this.occurredAt,
    required this.appVersion,
    required this.buildNumber,
    required this.recovered,
    this.kind = 'unknown',
    this.message = '',
    this.stack = '',
    this.operatingSystem,
    this.deviceClass,
    this.abi,
    this.androidSdk,
  });

  final String eventId;
  final DateTime occurredAt;
  final String appVersion;
  final int buildNumber;
  final bool recovered;
  final String kind, message, stack;
  final Map<String, Object?>? operatingSystem;
  final String? deviceClass, abi;
  final int? androidSdk;

  Map<String, Object?> toJson() => {
    'eventId': eventId,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'appVersion': appVersion,
    'buildNumber': buildNumber,
    'kind': kind,
    ...IncidentClassification.fromReport(
      kind,
      stack,
      message: message,
    ).toJson(),
    'message': message,
    'stack': stack,
    'operatingSystem': ?operatingSystem,
    'deviceClass': ?deviceClass,
    'abi': ?abi,
    'androidSdk': ?androidSdk,
    'collectionStage': recovered ? 'recovered_report' : 'current_process',
    'runtimeAtCrashGuaranteed': false,
  };
}

typedef CrashDiagnosticsCollector =
    Future<String> Function(CrashDiagnosticTrigger trigger);

String unavailableCrashDiagnostics(
  CrashDiagnosticTrigger trigger,
  String reason,
) => jsonEncode({
  'schema': 'tetotv-crash-diagnostics-v1',
  'reportMode': 'advanced',
  'generatedAt': DateTime.now().toUtc().toIso8601String(),
  'crashContext': trigger.toJson(),
  'advanced': {'available': false, 'reason': reason},
});
