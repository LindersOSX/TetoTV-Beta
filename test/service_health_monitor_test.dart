import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/core/network/service_health_interceptor.dart';
import 'package:anime_tv/core/network/service_health_monitor.dart';
import 'package:dio/dio.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'catalog timeouts still update health but defer failure reports',
    () async {
      final received = <DiagnosticIncident>[];
      diagnosticIncidentListener = received.add;
      addTearDown(() => diagnosticIncidentListener = null);
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      harness.adapter.error = DioExceptionType.connectionTimeout;
      harness.dio.options.extra[serviceRequestOperationKey] = 'catalog_lookup';
      await harness.request();
      harness.advance();
      await harness.request();
      expect(received, isEmpty);
      expect(
        harness.events.single.failure,
        ServiceHealthResult.connectionFailure,
      );

      harness.dio.options.extra[serviceRequestOperationKey] = 'tracking_update';
      await harness.request();
      expect(
        received.single.message,
        'AniList request failed (connectionTimeout)',
      );
    },
  );

  test(
    'AniList 404 identifies only a closed operation and never an outage',
    () async {
      final received = <DiagnosticIncident>[];
      diagnosticIncidentListener = received.add;
      addTearDown(() => diagnosticIncidentListener = null);
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      harness.adapter.status = 404;
      await expectLater(
        harness.dio.post<Object?>(
          '/?token=private',
          data: {
            'query': 'private query',
            'variables': {'id': 'private-user-data'},
          },
          options: Options(
            extra: {serviceRequestOperationKey: 'catalog_lookup'},
          ),
        ),
        throwsA(isA<DioException>()),
      );
      expect(received.single.context, {
        'http_status': 404,
        'status_class': '4xx',
        'operation': 'catalog_lookup',
        'reason_code': 'http_not_found',
      });
      expect(
        '${received.single.message} ${received.single.context}',
        isNot(contains('private')),
      );
      expect(harness.events, isEmpty);
      await expectLater(
        harness.dio.post<Object?>(
          '/',
          options: Options(
            extra: {serviceRequestOperationKey: 'private-untrusted-operation'},
          ),
        ),
        throwsA(isA<DioException>()),
      );
      expect((received.last.context as Map)['operation'], 'unknown');
    },
  );

  test(
    'service failures report only fixed technical metadata, not request data',
    () async {
      final received = <DiagnosticIncident>[];
      diagnosticIncidentListener = received.add;
      addTearDown(() => diagnosticIncidentListener = null);
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      harness.adapter.status = 401;
      await harness.request('/account?token=private-request-token');
      expect(received, hasLength(1));
      expect(received.single.message, 'AniList request failed (HTTP 401)');
      expect(received.single.context, {
        'http_status': 401,
        'status_class': '4xx',
        'operation': 'unknown',
      });
      expect(harness.events, isEmpty);
      harness.adapter.error = DioExceptionType.cancel;
      await harness.request();
      expect(received, hasLength(1));
      harness.adapter.error = null;
      harness.dio.options.baseUrl = 'https://private.example';
      await harness.request();
      expect(received, hasLength(1));
    },
  );
  test(
    'initial healthy requests reconcile prior-process incidents only once',
    () async {
      final harness = _Harness(MonitoredService.torbox);
      addTearDown(harness.close);
      harness.adapter.status = 200;
      harness.adapter.body = {'success': true};
      await harness.request();
      expect(harness.events, isEmpty);
      harness.advance();
      await harness.request();
      expect(harness.events.single.recovered, isTrue);
      harness.advance();
      await harness.request();
      expect(harness.events, hasLength(1));
    },
  );
  for (final service in MonitoredService.values) {
    test(
      '${service.label}: repeated 503s and recovery; no request replay',
      () async {
        final harness = _Harness(service);
        addTearDown(harness.close);
        await harness.request();
        expect(harness.events, isEmpty);
        harness.advance();
        await harness.request();
        expect(harness.events.single.service, service);
        expect(
          harness.events.single.failure,
          ServiceHealthResult.serverFailure,
        );
        for (var index = 0; index < 8; index++) {
          await harness.request();
        }
        expect(harness.events, hasLength(1));
        harness.adapter.status = 200;
        harness.adapter.body = {'success': true, 'error': null, 'data': []};
        await harness.request();
        expect(harness.events, hasLength(1));
        harness.advance();
        await harness.request();
        expect(harness.events, hasLength(2));
        expect(harness.events.last.recovered, isTrue);
        expect(
          harness.events.last.notificationId,
          harness.events.first.notificationId,
        );
        expect(
          harness.adapter.calls,
          12,
          reason: 'observer must never retry writes',
        );
        expect(harness.adapter.methods, everyElement('POST'));
      },
    );
  }

  for (final status in [400, 401, 403, 404, 408, 409, 429]) {
    test('HTTP $status is not a service outage', () async {
      final harness = _Harness(MonitoredService.torbox);
      addTearDown(harness.close);
      harness.adapter.status = status;
      await harness.request();
      harness.advance();
      await harness.request();
      expect(harness.events, isEmpty);
    });
  }

  for (final type in DioExceptionType.values) {
    test('$type transport classification is conservative', () async {
      final harness = _Harness(MonitoredService.realDebrid);
      addTearDown(harness.close);
      harness.adapter.error = type;
      await harness.request();
      harness.advance();
      await harness.request();
      final connection = const {
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
      }.contains(type);
      expect(harness.events, hasLength(connection ? 1 : 0));
      if (connection) {
        expect(
          harness.events.single.failure,
          ServiceHealthResult.connectionFailure,
        );
      }
    });
  }

  test(
    'parallel burst and expired evidence do not create an incident',
    () async {
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      await Future.wait(List.generate(30, (_) => harness.request()));
      expect(harness.events, isEmpty);
      harness.advance(const Duration(minutes: 3));
      await harness.request();
      expect(harness.events, isEmpty);
    },
  );

  test(
    'only official HTTPS origin is observed; no CDN or arbitrary extension',
    () async {
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      for (final url in [
        'https://cdn.anilist.co/image.jpg',
        'https://graphql.anilist.co.evil.invalid/api',
        'http://graphql.anilist.co/api',
        'https://graphql.anilist.co:8443/api',
        'https://user:private@graphql.anilist.co/api',
      ]) {
        await harness.request(url);
        harness.advance();
        await harness.request(url);
      }
      expect(harness.events, isEmpty);
    },
  );

  test(
    'accepted 503 responses still count; duplicate installation is harmless',
    () async {
      final harness = _Harness(MonitoredService.torbox);
      addTearDown(harness.close);
      withServiceHealthMonitoring(
        harness.dio,
        MonitoredService.torbox,
        monitor: harness.monitor,
      );
      harness.dio.options.validateStatus = (_) => true;
      await harness.request();
      harness.advance();
      await harness.request();
      expect(harness.events, hasLength(1));
      expect(harness.adapter.calls, 2);
    },
  );

  test(
    'GraphQL HTTP 200 server errors count, auth/rate errors never recover',
    () async {
      final harness = _Harness(MonitoredService.anilist);
      addTearDown(harness.close);
      harness.adapter.status = 200;
      harness.adapter.body = {
        'errors': [
          {'status': 503, 'message': 'private payload'},
        ],
      };
      await harness.request();
      harness.advance();
      await harness.request();
      expect(harness.events, hasLength(1));
      for (final code in [401, 403, 404, 429]) {
        harness.adapter.body = {
          'errors': [
            {'status': code},
          ],
        };
        await harness.request();
        harness.advance();
        await harness.request();
      }
      expect(harness.events, hasLength(1));
      harness.adapter.body = {
        'data': {'Page': {}},
      };
      await harness.request();
      harness.advance();
      await harness.request();
      expect(harness.events.last.recovered, isTrue);
    },
  );

  test(
    'logical API error and HTML success cannot mark service recovered',
    () async {
      final harness = _Harness(MonitoredService.torbox);
      addTearDown(harness.close);
      await harness.request();
      harness.advance();
      await harness.request();
      harness.adapter.status = 200;
      for (final body in [
        {'success': false},
        {'status': 'error'},
        {'error': 'auth_expired'},
        '<html>maintenance</html>',
      ]) {
        harness.adapter.body = body;
        await harness.request();
        harness.advance();
        await harness.request();
      }
      expect(harness.events, hasLength(1));
    },
  );

  test(
    'late old success cannot clear a newer failure, or vice versa',
    () async {
      var now = DateTime.utc(2026, 10, 22);
      final monitor = ServiceHealthMonitor(now: () => now);
      addTearDown(monitor.dispose);
      final events = <ServiceHealthEvent>[];
      monitor.events.listen(events.add);
      const service = MonitoredService.myAnimeList;
      final old = monitor.startRequest();
      monitor.observe(
        service,
        ServiceHealthResult.serverFailure,
        requestSequence: monitor.startRequest(),
      );
      now = now.add(const Duration(seconds: 4));
      monitor.observe(
        service,
        ServiceHealthResult.serverFailure,
        requestSequence: monitor.startRequest(),
      );
      monitor.observe(
        service,
        ServiceHealthResult.success,
        requestSequence: old,
      );
      now = now.add(const Duration(seconds: 4));
      monitor.observe(
        service,
        ServiceHealthResult.success,
        requestSequence: old,
      );
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
      final staleFailure = monitor.startRequest();
      monitor.observe(
        service,
        ServiceHealthResult.success,
        requestSequence: monitor.startRequest(),
      );
      now = now.add(const Duration(seconds: 4));
      monitor.observe(
        service,
        ServiceHealthResult.success,
        requestSequence: monitor.startRequest(),
      );
      monitor.observe(
        service,
        ServiceHealthResult.serverFailure,
        requestSequence: staleFailure,
      );
      now = now.add(const Duration(seconds: 4));
      monitor.observe(
        service,
        ServiceHealthResult.serverFailure,
        requestSequence: staleFailure,
      );
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(2));
      expect(events.last.recovered, isTrue);
    },
  );
}

