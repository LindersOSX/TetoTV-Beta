import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/core/widgets/source_audio_badge.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A quiet front for everyday actions, with full diagnostics on the reverse.
/// Both faces keep the same footprint so flipping never moves adjacent cards.
class InstalledProviderCard extends StatefulWidget {
  const InstalledProviderCard({
    required this.addon,
    required this.health,
    required this.message,
    required this.busy,
    required this.flipFocusNode,
    required this.uninstallFocusNode,
    required this.onUninstall,
    this.testFocusNode,
    this.toggleFocusNode,
    this.resetFocusNode,
    this.onToggle,
    this.onTest,
    this.onReset,
    super.key,
  });

  final InstalledStreamingAddon addon;
  final ProviderHealth? health;
  final String? message;
  final bool busy;
  final FocusNode flipFocusNode;
  final FocusNode? testFocusNode;
  final FocusNode? toggleFocusNode;
  final FocusNode? resetFocusNode;
  final FocusNode uninstallFocusNode;
  final VoidCallback? onToggle;
  final VoidCallback onUninstall;
  final VoidCallback? onTest;
  final VoidCallback? onReset;

  @override
  State<InstalledProviderCard> createState() => _InstalledProviderCardState();
}

class _InstalledProviderCardState extends State<InstalledProviderCard> {
  final _detailsFocus = FocusNode(debugLabel: 'Source card: diagnostics');
  final _detailsScroll = ScrollController();
  bool _reversed = false;
  bool _stackedActions = false;

  bool get _isStream => widget.addon.manifest.isOnlineStreamProvider;
  bool get _hasReset =>
      _isStream && widget.health != null && widget.onReset != null;
  bool get _needsAttention =>
      widget.health?.lastTestReason == 'runtime_api' ||
      widget.health?.lastTestReason == 'unsafe_target' ||
      widget.health?.lastFailureReason == 'unsafe_target' ||
      widget.health?.isQuarantined == true ||
      (widget.health?.consecutiveFailures ?? 0) > 0;

  @override
  void dispose() {
    _detailsScroll.dispose();
    _detailsFocus.dispose();
    super.dispose();
  }

  void _flip() {
    // Never leave focus attached to an action on the now-hidden face.
    widget.flipFocusNode.requestFocus();
    setState(() => _reversed = !_reversed);
  }

  FocusNode? get _firstFrontAction =>
      _isStream && widget.onTest != null && widget.addon.enabled && !widget.busy
      ? widget.testFocusNode
      : widget.onToggle != null && !widget.busy
      ? widget.toggleFocusNode
      : null;

  FocusNode get _firstBackAction => _hasReset && !widget.busy
      ? widget.resetFocusNode ?? widget.uninstallFocusNode
      : widget.uninstallFocusNode;

