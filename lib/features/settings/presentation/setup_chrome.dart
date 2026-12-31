import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:flutter/material.dart';

/// The same outer surface used by the customization guide throughout setup.
class SetupPanel extends StatelessWidget {
  const SetupPanel({required this.child, this.enabled = true, super.key});
  final Widget child;
  // Narrow method choices already fill the viewport; avoid nested padding.
  final bool enabled;

  @override
  Widget build(BuildContext context) => !enabled
      ? child
      : Container(
          padding: EdgeInsets.all(context.isCompactWidth ? 18 : 22),
          decoration: TetoBoxStyle.decoration(
            context.appPalette,
            color: context.appPalette.surface,
          ),
          child: child,
        );
}

/// Shared guide/form card: accent icon, readable heading and quiet outline.
/// Dense playback controls can use an inline heading without shrinking text.
class SetupContentCard extends StatelessWidget {
  const SetupContentCard({
    required this.icon,
    required this.title,
    this.description,
    this.child,
    this.footer,
    this.compactHeading = false,
    super.key,
  });
  final IconData icon;
  final String title;
  final String? description;
  final Widget? child;
  final Widget? footer;
  final bool compactHeading;

  @override
  Widget build(BuildContext context) {
    final heading = LocalizedText(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );
    final leading = Icon(
      icon,
      size: 26,
      color: context.appPalette.accentBright,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TetoBoxStyle.decoration(context.appPalette),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compactHeading)
                Row(
                  children: [
                    leading,
                    const SizedBox(width: 10),
                    Expanded(child: heading),
                  ],
                )
              else ...[
                leading,
                const SizedBox(height: 10),
                heading,
              ],
              if (description case final text?) ...[
                const SizedBox(height: 6),
                LocalizedText(
                  text,
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    height: 1.35,
                  ),
                ),
              ],
              if (child case final content?) ...[
                const SizedBox(height: 12),
                content,
              ],
            ],
          ),
          if (footer case final detail?)
            Padding(padding: const EdgeInsets.only(top: 12), child: detail),
        ],
      ),
    );
  }
}

/// Equal-height cards on TV; a natural, scrollable stack on narrow screens.
class SetupCardRow extends StatelessWidget {
  const SetupCardRow({
    required this.children,
    this.breakpoint = 650,
    super.key,
  });
  final List<Widget> children;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      if (constraints.maxWidth >= breakpoint && children.length > 1) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: children[i]),
              ],
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            children[i],
          ],
        ],
      );
    },
  );
}

/// One quiet, theme-aware canvas throughout onboarding. No blur or animation
/// is needed behind setup controls on lower-powered TVs.
class SetupBackdrop extends StatelessWidget {
  const SetupBackdrop({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(.7, -.9),
        radius: 1.35,
        colors: [
          context.appPalette.accent.withValues(alpha: .1),
          context.appPalette.background,
          context.appPalette.background,
        ],
        stops: const [0, .5, 1],
      ),
    ),
    child: child,
  );
}

/// Matches Settings' leading-icon section headings while keeping copy short
/// and leaving the main controls in the same predictable place.
class SetupSectionHeading extends StatelessWidget {
  const SetupSectionHeading({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: compact ? 42 : 48,
          height: compact ? 42 : 48,
          decoration: TetoBoxStyle.decoration(
            palette,
            color: palette.selectableSurface,
          ),
          child: Icon(
            icon,
            size: compact ? 23 : 26,
            color: palette.accentBright,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LocalizedText(
                title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: compact ? 24 : 30,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 7),
              LocalizedText(
                subtitle,
                style: TextStyle(
                  color: palette.mutedText,
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
