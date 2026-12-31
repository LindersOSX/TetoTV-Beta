import 'package:dio/dio.dart';
import 'package:anime_tv/core/network/service_health_interceptor.dart';

class TorBoxDeviceAuthException implements Exception {
  const TorBoxDeviceAuthException(
    this.message, {
    this.code,
    this.retryable = false,
  });

  final String message;
  final String? code;
  final bool retryable;

  @override
  String toString() => message;
}

class TorBoxDeviceSession {
  const TorBoxDeviceSession({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.friendlyVerificationUrl,
    required this.expiresAt,
    required this.interval,
  });

  final String deviceCode;
  final String userCode;
  final Uri verificationUrl;
  final Uri friendlyVerificationUrl;
  final DateTime expiresAt;
  final Duration interval;

  factory TorBoxDeviceSession.fromJson(Map<String, dynamic> json) {
    final verificationUrl = Uri.tryParse(
      json['verification_url']?.toString() ?? '',
    );
    final friendlyUrl = Uri.tryParse(
      json['friendly_verification_url']?.toString() ?? '',
    );
    final deviceCode = json['device_code']?.toString() ?? '';
    final userCode = json['code']?.toString() ?? '';
    final expiresAt = DateTime.tryParse(json['expires_at']?.toString() ?? '');
    final intervalSeconds = switch (json['interval']) {
      final num value => value.toInt(),
      final String value => int.tryParse(value) ?? 5,
      _ => 5,
    };
    if (deviceCode.isEmpty ||
        userCode.isEmpty ||
        !_isTrustedTorBoxVerificationUrl(verificationUrl) ||
        !_isTrustedTorBoxVerificationUrl(friendlyUrl) ||
        expiresAt == null) {
      throw const FormatException(
        'TorBox returned an incomplete device authorization response.',
      );
    }
    return TorBoxDeviceSession(
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUrl: verificationUrl!,
      friendlyVerificationUrl: friendlyUrl!,
      expiresAt: expiresAt,
      interval: Duration(seconds: intervalSeconds.clamp(3, 30)),
    );
  }
}

bool _isTrustedTorBoxVerificationUrl(Uri? uri) {
  if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) return false;
  final host = uri.host.toLowerCase();
  return host == 'torbox.app' ||
      host.endsWith('.torbox.app') ||
      host == 'tor.box';
}

class TorBoxDeviceAuthClient {
  TorBoxDeviceAuthClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.torbox.app/v1/api',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              followRedirects: false,
              maxRedirects: 0,
              headers: const {
                'Accept': 'application/json',
                'User-Agent': 'TetoTV-Android',
              },
            ),
          ) {
    withServiceHealthMonitoring(_dio, MonitoredService.torbox);
  }

  final Dio _dio;

  Future<TorBoxDeviceSession> start() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/user/auth/device/start',
        queryParameters: const {'app': 'TetoTV'},
      );
      final body = response.data ?? const <String, dynamic>{};
      final data = body['data'];
      if (body['success'] != true || data is! Map<String, dynamic>) {
        throw TorBoxDeviceAuthException(
          body['detail']?.toString() ??
              'TorBox could not start device authorization.',
          code: body['error']?.toString(),
        );
      }
      return TorBoxDeviceSession.fromJson(data);
    } on TorBoxDeviceAuthException {
      rethrow;
    } on DioException catch (error) {
      throw _torBoxTransportFailure(error);
    }
  }

  Future<String?> poll(TorBoxDeviceSession session) async {
    if (DateTime.now().isAfter(session.expiresAt)) {
      throw const TorBoxDeviceAuthException(
        'The TorBox authorization code expired. Get a new code and try again.',
        code: 'AUTHORIZATION_EXPIRED',
      );
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/user/auth/device/token',
        data: {'device_code': session.deviceCode},
        options: Options(
          contentType: Headers.jsonContentType,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      final body = response.data ?? const <String, dynamic>{};
      if (response.statusCode == 200 && body['success'] == true) {
        final data = body['data'];
        final token = data is Map<String, dynamic>
            ? data['access_token']?.toString()
            : null;
        if (token == null || token.isEmpty) {
          throw const FormatException(
            'TorBox approved the device without returning an API token.',
          );
        }
        return token;
      }
      final code = body['error']?.toString().trim().toUpperCase();
      // TorBox documents DEVICE_CODE_NOT_USED as the normal pending response.
      if (response.statusCode == 400 && code == 'DEVICE_CODE_NOT_USED') {
        return null;
      }
      if (_torBoxTransientResponse(response.statusCode, code)) {
        throw TorBoxDeviceAuthException(
          'TorBox is temporarily unreachable. TetoTV will keep retrying this code.',
          code: code ?? '${response.statusCode ?? ''}',
          retryable: true,
        );
      }
      if (code == 'ITEM_NOT_FOUND') {
        throw const TorBoxDeviceAuthException(
          'The TorBox authorization code expired. Get a new code and try again.',
          code: 'ITEM_NOT_FOUND',
        );
      }
      if (code == 'PLAN_RESTRICTED_FEATURE') {
        throw const TorBoxDeviceAuthException(
          'TorBox device linking requires an active paid TorBox plan.',
          code: 'PLAN_RESTRICTED_FEATURE',
        );
      }
      throw TorBoxDeviceAuthException(
        body['detail']?.toString() ?? 'TorBox device authorization failed.',
        code: code,
      );
    } on TorBoxDeviceAuthException {
      rethrow;
    } on DioException catch (error) {
      throw _torBoxTransportFailure(error);
    }
  }
}

const _torBoxTransientCodes = {
  'DATABASE_ERROR',
  'DOWNLOAD_SERVER_ERROR',
  'NO_SERVERS_AVAILABLE_ERROR',
  'TOO_MANY_REQUESTS',
  'UNKNOWN_ERROR',
};

bool _torBoxTransientResponse(int? status, String? code) {
  return status == 408 ||
      status == 425 ||
      status == 429 ||
      (status != null && status >= 500) ||
      _torBoxTransientCodes.contains(code);
}

TorBoxDeviceAuthException _torBoxTransportFailure(DioException error) {
  final status = error.response?.statusCode;
  final retryable =
      _torBoxTransientResponse(status, null) ||
      switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionError ||
        DioExceptionType.unknown => true,
        _ => false,
      };
  return TorBoxDeviceAuthException(
    retryable
        ? 'TorBox is temporarily unreachable. TetoTV will keep retrying this code.'
        : 'TorBox could not complete device authorization. Try again.',
    code: status == null ? 'NETWORK_ERROR' : '$status',
    retryable: retryable,
  );
}
