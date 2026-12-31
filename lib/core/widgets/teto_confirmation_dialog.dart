import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_mode.dart';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Action descriptions keep the footer focus graph stable across rebuilds.
@immutable
class TetoPanelAction {
  const TetoPanelAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.key,
    this.focusLabel,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final Key? key;
  final String? focusLabel;
}

/// Shared Teto modal surface. Long warnings scroll independently of the
/// actions, so Cancel remains visible on phones and short TV viewports.
class TetoDialogPanel extends StatefulWidget {
  const TetoDialogPanel({
    required this.title,
    required this.icon,
    required this.actions,
    this.message,
    this.content,
    this.initialAction = 0,
    this.maxWidth = 640,
    this.scrollBody = true,
    this.expandContent = false,
    super.key,
  }) : assert(actions.length > 0),
       assert(initialAction >= 0 && initialAction < actions.length);

  final String title;
  final IconData icon;
  final String? message;
  final Widget? content;
  final List<TetoPanelAction> actions;
  final int initialAction;
  final double maxWidth;
  final bool scrollBody;
  final bool expandContent;

  @override
  State<TetoDialogPanel> createState() => _TetoDialogPanelState();
}

class _TetoDialogPanelState extends State<TetoDialogPanel> {
  final _scroll = ScrollController();
  final _bodyFocus = FocusNode(
    debugLabel: 'teto-dialog.warning',
    skipTraversal: true,
  );
  final _actionNodes = <FocusNode>[];
  bool _stacked = false;
  int _returnAction = 0;

  @override
  void initState() {
    super.initState();
    _syncActions();
    _returnAction = widget.initialAction;
    _bodyFocus.addListener(_focusChanged);
  }

