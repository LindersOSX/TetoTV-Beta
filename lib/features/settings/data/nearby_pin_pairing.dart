import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show Hkdf, Hmac, SecretKey;
import 'package:pointycastle/api.dart' show KeyParameter;
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/random/fortuna_random.dart';
import 'package:pointycastle/srp/srp6_client.dart';
import 'package:pointycastle/srp/srp6_server.dart';
import 'package:pointycastle/srp/srp6_standard_groups.dart';
import 'package:pointycastle/srp/srp6_verifier_generator.dart';

import 'settings_backup_service.dart';

/// Standard SRP-6a mutual authentication with a fixed 3072-bit group and SHA256.
/// The six-digit PIN is never a broadcast, HTTP field, persisted value or AES
/// key. A fresh ephemeral SRP session derives a 256-bit application key instead.
/// Every receiver allows at most three guesses, within its five-minute lifetime.
class NearbyPinPairingHost {
  NearbyPinPairingHost._(this.session, this.pin, this._salt, this._verifier);
  final String session;
  final String pin;
  final Uint8List _salt;
  final BigInt _verifier;
  SRP6Server? _server;
  String? _attempt;
  String? _peer;
  Stopwatch? _pendingAge;
  int _attempts = 0;
  bool authenticated = false;
  bool get locked => _attempts >= 3 && !authenticated;
  String? get authenticatedPeer => authenticated ? _peer : null;
  String? get pendingPeer => _server != null ? _peer : null;

  static Future<NearbyPinPairingHost> create(String session) async {
    final pin = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    final salt = _random(16);
    final verifier = await Isolate.run(
      () => SRP6VerifierGenerator(
        group: SRP6StandardGroups.rfc5054_3072,
        digest: SHA256Digest(),
      ).generateVerifier(salt, _identity(session), _bytes(pin)),
    );
    return NearbyPinPairingHost._(session, pin, salt, verifier);
  }

  Future<Map<String, Object>> challenge(String peer) async {
    if (authenticated ||
        locked ||
        (_server != null &&
            _pendingAge!.elapsed < const Duration(seconds: 20))) {
      throw const SettingsBackupException(
        'Pairing is busy or expired. Choose Receive again if needed.',
      );
    }
    _attempts++;
    final verifier = _verifier;
    final server = await Isolate.run(() {
      final server = SRP6Server(
        group: SRP6StandardGroups.rfc5054_3072,
        v: verifier,
        digest: SHA256Digest(),
        random: _secureRandom(),
      );
      server.generateServerCredentials();
      return server;
    });
    _server = server;
    _peer = peer;
    _pendingAge = Stopwatch()..start();
    _attempt = base64UrlEncode(_random(16)).replaceAll('=', '');
    return {
      'version': 2,
      'attempt': _attempt!,
      'salt': base64Encode(_salt),
      'B': _public(server.B!),
    };
  }

  Future<NearbyPinProof> verify(
    Map<String, dynamic> request,
    String peer,
  ) async {
    final server = _server;
    try {
      _keys(request, {'version', 'attempt', 'A', 'M1'});
      if (authenticated ||
          server == null ||
          request['version'] != 2 ||
          request['attempt'] != _attempt ||
          peer != _peer ||
          _pendingAge!.elapsed >= const Duration(seconds: 20)) {
        throw const FormatException();
      }
      final a = _readPublic(request['A']);
      final proof = _readProof(request['M1']);
      final session = this.session;
      final salt = _salt;
      final result = await Isolate.run(() async {
        server.calculateSecret(a);
        if (!server.verifyClientEvidenceMessage(proof)) {
          throw const FormatException();
        }
        final m2 = server.calculateServerEvidenceMessage()!;
        final key = await _derive(server.calculateSessionKey()!, session, salt);
        return NearbyPinProof(_proof(m2), key);
      });
      authenticated = true;
      _server = null;
      return result;
    } catch (_) {
      _server = null;
      _attempt = null;
      throw SettingsBackupException(
        locked
            ? 'Too many incorrect codes. Choose Receive again for a new code.'
            : 'That code did not match. Check the six digits on the receiving device.',
      );
    }
  }

