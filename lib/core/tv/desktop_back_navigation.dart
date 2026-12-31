import 'dart:async';

import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Desktop keyboards have no Android system Back event. Route these keys
/// through maybePop so dialogs close first and player PopScopes still save
/// progress, confirm exit, and wait for safe native teardown.
class DesktopBackNavigation extends StatefulWidget {
  const DesktopBackNavigation({required this.child, super.key});

  final Widget child;

  @override
  State<DesktopBackNavigation> createState() => _DesktopBackNavigationState();
}

class _DesktopBackNavigationState extends State<DesktopBackNavigation> {
  bool _popPending = false;

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (!PlatformCapabilities.windows) return KeyEventResult.ignored;
    if (DesktopShortcutScope.isCapturing(context)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final browserBack = DesktopShortcutScope.bindingsOf(
      context,
    ).matches(DesktopShortcutAction.back, event);
    if (key != LogicalKeyboardKey.escape &&
        key != LogicalKeyboardKey.backspace &&
        !browserBack) {
      return KeyEventResult.ignored;
    }
    if ((!browserBack &&
            (keyboard.isControlPressed ||
                keyboard.isAltPressed ||
                keyboard.isShiftPressed)) ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null || !focusContext.mounted) {
      return KeyEventResult.ignored;
    }
    // EditableText may process Backspace later in the text-input pipeline.
    // Never turn deletion (including in a modal's field) into navigation.
    if ((key == LogicalKeyboardKey.backspace || browserBack) &&
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    // A key release can reach this scope after a dialog handled its key-down.
    // Only a fresh key-down navigates; held keys cannot dismiss another route.
    if (event is KeyDownEvent && !_popPending) {
      final route = ModalRoute.of(focusContext);
      final navigator = Navigator.maybeOf(focusContext);
      if (route?.isCurrent == true && navigator != null) {
        unawaited(_goBack(navigator));
      }
    }
    return KeyEventResult.handled;
  }

  Future<void> _goBack(NavigatorState navigator) async {
    _popPending = true;
    try {
      await navigator.maybePop();
    } finally {
      _popPending = false;
    }
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _handleKey,
    child: widget.child,
  );
}
