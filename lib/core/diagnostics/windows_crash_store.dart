import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/diagnostics/diagnostic_stack.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart'
    show redactDiagnosticValue;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// One pending report and eight redacted local summaries, protected by Windows
/// DPAPI through the existing secure store. Never stores a native memory dump.
class WindowsCrashStore {
  WindowsCrashStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static final instance = WindowsCrashStore();
  static final recoveredNativeCrash = ValueNotifier<bool>(false);
  static const pendingKey = 'windows_crash_pending_v2';
  static const historyKey = 'windows_crash_history_v2';
  final FlutterSecureStorage _storage;
  Future<void> _tail = Future.value();
  bool _enabled = false;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> setEnabled(bool enabled) => _serial(() async {
    _enabled = enabled;
    await WindowsDesktopBridge.channel.invokeMethod<bool>(
      'setNativeCrashCapture',
      {'enabled': enabled},
    );
    if (!enabled) {
      await _storage.delete(key: pendingKey);
      await _storage.delete(key: historyKey);
      return;
    }
    final native = await WindowsDesktopBridge.channel
        .invokeMapMethod<String, Object?>('pendingNativeCrash');
    if (native == null || await _readPending() != null) return;
    final report = windowsNativeCrashReport(native);
    if (report == null) {
      await WindowsDesktopBridge.channel.invokeMethod<void>(
        'acknowledgeNativeCrash',
      );
      return;
    }
    // Persist before acknowledging native evidence, including when offline.
    await _store(report);
    recoveredNativeCrash.value = true;
    await WindowsDesktopBridge.channel.invokeMethod<void>(
      'acknowledgeNativeCrash',
    );
  });

  Future<bool> store(Map<String, Object?> report) => _serial(() async {
    if (!_enabled || await _readPending() != null) return false;
    final safe = normalizeWindowsCrashReport(report);
    if (safe == null) return false;
    await _store(safe);
    return true;
  });
  Future<void> _store(Map<String, Object?> safe) async {
    await _storage.write(key: pendingKey, value: jsonEncode(safe));
    final history = await _history();
    final updated = [
      safe,
      ...history.where((item) => item['report_id'] != safe['report_id']),
    ].take(8).toList();
    await _storage.write(key: historyKey, value: jsonEncode(updated));
  }

  Future<Map<String, Object?>?> _readPending() async {
    final value = await _storage.read(key: pendingKey);
    if (value == null || value.length > 12000) return null;
    try {
      return normalizeWindowsCrashReport(jsonDecode(value));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>?> pending() => _serial(_readPending);
  Future<List<Map<String, Object?>>> _history() async {
    final raw = await _storage.read(key: historyKey);
    if (raw == null || raw.length > 96000) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List || list.length > 8) return [];
      return list
          .map(normalizeWindowsCrashReport)
          .whereType<Map<String, Object?>>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<Object?, Object?>> history() => _serial(
    () async => {
      'summaries': await _history(),
      'exit_history': {
        'scan_status': 'not_supported',
        'native_capture': 'seh_numeric_only',
      },
    },
  );
  Future<void> acknowledge(String reportId) => _serial(() async {
    if ((await _readPending())?['report_id'] == reportId) {
      await _storage.delete(key: pendingKey);
    }
  });
  Future<void> clear() => _serial(() async {
    await _storage.delete(key: pendingKey);
    await _storage.delete(key: historyKey);
    // setEnabled(false) owns consent. Clearing an invalid queued Dart record
    // must not silently turn automatic reporting back on.
  });
}

Map<String, Object?>? windowsNativeCrashReport(Map<String, Object?> data) {
  final code = data['exceptionCode'];
  final time = data['occurredAtMs'];
  if (code is! int ||
      code < 0 ||
      code > 0xffffffff ||
      time is! int ||
      time <= 0) {
    return null;
  }
  DateTime occurred;
  try {
    occurred = DateTime.fromMillisecondsSinceEpoch(time, isUtc: true);
  } catch (_) {
    return null;
  }
  return normalizeWindowsCrashReport({
    'report_id': 'native-$time-${code.toRadixString(16)}',
    'kind': 'native',
    'message': 'Windows native playback/application crash',
    'stack':
        'native_exception=0x${code.toRadixString(16).padLeft(8, '0')} capture=numeric_only',
    'occurred_at': occurred.toIso8601String(),
    'app_version': data['appVersion'],
    'build_number': data['buildNumber'],
    'abi': 'x86_64',
    'device_class': 'desktop',
    'os_name': 'windows',
    'os_version': data['osVersion'],
    'os_build': data['osBuild'],
  });
}

Map<String, Object?>? normalizeWindowsCrashReport(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['report_id'], message = raw['message'], stack = raw['stack'];
  final time = raw['occurred_at'],
      version = raw['app_version'],
      build = raw['build_number'];
  if (id is! String ||
      !RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(id) ||
      message is! String ||
      message.isEmpty ||
      message.length > 500 ||
      stack is! String ||
      stack.length > 4500 ||
      time is! String ||
      DateTime.tryParse(time) == null ||
      version is! String ||
      !RegExp(
        r'^\d+\.\d+(?:\.\d+)?(?:[-+][A-Za-z0-9.-]+)?$',
      ).hasMatch(version) ||
      build is! int ||
      build < 1 ||
      build > 999999999 ||
      raw['os_name'] != 'windows') {
    return null;
  }
  String technical(Object? value) =>
      value is String && RegExp(r'^[0-9.]{1,24}$').hasMatch(value)
      ? value
      : 'unknown';
  return {
    'report_id': id,
    'kind': const {'native', 'flutter', 'platform'}.contains(raw['kind'])
        ? raw['kind']
        : 'platform',
    'message': redactDiagnosticValue(message, maximum: 500),
    'stack': redactDiagnosticStack(stack, maximum: 4000),
    'occurred_at': time,
    'app_version': version,
    'build_number': build,
    'abi': 'x86_64',
    'device_class': 'desktop',
    'os_name': 'windows',
    'os_version': technical(raw['os_version']),
    'os_build': technical(raw['os_build']),
  };
}
