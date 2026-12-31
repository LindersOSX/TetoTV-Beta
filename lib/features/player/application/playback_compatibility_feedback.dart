import 'dart:convert';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final playbackCompatibilityFeedbackProvider =
    Provider<PlaybackCompatibilityFeedback>((ref) {
      return PlaybackCompatibilityFeedback(ref.watch(secureStorageProvider));
    });

/// Local, expiring soft ranking feedback, scoped to the device and player.
/// Stores only coarse format keys and times, never titles, URLs or accounts.
/// Manual selection remains available, including otherwise healthy 4K files.
class PlaybackCompatibilityFeedback {
  PlaybackCompatibilityFeedback(this.storage, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;

  final FlutterSecureStorage storage;
  final DateTime Function() clock;
  Future<void> _writeQueue = Future<void>.value();
  static const retention = Duration(hours: 24);

  String _storageKey(String deviceKey, String engine) =>
      'playback_format_feedback_v1_${sha256.convert(utf8.encode(deviceKey))}_$engine';

  Future<Map<String, int>> _entries(String deviceKey, String engine) async {
    if (!const {'mpv', 'media3'}.contains(engine)) return {};
    final raw = await storage
        .read(key: _storageKey(deviceKey, engine))
        .timeout(const Duration(seconds: 2));
    if (raw == null || raw.length > 16384) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded.length > 64) return {};
      final now = clock().millisecondsSinceEpoch;
      return {
        for (final entry in decoded.entries)
          if (entry.key is String &&
              RegExp(
                r'^format:[a-z0-9:/_-]{1,120}$',
              ).hasMatch(entry.key as String) &&
              entry.value is int &&
              entry.value <= now &&
              now - entry.value < retention.inMilliseconds)
            entry.key as String: entry.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, int>> failureCounts(
    String deviceKey,
    String engine,
  ) async {
    try {
      return {
        for (final key in (await _entries(deviceKey, engine)).keys) key: 1,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> recordFailure({
    required String deviceKey,
    required String engine,
    required ReleaseCandidate release,
  }) {
    final key = releasePlaybackFormatKey(release);
    if (key == null || !const {'mpv', 'media3'}.contains(engine)) {
      return Future<void>.value();
    }
    final operation = _writeQueue.then((_) async {
      try {
        final entries = await _entries(deviceKey, engine);
        entries.remove(key);
        entries[key] = clock().millisecondsSinceEpoch;
        final ordered = entries.entries.toList()
          ..sort((left, right) => right.value.compareTo(left.value));
        await storage
            .write(
              key: _storageKey(deviceKey, engine),
              value: jsonEncode(Map.fromEntries(ordered.take(64))),
            )
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        // Optional learning cannot prevent playback or recovery.
      }
    });
    _writeQueue = operation;
    return operation;
  }
}
