import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'settings_backup_service.dart';
import 'nearby_pin_pairing.dart';
import 'nearby_transfer_discovery.dart';

/// Internal foreground-only, one-shot LAN endpoint. The legacy encoded format
/// carries an out-of-band capability/key; the camera-free UI never exposes it.
/// Nearby transfer instead supplies an SRP-authenticated session key after
/// discovery. No cloud relay, web page, disk cache or diagnostic logging.
class LocalSettingsTransferLink {
  LocalSettingsTransferLink._(
    this.address,
    this.port,
    this.session,
    this.key,
    this.offersSettings,
  );

  final InternetAddress address;
  final int port;
  final String session;
  final SecretKey key;
  final bool offersSettings;

  /// Only called after SRP mutual authentication. This does not encode a key in
  /// discovery metadata or expose the legacy QR/link in the camera-free UI.
  static LocalSettingsTransferLink authenticated({
    required InternetAddress address,
    required int port,
    required String session,
    required SecretKey key,
  }) => LocalSettingsTransferLink._(address, port, session, key, false);

  static LocalSettingsTransferLink parse(
    String text, {
    bool allowLoopback = false,
  }) {
    try {
      if (text.length > 512) throw const FormatException();
      final uri = Uri.parse(text.trim());
      final address = InternetAddress.tryParse(uri.host);
      if (uri.scheme != 'tetotv-transfer' ||
          address == null ||
          !isLocalTransferAddress(address, allowLoopback: allowLoopback) ||
          !uri.hasPort ||
          uri.port < 1024 ||
          uri.port > 65535 ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.pathSegments.length != 2 ||
          !const {'send', 'receive'}.contains(uri.pathSegments.first)) {
        throw const FormatException();
      }
      final session = uri.pathSegments.last;
      if (!RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(session) ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(uri.fragment) ||
          base64Url.decode(base64Url.normalize(session)).length != 16) {
        throw const FormatException();
      }
      final key = base64Url.decode(base64Url.normalize(uri.fragment));
      if (key.length != 32) throw const FormatException();
      return LocalSettingsTransferLink._(
        address,
        uri.port,
        session,
        SecretKey(key),
        uri.pathSegments.first == 'send',
      );
    } catch (_) {
      throw const SettingsBackupException(
        'Use the pairing link shown on your receiving device. Only private same-Wi-Fi addresses are supported.',
      );
    }
  }

  Uri get _endpoint => Uri(
    scheme: 'http',
    host: address.address,
    port: port,
    path: '/transfer/$session',
  );

  Future<String> encode() async => Uri(
    scheme: 'tetotv-transfer',
    host: address.address,
    port: port,
    path: '/${offersSettings ? 'send' : 'receive'}/$session',
    fragment: _base64(await key.extractBytes()),
  ).toString();

  @override
  String toString() => 'LocalSettingsTransferLink(<private>)';
}

bool isLocalTransferAddress(
  InternetAddress address, {
  bool allowLoopback = false,
}) {
  if (address.type != InternetAddressType.IPv4) return false;
  final bytes = address.rawAddress;
  return (allowLoopback && address.isLoopback) ||
      bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] == 192 && bytes[1] == 168);
}

Future<List<InternetAddress>> localSettingsTransferAddresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  // Prefer physical Wi-Fi/Ethernet to a VPN interface, without publishing a
  // device name or sending packets to discover neighbours.
  interfaces.sort(
    (a, b) => _interfaceRank(a.name).compareTo(_interfaceRank(b.name)),
  );
  return [
    for (final interface in interfaces)
      ...interface.addresses.where(isLocalTransferAddress),
  ];
}

int _interfaceRank(String name) =>
    RegExp(r'^(wlan|wifi|eth|en)', caseSensitive: false).hasMatch(name) ? 0 : 1;

class LocalSettingsTransferReceiver {
  LocalSettingsTransferReceiver._(
    this.link,
    this.lifetime,
    this._allowLoopback,
    this._export,
    this._approveSend,
    this._pairing,
    this._servers,
  ) {
    _timer = Timer(lifetime, () => close());
    for (final server in _servers) {
      server.listen(_handle, onError: (_) => close(), onDone: () => close());
    }
    _transferKey = link.key;
  }

