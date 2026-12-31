import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/config/app_config.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_stack.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';
import 'package:anime_tv/core/diagnostics/incident_classification.dart';
import 'package:anime_tv/core/diagnostics/crash_diagnostic_attachment.dart';
import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart'
    show maximumExplicitDiagnosticsCharacters;
import 'package:anime_tv/core/diagnostics/report_operating_system.dart';
import 'package:anime_tv/core/diagnostics/ui_diagnostic_context.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/marketplace/domain/web_provider_search_cancelled.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/crash_diagnostics_collector.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AnonymousCrashReport {
  const AnonymousCrashReport({
    required this.reportId,
    required this.kind,
    required this.message,
    required this.stack,
    required this.occurredAt,
    required this.appVersion,
    required this.buildNumber,
    required this.androidSdk,
    required this.abi,
    required this.deviceClass,
    this.operatingSystem,
    this.advancedDiagnostics,
  });

  final String reportId;
  final String kind;
  final String message;
  final String stack;
  final DateTime occurredAt;
  final String appVersion;
  final int buildNumber;
  final int androidSdk;
  final String abi;
  final String deviceClass;
  final ReportOperatingSystem? operatingSystem;
  final String? advancedDiagnostics;

  IncidentClassification get classification =>
      IncidentClassification.fromReport(kind, stack, message: message);

  AnonymousCrashReport withAdvancedDiagnostics(String? value) =>
      AnonymousCrashReport(
        reportId: reportId,
        kind: kind,
        message: message,
        stack: stack,
        occurredAt: occurredAt,
        appVersion: appVersion,
        buildNumber: buildNumber,
        androidSdk: androidSdk,
        abi: abi,
        deviceClass: deviceClass,
        operatingSystem: operatingSystem,
        advancedDiagnostics: value,
      );

  Map<String, Object?> toLocalJson() => {
    'report_id': reportId,
    ...toWireJson(includeDiagnostics: false),
    ...?operatingSystem?.toStoredJson(),
  };

  Map<String, Object?> toWireJson({bool includeDiagnostics = true}) => {
    'schema_version': operatingSystem?.name == 'windows' ? 2 : 1,
    // Unique to this crash only. This is not an installation or device ID; it
    // makes a broker retry idempotent if the first response is lost.
    'event_id': reportId,
    'kind': kind,
    'message': message,
    // Keep the deployed broker's closed envelope compatible. OS metadata is
    // explicit in its existing trace field; local pending records also keep
    // structured fields so an OS/app upgrade cannot relabel an older crash.
    'stack': operatingSystem == null
        ? stack
        : redactDiagnosticStack(
            '${operatingSystem!.summary}\n${stack.split('\n').where((line) => !line.startsWith('operating_system=')).join('\n')}',
          ),
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'app_version': appVersion,
    'build_number': buildNumber,
    if (operatingSystem?.name == 'windows') ...{
      'os_name': 'windows',
      'os_version': operatingSystem!.version,
      'os_build': operatingSystem!.build,
    } else
      'android_sdk': androidSdk,
    'abi': abi,
    'device_class': operatingSystem?.name == 'windows'
        ? 'desktop'
        : deviceClass,
    if (includeDiagnostics && advancedDiagnostics != null)
      'advanced_diagnostics': advancedDiagnostics,
  };
}

abstract interface class AnonymousCrashReportClient {
  Future<void> send(AnonymousCrashReport report);
}

