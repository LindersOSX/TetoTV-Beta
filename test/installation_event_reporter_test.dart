import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/telemetry/installation_event_reporter.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  testWidgets(
    'Windows native +build version posts install, update and reinstall through the real sender',
    (tester) async {
      var nativeVersion = '1.0.91+410091';
      var nativeBuild = 410091;
      var revision = '1';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        WindowsDesktopBridge.channel,
        (call) async {
          expect(call.method, 'getAppVersion');
          return {
            'versionName': nativeVersion,
            'versionCode': nativeBuild,
            'installationRevision': revision,
          };
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          WindowsDesktopBridge.channel,
          null,
        ),
      );
      final sent = <Map<String, dynamic>>[];
      final dio = Dio(
        BaseOptions(baseUrl: 'https://tetotv.wisp.uno', followRedirects: false),
      );
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/v1/installation-events');
            sent.add(
              validatedInstallationEvent(
                Map<String, dynamic>.from(options.data as Map),
              ),
            );
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 202,
                data: {'status': 'posted'},
              ),
            );
          },
        ),
      );
      final store = _Store();
      final reporter = InstallationEventReporter(
        store,
        BrokerInstallationEventClient(dio: dio),
        loadVersion: AndroidTvBridge.instance.getAppVersion,
        platform: 'windows',
        existingInstallation: false,
        observeLifecycle: false,
      );
      addTearDown(reporter.dispose);
      await tester.runAsync(() async {
        await reporter.synchronize();
        nativeVersion = '1.0.92+410092';
        nativeBuild = 410092;
        revision = '2';
        await reporter.synchronize();
        revision = '3';
        await reporter.synchronize();
        await reporter.synchronize();
      });
      expect(sent.map((event) => event['event_type']), [
        'install',
        'update',
        'reinstall',
      ]);
      expect(sent.map((event) => event['app_version']), [
        '1.0.91',
        '1.0.92',
        '1.0.92',
      ]);
      expect(sent.every((event) => event['platform'] == 'windows'), isTrue);
      expect(sent[1]['previous_version'], '1.0.91');
      expect(sent[1]['previous_build'], 410091);
      expect(jsonEncode(sent), isNot(contains('+410')));
      expect((store.value!['observed'] as Map)['version'], '1.0.92');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final name in [
    '1.0.91',
    '1.0.91+410091',
    '1.0+410091',
    '0.1+410091',
    '2.0.80+410091',
  ]) {
    test('installation version accepts canonical native form $name', () {
      expect(
        installationEventVersionName(AppVersionInfo(name: name, code: 410091)),
        name.split('+').first,
      );
    });
  }
  for (final name in [
    'unknown',
    '1.0.91+410090',
    '1.0.91+0410091',
    '1.0.91+private',
    '1.0.91+410091+1',
    '1.0.91-user@example.com',
  ]) {
    test(
      'invalid or contradictory native version $name stays off the wire',
      () async {
        expect(
          installationEventVersionName(
            AppVersionInfo(name: name, code: 410091),
          ),
          isNull,
        );
        final client = _Client();
        final reporter = InstallationEventReporter(
          _Store(),
          client,
          loadVersion: () async => AppVersionInfo(name: name, code: 410091),
          platform: 'windows',
          existingInstallation: false,
          observeLifecycle: false,
        );
        addTearDown(reporter.dispose);
        await reporter.synchronize();
        expect(client.events, isEmpty);
      },
    );
  }
  test(
    'two app instances cannot race the persisted first-launch queue',
    () async {
      final parent = Directory('build').absolute;
      await parent.create(recursive: true);
      final directory = await parent.createTemp('installation-client-lock-');
      addTearDown(() async {
        if (!directory.absolute.path.startsWith(
          '${parent.path}${Platform.pathSeparator}',
        )) {
          throw StateError('Unsafe test fixture cleanup.');
        }
        await directory.delete(recursive: true);
      });
      final client = _Client();
      final reporters = List.generate(
        2,
        (_) => InstallationEventReporter(
          FileInstallationEventStore(directory: () async => directory),
          client,
          loadVersion: () async => const AppVersionInfo(
            name: '1.0.91',
            code: 410091,
            installationRevision: '1',
          ),
          platform: 'windows',
          existingInstallation: false,
          observeLifecycle: false,
        ),
      );
      for (final reporter in reporters) {
        addTearDown(reporter.dispose);
      }
      await Future.wait(reporters.map((reporter) => reporter.synchronize()));
      await reporters.last.synchronize();
      expect(client.events, hasLength(1));
    },
  );
  test(
    'first launch posts once, without local revision or persistent IDs',
    () async {
      final store = _Store();
      final client = _Client();
      final reporter = _reporter(store, client);
      addTearDown(reporter.dispose);
      await Future.wait(List.generate(5, (_) => reporter.synchronize()));
      await reporter.synchronize();
      expect(client.events, hasLength(1));
      final event = client.events.single;
      expect(event['event_type'], 'install');
      expect(event.keys.toSet(), {
        'schema_version',
        'event_id',
        'event_type',
        'platform',
        'app_version',
        'build_number',
      });
      expect(event['event_id'], matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
      expect(jsonEncode(event), isNot(contains('1234567890123')));
      final restart = _reporter(store, client);
      addTearDown(restart.dispose);
      await restart.synchronize();
      expect(client.events, hasLength(1));
    },
  );
  test(
    'updates and same-build reinstalls get fresh per-event retry IDs',
    () async {
      final store = _Store();
      final client = _Client();
      var version = const AppVersionInfo(
        name: '1.0.91',
        code: 410091,
        installationRevision: '1',
      );
      final reporter = InstallationEventReporter(
        store,
        client,
        loadVersion: () async => version,
        platform: 'windows',
        existingInstallation: false,
        observeLifecycle: false,
      );
      addTearDown(reporter.dispose);
      await reporter.synchronize();
      version = const AppVersionInfo(
        name: '1.0.92',
        code: 410092,
        installationRevision: '2',
      );
      await reporter.synchronize();
      version = const AppVersionInfo(
        name: '1.0.92',
        code: 410092,
        installationRevision: '3',
      );
      await reporter.synchronize();
      expect(client.events.map((e) => e['event_type']), [
        'install',
        'update',
        'reinstall',
      ]);
      expect(client.events[1]['previous_version'], '1.0.91');
      expect(client.events[2]['previous_build'], 410092);
      expect(client.events.map((e) => e['event_id']).toSet(), hasLength(3));
    },
  );
  test(
    'offline failures persist the same event and honor backoff across restart',
    () async {
      final store = _Store();
      final client = _Client()..fail = true;
      var clock = DateTime.utc(2026, 11, 16);
      final first = _reporter(store, client, now: () => clock);
      addTearDown(first.dispose);
      await first.synchronize();
      first.dispose();
      final id = client.attempts.single['event_id'];
      final restarted = _reporter(store, client, now: () => clock);
      addTearDown(restarted.dispose);
      await restarted.synchronize();
      expect(client.attempts, hasLength(1));
      client.fail = false;
      clock = clock.add(const Duration(minutes: 2));
      await restarted.synchronize();
      expect(client.events.single['event_id'], id);
      expect(store.value!['pending'], isEmpty);
    },
  );
  test(
    'existing installs are migration observations, not invented new installs',
    () async {
      final client = _Client();
      final store = _Store();
      final reporter = _reporter(store, client, existing: true);
      addTearDown(reporter.dispose);
      await reporter.synchronize();
      expect(client.events.single['event_type'], 'first_observed');
      expect(client.events.single, isNot(contains('previous_version')));
    },
  );
  test('failed local persistence cannot emit an untracked notice', () async {
    final store = _Store()..failWrite = true;
    final client = _Client();
    final reporter = _reporter(store, client);
    addTearDown(reporter.dispose);
    await reporter.synchronize();
    expect(client.attempts, isEmpty);
  });
  test('corrupt/private queued payloads never reach the network', () async {
    final store = _Store();
    final client = _Client();
    final reporter = _reporter(store, client);
    addTearDown(reporter.dispose);
    client.fail = true;
    await reporter.synchronize();
    ((store.value!['pending'] as List).first['event'] as Map)['account_token'] =
        'private-value';
    store.value!.remove('retry_after_ms');
    client.fail = false;
    await reporter.synchronize();
    expect(client.attempts, hasLength(1));
    expect(client.events, isEmpty);
  });
  test('wire schema rejects account, device and local revision fields', () {
    final event = <String, dynamic>{
      'schema_version': 1,
      'event_id': 'synthetic_event_12345678',
      'event_type': 'install',
      'platform': 'android',
      'app_version': '1.0.91',
      'build_number': 410091,
    };
    expect(validatedInstallationEvent(event), event);
    for (final key in [
      'account_id',
      'device_id',
      'installationRevision',
      'url',
      'watching',
      'ip',
    ]) {
      expect(
        () => validatedInstallationEvent({...event, key: 'private'}),
        throwsFormatException,
      );
    }
  });
  test(
    'transport acknowledges only accepted receipts and rejects redirects',
    () async {
      final dio = Dio(
        BaseOptions(baseUrl: 'https://tetotv.wisp.uno', followRedirects: false),
      );
      var status = 202;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/v1/installation-events');
            expect(
              options.headers.keys.any(
                (k) => k.toLowerCase() == 'authorization',
              ),
              isFalse,
            );
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: status,
                data: {'status': 'posted'},
              ),
            );
          },
        ),
      );
      final client = BrokerInstallationEventClient(dio: dio);
      final event = <String, dynamic>{
        'schema_version': 1,
        'event_id': 'synthetic_event_12345678',
        'event_type': 'install',
        'platform': 'android',
        'app_version': '1.0.91',
        'build_number': 410091,
      };
      await client.send(event);
      status = 302;
      await expectLater(client.send(event), throwsFormatException);
    },
  );
  test(
    'native install revision is closed local metadata, not a free-form field',
    () {
      expect(
        AppVersionInfo.fromMap({
          'versionName': '1.0.91',
          'versionCode': 410091,
          'installationRevision': '123',
        }).installationRevision,
        '123',
      );
      expect(
        AppVersionInfo.fromMap({
          'installationRevision': 'https://private.example',
        }).installationRevision,
        isNull,
      );
    },
  );
}

InstallationEventReporter _reporter(
  _Store store,
  _Client client, {
  bool existing = false,
  DateTime Function()? now,
}) => InstallationEventReporter(
  store,
  client,
  loadVersion: () async => const AppVersionInfo(
    name: '1.0.91',
    code: 410091,
    installationRevision: '1234567890123',
  ),
  platform: 'android',
  existingInstallation: existing,
  now: now,
  observeLifecycle: false,
);

class _Store implements InstallationEventStore {
  Map<String, dynamic>? value;
  bool failWrite = false;
  @override
  Future<Map<String, dynamic>?> read() async => value == null
      ? null
      : jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
  @override
  Future<void> write(Map<String, dynamic> next) async {
    if (failWrite) throw StateError('Fixture unavailable.');
    value = jsonDecode(jsonEncode(next)) as Map<String, dynamic>;
  }
}

class _Client implements InstallationEventClient {
  bool fail = false;
  final attempts = <Map<String, dynamic>>[], events = <Map<String, dynamic>>[];
  @override
  Future<void> send(Map<String, dynamic> event) async {
    attempts.add(Map.of(event));
    if (fail) throw StateError('Fixture offline.');
    events.add(Map.of(event));
  }
}
