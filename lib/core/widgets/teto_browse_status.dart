import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:flutter/material.dart';

/// Shared loading, error and no-content treatment for browsing and sources.
/// The surrounding screen owns actions and focus order; this only presents
/// the status directly on the page, without changing card or artwork proportions.
class TetoBrowseStatus extends StatelessWidget {
  const TetoBrowseStatus({
    required this.icon,
    required this.title,
    required this.message,
    this.actions,
    this.indicator,
    this.tone = TetoStatusTone.info,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? actions;
  final Widget? indicator;
  final TetoStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Padding(
                  key: const ValueKey('browse-status-panel'),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        key: const ValueKey('browse-status-icon'),
                        width: 70,
                        height: 70,
                        decoration: TetoBoxStyle.decoration(
                          palette,
                          color: tone == TetoStatusTone.info
                              ? palette.accent.withValues(alpha: .16)
                              : tone.surface(palette),
                        ),
                        child: indicator == null
                            ? Icon(
                                icon,
                                size: 34,
                                color: tone == TetoStatusTone.info
                                    ? palette.accentBright
                                    : tone.foreground(palette),
                              )
                            : Padding(
                                padding: const EdgeInsets.all(19),
                                child: indicator,
                              ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.tr(title),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          context.tr(message),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: palette.mutedText),
                        ),
                      ],
                      if (actions != null) ...[
                        const SizedBox(height: 18),
                        actions!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TetoBrowseLoading extends StatelessWidget {
  const TetoBrowseLoading({
    this.title = 'Loading',
    this.message = '',
    this.actions,
    super.key,
  });

  final String title;
  final String message;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr(title),
    liveRegion: true,
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  key: const ValueKey('browse-loading'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 42,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: context.appPalette.accentBright,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      context.tr(title),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        context.tr(message),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: context.appPalette.mutedText,
                        ),
                      ),
                    ],
                    if (actions != null) ...[
                      const SizedBox(height: 18),
                      actions!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A consistent, remote-friendly recovery action; focus only adds an outline.
class TetoRetryButton extends StatelessWidget {
  const TetoRetryButton({
    required this.onPressed,
    this.autofocus = false,
    this.focusNode,
    this.onKeyEvent,
    this.onFocusChanged,
    this.enabled = true,
    this.compact = false,
    this.label = 'Retry',
    this.icon = Icons.refresh_rounded,
    super.key,
  });

  final VoidCallback onPressed;
  final bool autofocus;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;
  final ValueChanged<bool>? onFocusChanged;
  final String label;
  final IconData icon;
  final bool enabled;
  final bool compact;

  @override
  Widget build(BuildContext context) => TvFocusable(
    onPressed: onPressed,
    autofocus: autofocus,
    focusNode: focusNode,
    onKeyEvent: onKeyEvent,
    onFocusChanged: onFocusChanged,
    enabled: enabled,
    child: Container(
      constraints: BoxConstraints(minHeight: compact ? 36 : 52),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 20,
        vertical: compact ? 8 : 12,
      ),
      decoration: TetoBoxStyle.decoration(context.appPalette),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: context.appPalette.accentBright,
            size: compact ? 16 : 20,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              context.tr(label),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Standard recovery treatment. Callers provide useful fixed explanations,
/// never raw exception text, and own the actual retry/navigation operation.
class TetoBrowseError extends StatelessWidget {
  const TetoBrowseError({
    required this.title,
    required this.message,
    this.onRetry,
    this.onBack,
    this.autofocus = true,
    super.key,
  });
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: TetoBrowseStatus(
      icon: Icons.error_outline_rounded,
      tone: TetoStatusTone.error,
      title: title,
      message: message,
      actions: onRetry == null && onBack == null
          ? null
          : Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                if (onRetry != null)
                  TetoRetryButton(onPressed: onRetry!, autofocus: autofocus),
                if (onBack != null)
                  TetoRetryButton(
                    onPressed: onBack!,
                    label: 'Go back',
                    icon: Icons.arrow_back_rounded,
                    autofocus: autofocus && onRetry == null,
                  ),
              ],
            ),
    ),
  );
}
