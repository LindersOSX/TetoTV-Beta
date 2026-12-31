import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/core/network/anilist_request_gate.dart';
import 'package:anime_tv/features/tracking/data/anilist_tracking_repository.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'one client rate limit blocks another, including writes, until expiry',
    () async {
      var now = DateTime.utc(2026, 10, 5);
      final gate = AniListRequestGate(now: () => now);
      var requests = 0;
      final first = _dio((_) {
        requests++;
        return ResponseBody.fromString(
          '{}',
          429,
          headers: {
            'retry-after': ['7'],
          },
        );
      }, gate: gate);
      final second = _dio((_) {
        requests++;
        return _json({'data': {}});
      }, gate: gate);
      await expectLater(first.post(''), throwsA(_limited));
      expect(gate.remaining, const Duration(seconds: 7));
      await expectLater(
        second.post(
          '',
          data: {'query': 'mutation { SaveMediaListEntry { id } }'},
        ),
        throwsA(_limited),
      );
      expect(requests, 1);
      now = now.add(const Duration(seconds: 6));
      await expectLater(second.post(''), throwsA(_limited));
      expect(requests, 1);
      now = now.add(const Duration(seconds: 1));
      await second.post('');
      expect(requests, 2, reason: 'no queued mutation is replayed on recovery');
    },
  );

  test('Retry-After date and reset header use the later deadline', () {
    final now = DateTime.utc(2026, 10, 5);
    final headers = Headers.fromMap({
      'retry-after': [HttpDate.format(now.add(const Duration(seconds: 12)))],
      'x-ratelimit-reset': [
        '${now.add(const Duration(seconds: 20)).millisecondsSinceEpoch ~/ 1000}',
      ],
    });
    expect(
      AniListRequestGate.retryDelay(headers, now: now),
      const Duration(seconds: 20),
    );
  });

  test('missing, expired, duplicate and malicious headers stay bounded', () {
    final now = DateTime.utc(2026, 10, 5);
    for (final headers in [
      Headers(),
      Headers.fromMap({
        'retry-after': ['not-a-date'],
      }),
      Headers.fromMap({
        'retry-after': ['-42'],
      }),
      Headers.fromMap({
        'retry-after': ['1', '3'],
      }),
      Headers.fromMap({
        'x-ratelimit-reset': ['1'],
      }),
    ]) {
      expect(
        AniListRequestGate.retryDelay(headers, now: now),
        const Duration(minutes: 1),
      );
    }
    expect(
      AniListRequestGate.retryDelay(
        Headers.fromMap({
          'retry-after': ['999999999'],
        }),
        now: now,
      ),
      const Duration(hours: 24),
    );
  });

  test('last successful response blocks requests at remaining zero', () async {
    final now = DateTime.utc(2026, 10, 5);
    final gate = AniListRequestGate(now: () => now);
    var requests = 0;
    final dio = _dio((_) {
      requests++;
      return _json(
        {'data': {}},
        headers: {
          'x-ratelimit-remaining': ['0'],
          'x-ratelimit-reset': ['${now.millisecondsSinceEpoch ~/ 1000 + 9}'],
        },
      );
    }, gate: gate);
    expect((await dio.post('')).statusCode, 200);
    expect(gate.remaining, const Duration(seconds: 9));
    await expectLater(dio.post(''), throwsA(_limited));
    expect(requests, 1);
  });

  test('a late success cannot clear an existing cooldown', () {
    final gate = AniListRequestGate(now: () => DateTime.utc(2026, 10, 5));
    gate.observe(
      Headers.fromMap({
        'retry-after': ['11'],
      }),
      rateLimited: true,
    );
    gate.observe(
      Headers.fromMap({
        'x-ratelimit-remaining': ['24'],
      }),
      rateLimited: false,
    );
    expect(gate.remaining, const Duration(seconds: 11));
  });

  test('GraphQL rate limit inside HTTP 200 also starts a cooldown', () async {
    final gate = AniListRequestGate();
    var requests = 0;
    final dio = _dio((_) {
      requests++;
      return _json({
        'errors': [
          {'status': 429, 'message': 'private response'},
        ],
      });
    }, gate: gate);
    await expectLater(dio.post(''), throwsA(_limited));
    await expectLater(dio.post(''), throwsA(_limited));
    expect(requests, 1);
  });

  test(
    'cooldown never blocks another provider or leaks the response body',
    () async {
      final gate = AniListRequestGate();
      final dio = _dio(
        (_) => ResponseBody.fromString('private-response', 429),
        gate: gate,
      );
      await expectLater(dio.post(''), throwsA(_limited));
      try {
        await dio.post('');
        fail('Cooldown must reject locally.');
      } on DioException catch (error) {
        expect(error.response?.data, isNull);
        expect(error.toString(), isNot(contains('private-response')));
      }
      var calls = 0;
      final other = _dio((_) {
        calls++;
        return _json({'name': 'OtherUser'});
      }, gate: gate);
      await other.get('https://api.myanimelist.net/v2/users/@me');
      expect(calls, 1);
    },
  );

  test(
    'HTTP stream rate-limit responses remain available to their consumer',
    () async {
      final gate = AniListRequestGate();
      final dio = _dio((_) => ResponseBody.fromString('{}', 429), gate: gate);
      final response = await dio.get<ResponseBody>(
        '',
        options: Options(
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
        ),
      );
      expect(response.statusCode, 429);
      await response.data!.stream.listen((_) {}).cancel();
      expect(gate.remaining, greaterThan(Duration.zero));
      await expectLater(dio.get(''), throwsA(_limited));
    },
  );

  test('parallel home shelves share one Viewer lookup', () async {
    final viewerReady = Completer<void>();
    var viewerCalls = 0;
    var listCalls = 0;
    final dio = _dio((options) async {
      final query = (options.data as Map)['query'] as String;
      if (query.contains('Viewer')) {
        viewerCalls++;
        await viewerReady.future;
        return _json({
          'data': {
            'Viewer': {'id': 42},
          },
        });
      }
      listCalls++;
      return _json({
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': false},
            'mediaList': [],
          },
        },
      });
    });
    final repository = AniListTrackingRepository(
      accessToken: 'test-token',
      dio: dio,
    );
    final pending = Future.wait([
      repository.list(TrackingListStatus.watching),
      repository.list(TrackingListStatus.planToWatch),
      repository.list(TrackingListStatus.completed),
    ]);
    await Future<void>.delayed(Duration.zero);
    viewerReady.complete();
    expect(await pending, everyElement(isEmpty));
    expect(viewerCalls, 1);
    expect(listCalls, 3);
  });

  test('a failed Viewer lookup is retried after the shared cooldown', () async {
    var now = DateTime.utc(2026, 10, 5);
    final gate = AniListRequestGate(now: () => now);
    var viewerCalls = 0;
    final dio = _dio((options) {
      final query = (options.data as Map)['query'] as String;
      if (query.contains('Viewer')) {
        viewerCalls++;
        if (viewerCalls == 1) {
          return ResponseBody.fromString(
            '{}',
            429,
            headers: {
              'retry-after': ['3'],
            },
          );
        }
        return _json({
          'data': {
            'Viewer': {'id': 42},
          },
        });
      }
      return _json({
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': false},
            'mediaList': [],
          },
        },
      });
    }, gate: gate);
    final repository = AniListTrackingRepository(
      accessToken: 'test-token',
      dio: dio,
    );
    await expectLater(
      repository.list(TrackingListStatus.watching),
      throwsA(_limited),
    );
    await expectLater(
      repository.list(TrackingListStatus.watching),
      throwsA(_limited),
    );
    expect(viewerCalls, 1);
    now = now.add(const Duration(seconds: 3));
    expect(await repository.list(TrackingListStatus.watching), isEmpty);
    expect(viewerCalls, 2);
  });
}

final _limited = isA<DioException>().having(
  (error) => error.response?.statusCode,
  'status',
  429,
);

ResponseBody _json(
  Map<String, Object?> body, {
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
    ...headers,
  },
);

Dio _dio(
  FutureOr<ResponseBody> Function(RequestOptions) respond, {
  AniListRequestGate? gate,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://graphql.anilist.co'))
    ..httpClientAdapter = _Adapter(respond);
  return withAniListRequestGate(dio, gate: gate ?? AniListRequestGate());
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);

  @override
  void close({bool force = false}) {}
}
