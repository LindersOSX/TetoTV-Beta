import 'dart:async';
import 'dart:ui' as ui;

import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

enum GamepadAction {
  up,
  down,
  left,
  right,
  select,
  back,
  menu,
  captions,
  rewind,
  forward,
  playPause;

  bool get directional => index < 4;
  LogicalKeyboardKey get key => switch (this) {
    up => LogicalKeyboardKey.arrowUp,
    down => LogicalKeyboardKey.arrowDown,
    left => LogicalKeyboardKey.arrowLeft,
    right => LogicalKeyboardKey.arrowRight,
    select => LogicalKeyboardKey.enter,
    back => LogicalKeyboardKey.escape,
    menu => LogicalKeyboardKey.contextMenu,
    captions => LogicalKeyboardKey.keyS,
    rewind => LogicalKeyboardKey.mediaRewind,
    forward => LogicalKeyboardKey.mediaFastForward,
    playPause => LogicalKeyboardKey.keyK,
  };
}

class GamepadSample {
  const GamepadSample({
    required this.id,
    required this.family,
    this.buttons = 0,
    this.x = 0,
    this.y = 0,
  });
  final int id;
  final String family;
  final int buttons;
  final int x;
  final int y;

  static GamepadSample? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final family = raw['family'];
    final buttons = raw['buttons'];
    final x = raw['x'];
    final y = raw['y'];
    if (id is! int ||
        id <= 0 ||
        id > 0xffffffff ||
        !const {'xbox', 'playstation', 'switch', 'standard'}.contains(family) ||
        buttons is! int ||
        buttons < 0 ||
        buttons > 0x7fff ||
        x is! int ||
        x < -32768 ||
        x > 32767 ||
        y is! int ||
        y < -32768 ||
        y > 32767) {
      return null;
    }
    return GamepadSample(
      id: id,
      family: family as String,
      buttons: buttons,
      x: x,
      y: y,
    );
  }
}

enum GamepadKeyPhase { down, repeat, up }

typedef GamepadKeySink =
    void Function(GamepadAction action, GamepadKeyPhase phase);

/// Deterministic input state, independent of the Windows transport. Multiple
/// controllers share one navigation stream; reconnect/focus changes require a
/// neutral controller before accepting input. No Select/Back auto-repeat.
class GamepadInputController {
  GamepadInputController(this.emit);
  final GamepadKeySink emit;
  final _armed = <int>{};
  final _stick = <int, GamepadAction>{};
  Set<GamepadAction> _held = {};
  final _repeatAt = <GamepadAction, Duration>{};

  void reset() {
    for (final action in _held.where((action) => action.directional)) {
      emit(action, GamepadKeyPhase.up);
    }
    _held = {};
    _armed.clear();
    _stick.clear();
    _repeatAt.clear();
  }

  void update(
    List<GamepadSample> samples, {
    required bool foreground,
    required Duration now,
  }) {
    if (!foreground) {
      reset();
      return;
    }
    final ids = samples.map((sample) => sample.id).toSet();
    _armed.removeWhere((id) => !ids.contains(id));
    _stick.removeWhere((id, _) => !ids.contains(id));
    final actions = <GamepadAction>{};
    for (final sample in samples.take(8)) {
      if (!_armed.contains(sample.id)) {
        if (sample.buttons == 0 &&
            sample.x.abs() < 8000 &&
            sample.y.abs() < 8000) {
          _armed.add(sample.id);
        }
        continue;
      }
      bool button(int index) => (sample.buttons & (1 << index)) != 0;
      final nintendo = sample.family == 'switch';
      if (button(nintendo ? 1 : 0)) actions.add(GamepadAction.select);
      if (button(nintendo ? 0 : 1)) actions.add(GamepadAction.back);
      if (button(3) || button(4) || button(6)) actions.add(GamepadAction.menu);
      if (button(2)) actions.add(GamepadAction.captions);
      if (button(8)) actions.add(GamepadAction.playPause);
      if (button(9)) actions.add(GamepadAction.rewind);
      if (button(10)) actions.add(GamepadAction.forward);
      GamepadAction? direction;
      if (button(11) != button(12)) {
        direction = button(11) ? GamepadAction.up : GamepadAction.down;
      } else if (button(13) != button(14)) {
        direction = button(13) ? GamepadAction.left : GamepadAction.right;
      } else {
        final previous = _stick[sample.id];
        final threshold = previous != null ? 8000 : 11000;
        if (sample.x.abs() >= threshold || sample.y.abs() >= threshold) {
          direction = sample.x.abs() > sample.y.abs()
              ? (sample.x < 0 ? GamepadAction.left : GamepadAction.right)
              : (sample.y < 0 ? GamepadAction.up : GamepadAction.down);
        }
      }
      if (direction != null) {
        actions.add(direction);
        _stick[sample.id] = direction;
      } else {
        _stick.remove(sample.id);
      }
    }
    // Opposing controllers must not make focus oscillate.
    for (final pair in [
      [GamepadAction.up, GamepadAction.down],
      [GamepadAction.left, GamepadAction.right],
    ]) {
      if (actions.containsAll(pair)) actions.removeAll(pair);
    }
    for (final released in _held.difference(actions)) {
      if (released.directional) emit(released, GamepadKeyPhase.up);
      _repeatAt.remove(released);
    }
    for (final action in actions) {
      if (!_held.contains(action)) {
        emit(action, GamepadKeyPhase.down);
        if (action.directional) {
          _repeatAt[action] = now + const Duration(milliseconds: 400);
        } else {
          // Pulse non-navigation controls once. Holding Select across a route
          // change cannot click through, and unplugging never activates it.
          emit(action, GamepadKeyPhase.up);
        }
      } else if (action.directional && now >= _repeatAt[action]!) {
        emit(action, GamepadKeyPhase.repeat);
        _repeatAt[action] = now + const Duration(milliseconds: 120);
      }
    }
    _held = actions;
  }
}

