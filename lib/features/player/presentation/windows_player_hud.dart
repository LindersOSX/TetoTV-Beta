import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/player/presentation/player_resolution_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keeps the TetoTV palette, but uses normal pointer-sized Windows controls.
class WindowsPlayerHud extends StatelessWidget {
  const WindowsPlayerHud({
    required this.title,
    required this.controls,
    required this.timeline,
    this.tools,
    this.onBack,
    this.onInteraction,
    this.partyStatus,
    this.watchingCount,
    this.videoResolution,
    super.key,
  });
  final String title;
  final Widget controls;
  final Widget timeline;
  final Widget? tools;
  final VoidCallback? onBack;
  final VoidCallback? onInteraction;
  final String? partyStatus;
  final int? watchingCount;
  final PlayerVideoResolution? videoResolution;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: MouseRegion(
          onEnter: (_) => onInteraction?.call(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Consume clicks on empty HUD space; never pause the video beneath.
            onTap: () => onInteraction?.call(),
            onDoubleTap: () => onInteraction?.call(),
            child: Material(
              key: const ValueKey('windows-player-hud'),
              color: Color.lerp(
                palette.background,
                palette.surface,
                .55,
              )!.withValues(alpha: .96),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: palette.mutedText.withValues(alpha: .24),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (onBack != null)
                          IconButton(
                            tooltip: context.tr('Back'),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                            ),
                            onPressed: onBack,
                            visualDensity: VisualDensity.compact,
                          ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Tooltip(
                            message: title,
                            child: SelectableText(
                              title,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        if (videoResolution case final resolution?) ...[
                          const SizedBox(width: 10),
                          PlayerResolutionBadge(resolution: resolution),
                        ],
                        if (partyStatus != null || watchingCount != null)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 12,
                                right: 6,
                              ),
                              child: Text(
                                [
                                  ?partyStatus,
                                  if (watchingCount != null)
                                    context.tr('{count} watching', {
                                      'count': '$watchingCount',
                                    }),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.accentBright,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    timeline,
                    LayoutBuilder(
                      builder: (context, constraints) =>
                          constraints.maxWidth < 520 && tools != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                controls,
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: tools!,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(child: controls),
                                if (tools != null) ...[
                                  const SizedBox(width: 8),
                                  tools!,
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WindowsPlayerTimeline extends StatefulWidget {
  const WindowsPlayerTimeline({
    required this.position,
    required this.duration,
    required this.enabled,
    required this.onSeek,
    this.focusNode,
    this.onInteraction,
    this.onDraggingChanged,
    super.key,
  });
  final Duration position;
  final Duration duration;
  final bool enabled;
  final ValueChanged<Duration> onSeek;
  final FocusNode? focusNode;
  final VoidCallback? onInteraction;
  final ValueChanged<bool>? onDraggingChanged;

  @override
  State<WindowsPlayerTimeline> createState() => _WindowsPlayerTimelineState();
}

class _WindowsPlayerTimelineState extends State<WindowsPlayerTimeline> {
  double? _drag;
  double? _hover;
  final _ownedFocus = FocusNode(debugLabel: 'windows.timeline');
  bool _focused = false;

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (!widget.enabled ||
        _drag != null ||
        event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final step = HardwareKeyboard.instance.isShiftPressed ? 10 : 1;
    final target = switch (key) {
      LogicalKeyboardKey.arrowLeft => widget.position - Duration(seconds: step),
      LogicalKeyboardKey.arrowRight =>
        widget.position + Duration(seconds: step),
      LogicalKeyboardKey.home => Duration.zero,
      LogicalKeyboardKey.end => widget.duration,
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    widget.onInteraction?.call();
    widget.onSeek(
      Duration(
        milliseconds: target.inMilliseconds.clamp(
          0,
          widget.duration.inMilliseconds,
        ),
      ),
    );
    return KeyEventResult.handled;
  }

  @override
  void didUpdateWidget(WindowsPlayerTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _drag != null) {
      _drag = null;
      final callback = widget.onDraggingChanged;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => callback?.call(false),
      );
    }
  }

  @override
  void dispose() {
    _ownedFocus.dispose();
    if (_drag != null) {
      final callback = widget.onDraggingChanged;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => callback?.call(false),
      );
    }
    super.dispose();
  }

  String _time(Duration duration) {
    final seconds = duration.inSeconds.clamp(0, 999999);
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$remainder';
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.duration.inMilliseconds.toDouble().clamp(
      1.0,
      double.maxFinite,
    );
    final value = (_drag ?? widget.position.inMilliseconds.toDouble()).clamp(
      0.0,
      total,
    );
    return Focus(
      focusNode: widget.focusNode ?? _ownedFocus,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: _key,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color:
                _focused &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional
                ? context.appPalette.focusRing
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Text(
              _time(Duration(milliseconds: value.round())),
              style: const TextStyle(fontSize: 11),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => MouseRegion(
                  cursor: widget.enabled
                      ? SystemMouseCursors.precise
                      : MouseCursor.defer,
                  onHover: !widget.enabled
                      ? null
                      : (event) => setState(() {
                          // Match Material's endpoint inset instead of treating the outer
                          // hit area as the timeline track.
                          _hover =
                              ((event.localPosition.dx - 24) /
                                      (constraints.maxWidth - 48).clamp(
                                        1,
                                        double.infinity,
                                      ))
                                  .clamp(0, 1) *
                              total;
                        }),
                  onExit: (_) => setState(() => _hover = null),
                  child: Tooltip(
                    message: _time(
                      Duration(milliseconds: (_hover ?? value).round()),
                    ),
                    waitDuration: const Duration(milliseconds: 100),
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        showValueIndicator: ShowValueIndicator.onDrag,
                      ),
                      child: ExcludeFocus(
                        child: Slider(
                          key: const ValueKey('windows-player-timeline'),
                          min: 0,
                          max: total,
                          value: value,
                          label: _time(Duration(milliseconds: value.round())),
                          semanticFormatterCallback: (value) =>
                              _time(Duration(milliseconds: value.round())),
                          onChangeStart: !widget.enabled
                              ? null
                              : (value) {
                                  (widget.focusNode ?? _ownedFocus)
                                      .requestFocus();
                                  setState(() => _drag = value);
                                  widget.onDraggingChanged?.call(true);
                                  widget.onInteraction?.call();
                                },
                          onChanged: !widget.enabled
                              ? null
                              : (value) {
                                  setState(() => _drag = value);
                                  widget.onInteraction?.call();
                                },
                          onChangeEnd: !widget.enabled
                              ? null
                              : (value) {
                                  setState(() => _drag = null);
                                  widget.onDraggingChanged?.call(false);
                                  widget.onSeek(
                                    Duration(milliseconds: value.round()),
                                  );
                                },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Text(_time(widget.duration), style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