  final LocalSettingsTransferLink link;
  final Duration lifetime;
  final bool _allowLoopback;
  final Future<String> Function(SecretKey key, String session)? _export;
  final Future<bool> Function(InternetAddress peer)? _approveSend;
  final NearbyPinPairingHost? _pairing;
  final List<HttpServer> _servers;
  late SecretKey _transferKey;
  String? get nearbyCode => _pairing?.pin;
  final _received = Completer<SettingsBackupPreview?>();
  late final Timer _timer;
  bool _closed = false;
  bool _processing = false;
  int _attempts = 0;
  Future<SettingsBackupPreview?> get completed => _received.future;
  Future<SettingsBackupPreview> get received =>
      _received.future.then((value) => value!);

  static Future<LocalSettingsTransferReceiver> start({
    required InternetAddress address,
    Duration lifetime = const Duration(minutes: 5),
    bool allowLoopback = false,
    Future<String> Function(SecretKey key, String session)? export,
    Future<bool> Function(InternetAddress peer)? approveSend,
    bool nearby = false,
    List<InternetAddress> additionalAddresses = const [],
  }) async {
    if (!isLocalTransferAddress(address, allowLoopback: allowLoopback) ||
        lifetime <= Duration.zero ||
        lifetime > const Duration(minutes: 5) ||
        (nearby && export != null) ||
        additionalAddresses.any(
          (a) => !isLocalTransferAddress(a, allowLoopback: allowLoopback),
        )) {
      throw const SettingsBackupException(
        'Connect both devices to the same private Wi-Fi or wired network.',
      );
    }
    final server = await HttpServer.bind(address, 0, shared: false);
    server.idleTimeout = const Duration(seconds: 15);
    final servers = <HttpServer>[server];
    try {
      for (final other in additionalAddresses.where(
        (a) => a.address != address.address,
      )) {
        final extra = await HttpServer.bind(other, server.port, shared: false);
        extra.idleTimeout = const Duration(seconds: 15);
        servers.add(extra);
      }
      final link = LocalSettingsTransferLink._(
        address,
        server.port,
        _base64(_random(16)),
        SecretKey(_random(32)),
        export != null,
      );
      final pairing = nearby
          ? await NearbyPinPairingHost.create(link.session)
          : null;
      return LocalSettingsTransferReceiver._(
        link,
        lifetime,
        allowLoopback,
        export,
        approveSend,
        pairing,
        servers,
      );
    } catch (_) {
      for (final server in servers) {
        await server.close(force: true);
      }
      rethrow;
    }
  }

