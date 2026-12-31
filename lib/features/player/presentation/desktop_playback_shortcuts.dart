import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Space is a transport shortcut on desktop, not activation of whichever HUD
/// button happens to have focus. Dialogs, text editing and held keys are exempt.
class DesktopPlaybackShortcuts extends StatefulWidget {
  const DesktopPlaybackShortcuts({
    required this.child,
    required this.onToggle,
    this.enabled = true,
    this.onFullscreen,
    this.onSeek,
    this.onVolume,
    this.onMute,
    this.onPreviousEpisode,
    this.onNextEpisode,
    this.onAudio,
    this.onSubtitles,
    this.onOptions,
    this.onSkipSegment,
    this.onPicture,
    this.onCompatibilityDecoder,
    super.key,
  });
  final Widget child;
  final VoidCallback onToggle;
  final bool enabled;
  final VoidCallback? onFullscreen;
  final ValueChanged<int>? onSeek;
  final ValueChanged<double>? onVolume;
  final VoidCallback? onMute;
  final VoidCallback? onPreviousEpisode,
      onNextEpisode,
      onAudio,
      onSubtitles,
      onOptions,
      onSkipSegment,
      onPicture,
      onCompatibilityDecoder;
  @override
  State<DesktopPlaybackShortcuts> createState() =>
      _DesktopPlaybackShortcutsState();
}

class _DesktopPlaybackShortcutsState extends State<DesktopPlaybackShortcuts> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_key);
  }

  KeyEventResult _key(KeyEvent event) {
    if (!mounted ||
        !PlatformCapabilities.windows ||
        !widget.enabled ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    if (DesktopShortcutScope.isCapturing(context)) {
      return KeyEventResult.ignored;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (focused != null &&
        focused.findAncestorWidgetOfExactType<Slider>() != null &&
        const [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowDown,
        ].contains(key)) {
      return KeyEventResult.ignored;
    }
    final desktop =
        PlatformCapabilities.windows &&
        event.deviceType != KeyEventDeviceType.gamepad;
    VoidCallback? action;
    final bindings = DesktopShortcutScope.bindingsOf(context);
    if (event.deviceType == KeyEventDeviceType.gamepad &&
        key == LogicalKeyboardKey.space) {
      action = widget.onToggle;
    } else if (bindings.matches(DesktopShortcutAction.playPause, event)) {
      action = widget.onToggle;
    } else if (desktop &&
        bindings.matches(DesktopShortcutAction.playerFullscreen, event)) {
      action = widget.onFullscreen;
    } else if (desktop && bindings.matches(DesktopShortcutAction.mute, event)) {
      action = widget.onMute;
    } else if (desktop &&
        widget.onSeek != null &&
        (bindings.matches(DesktopShortcutAction.seekBack, event) ||
            bindings.matches(DesktopShortcutAction.seekForward, event))) {
      action = () => widget.onSeek!(
        bindings.matches(DesktopShortcutAction.seekBack, event) ? -1 : 1,
      );
    } else if (desktop &&
        widget.onVolume != null &&
        (bindings.matches(DesktopShortcutAction.volumeUp, event) ||
            bindings.matches(DesktopShortcutAction.volumeDown, event))) {
      action = () => widget.onVolume!(
        bindings.matches(DesktopShortcutAction.volumeUp, event) ? 5 : -5,
      );
    } else if (desktop) {
      for (final entry in {
        DesktopShortcutAction.previousEpisode: widget.onPreviousEpisode,
        DesktopShortcutAction.nextEpisode: widget.onNextEpisode,
        DesktopShortcutAction.audio: widget.onAudio,
        DesktopShortcutAction.subtitles: widget.onSubtitles,
        DesktopShortcutAction.playbackOptions: widget.onOptions,
        DesktopShortcutAction.skipSegment: widget.onSkipSegment,
        DesktopShortcutAction.picture: widget.onPicture,
        DesktopShortcutAction.compatibilityDecoder:
            widget.onCompatibilityDecoder,
      }.entries) {
        if (bindings.matches(entry.key, event)) {
          action = entry.value;
          break;
        }
      }
    }
    if (action == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      action();
    }
    // Consume repeat/up as well, so holding Space cannot repeatedly toggle or
    // activate a focused captions/next-episode/menu button on release.
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
