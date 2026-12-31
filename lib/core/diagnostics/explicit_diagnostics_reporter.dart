import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:anime_tv/core/config/app_config.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_stack.dart';
import 'package:anime_tv/core/diagnostics/incident_classification.dart';
import 'package:anime_tv/core/diagnostics/report_operating_system.dart';
import 'package:anime_tv/core/diagnostics/os_exit_diagnostics.dart';
import 'package:anime_tv/core/diagnostics/ui_diagnostic_context.dart';
import 'package:anime_tv/core/diagnostics/playback_performance_diagnostics.dart';
import 'package:anime_tv/core/diagnostics/playback_session_diagnostics.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:dio/dio.dart';

/// Large enough to retain the complete bounded on-device diagnostics ring in
/// normal operation, while still protecting the public support endpoint from
/// unbounded uploads.
const maximumExplicitDiagnosticsCharacters = 480000;
const maximumRecentCrashSummaries = 12;

Map<String, Object?> attachRecentCrashSummaries(
  Map<String, Object?> diagnostics,
  List<Map<String, Object?>> summaries, {
  DateTime? now,
  int sourceDroppedOutsideWindow = 0,
  int sourceDroppedForCapacity = 0,
  Map<String, Object?> sourceExitHistory = const {},
}) {
  final end = (now ?? DateTime.now()).toUtc();
  final start = end.subtract(diagnosticHistoryWindow);
  final retained = <Map<String, Object?>>[];
  var outsideWindow = 0;
  final ordered = [...summaries]
    ..sort((left, right) {
      final a = _crashTimestamp(left)?.millisecondsSinceEpoch ?? 0;
      final b = _crashTimestamp(right)?.millisecondsSinceEpoch ?? 0;
      return a.compareTo(b);
    });
  for (final summary in ordered) {
    final timestamp = _crashTimestamp(summary);
    if (timestamp == null ||
        timestamp.isBefore(start) ||
        timestamp.isAfter(end)) {
      outsideWindow++;
      continue;
    }
    final kind = switch (summary['kind']?.toString()) {
      'java' => 'java',
      'native' => 'native',
      'anr' => 'anr',
      'flutter' => 'flutter',
      _ => 'platform',
    };
    final classification = IncidentClassification.fromReport(
      kind,
      summary['stack']?.toString() ?? '',
      message: summary['message']?.toString() ?? '',
    );
    retained.add({
      'timestamp': timestamp.toIso8601String(),
      'appVersion': _safeVersion(summary['app_version']?.toString() ?? '0.0.0'),
      'buildNumber': summary['build_number'] is num
          ? (summary['build_number']! as num).toInt().clamp(1, 999999999)
          : 1,
      'buildAttribution':
          summary['app_version'] is String &&
              _safeVersion(summary['app_version']! as String) != '0.0.0' &&
              summary['build_number'] is num &&
              (summary['build_number']! as num) >= 1
          ? 'recorded'
          : 'unknown',
      'operatingSystem': ReportOperatingSystem.fromStored(summary).toJson(),
      'component': classification.type == 'crash'
          ? 'native-crash'
          : 'app-error',
      'severity': classification.type == 'crash'
          ? 'fatal'
          : classification.severity == 'low'
          ? 'warning'
          : 'error',
      'reportType': classification.type,
      'incidentSeverity': classification.severity,
      'handling': classification.handling,
      'kind': kind,
      'message': redactDiagnosticValue(
        summary['message']?.toString() ?? 'TetoTV stopped unexpectedly.',
        maximum: 500,
      ),
      if (summary['stack'] case final Object stack)
        'context': {'stack': redactDiagnosticStack(stack.toString())},
    });
  }
  final capacityDrop = retained.length > maximumRecentCrashSummaries
      ? retained.length - maximumRecentCrashSummaries
      : 0;
  final bounded = retained.length > maximumRecentCrashSummaries
      ? retained.sublist(retained.length - maximumRecentCrashSummaries)
      : retained;
  final playbackDiagnostics = derivePlaybackSessionDiagnostics(
    diagnostics['diagnosticEvents'],
    performanceSnapshots: diagnostics['playbackPerformance'],
    interruptions: [
      for (final crash in bounded)
        if (crash['handling'] != 'isolated_worker')
          if (_crashTimestamp(crash) case final DateTime timestamp)
            PlaybackDiagnosticInterruption(
              timestamp: timestamp,
              reasonCode: switch (crash['kind']?.toString()) {
                'native' => 'native_crash',
                'java' => 'java_crash',
                'anr' => 'anr',
                'flutter' => 'flutter_crash',
                _ => 'platform_crash',
              },
            ),
    ],
  );
  return {
    ...diagnostics,
    // Re-derive persisted sessions with the platform crash timeline attached.
    // A process death cannot write its own final playback event, so without
    // this correlation the last failed session remains misleadingly active.
    ...playbackDiagnostics,
    'recentCrashSummaryWindow': {
      'schema': 'tetotv-local-crash-summaries-v1',
      'hours': diagnosticHistoryWindow.inHours,
      'startsAt': start.toIso8601String(),
      'endsAt': end.toIso8601String(),
      'ordering': 'oldest-first',
      'capacity': maximumRecentCrashSummaries,
      'retainedCount': bounded.length,
      'droppedOutsideWindow':
          sourceDroppedOutsideWindow.clamp(0, 0x7fffffff) + outsideWindow,
      'droppedForCapacity':
          sourceDroppedForCapacity.clamp(0, 0x7fffffff) + capacityDrop,
    },
    'recentCrashSummaries': bounded,
    'recentProcessExitHistory': sanitizeProcessExitHistory(
      sourceExitHistory,
      now: end,
    ),
  };
}

