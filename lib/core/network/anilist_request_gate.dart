import 'dart:io';

import 'package:dio/dio.dart';
import 'service_health_interceptor.dart';

/// AniList limits catalog and authenticated requests together. Keep only a
/// deadline here: never credentials, queries, account data, or response bodies.
class AniListRequestGate {
  AniListRequestGate({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final shared = AniListRequestGate();
  static const _fallbackDelay = Duration(minutes: 1);
  static const _maximumDelay = Duration(hours: 24);
  final DateTime Function() _now;
  DateTime? _blockedUntil;

  Duration get remaining {
    final delay = _blockedUntil?.difference(_now()) ?? Duration.zero;
    return delay.isNegative ? Duration.zero : delay;
  }

  static Duration retryDelay(Headers? headers, {DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    final retry = _singleHeader(headers, 'retry-after')?.trim();
    Duration? requested;
    if (retry != null && retry.length <= 80) {
      final seconds = int.tryParse(retry);
      if (seconds != null && seconds > 0) {
        // Clamp before constructing a Duration from an untrusted integer.
        requested = Duration(seconds: seconds.clamp(1, 86400));
      } else {
        try {
          final dateDelay = HttpDate.parse(retry).difference(current);
          if (dateDelay > Duration.zero) requested = dateDelay;
        } catch (_) {
          // Invalid headers must neither leak into messages nor bypass backoff.
        }
      }
    }
    final reset = _singleHeader(headers, 'x-ratelimit-reset')?.trim();
    final resetSeconds = reset != null && reset.length <= 12
        ? int.tryParse(reset)
        : null;
    if (resetSeconds != null && resetSeconds > 0) {
      final seconds = resetSeconds - current.millisecondsSinceEpoch ~/ 1000;
      if (seconds > 0) {
        final resetDelay = Duration(seconds: seconds.clamp(1, 86400));
        if (requested == null || resetDelay > requested) requested = resetDelay;
      }
    }
    final delay = requested ?? _fallbackDelay;
    return delay > _maximumDelay ? _maximumDelay : delay;
  }

  void observe(Headers headers, {required bool rateLimited}) {
    if (!rateLimited &&
        _singleHeader(headers, 'x-ratelimit-remaining')?.trim() != '0') {
      return;
    }
    final until = _now().add(retryDelay(headers, now: _now()));
    // A late successful request must not erase a newer rate-limit response.
    if (_blockedUntil == null || until.isAfter(_blockedUntil!)) {
      _blockedUntil = until;
    }
  }
}

String? _singleHeader(Headers? headers, String name) {
  final values = headers?[name];
  return values?.length == 1 ? values!.single : null;
}

/// Explicitly injected transports default to an isolated gate. Production
/// transports share one gate; tests/integrations can inject the same gate too.
Dio withAniListRequestGate(Dio dio, {required AniListRequestGate gate}) {
  withServiceHealthMonitoring(dio, MonitoredService.anilist);
  if (!dio.interceptors.any((item) => item is _AniListGateInterceptor)) {
    dio.interceptors.insert(0, _AniListGateInterceptor(gate));
  }
  return dio;
}

class _AniListGateInterceptor extends Interceptor {
  _AniListGateInterceptor(this.gate);

  final AniListRequestGate gate;

  bool _isAniList(RequestOptions options) =>
      options.uri.scheme == 'https' && options.uri.host == 'graphql.anilist.co';

  DioException _limited(RequestOptions options, Headers headers) =>
      DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        message: 'AniList is temporarily rate-limited.',
        response: Response<void>(
          requestOptions: options,
          statusCode: 429,
          headers: headers,
        ),
      );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final remaining = gate.remaining;
    if (_isAniList(options) && remaining > Duration.zero) {
      // Fail promptly, rather than queueing a write that could execute after
      // the editor closes or its timeout expires. Never auto-replay mutations.
      final seconds = (remaining.inMilliseconds / 1000).ceil().clamp(1, 86400);
      handler.reject(
        _limited(
          options,
          Headers.fromMap({
            'retry-after': ['$seconds'],
          }),
        ),
      );
      return;
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (_isAniList(response.requestOptions)) {
      final body = response.data;
      final errors = body is Map ? body['errors'] : null;
      final graphQlLimited =
          errors is List &&
          errors.any((item) => item is Map && item['status'] == 429);
      final limited = response.statusCode == 429 || graphQlLimited;
      gate.observe(response.headers, rateLimited: limited);
      // Stream consumers may deliberately accept HTTP 429 to drain its body.
      // Preserve that response; normalize only a 429 encoded inside HTTP 200.
      if (graphQlLimited && response.statusCode != 429) {
        handler.reject(_limited(response.requestOptions, response.headers));
        return;
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException error, ErrorInterceptorHandler handler) {
    if (_isAniList(error.requestOptions) && error.response?.statusCode == 429) {
      gate.observe(error.response!.headers, rateLimited: true);
    }
    handler.next(error);
  }
}
