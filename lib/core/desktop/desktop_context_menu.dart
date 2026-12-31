import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:anime_tv/core/theme/app_theme.dart';

class DesktopMenuAction {
  const DesktopMenuAction(
    this.label,
    this.icon,
    this.onPressed, {
    this.destructive = false,
    this.shortcut,
    this.startsGroup = false,
  });

  /// App-authored message key (or already localized label), never media text.
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool destructive;
  final String? shortcut;
  final bool startsGroup;
}

class DesktopContextMenuScope extends InheritedWidget {
  const DesktopContextMenuScope({required super.child, super.key});
  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopContextMenuScope>() !=
      null;
  @override
  bool updateShouldNotify(DesktopContextMenuScope oldWidget) => false;
}

class DesktopContextMenu extends StatefulWidget {
  const DesktopContextMenu({
    required this.actions,
    required this.child,
    super.key,
  });
  final List<DesktopMenuAction> actions;
  final Widget child;
  @override
  State<DesktopContextMenu> createState() => _DesktopContextMenuState();
}

class _DesktopContextMenuState extends State<DesktopContextMenu> {
  bool _openMenu = false;
  Future<void> _open(BuildContext context, Offset position) async {
    if (_openMenu) return;
    _openMenu = true;
    // Keep the visible menu bound to the actions that created it, even when
    // a background refresh replaces/reorders this card while the menu is open.
    final actions = List<DesktopMenuAction>.of(widget.actions);
    final focus = FocusManager.instance.primaryFocus;
    try {
      final overlay =
          Overlay.of(context).context.findRenderObject() as RenderBox;
      final local = overlay.globalToLocal(position);
      final chosen = await showMenu<int>(
        context: context,
        color: context.appPalette.surfaceRaised,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        constraints: BoxConstraints(
          minWidth: 200,
          maxWidth: (overlay.size.width - 24).clamp(200, 360),
        ),
        position: RelativeRect.fromRect(
          Rect.fromLTWH(local.dx, local.dy, 1, 1),
          Offset.zero & overlay.size,
        ),
        items: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0 &&
                (actions[i].startsGroup ||
                    actions[i].destructive && !actions[i - 1].destructive))
              const PopupMenuDivider(),
            PopupMenuItem(
              height: 38,
              value: i,
              enabled: actions[i].onPressed != null,
              child: Row(
                children: [
                  Icon(
                    actions[i].icon,
                    size: 18,
                    color: actions[i].destructive
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: LocalizedText(
                      actions[i].label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: actions[i].destructive
                          ? TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            )
                          : null,
                    ),
                  ),
                  if (actions[i].shortcut case final shortcut?) ...[
                    const SizedBox(width: 20),
                    Text(
                      shortcut,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.appPalette.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
      if (chosen != null && context.mounted) actions[chosen].onPressed?.call();
    } finally {
      _openMenu = false;
      if (mounted &&
          focus?.context?.mounted == true &&
          focus!.canRequestFocus &&
          ModalRoute.of(context)?.isCurrent == true) {
        focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformCapabilities.windows || widget.actions.isEmpty) {
      return widget.child;
    }
    return DesktopContextMenuScope(
      child: Builder(
        builder: (context) => Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.contextMenu ||
                    event.logicalKey == LogicalKeyboardKey.f10 &&
                        HardwareKeyboard.instance.isShiftPressed)) {
              final box = context.findRenderObject() as RenderBox?;
              if (box != null) _open(context, box.localToGlobal(Offset.zero));
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: GestureDetector(
            onSecondaryTapUp: (details) =>
                _open(context, details.globalPosition),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
