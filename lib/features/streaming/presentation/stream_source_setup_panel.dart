import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One in-page recovery state: the reason, both methods and the next action.
/// Only the copy scrolls on small/large-text displays; the action stays visible.
class StreamSourceSetupPanel extends StatefulWidget {
  const StreamSourceSetupPanel({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    super.key,
  });

  final IconData icon;
  final String title, message;
  final Widget action;

  @override
  State<StreamSourceSetupPanel> createState() => _StreamSourceSetupPanelState();
}

class _StreamSourceSetupPanelState extends State<StreamSourceSetupPanel> {
  final _scroll = ScrollController();
  final _bodyFocus = FocusNode(debugLabel: 'source-setup.instructions');
  final _actions = FocusScopeNode(debugLabel: 'source-setup.actions');

  @override
  void dispose() {
    _scroll.dispose();
    _bodyFocus.dispose();
    _actions.dispose();
    super.dispose();
  }

  KeyEventResult _handleBodyKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    if (!_scroll.hasClients) return KeyEventResult.handled;
    final position = _scroll.position;
    final down = key == LogicalKeyboardKey.arrowDown;
    if ((down && position.extentAfter <= 1) ||
        (!down && position.extentBefore <= 1)) {
      _actions.requestFocus();
    } else {
      _scroll.jumpTo(
        (position.pixels + (down ? 100 : -100)).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 960,
    child: Padding(
      key: const ValueKey('source-setup-inline-panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Focus(
              focusNode: _bodyFocus,
              onKeyEvent: _handleBodyKey,
              onFocusChange: (_) => setState(() {}),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _bodyFocus.hasFocus
                        ? context.appPalette.accentBright
                        : Colors.transparent,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    key: const ValueKey('source-setup-inline-scroll'),
                    controller: _scroll,
                    padding: const EdgeInsets.all(6),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 12).clamp(
                          0,
                          double.infinity,
                        ),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  widget.icon,
                                  color: context.appPalette.accentBright,
                                  size: 28,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      context.tr(widget.title),
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.tr(widget.message),
                              style: TextStyle(
                                color: context.appPalette.mutedText,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                            LocalizedText(
                              'You only need one streaming method to get started.',
                              style: TextStyle(
                                color: context.appPalette.accentBright,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const StreamSourceSetupOptions(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FocusScope(
            node: _actions,
            onKeyEvent: (_, event) {
              if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
                  _scroll.hasClients &&
                  _scroll.position.maxScrollExtent > 1) {
                if (event is KeyDownEvent || event is KeyRepeatEvent) {
                  _bodyFocus.requestFocus();
                }
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Center(child: widget.action),
          ),
        ],
      ),
    ),
  );
}
