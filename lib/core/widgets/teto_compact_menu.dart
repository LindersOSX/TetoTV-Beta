import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Captured before a modal takes focus; never retain the triggering widget.
class TetoMenuAnchor extends InheritedWidget {
  const TetoMenuAnchor({required this.rect, required super.child, super.key});
  final Rect? rect;
  static Rect? _activatingRect;
  static void activate(BuildContext context, VoidCallback action) {
    final previous = _activatingRect;
    _activatingRect = _fromContext(context);
    try {
      action();
    } finally {
      _activatingRect = previous;
    }
  }

  static Rect? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TetoMenuAnchor>()?.rect;
  static Rect? capture() {
    return _activatingRect ??
        _fromContext(FocusManager.instance.primaryFocus?.context);
  }

  static Rect? _fromContext(BuildContext? context) {
    final box = context?.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.width > 240 ||
        box.size.height > 100) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.isFinite ? rect : null;
  }

  @override
  bool updateShouldNotify(TetoMenuAnchor oldWidget) => oldWidget.rect != rect;
}

class TetoCompactMenuEntry<T> {
  const TetoCompactMenuEntry({
    required this.value,
    required this.label,
    this.detail,
    this.icon,
    this.enabled = true,
  });
  final T value;
  final String label;
  final String? detail;
  final IconData? icon;
  final bool enabled;
}

/// Pointer-sized Windows menu; the TV picker remains a separate presentation.
/// All bounded track choices stay mounted so late native tracks cannot steal
/// focus from the currently highlighted choice.
class TetoCompactMenu<T> extends StatefulWidget {
  const TetoCompactMenu({
    required this.title,
    required this.icon,
    required this.entries,
    required this.selectedValue,
    this.description,
    this.playerMenu = true,
    this.anchor,
    super.key,
  });
  final String title;
  final IconData icon;
  final List<TetoCompactMenuEntry<T>> entries;
  final T selectedValue;
  final String? description;
  final bool playerMenu;
  final Rect? anchor;

  @override
  State<TetoCompactMenu<T>> createState() => _TetoCompactMenuState<T>();
}

class _TetoCompactMenuState<T> extends State<TetoCompactMenu<T>> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final hasSelected = widget.entries.any(
      (entry) => entry.value == widget.selectedValue,
    );
    final menu = Material(
      key: const ValueKey('windows-player-menu'),
      color: palette.surface,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.mutedText.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 440),
        child: FocusTraversalGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 6, 4),
                child: Row(
                  children: [
                    Icon(widget.icon, size: 19, color: palette.accentBright),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Close'),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: palette.mutedText.withValues(alpha: .16),
              ),
              Flexible(
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    key: const ValueKey('windows-player-menu-scroll'),
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.description case final description?)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Text(
                              description,
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.mutedText,
                              ),
                            ),
                          ),
                        for (var i = 0; i < widget.entries.length; i++)
                          Builder(
                            key: ValueKey<T>(widget.entries[i].value),
                            builder: (rowContext) {
                              final entry = widget.entries[i];
                              final selected =
                                  entry.value == widget.selectedValue;
                              return InkWell(
                                autofocus: selected || (!hasSelected && i == 0),
                                onFocusChange: (focused) {
                                  if (!focused) return;
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (!rowContext.mounted) return;
                                    unawaited(
                                      Scrollable.ensureVisible(
                                        rowContext,
                                        alignment: .5,
                                        duration: const Duration(
                                          milliseconds: 90,
                                        ),
                                      ),
                                    );
                                  });
                                },
                                onTap: entry.enabled
                                    ? () =>
                                          Navigator.of(context).pop(entry.value)
                                    : null,
                                canRequestFocus: entry.enabled,
                                child: Semantics(
                                  selected: selected,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          selected
                                              ? Icons.check_rounded
                                              : entry.icon ??
                                                    Icons.circle_outlined,
                                          size: 18,
                                          color: selected
                                              ? palette.accentBright
                                              : palette.mutedText,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                entry.label,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: !entry.enabled
                                                      ? palette.mutedText
                                                      : selected
                                                      ? palette.accentBright
                                                      : palette.primaryText,
                                                ),
                                              ),
                                              if (entry.detail
                                                  case final detail?
                                                  when detail != entry.label)
                                                Text(
                                                  detail,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: palette.mutedText,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return TetoAnchoredPanel(
      anchor: widget.anchor,
      playerMenu: widget.playerMenu,
      child: menu,
    );
  }
}

/// Shared collision-aware surface for Windows tracks, speed and party panels.
/// Material's route still owns outside-click dismissal, Escape and focus return.
class TetoAnchoredPanel extends StatelessWidget {
  const TetoAnchoredPanel({
    required this.child,
    this.anchor,
    this.playerMenu = true,
    this.maxWidth = 380,
    this.maxHeight = 440,
    super.key,
  });
  final Widget child;
  final Rect? anchor;
  final bool playerMenu;
  final double maxWidth, maxHeight;
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final padding = media.padding + media.viewInsets + const EdgeInsets.all(12);
    final target = playerMenu ? anchor ?? TetoMenuAnchor.of(context) : null;
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final box = context.findRenderObject();
          final origin = box is RenderBox && box.attached
              ? box.localToGlobal(Offset.zero)
              : Offset(padding.left, padding.top);
          final localAnchor = target?.shift(-origin);
          return CustomSingleChildLayout(
            delegate: _CompactMenuLayout(
              anchor: localAnchor,
              player: playerMenu,
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: child,
          );
        },
      ),
    );
  }
}

class _CompactMenuLayout extends SingleChildLayoutDelegate {
  const _CompactMenuLayout({
    required this.anchor,
    required this.player,
    required this.maxWidth,
    required this.maxHeight,
  });
  final Rect? anchor;
  final bool player;
  final double maxWidth, maxHeight;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth.clamp(0, maxWidth),
        maxHeight: constraints.maxHeight.clamp(0, maxHeight),
        minWidth: constraints.maxWidth.clamp(
          0,
          maxWidth < 300 ? maxWidth : 300,
        ),
      );
  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final target = anchor;
    final x = target == null
        ? player
              ? size.width - childSize.width
              : (size.width - childSize.width) / 2
        : target.right - childSize.width;
    final above = target == null ? 0.0 : target.top - childSize.height - 8;
    final y = target == null
        ? player
              ? size.height - childSize.height - 84
              : (size.height - childSize.height) / 2
        : above >= 0
        ? above
        : target.bottom + 8;
    return Offset(
      x.clamp(0, (size.width - childSize.width).clamp(0, double.infinity)),
      y.clamp(0, (size.height - childSize.height).clamp(0, double.infinity)),
    );
  }

  @override
  bool shouldRelayout(_CompactMenuLayout oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.player != player ||
      oldDelegate.maxWidth != maxWidth ||
      oldDelegate.maxHeight != maxHeight;
}
