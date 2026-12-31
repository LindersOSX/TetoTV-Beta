import 'dart:convert';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';

SettingsExtensionBridge settingsExtensionBridgeForPlatform() =>
    PlatformCapabilities.android
    ? const AndroidSettingsExtensionBridge()
    : PlatformCapabilities.windows
    ? WindowsSettingsExtensionBridge()
    : const PortableSettingsExtensionBridge();

class WindowsSettingsExtensionBridge implements SettingsExtensionBridge {
  WindowsSettingsExtensionBridge({
    Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)? invoke,
  }) : _invoke = invoke ?? WindowsAniyomiRuntime.instance.invoke;
  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
  _invoke;
  Future<Object?> _call(
    String method, [
    Map<String, dynamic> args = const {},
  ]) async {
    // An import/export is an explicit user action; it can occur in first-run
    // setup before source discovery has constructed the normal gateway.
    final configured = await _invoke('configure', {
      'enabled': true,
      'revokeApprovals': false,
    });
    if (configured['ok'] != true) {
      throw const FormatException('Extension runtime unavailable');
    }
    final result = await _invoke(method, args);
    if (result['ok'] != true) {
      throw const FormatException('Extension verification failed');
    }
    return result['data'];
  }

  @override
  Future<List<Map<String, dynamic>>> exportNative() async {
    final result = await _call('exportExtensions');
    if (result is! List || result.length > 32) throw const FormatException();
    return result
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  @override
  Future<String?> prepareNative(List<dynamic> extensions) async {
    if (extensions.isEmpty) return null;
    final result = await _call('prepareExtensions', {'extensions': extensions});
    final token = result is Map ? result['token'] : null;
    if (token is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(token)) {
      throw const FormatException();
    }
    return token;
  }

  @override
  Future<void> commitNative(String token) async {
    await _call('commitExtensions', {'token': token});
  }

  @override
  Future<void> discardNative(String token) async {
    await _call('discardExtensions', {'token': token});
  }
}

/// JavaScript extensions live in the shared, verified database. Android APKs
/// are rejected on platforms without an isolated compatibility runtime.
class PortableSettingsExtensionBridge implements SettingsExtensionBridge {
  const PortableSettingsExtensionBridge();
  @override
  Future<List<Map<String, dynamic>>> exportNative() async => const [];
  @override
  Future<String?> prepareNative(List<dynamic> extensions) async {
    if (extensions.isNotEmpty) {
      throw UnsupportedError(
        'Android extension APKs cannot run on this device.',
      );
    }
    return null;
  }

  @override
  Future<void> commitNative(String token) => Future.error(
    UnsupportedError('Android extension APKs cannot run on this device.'),
  );
  @override
  Future<void> discardNative(String token) async {}
}

/// Executable artifacts only. Account credentials stay in the encrypted settings
/// payload, never in the native staging journal. Imported trust is revalidated.
abstract interface class SettingsExtensionBridge {
  Future<List<Map<String, dynamic>>> exportNative();
  Future<String?> prepareNative(List<dynamic> extensions);
  Future<void> commitNative(String token);
  Future<void> discardNative(String token);
}