DateTime? _crashTimestamp(Map<String, Object?> value) {
  if (value['occurred_at_ms'] case final num milliseconds) {
    return DateTime.fromMillisecondsSinceEpoch(
      milliseconds.toInt(),
      isUtc: true,
    );
  }
  if (value['timestamp'] case final String iso) {
    return DateTime.tryParse(iso)?.toUtc();
  }
  if (value['occurred_at'] case final String iso) {
    return DateTime.tryParse(iso)?.toUtc();
  }
  return null;
}

class ExplicitDiagnosticsReport {
  const ExplicitDiagnosticsReport({
    required this.eventId,
    required this.submittedAt,
    required this.appVersion,
    required this.buildNumber,
    required this.androidSdk,
    required this.abi,
    required this.deviceClass,
    required this.report,
  });

  final String eventId;
  final DateTime submittedAt;
  final String appVersion;
  final int buildNumber;
  final int androidSdk;
  final String abi;
  final String deviceClass;
  final String report;

  factory ExplicitDiagnosticsReport.fromSnapshot({
    required AppVersionInfo version,
    required TvDeviceProfile profile,
    required bool isTelevision,
    required Map<String, Object?> diagnostics,
    Map<String, Object?>? advancedContext,
    DateTime? submittedAt,
    Random? random,
  }) {
    final timestamp = (submittedAt ?? DateTime.now()).toUtc();
    return ExplicitDiagnosticsReport(
      eventId: _newEventId(random ?? Random.secure()),
      submittedAt: timestamp,
      appVersion: _safeVersion(version.name),
      buildNumber: version.code.clamp(1, 999999999),
      androidSdk: profile.sdk.clamp(24, 99),
      abi: _safeAbi(profile.abis.firstOrNull ?? 'unknown'),
      deviceClass: isTelevision ? 'tv' : 'phone',
      report: buildRedactedDiagnosticsText(
        version: version,
        profile: profile,
        isTelevision: isTelevision,
        diagnostics: diagnostics,
        advancedContext: advancedContext,
        generatedAt: timestamp,
      ),
    );
  }

  Map<String, Object?> toWireJson() => {
    'schema_version': 1,
    // This random value belongs to this button press only. It is neither an
    // installation ID nor a device ID and exists only to make retries safe.
    'event_id': eventId,
    'submitted_at': submittedAt.toIso8601String(),
    'app_version': appVersion,
    'build_number': buildNumber,
    'android_sdk': androidSdk,
    'abi': abi,
    'device_class': deviceClass,
    'report': report,
  };
}

class ExplicitDiagnosticsAcknowledgement {
  const ExplicitDiagnosticsAcknowledgement({
    required this.reference,
    required this.duplicate,
  });

  final String reference;
  final bool duplicate;
}

enum DiagnosticsShareFailure {
  unknown,
  cancelled,
  timeout,
  networkUnavailable,
  rateLimited,
  reportTooLarge,
  reportRejected,
  invalidConfirmation,
  channelUnavailable,
  unsafeConfiguration,
}

class DiagnosticsShareException implements Exception {
  const DiagnosticsShareException(
    this.message, {
    this.failure = DiagnosticsShareFailure.unknown,
  });

  final String message;
  final DiagnosticsShareFailure failure;

  @override
  String toString() => message;
}

typedef DiagnosticsRetryDelay = Future<void> Function(Duration duration);

abstract interface class ExplicitDiagnosticsReportApi {
  Future<ExplicitDiagnosticsAcknowledgement> send(
    ExplicitDiagnosticsReport report,
  );
}