  void _syncActions() {
    while (_actionNodes.length < widget.actions.length) {
      final index = _actionNodes.length;
      _actionNodes.add(
        FocusNode(
          debugLabel:
              widget.actions[index].focusLabel ?? 'teto-dialog.action.$index',
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant TetoDialogPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncActions();
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _bodyFocus.dispose();
    _scroll.dispose();
    for (final node in _actionNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _focusAction(int index) =>
      _actionNodes[index.clamp(0, widget.actions.length - 1)].requestFocus();

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight &&
        key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    if (_bodyFocus.hasPrimaryFocus) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight) {
        if (pressed) _focusAction(_returnAction);
      } else if (pressed && _scroll.hasClients) {
        final down = key == LogicalKeyboardKey.arrowDown;
        final position = _scroll.position;
        if (down && position.pixels >= position.maxScrollExtent - 1) {
          _focusAction(_returnAction);
        } else {
          unawaited(
            _scroll.animateTo(
              (position.pixels + (down ? 120 : -120)).clamp(
                0.0,
                position.maxScrollExtent,
              ),
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
            ),
          );
        }
      }
      return KeyEventResult.handled;
    }
    final index = _actionNodes
        .take(widget.actions.length)
        .toList()
        .indexWhere((node) => node.hasPrimaryFocus);
    if (index < 0) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (pressed) {
        _focusAction(
          (index + (key == LogicalKeyboardKey.arrowRight ? 1 : -1)).clamp(
            0,
            widget.actions.length - 1,
          ),
        );
      }
      return KeyEventResult.handled;
    }
    if (_stacked && key == LogicalKeyboardKey.arrowDown) {
      if (pressed) {
        _focusAction((index + 1).clamp(0, widget.actions.length - 1));
      }
      return KeyEventResult.handled;
    }
    if (_stacked && key == LogicalKeyboardKey.arrowUp && index > 0) {
      if (pressed) _focusAction(index - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp &&
        widget.scrollBody &&
        _scroll.hasClients &&
        _scroll.position.maxScrollExtent > 0) {
      if (pressed) {
        _returnAction = index;
        _bodyFocus.requestFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 400 || size.height < 480;
    final message = widget.message;
    final hasBody =
        (message != null && message.isNotEmpty) || widget.content != null;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null && message.isNotEmpty)
          Text(
            context.tr(message),
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: palette.mutedText),
          ),
        if (message != null && widget.content != null)
          const SizedBox(height: 12),
        if (widget.content != null) widget.content!,
      ],
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: DecoratedBox(
          key: const ValueKey('teto-dialog-panel'),
          decoration: TetoBoxStyle.decoration(palette),
          child: Padding(
            padding: EdgeInsets.all(compact ? 16 : 20),
            child: Focus(
              canRequestFocus: false,
              onKeyEvent: _handleKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        widget.icon,
                        color: palette.accentBright,
                        size: compact ? 24 : 28,
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            context.tr(widget.title),
                            maxLines: compact ? 2 : 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: compact ? 20 : null,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasBody) ...[
                    const SizedBox(height: 16),
                    Flexible(
                      fit: widget.expandContent ? FlexFit.tight : FlexFit.loose,
                      child: widget.scrollBody
                          ? Focus(
                              focusNode: _bodyFocus,
                              child: Container(
                                key: const ValueKey('teto-dialog-warning'),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _bodyFocus.hasPrimaryFocus
                                        ? palette.accentBright
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: SingleChildScrollView(
                                  controller: _scroll,
                                  padding: const EdgeInsets.all(6),
                                  child: body,
                                ),
                              ),
                            )
                          : widget.content ?? body,
                    ),
                  ],
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      _stacked =
                          constraints.maxWidth < 500 ||
                          MediaQuery.textScalerOf(context).scale(14) > 18;
                      final buttons = [
                        for (var i = 0; i < widget.actions.length; i++)
                          TetoPanelButton(
                            key: widget.actions[i].key,
                            action: widget.actions[i],
                            focusNode: _actionNodes[i],
                            autofocus: i == widget.initialAction,
                          ),
                      ];
                      if (_stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < buttons.length; i++) ...[
                              if (i > 0) const SizedBox(height: 10),
                              buttons[i],
                            ],
                          ],
                        );
                      }
                      return Row(
                        children: [
                          for (var i = 0; i < buttons.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(child: buttons[i]),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TetoPanelButton extends StatelessWidget {
  const TetoPanelButton({
    required this.action,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });
  final TetoPanelAction action;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final desktop = DesktopInteractionScope.enabledOf(context);
    final foreground = action.primary
        ? contrastForeground(palette.accent)
        : palette.primaryText;
    return TvFocusable(
      focusNode: focusNode,
      autofocus: autofocus,
      focusScale: 1,
      onPressed: action.onPressed,
      child: Container(
        constraints: BoxConstraints(minHeight: desktop ? 40 : 52),
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: desktop ? 8 : 12,
        ),
        decoration: TetoBoxStyle.decoration(
          palette,
          color: action.primary ? palette.accent : palette.surfaceRaised,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, color: foreground, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.tr(action.label),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cancel is the safe default. A caller may retain an existing explicit
/// initial-confirm focus policy, without triggering the action on entry.
class TetoConfirmationDialog extends StatelessWidget {
  const TetoConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.icon = Icons.help_outline_rounded,
    this.confirmIcon = Icons.check_rounded,
    this.autofocusConfirm = false,
    this.cancelKey,
    this.confirmKey,
    this.cancelFocusLabel,
    this.confirmFocusLabel,
    super.key,
  });
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final IconData icon;
  final IconData confirmIcon;
  final bool autofocusConfirm;
  final Key? cancelKey;
  final Key? confirmKey;
  final String? cancelFocusLabel;
  final String? confirmFocusLabel;

  @override
  Widget build(BuildContext context) => TetoDialogPanel(
    title: title,
    message: message,
    icon: icon,
    initialAction: autofocusConfirm ? 1 : 0,
    actions: [
      TetoPanelAction(
        key: cancelKey,
        label: cancelLabel,
        icon: Icons.close_rounded,
        focusLabel: cancelFocusLabel,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      TetoPanelAction(
        key: confirmKey,
        label: confirmLabel,
        icon: confirmIcon,
        primary: true,
        focusLabel: confirmFocusLabel,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
