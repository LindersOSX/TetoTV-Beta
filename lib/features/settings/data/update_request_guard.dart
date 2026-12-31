import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

const updateRequestCooldownStorageKey = 'github_update_request_cooldown_v1';
const updateRequestsLimitedMessage =
    'Update requests are temporarily limited. Please try again later.';
const updateRequestDeniedMessage =
    'The update service denied this request (HTTP 403). Please try again later.';

/// Closed, non-identifying evidence only. Never retain response bodies, URLs,
/// request headers, IP addresses, tokens or GitHub request identifiers here.
class UpdateRequestFailure implements Exception {
  const UpdateRequestFailure({
    required this.status,
    required this.source,
    required this.operation,
    required this.reason,
    required this.evidence,
    this.retryAt,
    this.suppressed = false,
  });

  final int? status;
  final String source, operation, reason, evidence;
  final DateTime? retryAt;
  final bool suppressed;

  factory UpdateRequestFailure.fromDio(
    DioException error, {
    required DateTime now,
    Duration fallbackDelay = const Duration(minutes: 1),
  }) {
    if (error.error case final UpdateRequestFailure failure) return failure;
    final uri = error.requestOptions.uri;
    final api = _isGitHubApi(uri);
    final download =
        uri.scheme == 'https' &&
        uri.port == 443 &&
        uri.userInfo.isEmpty &&
        const {
          'github.com',
          'release-assets.githubusercontent.com',
          'objects.githubusercontent.com',
        }.contains(uri.host);
    final rawStatus = error.response?.statusCode;
    final status = rawStatus != null && rawStatus >= 100 && rawStatus <= 599
        ? rawStatus
        : null;
    final headers = error.response?.headers;
    String? header(String name) {
      final values = headers?[name];
      return values?.length == 1 && values!.single.length <= 128
          ? values.single.trim()
          : null;
    }

    DateTime? validFuture(DateTime? value) {
      if (value == null) return null;
      final delay = value.toUtc().difference(now.toUtc());
      return delay > Duration.zero && delay <= const Duration(days: 1)
          ? value.toUtc()
          : null;
    }

    DateTime? after;
    final retryHeader = header('retry-after');
    if (retryHeader != null) {
      final seconds = RegExp(r'^\d{1,6}$').hasMatch(retryHeader)
          ? int.tryParse(retryHeader)
          : null;
      if (seconds != null) {
        after = validFuture(now.add(Duration(seconds: seconds)));
      } else {
        try {
          after = validFuture(HttpDate.parse(retryHeader));
        } catch (_) {}
      }
    }
    final exhausted = header('x-ratelimit-remaining') == '0';
    DateTime? reset;
    final resetHeader = header('x-ratelimit-reset');
    if (exhausted &&
        resetHeader != null &&
        RegExp(r'^\d{1,11}$').hasMatch(resetHeader)) {
      final seconds = int.tryParse(resetHeader);
      if (seconds != null) {
        reset = validFuture(
          DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          ).add(const Duration(seconds: 1)),
        );
      }
    }
    final limited =
        status == 429 || (api && status == 403 && (exhausted || after != null));
    DateTime? retryAt;
    if (api && (status == 403 || status == 429)) {
      retryAt = now.add(fallbackDelay);
      for (final candidate in [after, reset]) {
        if (candidate != null && candidate.isAfter(retryAt!)) {
          retryAt = candidate;
        }
      }
    }
    return UpdateRequestFailure(
      status: status,
      source: api
          ? 'github_api'
          : download
          ? 'github_download'
          : 'other',
      operation: api
          ? uri.path.contains('/releases/assets/')
                ? 'download'
                : uri.path.endsWith('/latest')
                ? 'latest'
                : uri.path.endsWith('/releases')
                ? 'history'
                : 'unknown'
          : download
          ? 'download'
          : 'unknown',
      reason: limited
          ? 'rate_limited'
          : status == 403
          ? 'forbidden'
          : status != null
          ? 'http_error'
          : error.type.name,
      evidence: api && exhausted
          ? 'remaining_zero'
          : api && after != null
          ? 'retry_after'
          : status == 429
          ? 'status_429'
          : 'none',
      retryAt: retryAt,
    );
  }

  String? get userMessage => reason == 'rate_limited'
      ? updateRequestsLimitedMessage
      : status == 403
      ? updateRequestDeniedMessage
      : null;

  @override
  String toString() =>
      'Update request failure: source=$source '
      'operation=$operation status=${status ?? 'none'} reason=$reason '
      'evidence=$evidence retry_scheduled=${retryAt != null} '
      'suppressed=$suppressed';
}