class BrokerAnonymousCrashReportClient implements AnonymousCrashReportClient {
  BrokerAnonymousCrashReportClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: _validatedBrokerOrigin(),
              connectTimeout: const Duration(seconds: 6),
              sendTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 8),
              responseType: ResponseType.json,
              followRedirects: false,
              maxRedirects: 0,
              validateStatus: (status) => status == 202,
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
            ),
          );

  final Dio _dio;

  static String _validatedBrokerOrigin() {
    final uri = Uri.tryParse(AppConfig.crashReportBaseUrl.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw StateError(
        'Anonymous crash-report endpoint is not configured safely.',
      );
    }
    return uri.origin;
  }

  @override
  Future<void> send(AnonymousCrashReport report) async {
    // New reports never silently downgrade to the retired basic-only format.
    // An outdated/unavailable receiver leaves the crash pending for retry.
    await _dio.post<void>(
      '/v1/crash-reports',
      data: report.toWireJson(),
      options: Options(
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
  }
}

abstract interface class AnonymousCrashPlatform {
  Future<void> setEnabled(bool enabled);

  Future<bool> store(Map<String, Object?> report);

  Future<Map<String, Object?>?> pending();

  Future<void> acknowledge(String reportId);

  Future<void> clear();

  Future<AppVersionInfo> appVersion();

  Future<TvDeviceProfile> deviceProfile();

  Future<bool> isTelevision();
}

class AndroidAnonymousCrashPlatform implements AnonymousCrashPlatform {
  const AndroidAnonymousCrashPlatform(this._bridge);

  final AndroidTvBridge _bridge;

  @override
  Future<void> setEnabled(bool enabled) =>
      _bridge.setAnonymousCrashReportingEnabled(enabled);

  @override
  Future<bool> store(Map<String, Object?> report) =>
      _bridge.storePendingAnonymousCrashReport(report);

  @override
  Future<Map<String, Object?>?> pending() =>
      _bridge.getPendingAnonymousCrashReport();

  @override
  Future<void> acknowledge(String reportId) =>
      _bridge.acknowledgeAnonymousCrashReport(reportId);

  @override
  Future<void> clear() => _bridge.clearPendingAnonymousCrashReports();

  @override
  Future<AppVersionInfo> appVersion() => _bridge.getAppVersion();

  @override
  Future<TvDeviceProfile> deviceProfile() => _bridge.getDeviceProfile();

  @override
  Future<bool> isTelevision() => _bridge.isTelevision();
}

class AnonymousCrashReporter {
  AnonymousCrashReporter(
    this._client,
    this._platform, {
    UiDiagnosticContext? uiDiagnostics,
    CrashDiagnosticsCollector? diagnosticsCollector,
    Duration diagnosticsTimeout = const Duration(seconds: 5),
  }) : _uiDiagnostics = uiDiagnostics ?? UiDiagnosticContext.instance,
       // Keep injection names public while implementation fields stay private.
       // ignore: prefer_initializing_formals
       _diagnosticsCollector = diagnosticsCollector,
       // ignore: prefer_initializing_formals
       _diagnosticsTimeout = diagnosticsTimeout;

  final AnonymousCrashReportClient _client;
  final AnonymousCrashPlatform _platform;
  final UiDiagnosticContext _uiDiagnostics;
  final CrashDiagnosticsCollector? _diagnosticsCollector;
  final Duration _diagnosticsTimeout;
  int _reportingConsentRevision = 0;

  bool _enabled = false;
  bool _enabledStateInitialized = false;
  bool _disposed = false;
  Future<void> _tail = Future<void>.value();
  String? _lastSignature;
  DateTime? _lastSignatureAt;
  final Map<String, DateTime> _handledSignatures = {};
  final List<DateTime> _handledReportTimes = [];
  final Map<String, DateTime> _recentErrorSignatures = {};
  final List<DateTime> _errorReportTimes = [];

  void setEnabled(bool value) {
    if (_disposed || (_enabledStateInitialized && value == _enabled)) return;
    _enabledStateInitialized = true;
    _enabled = value;
    _reportingConsentRevision++;
    _enqueue(() async {
      try {
        await _platform.setEnabled(value);
        if (value) {
          await _flushPending();
        } else {
          await _platform.clear();
        }
      } catch (_) {
        // Reporting can never block startup or settings changes.
      }
    });
  }

  Future<void> record({
    required String kind,
    required Object error,
    StackTrace? stack,
    String? frameworkLibrary,
    IncidentClassification? classification,
  }) {
    if (_disposed ||
        !_enabled ||
        error is WebProviderSearchCancelled ||
        (error is DioException && error.type == DioExceptionType.cancel)) {
      return Future<void>.value();
    }
    final message = _redactAnonymousDiagnosticValue(
      stripDiagnosticControls(error.toString()),
      maximum: 500,
    );
    final safeStack = _redactStack(
      stack?.toString() ?? '',
      maximum: 4000,
    ).split('\n').where((line) => !line.startsWith('incident_v1 ')).join('\n');
    final assessment =
        classification ??
        (const {'native', 'java', 'anr'}.contains(kind)
            ? IncidentClassification.fromReport(kind, safeStack)
            : IncidentClassification.error(
                _isExpectedArtworkNetworkFailure(
                      error,
                      stack,
                      frameworkLibrary: frameworkLibrary,
                    )
                    ? IncidentImpact.cosmetic
                    : IncidentImpact.unhandled,
                handling: 'unhandled',
              ));
    final signature =
        '$kind|$message|${safeStack.split('\n').firstOrNull ?? ''}';
    final now = DateTime.now();
    if (assessment.type == 'error') {
      _recentErrorSignatures.removeWhere(
        (_, time) => now.difference(time) >= const Duration(seconds: 30),
      );
      _errorReportTimes.removeWhere(
        (time) => now.difference(time) >= const Duration(minutes: 1),
      );
      if (_recentErrorSignatures.containsKey(signature) ||
          _errorReportTimes.length >= 20) {
        return Future<void>.value();
      }
      _recentErrorSignatures[signature] = now;
      _errorReportTimes.add(now);
    }
    if (_lastSignature == signature &&
        _lastSignatureAt != null &&
        now.difference(_lastSignatureAt!) < const Duration(seconds: 30)) {
      return Future<void>.value();
    }
    _lastSignature = signature;
    _lastSignatureAt = now;
    // Freeze before the first await: navigation and settings may change while
    // an older report is delivered or native device capabilities are queried.
    // The compact closed-schema context uses the existing v1 stack field.
    final capturedStack = _redactStack(
      '${assessment.marker}\n'
      '${diagnosticErrorCategory(error, frameworkLibrary: frameworkLibrary)}\n'
      // Keep compact observed failure evidence ahead of the large UI/frame
      // snapshot, so a busy screen cannot truncate the actionable stage/code.
      '${assessment.handling == 'observed' ? '$safeStack\n' : ''}'
      '${_uiDiagnostics.crashSummary()}'
      '${assessment.handling == 'observed' ? '' : '\n$safeStack'}',
      maximum: 4000,
    );
    return _enqueue(() async {
      try {
        // The native upload slot is singular. Do not overwrite an undelivered
        // crash with a later recoverable error; durable diagnostic history can
        // still supply subsequent evidence in the advanced attachment.
        if (!_enabled || !await _flushPending()) return;
        final report = await _createReport(
          reportId: 'dart-${now.microsecondsSinceEpoch}',
          kind: kind,
          message: message,
          stack: capturedStack,
          occurredAt: now,
        );
        if (!_enabled) return;
        final stored = await _platform.store(report.toLocalJson());
        if (!stored) return;
        await _sendStored(report);
      } catch (_) {
        // Crash reporting must never create a second unhandled error.
      }
    });
  }

  /// Reports errors the app caught without terminating, including recoverable
  /// network/service failures. Normal cancellation/empty control flow is excluded,
  /// and a small rolling quota prevents a broken endpoint or rebuild loop from
  /// flooding the private Discord diagnostics channel.
  Future<void> recordHandled({
    required AnonymousErrorArea area,
    required Object error,
    StackTrace? stack,
    IncidentImpact? impact,
    String handling = 'handled',
  }) {
    if (_disposed || !_enabled || !_isUnexpectedHandledError(error)) {
      return Future<void>.value();
    }
    final now = DateTime.now();
    _pruneHandledReports(now);
    final safeError = _redactAnonymousDiagnosticValue(
      error.toString(),
      maximum: 360,
    );
    final firstFrame = _redactStack(
      stack?.toString() ?? '',
      maximum: 300,
    ).split('\n').firstOrNull;
    final signature =
        '${area.name}|${error.runtimeType}|$safeError|$firstFrame';
    final previous = _handledSignatures[signature];
    if (previous != null &&
        now.difference(previous) < const Duration(minutes: 10)) {
      return Future<void>.value();
    }
    if (_handledReportTimes.length >= 6) return Future<void>.value();
    _handledSignatures[signature] = now;
    _handledReportTimes.add(now);
    return record(
      // The existing broker schema calls non-framework Dart errors
      // "platform". Reusing it keeps the deployed broker/bot compatible while
      // the message clearly distinguishes a handled application failure.
      kind: 'platform',
      error: 'Handled ${area.label} error (${error.runtimeType}): $safeError',
      stack: stack,
      classification: IncidentClassification.error(
        impact ??
            (_isExpectedArtworkNetworkFailure(error, stack)
                ? IncidentImpact.cosmetic
                : area == AnonymousErrorArea.playback ||
                      error is Error ||
                      (area == AnonymousErrorArea.updates &&
                          error is FormatException)
                ? IncidentImpact.blocked
                : IncidentImpact.retryable),
        handling: handling,
      ),
    );
  }

  Future<void> recordDiagnosticFailure(
    DiagnosticIncident incident,
  ) => recordHandled(
    area: AnonymousErrorArea.applicationState,
    error: 'Observed ${incident.component} failure: ${incident.message}',
    stack: StackTrace.fromString(
      'component=${redactDiagnosticValue(incident.component, maximum: 48)}\n'
      '${incident.context == null ? '' : jsonEncode(sanitizeDiagnosticContext(incident.context, component: incident.component))}',
    ),
    impact:
        RegExp(r'artwork|image').hasMatch(incident.component) &&
            incident.severity != 'fatal'
        ? IncidentImpact.cosmetic
        : incident.severity == 'error' || incident.severity == 'fatal'
        ? IncidentImpact.blocked
        : IncidentImpact.retryable,
    handling: 'observed',
  );

  void _pruneHandledReports(DateTime now) {
    const window = Duration(minutes: 10);
    _handledReportTimes.removeWhere((time) => now.difference(time) >= window);
    _handledSignatures.removeWhere((_, time) => now.difference(time) >= window);
  }

  Future<bool> _flushPending() async {
    if (!_enabled) return false;
    final pending = await _platform.pending();
    if (pending == null) return true;
    final report = await _reportFromPending(pending);
    if (report == null) {
      await _platform.clear();
      return true;
    }
    return _sendStored(report, recovered: true);
  }

  Future<bool> _sendStored(
    AnonymousCrashReport report, {
    bool recovered = false,
  }) async {
    try {
      if (!_enabled || _disposed) return false;
      final consentRevision = _reportingConsentRevision;
      final trigger = CrashDiagnosticTrigger(
        eventId: report.reportId,
        occurredAt: report.occurredAt,
        appVersion: report.appVersion,
        buildNumber: report.buildNumber,
        recovered: recovered,
        kind: report.kind,
        message: report.message,
        stack: report.stack,
        operatingSystem: report.operatingSystem?.toJson(),
        deviceClass: report.deviceClass,
        abi: report.abi,
        androidSdk: report.operatingSystem?.name == 'windows'
            ? null
            : report.androidSdk,
      );
      String attachment;
      if (_diagnosticsCollector != null) {
        try {
          attachment = await _diagnosticsCollector(
            trigger,
          ).timeout(_diagnosticsTimeout);
          if (attachment.length > maximumExplicitDiagnosticsCharacters) {
            throw const FormatException('Crash diagnostics exceed the limit');
          }
          final data = jsonDecode(attachment) as Map;
          if (data['schema'] != 'tetotv-crash-diagnostics-v1' ||
              data['reportMode'] != 'advanced') {
            throw const FormatException('Invalid crash diagnostic attachment');
          }
          // Even a partial collector result must retain the complete bounded
          // exception details; this is now the only report document.
          data['crashContext'] = trigger.toJson();
          attachment = jsonEncode(data);
          if (attachment.length > maximumExplicitDiagnosticsCharacters) {
            throw const FormatException('Crash diagnostics exceed the limit');
          }
        } on TimeoutException {
          attachment = unavailableCrashDiagnostics(
            trigger,
            'collection_timed_out',
          );
        } catch (_) {
          attachment = unavailableCrashDiagnostics(
            trigger,
            'collection_failed',
          );
        }
      } else {
        attachment = unavailableCrashDiagnostics(
          trigger,
          'collector_unavailable',
        );
      }
      if (!_enabled ||
          _disposed ||
          consentRevision != _reportingConsentRevision) {
        return false;
      }
      await _client.send(report.withAdvancedDiagnostics(attachment));
      await _platform.acknowledge(report.reportId);
      return true;
    } catch (_) {
      // Keep the bounded local report for the next launch. Never log report
      // contents or surface a crash-reporting failure to the user.
      return false;
    }
  }

  Future<AnonymousCrashReport> _createReport({
    required String reportId,
    required String kind,
    required String message,
    required String stack,
    required DateTime occurredAt,
    int? androidSdk,
    String? abi,
    String? deviceClass,
    String? appVersion,
    int? buildNumber,
    ReportOperatingSystem? operatingSystem,
  }) async {
    final values = await Future.wait<Object>([
      _platform.appVersion().catchError((_) => const AppVersionInfo.unknown()),
      _platform.deviceProfile().catchError(
        (_) => const TvDeviceProfile.unknown(),
      ),
      _platform.isTelevision().catchError((_) => false),
    ]);
    final version = values[0] as AppVersionInfo;
    final profile = values[1] as TvDeviceProfile;
    final television = values[2] as bool;
    return AnonymousCrashReport(
      reportId: reportId,
      kind: _safeKind(kind),
      message: _redactAnonymousDiagnosticValue(
        stripDiagnosticControls(message),
        maximum: 500,
      ),
      stack: _redactStack(stack, maximum: 4000),
      occurredAt: occurredAt,
      appVersion: _safeVersion(appVersion ?? version.name),
      buildNumber: (buildNumber ?? version.code).clamp(1, 999999999),
      operatingSystem:
          operatingSystem ?? ReportOperatingSystem.current(profile),
      androidSdk: (androidSdk ?? profile.sdk).clamp(24, 99),
      abi: _safeAbi(abi ?? profile.abis.firstOrNull ?? 'unknown'),
      deviceClass: switch (deviceClass) {
        'tv' => 'tv',
        'phone' => 'phone',
        _ => television ? 'tv' : 'phone',
      },
    );
  }

  Future<AnonymousCrashReport?> _reportFromPending(
    Map<String, Object?> value,
  ) async {
    final reportId = value['report_id'];
    final kind = value['kind'];
    final message = value['message'];
    final occurredAt = _occurredAt(value);
    if (reportId is! String ||
        reportId.isEmpty ||
        reportId.length > 100 ||
        kind is! String ||
        message is! String ||
        occurredAt == null) {
      return null;
    }
    return _createReport(
      reportId: reportId,
      kind: kind,
      message: message,
      stack: value['stack'] as String? ?? '',
      occurredAt: occurredAt,
      androidSdk: (value['android_sdk'] as num?)?.toInt(),
      abi: value['abi'] as String?,
      deviceClass: value['device_class'] as String?,
      // A queued crash belongs to the build that produced it, not whichever
      // newer app version happens to deliver it after the next launch.
      // Pre-fix reports may lack this information entirely. A protocol-safe
      // unknown sentinel is more honest than attributing them to this build.
      appVersion: value['app_version'] as String? ?? '0.0.0',
      buildNumber: (value['build_number'] as num?)?.toInt() ?? 1,
      operatingSystem: ReportOperatingSystem.fromStored(value),
    );
  }

  DateTime? _occurredAt(Map<String, Object?> value) {
    if (value['occurred_at'] case final String iso) {
      return DateTime.tryParse(iso)?.toUtc();
    }
    if (value['occurred_at_ms'] case final num milliseconds) {
      final value = milliseconds.toInt();
      if (value > 0) {
        return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
      }
    }
    return null;
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.catchError((_) {});
    return result;
  }

  void dispose() {
    _disposed = true;
    _enabled = false;
  }
}

enum AnonymousErrorArea {
  applicationState('application state'),
  catalog('catalog'),
  playback('playback'),
  updates('updates');

  const AnonymousErrorArea(this.label);

  final String label;
}

bool _isUnexpectedHandledError(Object error) {
  // Recoverable failures are reported as errors, not process crashes. Only
  // normal control flow (cancellation, polling, cache misses, empty results)
  // is excluded from automatic incident submission.
  if (error is WebProviderSearchCancelled) {
    return false;
  }
  if (error is DioException && error.type == DioExceptionType.cancel) {
    return false;
  }
  final type = error.runtimeType.toString().toLowerCase();
  if (type == 'debridcachemissexception' ||
      type == '_discordauthenticationabandoned') {
    return false;
  }
  final message = error.toString().toLowerCase();
  return !const [
    'authorization_pending',
    'slow_down',
    'expired_token',
    'access_denied',
    'authorization was denied',
    'authentication was cancelled',
    'authentication was canceled',
    'login was cancelled',
    'login was canceled',
    'connection attempt was cancelled',
    'operation was cancelled',
    'operation was canceled',
    'request was cancelled',
    'request was canceled',
    'search cancelled',
    'search canceled',
    'not instantly cached',
    'no results',
  ].any(message.contains);
}

/// Image loading is deliberately best-effort: Flutter's image pipeline can
/// surface an artwork CDN DNS outage through global error hooks even after a
/// placeholder renders. Report that as a low-impact error, never a crash.
///
/// API failures remain reportable. The predicate requires either an image
/// pipeline stack frame or one of the narrowly scoped public artwork hosts;
/// a generic DNS/connection failure is never discarded.
bool _isExpectedArtworkNetworkFailure(
  Object error,
  StackTrace? stack, {
  String? frameworkLibrary,
}) {
  // A programming/decoder error is not a recoverable network exception even
  // when its message mentions a connection failure.
  if (error is Error) return false;
  final message = error.toString().toLowerCase();
  final isResolutionFailure =
      message.contains('failed host lookup') ||
      message.contains('software caused connection abort') ||
      message.contains('connection closed before full header') ||
      message.contains('connection reset by peer');
  final isTransportFailure =
      isResolutionFailure ||
      message.contains('connection closed while receiving data') ||
      message.contains('connection terminated during handshake') ||
      message.contains('connection timed out') ||
      message.contains('connection timeout');
  if (!isTransportFailure) return false;
  final stackText = stack?.toString().toLowerCase() ?? '';
  final imagePipeline =
      stackText.contains('network_image') ||
      stackText.contains('image_provider') ||
      stackText.contains('image_stream') ||
      frameworkLibrary == 'image resource service';
  final artworkHost = const [
    's4.anilist.co',
    's.anilist.co',
    'media.kitsu.app',
    'media.kitsu.io',
    'cdn.myanimelist.net',
    'cdn.discordapp.com',
    // Transparent title logos use a dedicated, bounded downloader. Its
    // transport errors can reach Flutter's image pipeline without a useful
    // stack even though AnimeTitleLogoView has already shown the text
    // fallback. Keep those expected CDN resets out of the crash channel.
    'artworks.thetvdb.com',
    'assets.fanart.tv',
    'image.tmdb.org',
  ].any(message.contains);
  return imagePipeline || artworkHost;
}

/// Captures Riverpod failures that would otherwise be converted into an error
/// panel and never reach FlutterError/PlatformDispatcher.
class AnonymousHandledErrorObserver extends ProviderObserver {
  AnonymousHandledErrorObserver({
    Future<void> Function({
      required AnonymousErrorArea area,
      required Object error,
      StackTrace? stack,
    })?
    report,
  }) : _report = report ?? recordAnonymousHandledError;

  final Future<void> Function({
    required AnonymousErrorArea area,
    required Object error,
    StackTrace? stack,
  })
  _report;
  final Map<ProviderBase<Object?>, Object> _lastErrors = {};

  void _capture(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stack,
  ) {
    if (identical(_lastErrors[provider], error)) return;
    _lastErrors[provider] = error;
    unawaited(
      _report(
        area: AnonymousErrorArea.applicationState,
        error: error,
        stack: stack,
      ),
    );
  }

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) => _capture(provider, error, stackTrace);

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    if (newValue case AsyncError(:final error, :final stackTrace)) {
      _capture(provider, error, stackTrace);
    } else {
      _lastErrors.remove(provider);
    }
  }

  @override
  void didDisposeProvider(
    ProviderBase<Object?> provider,
    ProviderContainer container,
  ) {
    _lastErrors.remove(provider);
  }
}

