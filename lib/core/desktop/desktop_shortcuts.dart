import 'dart:async';
import 'dart:convert';
import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const desktopShortcutsStorageKey = 'device_windows_keyboard_shortcuts_v1';
final desktopShortcutCaptureProvider = StateProvider<bool>((_) => false);
final windowsSearchFocusRequestProvider = StateProvider<int>((_) => 0);
final windowsNavigationFocusRequestProvider = StateProvider<int>((_) => 0);
final desktopShortcutsProvider =
    StateNotifierProvider<DesktopShortcutsController, DesktopShortcutBindings>(
      (ref) => DesktopShortcutsController(ref.watch(desktopStorageProvider)),
    );

enum DesktopShortcutAction {
  search,
  settings,
  sidebar,
  back,
  forward,
  fullscreen,
  zoomIn,
  zoomOut,
  zoomReset,
  playPause,
  playerFullscreen,
  seekBack,
  seekForward,
  volumeUp,
  volumeDown,
  mute,
  previousEpisode,
  nextEpisode,
  audio,
  subtitles,
  playbackOptions,
  skipSegment,
  picture,
  compatibilityDecoder,
}

extension DesktopShortcutActionInfo on DesktopShortcutAction {
  String get group => index < 5
      ? 'Navigation'
      : index < 9
      ? 'Display'
      : 'Playback';
  bool get playback => index >= 9;
  String get label => switch (this) {
    DesktopShortcutAction.search => 'Focus search',
    DesktopShortcutAction.settings => 'Open Settings',
    DesktopShortcutAction.sidebar => 'Focus navigation',
    DesktopShortcutAction.back => 'Go back',
    DesktopShortcutAction.forward => 'Go forward',
    DesktopShortcutAction.fullscreen => 'Window fullscreen',
    DesktopShortcutAction.zoomIn => 'Increase interface size',
    DesktopShortcutAction.zoomOut => 'Reduce interface size',
    DesktopShortcutAction.zoomReset => 'Reset interface size',
    DesktopShortcutAction.playPause => 'Pause / resume',
    DesktopShortcutAction.playerFullscreen => 'Video fullscreen',
    DesktopShortcutAction.seekBack => 'Seek backward',
    DesktopShortcutAction.seekForward => 'Seek forward',
    DesktopShortcutAction.volumeUp => 'Volume up',
    DesktopShortcutAction.volumeDown => 'Volume down',
    DesktopShortcutAction.mute => 'Mute / unmute',
    DesktopShortcutAction.previousEpisode => 'Previous episode',
    DesktopShortcutAction.nextEpisode => 'Next episode',
    DesktopShortcutAction.audio => 'Audio tracks',
    DesktopShortcutAction.subtitles => 'Subtitle tracks',
    DesktopShortcutAction.playbackOptions => 'Playback options',
    DesktopShortcutAction.skipSegment => 'Skip intro / outro',
    DesktopShortcutAction.picture => 'Cycle picture fit',
    DesktopShortcutAction.compatibilityDecoder =>
      'Enable compatibility decoder',
  };
  ShortcutChord get defaultChord => switch (this) {
    DesktopShortcutAction.search => const ShortcutChord(
      LogicalKeyboardKey.keyF,
      control: true,
    ),
    DesktopShortcutAction.settings => const ShortcutChord(
      LogicalKeyboardKey.comma,
      control: true,
    ),
    DesktopShortcutAction.sidebar => const ShortcutChord(
      LogicalKeyboardKey.keyB,
      control: true,
    ),
    DesktopShortcutAction.back => const ShortcutChord(
      LogicalKeyboardKey.arrowLeft,
      alt: true,
    ),
    DesktopShortcutAction.forward => const ShortcutChord(
      LogicalKeyboardKey.arrowRight,
      alt: true,
    ),
    DesktopShortcutAction.fullscreen => const ShortcutChord(
      LogicalKeyboardKey.f11,
    ),
    DesktopShortcutAction.zoomIn => const ShortcutChord(
      LogicalKeyboardKey.equal,
      control: true,
    ),
    DesktopShortcutAction.zoomOut => const ShortcutChord(
      LogicalKeyboardKey.minus,
      control: true,
    ),
    DesktopShortcutAction.zoomReset => const ShortcutChord(
      LogicalKeyboardKey.digit0,
      control: true,
    ),
    DesktopShortcutAction.playPause => const ShortcutChord(
      LogicalKeyboardKey.space,
    ),
    DesktopShortcutAction.playerFullscreen => const ShortcutChord(
      LogicalKeyboardKey.keyF,
    ),
    DesktopShortcutAction.seekBack => const ShortcutChord(
      LogicalKeyboardKey.arrowLeft,
    ),
    DesktopShortcutAction.seekForward => const ShortcutChord(
      LogicalKeyboardKey.arrowRight,
    ),
    DesktopShortcutAction.volumeUp => const ShortcutChord(
      LogicalKeyboardKey.arrowUp,
    ),
    DesktopShortcutAction.volumeDown => const ShortcutChord(
      LogicalKeyboardKey.arrowDown,
    ),
    DesktopShortcutAction.mute => const ShortcutChord(LogicalKeyboardKey.keyM),
    DesktopShortcutAction.previousEpisode => const ShortcutChord(
      LogicalKeyboardKey.pageUp,
    ),
    DesktopShortcutAction.nextEpisode => const ShortcutChord(
      LogicalKeyboardKey.pageDown,
    ),
    DesktopShortcutAction.audio => const ShortcutChord(LogicalKeyboardKey.keyA),
    DesktopShortcutAction.subtitles => const ShortcutChord(
      LogicalKeyboardKey.keyS,
    ),
    DesktopShortcutAction.playbackOptions => const ShortcutChord(
      LogicalKeyboardKey.keyO,
    ),
    DesktopShortcutAction.skipSegment => const ShortcutChord(
      LogicalKeyboardKey.keyI,
    ),
    DesktopShortcutAction.picture => const ShortcutChord(
      LogicalKeyboardKey.keyP,
    ),
    DesktopShortcutAction.compatibilityDecoder => const ShortcutChord(
      LogicalKeyboardKey.keyC,
    ),
  };
}