class ExplicitDiagnosticsReportClient implements ExplicitDiagnosticsReportApi {
  ExplicitDiagnosticsReportClient({
    Dio? dio,
    String? baseUrl,
    DiagnosticsRetryDelay? retryDelay,
    this.cancelToken,
    Duration overallTimeout = const Duration(seconds: 30),
  }) : assert(overallTimeout > Duration.zero),
       _origin = _validatedOrigin(
         (baseUrl ?? AppConfig.diagnosticReportBaseUrl).trim(),
       ),
       _retryDelay = retryDelay ?? Future<void>.delayed,
       _overallTimeout = overallTimeout,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 6),
               sendTimeout: const Duration(seconds: 6),
               receiveTimeout: const Duration(seconds: 10),
             ),
           );

  final String _origin;
  final Dio _dio;
  final DiagnosticsRetryDelay _retryDelay;
  final CancelToken? cancelToken;
  final Duration _overallTimeout;

  static const _cancelled = DiagnosticsShareException(
    'Sending was cancelled. Support may have received the report, but delivery was not confirmed.',
    failure: DiagnosticsShareFailure.cancelled,
  );
  static const _timedOut = DiagnosticsShareException(
    'Sending took too long, so TetoTV stopped waiting. Support may have received the report, but no confirmation arrived. You can try again.',
    failure: DiagnosticsShareFailure.timeout,
  );

  @override
  Future<ExplicitDiagnosticsAcknowledgement> send(
    ExplicitDiagnosticsReport report,
  ) async {
    if (cancelToken?.isCancelled ?? false) throw _cancelled;
    final requestCancel = CancelToken();
    final result = Completer<ExplicitDiagnosticsAcknowledgement>();
    final elapsed = Stopwatch()..start();
    var finished = false;

    void stop(DiagnosticsShareException error) {
      if (finished) return;
      finished = true;
      // Cancel the actual transport as well as resolving the caller. An
      // interceptor or adapter that ignores cancellation must not keep the
      // screen busy, and its eventual acknowledgement must not become success.
      requestCancel.cancel();
      result.completeError(error);
    }

    final deadline = Timer(_overallTimeout, () => stop(_timedOut));
    unawaited(cancelToken?.whenCancel.then((_) => stop(_cancelled)));
    unawaited(() async {
      try {
        final acknowledgement = await _sendWithRetries(report, requestCancel);
        if (finished) return;
        if (elapsed.elapsed >= _overallTimeout) {
          stop(_timedOut);
          return;
        }
        finished = true;
        result.complete(acknowledgement);
      } catch (error, stack) {
        if (finished) return;
        finished = true;
        result.completeError(error, stack);
      }
    }());

    try {
      return await result.future;
    } finally {
      finished = true;
      deadline.cancel();
      elapsed.stop();
    }
  }

  Future<ExplicitDiagnosticsAcknowledgement> _sendWithRetries(
    ExplicitDiagnosticsReport report,
    CancelToken requestCancel,
  ) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      if (requestCancel.isCancelled) throw _cancelled;
      late final Response<Object?> response;
      try {
        response = await _dio.post<Object?>(
          '$_origin/v1/diagnostic-reports',
          data: report.toWireJson(),
          cancelToken: requestCancel,
          options: Options(
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            sendTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 10),
            followRedirects: false,
            maxRedirects: 0,
            responseType: ResponseType.json,
            validateStatus: (_) => true,
          ),
        );
      } on DioException catch (error) {
        if (requestCancel.isCancelled ||
            error.type == DioExceptionType.cancel) {
          throw _cancelled;
        }
        if (error.error is FormatException) {
          throw const DiagnosticsShareException(
            'The diagnostic service returned an invalid confirmation. Try again.',
            failure: DiagnosticsShareFailure.invalidConfirmation,
          );
        }
        if (attempt < 2 && _retryableDioFailure(error)) {
          await _waitBeforeRetry(attempt, requestCancel);
          continue;
        }
        if (error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.sendTimeout ||
            error.type == DioExceptionType.receiveTimeout ||
            error.type == DioExceptionType.transformTimeout) {
          throw _timedOut;
        }
        throw const DiagnosticsShareException(
          'Could not confirm that support received this report. Check the connection and try again.',
          failure: DiagnosticsShareFailure.networkUnavailable,
        );
      }

      if (requestCancel.isCancelled) throw _cancelled;
      final status = response.statusCode ?? 0;
      if (status == 202) {
        final data = response.data;
        if (data is Map) {
          final delivery = data['status'];
          final reference = data['incident_id'];
          if ((delivery == 'posted' || delivery == 'duplicate') &&
              reference is String &&
              RegExp(r'^[A-Za-z0-9_-]{16,40}$').hasMatch(reference)) {
            return ExplicitDiagnosticsAcknowledgement(
              reference: reference,
              duplicate: delivery == 'duplicate',
            );
          }
        }
        throw const DiagnosticsShareException(
          'The diagnostic service returned an invalid confirmation. Try again.',
          failure: DiagnosticsShareFailure.invalidConfirmation,
        );
      }
      if (status == 503 && attempt < 2) {
        await _waitBeforeRetry(attempt, requestCancel);
        continue;
      }
      if (status == 429) {
        throw const DiagnosticsShareException(
          'Too many diagnostic reports were sent. Wait one minute and try again.',
          failure: DiagnosticsShareFailure.rateLimited,
        );
      }
      if (status == 413) {
        throw const DiagnosticsShareException(
          'The diagnostic report was too large to send. Refresh Diagnostics and try again.',
          failure: DiagnosticsShareFailure.reportTooLarge,
        );
      }
      if (status == 400 || status == 415) {
        throw const DiagnosticsShareException(
          'The diagnostic service rejected this report. Refresh Diagnostics and try again.',
          failure: DiagnosticsShareFailure.reportRejected,
        );
      }
      throw const DiagnosticsShareException(
        'The Discord diagnostic channel is temporarily unavailable. Try again shortly.',
        failure: DiagnosticsShareFailure.channelUnavailable,
      );
    }
    throw const DiagnosticsShareException(
      'The Discord diagnostic channel is temporarily unavailable. Try again shortly.',
      failure: DiagnosticsShareFailure.channelUnavailable,
    );
  }

  Future<void> _waitBeforeRetry(int attempt, CancelToken requestCancel) =>
      Future.any([
        _retryDelay(Duration(milliseconds: 350 * (attempt + 1))),
        requestCancel.whenCancel.then((_) => throw _cancelled),
      ]);

  static String _validatedOrigin(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const DiagnosticsShareException(
        'The diagnostic service is not configured safely.',
        failure: DiagnosticsShareFailure.unsafeConfiguration,
      );
    }
    return uri.origin;
  }
}