String _safeKind(String value) => switch (value) {
  'flutter' || 'platform' || 'native' || 'java' || 'anr' => value,
  _ => 'platform',
};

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

String _safeVersion(String value) {
  final normalized = value.trim();
  return normalized.length <= 40 &&
          RegExp(
            r'^\d+\.\d+(?:\.\d+)?(?:[-+][A-Za-z0-9.-]+)?$',
          ).hasMatch(normalized)
      ? normalized
      : '0.0.0';
}

String _redactStack(String value, {required int maximum}) {
  return redactDiagnosticStack(
    _redactAnonymousPackageIdentities(value),
    maximum: maximum,
  );
}

/// Extension packages are useful in an explicit, user-reviewed support export,
/// but are provider identities and therefore do not belong in the automatic
/// anonymous crash channel. Keyed package values cover third-party namespaces;
/// the canonical Aniyomi/Tachiyomi namespace is also removed when an exception
/// embeds it without a field label.
String _redactAnonymousDiagnosticValue(String value, {required int maximum}) =>
    redactDiagnosticValue(
      _redactAnonymousPackageIdentities(value),
      maximum: maximum,
    );

String _redactAnonymousPackageIdentities(String value) => value
    .replaceAll(
      RegExp(
        r'''(?<![A-Za-z0-9_])["']?(?:extension[_ -]?package|package[_ -]?name|package)["']?\s*[:=]\s*["']?[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+''',
        caseSensitive: false,
      ),
      '[EXTENSION PACKAGE]',
    )
    .replaceAll(
      RegExp(
        r'\beu\.kanade\.tachiyomi\.(?:anime)?extension(?:\.[A-Za-z0-9_]+)+\b',
        caseSensitive: false,
      ),
      '[EXTENSION PACKAGE]',
    );