  @override
  String toString() => 'NearbyPinPairingHost(<private>)';
}

class NearbyPinProof {
  NearbyPinProof(this.serverProof, this.keyBytes);
  final String serverProof;
  final Uint8List keyBytes;
  @override
  String toString() => 'NearbyPinProof(<private>)';
}

class NearbyPinPairingClient {
  NearbyPinPairingClient._(
    this._client,
    this._salt,
    this.session,
    this.request,
  );
  final SRP6Client _client;
  final Uint8List _salt;
  final String session;
  final Map<String, Object> request;

  static Future<NearbyPinPairingClient> create(
    String session,
    String pin,
    Map<String, dynamic> challenge,
  ) async {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw const SettingsBackupException(
        'Enter the six-digit code shown on the receiving device.',
      );
    }
    _keys(challenge, {'version', 'attempt', 'salt', 'B'});
    if (challenge['version'] != 2 ||
        challenge['attempt'] is! String ||
        !RegExp(
          r'^[A-Za-z0-9_-]{22}$',
        ).hasMatch(challenge['attempt'] as String)) {
      throw const FormatException();
    }
    final salt = base64Decode(challenge['salt'] as String);
    if (salt.length != 16) throw const FormatException();
    final b = _readPublic(challenge['B']);
    final attempt = challenge['attempt'] as String;
    return Isolate.run(() {
      final client = SRP6Client(
        group: SRP6StandardGroups.rfc5054_3072,
        digest: SHA256Digest(),
        random: _secureRandom(),
      );
      final a = client.generateClientCredentials(
        salt,
        _identity(session),
        _bytes(pin),
      )!;
      client.calculateSecret(b);
      return NearbyPinPairingClient._(client, salt, session, {
        'version': 2,
        'attempt': attempt,
        'A': _public(a),
        'M1': _proof(client.calculateClientEvidenceMessage()!),
      });
    });
  }

  Future<SecretKey> authenticate(Map<String, dynamic> response) async {
    _keys(response, {'version', 'M2'});
    if (response['version'] != 2) throw const FormatException();
    final proof = _readProof(response['M2']);
    final client = _client;
    final salt = _salt;
    final session = this.session;
    final key = await Isolate.run(() async {
      if (!client.verifyServerEvidenceMessage(proof)) {
        throw const FormatException();
      }
      return _derive(client.calculateSessionKey()!, session, salt);
    });
    return SecretKey(key);
  }

  @override
  String toString() => 'NearbyPinPairingClient(<private>)';
}

Future<Uint8List> _derive(BigInt key, String session, Uint8List salt) async =>
    Uint8List.fromList(
      await (await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
        secretKey: SecretKey(_hexBytes(_proof(key))),
        nonce: salt,
        info: utf8.encode('TetoTV|nearby-settings|2|$session'),
      )).extractBytes(),
    );

FortunaRandom _secureRandom() =>
    FortunaRandom()..seed(KeyParameter(_random(32)));
Uint8List _random(int count) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
}

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));
Uint8List _identity(String session) =>
    _bytes('TetoTV|nearby-settings|2|$session');
String _public(BigInt value) => value.toRadixString(16).padLeft(768, '0');
String _proof(BigInt value) => value.toRadixString(16).padLeft(64, '0');
BigInt _readPublic(Object? value) {
  if (value is! String || !RegExp(r'^[0-9a-f]{768}$').hasMatch(value)) {
    throw const FormatException();
  }
  final number = BigInt.parse(value, radix: 16);
  if (number <= BigInt.one || number >= SRP6StandardGroups.rfc5054_3072.N) {
    throw const FormatException();
  }
  return number;
}

BigInt _readProof(Object? value) {
  if (value is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(value)) {
    throw const FormatException();
  }
  return BigInt.parse(value, radix: 16);
}

Uint8List _hexBytes(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);
void _keys(Map<String, dynamic> value, Set<String> keys) {
  if (value.length != keys.length ||
      value.keys.any((key) => !keys.contains(key))) {
    throw const FormatException();
  }
}