bool _retryableDioFailure(DioException error) => switch (error.type) {
  DioExceptionType.connectionTimeout ||
  DioExceptionType.sendTimeout ||
  DioExceptionType.receiveTimeout ||
  DioExceptionType.transformTimeout ||
  DioExceptionType.connectionError ||
  DioExceptionType.unknown => true,
  _ => false,
};

String buildRedactedDiagnosticsText({
  required AppVersionInfo version,
  required TvDeviceProfile profile,
  required bool isTelevision,
  required Map<String, Object?> diagnostics,
  required DateTime generatedAt,
  UiDiagnosticContext? uiDiagnostics,
  Map<String, Object?>? advancedContext,
  Map<String, Object?>? automaticCrashContext,
}) {
  // This section has a closed numeric/enum schema. Rebuild it separately at
  // this exact export boundary: the generic redactor intentionally considers
  // names such as path unsafe, but must not destroy validated metrics.
  // Never grant arbitrary diagnostic contexts an allowlist exemption.
  final genericDiagnostics = Map<String, Object?>.from(diagnostics)
    ..remove('playbackPerformance')
    ..remove('playbackPerformanceSchema')
    ..remove('playbackPerformanceWindow');
  if (genericDiagnostics.containsKey('recentProcessExitHistory')) {
    genericDiagnostics['recentProcessExitHistory'] = sanitizeProcessExitHistory(
      genericDiagnostics['recentProcessExitHistory'],
      now: generatedAt,
    );
  }
  final payload = <String, Object?>{
    'schema': automaticCrashContext == null
        ? 'tetotv-explicit-diagnostics-v3'
        : 'tetotv-crash-diagnostics-v1',
    'crashContext': ?automaticCrashContext,
    'reportMode': advancedContext == null ? 'standard' : 'advanced',
    'advanced': ?advancedContext,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'app': {
      'name': 'TetoTV',
      'version': _safeVersion(version.name),
      'build': version.code.clamp(1, 999999999),
    },
    'operatingSystem': ReportOperatingSystem.current(profile).toJson(),
    'deviceClass': PlatformCapabilities.windows
        ? 'desktop'
        : isTelevision
        ? 'tv'
        : 'phone',
    'deviceCapabilities': PlatformCapabilities.windows
        ? WindowsDesktopBridge.deviceDiagnostics()
        : profile.toDiagnosticsJson(),
    'serviceConfiguration': {
      'oauthPairingConfigured': AppConfig.hasAuthBroker,
      'sourcePairingConfigured': AppConfig.hasSourcePairingBroker,
      'crashReportingEndpointConfigured': AppConfig.hasCrashReportEndpoint,
      'diagnosticEndpointConfigured': AppConfig.hasDiagnosticReportEndpoint,
      'watchTogetherConfigured': AppConfig.hasWatchTogether,
      'optionalReleaseResolverConfigured': AppConfig.hasReleaseResolver,
      'oauthAndSupportShareOrigin': _sameOrigin(
        AppConfig.authBrokerBaseUrl,
        AppConfig.diagnosticReportBaseUrl,
      ),
    },
    'diagnostics': genericDiagnostics,
    // Only the recorder's closed-schema snapshot is accepted here, never an
    // arbitrary widget tree or caller-provided map. Collection is local RAM;
    // this export is only generated by the user's explicit support action.
    'uiRuntime': (uiDiagnostics ?? UiDiagnosticContext.instance).snapshot(),
    'privacy':
        '${automaticCrashContext == null ? 'Explicit user share only.' : 'Automatic advanced crash report under the crash-reporting preference. Runtime reflects collection time; persisted history may precede the crash.'} Account and tracker identity, credentials, room codes and access capabilities, display names and avatars, direct media source data, URLs, magnets, torrent hashes, local file paths, email addresses, network addresses, and media bytes are redacted.',
  };
  final fullTruncation = _SnapshotTruncation();
  final safe = _sanitizeSnapshot(
    payload,
    depth: 0,
    stringMaximum: 4000,
    listMaximum: maximumPersistedDiagnosticEvents,
    truncation: fullTruncation,
  );
  final fullPayload = _snapshotWithCompleteness(
    _attachPlaybackPerformanceForReport(
      safe,
      diagnostics,
      generatedAt: generatedAt,
      truncation: fullTruncation,
    ),
    truncation: fullTruncation,
    reducedForSize: false,
  );
  final text = const JsonEncoder.withIndent('  ').convert(fullPayload);
  if (text.length <= maximumExplicitDiagnosticsCharacters) return text;

  // Formatting must not evict evidence. Large real-world reports can exceed
  // the share bound by indentation alone; preserve the same fully redacted
  // payload before resorting to the reduced event ring below.
  final lightlyIndented = const JsonEncoder.withIndent(
    ' ',
  ).convert(fullPayload);
  if (lightlyIndented.length <= maximumExplicitDiagnosticsCharacters) {
    return lightlyIndented;
  }
  final denseText = jsonEncode(fullPayload);
  if (denseText.length <= maximumExplicitDiagnosticsCharacters) {
    return denseText;
  }

  // Preserve valid, parseable JSON if an unusual device produces an enormous
  // capability list. The normal path above retains the complete database
  // event ring.
  // This fallback keeps representative data from every section and declares
  // the reduction instead of cutting through a JSON value.
  final compactTruncation = _SnapshotTruncation();
  final compact = _sanitizeSnapshot(
    payload,
    depth: 0,
    stringMaximum: 1000,
    listMaximum: 50,
    truncation: compactTruncation,
  );
  final compactPayload = _snapshotWithCompleteness(
    _attachPlaybackPerformanceForReport(
      compact,
      diagnostics,
      generatedAt: generatedAt,
      truncation: compactTruncation,
    ),
    truncation: compactTruncation,
    reducedForSize: true,
    fullSanitizedCharacters: text.length,
    preReductionTruncation: fullTruncation,
  );
  final compactText = const JsonEncoder.withIndent(' ').convert(compactPayload);
  if (compactText.length <= maximumExplicitDiagnosticsCharacters) {
    return compactText;
  }
  // Even pathological nested capability/event maps must not evict the most
  // recent attempt's performance evidence or make the report unshareable.
  // Keep the closed, tightly bounded performance section and explicitly mark
  // every other diagnostics section as omitted in this last-resort fallback.
  final minimalTruncation = _SnapshotTruncation()
    ..truncatedMaps = 1
    ..droppedMapFields = genericDiagnostics.length + 1;
  final minimalPayload = _snapshotWithCompleteness(
    _attachPlaybackPerformanceForReport(
      {
        'schema': payload['schema'],
        'generatedAt': payload['generatedAt'],
        'app': payload['app'],
        'deviceClass': payload['deviceClass'],
        'serviceConfiguration': payload['serviceConfiguration'],
        'diagnostics': <String, Object?>{},
        'privacy': payload['privacy'],
      },
      diagnostics,
      generatedAt: generatedAt,
      truncation: minimalTruncation,
    ),
    truncation: minimalTruncation,
    reducedForSize: true,
    fullSanitizedCharacters: text.length,
    preReductionTruncation: fullTruncation,
  );
  final minimalText = jsonEncode(minimalPayload);
  if (minimalText.length <= maximumExplicitDiagnosticsCharacters) {
    return minimalText;
  }
  throw const DiagnosticsShareException(
    'The redacted diagnostic snapshot is unexpectedly large. Refresh Diagnostics and try again.',
    failure: DiagnosticsShareFailure.reportTooLarge,
  );
}

