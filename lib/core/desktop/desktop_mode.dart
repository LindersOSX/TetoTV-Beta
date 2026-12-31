import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// Intentionally absent from portableSettingsKeys: layout belongs to this PC,
// not the Android/TV device which supplied an imported configuration.
const desktopPreferencesStorageKey = 'device_windows_desktop_preferences_v1';
final desktopStorageProvider = Provider((_) => const FlutterSecureStorage());
final desktopPreferencesProvider =
    StateNotifierProvider<DesktopPreferencesController, DesktopPreferences>(
      (ref) => DesktopPreferencesController(ref.watch(desktopStorageProvider)),
    );
final windowsUiScaleProvider = Provider<double>(
  (ref) => PlatformCapabilities.windows
      ? ref.watch(desktopPreferencesProvider).uiScale
      : 1,
);
const desktopUiScaleSteps = [.75, .8, .9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];
double _safeUiScale(Object? value) =>
    value is num && value.isFinite && value >= .75 && value <= 2
    ? value.toDouble()
    : 1;

@immutable
class DesktopPreferences {
  const DesktopPreferences({
    this.tvMode = true,
    this.sidebarCollapsed = false,
    this.posterSize = 150,
    this.uiScale = 1,
    this.loaded = false,
    this.closeToTray = false,
  });
  // Keep the legacy fields in the stored record for compatibility. They no
  // longer select a layout.
  final bool tvMode;
  final bool sidebarCollapsed;
  final int posterSize;
  final double uiScale;
  final bool loaded;
  final bool closeToTray;
  DesktopPreferences copyWith({
    bool? tvMode,
    bool? sidebarCollapsed,
    int? posterSize,
    double? uiScale,
    bool? loaded,
    bool? closeToTray,
  }) => DesktopPreferences(
    tvMode: tvMode ?? this.tvMode,
    sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
    posterSize: posterSize ?? this.posterSize,
    uiScale: uiScale ?? this.uiScale,
    loaded: loaded ?? this.loaded,
    closeToTray: closeToTray ?? this.closeToTray,
  );
  Map<String, Object> toJson() => {
    'tvMode': tvMode,
    'sidebarCollapsed': sidebarCollapsed,
    'posterSize': posterSize,
    'uiScale': uiScale,
    'closeToTray': closeToTray,
  };
}

class DesktopPreferencesController extends StateNotifier<DesktopPreferences> {
  DesktopPreferencesController(this.storage)
    : super(const DesktopPreferences()) {
    if (PlatformCapabilities.windows) unawaited(load());
  }
  final FlutterSecureStorage storage;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> _zoomChanges = Future.value();
  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      final raw = await storage.read(key: desktopPreferencesStorageKey);
      final value = raw == null ? null : jsonDecode(raw);
      if (!mounted) return;
      if (value is Map) {
        state = DesktopPreferences(
          tvMode: true,
          closeToTray: value['closeToTray'] == true,
          sidebarCollapsed: value['sidebarCollapsed'] == true,
          uiScale: _safeUiScale(value['uiScale']),
          posterSize: const [120, 150, 180].contains(value['posterSize'])
              ? value['posterSize'] as int
              : 150,
          loaded: true,
        );
      } else {
        state = state.copyWith(loaded: true);
      }
    } catch (_) {
      if (mounted) state = state.copyWith(loaded: true);
    }
  }

  Future<void> update({
    bool? tvMode,
    bool? sidebarCollapsed,
    int? posterSize,
    double? uiScale,
    bool? closeToTray,
  }) async {
    await load();
    if (!mounted) return;
    final previous = state;
    final next = state.copyWith(
      tvMode: tvMode,
      closeToTray: closeToTray,
      sidebarCollapsed: sidebarCollapsed,
      uiScale: uiScale == null ? null : _safeUiScale(uiScale),
      posterSize: const [120, 150, 180].contains(posterSize)
          ? posterSize
          : null,
    );
    state = next;
    // Serialize writes; a quick second click cannot persist an older value last.
    final write = _writes
        .catchError((Object _) {})
        .then(
          (_) => storage.write(
            key: desktopPreferencesStorageKey,
            value: jsonEncode(next.toJson()),
          ),
        );
    _writes = write;
    try {
      await write;
    } catch (_) {
      if (mounted && identical(state, next)) state = previous;
      rethrow;
    }
  }

  Future<void> changeUiScale(int direction) {
    final change = _zoomChanges.catchError((Object _) {}).then((_) async {
      await load();
      if (!mounted) return;
      final current = state.uiScale;
      final next = direction == 0
          ? 1.0
          : direction > 0
          ? desktopUiScaleSteps.where((s) => s > current + .001).firstOrNull
          : desktopUiScaleSteps.reversed
                .where((s) => s < current - .001)
                .firstOrNull;
      if (next != null) await update(uiScale: next);
    });
    _zoomChanges = change;
    return change;
  }
}

/// Opt-in compact interactions inside specific Windows panels and dialogs.
/// This does not change the app's TV-first navigation or catalog layout.
class DesktopInteractionScope extends InheritedWidget {
  const DesktopInteractionScope({
    required this.enabled,
    required super.child,
    super.key,
  });
  final bool enabled;
  static bool enabledOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DesktopInteractionScope>()
          ?.enabled ??
      false;
  @override
  bool updateShouldNotify(DesktopInteractionScope oldWidget) =>
      enabled != oldWidget.enabled;
}
