import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Display Studio's progress-bar treatment, using discrete native score steps.
/// Focusing/selecting is read-only; only an adjustment changes the draft.
class AnimeTrackingScoreSlider extends StatefulWidget {
  const AnimeTrackingScoreSlider({
    required this.scale,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.compact = false,
    this.framed = true,
    this.showValue = true,
    this.autofocus = false,
    this.onExitDown,
    super.key,
  });
  final AnimeScoreScale scale;
  final double? value;
  final ValueChanged<double> onChanged;
  final bool enabled;
  final bool compact;
  final bool framed;
  final bool showValue;
  final bool autofocus;

  /// A parent may supply a predictable destination below a wide score bar.
  /// Moving to it ends adjustment mode without changing the score.
  final VoidCallback? onExitDown;

  @override
  State<AnimeTrackingScoreSlider> createState() =>
      _AnimeTrackingScoreSliderState();
}

class _AnimeTrackingScoreSliderState extends State<AnimeTrackingScoreSlider> {
  bool _adjusting = false;
  final _focusNode = FocusNode(debugLabel: 'Anime rating slider');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AnimeTrackingScoreSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.scale != oldWidget.scale) {
      _adjusting = false;
    }
  }

  void _adjust(int direction) {
    if (widget.enabled) {
      widget.onChanged(widget.scale.adjacent(widget.value, direction));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final scale = widget.scale;
    final divisions = ((scale.maximum - scale.minimum) / scale.step).round();
    final index = widget.value == null
        ? 0.0
        : ((widget.value! - scale.minimum) / scale.step)
              .clamp(0, divisions)
              .toDouble();
    return PopScope(
      canPop: !_adjusting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _adjusting) setState(() => _adjusting = false);
      },
      child: Semantics(
        label: context.tr('Your score'),
        value: context.tr(scale.display(widget.value)),
        increasedValue: context.tr(
          scale.display(scale.adjacent(widget.value, 1)),
        ),
        decreasedValue: context.tr(
          scale.display(scale.adjacent(widget.value, -1)),
        ),
        onIncrease: widget.enabled ? () => _adjust(1) : null,
        onDecrease: widget.enabled ? () => _adjust(-1) : null,
        child: TvFocusable(
          key: const ValueKey('anime-score-slider-focus'),
          focusNode: _focusNode,
          focusScale: 1,
          autofocus: widget.autofocus,
          enabled: widget.enabled,
          onPressed: () => setState(() => _adjusting = !_adjusting),
          onFocusChanged: (focused) {
            if (!focused && _adjusting) setState(() => _adjusting = false);
            if (focused) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  Scrollable.ensureVisible(
                    context,
                    duration: Duration.zero,
                    alignmentPolicy:
                        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                  );
                }
              });
            }
          },
          onKeyEvent: (_, event) {
            final key = event.logicalKey;
            final activation =
                key == LogicalKeyboardKey.select ||
                key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.numpadEnter ||
                key == LogicalKeyboardKey.gameButtonA;
            if (activation) {
              if (event is KeyDownEvent && widget.enabled) {
                setState(() => _adjusting = !_adjusting);
              }
              return KeyEventResult.handled;
            }
            if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
              return KeyEventResult.ignored;
            }
            if (_adjusting &&
                (key == LogicalKeyboardKey.escape ||
                    key == LogicalKeyboardKey.goBack)) {
              setState(() => _adjusting = false);
              return KeyEventResult.handled;
            }
            if (key == LogicalKeyboardKey.arrowLeft ||
                key == LogicalKeyboardKey.arrowRight) {
              if (!_adjusting || !widget.enabled) return KeyEventResult.ignored;
              _adjust(key == LogicalKeyboardKey.arrowRight ? 1 : -1);
              return KeyEventResult.handled;
            }
            if (_adjusting &&
                (key == LogicalKeyboardKey.arrowUp ||
                    key == LogicalKeyboardKey.arrowDown)) {
              setState(() => _adjusting = false);
            }
            if (key == LogicalKeyboardKey.arrowDown &&
                widget.onExitDown != null) {
              widget.onExitDown!();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Container(
            // Embedded sliders keep an opaque interior, so their outer focus
            // shadow cannot tint the score card's content.
            decoration: widget.framed
                ? TetoBoxStyle.decoration(palette)
                : BoxDecoration(
                    color: TetoBoxStyle.fill(palette),
                    borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
                  ),
            padding: EdgeInsets.fromLTRB(
              widget.framed ? 16 : 8,
              widget.framed ? (widget.compact ? 8 : 10) : 4,
              widget.framed ? 16 : 8,
              widget.framed ? (widget.compact ? 6 : 8) : 4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showValue)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr(
                            _adjusting
                                ? 'Left / right to adjust'
                                : 'Select to adjust',
                          ),
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        context.tr(scale.display(widget.value)),
                        style: TextStyle(
                          color: palette.accentBright,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ExcludeFocus(
                  child: ExcludeSemantics(
                    child: SizedBox(
                      height: widget.compact
                          ? widget.framed
                                ? 34
                                : 30
                          : 48,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 5,
                          overlayColor: Colors.transparent,
                          activeTickMarkColor: Colors.transparent,
                          inactiveTickMarkColor: Colors.transparent,
                          showValueIndicator: ShowValueIndicator.never,
                        ),
                        child: Slider(
                          value: index,
                          min: 0,
                          max: divisions.toDouble(),
                          divisions: divisions,
                          onChangeStart: widget.enabled && widget.value == null
                              ? (_) => widget.onChanged(scale.minimum)
                              : null,
                          semanticFormatterCallback: (value) => context.tr(
                            scale.display(
                              ((scale.minimum + value.round() * scale.step) *
                                          10)
                                      .round() /
                                  10,
                            ),
                          ),
                          onChanged: widget.enabled
                              ? (value) => widget.onChanged(
                                  ((scale.minimum +
                                                  value.round() * scale.step) *
                                              10)
                                          .round() /
                                      10,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text(
                      context.tr(
                        scale.faces
                            ? 'Sad'
                            : '${scale.minimum == scale.minimum.roundToDouble() ? scale.minimum.toInt() : scale.minimum}',
                      ),
                      style: TextStyle(fontSize: 11, color: palette.mutedText),
                    ),
                    if (!widget.showValue) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.tr(
                            _adjusting
                                ? 'Left / right to adjust'
                                : 'Select to adjust',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ] else
                      const Spacer(),
                    Text(
                      context.tr(
                        scale.faces ? 'Happy' : '${scale.maximum.toInt()}',
                      ),
                      style: TextStyle(fontSize: 11, color: palette.mutedText),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
