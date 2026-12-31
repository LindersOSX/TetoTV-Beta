import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/settings/data/local_settings_transfer.dart';
import 'package:anime_tv/features/settings/data/nearby_pin_pairing.dart';
import 'package:anime_tv/features/settings/data/nearby_transfer_discovery.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _session = 'abcdefghijklmnopqrstuv';
const _peer = '192.168.1.4';
const _payload = <String, dynamic>{
  'version': 1,
  'createdAt': 1720000000000,
  'settings': {'anilist_access_token': 'fixture-private-token'},
  'series': [],
  'mangaPreferences': [],
  'sources': [],
  'repositories': [],
  'addons': [],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test(
    'six-digit code authenticates matching independent 256-bit keys',
    () async {
      final host = await NearbyPinPairingHost.create(_session);
      expect(host.pin, matches(r'^\d{6}$'));
      final challenge = await host.challenge(_peer);
      expect(challenge.keys.toSet(), {'version', 'attempt', 'salt', 'B'});
      expect(jsonEncode(challenge), isNot(contains('"${host.pin}"')));
      final client = await NearbyPinPairingClient.create(
        _session,
        host.pin,
        challenge,
      );
      expect(client.request.keys.toSet(), {'version', 'attempt', 'A', 'M1'});
      final proof = await host.verify(
        Map<String, dynamic>.from(client.request),
        _peer,
      );
      final key = await client.authenticate({
        'version': 2,
        'M2': proof.serverProof,
      });
      expect(await key.extractBytes(), proof.keyBytes);
      expect(proof.keyBytes.length, 32);
      expect(proof.keyBytes, isNot(utf8.encode(host.pin)));
      expect(host.authenticated, isTrue);
      expect(host.toString(), isNot(contains(host.pin)));
      expect(client.toString(), isNot(contains(host.pin)));
      expect(proof.toString(), isNot(contains(proof.serverProof)));
      await expectLater(
        host.challenge(_peer),
        throwsA(isA<SettingsBackupException>()),
      );
    },
  );

  test(
    'incorrect PIN never authenticates, and three guesses lock the receiver',
    () async {
      final host = await NearbyPinPairingHost.create(_session);
      final wrong = ((int.parse(host.pin) + 1) % 1000000).toString().padLeft(
        6,
        '0',
      );
      for (var i = 0; i < 3; i++) {
        final challenge = await host.challenge(_peer);
        final client = await NearbyPinPairingClient.create(
          _session,
          wrong,
          challenge,
        );
        await expectLater(
          host.verify(Map<String, dynamic>.from(client.request), _peer),
          throwsA(isA<SettingsBackupException>()),
        );
        expect(host.authenticated, isFalse);
      }
      expect(host.locked, isTrue);
      await expectLater(
        host.challenge(_peer),
        throwsA(isA<SettingsBackupException>()),
      );
    },
  );

  test('server proof tampering is rejected by the client', () async {
    final host = await NearbyPinPairingHost.create(_session);
    final client = await NearbyPinPairingClient.create(
      _session,
      host.pin,
      await host.challenge(_peer),
    );
    final proof = await host.verify(
      Map<String, dynamic>.from(client.request),
      _peer,
    );
    final modified =
        '${proof.serverProof[0] == '0' ? '1' : '0'}${proof.serverProof.substring(1)}';
    await expectLater(
      client.authenticate({'version': 2, 'M2': modified}),
      throwsFormatException,
    );
  });

  test(
    'invalid public values, extra fields, short codes and stale proof are rejected',
    () async {
      final host = await NearbyPinPairingHost.create(_session);
      final challenge = await host.challenge(_peer);
      for (final edit in [
        {'B': '0' * 768},
        {'B': 'f' * 768},
        {'B': 'f' * 10000},
        {'salt': 'AA=='},
        {'version': 1},
        {'pin': host.pin},
      ]) {
        await expectLater(
          NearbyPinPairingClient.create(_session, host.pin, {
            ...challenge,
            ...edit,
          }),
          throwsFormatException,
        );
      }
      await expectLater(
        NearbyPinPairingClient.create(_session, '123', challenge),
        throwsA(isA<SettingsBackupException>()),
      );
      final client = await NearbyPinPairingClient.create(
        _session,
        host.pin,
        challenge,
      );
      await expectLater(
        host.verify({...client.request, 'A': '0' * 768}, _peer),
        throwsA(isA<SettingsBackupException>()),
      );
      final next = await host.challenge(_peer);
      expect(next['attempt'], isNot(challenge['attempt']));
      await expectLater(
        host.verify(Map<String, dynamic>.from(client.request), _peer),
        throwsA(isA<SettingsBackupException>()),
      );
    },
  );

  Future<LocalSettingsTransferReceiver> receiver() =>
      LocalSettingsTransferReceiver.start(
        address: InternetAddress.loopbackIPv4,
        nearby: true,
        allowLoopback: true,
      );
  NearbyTransferDevice device(LocalSettingsTransferReceiver receiver) =>
      NearbyTransferDevice(
        name: 'TetoTV TV',
        address: InternetAddress.loopbackIPv4,
        port: receiver.link.port,
        session: receiver.link.session,
      );

  test(
    'real camera-free transfer authenticates before capturing credentials',
    () async {
      final target = await receiver();
      final received = target.received;
      var captures = 0;
      await sendNearbySettingsTransfer(
        device: device(target),
        code: target.nearbyCode!,
        allowLoopback: true,
        export: (key, session) async {
          captures++;
          return SettingsBackupCodec.encryptTransfer(_payload, key, session);
        },
      );
      expect(captures, 1);
      expect((await received).settingsCount, 1);
      await target.close();
    },
  );

  test('wrong code cannot read/export saved accounts', () async {
    final target = await receiver();
    unawaited(
      target.received.then((_) => fail('must not import'), onError: (_) {}),
    );
    var captures = 0;
    final wrong = ((int.parse(target.nearbyCode!) + 1) % 1000000)
        .toString()
        .padLeft(6, '0');
    await expectLater(
      sendNearbySettingsTransfer(
        device: device(target),
        code: wrong,
        allowLoopback: true,
        export: (_, _) async {
          captures++;
          throw StateError('must not export');
        },
      ),
      throwsA(isA<SettingsBackupException>()),
    );
    expect(captures, 0);
    await target.close();
  });

  test('PIN mode refuses the old QR key without an SRP handshake', () async {
    final target = await receiver();
    unawaited(
      target.received.then((_) => fail('must not import'), onError: (_) {}),
    );
    await expectLater(
      sendLocalSettingsTransfer(
        link: target.link,
        export: (key, session) =>
            SettingsBackupCodec.encryptTransfer(_payload, key, session),
      ),
      throwsA(isA<SettingsBackupException>()),
    );
    await target.close();
  });

  test(
    'cancellation during SRP verification never captures credentials',
    () async {
      final target = await receiver();
      unawaited(
        target.received.then((_) => fail('must not import'), onError: (_) {}),
      );
      final cancellation = LocalSettingsTransferCancellation()..cancel();
      var captures = 0;
      await expectLater(
        sendNearbySettingsTransfer(
          device: device(target),
          code: target.nearbyCode!,
          allowLoopback: true,
          cancellation: cancellation,
          export: (_, _) async {
            captures++;
            throw StateError('must not export');
          },
        ),
        throwsA(isA<SettingsBackupException>()),
      );
      expect(captures, 0);
      await target.close();
    },
  );

  test(
    'untrusted discovery rejects public hosts, broken versions and unsafe labels',
    () {
      final good = <String, dynamic>{
        'version': 2,
        'host': '192.168.1.2',
        'port': 34567,
        'session': _session,
        'name': 'TetoTV TV abcd',
      };
      expect(NearbyTransferDevice.parse(good), isNotNull);
      for (final edit in [
        {'host': '8.8.8.8'},
        {'host': '127.0.0.1'},
        {'host': 'example.com'},
        {'port': 80},
        {'version': 1},
        {'session': 'short'},
        {'name': 'bad\nname'},
        {'name': 'bad\u202ename'},
        {'name': 'x' * 65},
      ]) {
        expect(NearbyTransferDevice.parse({...good, ...edit}), isNull);
      }
    },
  );
}