  Future<void> _handle(HttpRequest request) async {
    var claimed = false;
    try {
      final peer = request.connectionInfo?.remoteAddress;
      request.response.persistentConnection = false;
      request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.response.headers.set('X-Content-Type-Options', 'nosniff');
      final pairPath = '/pair/${link.session}/';
      final isPairing =
          _pairing != null &&
          const [
            'hello',
            'proof',
          ].any((part) => request.uri.path == '$pairPath$part');
      if (_closed ||
          _processing ||
          _received.isCompleted ||
          peer == null ||
          !isLocalTransferAddress(peer, allowLoopback: _allowLoopback) ||
          request.method != 'POST' ||
          (!isPairing && request.uri.path != '/transfer/${link.session}') ||
          request.uri.hasQuery ||
          request.headers.value('origin') != null ||
          request.headers.contentType?.mimeType != 'application/json' ||
          ++_attempts > 20) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        if (_attempts > 20) await close();
        return;
      }
      _processing = true;
      claimed = true;
      if (isPairing) {
        final text = await _readBounded(
          request,
          4096,
        ).timeout(const Duration(seconds: 10));
        final value = jsonDecode(text);
        if (value is! Map<String, dynamic>) throw const FormatException();
        Map<String, Object> response;
        if (request.uri.path == '${pairPath}hello') {
          if (value.length != 1 || value['version'] != 2) {
            throw const FormatException();
          }
          response = await _pairing.challenge(peer.address);
        } else {
          if (_pairing.pendingPeer != peer.address) {
            throw const FormatException();
          }
          final proof = await _pairing.verify(value, peer.address);
          _transferKey = SecretKey(proof.keyBytes);
          response = {'version': 2, 'M2': proof.serverProof};
        }
        if (_closed) throw const FormatException();
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(response));
        await request.response.close();
        return;
      }
      if (_pairing != null &&
          (!_pairing.authenticated ||
              _pairing.authenticatedPeer != peer.address)) {
        throw const FormatException();
      }
      final envelope = await _readBounded(
        request,
        SettingsBackupCodec.maximumEnvelopeBytes,
      ).timeout(const Duration(seconds: 90));
      SettingsBackupPreview? preview;
      String response;
      if (_export == null) {
        preview = await SettingsBackupCodec.decryptTransfer(
          envelope,
          _transferKey,
          link.session,
        );
        response = await _ack(envelope, link, key: _transferKey);
      } else {
        await _verifyPull(envelope, link);
        if (_closed) throw const FormatException();
        if (_approveSend == null || !await _approveSend(peer)) {
          throw const FormatException();
        }
        if (_closed) throw const FormatException();
        response = await _export(link.key, link.session);
        if (utf8.encode(response).length >
            SettingsBackupCodec.maximumEnvelopeBytes) {
          throw const FormatException();
        }
      }
      // A cancellation/expiry while authenticating must not resurrect a session.
      if (_closed) throw const FormatException();
      request.response.headers.contentType = ContentType.json;
      request.response.write(response);
      await request.response.close();
      if (_closed) throw const FormatException();
      _received.complete(preview);
      await close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
      } catch (_) {
        /* disconnected peer */
      }
      if (_pairing?.locked == true) await close();
    } finally {
      if (claimed) _processing = false;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer.cancel();
    if (!_received.isCompleted) {
      _received.completeError(
        SettingsBackupException(
          _pairing == null
              ? 'Pairing ended or expired. Start Receive again to create a new link.'
              : _pairing.locked
              ? 'Too many incorrect codes. Choose Receive again for a new code.'
              : 'This code expired. Choose Receive for a new code.',
        ),
      );
    }
    for (final server in _servers) {
      await server.close(force: true);
    }
  }

  @override
  String toString() => 'LocalSettingsTransferReceiver(<private>)';
}

class LocalSettingsTransferCancellation {
  bool _cancelled = false;
  void Function()? _abort;
  void cancel() {
    _cancelled = true;
    _abort?.call();
  }
}

abstract interface class NearbySettingsReceiver {
  String get code;
  String get session;
  int get port;
  Future<SettingsBackupPreview> get received;
  Future<void> close();
}

class _NearbySettingsReceiver implements NearbySettingsReceiver {
  _NearbySettingsReceiver(this._receiver);
  final LocalSettingsTransferReceiver _receiver;
  @override
  String get code => _receiver.nearbyCode!;
  @override
  String get session => _receiver.link.session;
  @override
  int get port => _receiver.link.port;
  @override
  Future<SettingsBackupPreview> get received => _receiver.received;
  @override
  Future<void> close() => _receiver.close();
}

Future<NearbySettingsReceiver> startNearbySettingsReceiver() async {
  final addresses = await localSettingsTransferAddresses();
  if (addresses.isEmpty) {
    throw const SettingsBackupException(
      'Connect both devices to the same private Wi-Fi or wired network.',
    );
  }
  return _NearbySettingsReceiver(
    await LocalSettingsTransferReceiver.start(
      address: addresses.first,
      additionalAddresses: addresses.skip(1).toList(),
      nearby: true,
    ),
  );
}