class AndroidSettingsExtensionBridge implements SettingsExtensionBridge {
  const AndroidSettingsExtensionBridge();
  static const _channel = MethodChannel('dev.tetotv/android_tv');
  @override
  Future<List<Map<String, dynamic>>> exportNative() async {
    final text = await _channel.invokeMethod<String>(
      'exportSettingsExtensions',
    );
    if (text == null ||
        text.length > PortableExtensionBundle.maximumJsonBytes) {
      throw const FormatException('Extension export failed');
    }
    final raw = jsonDecode(text);
    if (raw is! List || raw.length > 32) throw const FormatException();
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  @override
  Future<String?> prepareNative(List<dynamic> extensions) async {
    if (extensions.isEmpty) return null;
    final token = await _channel.invokeMethod<String>(
      'prepareSettingsExtensions',
      {'extensions': jsonEncode(extensions)},
    );
    if (token == null || !RegExp(r'^[a-f0-9]{32}$').hasMatch(token)) {
      throw const FormatException('Extension verification failed');
    }
    return token;
  }

  @override
  Future<void> commitNative(String token) =>
      _channel.invokeMethod<void>('commitSettingsExtensions', {'token': token});
  @override
  Future<void> discardNative(String token) => _channel.invokeMethod<void>(
    'discardSettingsExtensions',
    {'token': token},
  );
}

class PortableExtensionBundle {
  static const maximumApkBytes = 8 * 1024 * 1024;
  static const maximumJsonBytes = 14 * 1024 * 1024;
  static const marketplaceColumns = {
    'id',
    'manifest_json',
    'payload',
    'enabled',
    'repository_url',
    'installed_at',
    'updated_at',
  };
  static Map<String, dynamic> marketplaceEntry(Map<String, Object?> row) => {
    'row': row,
    'sha256': sha256.convert(utf8.encode(row['payload']! as String)).toString(),
  };

  static void validate(Object? value) {
    if (value is! Map ||
        value.length != 2 ||
        value['native'] is! List ||
        value['marketplace'] is! List ||
        (value['native'] as List).length > 32 ||
        (value['marketplace'] as List).length > 256 ||
        utf8.encode(jsonEncode(value)).length > maximumJsonBytes) {
      throw const FormatException();
    }
    var total = 0;
    final ids = <String>{};
    for (final raw in value['native'] as List) {
      if (raw is! Map ||
          raw.length != 2 ||
          raw['identity'] is! Map ||
          raw['apk'] is! String ||
          (raw['apk'] as String).length > maximumApkBytes * 4 ~/ 3 + 4) {
        throw const FormatException();
      }
      final identity = raw['identity'] as Map;
      final kind = identity['kind'];
      final package = identity['packageName'];
      final id = identity['extensionId'];
      if (!const {'anime', 'manga'}.contains(kind) ||
          package is! String ||
          !RegExp(
            r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
          ).hasMatch(package) ||
          package.length > 255 ||
          id != 'aniyomi:$kind:$package' ||
          !ids.add(id as String) ||
          identity['versionCode'] is! int ||
          (identity['versionCode'] as int) <= 0 ||
          identity['certificateSha256'] is! String ||
          !RegExp(
            r'^[a-f0-9]{64}$',
          ).hasMatch(identity['certificateSha256'] as String)) {
        throw const FormatException();
      }
      final bytes = base64Decode(raw['apk'] as String);
      total += bytes.length;
      if (bytes.isEmpty ||
          total > maximumApkBytes ||
          sha256.convert(bytes).toString() != identity['apkSha256']) {
        throw const FormatException();
      }
    }
    for (final raw in value['marketplace'] as List) {
      if (raw is! Map || raw.length != 2 || raw['row'] is! Map) {
        throw const FormatException();
      }
      final row = Map<String, Object?>.from(raw['row'] as Map);
      if (row.length != marketplaceColumns.length ||
          row.keys.any((key) => !marketplaceColumns.contains(key)) ||
          row['id'] is! String ||
          !ids.add('marketplace:${(row['id'] as String).toLowerCase()}') ||
          row['manifest_json'] is! String ||
          (row['manifest_json'] as String).length > 128 * 1024 ||
          row['payload'] is! String ||
          utf8.encode(row['payload'] as String).length > 768 * 1024 ||
          !const {0, 1}.contains(row['enabled']) ||
          safePublicHttpsUri(row['repository_url']) == null ||
          row['installed_at'] is! int ||
          row['updated_at'] is! int ||
          (row['installed_at'] as int) < 0 ||
          (row['updated_at'] as int) < 0) {
        throw const FormatException();
      }
      final addon = InstalledStreamingAddon.fromRow(row);
      if (addon.manifest.id != row['id'] ||
          addon.payload.isEmpty ||
          sha256.convert(utf8.encode(addon.payload)).toString() !=
              raw['sha256']) {
        throw const FormatException();
      }
    }
  }
}
