import 'dart:convert';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final appUpdatePromptPreferencesProvider = Provider(
  (ref) => AppUpdatePromptPreferences(ref.watch(secureStorageProvider)),
);

String updatePromptReleaseKey(AppUpdateState state) =>
    '${state.updateChannel.name}:${state.release!.tagName}:'
    '${state.release!.version}:${state.release!.androidVersionCode ?? ''}';

/// Dismissals belong to a release, not to all future updates. A snooze is
/// durable across process restarts; showing a dialog is limited to once/launch.
class AppUpdatePromptPreferences {
  AppUpdatePromptPreferences(this.storage, {DateTime Function()? now})
    : now = now ?? DateTime.now;

  static const storageKey = 'app_update_prompts_v1';
  static const reminderDelay = Duration(hours: 24);
  final FlutterSecureStorage storage;
  final DateTime Function() now;
  final _shown = <String>{};
  final _choices = <String, String>{};
  Future<void>? _loading;

  Future<void> _load() => _loading ??= () async {
    try {
      final saved = await storage.read(key: storageKey);
      if (saved == null) return;
      final decoded = jsonDecode(saved);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          if (entry.key is String && entry.value is String) {
            _choices[entry.key as String] = entry.value as String;
          }
        }
      }
    } catch (_) {
      // Storage failures must not stop launch or disable update checks.
    }
  }();

  Future<bool> shouldPrompt(String releaseKey) async {
    await _load();
    if (_shown.contains(releaseKey)) return false;
    final choice = _choices[releaseKey];
    if (choice == 'dismissed') return false;
    final until = DateTime.tryParse(choice ?? '');
    return until == null || !now().toUtc().isBefore(until);
  }

  void markShown(String releaseKey) => _shown.add(releaseKey);

  Future<void> dismiss(String releaseKey) => _save(releaseKey, 'dismissed');
  Future<void> remindLater(String releaseKey) async {
    await _save(releaseKey, now().toUtc().add(reminderDelay).toIso8601String());
    _shown.remove(releaseKey);
  }

  Future<void> _save(String releaseKey, String choice) async {
    await _load();
    _shown.add(releaseKey);
    _choices.remove(releaseKey);
    _choices[releaseKey] = choice;
    while (_choices.length > 16) {
      _choices.remove(_choices.keys.first);
    }
    try {
      await storage.write(key: storageKey, value: jsonEncode(_choices));
    } catch (_) {
      // Keep the session choice even if encrypted storage is unavailable.
    }
  }
}