  KeyEventResult _flipKey(FocusNode _, KeyEvent event) {
    if (!_directionEvent(event)) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      (_reversed ? _detailsFocus : _firstFrontAction)?.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _actionKey(FocusNode _, KeyEvent event) {
    if (!_directionEvent(event)) return KeyEventResult.ignored;
    if (_stackedActions && !widget.busy) {
      final nodes = <FocusNode?>[
        if (!_reversed &&
            _isStream &&
            widget.onTest != null &&
            widget.addon.enabled)
          widget.testFocusNode,
        if (!_reversed && widget.onToggle != null) widget.toggleFocusNode,
        if (_reversed && _hasReset) widget.resetFocusNode,
        if (_reversed) widget.uninstallFocusNode,
      ].nonNulls.toList();
      // TvFocusable invokes this callback from its outer activation wrapper;
      // the supplied node is not necessarily the attached control node.
      final index = nodes.indexWhere((node) => node.hasFocus);
      if (event.logicalKey == LogicalKeyboardKey.arrowUp && index > 0) {
        nodes[index - 1].requestFocus();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
          index >= 0 &&
          index + 1 < nodes.length) {
        nodes[index + 1].requestFocus();
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      (_reversed ? _detailsFocus : widget.flipFocusNode).requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _detailsKey(FocusNode _, KeyEvent event) {
    if (!_directionEvent(event)) return KeyEventResult.ignored;
    final up = event.logicalKey == LogicalKeyboardKey.arrowUp;
    final down = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!up && !down) return KeyEventResult.ignored;
    final position = _detailsScroll.hasClients ? _detailsScroll.position : null;
    if (up && (position == null || position.pixels <= 1)) {
      widget.flipFocusNode.requestFocus();
    } else if (down && (position == null || position.extentAfter <= 1)) {
      if (!widget.busy) _firstBackAction.requestFocus();
    } else if (position != null) {
      _detailsScroll.jumpTo(
        (position.pixels + (up ? -40 : 40)).clamp(0, position.maxScrollExtent),
      );
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _cardKey(FocusNode _, KeyEvent event) {
    if (_reversed &&
        event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.escape ||
            event.logicalKey == LogicalKeyboardKey.goBack)) {
      _flip();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final addon = widget.addon.manifest;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final flipLabel = context.tr(
      _reversed ? 'Show source controls' : 'Show source details',
    );
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _cardKey,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SourceBrandLogo(technology: 'Seanime', size: 36),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        addon.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _reversed
                            ? context.tr('Source details')
                            : '${addon.locale.toUpperCase()}'
                                  '${addon.version == null ? '' : ' • v${addon.version}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.appPalette.mutedText,
                        ),
                      ),
                      if (addon.isOnlineStreamProvider) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SourceAudioBadge(support: addon.audioSupport),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _SourceCardAction(
                  key: ValueKey('source-flip-${addon.id}'),
                  label: flipLabel,
                  icon: _reversed
                      ? Icons.flip_to_front_rounded
                      : _needsAttention
                      ? Icons.info_outline_rounded
                      : Icons.flip_to_back_rounded,
                  iconColor: _needsAttention
                      ? Theme.of(context).colorScheme.error
                      : null,
                  iconOnly: true,
                  focusNode: widget.flipFocusNode,
                  onKeyEvent: _flipKey,
                  onPressed: _flip,
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48 * scale,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 140),
                transitionBuilder: (child, animation) {
                  final outgoing = child.key != ValueKey(_reversed);
                  return ExcludeFocus(
                    excluding: outgoing,
                    child: IgnorePointer(
                      ignoring: outgoing,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                  );
                },
                child: SizedBox(
                  key: ValueKey(_reversed),
                  width: double.infinity,
                  child: _reversed ? _diagnostics(context) : _front(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final actions = <Widget>[
                  if (!_reversed && _isStream && widget.onTest != null)
                    _SourceCardAction(
                      label: context.tr(widget.busy ? 'Testing…' : 'Test'),
                      icon: widget.busy
                          ? Icons.hourglass_top_rounded
                          : Icons.health_and_safety_outlined,
                      focusNode: widget.testFocusNode,
                      onKeyEvent: _actionKey,
                      onPressed: widget.busy || !widget.addon.enabled
                          ? null
                          : widget.onTest,
                    ),
                  if (!_reversed && widget.onToggle != null)
                    _SourceCardAction(
                      label: context.tr(
                        widget.addon.enabled ? 'Disable' : 'Enable',
                      ),
                      icon: widget.addon.enabled
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      focusNode: widget.toggleFocusNode,
                      onKeyEvent: _actionKey,
                      onPressed: widget.busy ? null : widget.onToggle,
                    ),
                  if (_reversed && _hasReset)
                    _SourceCardAction(
                      label: context.tr('Reset'),
                      icon: Icons.restart_alt_rounded,
                      focusNode: widget.resetFocusNode,
                      onKeyEvent: _actionKey,
                      onPressed: widget.busy ? null : widget.onReset,
                    ),
                  if (_reversed)
                    _SourceCardAction(
                      label: context.tr('Uninstall'),
                      icon: Icons.delete_outline_rounded,
                      focusNode: widget.uninstallFocusNode,
                      onKeyEvent: _actionKey,
                      onPressed: widget.busy ? null : widget.onUninstall,
                    ),
                ];
                final frontCount =
                    (_isStream && widget.onTest != null ? 1 : 0) +
                    (widget.onToggle != null ? 1 : 0);
                final backCount = _hasReset ? 2 : 1;
                final reservedCount = frontCount > backCount
                    ? frontCount
                    : backCount;
                _stackedActions =
                    constraints.maxWidth / reservedCount < 130 * scale;
                if (_stackedActions) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        actions[i],
                      ],
                      if (actions.length < reservedCount)
                        SizedBox(
                          height: (reservedCount - actions.length) * 56.0,
                        ),
                    ],
                  );
                }
                if (actions.isEmpty) return const SizedBox(height: 48);
                return Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: actions[i]),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _front(BuildContext context) {
    if (!_isStream) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          context.tr(_status),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final score = widget.health?.compatibilityScore;
    final palette = context.appPalette;
    final color = !widget.addon.enabled || score == null
        ? palette.mutedText
        : _needsAttention || score < 40
        ? Theme.of(context).colorScheme.error
        : score < 80
        ? const Color(0xFFFFBA55)
        : const Color(0xFF42BE8A);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('Source health'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: palette.mutedText),
              ),
            ),
            Text(
              score == null ? context.tr('Not tested') : '$score/100',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Semantics(
          key: ValueKey('source-health-semantics-${widget.addon.manifest.id}'),
          // Unknown is a neutral rail, not a measured zero-percent result.
          excludeSemantics: score == null,
          label: score == null ? context.tr('Source health') : null,
          value: score == null ? context.tr('Not tested') : null,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: ValueKey('source-health-${widget.addon.manifest.id}'),
              minHeight: 6,
              value: (score ?? 0) / 100,
              color: color,
              backgroundColor: palette.mutedText.withValues(alpha: .15),
              semanticsLabel: context.tr('Source health'),
              // Progress-bar semantics require a numeric value. The framework
              // supplies the score percentage; prose belongs on the neutral rail.
            ),
          ),
        ),
      ],
    );
  }

  String get _status => widget.addon.manifest.isMangaProvider
      ? widget.onToggle == null
            ? 'READER DISABLED'
            : widget.addon.enabled
            ? 'ENABLED'
            : 'DISABLED'
      : !widget.addon.enabled
      ? 'DISABLED'
      : widget.health?.lastTestReason == 'runtime_api'
      ? 'INCOMPATIBLE RUNTIME'
      : widget.health?.lastFailureReason == 'unsafe_target' ||
            widget.health?.lastTestReason == 'unsafe_target'
      ? 'BLOCKED FOR SAFETY'
      : widget.health?.isQuarantined == true
      ? 'PAUSED AFTER FAILURES'
      : widget.health?.lastTestReason == 'test_title_unavailable'
      ? 'TEST INCONCLUSIVE'
      : widget.health?.compatibilityScore != null
      ? 'HEALTH {score}/100'
      : widget.health?.lastSuccessAt != null
      ? 'HEALTHY • NOT TESTED'
      : 'NOT TESTED';

  Widget _diagnostics(BuildContext context) {
    final health = widget.health;
    final error = widget.message ?? health?.lastError;
    final addon = widget.addon.manifest;
    return Focus(
      focusNode: _detailsFocus,
      onKeyEvent: _detailsKey,
      child: ListenableBuilder(
        listenable: _detailsFocus,
        builder: (context, child) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: TetoBoxStyle.decoration(
            context.appPalette,
            focused: _detailsFocus.hasFocus,
            cornerRadius: 6,
          ),
          child: child,
        ),
        child: Scrollbar(
          controller: _detailsScroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            key: ValueKey('source-diagnostics-${addon.id}'),
            controller: _detailsScroll,
            padding: const EdgeInsetsDirectional.only(end: 5),
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontSize: 12,
                height: 1.35,
                color: context.appPalette.mutedText,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(_status, {
                      'score': health?.compatibilityScore ?? 0,
                    }),
                    style: TextStyle(
                      color: context.appPalette.primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (error != null && error.trim().isNotEmpty)
                    Text(error)
                  else if (_isStream)
                    Text(
                      context.tr(
                        health?.lastTestReason == 'compatible'
                            ? 'No problems found in the last test.'
                            : 'Run a test to check this source.',
                      ),
                    ),
                  if (_isStream && health?.lastTestedAt != null) ...[
                    const SizedBox(height: 5),
                    Text(_providerStageSummary(context, health!)),
                    Text(
                      context.tr('Last tested {value1}', {
                        'value1': _shortTestDate(health.lastTestedAt!),
                      }),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    '${addon.author} • ${addon.locale.toUpperCase()}${addon.version == null ? '' : ' • v${addon.version}'}',
                  ),
                  Text(addon.manifestUri.host),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _directionEvent(KeyEvent event) =>
    event is KeyDownEvent || event is KeyRepeatEvent;

class _SourceCardAction extends StatelessWidget {
  const _SourceCardAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.onKeyEvent,
    this.iconOnly = false,
    this.iconColor,
    this.focusNode,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusOnKeyEventCallback onKeyEvent;
  final FocusNode? focusNode;
  final bool iconOnly;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: ExcludeFocus(
      excluding: onPressed == null,
      child: Opacity(
        opacity: onPressed == null ? .42 : 1,
        child: TvFocusable(
          focusNode: focusNode,
          enabled: onPressed != null,
          onPressed: onPressed ?? () {},
          onKeyEvent: onKeyEvent,
          focusScale: 1,
          showFocusContrastKeyline: false,
          borderRadius: BorderRadius.circular(10),
          child: Semantics(
            label: iconOnly ? label : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              width: iconOnly ? 48 : null,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: TetoBoxStyle.decoration(
                context.appPalette,
                cornerRadius: 10,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: iconColor),
                  if (!iconOnly) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String _shortTestDate(DateTime value) {
  final local = value.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

String _providerStageSummary(BuildContext context, ProviderHealth health) {
  const stages = [
    ('search', 'Search'),
    ('title_matching', 'Title'),
    ('episode_lookup', 'Episode'),
    ('server_lookup', 'Server'),
    ('stream_extraction', 'Stream'),
  ];
  final current = stages.indexWhere((item) => item.$1 == health.lastTestStage);
  final passed = health.lastTestReason == 'compatible';
  final inconclusive = health.lastTestReason == 'test_title_unavailable';
  return stages.indexed
      .map((entry) {
        final (index, item) = entry;
        final marker = inconclusive
            ? index == current
                  ? '?'
                  : '—'
            : passed || index < current
            ? '✓'
            : index == current
            ? '✕'
            : '—';
        return '${context.tr(item.$2)} $marker';
      })
      .join(' • ');
}
