import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopPlayerTools extends ConsumerStatefulWidget {
  const DesktopPlayerTools({
    required this.volume,
    required this.initialVolume,
    required this.onVolume,
    required this.onMute,
    required this.onInteraction,
    this.onVolumeInteractionChanged,
    super.key,
  });
  final Stream<double> volume;
  final double initialVolume;
  final ValueChanged<double> onVolume;
  final VoidCallback onMute;
  final VoidCallback onInteraction;
  final ValueChanged<bool>? onVolumeInteractionChanged;
  @override
  ConsumerState<DesktopPlayerTools> createState() => _DesktopPlayerToolsState();
}

class _DesktopPlayerToolsState extends ConsumerState<DesktopPlayerTools> {
  bool _dragging = false;
  void _drag(bool active) {
    if (_dragging == active) return;
    _dragging = active;
    widget.onVolumeInteractionChanged?.call(active);
  }

  @override
  void dispose() {
    if (_dragging) {
      final ended = widget.onVolumeInteractionChanged;
      WidgetsBinding.instance.addPostFrameCallback((_) => ended?.call(false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fullscreen = ref.watch(desktopFullscreenProvider);
    final bindings = DesktopShortcutScope.bindingsOf(context);
    String hint(String label, DesktopShortcutAction action) =>
        bindings[action] == null
        ? context.tr(label)
        : '${context.tr(label)} (${bindings[action]!.label})';
    final showSlider = MediaQuery.sizeOf(context).width >= 900;
    if (!showSlider && _dragging) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && MediaQuery.sizeOf(context).width < 900) _drag(false);
      });
    }
    return MouseRegion(
      onEnter: (_) => widget.onInteraction(),
      child: Material(
        color: Colors.transparent,
        child: StreamBuilder<double>(
          stream: widget.volume,
          initialData: widget.initialVolume,
          builder: (context, snapshot) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: hint('Mute / unmute', DesktopShortcutAction.mute),
                icon: Icon(
                  (snapshot.data ?? 100) <= 0
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  size: 20,
                ),
                onPressed: () {
                  widget.onInteraction();
                  widget.onMute();
                },
              ),
              if (showSlider)
                SizedBox(
                  width: 112,
                  child: Slider(
                    min: 0,
                    max: 100,
                    value: (snapshot.data ?? 100).clamp(0, 100),
                    label: '${(snapshot.data ?? 100).round()}%',
                    onChangeStart: (_) {
                      _drag(true);
                      widget.onInteraction();
                    },
                    onChangeEnd: (_) => _drag(false),
                    onChanged: (value) {
                      widget.onInteraction();
                      widget.onVolume(value);
                    },
                  ),
                ),
              IconButton(
                key: const ValueKey('desktop-player-fullscreen'),
                tooltip: hint(
                  fullscreen ? 'Exit fullscreen' : 'Fullscreen',
                  bindings[DesktopShortcutAction.playerFullscreen] != null
                      ? DesktopShortcutAction.playerFullscreen
                      : DesktopShortcutAction.fullscreen,
                ),
                icon: Icon(
                  fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
                onPressed: () {
                  widget.onInteraction();
                  unawaited(
                    ref.read(desktopFullscreenProvider.notifier).toggle(),
                  );
                },
              ),
              IconButton(
                key: const ValueKey('desktop-player-mini'),
                tooltip: context.tr(
                  ref.watch(desktopMiniPlayerProvider)
                      ? 'Restore player window'
                      : 'Mini-player (always on top)',
                ),
                icon: const Icon(
                  Icons.picture_in_picture_alt_rounded,
                  size: 20,
                ),
                onPressed: () {
                  widget.onInteraction();
                  unawaited(
                    ref
                        .read(desktopMiniPlayerProvider.notifier)
                        .set(!ref.read(desktopMiniPlayerProvider)),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