@immutable
class ShortcutChord {
  const ShortcutChord(
    this.key, {
    this.control = false,
    this.alt = false,
    this.shift = false,
  });
  final LogicalKeyboardKey key;
  final bool control, alt, shift;
  static LogicalKeyboardKey canonicalKey(LogicalKeyboardKey key) =>
      switch (key) {
        LogicalKeyboardKey.add ||
        LogicalKeyboardKey.numpadAdd => LogicalKeyboardKey.equal,
        LogicalKeyboardKey.numpadSubtract => LogicalKeyboardKey.minus,
        LogicalKeyboardKey.numpad0 => LogicalKeyboardKey.digit0,
        _ => key,
      };
  ShortcutChord get canonical {
    final normalized = canonicalKey(key);
    return ShortcutChord(
      normalized,
      control: control,
      alt: alt,
      shift: normalized == LogicalKeyboardKey.equal && control ? false : shift,
    );
  }

  static ShortcutChord? fromEvent(KeyEvent event) {
    if (event.deviceType == KeyEventDeviceType.gamepad ||
        _modifiers.contains(event.logicalKey)) {
      return null;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isMetaPressed) return null;
    return ShortcutChord(
      event.logicalKey,
      control: keys.isControlPressed,
      alt: keys.isAltPressed,
      shift: keys.isShiftPressed,
    ).canonical;
  }

