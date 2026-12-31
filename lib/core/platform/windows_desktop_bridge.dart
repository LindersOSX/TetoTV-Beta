import 'dart:convert';
import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_windows/file_selector_windows.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:url_launcher_windows/url_launcher_windows.dart';

/// Windows host services. No shell command strings, elevation, broad file
/// access, or Android intents are used for account links and document dialogs.
abstract final class WindowsDesktopBridge {
  static const channel = MethodChannel('dev.tetotv/windows');
  static Map<Object?, Object?>? _deviceProfile;
  static final _events = StreamController<MethodCall>.broadcast();
  static bool _listening = false;
  static Stream<MethodCall> get events {
    if (!_listening) {
      _listening = true;
      channel.setMethodCallHandler((call) async => _events.add(call));
    }
    return _events.stream;
  }

  // Only Windows needs this picker. Android retains its existing SAF bridge;
  // do not pull another Android plugin/build-tool dependency into that port.
  static final _files = FileSelectorWindows();
  static final _browser = UrlLauncherWindows();
  static const jsonType = XTypeGroup(
    label: 'TetoTV settings',
    extensions: ['json'],
  );
  static const videoType = XTypeGroup(
    label: 'Videos',
    extensions: ['mkv', 'mp4', 'm4v', 'webm', 'avi', 'mov', 'ts', 'm2ts'],
  );

  static Future<Map<Object?, Object?>> appVersion() async {
    return await channel.invokeMapMethod<Object?, Object?>('getAppVersion') ??
        const {};
  }

  /// A real scan is explicit (calibration/diagnostics), not a decoder probe on
  /// every playback, startup or crash-report path. Never infer support from OS.
  static Future<Map<Object?, Object?>> deviceProfile({
    bool refresh = false,
  }) async {
    if (!refresh && _deviceProfile != null) return _deviceProfile!;
    final basic = deviceDiagnostics();
    final base = <Object?, Object?>{
      'platform': 'windows',
      'manufacturer': 'Windows',
      'model': 'PC',
      'sdk': 0,
      'abis': [basic['architecture']],
      if (basic['osMajor'] != null)
        'osVersion': '${basic['osMajor']}.${basic['osMinor']}',
      if (basic['osBuild'] != null) 'osBuild': '${basic['osBuild']}',
    };
    if (!refresh) return base;
    final scanned = await channel
        .invokeMapMethod<Object?, Object?>('getDeviceProfile')
        .timeout(const Duration(seconds: 12));
    if (scanned == null || scanned['platform'] != 'windows') {
      throw PlatformException(code: 'DEVICE_SCAN_UNAVAILABLE');
    }
    return _deviceProfile = Map.unmodifiable({...scanned, ...base});
  }

  /// OS/architecture only: no machine name, user name, serial or local path.
  /// Decoder/HDR capability must come from a real probe, not Android defaults.
  static Map<String, Object?> deviceDiagnostics() => windowsDeviceDiagnostics(
    operatingSystemVersion: Platform.operatingSystemVersion,
    architecture: switch (Abi.current()) {
      Abi.windowsX64 => 'x86_64',
      Abi.windowsArm64 => 'arm64',
      Abi.windowsIA32 => 'x86',
      _ => 'unknown',
    },
    capabilityProfile: _deviceProfile,
  );