/// The account exporter is not called until both SRP proofs have authenticated.
Future<void> sendNearbySettingsTransfer({
  required NearbyTransferDevice device,
  required String code,
  required Future<String> Function(SecretKey key, String session) export,
  LocalSettingsTransferCancellation? cancellation,
  bool allowLoopback = false,
}) async {
  if (!RegExp(r'^\d{6}$').hasMatch(code)) {
    throw const SettingsBackupException(
      'Enter the six-digit code shown on the receiving device.',
    );
  }
  // UI/native discovery is not a trust boundary: validate again before dialing.
  if (!isLocalTransferAddress(device.address, allowLoopback: allowLoopback) ||
      device.port < 1024 ||
      device.port > 65535 ||
      !RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(device.session)) {
    throw const SettingsBackupException(
      'This nearby device is unavailable. Search again.',
    );
  }
  final client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 8)
    ..maxConnectionsPerHost = 1;
  cancellation?._abort = () => client.close(force: true);
  try {
    final key = await (() async {
      if (cancellation?._cancelled == true) throw const FormatException();
      final challenge = await _pairRequest(client, device, 'hello', {
        'version': 2,
      });
      if (cancellation?._cancelled == true) throw const FormatException();
      final pairing = await NearbyPinPairingClient.create(
        device.session,
        code,
        challenge,
      );
      if (cancellation?._cancelled == true) throw const FormatException();
      final proof = await _pairRequest(
        client,
        device,
        'proof',
        pairing.request,
      );
      if (cancellation?._cancelled == true) throw const FormatException();
      return pairing.authenticate(proof);
    })().timeout(const Duration(seconds: 30));
    if (cancellation?._cancelled == true) throw const FormatException();
    client.close(force: true);
    await sendLocalSettingsTransfer(
      link: LocalSettingsTransferLink.authenticated(
        address: device.address,
        port: device.port,
        session: device.session,
        key: key,
      ),
      export: export,
      cancellation: cancellation,
    );
  } on SettingsBackupException {
    rethrow;
  } catch (_) {
    throw const SettingsBackupException(
      'Could not pair with this device. Check the code and Wi-Fi connection, then try again.',
    );
  } finally {
    cancellation?._abort = null;
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> _pairRequest(
  HttpClient client,
  NearbyTransferDevice device,
  String part,
  Map<String, Object> body,
) async {
  final request = await client.postUrl(
    Uri(
      scheme: 'http',
      host: device.address.address,
      port: device.port,
      path: '/pair/${device.session}/$part',
    ),
  );
  request.followRedirects = false;
  request.headers.contentType = ContentType.json;
  request.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
  request.write(jsonEncode(body));
  final response = await request.close();
  if (response.statusCode != 200) {
    await response.drain<void>();
    throw SettingsBackupException(
      part == 'proof'
          ? 'That code did not match. Check the six digits on the receiving device.'
          : 'This receiver is busy or expired. Choose Receive again if needed.',
    );
  }
  final value = jsonDecode(await _readBounded(response, 4096));
  if (value is! Map<String, dynamic>) throw const FormatException();
  return value;
}

Future<void> sendLocalSettingsTransfer({
  required LocalSettingsTransferLink link,
  required Future<String> Function(SecretKey key, String session) export,
  LocalSettingsTransferCancellation? cancellation,
}) async {
  if (link.offersSettings) {
    throw const SettingsBackupException(
      'This device is offering a transfer. Choose Receive instead.',
    );
  }
  final client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 1;
  cancellation?._abort = () => client.close(force: true);
  try {
    if (cancellation?._cancelled == true) throw const FormatException();
    final envelope = await export(link.key, link.session);
    if (cancellation?._cancelled == true) throw const FormatException();
    if (utf8.encode(envelope).length >
        SettingsBackupCodec.maximumEnvelopeBytes) {
      throw const FormatException();
    }
    await (() async {
      final request = await client.postUrl(link._endpoint);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.write(envelope);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) throw const FormatException();
      final ack = jsonDecode(await _readBounded(response, 1024));
      if (ack is! Map || ack.length != 3) throw const FormatException();
      final nonce = base64Decode(ack['nonce'] as String);
      final mac = base64Decode(ack['mac'] as String);
      final ciphertext = base64Decode(ack['ciphertext'] as String);
      if (nonce.length != 12 || mac.length != 16 || ciphertext.length > 128) {
        throw const FormatException();
      }
      final plaintext = await AesGcm.with256bits().decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: link.key,
        aad: utf8.encode('tetotv-local-transfer|1|ack|${link.session}'),
      );
      if (utf8.decode(plaintext) != await _receipt(envelope)) {
        throw const FormatException();
      }
    })().timeout(const Duration(seconds: 120));
  } catch (_) {
    throw const SettingsBackupException(
      'Transfer not confirmed. Check the receiving screen before retrying. Keep both devices on the same Wi-Fi; guest networks or VPNs may block the connection.',
    );
  } finally {
    cancellation?._abort = null;
    client.close(force: true);
  }
}

