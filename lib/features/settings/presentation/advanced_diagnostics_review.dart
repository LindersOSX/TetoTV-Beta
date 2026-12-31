import 'dart:math' as math;

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Page the exact outgoing text: building one huge text paragraph can freeze
/// lower-memory TVs. Page controls and scrolling also work with a remote.
class AdvancedDiagnosticsReview extends StatefulWidget {
  const AdvancedDiagnosticsReview({required this.report, super.key});
  final String report;
  @override
  State<AdvancedDiagnosticsReview> createState() =>
      _AdvancedDiagnosticsReviewState();
}

class _AdvancedDiagnosticsReviewState extends State<AdvancedDiagnosticsReview> {
  static const _pageSize = 4000;
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'diagnostics.review.text');
  int _page = 0;
  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});
  int get _pages => math.max(1, (widget.report.length / _pageSize).ceil());
  void _move(int amount) {
    setState(() => _page = (_page + amount).clamp(0, _pages - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TetoDialogPanel(
    key: const ValueKey('advanced-diagnostics-review'),
    title: 'Review advanced diagnostics',
    icon: Icons.description_outlined,
    maxWidth: 760,
    scrollBody: false,
    expandContent: true,
    content: LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (constraints.maxHeight >= 280) ...[
            const LocalizedText(
              'This is the exact report that will be sent to Discord support. Nothing has been sent yet.',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
          ],
          Expanded(
            child: Focus(
              focusNode: _focus,
              onKeyEvent: (_, event) {
                if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                  return KeyEventResult.ignored;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                    event.logicalKey == LogicalKeyboardKey.arrowUp) {
                  if (!_scroll.hasClients) return KeyEventResult.ignored;
                  final down = event.logicalKey == LogicalKeyboardKey.arrowDown;
                  final offset = (_scroll.offset + (down ? 120 : -120)).clamp(
                    0.0,
                    _scroll.position.maxScrollExtent,
                  );
                  if (offset == _scroll.offset) return KeyEventResult.ignored;
                  _scroll.jumpTo(offset);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: DecoratedBox(
                key: const ValueKey('advanced-diagnostics-report-text'),
                decoration: BoxDecoration(
                  color: context.appPalette.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _focus.hasFocus
                        ? context.appPalette.focusRing
                        : context.appPalette.mutedText,
                    width: _focus.hasFocus ? 2 : 1,
                  ),
                ),
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    widget.report.substring(
                      _page * _pageSize,
                      math.min(widget.report.length, (_page + 1) * _pageSize),
                    ),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: context.tr('Previous page'),
                    onPressed: _page > 0 ? () => _move(-1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      context.tr('Page {page} of {count}', {
                        'page': _page + 1,
                        'count': _pages,
                      }),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Next page'),
                    onPressed: _page < _pages - 1 ? () => _move(1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                  if (constraints.maxHeight < 180)
                    IconButton(
                      tooltip: context.tr('Read report'),
                      onPressed: _focus.requestFocus,
                      icon: const Icon(Icons.article_outlined),
                    ),
                ],
              ),
              if (constraints.maxHeight >= 180)
                Tooltip(
                  message: context.tr('Read report'),
                  child: TextButton(
                    onPressed: _focus.requestFocus,
                    child: const LocalizedText('Read report'),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TetoPanelAction(
        label: 'Cancel',
        icon: Icons.close_rounded,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      TetoPanelAction(
        label: 'Copy full report',
        icon: Icons.copy_rounded,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: widget.report));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: LocalizedText('Full redacted report copied.'),
              ),
            );
          }
        },
      ),
      TetoPanelAction(
        label: 'Send report',
        icon: Icons.send_rounded,
        primary: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