Map<String, Object?> _attachPlaybackPerformanceForReport(
  Object? value,
  Map<String, Object?> rawDiagnostics, {
  required DateTime generatedAt,
  required _SnapshotTruncation truncation,
}) {
  final payload = Map<String, Object?>.from(value! as Map<String, Object?>);
  final safeDiagnostics = Map<String, Object?>.from(
    payload['diagnostics']! as Map<String, Object?>,
  );
  payload['diagnostics'] = safeDiagnostics;
  // Preserve this small, closed evidence section even when an unusually large
  // report must omit other diagnostics. Do not grant arbitrary data an escape
  // from the normal redaction/size limits.
  if (rawDiagnostics.containsKey('recentProcessExitHistory')) {
    safeDiagnostics['recentProcessExitHistory'] = sanitizeProcessExitHistory(
      rawDiagnostics['recentProcessExitHistory'],
      now: generatedAt,
    );
  }
  final rawEvents = rawDiagnostics['diagnosticEvents'];
  final safeEvents = safeDiagnostics['diagnosticEvents'];
  if (rawEvents is List) {
    // Keep recent close evidence in a small independent newest-first section.
    // A support service may reduce the oldest-first general event ring again;
    // that must not erase the exact teardown stages being investigated.
    final releaseEvents = rawEvents.reversed
        .where(
          (event) =>
              event is Map &&
              (event['component'] == 'player-release' ||
                  event['category'] == 'player-release'),
        )
        .take(16)
        .map(
          (event) => _sanitizeSnapshot(
            event,
            depth: 2,
            stringMaximum: 500,
            listMaximum: 16,
            truncation: truncation,
          ),
        )
        .toList(growable: false);
    if (releaseEvents.isNotEmpty) {
      safeDiagnostics['playerReleaseHistory'] = releaseEvents;
    }
    final exportedCount = safeEvents is List ? safeEvents.length : 0;
    safeDiagnostics['diagnosticEventExport'] = {
      'ordering': 'oldest-first',
      'selection': 'newest-retained-events',
      'availableCount': rawEvents.length,
      'exportedCount': exportedCount,
      'droppedForExport': rawEvents.length - exportedCount,
    };
  }
  if (!rawDiagnostics.containsKey('playbackPerformance') &&
      !rawDiagnostics.containsKey('playbackPerformanceSchema') &&
      !rawDiagnostics.containsKey('playbackPerformanceWindow')) {
    return payload;
  }
  final end = generatedAt.toUtc();
  final start = end.subtract(diagnosticHistoryWindow);
  final raw = rawDiagnostics['playbackPerformance'];
  final snapshots = <Map<String, Object?>>[];
  if (raw is List) {
    for (final item in raw.take(maximumPersistedDiagnosticEvents)) {
      final safe = sanitizePlaybackPerformanceSnapshot(item);
      if (safe.isEmpty) continue;
      final updatedAt = DateTime.parse(safe['updatedAt']! as String);
      if (updatedAt.isBefore(start) || updatedAt.isAfter(end)) continue;
      snapshots.add(safe);
    }
  }
  snapshots.sort((left, right) {
    final byTime = DateTime.parse(
      right['updatedAt']! as String,
    ).compareTo(DateTime.parse(left['updatedAt']! as String));
    if (byTime != 0) return byTime;
    final bySession = (right['sessionId']! as String).compareTo(
      left['sessionId']! as String,
    );
    return bySession != 0
        ? bySession
        : (right['attempt']! as int).compareTo(left['attempt']! as int);
  });
  final seenAttempts = <String>{};
  final retained = snapshots
      .where(
        (snapshot) =>
            seenAttempts.add('${snapshot['sessionId']}:${snapshot['attempt']}'),
      )
      .take(maximumPersistedPlaybackPerformanceAttempts)
      .toList(growable: false);
  if (raw is List && raw.length > retained.length) {
    truncation.truncatedLists++;
    truncation.droppedListItems += raw.length - retained.length;
  }
  final rawWindow = rawDiagnostics['playbackPerformanceWindow'];
  return {
    ...payload,
    'diagnostics': {
      ...safeDiagnostics,
      'playbackPerformanceSchema': playbackPerformanceSchema,
      'playbackPerformanceWindow': {
        'hours': diagnosticHistoryWindow.inHours,
        'startsAt': start.toIso8601String(),
        'endsAt': end.toIso8601String(),
        'ordering': 'newest-first',
        'capacity': maximumPersistedPlaybackPerformanceAttempts,
        'retainedCount': retained.length,
        'droppedForExport': raw is List ? raw.length - retained.length : 0,
        if (retained.isNotEmpty) ...{
          'newestRetainedAt': retained.first['updatedAt'],
          'oldestRetainedAt': retained.last['updatedAt'],
        },
        if (rawWindow is Map)
          for (final key in const [
            'invalidSnapshotCount',
            'droppedOutsideWindow',
            'droppedForCapacity',
          ])
            if (rawWindow[key] is int && (rawWindow[key] as int) >= 0)
              key: (rawWindow[key] as int).clamp(0, 1000000000),
        'dropCountScope': 'since-diagnostics-storage-created',
        if (rawWindow is Map && rawWindow['storageUnavailable'] == true)
          'storageUnavailable': true,
      },
      'playbackPerformance': retained,
    },
  };
}

