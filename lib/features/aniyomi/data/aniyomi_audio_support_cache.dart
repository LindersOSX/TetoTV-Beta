import 'dart:convert';

import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-local, advisory-only results bound to the exact approved APK/signer.
/// This key is not a portable trust approval and contains no media or logins.
class AniyomiAudioSupportCache {
  AniyomiAudioSupportCache(this.storage, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const storageKey = 'aniyomi_source_audio_support_v1';
  final FlutterSecureStorage storage;
  final DateTime Function() _now;
  final _values = <String, (SourceAudioSupport, int)>{};
  Future<void>? _loading;
  Future<void> _saveTail = Future<void>.value();

  static String? identity(Map<String, dynamic> approval, String sourceId) {
    final id = approval['extensionId'];
    final apk = approval['apkSha256'];
    final signer = approval['certificateSha256'];
    if (approval['kind'] != 'anime' ||
        id is! String ||
        id.length > 240 ||
        !id.startsWith('aniyomi:anime:') ||
        apk is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(apk) ||
        signer is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(signer) ||
        !RegExp(r'^-?[0-9]{1,20}$').hasMatch(sourceId)) {
      return null;
    }
    return jsonEncode([id, apk, signer, sourceId]);
  }

  Future<void> _load() => _loading ??= () async {
    try {
      final raw = await storage.read(key: storageKey);
      if (raw == null || raw.length > 512 * 1024) return;
      final data = jsonDecode(raw);
      if (data is! Map || data.length > 1024) return;
      for (final entry in data.entries) {
        if (entry.key is! String ||
            (entry.key as String).length > 512 ||
            entry.value is! List) {
          continue;
        }
        final row = entry.value as List;
        if (row.length != 2 || row[1] is! int) continue;
        final support = SourceAudioSupport.values
            .where((value) => value.name == row[0])
            .firstOrNull;
        if (support != null) {
          _values[entry.key as String] = (support, row[1] as int);
        }
      }
    } catch (_) {
      /* Optional metadata must never prevent source use. */
    }
  }();

  Future<SourceAudioSupport?> read(String identity) async {
    await _load();
    final value = _values[identity];
    if (value == null) return null;
    final age = _now().millisecondsSinceEpoch - value.$2;
    final lifetime = value.$1 == SourceAudioSupport.notReported
        ? const Duration(days: 1)
        : const Duration(days: 7);
    if (age < 0 || age > lifetime.inMilliseconds) return null;
    return value.$1;
  }

  Future<void> write(String identity, SourceAudioSupport support) async {
    await _load();
    _values.remove(identity);
    while (_values.length >= 1024) {
      _values.remove(_values.keys.first);
    }
    _values[identity] = (support, _now().millisecondsSinceEpoch);
    final save = _saveTail.then((_) async {
      try {
        await storage.write(
          key: storageKey,
          value: jsonEncode({
            for (final entry in _values.entries)
              entry.key: [entry.value.$1.name, entry.value.$2],
          }),
        );
      } catch (_) {
        /* Badge persistence is never an installation requirement. */
      }
    });
    _saveTail = save;
    await save;
  }
}
