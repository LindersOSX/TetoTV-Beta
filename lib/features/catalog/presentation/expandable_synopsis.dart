import 'dart:math' as math;

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keep paragraph boundaries without spending the preview on blank source
/// lines (for example, catalog descriptions containing repeated HTML breaks).
String compactSynopsisParagraphs(String text) => text
    .replaceAll(RegExp(r'\r\n?'), '\n')
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .join('\n');

/// A still preview with an explicit, remote-accessible full-description reader.
class ExpandableSynopsis extends StatefulWidget {
  const ExpandableSynopsis({
    required this.text,
    this.maxLines,
    this.style,
    this.focusNode,
    this.onKeyEvent,
    super.key,
  });
  final String text;

  /// When omitted, the still preview uses all of the available height.
  final int? maxLines;
  final TextStyle? style;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  State<ExpandableSynopsis> createState() => _ExpandableSynopsisState();
}

class _ExpandableSynopsisState extends State<ExpandableSynopsis> {
  final _ownedArrowFocus = FocusNode();
  FocusNode get _arrowFocus => widget.focusNode ?? _ownedArrowFocus;
  bool _open = false;

  @override
  void dispose() {
    _ownedArrowFocus.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    if (_open) return;
    _open = true;
    await showTetoDialog<void>(
      context: context,
      blurBackground: false,
      builder: (_) => _SynopsisReader(
        text: compactSynopsisParagraphs(widget.text),
        style: widget.style,
      ),
    );
    _open = false;
    if (mounted) _arrowFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final text = compactSynopsisParagraphs(widget.text);
      final style = DefaultTextStyle.of(context).style.merge(widget.style);
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: widget.maxLines,
      )..layout(maxWidth: constraints.maxWidth);
      final overflow =
          painter.didExceedMaxLines || painter.height > constraints.maxHeight;
      final arrowHeight = constraints.hasBoundedHeight
          ? math.min(44.0, constraints.maxHeight)
          : 44.0;
      final previewHeight = constraints.hasBoundedHeight
          ? math.max(0.0, constraints.maxHeight - (overflow ? arrowHeight : 0))
          : painter.height;
      var previewLines = widget.maxLines;
      final useAvailableHeight =
          previewLines == null && constraints.hasBoundedHeight;
      if (useAvailableHeight && overflow) {
        // Reserve the arrow first, then show only complete text lines above it.
        // Measuring once during layout avoids a timer, auto-scroll, or an extra
        // frame to discover how much of the synopsis fits.
        previewLines = math.max(
          1,
          painter.computeLineMetrics().where((line) {
            return line.baseline + line.descent <= previewHeight + .01;
          }).length,
        );
      }
      // Ellipsis without an explicit line count can collapse otherwise fitting
      // text to one line. Use the measured count even when no reader is needed,
      // keeping the painted preview consistent with the layout calculation.
      previewLines ??= math.max(1, painter.computeLineMetrics().length);
      painter.dispose();
      final preview = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: previewHeight),
        child: ClipRect(
          child: Text(
            text,
            style: widget.style,
            maxLines: previewLines,
            softWrap: true,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (useAvailableHeight && overflow)
            Expanded(child: preview)
          else
            preview,
          if (overflow)
            Center(
              child: Semantics(
                label: context.tr('Description'),
                child: TvFocusable(
                  key: const ValueKey('synopsis-expand'),
                  focusNode: _arrowFocus,
                  onKeyEvent: widget.onKeyEvent,
                  focusScale: 1,
                  onPressed: _read,
                  child: SizedBox(
                    width: 48,
                    height: arrowHeight,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: context.appPalette.primaryText,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _SynopsisReader extends StatefulWidget {
  const _SynopsisReader({required this.text, this.style});
  final String text;
  final TextStyle? style;
  @override
  State<_SynopsisReader> createState() => _SynopsisReaderState();
}

class _SynopsisReaderState extends State<_SynopsisReader> {
  final _scroll = ScrollController();
  final _readingFocus = FocusNode();
  final _closeFocus = FocusNode();

  @override
  void dispose() {
    _scroll.dispose();
    _readingFocus.dispose();
    _closeFocus.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _closeFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (_scroll.hasClients) {
        final delta = _scroll.position.viewportDimension * .2;
        _scroll.jumpTo(
          (_scroll.offset +
                  (key == LogicalKeyboardKey.arrowDown ? delta : -delta))
              .clamp(0.0, _scroll.position.maxScrollExtent),
        );
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => PlatformCapabilities.windows
      ? SelectionArea(child: _dialog(context))
      : _dialog(context);

  Widget _dialog(BuildContext context) => Dialog(
    key: const ValueKey('synopsis-reader-panel'),
    shape: TetoBoxStyle.shape(context.appPalette),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 820,
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Row(
              children: [
                TetoBackButton(
                  focusNode: _closeFocus,
                  onPressed: () => Navigator.of(context).pop(),
                  onKeyEvent: (node, event) {
                    if (event is! KeyUpEvent &&
                        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                            event.logicalKey ==
                                LogicalKeyboardKey.arrowRight)) {
                      _readingFocus.requestFocus();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    context.tr('Description'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(
              height: 1,
              color: context.appPalette.mutedText.withValues(alpha: .2),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: Focus(
                autofocus: true,
                focusNode: _readingFocus,
                onKeyEvent: _key,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      key: const ValueKey('synopsis-reader-scroll'),
                      controller: _scroll,
                      child: Text(
                        widget.text,
                        style:
                            (widget.style ??
                                    Theme.of(context).textTheme.bodyLarge)
                                ?.copyWith(
                                  fontSize: math.max(
                                    16.0,
                                    widget.style?.fontSize ?? 16.0,
                                  ),
                                  height: 1.5,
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
  );
}
