import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/telemetry/anonymous_usage_reporter.dart'
    show validatedAnonymousPresenceOrigin;
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

abstract interface class InstallationEventStore {
  Future<Map<String, dynamic>?> read();
  Future<void> write(Map<String, dynamic> value);
}

class FileInstallationEventStore implements InstallationEventStore {
  FileInstallationEventStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _directory;
  Future<File> _file() async =>
      File(path.join((await _directory()).path, 'installation_events_v1.json'));
  Future<void> exclusive(Future<void> Function() operation) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final lock = await File('${file.path}.lock').open(mode: FileMode.append);
    var acquired = false;
    try {
      await lock.lock(FileLock.exclusive);
      acquired = true;
      await operation();
    } finally {
      if (acquired) await lock.unlock();
      await lock.close();
    }
  }

  @override
  Future<Map<String, dynamic>?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    if (await file.length() > 16384) {
      throw const FormatException('Invalid installation state.');
    }
    return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  }

  @override
  Future<void> write(Map<String, dynamic> value) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.next');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(file.path);
  }
}

abstract interface class InstallationEventClient {
  Future<void> send(Map<String, dynamic> event);
}

/// Windows' FLUTTER_VERSION includes +build; Android versionName does not.
/// Normalize only that known suffix and verify it against the native build
/// field. Never strip arbitrary text or accept contradictory version evidence.
String? installationEventVersionName(AppVersionInfo info) {
  if (info.code < 1 || info.code > 999999999) return null;
  final match = RegExp(
    r'^(0\.[1-9]\d{0,4}|1\.\d{1,5}(?:\.\d{1,5})?|2\.\d{1,5}\.\d{1,5})(?:\+([1-9]\d{0,8}))?$',
  ).firstMatch(info.name);
  if (match == null) return null;
  final suffix = match.group(2);
  if (suffix != null && int.parse(suffix) != info.code) return null;
  return match.group(1);
}

Map<String, dynamic> validatedInstallationEvent(Map<String, dynamic> event) {
  const requiredKeys = {
    'schema_version',
    'event_id',
    'event_type',
    'platform',
    'app_version',
    'build_number',
  };
  const optionalKeys = {'previous_version', 'previous_build'};
  bool version(Object? value) =>
      value is String &&
      RegExp(
        r'^(?:0\.[1-9]\d{0,4}|1\.\d{1,5}(?:\.\d{1,5})?|2\.\d{1,5}\.\d{1,5})$',
      ).hasMatch(value);
  bool build(Object? value) => value is int && value >= 1 && value <= 999999999;
  final transition = const {
    'update',
    'reinstall',
  }.contains(event['event_type']);
  if (!event.keys.toSet().containsAll(requiredKeys) ||
      event.keys.any(
        (key) => !requiredKeys.contains(key) && !optionalKeys.contains(key),
      ) ||
      event['schema_version'] != 1 ||
      event['event_id'] is! String ||
      !RegExp(
        r'^[A-Za-z0-9_-]{20,48}$',
      ).hasMatch(event['event_id'] as String) ||
      !const {
        'install',
        'update',
        'reinstall',
        'first_observed',
      }.contains(event['event_type']) ||
      !const {'android', 'windows'}.contains(event['platform']) ||
      !version(event['app_version']) ||
      !build(event['build_number']) ||
      (transition
          ? !version(event['previous_version']) ||
                !build(event['previous_build'])
          : optionalKeys.any(event.containsKey))) {
    throw const FormatException('Invalid installation event.');
  }
  return Map<String, dynamic>.from(event);
}

class BrokerInstallationEventClient implements InstallationEventClient {
  BrokerInstallationEventClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: validatedAnonymousPresenceOrigin(),
              connectTimeout: const Duration(seconds: 6),
              sendTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 8),
              followRedirects: false,
              maxRedirects: 0,
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                'User-Agent': 'TetoTV-Installation-Events/1',
              },
            ),
          );
  final Dio _dio;
  @override
  Future<void> send(Map<String, dynamic> event) async {
    final response = await _dio.post<Object?>(
      '/v1/installation-events',
      data: validatedInstallationEvent(event),
    );
    if (response.statusCode != 202 ||
        response.data is! Map ||
        !const {
          'posted',
          'duplicate',
        }.contains((response.data as Map)['status'])) {
      throw const FormatException('Installation event not acknowledged.');
    }
  }
}

/// One anonymous event per locally observed installation/build transition.
/// Local revision, timestamps and filesystem information never enter the wire
/// event. Existing optional presence/crash choices are not read or changed.
class InstallationEventReporter with WidgetsBindingObserver {
  InstallationEventReporter(
    this.store,
    this.client, {
    required this.loadVersion,
    required this.platform,
    required this.existingInstallation,
    DateTime Function()? now,
    bool observeLifecycle = true,
  }) : now = now ?? DateTime.now,
       _observeLifecycle = observeLifecycle {
    if (observeLifecycle) WidgetsBinding.instance.addObserver(this);
  }
  final InstallationEventStore store;
  final InstallationEventClient client;
  final Future<AppVersionInfo> Function() loadVersion;
  final String platform;
  final bool existingInstallation;
  final DateTime Function() now;
  final bool _observeLifecycle;
  bool _disposed = false, _foreground = true;
  Future<void>? _active;
  Timer? _timer;
  int _failures = 0;

