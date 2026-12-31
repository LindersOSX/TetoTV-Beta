import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/diagnostics/ui_diagnostic_context.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/catalog/domain/catalog_availability_exception.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/auth/data/anilist_pairing_client.dart';
import 'package:anime_tv/features/marketplace/domain/web_provider_search_cancelled.dart';
import 'package:anime_tv/features/settings/application/simkl_account_controller.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/data/direct_torrent_stream_resolver.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'observed failures include classification and stay redacted in advanced context',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.recordDiagnosticFailure(
        const DiagnosticIncident(
          component: 'player-release',
          severity: 'error',
          message: 'Release failed',
          context: {
            'stage': 'search',
            'reason_code': 'network',
            'elapsed_ms': 6200,
            'queue_ms': 50,
            'token': 'private-token',
            'url': 'https://private.example/video',
          },
        ),
      );
      final report = client.reports.single;
      expect(report.classification.type, 'error');
      expect(report.classification.severity, 'high');
      final context =
          (jsonDecode(report.advancedDiagnostics!) as Map)['crashContext']
              as Map;
      expect(context['reportType'], 'error');
      expect(context['severity'], 'high');
      expect(context['handling'], 'observed');
      expect(report.stack, contains('"stage":"search"'));
      expect(report.stack, contains('"reason_code":"network"'));
      expect(report.stack, contains('"queue_ms":50'));
      expect(
        report.stack.indexOf('"stage":"search"'),
        lessThan(report.stack.indexOf('ui_snapshot_v1')),
      );
      expect(report.advancedDiagnostics, isNot(contains('private-token')));
      expect(report.advancedDiagnostics, isNot(contains('private.example')));
    },
  );
  test(
    'a later error cannot overwrite an undelivered incident while the receiver is unavailable',
    () async {
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(
        _CrashClient(fail: true),
        platform,
      )..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.record(kind: 'flutter', error: StateError('first issue'));
      await reporter.record(kind: 'flutter', error: StateError('second issue'));
      expect(platform.stored, hasLength(1));
      expect(platform.pendingReport!['message'], contains('first issue'));
    },
  );
  test(
    'alternating errors deduplicate and an error storm cannot suppress a native crash',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.record(kind: 'flutter', error: StateError('A'));
      await reporter.record(kind: 'flutter', error: StateError('B'));
      await reporter.record(kind: 'flutter', error: StateError('A'));
      expect(client.reports, hasLength(2));
      for (var i = 0; i < 30; i++) {
        await reporter.record(kind: 'flutter', error: StateError('issue $i'));
      }
      expect(client.reports, hasLength(20));
      await reporter.record(
        kind: 'native',
        error: StateError('process exited'),
      );
      expect(client.reports, hasLength(21));
      expect(client.reports.last.classification.type, 'crash');
      expect(client.reports.last.classification.severity, 'critical');
    },
  );
  test(
    'reported artwork handshake/timeouts without stacks remain recoverable, not crashes',
    () async {
      final client = _CrashClient();
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(client, platform)
        ..setEnabled(true);
      addTearDown(reporter.dispose);
      for (final error in <Object>[
        const HandshakeException('Connection terminated during handshake'),
        Exception(
          'ClientException: Connection timed out, uri=https://example.com/image.jpg',
        ),
        Exception('ClientException: Connection closed while receiving data'),
      ]) {
        await reporter.record(
          kind: 'flutter',
          error: error,
          frameworkLibrary: 'image resource service',
        );
      }
      expect(client.reports, hasLength(3));
      expect(
        client.reports.every(
          (report) =>
              report.classification.type == 'error' &&
              report.classification.severity == 'low',
        ),
        isTrue,
      );
      await reporter.record(
        kind: 'flutter',
        error: StateError('Image decoder invariant failed'),
        frameworkLibrary: 'image resource service',
      );
      await reporter.record(
        kind: 'platform',
        error: const HandshakeException(
          'Connection terminated during handshake',
        ),
      );
      expect(client.reports, hasLength(5));
    },
  );
  test('web search cancellation is not an application crash', () async {
    final client = _CrashClient();
    final platform = _CrashPlatform();
    final reporter = AnonymousCrashReporter(client, platform)..setEnabled(true);
    addTearDown(reporter.dispose);
    await reporter.record(
      kind: 'platform',
      error: const WebProviderSearchCancelled(),
    );
    expect(client.reports, isEmpty);
    expect(platform.stored, isEmpty);
    await reporter.record(
      kind: 'platform',
      error: Exception('Connection closed while receiving data'),
    );
    expect(client.reports, hasLength(1));
  });
  test(
    'handled torrent capacity limits are not crashes but unexpected failures remain reportable',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      addTearDown(reporter.dispose);
      for (final limit in [false, true]) {
        await reporter.recordHandled(
          area: AnonymousErrorArea.playback,
          error: DirectTorrentStorageException(fileLimit: limit),
        );
      }
      expect(client.reports, hasLength(2));
      expect(
        client.reports.every((report) => report.classification.type == 'error'),
        isTrue,
      );
      await reporter.recordHandled(
        area: AnonymousErrorArea.playback,
        error: StateError('Storage invariant failed'),
      );
      expect(client.reports, hasLength(3));
    },
  );
  test(
    'two-part Public and renumbered Beta crash versions retain provenance',
    () async {
      for (final version in ['1.0', '1.0.78']) {
        final platform = _CrashPlatform()
          ..pendingReport = {
            'report_id': 'anr-new-numbering',
            'kind': 'anr',
            'message': 'Android reported a stall',
            'stack':
                'thread_capture selected=3 available=7 omitted=4 selection=main_lock_owner_runtime\n'
                '"flutter.raster" tid=12 state=Native\n'
                'native: #00 rel_pc=0x1234 module=libflutter.so function=Dart_Invoke+12 build_id=0123-4567-89ab-cdef',
            'occurred_at': '2026-10-03T17:55:49.883Z',
            'app_version': version,
            'build_number': 410057,
          };
        final client = _CrashClient();
        final reporter = AnonymousCrashReporter(client, platform)
          ..setEnabled(true);
        await reporter.record(kind: 'platform', error: StateError('new crash'));
        final historic = client.reports.first;
        expect(historic.appVersion, version);
        expect(historic.buildNumber, 410057);
        expect(historic.stack, contains('"flutter.raster"'));
        expect(historic.stack, contains('module=libflutter.so'));
        expect(historic.stack, contains('build_id=0123-4567-89ab-cdef'));
        reporter.dispose();
      }
    },
  );

  test(
    'legacy queued report without version uses unknown, never current build',
    () async {
      final platform = _CrashPlatform()
        ..pendingReport = {
          'report_id': 'java-legacy',
          'kind': 'java',
          'message': 'legacy crash',
          'stack': '',
          'occurred_at': '2026-08-12T12:00:00.000Z',
        };
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, platform)
        ..setEnabled(true);
      await reporter.record(kind: 'platform', error: StateError('new crash'));
      expect(client.reports.first.appVersion, '0.0.0');
      expect(client.reports.first.buildNumber, 1);
      expect(client.reports.last.appVersion, '1.2.3');
    },
  );

  test(
    'worst-case encoded report fits the unchanged native JSON queue',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      await reporter.record(
        kind: 'flutter',
        error: StateError('\u0000界"\\' * 500),
        stack: StackTrace.fromString(
          List.filled(45, '\u0000界"\\' * 40).join('\n'),
        ),
      );
      final report = client.reports.single;
      expect(
        utf8.encode(jsonEncode(report.toLocalJson())).length,
        lessThanOrEqualTo(12000),
      );
      expect(report.stack, isNot(contains('\u0000')));
      expect(report.message, isNot(contains('\u0000')));
    },
  );

  test('crash context is frozen before queued asynchronous work', () async {
    final context = UiDiagnosticContext()
      ..configure(screen: 'manga', languageCode: 'es');
    context.recordFocus(control: 'manga.section.sources', ordinal: 3);
    context.recordNavigation('right');
    final client = _CrashClient();
    final reporter = AnonymousCrashReporter(
      client,
      _CrashPlatform(),
      uiDiagnostics: context,
    )..setEnabled(true);
    final result = reporter.record(
      kind: 'flutter',
      error: StateError('boom'),
      frameworkLibrary: 'rendering library',
      stack: StackTrace.fromString(
        '#0 Widget.build (package:anime_tv/app/app.dart:10:4)',
      ),
    );
    context.configure(screen: 'home', languageCode: 'en');
    await result;
    final report = client.reports.single;
    expect(report.stack, contains('screen=manga language=es'));
    expect(report.stack, contains('manga.section.sources'));
    expect(report.stack, contains('framework_area=rendering'));
    expect(
      report.stack,
      contains('package anime_tv/app/app.dart line=10 column=4'),
    );
    expect(report.stack, isNot(contains('screen=home')));
    expect(report.toWireJson().keys.toSet(), {
      'schema_version',
      'event_id',
      'kind',
      'message',
      'stack',
      'occurred_at',
      'app_version',
      'build_number',
      'android_sdk',
      'abi',
      'device_class',
      'advanced_diagnostics',
    });
  });

  test(
    'queued report retains its original build and context after upgrade',
    () async {
      final platform = _CrashPlatform()
        ..pendingReport = {
          'report_id': 'dart-old-build',
          'kind': 'flutter',
          'message': 'old crash',
          'stack': 'ui_snapshot_v1 screen=manga language=de',
          'occurred_at': '2026-08-12T12:00:00.000Z',
          'app_version': '1.0.1',
          'build_number': 101,
          'android_sdk': 30,
          'abi': 'armeabi-v7a',
          'device_class': 'tv',
        };
      final context = UiDiagnosticContext()..configure(screen: 'home');
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(
        client,
        platform,
        uiDiagnostics: context,
      )..setEnabled(true);
      // Flush startup work by submitting a second, distinct report.
      await reporter.record(
        kind: 'platform',
        error: StateError('second crash'),
      );
      final previous = client.reports.first;
      expect(previous.appVersion, '1.0.1');
      expect(previous.buildNumber, 101);
      expect(previous.androidSdk, 30);
      expect(previous.abi, 'armeabi-v7a');
      expect(previous.stack, 'ui_snapshot_v1 screen=manga language=de');
      expect(previous.occurredAt, DateTime.utc(2026, 8, 12, 12));
    },
  );

  test(
    'native technical fingerprints survive without loosening secret redaction',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      const groupedBuildId = 'abcd-ef01-2345-6789-abcd-ef01-2345-6789';
      await reporter.record(
        kind: 'native',
        error: StateError('native process crash'),
        stack: StackTrace.fromString(
          'native_tombstone_protobuf fingerprint=abcdef0123456789\n'
          'thread_selection=exact_tid\n'
          'frame_0 rel_pc=0x4eddb4 module=libflutter.so build_id=$groupedBuildId\n'
          'native: #00 rel_pc=0x2233_4455 module=libflutter.so\n'
          'room_code=22334455\n'
          'Authorization: Bearer top-secret\n'
          'token=abcdef0123456789abcdef0123456789\n'
          'https://private.example/episode?signature=private-signature',
        ),
      );
      final stack = client.reports.single.stack;
      expect(stack, contains('fingerprint=abcdef0123456789'));
      expect(stack, contains('thread_selection=exact_tid'));
      expect(stack, contains('rel_pc=0x2233_4455 module=libflutter.so'));
      expect(stack, contains('build_id=$groupedBuildId'));
      for (final secret in [
        'top-secret',
        'private.example',
        'private-signature',
        'abcdef0123456789abcdef0123456789',
        '22334455',
      ]) {
        expect(stack, isNot(contains(secret)));
      }
    },
  );

  test(
    'reporting stays completely dormant while the preference is off',
    () async {
      final client = _CrashClient();
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(client, platform);

      await reporter.record(
        kind: 'flutter',
        error: StateError('should stay local'),
        stack: StackTrace.current,
      );

      expect(client.reports, isEmpty);
      expect(platform.stored, isEmpty);
      expect(platform.enabled, isFalse);
    },
  );

  test(
    'loaded false preference disables stale native consent and clears pending once',
    () async {
      final platform = _CrashPlatform()
        ..enabled = true
        ..pendingReport = {
          'report_id': 'stale-native-report',
          'kind': 'java',
          'message': 'queued before the saved preference loaded',
          'stack': '',
          'occurred_at': '2026-08-12T12:00:00.000Z',
        };
      final reporter = AnonymousCrashReporter(_CrashClient(), platform);

      reporter.setEnabled(false);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(platform.enabled, isFalse);
      expect(platform.pendingReport, isNull);
      expect(platform.setEnabledCalls, [false]);
      expect(platform.clearCalls, 1);

      reporter.setEnabled(false);
      await Future<void>.delayed(Duration.zero);
      expect(platform.setEnabledCalls, [false]);
      expect(platform.clearCalls, 1);
    },
  );

  test('opted-in report is redacted, delivered, and acknowledged', () async {
    const sha256LikeValue =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
    final client = _CrashClient();
    final platform = _CrashPlatform();
    final reporter = AnonymousCrashReporter(client, platform);
    reporter.setEnabled(true);

    await reporter.record(
      kind: 'flutter',
      error: StateError(
        'failed at https://secret.example/path?token=abc '
        'content://media.documents/document/video%3Aprivate-show.mkv '
        '$sha256LikeValue',
      ),
      stack: StackTrace.fromString(
        'Bearer very-secret-token\n'
        'https://source.example/episode\n'
        '/storage/emulated/0/Private Show Episode 7.mkv\n'
        'at dev.animetv.Player.open(Player.kt:42)',
      ),
    );

    expect(platform.enabled, isTrue);
    expect(client.reports, hasLength(1));
    final report = client.reports.single;
    expect(report.message, contains('[URL]'));
    expect(report.message, contains('[INFO_HASH]'));
    expect(report.message, isNot(contains(sha256LikeValue)));
    expect(report.message, isNot(contains('secret.example')));
    expect(report.message, isNot(contains('private-show')));
    expect(report.message, contains('[URI]'));
    expect(report.stack, contains('Bearer [REDACTED]'));
    expect(report.stack, isNot(contains('source.example')));
    expect(report.stack, isNot(contains('Private Show Episode 7.mkv')));
    expect(report.stack, contains('[PATH]'));
    expect(report.stack, contains('dev.animetv.Player.open(Player.kt:42)'));
    expect(report.toWireJson(), isNot(contains('report_id')));
    expect(report.toWireJson()['event_id'], report.reportId);
    expect(platform.acknowledged, [report.reportId]);
    expect(report.deviceClass, 'tv');
  });

  test(
    'anonymous reports remove extension packages while explicit diagnostics may retain them',
    () async {
      const canonicalPackage = 'eu.kanade.tachiyomi.animeextension.en.fixture';
      const customPackage = 'org.example.private.extension';
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);

      await reporter.record(
        kind: 'platform',
        error: StateError(
          'provider failed: $canonicalPackage; '
          'extensionPackage=$customPackage; user_id=private-viewer',
        ),
        stack: StackTrace.fromString(
          'packageName: $customPackage\n'
          '#0 Widget.build (package:anime_tv/app/app.dart:10:4)',
        ),
      );

      final report = client.reports.single;
      expect(report.message, contains('[EXTENSION PACKAGE]'));
      expect(report.stack, contains('[EXTENSION PACKAGE]'));
      expect(report.message, isNot(contains(canonicalPackage)));
      expect(report.message, isNot(contains(customPackage)));
      expect(report.stack, isNot(contains(customPackage)));
      expect(report.message, isNot(contains('private-viewer')));
      expect(
        report.stack,
        contains('package anime_tv/app/app.dart line=10 column=4'),
      );
    },
  );

  test('failed delivery remains queued and is retried next launch', () async {
    final platform = _CrashPlatform();
    final failing = _CrashClient(fail: true);
    final first = AnonymousCrashReporter(failing, platform);
    first.setEnabled(true);
    await first.record(
      kind: 'platform',
      error: ArgumentError('boom'),
      stack: StackTrace.current,
    );

    expect(platform.pendingReport, isNotNull);
    expect(platform.acknowledged, isEmpty);

    final succeeding = _CrashClient();
    final second = AnonymousCrashReporter(succeeding, platform);
    second.setEnabled(true);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(succeeding.reports, hasLength(1));
    expect(platform.pendingReport, isNull);
    expect(platform.acknowledged, hasLength(1));
  });

  test('opting out clears any queued report', () async {
    final platform = _CrashPlatform()
      ..pendingReport = {
        'report_id': 'dart-1',
        'kind': 'flutter',
        'message': 'queued',
        'stack': '',
        'occurred_at': '2026-08-12T12:00:00.000Z',
      };
    final reporter = AnonymousCrashReporter(_CrashClient(), platform);
    reporter.setEnabled(true);
    await Future<void>.delayed(Duration.zero);
    reporter.setEnabled(false);
    await Future<void>.delayed(Duration.zero);

    expect(platform.enabled, isFalse);
    expect(platform.pendingReport, isNull);
    expect(platform.clearCalls, greaterThanOrEqualTo(1));
  });

  test(
    'handled errors use the consent gate and redact their details',
    () async {
      final client = _CrashClient();
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(client, platform);

      await reporter.recordHandled(
        area: AnonymousErrorArea.playback,
        error: StateError('failed at https://private.example/watch?token=abc'),
        stack: StackTrace.fromString('Bearer private-token'),
      );
      expect(client.reports, isEmpty);

      reporter.setEnabled(true);
      await reporter.recordHandled(
        area: AnonymousErrorArea.playback,
        error: StateError('failed at https://private.example/watch?token=abc'),
        stack: StackTrace.fromString('Bearer private-token'),
      );

      expect(client.reports, hasLength(1));
      expect(client.reports.single.kind, 'platform');
      expect(client.reports.single.message, contains('Handled playback error'));
      expect(client.reports.single.message, contains('[URL]'));
      expect(client.reports.single.message, isNot(contains('private.example')));
      expect(client.reports.single.stack, contains('Bearer [REDACTED]'));
    },
  );

  test(
    'recoverable failures are errors while normal cancellation and empty states stay quiet',
    () async {
      final client = _CrashClient();
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(client, platform);
      reporter.setEnabled(true);
      final errors = <Object>[
        DioException(
          requestOptions: RequestOptions(path: '/cancelled'),
          type: DioExceptionType.cancel,
        ),
        const DebridCacheMissException(DebridService.realDebrid),
        const WebStreamPreflightFailure('validation_failed'),
        CatalogTrackingValidationError.connectionRequired(),
        CatalogTrackingValidationError.missingMediaId(),
        const AiringCalendarUnavailableException(),
        const AnimeDetailsUnavailableException(),
        const CatalogCollectionUnavailableException(
          CatalogCollectionSurface.staff,
        ),
        const CatalogCollectionUnavailableException(
          CatalogCollectionSurface.studio,
        ),
        const AniListCatalogException(
          'Public catalog unavailable.',
          retryable: true,
        ),
        const AniListCatalogException(
          'AniList rejected this request.',
          retryable: false,
          httpStatus: 403,
          publicAccessDenied: true,
        ),
        const SimklBrokerNotConfigured(),
        for (final reason in [
          'dns_lookup_failed',
          'network_timeout',
          'network_failure',
          'rate_limited',
          'service_unavailable',
        ])
          TrackingPairingServiceException(
            reasonCode: reason,
            message: 'Pairing service unavailable.',
          ),
        StateError('No results matched these filters.'),
        StateError('authorization_pending'),
        StateError('access_denied'),
      ];

      for (final error in errors) {
        await reporter.recordHandled(
          area: AnonymousErrorArea.applicationState,
          error: error,
          stack: StackTrace.current,
        );
      }

      expect(client.reports, hasLength(6));
      expect(
        client.reports.every((report) => report.classification.type == 'error'),
        isTrue,
      );
      expect(
        client.reports.any(
          (report) =>
              report.message.contains('No results') ||
              report.message.contains('authorization_pending'),
        ),
        isFalse,
      );
    },
  );

  test('unexpected pairing errors still produce crash reports', () async {
    final client = _CrashClient();
    final reporter = AnonymousCrashReporter(client, _CrashPlatform())
      ..setEnabled(true);
    addTearDown(reporter.dispose);
    await reporter.recordHandled(
      area: AnonymousErrorArea.applicationState,
      error: TrackingPairingServiceException(
        reasonCode: 'invalid_response',
        message: 'The pairing response was invalid.',
      ),
      stack: StackTrace.current,
    );
    expect(client.reports, hasLength(1));
  });

  test(
    'query bugs and unexpected StateErrors are not hidden as catalog outages',
    () async {
      for (final error in <Object>[
        const AniListCatalogException(
          'Cannot query field originalVoiceCast.',
          retryable: false,
        ),
        const AniListCatalogException(
          'Forbidden GraphQL operation.',
          retryable: false,
          httpStatus: 403,
        ),
        StateError('Staff mapping invariant failed.'),
      ]) {
        final client = _CrashClient();
        final reporter = AnonymousCrashReporter(client, _CrashPlatform())
          ..setEnabled(true);
        addTearDown(reporter.dispose);
        await reporter.recordHandled(
          area: AnonymousErrorArea.applicationState,
          error: error,
          stack: StackTrace.current,
        );
        expect(client.reports, hasLength(1), reason: error.toString());
      }
    },
  );

  test('the new filter does not suppress fatal or ANR reporting', () async {
    for (final kind in ['platform', 'anr']) {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform())
        ..setEnabled(true);
      addTearDown(reporter.dispose);
      await reporter.record(
        kind: kind,
        error: const CatalogCollectionUnavailableException(
          CatalogCollectionSurface.staff,
        ),
      );
      expect(client.reports, hasLength(1));
    }
  });

  test(
    'artwork failures are low severity errors and other unhandled errors are high',
    () async {
      final client = _CrashClient();
      final platform = _CrashPlatform();
      final reporter = AnonymousCrashReporter(client, platform);
      reporter.setEnabled(true);

      await reporter.record(
        kind: 'flutter',
        error: Exception(
          "ClientException with SocketException: Failed host lookup: 's4.anilist.co'",
        ),
      );
      await reporter.recordHandled(
        area: AnonymousErrorArea.applicationState,
        error: Exception(
          "ClientException: Failed host lookup: 'cdn.myanimelist.net'",
        ),
      );
      await reporter.record(
        kind: 'flutter',
        error: Exception(
          "ClientException: Failed host lookup: 'media.kitsu.app'",
        ),
      );
      await reporter.record(
        kind: 'flutter',
        error: HttpException(
          'Connection reset by peer',
          uri: Uri.https('artworks.thetvdb.com', '/logo.png'),
        ),
      );
      await reporter.record(
        kind: 'flutter',
        error: HttpException(
          'Connection reset by peer',
          uri: Uri.https('assets.fanart.tv', '/fanart/logo.png'),
        ),
      );
      await reporter.record(
        kind: 'flutter',
        error: HttpException(
          'Connection reset by peer',
          uri: Uri.https('image.tmdb.org', '/t/p/original/logo.png'),
        ),
      );
      await reporter.record(
        kind: 'flutter',
        error: HttpException(
          'Software caused connection abort',
          uri: Uri.https('s4.anilist.co', '/poster.jpg'),
        ),
      );

      expect(client.reports, isNotEmpty);
      expect(
        client.reports.every(
          (report) =>
              report.classification.type == 'error' &&
              report.classification.severity == 'low',
        ),
        isTrue,
      );
      final previous = client.reports.length;
      await reporter.record(
        kind: 'platform',
        error: Exception(
          "DioException: Failed host lookup: 'graphql.anilist.co'",
        ),
        stack: StackTrace.fromString('CatalogController.refresh'),
      );

      expect(client.reports, hasLength(previous + 1));
      expect(client.reports.last.message, contains('Failed host lookup'));
      expect(client.reports.last.classification.severity, 'high');
    },
  );

  test(
    'handled reports are deduplicated and capped per rolling window',
    () async {
      final client = _CrashClient();
      final reporter = AnonymousCrashReporter(client, _CrashPlatform());
      reporter.setEnabled(true);
      final stack = StackTrace.fromString('frame one');

      await reporter.recordHandled(
        area: AnonymousErrorArea.catalog,
        error: StateError('duplicate'),
        stack: stack,
      );
      await reporter.recordHandled(
        area: AnonymousErrorArea.catalog,
        error: StateError('duplicate'),
        stack: stack,
      );
      for (var index = 1; index <= 6; index++) {
        await reporter.recordHandled(
          area: AnonymousErrorArea.catalog,
          error: StateError('unique $index'),
          stack: stack,
        );
      }

      // The first report plus five unique reports consume the six-report quota.
      expect(client.reports, hasLength(6));
      expect(
        client.reports.where((report) => report.message.contains('duplicate')),
        hasLength(1),
      );
      expect(client.reports.last.message, contains('unique 5'));
    },
  );

  test(
    'provider observer captures an AsyncError once until recovery',
    () async {
      final captured = <Object>[];
      final observer = AnonymousHandledErrorObserver(
        report: ({required area, required error, stack}) async {
          expect(area, AnonymousErrorArea.applicationState);
          captured.add(error);
        },
      );
      final provider = Provider<int>((ref) => 1);
      final container = ProviderContainer();
      final error = StateError('provider failed');
      final asyncError = AsyncError<int>(error, StackTrace.current);
      addTearDown(container.dispose);

      observer.didUpdateProvider(provider, null, asyncError, container);
      observer.providerDidFail(
        provider,
        error,
        asyncError.stackTrace,
        container,
      );
      expect(captured, [error]);

      observer.didUpdateProvider(
        provider,
        asyncError,
        const AsyncData(1),
        container,
      );
      observer.didUpdateProvider(
        provider,
        const AsyncData(1),
        asyncError,
        container,
      );
      expect(captured, [error, error]);
    },
  );
}