  bool matches(KeyEvent event) => fromEvent(event) == canonical;
  SingleActivator get activator =>
      SingleActivator(key, control: control, alt: alt, shift: shift);
  String get label {
    final name = switch (key) {
      LogicalKeyboardKey.equal => '+',
      LogicalKeyboardKey.space => 'Space',
      LogicalKeyboardKey.arrowLeft => 'Left',
      LogicalKeyboardKey.arrowRight => 'Right',
      LogicalKeyboardKey.arrowUp => 'Up',
      LogicalKeyboardKey.arrowDown => 'Down',
      _ => key.keyLabel,
    };
    return [
      if (control) 'Ctrl',
      if (alt) 'Alt',
      if (shift) 'Shift',
      name,
    ].join(' + ');
  }

  Map<String, Object> toJson() => {
    'key': key.keyId,
    'control': control,
    'alt': alt,
    'shift': shift,
  };
  static ShortcutChord? fromJson(Object? value) {
    if (value is! Map || value['key'] is! int) return null;
    final key = LogicalKeyboardKey.findKeyByKeyId(value['key'] as int);
    if (key == null || _modifiers.contains(key)) return null;
    return ShortcutChord(
      key,
      control: value['control'] == true,
      alt: value['alt'] == true,
      shift: value['shift'] == true,
    ).canonical;
  }

  @override
  bool operator ==(Object other) =>
      other is ShortcutChord &&
      key == other.key &&
      control == other.control &&
      alt == other.alt &&
      shift == other.shift;
  @override
  int get hashCode => Object.hash(key, control, alt, shift);
}

const _modifiers = [
  LogicalKeyboardKey.controlLeft,
  LogicalKeyboardKey.controlRight,
  LogicalKeyboardKey.shiftLeft,
  LogicalKeyboardKey.shiftRight,
  LogicalKeyboardKey.altLeft,
  LogicalKeyboardKey.altRight,
  LogicalKeyboardKey.metaLeft,
  LogicalKeyboardKey.metaRight,
];

String? shortcutValidationProblem(
  DesktopShortcutAction action,
  ShortcutChord chord,
) {
  final key = chord.key;
  if (_modifiers.contains(key) ||
      const [
        LogicalKeyboardKey.escape,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.backspace,
        LogicalKeyboardKey.delete,
        LogicalKeyboardKey.meta,
        LogicalKeyboardKey.metaLeft,
        LogicalKeyboardKey.metaRight,
      ].contains(key)) {
    return 'That key is reserved for navigation or text editing.';
  }
  if (chord.alt &&
          const [
            LogicalKeyboardKey.f4,
            LogicalKeyboardKey.space,
          ].contains(key) ||
      chord.control &&
          !chord.alt &&
          const [
            LogicalKeyboardKey.keyA,
            LogicalKeyboardKey.keyC,
            LogicalKeyboardKey.keyV,
            LogicalKeyboardKey.keyX,
            LogicalKeyboardKey.keyZ,
            LogicalKeyboardKey.keyY,
          ].contains(key)) {
    return 'That shortcut is reserved by Windows or text editing.';
  }
  final functionKey =
      key.keyId >= LogicalKeyboardKey.f1.keyId &&
      key.keyId <= LogicalKeyboardKey.f24.keyId;
  if (!action.playback && !chord.control && !chord.alt && !functionKey) {
    return 'Use Ctrl, Alt or a function key for this action.';
  }
  return null;
}

@immutable
class DesktopShortcutBindings {
  DesktopShortcutBindings({
    Map<DesktopShortcutAction, ShortcutChord?>? chords,
    this.loaded = false,
  }) : chords = Map.unmodifiable(
         chords ??
             {for (final a in DesktopShortcutAction.values) a: a.defaultChord},
       );
  final Map<DesktopShortcutAction, ShortcutChord?> chords;
  final bool loaded;
  ShortcutChord? operator [](DesktopShortcutAction action) => chords[action];
  bool matches(DesktopShortcutAction action, KeyEvent event) =>
      chords[action]?.matches(event) ?? false;
  DesktopShortcutAction? conflict(
    DesktopShortcutAction action,
    ShortcutChord chord,
  ) {
    for (final entry in chords.entries) {
      if (entry.key != action && entry.value == chord.canonical) {
        return entry.key;
      }
    }
    return null;
  }
}