bool _isGitHubApi(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host == 'api.github.com' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty;

/// One anonymous API budget is shared by both release feeds. Respect cooldowns
/// across channel changes and restarts, without adding tokens, proxies, retries
/// in a tight loop, or a fallback around installer verification.
class UpdateRequestGuard extends Interceptor {
  UpdateRequestGuard({
    required this.readCooldown,
    required this.writeCooldown,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<String?> Function() readCooldown;
  final Future<void> Function(String value) writeCooldown;
  final DateTime Function() _now;
  Future<void>? _loading;
  Future<void> _saving = Future<void>.value();
  UpdateRequestFailure? _cooldown;
  int _strikes = 0;

  Future<void> _load() => _loading ??= () async {
    try {
      final raw = await readCooldown();
      if (raw == null || raw.length > 512) return;
      final data = jsonDecode(raw);
      if (data is! Map ||
          data['schema'] != 1 ||
          data['until'] is! String ||
          data['status'] is! int ||
          !const {403, 429}.contains(data['status']) ||
          !const {'forbidden', 'rate_limited'}.contains(data['reason'])) {
        return;
      }
      final until = DateTime.tryParse(data['until'] as String)?.toUtc();
      if (until == null ||
          !until.isAfter(_now().toUtc()) ||
          until.difference(_now().toUtc()) > const Duration(days: 1)) {
        return;
      }
      _cooldown = UpdateRequestFailure(
        status: data['status'] as int,
        source: 'github_api',
        operation: 'unknown',
        reason: data['reason'] as String,
        evidence: 'persisted_cooldown',
        retryAt: until,
        suppressed: true,
      );
    } catch (_) {
      /* Storage is best effort; in-memory protection still works. */
    }
  }();

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isGitHubApi(options.uri)) {
      handler.next(options);
      return;
    }
    await _load();
    final active = _cooldown;
    if (active?.retryAt case final DateTime until
        when until.isAfter(_now().toUtc())) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: UpdateRequestFailure(
            status: active!.status,
            source: 'github_api',
            operation: options.path.endsWith('/latest') ? 'latest' : 'history',
            reason: active.reason,
            evidence: active.evidence,
            retryAt: until,
            suppressed: true,
          ),
        ),
      );
      return;
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (_isGitHubApi(response.requestOptions.uri)) _strikes = 0;
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final error = err;
    if (!_isGitHubApi(error.requestOptions.uri)) {
      handler.next(error);
      return;
    }
    if (error.error is UpdateRequestFailure) {
      handler.next(error);
      return;
    }
    final status = error.response?.statusCode;
    if (status == 403 || status == 429) _strikes = (_strikes + 1).clamp(1, 5);
    final failure = UpdateRequestFailure.fromDio(
      error,
      now: _now().toUtc(),
      fallbackDelay: Duration(minutes: 1 << (_strikes > 0 ? _strikes - 1 : 0)),
    );
    if (failure.retryAt != null) {
      final previous = _cooldown?.retryAt;
      if (previous == null || failure.retryAt!.isAfter(previous)) {
        _cooldown = failure;
      }
      // A shorter concurrent response must not shorten an existing reset, or
      // allow an older asynchronous storage write to win after a newer one.
      _saving = _saving.then((_) async {
        final active = _cooldown!;
        try {
          await writeCooldown(
            jsonEncode({
              'schema': 1,
              'until': active.retryAt!.toUtc().toIso8601String(),
              'status': active.status,
              'reason': active.reason,
            }),
          );
        } catch (_) {
          /* Storage is best effort; keep the in-memory deadline. */
        }
      });
      await _saving;
    }
    handler.next(error.copyWith(error: failure));
  }
}
