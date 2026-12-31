import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/tv/interaction_sound_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class _TvSecondaryActivateIntent extends Intent {
  const _TvSecondaryActivateIntent();
}

class TvFocusable extends StatefulWidget {
  const TvFocusable({
    required this.child,
    required this.onPressed,
    this.autofocus = false,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(TetoBoxStyle.radius),
    ),
    this.focusScale = 1.015,
    this.animateFocus = true,
    this.showFocusContrastKeyline = true,
    this.showFocusRing = true,
    this.focusRingOutside = false,
    this.enabled = true,
    this.focusNode,
    this.onFocusChanged,
    this.onLongPress,
    this.onKeyEvent,
    super.key,
  });

  final Widget child;
  final VoidCallback onPressed;
  final bool autofocus;
  final BorderRadius borderRadius;
  final double focusScale;

  /// Dense input grids can paint focus immediately without scaling or tweening.
  /// Ordinary app controls retain the shared focus animation by default.
  final bool animateFocus;

  /// Keeps the dark contrast keyline used around ordinary TV controls.
  ///
  /// Artwork-led controls such as the profile avatar can disable it so their
  /// theme-colored ring flows directly into the focus glow.
  final bool showFocusContrastKeyline;
  final bool showFocusRing;

  /// Artwork can keep its full visible area by painting the focus ring just
  /// outside its bounds. Ordinary controls retain the existing inset ring.
  final bool focusRingOutside;

  /// Whether activation, pointer feedback, and actionable semantics are on.
  ///
  /// Disabled controls can remain focusable when their parent needs D-pad
  /// traversal for reading or scrolling, but they never click or invoke an
  /// empty action.
  final bool enabled;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocusChanged;
  final VoidCallback? onLongPress;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  static const _remoteHoldThreshold = Duration(milliseconds: 650);
  static const _remoteReleaseDebounce = Duration(milliseconds: 180);

  late final FocusNode _fallbackFocusNode;
  bool _hovered = false;
  bool _pressed = false;
  bool _showKeyboardFocus = false;
  bool _navigationSoundsEnabled = true;
  bool _clickSoundsEnabled = true;
  PhysicalKeyboardKey? _remotePressPhysicalKey;
  Timer? _holdTimer;
  Timer? _remoteReleaseTimer;
  bool _holdEligible = false;
  bool _holdEligibleAtRelease = false;

  FocusNode get _focusNode => widget.focusNode ?? _fallbackFocusNode;

  void _activate(VoidCallback? action) {
    if (!widget.enabled || action == null) return;
    if (_clickSoundsEnabled) {
      unawaited(SystemSound.play(SystemSoundType.click));
    }
    if (PlatformCapabilities.windows) {
      TetoMenuAnchor.activate(context, action);
    } else {
      action();
    }
  }

  @override
  void initState() {
    super.initState();
    _fallbackFocusNode = FocusNode(debugLabel: 'TV mouse/D-pad control');
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _remoteReleaseTimer?.cancel();
    _fallbackFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final soundScope = InteractionSoundScope.maybeOf(context);
    _navigationSoundsEnabled = soundScope?.navigationEnabled ?? true;
    _clickSoundsEnabled = soundScope?.clickEnabled ?? true;
  }

  KeyEventResult _handleRemoteActivation(FocusNode node, KeyEvent event) {
    final customResult = widget.onKeyEvent?.call(node, event);
    if (customResult == KeyEventResult.handled) {
      return KeyEventResult.handled;
    }
    final isActivationKey =
        event.logicalKey == LogicalKeyboardKey.select ||
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter ||
        event.logicalKey == LogicalKeyboardKey.gameButtonA ||
        _remotePressPhysicalKey == event.physicalKey;
    if (!isActivationKey) {
      return KeyEventResult.ignored;
    }
    // Press-only controls still use Flutter's standard ActivateIntent. Their
    // key event must bubble to Shortcuts, but the visual press can track the
    // same remote down/up pair without changing when activation fires.
    if (widget.onLongPress == null) {
      if (widget.enabled && event is KeyDownEvent) _handlePress(true);
      if (event is KeyUpEvent) _handlePress(false);
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      // Chromecast/Google TV firmware can report held DPAD_CENTER packets as
      // additional KeyDownEvents or rapid Down/Up pairs instead of repeat
      // events. A Down arriving inside the quiet-release window belongs to
      // the original physical hold, so keep its original hold timer running.
      if (_remotePressPhysicalKey == event.physicalKey) {
        _remoteReleaseTimer?.cancel();
        _remoteReleaseTimer = null;
        return KeyEventResult.handled;
      }
      _clearRemotePressState();
      _remotePressPhysicalKey = event.physicalKey;
      _handlePress(true);
      _holdTimer = Timer(_remoteHoldThreshold, () => _holdEligible = true);
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyUpEvent) {
      final pressedKey = _remotePressPhysicalKey;
      if (pressedKey != event.physicalKey) {
        return KeyEventResult.handled;
      }
      // Do not activate immediately. Some Chromecast/Google TV firmware sends
      // a synthetic Up between every held packet. A brief quiet period lets a
      // following Down rejoin the same press and prevents click-through into
      // a dialog opened by the eventual long-press action.
      _holdEligibleAtRelease = _holdEligible;
      _remoteReleaseTimer?.cancel();
      _remoteReleaseTimer = Timer(_remoteReleaseDebounce, _completeRemotePress);
      return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  void _completeRemotePress() {
    if (_remotePressPhysicalKey == null) return;
    final longPress = _holdEligibleAtRelease;
    _clearRemotePressState();
    if (!mounted) return;
    _handlePress(false);
    _activate(
      longPress && widget.onLongPress != null
          ? widget.onLongPress
          : widget.onPressed,
    );
  }

  void _clearRemotePressState() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _remoteReleaseTimer?.cancel();
    _remoteReleaseTimer = null;
    _remotePressPhysicalKey = null;
    _holdEligible = false;
    _holdEligibleAtRelease = false;
  }

  void _handleFocus(bool focused) {
    if (!focused) {
      _clearRemotePressState();
      _pressed = false;
      // A stationary pointer must not leave a second control highlighted
      // after D-pad navigation transfers focus. Pointer movement can select
      // this control again through the normal hover callback.
      _hovered = false;
    }
    setState(() {});
    widget.onFocusChanged?.call(focused);
    if (focused) {
      if (_navigationSoundsEnabled && _directionalKeyIsPressed()) {
        unawaited(SystemSound.play(SystemSoundType.click));
      }
      // DirectionalFocusTraversalPolicy reveals the selected control itself.
      // Starting another animation here used to recenter already-visible
      // controls and changed the geometry beneath the next D-pad event.
    }
  }

  bool _directionalKeyIsPressed() {
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    return pressed.contains(LogicalKeyboardKey.arrowLeft) ||
        pressed.contains(LogicalKeyboardKey.arrowRight) ||
        pressed.contains(LogicalKeyboardKey.arrowUp) ||
        pressed.contains(LogicalKeyboardKey.arrowDown);
  }

  void _handleHover(bool hovering) {
    if (_hovered != hovering) setState(() => _hovered = hovering);
    if (hovering &&
        !PlatformCapabilities.windows &&
        !DesktopInteractionScope.enabledOf(context)) {
      _focusNode.requestFocus();
    }
  }

  void _handlePress(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    // Mouse behavior belongs to the platform, not the retired desktop layout.
    // Windows retains TV browsing without mouse hover stealing D-pad focus.
    final desktop =
        PlatformCapabilities.windows ||
        DesktopInteractionScope.enabledOf(context);
    final reduceMotion = !widget.animateFocus || TetoUiMotion.reduced(context);
    final focusDuration = reduceMotion ? Duration.zero : TetoUiMotion.focus;
    // A rebuilt/reparented control can attach to an already-focused node
    // without another onFocusChange event. Paint the node's actual state so
    // switching input modes or layouts never hides the active focus ring.
    final keyboardFocused = (desktop
        ? _showKeyboardFocus && _focusNode.hasFocus
        : _focusNode.hasFocus);
    final highlighted = keyboardFocused || (!desktop && _hovered) || _pressed;
    final focusRingVisible = highlighted && widget.showFocusRing;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _handleRemoteActivation,
        child: Shortcuts(
          shortcuts:
              PlatformCapabilities.windows &&
                  DesktopContextMenuScope.contains(context)
              ? const {}
              : const {
                  SingleActivator(LogicalKeyboardKey.contextMenu):
                      _TvSecondaryActivateIntent(),
                },
          child: FocusableActionDetector(
            enabled: widget.enabled || !desktop,
            focusNode: _focusNode,
            autofocus: widget.autofocus,
            onFocusChange: _handleFocus,
            onShowFocusHighlight: (visible) {
              if (_showKeyboardFocus != visible) {
                setState(() => _showKeyboardFocus = visible);
              }
            },
            onShowHoverHighlight: _handleHover,
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _activate(widget.onPressed);
                  return null;
                },
              ),
              _TvSecondaryActivateIntent:
                  CallbackAction<_TvSecondaryActivateIntent>(
                    onInvoke: (_) {
                      _activate(widget.onLongPress);
                      return null;
                    },
                  ),
            },
            child: MouseRegion(
              cursor: widget.enabled
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: widget.enabled ? (_) => _handlePress(true) : null,
                onTapCancel: widget.enabled ? () => _handlePress(false) : null,
                onTapUp: widget.enabled ? (_) => _handlePress(false) : null,
                onTap: widget.enabled
                    ? () {
                        _focusNode.requestFocus();
                        _activate(widget.onPressed);
                      }
                    : null,
                onLongPress: !widget.enabled || widget.onLongPress == null
                    ? null
                    : () => _activate(widget.onLongPress),
                onSecondaryTap:
                    PlatformCapabilities.windows &&
                        !DesktopContextMenuScope.contains(context) &&
                        widget.onLongPress != null &&
                        widget.enabled
                    ? () => _activate(widget.onLongPress)
                    : null,
                child: AnimatedScale(
                  scale: reduceMotion || desktop
                      ? 1
                      : _pressed
                      ? .985
                      : (focusRingVisible ? widget.focusScale : 1),
                  duration: focusDuration,
                  curve: TetoUiMotion.curve,
                  child: AnimatedContainer(
                    duration: focusDuration,
                    curve: TetoUiMotion.curve,
                    decoration: BoxDecoration(
                      borderRadius: widget.borderRadius,
                      boxShadow: focusRingVisible && !desktop
                          ? [
                              if (widget.showFocusContrastKeyline)
                                // The dark outer keyline keeps the focus ring
                                // distinct from ordinary filled controls.
                                BoxShadow(
                                  color: palette.focusInnerKeyline,
                                  blurRadius: 0,
                                  spreadRadius: 2,
                                ),
                              BoxShadow(
                                color: palette.focusGlow,
                                blurRadius: _pressed ? 5 : 11,
                                spreadRadius: _pressed ? 0 : 2,
                              ),
                            ]
                          : const [],
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: widget.borderRadius,
                      // Keep artwork and control interiors unchanged. Pressed
                      // feedback comes from scale and the tighter outer glow.
                      color: desktop && (_hovered || _pressed)
                          ? palette.accent.withValues(
                              alpha: _pressed ? .15 : .06,
                            )
                          : Colors.transparent,
                      border: Border.all(
                        color: focusRingVisible
                            ? palette.focusRing
                            : Colors.transparent,
                        width: 3,
                        strokeAlign: widget.focusRingOutside
                            ? BorderSide.strokeAlignOutside
                            : BorderSide.strokeAlignInside,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: widget.borderRadius,
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          widget.child,
                          if (widget.showFocusContrastKeyline &&
                              widget.showFocusRing)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity: focusRingVisible ? 1 : 0,
                                  duration: focusDuration,
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: widget.borderRadius,
                                        border: Border.all(
                                          color: palette.focusInnerKeyline,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