  static Future<bool> openWebPage(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.toString().length > 4096) {
      throw ArgumentError('A valid public HTTPS account page is required.');
    }
    return _browser.launchUrl(
      uri.toString(),
      const LaunchOptions(mode: PreferredLaunchMode.externalApplication),
    );
  }

  static Future<String?> importJson(int maximumBytes) async {
    final selected = await _files.openFile(
      acceptedTypeGroups: const [jsonType],
    );
    if (selected == null) return null;
    final file = File(selected.path);
    if (await file.length() > maximumBytes) {
      throw const FormatException('The backup file is too large.');
    }
    final bytes = await file.openRead().fold<List<int>>([], (bytes, chunk) {
      if (bytes.length + chunk.length > maximumBytes) {
        throw const FormatException('The backup file is too large.');
      }
      return bytes..addAll(chunk);
    });
    return utf8.decode(bytes);
  }

  static Future<bool> exportJson(String text, String suggestedName) async {
    final location = await _files.getSaveLocation(
      options: SaveDialogOptions(suggestedName: suggestedName),
      acceptedTypeGroups: const [jsonType],
    );
    if (location == null) return false;
    await XFile.fromData(
      Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
    ).saveTo(location.path);
    return true;
  }

  static Future<Map<Object?, Object?>?> pickVideo() async {
    final selected = await _files.openFile(
      acceptedTypeGroups: const [videoType],
    );
    if (selected == null) return null;
    final file = File(selected.path);
    return {
      'uri': file.uri.toString(),
      'name': selected.name,
      'size': await file.length(),
      // Windows retains access to this explicitly selected absolute file.
      'persistedReadPermission': true,
    };
  }

  static Future<String?> pickDownloadFolder() =>
      _files.getDirectoryPath(confirmButtonText: 'Use this folder');
}

Map<String, Object?> windowsDeviceDiagnostics({
  required String operatingSystemVersion,
  required String architecture,
  Map<Object?, Object?>? capabilityProfile,
}) {
  // Platform's version string is OS-provided, but still project only bounded
  // numbers into support reports rather than retaining arbitrary free text.
  final version = RegExp(
    r'\b(\d{1,3})\.(\d{1,3})\b',
  ).firstMatch(operatingSystemVersion);
  final build = RegExp(
    r'\bbuild\s+(\d{1,6})\b',
    caseSensitive: false,
  ).firstMatch(operatingSystemVersion);
  final result = <String, Object?>{
    'platform': 'windows',
    'architecture': const {'x86_64', 'arm64', 'x86'}.contains(architecture)
        ? architecture
        : 'unknown',
    if (version != null) ...{
      'osMajor': int.parse(version[1]!),
      'osMinor': int.parse(version[2]!),
    },
    if (build != null) 'osBuild': int.parse(build[1]!),
    'hardwareProbeStatus': 'not_probed',
    'decoderEvidence': 'playback_performance',
  };
  if (capabilityProfile == null) return result;
  const statuses = {'available', 'partial', 'unavailable', 'not_probed'};
  for (final field in const [
    'videoProbeStatus',
    'displayProbeStatus',
    'audioProbeStatus',
  ]) {
    final value = capabilityProfile[field];
    result[field] = statuses.contains(value) ? value : 'unavailable';
  }
  final fields = [
    result['videoProbeStatus'],
    result['displayProbeStatus'],
    result['audioProbeStatus'],
  ];
  result['hardwareProbeStatus'] = fields.every((value) => value == 'available')
      ? 'available'
      : fields.any((value) => value == 'available' || value == 'partial')
      ? 'partial'
      : 'unavailable';
  result['decoderEvidence'] = 'driver_configurations_not_playback_verification';
  // Project numeric/allowlisted data only: no endpoint names, adapter names,
  // native identity keys, monitor IDs or arbitrary native strings in reports.
  result['codecs'] = [
    for (final item in (capabilityProfile['codecs'] as List? ?? const []).take(
      32,
    ))
      if (item is Map &&
          const {
            'video/avc',
            'video/hevc',
            'video/av01',
          }.contains(item['mime']))
        {
          'mime': item['mime'],
          'hardware': item['hardware'] == true,
          'tenBit': item['tenBit'] == true,
          for (final dimension in const ['maxWidth', 'maxHeight'])
            if (item[dimension] is int)
              dimension: (item[dimension] as int).clamp(0, 16384),
        },
  ];
  result['hdrActive'] = (capabilityProfile['hdrTypes'] as List? ?? const [])
      .contains(2);
  result['audioChannelCounts'] = [
    for (final item
        in (capabilityProfile['audioOutputs'] as List? ?? const []).take(1))
      if (item is Map)
        for (final channels in (item['channels'] as List? ?? const []).take(1))
          if (channels is int && channels >= 1 && channels <= 32) channels,
  ];
  return result;
}