class ShortcutConflict implements Exception {
  const ShortcutConflict(this.action);
  final DesktopShortcutAction action;
}

class DesktopShortcutsController
    extends StateNotifier<DesktopShortcutBindings> {
  DesktopShortcutsController(this.storage) : super(DesktopShortcutBindings()) {
    if (PlatformCapabilities.windows) unawaited(load());
  }
  final FlutterSecureStorage storage;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    var values = {
      for (final a in DesktopShortcutAction.values)
        a: a.defaultChord as ShortcutChord?,
    };
    try {
      final raw = await storage.read(key: desktopShortcutsStorageKey);
      final json = raw == null ? null : jsonDecode(raw);
      if (json is Map && json['schema'] == 1 && json['bindings'] is Map) {
        final saved = json['bindings'] as Map;
        for (final action in DesktopShortcutAction.values) {
          if (!saved.containsKey(action.name)) continue;
          if (saved[action.name] == null) {
            values[action] = null;
            continue;
          }
          final chord = ShortcutChord.fromJson(saved[action.name]);
          if (chord != null &&
              shortcutValidationProblem(action, chord) == null) {
            values[action] = chord;
          }
        }
        final assigned = values.values.whereType<ShortcutChord>().toList();
        if (assigned.toSet().length != assigned.length) {
          values = {
            for (final a in DesktopShortcutAction.values) a: a.defaultChord,
          };
        }
      }
    } catch (_) {
      /* Corrupted/unavailable settings keep safe defaults. */
    }
    if (mounted) state = DesktopShortcutBindings(chords: values, loaded: true);
  }

  Future<void> rebind(
    DesktopShortcutAction action,
    ShortcutChord? chord,
  ) async {
    await load();
    if (!mounted) return;
    final next = chord?.canonical;
    if (next != null) {
      final problem = shortcutValidationProblem(action, next);
      if (problem != null) throw ArgumentError(problem);
      final conflict = state.conflict(action, next);
      if (conflict != null) throw ShortcutConflict(conflict);
    }
    await _persist(
      DesktopShortcutBindings(
        chords: {...state.chords, action: next},
        loaded: true,
      ),
    );
  }

  Future<void> resetAll() async {
    await load();
    if (mounted) await _persist(DesktopShortcutBindings(loaded: true));
  }

  Future<void> _persist(DesktopShortcutBindings next) async {
    final previous = state;
    state = next;
    final write = _writes
        .catchError((Object _) {})
        .then(
          (_) => storage.write(
            key: desktopShortcutsStorageKey,
            value: jsonEncode({
              'schema': 1,
              'bindings': {
                for (final e in next.chords.entries)
                  e.key.name: e.value?.toJson(),
              },
            }),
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
}

/// Input-only policy; tests and non-Windows surfaces retain default bindings.
class DesktopShortcutScope extends InheritedWidget {
  const DesktopShortcutScope({
    required this.bindings,
    required this.capturing,
    required super.child,
    super.key,
  });
  final DesktopShortcutBindings bindings;
  final bool capturing;
  static DesktopShortcutBindings bindingsOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DesktopShortcutScope>()
          ?.bindings ??
      DesktopShortcutBindings();
  static bool isCapturing(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<DesktopShortcutScope>()
          ?.capturing ??
      false;
  @override
  bool updateShouldNotify(DesktopShortcutScope oldWidget) =>
      bindings != oldWidget.bindings || capturing != oldWidget.capturing;
}

String desktopPlaybackShortcutHint(DesktopShortcutBindings bindings) => [
  if (bindings[DesktopShortcutAction.playPause] case final chord?)
    '${chord.label} pause',
  if (bindings[DesktopShortcutAction.seekBack] case final chord?)
    '${chord.label} back',
  if (bindings[DesktopShortcutAction.seekForward] case final chord?)
    '${chord.label} forward',
  if (bindings[DesktopShortcutAction.playerFullscreen] case final chord?)
    '${chord.label} fullscreen',
].join('  |  ');