class WebStreamPreflightFailure implements Exception {
  const WebStreamPreflightFailure(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'Web stream preflight failed ($reasonCode).';
}

class _CrashClient implements AnonymousCrashReportClient {
  _CrashClient({this.fail = false});

  final bool fail;
  final reports = <AnonymousCrashReport>[];

  @override
  Future<void> send(AnonymousCrashReport report) async {
    reports.add(report);
    if (fail) throw StateError('broker unavailable');
  }
}

class _CrashPlatform implements AnonymousCrashPlatform {
  bool enabled = false;
  int clearCalls = 0;
  final setEnabledCalls = <bool>[];
  final stored = <Map<String, Object?>>[];
  final acknowledged = <String>[];
  Map<String, Object?>? pendingReport;

  @override
  Future<void> acknowledge(String reportId) async {
    acknowledged.add(reportId);
    if (pendingReport?['report_id'] == reportId) pendingReport = null;
  }

  @override
  Future<AppVersionInfo> appVersion() async =>
      const AppVersionInfo(name: '1.2.3', code: 123001);

  @override
  Future<void> clear() async {
    clearCalls += 1;
    pendingReport = null;
  }

  @override
  Future<TvDeviceProfile> deviceProfile() async => const TvDeviceProfile(
    manufacturer: 'Not sent',
    model: 'Not sent',
    sdk: 36,
    abis: ['arm64-v8a'],
    displayModes: [],
    hdrTypes: [],
    codecs: [],
    audioOutputs: [],
  );

  @override
  Future<bool> isTelevision() async => true;

  @override
  Future<Map<String, Object?>?> pending() async => pendingReport;

  @override
  Future<void> setEnabled(bool value) async {
    setEnabledCalls.add(value);
    enabled = value;
  }

  @override
  Future<bool> store(Map<String, Object?> report) async {
    if (!enabled) return false;
    stored.add(report);
    pendingReport = Map<String, Object?>.from(report);
    return true;
  }
}