Object? _sanitizeSnapshot(
  Object? value, {
  required int depth,
  required int stringMaximum,
  required int listMaximum,
  required _SnapshotTruncation truncation,
  bool retainListTail = false,
  bool aniyomiSafeContext = false,
}) {
  if (depth > 8) {
    truncation.depthLimitedValues++;
    return '[DEPTH LIMITED]';
  }
  if (value == null || value is bool || value is num) return value;
  if (value is String) {
    return _redactExplicitValue(
      value,
      maximum: stringMaximum,
      truncation: truncation,
    );
  }
  if (value is List) {
    final dropped = (value.length - listMaximum).clamp(0, 0x7fffffff);
    if (dropped > 0) {
      truncation.truncatedLists++;
      truncation.droppedListItems += dropped;
    }
    return [
      for (final item
          in retainListTail ? value.skip(dropped) : value.take(listMaximum))
        _sanitizeSnapshot(
          item,
          depth: depth + 1,
          stringMaximum: stringMaximum,
          listMaximum: listMaximum,
          truncation: truncation,
          aniyomiSafeContext: aniyomiSafeContext,
        ),
    ];
  }
  if (value is Map) {
    const mapMaximum = 300;
    final dropped = (value.length - mapMaximum).clamp(0, 0x7fffffff);
    if (dropped > 0) {
      truncation.truncatedMaps++;
      truncation.droppedMapFields += dropped;
    }
    final result = <String, Object?>{};
    final isAniyomiEvent =
        !aniyomiSafeContext && value['component'] == 'aniyomi-runtime';
    for (final entry in value.entries.take(mapMaximum)) {
      final rawKey = entry.key.toString();
      final key = _redactExplicitValue(
        rawKey,
        maximum: 80,
        truncation: truncation,
      );
      final enteringAniyomiContext = isAniyomiEvent && rawKey == 'context';
      final safeValue = enteringAniyomiContext
          ? sanitizeDiagnosticContext(entry.value, component: 'aniyomi-runtime')
          : entry.value;
      final childAniyomiSafe = aniyomiSafeContext || enteringAniyomiContext;
      result[key] = !childAniyomiSafe && _isSensitiveDiagnosticKey(rawKey)
          ? '[REDACTED]'
          : _sanitizeSnapshot(
              safeValue,
              depth: depth + 1,
              stringMaximum: stringMaximum,
              listMaximum: listMaximum,
              truncation: truncation,
              // The persisted event ring is chronological. When reduced,
              // retain its newest evidence without reversing that order.
              retainListTail: depth == 1 && rawKey == 'diagnosticEvents',
              aniyomiSafeContext: childAniyomiSafe,
            );
    }
    return result;
  }
  return _redactExplicitValue(
    value.toString(),
    maximum: 500,
    truncation: truncation,
  );
}

