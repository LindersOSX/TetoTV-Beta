import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/settings/data/local_settings_transfer.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const data = <String, dynamic>{
  'version': 1,
  'createdAt': 1720000000000,
  'settings': {'anilist_access_token': 'sensitive-test-token'},
  'series': [],
  'mangaPreferences': [],
  'sources': [],
  'repositories': [],
  'addons': [],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Exercise the actual loopback socket transport, not flutter_test's fake
  // HTTP 400 client. No public endpoint is contacted by these tests.
  HttpOverrides.global = null;
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({
      'anilist_access_token': 'unchanged',
    }),
  );

  Future<LocalSettingsTransferReceiver> receiver({
    Duration lifetime = const Duration(minutes: 5),
  }) => LocalSettingsTransferReceiver.start(
    address: InternetAddress.loopbackIPv4,
    allowLoopback: true,
    lifetime: lifetime,
  );

  Future<String> export(SecretKey key, String session) =>
      SettingsBackupCodec.encryptTransfer(data, key, session);

  test(
    'pairing only permits literal RFC1918 IPv4, with loopback restricted to tests',
    () {
      for (final host in [
        '10.0.0.1',
        '172.16.0.2',
        '172.31.255.1',
        '192.168.1.2',
      ]) {
        expect(isLocalTransferAddress(InternetAddress(host)), isTrue);
      }
      for (final host in [
        '127.0.0.1',
        '0.0.0.0',
        '8.8.8.8',
        '169.254.1.2',
        '172.32.0.1',
        '192.169.1.2',
        '::1',
        'fc00::1',
      ]) {
        expect(isLocalTransferAddress(InternetAddress(host)), isFalse);
      }
    },
  );
  test(
    'pairing parser rejects public hosts, DNS, userinfo, extra fields and short keys',
    () {
      final session = base64UrlEncode(List.filled(16, 1)).replaceAll('=', '');
      final key = base64UrlEncode(List.filled(32, 2)).replaceAll('=', '');
      final good = 'tetotv-transfer://192.168.1.2:12345/receive/$session#$key';
      expect(
        LocalSettingsTransferLink.parse(good).toString(),
        isNot(contains(key)),
      );
      for (final bad in [
        good.replaceFirst('192.168.1.2', '8.8.8.8'),
        good.replaceFirst('192.168.1.2', 'example.com'),
        good.replaceFirst('192.168.1.2', '127.0.0.1'),
        good.replaceFirst('192.168.1.2', 'user@192.168.1.2'),
        good.replaceFirst('12345', '80'),
        good.replaceFirst('#', '?unexpected=1#'),
        good.replaceFirst('transfer://', 'transfer:/'),
        good.replaceFirst(key, 'abcd'),
        good.replaceFirst('/$session', '/$session/extra'),
        'x' * 513,
      ]) {
        expect(
          () => LocalSettingsTransferLink.parse(bad),
          throwsA(isA<SettingsBackupException>()),
          reason: 'must reject invalid pairing',
        );
      }
    },
  );
  test(
    'transfer codec authenticates key, session, complete schema and ciphertext',
    () async {
      final key = SecretKey(List.filled(32, 7));
      final encrypted = await export(key, 'test-session');
      expect(encrypted, isNot(contains('sensitive-test-token')));
      expect(encrypted, isNot(contains('anilist_access_token')));
      expect(
        (await SettingsBackupCodec.decryptTransfer(
          encrypted,
          key,
          'test-session',
        )).settingsCount,
        1,
      );
      await expectLater(
        SettingsBackupCodec.decryptTransfer(
          encrypted,
          SecretKey(List.filled(32, 8)),
          'test-session',
        ),
        throwsA(isA<SettingsBackupException>()),
      );
      await expectLater(
        SettingsBackupCodec.decryptTransfer(encrypted, key, 'wrong-session'),
        throwsA(isA<SettingsBackupException>()),
      );
      for (final edit in [
        {'nonce': 'AA=='},
        {'mac': 'AA=='},
        {'version': 2},
        {'extra': true},
        {'ciphertext': 'AA=='},
      ]) {
        await expectLater(
          SettingsBackupCodec.decryptTransfer(
            jsonEncode({...jsonDecode(encrypted) as Map, ...edit}),
            key,
            'test-session',
          ),
          throwsA(isA<SettingsBackupException>()),
        );
      }
      await expectLater(
        SettingsBackupCodec.decryptTransfer(
          'x' * (SettingsBackupCodec.maximumEnvelopeBytes + 1),
          key,
          'test-session',
        ),
        throwsA(isA<SettingsBackupException>()),
      );
      await expectLater(
        SettingsBackupCodec.encryptTransfer(
          {
            ...data,
            'settings': {'not-portable': 'bad'},
          },
          key,
          'test-session',
        ),
        throwsA(isA<SettingsBackupException>()),
      );
    },
  );
  test(
    'real LAN transport round-trip is password-free, one-shot and review-only',
    () async {
      final target = await receiver();
      final received = target.received;
      final link = LocalSettingsTransferLink.parse(
        await target.link.encode(),
        allowLoopback: true,
      );
      await sendLocalSettingsTransfer(link: link, export: export);
      final preview = await received;
      expect(preview.settingsCount, 1);
      expect(
        await const FlutterSecureStorage().read(key: 'anilist_access_token'),
        'unchanged',
      );
      expect(
        await const FlutterSecureStorage().read(
          key: SettingsBackupService.pendingKey,
        ),
        isNull,
      );
      await expectLater(
        sendLocalSettingsTransfer(link: link, export: export),
        throwsA(isA<SettingsBackupException>()),
      );
      await target.close();
    },
  );
  test(
    'expiry closes the listening socket and invalidates the capability',
    () async {
      final target = await receiver(
        lifetime: const Duration(milliseconds: 100),
      );
      final ended = expectLater(
        target.received,
        throwsA(isA<SettingsBackupException>()),
      );
      await ended;
      await expectLater(
        sendLocalSettingsTransfer(link: target.link, export: export),
        throwsA(isA<SettingsBackupException>()),
      );
      await target.close();
    },
  );
  test(
    'TV can offer an encrypted transfer for phone/tablet/desktop to receive',
    () async {
      var approved = 0;
      final source = await LocalSettingsTransferReceiver.start(
        address: InternetAddress.loopbackIPv4,
        allowLoopback: true,
        export: export,
        approveSend: (_) async {
          approved++;
          return true;
        },
      );
      final sent = source.completed;
      final link = LocalSettingsTransferLink.parse(
        await source.link.encode(),
        allowLoopback: true,
      );
      expect(link.offersSettings, isTrue);
      final preview = await receiveLocalSettingsTransfer(link: link);
      expect(preview.settingsCount, 1);
      expect(await sent, isNull);
      expect(approved, 1);
      expect(
        await const FlutterSecureStorage().read(key: 'anilist_access_token'),
        'unchanged',
      );
      await source.close();
    },
  );
  test(
    'an offer never reads accounts if the sending device rejects approval',
    () async {
      var captures = 0;
      final source = await LocalSettingsTransferReceiver.start(
        address: InternetAddress.loopbackIPv4,
        allowLoopback: true,
        export: (key, session) async {
          captures++;
          return export(key, session);
        },
        approveSend: (_) async => false,
      );
      unawaited(
        source.completed.then((_) => fail('must not send'), onError: (_) {}),
      );
      await expectLater(
        receiveLocalSettingsTransfer(link: source.link),
        throwsA(isA<SettingsBackupException>()),
      );
      expect(captures, 0);
      await source.close();
    },
  );
  test(
    'expiry during sender approval does not send or capture credentials',
    () async {
      var captures = 0;
      final entered = Completer<void>();
      final approval = Completer<bool>();
      final source = await LocalSettingsTransferReceiver.start(
        address: InternetAddress.loopbackIPv4,
        allowLoopback: true,
        lifetime: const Duration(milliseconds: 100),
        export: (key, session) async {
          captures++;
          return export(key, session);
        },
        approveSend: (_) {
          entered.complete();
          return approval.future;
        },
      );
      final expired = expectLater(
        source.completed,
        throwsA(isA<SettingsBackupException>()),
      );
      final receiving = expectLater(
        receiveLocalSettingsTransfer(link: source.link),
        throwsA(isA<SettingsBackupException>()),
      );
      await entered.future;
      await expired;
      approval.complete(true);
      await receiving;
      expect(captures, 0);
      await source.close();
    },
  );
  test(
    'parallel requests cannot release an already claimed transfer slot',
    () async {
      final entered = Completer<void>();
      final approval = Completer<bool>();
      var captures = 0;
      var requests = 0;
      final source = await LocalSettingsTransferReceiver.start(
        address: InternetAddress.loopbackIPv4,
        allowLoopback: true,
        export: (key, session) async {
          captures++;
          return export(key, session);
        },
        approveSend: (_) {
          requests++;
          entered.complete();
          return approval.future;
        },
      );
      final sent = source.completed;
      final first = receiveLocalSettingsTransfer(link: source.link);
      await entered.future;
      for (var i = 0; i < 2; i++) {
        await expectLater(
          receiveLocalSettingsTransfer(link: source.link),
          throwsA(isA<SettingsBackupException>()),
        );
      }
      expect(requests, 1);
      expect(captures, 0);
      approval.complete(true);
      expect((await first).settingsCount, 1);
      await sent;
      expect(captures, 1);
      await source.close();
    },
  );
  test('cancellation closes the listening socket and is idempotent', () async {
    final target = await receiver();
    final ended = expectLater(
      target.received,
      throwsA(isA<SettingsBackupException>()),
    );
    await target.close();
    await target.close();
    await ended;
    await expectLater(
      sendLocalSettingsTransfer(link: target.link, export: export),
      throwsA(isA<SettingsBackupException>()),
    );
  });
  test(
    'malformed, browser-origin, wrong-path and unauthenticated requests cannot offer an import',
    () async {
      final target = await receiver();
      var delivered = false;
      unawaited(target.received.then((_) => delivered = true, onError: (_) {}));
      addTearDown(target.close);
      for (final mode in ['browser', 'path', 'get', 'tamper', 'large']) {
        final client = HttpClient();
        try {
          final request = await client.openUrl(
            mode == 'get' ? 'GET' : 'POST',
            Uri(
              scheme: 'http',
              host: '127.0.0.1',
              port: target.link.port,
              path: mode == 'path'
                  ? '/wrong'
                  : '/transfer/${target.link.session}',
            ),
          );
          request.headers.contentType = ContentType.json;
          if (mode == 'browser') {
            request.headers.set('origin', 'https://example.com');
          }
          if (mode != 'get') {
            request.write(
              mode == 'large'
                  ? 'x' * (SettingsBackupCodec.maximumEnvelopeBytes + 1)
                  : '{}',
            );
          }
          final response = await request.close();
          expect(response.statusCode, isNot(200));
          await response.drain<void>();
        } on HttpException {
          // Closing an oversized/invalid HTTP exchange is also a rejection.
        } on SocketException {
          // No account data was accepted if the connection was refused.
        } finally {
          client.close(force: true);
        }
        expect(delivered, isFalse);
      }
      await sendLocalSettingsTransfer(link: target.link, export: export);
      expect((await target.received).settingsCount, 1);
    },
  );
  test(
    'sender never follows redirects or accepts an unauthenticated success',
    () async {
      for (final redirect in [false, true]) {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        var count = 0;
        server.listen((request) async {
          count++;
          await request.drain<void>();
          if (redirect) {
            request.response.statusCode = 302;
            request.response.headers.set(
              'location',
              'http://127.0.0.1:${server.port}/other',
            );
          } else {
            request.response.write('{}');
          }
          await request.response.close();
        });
        final session = base64UrlEncode(List.filled(16, 1)).replaceAll('=', '');
        final key = base64UrlEncode(List.filled(32, 2)).replaceAll('=', '');
        final link = LocalSettingsTransferLink.parse(
          'tetotv-transfer://127.0.0.1:${server.port}/receive/$session#$key',
          allowLoopback: true,
        );
        await expectLater(
          sendLocalSettingsTransfer(link: link, export: export),
          throwsA(isA<SettingsBackupException>()),
        );
        expect(count, 1);
        await server.close(force: true);
      }
    },
  );
  test(
    'sender cancellation while capturing never sends credentials afterwards',
    () async {
      final target = await receiver();
      unawaited(
        target.received.then((_) => fail('must not receive'), onError: (_) {}),
      );
      final captured = Completer<String>();
      final cancellation = LocalSettingsTransferCancellation();
      final sending = sendLocalSettingsTransfer(
        link: target.link,
        export: (_, _) => captured.future,
        cancellation: cancellation,
      );
      cancellation.cancel();
      captured.complete(await export(target.link.key, target.link.session));
      await expectLater(sending, throwsA(isA<SettingsBackupException>()));
      await target.close();
    },
  );
  test('pairing capabilities never enter the portable key registry', () {
    expect(isPortableSettingsKey('settings_transfer_pairing_v1'), isFalse);
    expect(isPortableSettingsKey('settings_transfer_pending_v1'), isFalse);
  });
}
