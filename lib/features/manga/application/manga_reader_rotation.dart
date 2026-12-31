import 'dart:async';
import 'package:anime_tv/features/manga/application/manga_preferences_controller.dart';
import 'package:flutter/services.dart';

/// Reader-only phone orientation lease. TV/tablet orientation stays system-owned.
/// Android 16 large-screen restrictions are respected, never bypassed.
class MangaReaderRotationLease {
  static Object? _owner;
  static Future<void> _tail = Future.value();
  final Object _token = Object();
  bool _disposed = false;
  MangaReaderRotation? _applied;
  void apply(MangaReaderRotation rotation, {required bool phone}) {
    if (_disposed) return;
    if (!phone) {
      _release();
      return;
    }
    if (_applied == rotation && identical(_owner, _token)) return;
    _applied = rotation;
    _owner = _token;
    final orientations = switch (rotation) {
      MangaReaderRotation.automatic => <DeviceOrientation>[],
      MangaReaderRotation.portrait => [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      MangaReaderRotation.landscape => [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
    };
    _tail = _tail
        .then((_) async {
          if (!_disposed && identical(_owner, _token)) {
            await SystemChrome.setPreferredOrientations(orientations);
          }
        })
        .catchError((Object _) {});
  }

  void _release() {
    _applied = null;
    if (!identical(_owner, _token)) return;
    _tail = _tail
        .then((_) async {
          if (identical(_owner, _token)) {
            _owner = null;
            // Teto's non-reader Flutter routes use the platform default orientation.
            await SystemChrome.setPreferredOrientations([]);
          }
        })
        .catchError((Object _) {});
  }

  void dispose() {
    _disposed = true;
    _release();
  }

  Future<void> get settled => _tail;
}