/// App-local key delivery, not OS SendInput. The SDL snapshot is foreground-
/// checked natively, and all held navigation releases on pause/disconnect.
class WindowsGamepadScope extends StatefulWidget {
  const WindowsGamepadScope({required this.child, super.key});
  final Widget child;
  @override
  State<WindowsGamepadScope> createState() => _WindowsGamepadScopeState();
}

class _WindowsGamepadScopeState extends State<WindowsGamepadScope>
    with WidgetsBindingObserver {
  late final _input = GamepadInputController(_dispatch);
  final _clock = Stopwatch()..start();
  Timer? _timer;
  bool _polling = false;
  bool _active = true;
  FocusHighlightStrategy? _previousHighlight;

  @override
  void initState() {
    super.initState();
    if (!PlatformCapabilities.windows) return;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointerInput);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => unawaited(_poll()),
    );
  }

  void _dispatch(GamepadAction action, GamepadKeyPhase phase) {
    // Private HID usages keep controller releases separate from real keyboard
    // Arrow/Enter presses, even when both devices are used at the same time.
    final physical = PhysicalKeyboardKey(0xff000001 + action.index);
    final keyboard = HardwareKeyboard.instance;
    if (phase != GamepadKeyPhase.down &&
        !keyboard.physicalKeysPressed.contains(physical)) {
      return;
    }
    final event = switch (phase) {
      GamepadKeyPhase.down => KeyDownEvent(
        physicalKey: physical,
        logicalKey: action.key,
        timeStamp: _clock.elapsed,
        deviceType: ui.KeyEventDeviceType.gamepad,
      ),
      GamepadKeyPhase.repeat => KeyRepeatEvent(
        physicalKey: physical,
        logicalKey: action.key,
        timeStamp: _clock.elapsed,
        deviceType: ui.KeyEventDeviceType.gamepad,
      ),
      GamepadKeyPhase.up => KeyUpEvent(
        physicalKey: physical,
        logicalKey: action.key,
        timeStamp: _clock.elapsed,
        deviceType: ui.KeyEventDeviceType.gamepad,
      ),
    };
    // Select retains the existing app's focus highlight, while keyboard/mouse
    // behavior remains unchanged on Android and Windows.
    _previousHighlight ??= FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    final handled = keyboard.handleKeyEvent(event);
    if (!handled) {
      // Flutter 3.44 still delivers Focus/Shortcuts via KeyMessage separately
      // from HardwareKeyboard. Keep this compatibility adapter here until the
      // framework finishes that migration; never use OS-wide key injection.
      final dispatch =
          // ignore: deprecated_member_use
          ServicesBinding.instance.keyEventManager.keyMessageHandler;
      // ignore: deprecated_member_use
      dispatch?.call(KeyMessage([event], null));
    }
  }

  void _pointerInput(PointerEvent event) {
    if (event is PointerHoverEvent || event is PointerDownEvent) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
    }
  }

  Future<void> _poll() async {
    if (_polling || !_active || !mounted) return;
    _polling = true;
    try {
      final raw = await WindowsDesktopBridge.channel
          .invokeMapMethod<String, Object?>('pollGamepads');
      if (!mounted || !_active) return;
      final values = raw?['controllers'];
      if (raw?['available'] != true || values is! List || values.length > 8) {
        _input.reset();
        return;
      }
      final samples = values.map(GamepadSample.parse).toList();
      if (samples.any((sample) => sample == null)) {
        _input.reset();
        return;
      }
      _input.update(
        samples.cast<GamepadSample>(),
        foreground: raw?['foreground'] == true,
        now: _clock.elapsed,
      );
    } catch (_) {
      // Missing/disconnected controllers never interrupt playback or pairing.
      _input.reset();
    } finally {
      _polling = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) _input.reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (PlatformCapabilities.windows) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointerInput);
    }
    WidgetsBinding.instance.removeObserver(this);
    _input.reset();
    if (_previousHighlight case final previous?) {
      FocusManager.instance.highlightStrategy = previous;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