class _Harness {
  _Harness(MonitoredService service) {
    monitor = ServiceHealthMonitor(now: () => now);
    dio = withServiceHealthMonitoring(
      Dio(BaseOptions(baseUrl: 'https://${service.hosts.first}')),
      service,
      monitor: monitor,
    )..httpClientAdapter = adapter;
    monitor.events.listen(events.add);
  }
  var now = DateTime.utc(2026, 10, 22);
  late final ServiceHealthMonitor monitor;
  late final Dio dio;
  final adapter = _Adapter();
  final events = <ServiceHealthEvent>[];
  void advance([Duration duration = const Duration(seconds: 4)]) =>
      now = now.add(duration);
  Future<void> request([String path = '/api']) async {
    try {
      await dio.post<Object?>(
        path,
        data: {'token': 'secret', 'url': 'private'},
      );
    } on DioException {
      // Verify observation preserves the caller's original failure path.
    }
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> close() async {
    dio.close(force: true);
    await monitor.dispose();
  }
}

class _Adapter implements HttpClientAdapter {
  int status = 503;
  Object body = {'message': 'private server error'};
  DioExceptionType? error;
  int calls = 0;
  final methods = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    methods.add(options.method);
    if (error != null) {
      throw DioException(requestOptions: options, type: error!);
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
