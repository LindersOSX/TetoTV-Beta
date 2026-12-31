import 'dart:async';
import 'dart:io';

import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_web_provider.dart';
import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Opt-in harness for two exact first-party test artifacts, never a generic
/// importer for downloaded APKs. The application's production verifier and
/// sandbox are exercised. The synthetic media origin is not fetched from the
/// internet; only the actual fixture locator is passed to the test relay.
class FirstPartyAniyomiRelayFixtures {
  FirstPartyAniyomiRelayFixtures._(this.gateway, this.connection, this.process);

  final AniyomiGateway gateway;
  final WindowsAniyomiConnection? connection;
  final Process? process;
  final _approved = <String>[];

  static const root = String.fromEnvironment('TETO_RELAY_SIGNED_APK_ROOT');
  static const runtime = String.fromEnvironment('TETO_RELAY_WINDOWS_RUNTIME');
  static const api14Signer = String.fromEnvironment('TETO_RELAY_API14_SIGNER');
  static const api17Signer = String.fromEnvironment('TETO_RELAY_API17_SIGNER');
  static const api14Hash = String.fromEnvironment('TETO_RELAY_API14_SHA256');
  static const api17Hash = String.fromEnvironment('TETO_RELAY_API17_SHA256');
  static bool get enabled => root.isNotEmpty;

  static Future<FirstPartyAniyomiRelayFixtures> open() async {
    final digest = RegExp(r'^[a-f0-9]{64}$');
    if (!enabled ||
        ![
          api14Signer,
          api17Signer,
          api14Hash,
          api17Hash,
        ].every(digest.hasMatch)) {
      throw StateError('Signed fixture identity pins are required.');
    }
    WindowsAniyomiConnection? connection;
    Process? process;
    if (Platform.isWindows) {
      if (runtime.isEmpty) throw StateError('Trusted test runtime required.');
      final scratch = await Directory.systemTemp.createTemp('teto-relay-apks-');
      final state = await Directory(
        p.join(scratch.path, 'windows-aniyomi'),
      ).create();
      process = await Process.start(
        p.join(runtime, 'java', 'bin', 'java.exe'),
        [
          '-Xmx384m',
          '-XX:+DisableAttachMechanism',
          '-XX:-UsePerfData',
          '-XX:-CreateCoredumpOnCrash',
          '-XX:ErrorFile=NUL',
          '-Djava.awt.headless=true',
          '-Djava.io.tmpdir=${scratch.path}',
          '-cp',
          '${p.join(runtime, 'tetotv-extension-host.jar')};${p.join(runtime, 'lib', '*')}',
          'dev.animetv.anime_tv.aniyomi.WindowsControlHost',
        ],
        workingDirectory: runtime,
        includeParentEnvironment: false,
        environment: {
          for (final key in ['SystemRoot', 'WINDIR'])
            key: ?Platform.environment[key],
          'TEMP': scratch.path,
          'TMP': scratch.path,
        },
      );
      connection = WindowsAniyomiConnection(process);
      try {
        final initialized = await connection.call('initialize', {
          'root': state.path,
        });
        if (initialized['ok'] != true) {
          throw StateError('Fixture host initialization failed.');
        }
      } catch (_) {
        connection.close();
        process.kill();
        await process.exitCode;
        rethrow;
      }
    }
    final gateway = AniyomiGateway(
      desktopInvoke: connection?.call,
      supportedPlatform: true,
    );
    final result = FirstPartyAniyomiRelayFixtures._(
      gateway,
      connection,
      process,
    );
    try {
      await gateway.configure(true, revokeApprovals: false);
      final list = await gateway.call('list');
      if (list['extensions'] is! List ||
          (list['extensions'] as List).isNotEmpty) {
        throw StateError('A fresh disposable profile is required.');
      }
      return result;
    } catch (_) {
      await result.close();
      rethrow;
    }
  }

  Future<AniyomiWebProvider> install(String fixture) async {
    final (
      fileName,
      package,
      api,
      version,
      hash,
      signer,
      sourceId,
      expectedUri,
    ) = switch (fixture) {
      'fixture' => (
        'aniyomi-fixture-api14.apk',
        'tetotv.fixture',
        '14',
        '14.1',
        api14Hash,
        api14Signer,
        '42',
        'https://media.example.test/fixture.m3u8',
      ),
      'api17' => (
        'aniyomi-fixture-api17.apk',
        'tetotv.fixture.api17',
        '17',
        '17.1',
        api17Hash,
        api17Signer,
        '17001',
        'https://media.example.test/api17.m3u8',
      ),
      _ => throw ArgumentError('Unknown first-party fixture'),
    };
    final file = File(p.join(root, fileName));
    if (await file.length() > 8 * 1024 * 1024 ||
        sha256.convert(await file.readAsBytes()).toString() != hash) {
      throw StateError('Fixture digest mismatch.');
    }
    final inspected = await gateway.call('inspect', {
      'path': file.path,
      'kind': 'anime',
    });
    if (inspected['packageName'] != package ||
        inspected['apiVersion'] != api ||
        inspected['versionName'] != version ||
        inspected['certificateSha256'] != signer ||
        inspected['apkSha256'] != hash ||
        inspected['requiresLocalProxy'] == true) {
      throw StateError('Unexpected fixture identity or capability.');
    }
    final approval = await gateway.call('approve', {
      'inspectionId': inspected['inspectionId'],
    });
    final id = approval['extensionId'] as String;
    _approved.add(id);
    final sources = await gateway.request({
      'extensionId': id,
      'operation': 'sources',
    });
    final source = (sources['sources'] as List).single as Map;
    if (source['id'] != sourceId) {
      throw StateError('Unexpected fixture source identity.');
    }
    return AniyomiWebProvider(
      extensionId: id,
      sourceId: sourceId,
      name: source['name'] as String,
      apkSha256: hash,
      request: gateway.request,
      startRequest: gateway.startRequest,
      validateResultTarget: (uri) async {
        if (uri.toString() != expectedUri) {
          throw const FormatException('Unexpected first-party media locator.');
        }
      },
    );
  }

  Future<void> close() async {
    try {
      for (final id in _approved.reversed) {
        await gateway.call('revoke', {'extensionId': id});
      }
    } finally {
      try {
        await gateway.configure(false, revokeApprovals: false);
      } finally {
        gateway.dispose();
        connection?.close();
        final controller = process;
        if (controller != null) {
          try {
            await controller.exitCode.timeout(const Duration(seconds: 5));
          } on TimeoutException {
            controller.kill();
            await controller.exitCode;
          }
        }
      }
    }
  }
}
