import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/core/localization/catalogs/interface_cleanup_strings.dart';
import 'package:anime_tv/features/settings/data/update_request_guard.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const api =
    'https://api.github.com/repos/LindersOSX/TetoTV-Beta/releases/latest';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 11, 15, 3);

  test(
    'a denied history request prevents the following channel-check request',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        developerModeStorageKey: 'true',
        updateChannelStorageKey: 'beta',
      });
      addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
      String? stored;
      final adapter = _Adapter();
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..interceptors.add(
          UpdateRequestGuard(
            readCooldown: () async => stored,
            writeCooldown: (value) async {
              stored = value;
            },
            now: () => now,
          ),
        );
      final source = GitHubAppReleaseSource(
        dio,
        repository: tetoTvPublicReleaseRepository,
        channel: AppUpdateChannel.public,
      );
      final controller = AppUpdateController(
        const FlutterSecureStorage(),
        source,
        () async => '1.0.91+410091',
        () async => ['armeabi-v7a'],
        () async => Directory.systemTemp,
        (_) async => 'not-called',
        now: () => now,
      );
      addTearDown(controller.dispose);
      await controller.setUpdateChannel(AppUpdateChannel.public);
      expect(adapter.calls, 1);
      expect(controller.state.phase, AppUpdatePhase.error);
      expect(controller.state.message, updateRequestDeniedMessage);
    },
  );

  test('a plain 403 is forbidden, not proof of a rate limit', () {
    final failure = UpdateRequestFailure.fromDio(_error(403), now: now);
    expect(failure.reason, 'forbidden');
    expect(failure.source, 'github_api');
    expect(failure.operation, 'latest');
    expect(failure.evidence, 'none');
    expect(failure.retryAt, now.add(const Duration(minutes: 1)));
    expect(failure.userMessage, updateRequestDeniedMessage);
  });

  test('header names are case insensitive', () {
    final failure = UpdateRequestFailure.fromDio(
      _error(
        403,
        headers: {
          'Retry-After': ['120'],
        },
      ),
      now: now,
    );
    expect(failure.reason, 'rate_limited');
    expect(failure.retryAt, now.add(const Duration(minutes: 2)));
  });

  test(
    'concurrent responses cannot shorten the longest server cooldown',
    () async {
      String? stored;
      final adapter = _ConcurrentAdapter();
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..interceptors.add(
          UpdateRequestGuard(
            readCooldown: () async => stored,
            writeCooldown: (value) async {
              stored = value;
            },
            now: () => now,
          ),
        );
      await Future.wait([
        _capture(dio.get<Object?>(api)),
        _capture(dio.get<Object?>(api.replaceFirst('/latest', '?per_page=20'))),
      ]);
      final suppressed = await _capture(dio.get<Object?>(api));
      expect(adapter.calls, 2);
      expect(
        (suppressed.error as UpdateRequestFailure).retryAt,
        now.add(const Duration(minutes: 10)),
      );
      expect(
        DateTime.parse(jsonDecode(stored!)['until'] as String),
        now.add(const Duration(minutes: 10)),
      );
    },
  );

  test('exhausted quota and reset are recognized without reading the body', () {
    final reset = now.add(const Duration(minutes: 10));
    final failure = UpdateRequestFailure.fromDio(
      _error(
        403,
        headers: {
          'x-ratelimit-remaining': ['0'],
          'x-ratelimit-reset': ['${reset.millisecondsSinceEpoch ~/ 1000}'],
        },
      ),
      now: now,
    );
    expect(failure.reason, 'rate_limited');
    expect(failure.evidence, 'remaining_zero');
    expect(failure.retryAt, reset.add(const Duration(seconds: 1)));
    expect(failure.userMessage, updateRequestsLimitedMessage);
  });

  test('Retry-After seconds and HTTP dates are respected', () {
    for (final header in [
      '120',
      HttpDate.format(now.add(const Duration(minutes: 2))),
    ]) {
      final failure = UpdateRequestFailure.fromDio(
        _error(
          403,
          headers: {
            'retry-after': [header],
          },
        ),
        now: now,
      );
      expect(failure.retryAt, now.add(const Duration(minutes: 2)));
      expect(failure.evidence, 'retry_after');
      expect(failure.reason, 'rate_limited');
    }
  });

  test('the latest valid Retry-After/reset wins', () {
    final reset = now.add(const Duration(minutes: 2));
    final failure = UpdateRequestFailure.fromDio(
      _error(
        429,
        headers: {
          'retry-after': ['300'],
          'x-ratelimit-remaining': ['0'],
          'x-ratelimit-reset': ['${reset.millisecondsSinceEpoch ~/ 1000}'],
        },
      ),
      now: now,
    );
    expect(failure.retryAt, now.add(const Duration(minutes: 5)));
  });

  for (final headers in <Map<String, List<String>>>[
    {
      'retry-after': ['-5'],
    },
    {
      'retry-after': ['private-body-token'],
    },
    {
      'retry-after': ['120', '240'],
    },
    {
      'retry-after': ['999999999999'],
    },
    {
      'x-ratelimit-remaining': ['0'],
      'x-ratelimit-reset': ['99999999999'],
    },
    {
      'x-ratelimit-remaining': ['0'],
      'x-ratelimit-reset': ['1'],
    },
  ]) {
    test(
      'malformed or unbounded retry headers cannot lock updates indefinitely: $headers',
      () {
        final failure = UpdateRequestFailure.fromDio(
          _error(403, headers: headers),
          now: now,
        );
        expect(failure.retryAt, now.add(const Duration(minutes: 1)));
      },
    );
  }

  test('403 on a download is not mislabeled as API quota exhaustion', () {
    final failure = UpdateRequestFailure.fromDio(
      _error(
        403,
        url:
            'https://release-assets.githubusercontent.com/private-signed-url?secret=value',
        headers: {
          'x-ratelimit-remaining': ['0'],
        },
      ),
      now: now,
    );
    expect(failure.source, 'github_download');
    expect(failure.reason, 'forbidden');
    expect(failure.retryAt, isNull);
  });

  test(
    'diagnostic text contains only closed evidence, never URL/body/credentials',
    () {
      final failure = UpdateRequestFailure.fromDio(
        _error(
          403,
          url: '$api?token=private-token',
          headers: {
            'x-github-request-id': ['private-request-id'],
            'authorization': ['Bearer private-token'],
          },
        ),
        now: now,
      );
      expect(failure.toString(), contains('status=403 reason=forbidden'));
      for (final secret in [
        'private',
        'Bearer',
        'https:',
        'LindersOSX',
        'TetoTV-Beta',
      ]) {
        expect(failure.toString(), isNot(contains(secret)));
      }
    },
  );

  test(
    'the same API cooldown survives channel changes and a new guard',
    () async {
      var clock = now;
      String? stored;
      final adapter = _Adapter();
      Dio client() => Dio()
        ..httpClientAdapter = adapter
        ..interceptors.add(
          UpdateRequestGuard(
            readCooldown: () async => stored,
            writeCooldown: (value) async {
              stored = value;
            },
            now: () => clock,
          ),
        );
      final first = client();
      final failure = await _capture(first.get<Object?>(api));
      expect((failure.error as UpdateRequestFailure).suppressed, isFalse);
      expect(adapter.calls, 1);
      expect(jsonDecode(stored!)['status'], 403);
      final second = client();
      final suppressed = await _capture(
        second.get<Object?>(api.replaceFirst('TetoTV-Beta', 'TetoTV-Public')),
      );
      expect((suppressed.error as UpdateRequestFailure).suppressed, isTrue);
      expect(adapter.calls, 1);
      clock = clock.add(const Duration(seconds: 61));
      adapter.status = 200;
      await second.get<Object?>(api);
      expect(adapter.calls, 2);
    },
  );

  test(
    'successive real denials back off exponentially; success resets strikes',
    () async {
      var clock = now;
      final adapter = _Adapter();
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..interceptors.add(
          UpdateRequestGuard(
            readCooldown: () async => null,
            writeCooldown: (_) async {},
            now: () => clock,
          ),
        );
      await _capture(dio.get<Object?>(api));
      clock = clock.add(const Duration(minutes: 1, seconds: 1));
      final second = await _capture(dio.get<Object?>(api));
      expect(
        (second.error as UpdateRequestFailure).retryAt,
        clock.add(const Duration(minutes: 2)),
      );
      clock = clock.add(const Duration(minutes: 2, seconds: 1));
      adapter.status = 200;
      await dio.get<Object?>(api);
      adapter.status = 403;
      final reset = await _capture(dio.get<Object?>(api));
      expect(
        (reset.error as UpdateRequestFailure).retryAt,
        clock.add(const Duration(minutes: 1)),
      );
    },
  );

  test('storage failures do not defeat in-memory suppression', () async {
    final adapter = _Adapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(
        UpdateRequestGuard(
          readCooldown: () async => throw StateError('storage'),
          writeCooldown: (_) async => throw StateError('storage'),
          now: () => now,
        ),
      );
    await _capture(dio.get<Object?>(api));
    final next = await _capture(dio.get<Object?>(api));
    expect((next.error as UpdateRequestFailure).suppressed, isTrue);
    expect(adapter.calls, 1);
  });

  test('cooldown does not block downloads or untrusted origins', () async {
    final adapter = _Adapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(
        UpdateRequestGuard(
          readCooldown: () async => null,
          writeCooldown: (_) async {},
          now: () => now,
        ),
      );
    await _capture(dio.get<Object?>(api));
    for (final url in [
      'https://github.com/LindersOSX/TetoTV-Beta/releases/download/v1.0.91/test.apk',
      'https://api.github.com.evil.test/releases/latest',
      'http://api.github.com/repos/test/releases',
      'https://api.github.com:444/repos/test/releases',
    ]) {
      await _capture(dio.get<Object?>(url));
    }
    expect(adapter.calls, 5);
  });

  test(
    'new update guidance is translated in every supported non-English locale',
    () {
      for (final language in ['es', 'pt', 'fr', 'hi', 'de']) {
        for (final message in [
          updateRequestsLimitedMessage,
          updateRequestDeniedMessage,
        ]) {
          expect(interfaceCleanupTranslations[language]![message], isNotEmpty);
          expect(
            interfaceCleanupTranslations[language]![message],
            isNot(message),
          );
        }
      }
    },
  );
}

DioException _error(
  int status, {
  String url = api,
  Map<String, List<String>> headers = const {},
}) {
  final options = RequestOptions(
    path: url,
    headers: {'authorization': 'Bearer private-token'},
  );
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<Object?>(
      requestOptions: options,
      statusCode: status,
      headers: Headers.fromMap(headers),
      data: 'private-upstream-body',
    ),
  );
}

Future<DioException> _capture(Future<Object?> request) async {
  try {
    await request;
  } on DioException catch (error) {
    return error;
  }
  throw StateError('Expected an HTTP failure.');
}

class _Adapter implements HttpClientAdapter {
  int calls = 0;
  int status = 403;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString('private-upstream-body', status);
  }

  @override
  void close({bool force = false}) {}
}

class _ConcurrentAdapter implements HttpClientAdapter {
  int calls = 0;
  final barrier = Completer<void>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final retryAfter = calls == 1 ? '600' : '120';
    if (calls == 2) barrier.complete();
    await barrier.future;
    return ResponseBody.fromString(
      'private-upstream-body',
      403,
      headers: {
        'retry-after': [retryAfter],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