final anonymousCrashReportClientProvider = Provider<AnonymousCrashReportClient>(
  (ref) => BrokerAnonymousCrashReportClient(),
);

final anonymousCrashPlatformProvider = Provider<AnonymousCrashPlatform>(
  (ref) => AndroidAnonymousCrashPlatform(AndroidTvBridge.instance),
);

AnonymousCrashReporter? _activeAnonymousCrashReporter;

Future<void> recordAnonymousCrash({
  required String kind,
  required Object error,
  StackTrace? stack,
  String? frameworkLibrary,
}) =>
    _activeAnonymousCrashReporter?.record(
      kind: kind,
      error: error,
      stack: stack,
      frameworkLibrary: frameworkLibrary,
    ) ??
    Future<void>.value();

Future<void> recordAnonymousHandledError({
  required AnonymousErrorArea area,
  required Object error,
  StackTrace? stack,
}) =>
    _activeAnonymousCrashReporter?.recordHandled(
      area: area,
      error: error,
      stack: stack,
    ) ??
    Future<void>.value();

final anonymousCrashReporterProvider = Provider<AnonymousCrashReporter>((ref) {
  final reporter = AnonymousCrashReporter(
    ref.watch(anonymousCrashReportClientProvider),
    ref.watch(anonymousCrashPlatformProvider),
    diagnosticsCollector: ref.watch(crashDiagnosticsCollectorProvider),
  );
  _activeAnonymousCrashReporter = reporter;
  void onDiagnosticIncident(DiagnosticIncident incident) {
    unawaited(reporter.recordDiagnosticFailure(incident));
  }

  diagnosticIncidentListener = onDiagnosticIncident;
  ref.listen<(bool, bool)>(
    settingsPreferencesProvider.select(
      (preferences) =>
          (preferences.loaded, preferences.anonymousCrashReportingEnabled),
    ),
    (_, state) {
      final (loaded, enabled) = state;
      if (loaded || enabled) {
        reporter.setEnabled(enabled);
      }
    },
    fireImmediately: true,
  );
  ref.onDispose(() {
    if (identical(_activeAnonymousCrashReporter, reporter)) {
      _activeAnonymousCrashReporter = null;
    }
    if (identical(diagnosticIncidentListener, onDiagnosticIncident)) {
      diagnosticIncidentListener = null;
    }
    reporter.dispose();
  });
  return reporter;
});