Map<String, Object?> _snapshotWithCompleteness(
  Object? value, {
  required _SnapshotTruncation truncation,
  required bool reducedForSize,
  int? fullSanitizedCharacters,
  _SnapshotTruncation? preReductionTruncation,
}) {
  final snapshot = value is Map<String, Object?>
      ? value
      : <String, Object?>{'snapshot': value};
  final reduced = reducedForSize || truncation.hasTruncation;
  final preReduction = preReductionTruncation?.toJson();
  return {
    ...snapshot,
    'reportCompleteness': {
      'reduced': reduced,
      'maximumReportCharacters': maximumExplicitDiagnosticsCharacters,
      'fullSanitizedCharacters': ?fullSanitizedCharacters,
      'reason': reducedForSize
          ? 'Device diagnostics exceeded the bounded share limit.'
          : truncation.hasTruncation
          ? 'One or more bounded fields were reduced.'
          : 'Complete within all configured bounds.',
      'truncation': truncation.toJson(),
      'preSizeReductionTruncation': ?preReduction,
    },
  };
}

class _SnapshotTruncation {
  int truncatedLists = 0;
  int droppedListItems = 0;
  int truncatedMaps = 0;
  int droppedMapFields = 0;
  int truncatedStrings = 0;
  int droppedStringCharacters = 0;
  int depthLimitedValues = 0;

  bool get hasTruncation =>
      truncatedLists > 0 ||
      truncatedMaps > 0 ||
      truncatedStrings > 0 ||
      depthLimitedValues > 0;

  Map<String, int> toJson() => {
    'truncatedLists': truncatedLists,
    'droppedListItems': droppedListItems,
    'truncatedMaps': truncatedMaps,
    'droppedMapFields': droppedMapFields,
    'truncatedStrings': truncatedStrings,
    'droppedStringCharacters': droppedStringCharacters,
    'depthLimitedValues': depthLimitedValues,
  };
}

