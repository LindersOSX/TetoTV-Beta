import 'package:flutter/material.dart';

/// Native desktop surface gestures, separate from buttons/sliders in the HUD.
/// GestureDetector waits for the second tap so fullscreen never also pauses.
class PlayerSurfaceInteractions extends StatelessWidget {
  const PlayerSurfaceInteractions({
    required this.desktop,
    required this.onTogglePlayback,
    required this.onToggleHud,
    required this.onDoubleTap,
    required this.onDoubleTapDown,
    required this.onPointerActivity,
    required this.child,
    super.key,
  });
  final bool desktop;
  final VoidCallback onTogglePlayback;
  final VoidCallback onToggleHud;
  final VoidCallback onDoubleTap;
  final GestureTapDownCallback onDoubleTapDown;
  final VoidCallback onPointerActivity;
  final Widget child;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onHover: desktop ? (_) => onPointerActivity() : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: desktop ? onTogglePlayback : onToggleHud,
      onDoubleTapDown: onDoubleTapDown,
      onDoubleTap: onDoubleTap,
      child: child,
    ),
  );
}
