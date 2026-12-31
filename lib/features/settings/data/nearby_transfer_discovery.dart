import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:bonsoir/bonsoir.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';

import 'local_settings_transfer.dart' show isLocalTransferAddress;
import 'settings_backup_service.dart';

/// Untrusted DNS-SD metadata. It locates a receiver; only the separately shown
/// six-digit SRP code authenticates it. Never advertise the code or account data.
class NearbyTransferDevice {
  const NearbyTransferDevice({
    required this.name,
    required this.address,
    required this.port,
    required this.session,
  });
  final String name;
  final InternetAddress address;
  final int port;
  final String session;

  static NearbyTransferDevice? parse(Object? raw) {
    try {
      if (raw is! Map || raw['version'] != 2) return null;
      final host = raw['host'];
      final port = raw['port'];
      final session = raw['session'];
      final name = raw['name'];
      if (host is! String ||
          host.length > 64 ||
          port is! int ||
          port < 1024 ||
          port > 65535 ||
          session is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(session) ||
          name is! String ||
          name.isEmpty ||
          name.length > 64 ||
          RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(name)) {
        return null;
      }
      final address = InternetAddress.tryParse(host);
      if (address == null || !isLocalTransferAddress(address)) return null;
      return NearbyTransferDevice(
        name: name,
        address: address,
        port: port,
        session: session,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'NearbyTransferDevice(<private>)';
}

abstract interface class NearbyTransferDiscovery {
  Future<void> advertise({required String session, required int port});
  Stream<List<NearbyTransferDevice>> discover();
  Future<void> stop();
}

NearbyTransferDiscovery nearbyTransferDiscoveryForPlatform() =>
    PlatformCapabilities.windows
    ? DesktopNearbyTransferDiscovery()
    : AndroidNearbyTransferDiscovery();

/// DNS-SD interoperates with Android's existing NSD service. Advertisements
/// contain only ephemeral discovery metadata, never the six-digit SRP secret.
class DesktopNearbyTransferDiscovery implements NearbyTransferDiscovery {
  static const serviceType = '_tetotv-xfer._tcp';
  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  int _generation = 0;

  @override
  Future<void> advertise({required String session, required int port}) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(session) ||
        port < 1024 ||
        port > 65535) {
      throw const FormatException('Invalid transfer advertisement.');
    }
    final generation = ++_generation;
    await _stopResources();
    if (generation != _generation) return;
    final broadcast = BonsoirBroadcast(
      printLogs: false,
      service: BonsoirService(
        name: 'TetoTV PC ${session.substring(0, 4)}',
        type: serviceType,
        port: port,
        attributes: {'v': '2', 'session': session, 'name': 'TetoTV PC'},
      ),
    );
    _broadcast = broadcast;
    try {
      await broadcast.initialize();
      if (generation != _generation) {
        try {
          await broadcast.stop();
        } catch (_) {
          /* Cancelled before start. */
        }
        return;
      }
      await broadcast.start();
      if (generation != _generation) {
        try {
          await broadcast.stop();
        } catch (_) {
          /* Already stopped. */
        }
      }
    } catch (_) {
      if (generation != _generation) return;
      await stop();
      throw const SettingsBackupException(
        'Nearby discovery could not start. Check that both devices are on the same private Wi-Fi and try again.',
      );
    }
  }

  @override
  Stream<List<NearbyTransferDevice>> discover() async* {
    final generation = ++_generation;
    await _stopResources();
    if (generation != _generation) return;
    final discovery = BonsoirDiscovery(type: serviceType, printLogs: false);
    _discovery = discovery;
    final found = <String, NearbyTransferDevice>{};
    final resolving = <String>{};
    StreamSubscription<BonsoirDiscoveryEvent>? subscription;
    try {
      await discovery.initialize();
      if (generation != _generation) return;
      subscription = discovery.eventStream!.listen((event) {
        if (generation != _generation) return;
        if (event is BonsoirDiscoveryServiceFoundEvent &&
            found.length < 16 &&
            resolving.length < 32 &&
            event.service.name.length <= 128 &&
            resolving.add(event.service.name)) {
          unawaited(
            event.service.resolve(discovery.serviceResolver).catchError((_) {}),
          );
        } else if (event is BonsoirDiscoveryServiceResolvedEvent ||
            event is BonsoirDiscoveryServiceUpdatedEvent) {
          final service = event.service;
          if (service == null) return;
          for (final host in service.hostAddresses.take(8)) {
            final candidate = NearbyTransferDevice.parse({
              'version': int.tryParse(service.attributes['v'] ?? ''),
              'session': service.attributes['session'],
              'name': service.attributes['name'],
              'host': host,
              'port': service.port,
            });
            if (candidate != null &&
                (found.length < 16 || found.containsKey(candidate.session))) {
              found[candidate.session] = candidate;
              break;
            }
          }
        } else if (event is BonsoirDiscoveryServiceLostEvent) {
          found.remove(event.service.attributes['session']);
          resolving.remove(event.service.name);
        }
      });
      await discovery.start();
      if (generation != _generation) return;
      final elapsed = Stopwatch()..start();
      while (generation == _generation &&
          elapsed.elapsed < const Duration(seconds: 45)) {
        yield found.values.toList(growable: false);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } catch (_) {
      throw const SettingsBackupException(
        'Nearby discovery could not start. Check that both devices are on the same private Wi-Fi and try again.',
      );
    } finally {
      await subscription?.cancel();
      try {
        await discovery.stop();
      } catch (_) {
        /* Already stopped. */
      }
      if (identical(_discovery, discovery)) _discovery = null;
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _stopResources();
  }

  Future<void> _stopResources() async {
    final discovery = _discovery;
    final broadcast = _broadcast;
    _discovery = null;
    _broadcast = null;
    try {
      await discovery?.stop();
    } catch (_) {
      /* Already stopped. */
    }
    try {
      await broadcast?.stop();
    } catch (_) {
      /* Already stopped. */
    }
  }
}

/// Android's system DNS-SD implementation works without a camera, clipboard,
/// location permission, subnet scan or a hard-coded listener port. Future
/// desktop/iOS clients can expose the same service using Bonjour/DNS-SD.
class AndroidNearbyTransferDiscovery implements NearbyTransferDiscovery {
  static const _channel = MethodChannel('dev.tetotv/android_tv');
  int _generation = 0;

  @override
  Future<void> advertise({required String session, required int port}) async {
    await _channel.invokeMethod<void>('advertiseSettingsTransfer', {
      'session': session,
      'port': port,
    });
  }

  @override
  Stream<List<NearbyTransferDevice>> discover() async* {
    final generation = ++_generation;
    await _channel.invokeMethod<void>('startSettingsTransferDiscovery');
    final elapsed = Stopwatch()..start();
    try {
      while (generation == _generation &&
          elapsed.elapsed < const Duration(seconds: 45)) {
        final raw = await _channel
            .invokeListMethod<Object?>('listSettingsTransferDevices')
            .timeout(const Duration(seconds: 3));
        if (generation != _generation) break;
        final found = <String, NearbyTransferDevice>{};
        for (final item in (raw ?? const []).take(32)) {
          final device = NearbyTransferDevice.parse(item);
          if (device != null) found.putIfAbsent(device.session, () => device);
        }
        yield found.values.take(16).toList(growable: false);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } on PlatformException {
      throw const SettingsBackupException(
        'Nearby discovery could not start. Check that both devices are on the same private Wi-Fi and try again.',
      );
    } finally {
      if (generation == _generation) {
        await _channel.invokeMethod<void>('stopSettingsTransferDiscovery');
      }
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    try {
      await _channel.invokeMethod<void>('stopSettingsTransferNearby');
    } catch (_) {
      /* Activity already closed. */
    }
  }
}