bool _isSensitiveDiagnosticKey(String key) {
  final normalized = key
      .trim()
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match[1]}_${match[2]}',
      )
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  if (RegExp(
    r'(?:^|_)(?:authorization|cookie|credential|password|passcode|secret|token|api_key|client_secret|headers?|http_headers?|request_headers?|response_headers?|query|query_parameters?|endpoint|origin|base_url|room_code|capability|tracker_id|anilist_(?:media_)?id|mal_(?:media_)?id|username|user_name|display_name|member|guest|host|participant|owner|email|avatar|account_id|user_id|device_id|installation_id|advertising_id|android_id|serial|file_name|filename|path|uri|url|hostname|server_name|server_id|library_id|item_id|media_id|magnet|info_hash|torrent_hash|source_id|stream_id|media_bytes|payload_bytes|media_title|anime_title|episode_title|title|episode)(?:$|_)',
  ).hasMatch(normalized)) {
    return true;
  }

  // Third-party providers frequently emit camelCase or delimiter-free keys.
  // Compare a compact form as well so accessToken, refreshtoken, apiKey,
  // deviceId, and streamUrl receive the same treatment as snake_case fields.
  final compact = normalized.replaceAll('_', '');
  if (const [
    'authorization',
    'cookie',
    'header',
    'headers',
    'httpheader',
    'httpheaders',
    'requestheader',
    'requestheaders',
    'responseheader',
    'responseheaders',
    'query',
    'queryparameters',
    'endpoint',
    'origin',
    'baseurl',
    'credential',
    'credentials',
    'password',
    'passcode',
    'apikey',
    'encryptionkey',
    'privatekey',
    'signingkey',
    'sessionkey',
    'accesskey',
    'sharedkey',
    'cryptokey',
    'keymaterial',
    'seedphrase',
    'mnemonic',
    'clientsecret',
    'roomcode',
    'capability',
    'trackerid',
    'anilistid',
    'anilistmediaid',
    'malid',
    'malmediaid',
    'displayname',
    'member',
    'guest',
    'host',
    'participant',
    'owner',
    'avatar',
    'hostname',
    'servername',
    'serverid',
    'libraryid',
    'itemid',
    'mediaid',
    'torrenthash',
    'sourceid',
    'streamid',
    'mediabytes',
    'payloadbytes',
  ].any(compact.contains)) {
    return true;
  }
  if (compact == 'token' ||
      compact.startsWith('token') ||
      compact.endsWith('token') ||
      compact.contains('accesstoken') ||
      compact.contains('refreshtoken') ||
      compact.contains('authtoken') ||
      compact.contains('bearertoken') ||
      compact.contains('secret')) {
    return true;
  }
  if (compact.endsWith('url') ||
      compact.endsWith('uri') ||
      compact.endsWith('path')) {
    return true;
  }
  return const {
        'username',
        'displayname',
        'email',
        'avatar',
        'accountid',
        'userid',
        'deviceid',
        'installationid',
        'advertisingid',
        'androidid',
        'serial',
        'filename',
        'magnet',
        'infohash',
        'torrenthash',
        'sourceid',
        'streamid',
        'mediabytes',
        'payloadbytes',
        'bytes',
        'binary',
        'buffer',
        'body',
        'payload',
        'source',
        'rawsource',
        'stream',
        'rawstream',
        'torrent',
        'release',
        'mediatitle',
        'animetitle',
        'episodetitle',
        'title',
        'episode',
      }.contains(compact) ||
      compact.endsWith('accountid') ||
      compact.endsWith('userid') ||
      compact.endsWith('deviceid') ||
      compact.endsWith('filename');
}

String _redactExplicitValue(
  String value, {
  required int maximum,
  required _SnapshotTruncation truncation,
}) {
  var safe = redactDiagnosticValue(
    value,
    maximum: (value.length * 2 + 64).clamp(maximum, 0x7fffffff),
  );
  if (safe.length > maximum) {
    truncation.truncatedStrings++;
    truncation.droppedStringCharacters += safe.length - maximum;
    safe = safe.substring(0, maximum);
  }
  return safe;
}

bool _sameOrigin(String left, String right) {
  final a = Uri.tryParse(left.trim());
  final b = Uri.tryParse(right.trim());
  return a != null &&
      b != null &&
      a.scheme == b.scheme &&
      a.host.toLowerCase() == b.host.toLowerCase() &&
      a.port == b.port;
}

String _newEventId(Random random) {
  final bytes = List<int>.generate(24, (_) => random.nextInt(256));
  return 'diag-${base64Url.encode(bytes).replaceAll('=', '')}';
}

String _safeVersion(String value) {
  final normalized = value.trim();
  return normalized.length <= 40 &&
          RegExp(
            r'^\d+\.\d+(?:\.\d+)?(?:[-+][A-Za-z0-9.-]+)?$',
          ).hasMatch(normalized)
      ? normalized
      : '0.0.0';
}

String _safeAbi(String value) {
  final normalized = value.trim().toLowerCase();
  return const {
        'arm64-v8a',
        'armeabi-v7a',
        'x86_64',
        'x86',
      }.contains(normalized)
      ? normalized
      : 'unknown';
}