Future<SettingsBackupPreview> receiveLocalSettingsTransfer({
  required LocalSettingsTransferLink link,
  LocalSettingsTransferCancellation? cancellation,
}) async {
  if (!link.offersSettings) {
    throw const SettingsBackupException(
      'This device is waiting to receive. Choose Send instead.',
    );
  }
  final client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 8);
  cancellation?._abort = () => client.close(force: true);
  try {
    if (cancellation?._cancelled == true) throw const FormatException();
    final proof = await _pull(link);
    if (cancellation?._cancelled == true) throw const FormatException();
    return await (() async {
      final request = await client.postUrl(link._endpoint);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.write(proof);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) throw const FormatException();
      final envelope = await _readBounded(
        response,
        SettingsBackupCodec.maximumEnvelopeBytes,
      );
      if (cancellation?._cancelled == true) throw const FormatException();
      return SettingsBackupCodec.decryptTransfer(
        envelope,
        link.key,
        link.session,
      );
    })().timeout(const Duration(seconds: 60));
  } catch (_) {
    throw const SettingsBackupException(
      'Transfer not confirmed. Check the receiving screen before retrying. Keep both devices on the same Wi-Fi; guest networks or VPNs may block the connection.',
    );
  } finally {
    cancellation?._abort = null;
    client.close(force: true);
  }
}

Future<String> _pull(LocalSettingsTransferLink link) async {
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode('receive-settings'),
    secretKey: link.key,
    nonce: _random(12),
    aad: utf8.encode('tetotv-local-transfer|1|pull|${link.session}'),
  );
  return jsonEncode({
    'nonce': base64Encode(box.nonce),
    'mac': base64Encode(box.mac.bytes),
    'ciphertext': base64Encode(box.cipherText),
  });
}

Future<void> _verifyPull(String proof, LocalSettingsTransferLink link) async {
  if (proof.length > 1024) throw const FormatException();
  final value = jsonDecode(proof);
  if (value is! Map || value.length != 3) throw const FormatException();
  final nonce = base64Decode(value['nonce'] as String);
  final mac = base64Decode(value['mac'] as String);
  final ciphertext = base64Decode(value['ciphertext'] as String);
  if (nonce.length != 12 || mac.length != 16 || ciphertext.length > 128) {
    throw const FormatException();
  }
  final plain = await AesGcm.with256bits().decrypt(
    SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
    secretKey: link.key,
    aad: utf8.encode('tetotv-local-transfer|1|pull|${link.session}'),
  );
  if (utf8.decode(plain) != 'receive-settings') throw const FormatException();
}

Future<String> _ack(
  String envelope,
  LocalSettingsTransferLink link, {
  SecretKey? key,
}) async {
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode(await _receipt(envelope)),
    secretKey: key ?? link.key,
    nonce: _random(12),
    aad: utf8.encode('tetotv-local-transfer|1|ack|${link.session}'),
  );
  return jsonEncode({
    'nonce': base64Encode(box.nonce),
    'mac': base64Encode(box.mac.bytes),
    'ciphertext': base64Encode(box.cipherText),
  });
}

Future<String> _receipt(String envelope) async =>
    'received:${base64Encode((await Sha256().hash(utf8.encode(envelope))).bytes)}';

Future<String> _readBounded(Stream<List<int>> stream, int limit) async {
  final bytes = <int>[];
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > limit) throw const FormatException();
    bytes.addAll(chunk);
  }
  return utf8.decode(bytes);
}

String _base64(List<int> bytes) => base64UrlEncode(bytes).replaceAll('=', '');
List<int> _random(int length) {
  final random = Random.secure();
  return List.generate(length, (_) => random.nextInt(256));
}
