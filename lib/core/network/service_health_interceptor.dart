import 'package:dio/dio.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';

import 'service_health_monitor.dart';
export 'service_health_monitor.dart' show MonitoredService;

const serviceRequestOperationKey = 'tetotv_service_request_operation';

const _catalogOperations = {'catalog_lookup', 'catalog_search', 'catalog_list'};
const _connectionFailures = {
  DioExceptionType.connectionTimeout,
  DioExceptionType.sendTimeout,
  DioExceptionType.receiveTimeout,
  DioExceptionType.connectionError,
};

/// Only the catalog client knows whether its cache or read-only backups worked.
bool isAniListCatalogTransportFailure(DioException error) =>
    error.response == null &&
    _connectionFailures.contains(error.type) &&
    _catalogOperations.contains(
      error.requestOptions.extra[serviceRequestOperationKey],
    );

Map<String, Object> _failureContext(RequestOptions request, int status) => {
  'http_status': status,
  'status_class': '${status ~/ 100}xx',
  'operation':
      const {
        ..._catalogOperations,
        'tracker_library',
        'tracking_update',
        'account',
      }.contains(request.extra[serviceRequestOperationKey])
      ? request.extra[serviceRequestOperationKey] as String
      : 'unknown',
  if (status == 404) 'reason_code': 'http_not_found',
};

/// Observes existing requests only. Never retries requests, reads tokens,
/// changes TLS validation, logs URLs, or replaces the caller's error handling.
Dio withServiceHealthMonitoring(
  Dio dio,
  MonitoredService service, {
  ServiceHealthMonitor? monitor,
}) {
  if (!dio.interceptors.any(
    (item) => item is _ServiceHealthInterceptor && item.service == service,
  )) {
    dio.interceptors.add(
      _ServiceHealthInterceptor(
        service,
        monitor ?? ServiceHealthMonitor.shared,
      ),
    );
  }
  return dio;
}

class _ServiceHealthInterceptor extends Interceptor {
  _ServiceHealthInterceptor(this.service, this.monitor);
  final MonitoredService service;
  final ServiceHealthMonitor monitor;
  final _requests = Expando<int>();

  bool _trusted(RequestOptions request) =>
      request.uri.scheme == 'https' &&
      request.uri.port == 443 &&
      request.uri.userInfo.isEmpty &&
      service.hosts.contains(request.uri.host);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_trusted(options)) _requests[options] = monitor.startRequest();
    handler.next(options);
  }

  void _observe(RequestOptions request, ServiceHealthResult result) {
    final sequence = _requests[request];
    if (sequence == null || !_trusted(request)) return;
    _requests[request] = null;
    // Observer bugs must never break playback, tracking, or authentication.
    try {
      monitor.observe(service, result, requestSequence: sequence);
    } catch (_) {
      // Best effort, with no sensitive request/response logging.
    }
  }

  void _response(Response response) {
    final status = response.statusCode;
    if (_trusted(response.requestOptions) &&
        status != null &&
        status >= 400 &&
        status <= 599) {
      publishDiagnosticIncident(
        DiagnosticIncident(
          component: 'service-request',
          severity: 'warning',
          message: '${service.label} request failed (HTTP $status)',
          context: _failureContext(response.requestOptions, status),
        ),
      );
    }
    if (status != null && status >= 500 && status <= 599) {
      _observe(response.requestOptions, ServiceHealthResult.serverFailure);
      return;
    }
    if (status == null || status < 200 || status >= 300) return;
    final body = response.data;
    // GraphQL can encode errors inside HTTP 200. Never call an authentication,
    // validation or rate-limit response a successful recovery (or an outage).
    if (service == MonitoredService.anilist && body is Map) {
      final errors = body['errors'];
      if (errors is List && errors.isNotEmpty) {
        if (_trusted(response.requestOptions)) {
          publishDiagnosticIncident(
            DiagnosticIncident(
              component: 'service-request',
              severity: 'warning',
              message: '${service.label} logical request failed',
            ),
          );
        }
        final serverOnly = errors.every((item) {
          if (item is! Map) return false;
          final code = item['status'];
          return code is num && code >= 500 && code <= 599;
        });
        if (serverOnly) {
          _observe(response.requestOptions, ServiceHealthResult.serverFailure);
        }
        return;
      }
    }
    // Several debrid APIs return logical failures in otherwise valid JSON.
    // Endpoint-specific file/account errors must not clear an active incident.
    if (body is Map &&
        (body['success'] == false ||
            body['status'] == 'error' ||
            (body['error'] != null &&
                body['error'] != false &&
                body['error'] != ''))) {
      if (_trusted(response.requestOptions)) {
        publishDiagnosticIncident(
          DiagnosticIncident(
            component: 'service-request',
            severity: 'warning',
            message: '${service.label} logical request failed',
          ),
        );
      }
      return;
    }
    if (body is! Map && body is! List && status != 204) return;
    _observe(response.requestOptions, ServiceHealthResult.success);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _response(response);
    handler.next(response);
  }

  @override
  void onError(DioException error, ErrorInterceptorHandler handler) {
    if (error.response == null &&
        error.type != DioExceptionType.cancel &&
        !(service == MonitoredService.anilist &&
            isAniListCatalogTransportFailure(error)) &&
        _trusted(error.requestOptions)) {
      publishDiagnosticIncident(
        DiagnosticIncident(
          component: 'service-request',
          severity: 'warning',
          message: '${service.label} request failed (${error.type.name})',
        ),
      );
    }
    if (error.response != null) {
      _response(error.response!);
    } else if (_connectionFailures.contains(error.type)) {
      _observe(error.requestOptions, ServiceHealthResult.connectionFailure);
    }
    // Cancellation, 401/403, 404, 429, malformed responses and certificate
    // failures retain their existing handling and never become outage claims.
    handler.next(error);
  }
}