  Future<void> synchronize() {
    if (_disposed ||
        !_foreground ||
        !const {'android', 'windows'}.contains(platform)) {
      return Future.value();
    }
    return _active ??=
        (store is FileInstallationEventStore
                ? (store as FileInstallationEventStore).exclusive(_synchronize)
                : _synchronize())
            .catchError((Object _) => _schedule(const Duration(minutes: 1)))
            .whenComplete(() => _active = null);
  }

  Future<void> _synchronize() async {
    try {
      final info = await loadVersion();
      final versionName = installationEventVersionName(info);
      if (_disposed || versionName == null) {
        return;
      }
      final stored = await store.read();
      if (stored != null &&
          (stored['schema'] != 1 ||
              stored['observed'] is! Map ||
              stored['pending'] is! List ||
              (stored['pending'] as List).length > 16)) {
        throw const FormatException('Invalid installation state.');
      }
      final state =
          stored ??
          <String, dynamic>{
            'schema': 1,
            'observed': <String, dynamic>{},
            'pending': <dynamic>[],
          };
      final observed = Map<String, dynamic>.from(state['observed'] as Map);
      final pending = List<dynamic>.from(state['pending'] as List);
      final localRevision = info.installationRevision ?? '';
      final changed =
          observed['version'] != versionName ||
          observed['build'] != info.code ||
          observed['revision'] != localRevision;
      final queueFull = changed && pending.length >= 16;
      if (changed && !queueFull) {
        final hasPrevious =
            observed['version'] is String && observed['build'] is int;
        final type = !hasPrevious
            ? (existingInstallation ? 'first_observed' : 'install')
            : observed['version'] != versionName ||
                  observed['build'] != info.code
            ? 'update'
            : 'reinstall';
        final random = Random.secure();
        pending.add({
          'created_ms': now().millisecondsSinceEpoch,
          'event': <String, dynamic>{
            'schema_version': 1,
            'event_id': base64UrlEncode(
              List.generate(16, (_) => random.nextInt(256)),
            ).replaceAll('=', ''),
            'event_type': type,
            'platform': platform,
            'app_version': versionName,
            'build_number': info.code,
            if (hasPrevious) 'previous_version': observed['version'],
            if (hasPrevious) 'previous_build': observed['build'],
          },
        });
        state['observed'] = {
          'version': versionName,
          'build': info.code,
          'revision': localRevision,
        };
        state['pending'] = pending;
        // Persist the retry ID before making any request. Failed storage never
        // causes a new untracked event to be posted on every launch.
        await store.write(state);
      }
      final notBefore = state['retry_after_ms'];
      if (notBefore is int &&
          now().millisecondsSinceEpoch < notBefore &&
          notBefore - now().millisecondsSinceEpoch <=
              const Duration(minutes: 64).inMilliseconds) {
        _schedule(
          Duration(milliseconds: notBefore - now().millisecondsSinceEpoch),
        );
        return;
      }
      while (pending.isNotEmpty && !_disposed && _foreground) {
        final item = Map<String, dynamic>.from(pending.first as Map);
        final created = item['created_ms'];
        if (created is! int ||
            now().millisecondsSinceEpoch - created >
                const Duration(days: 7).inMilliseconds) {
          pending.removeAt(0);
        } else {
          await client.send(
            validatedInstallationEvent(
              Map<String, dynamic>.from(item['event'] as Map),
            ),
          );
          pending.removeAt(0);
        }
        state['pending'] = pending;
        state.remove('retry_after_ms');
        await store.write(state);
      }
      _failures = 0;
      if (queueFull) _schedule(Duration.zero);
    } catch (_) {
      // Reporting can never block startup/playback or recursively report itself.
      final delay = Duration(minutes: 1 << (_failures++).clamp(0, 6));
      try {
        final state = await store.read();
        if (state != null) {
          state['retry_after_ms'] = now().add(delay).millisecondsSinceEpoch;
          await store.write(state);
        }
      } catch (_) {
        /* Fail closed if local storage is unavailable. */
      }
      _schedule(delay);
    }
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (!_disposed && _foreground) {
      _timer = Timer(delay, () => unawaited(synchronize()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(synchronize());
    } else {
      _timer?.cancel();
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_observeLifecycle) WidgetsBinding.instance.removeObserver(this);
  }
}

final installationEventReporterProvider = Provider<void>((ref) {
  // Native release apps only; debug/test runners never contact the service.
  if (!kReleaseMode ||
      kIsWeb ||
      !const {'android', 'windows'}.contains(Platform.operatingSystem)) {
    return;
  }
  InstallationEventReporter? reporter;
  ref.listen<SetupProgressState>(setupProgressProvider, (_, setup) {
    if (!setup.loaded || reporter != null) return;
    reporter = InstallationEventReporter(
      FileInstallationEventStore(),
      BrokerInstallationEventClient(),
      loadVersion: AndroidTvBridge.instance.getAppVersion,
      platform: Platform.operatingSystem,
      existingInstallation: setup.completed,
    );
    unawaited(reporter!.synchronize());
  }, fireImmediately: true);
  ref.onDispose(() => reporter?.dispose());
});
