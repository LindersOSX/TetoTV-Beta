import 'dart:math' as math;

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/widgets/source_audio_badge.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:flutter/material.dart';

enum SourceCatalogKind { all, webStreams, manga }

/// The whole tile is one pointer/remote target during onboarding selection.
class SourceCatalogSelectionTile extends StatelessWidget {
  const SourceCatalogSelectionTile({
    required this.selected,
    required this.enabled,
    required this.onToggle,
    required this.child,
    this.focusNode,
    super.key,
  });

  final bool selected;
  final bool enabled;
  final VoidCallback onToggle;
  final FocusNode? focusNode;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TvFocusable(
      focusNode: focusNode,
      enabled: enabled,
      onPressed: onToggle,
      focusScale: 1,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: Container(
        decoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
                border: Border.all(color: context.appPalette.accent, width: 2),
              )
            : null,
        padding: const EdgeInsets.all(2),
        child: child,
      ),
    ),
  );
}

class SourceCatalogSelectionIndicator extends StatelessWidget {
  const SourceCatalogSelectionIndicator({
    required this.selected,
    this.unavailableLabel,
    super.key,
  });
  final bool selected;
  final String? unavailableLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          unavailableLabel != null
              ? Icons.info_outline_rounded
              : selected
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          color: selected ? context.appPalette.accent : null,
          size: 22,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: LocalizedText(
            unavailableLabel ?? (selected ? 'Selected' : 'Select'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// Shared source surface with readable names and bottom actions.
class SourceCatalogCard extends StatelessWidget {
  const SourceCatalogCard({
    required this.title,
    required this.subtitle,
    required this.technology,
    required this.action,
    this.host,
    this.details,
    this.uniformHeight = false,
    this.audioSupport,
    super.key,
  });

  static const spacing = 12.0;
  static int columnsFor(double width) => (width / 280).floor().clamp(1, 3);

  final String title;
  final String subtitle;
  final String? host;
  final String technology;
  final Widget? details;
  final Widget action;
  final SourceAudioSupport? audioSupport;

  /// Browse tiles reserve two name lines, metadata, and a bottom action row.
  /// Installed tiles with wrapping actions retain their natural height.
  final bool uniformHeight;

  @override
  Widget build(BuildContext context) => Container(
    height: uniformHeight ? _browseHeight(context) : null,
    padding: const EdgeInsets.all(12),
    decoration: TetoBoxStyle.decoration(context.appPalette),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SourceBrandLogo(technology: technology, size: 36),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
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
                    subtitle,
                    maxLines: uniformHeight ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      color: context.appPalette.mutedText,
                    ),
                  ),
                  if (host != null)
                    Text(
                      host!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appPalette.mutedText,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (audioSupport != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SourceAudioBadge(support: audioSupport!),
          ),
        ],
        if (details != null) ...[const SizedBox(height: 10), details!],
        if (uniformHeight) const Spacer(),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: action),
      ],
    ),
  );

  double _browseHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final header = math.max(
      36.0,
      scaler.scale(14) * 1.2 * 2 +
          3 +
          scaler.scale(11) * 1.2 +
          (host == null ? 0 : scaler.scale(10) * 1.5),
    );
    final actionRow = math.max(48.0, scaler.scale(12) * 1.5 * 2 + 18);
    // Anime badges must not make mixed anime/manga rows uneven.
    final audioRow = 8 + scaler.scale(10) * 1.3 + 8;
    return 24 + header + audioRow + 8 + actionRow;
  }
}

class SourceCardGrid extends StatelessWidget {
  const SourceCardGrid({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = SourceCatalogCard.columnsFor(constraints.maxWidth);
      final width =
          (constraints.maxWidth - SourceCatalogCard.spacing * (columns - 1)) /
          columns;
      return Wrap(
        spacing: SourceCatalogCard.spacing,
        runSpacing: SourceCatalogCard.spacing,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Normalize the different transparent margins in the supplied logos while
/// keeping their proportions and visible size consistent inside the tile.
class SourceBrandLogo extends StatelessWidget {
  const SourceBrandLogo({required this.technology, this.size = 44, super.key});
  final String technology;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: technology,
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Transform.scale(
          scale: technology == 'Aniyomi' ? 1.2 : 1,
          child: Image.asset(
            technology == 'Aniyomi'
                ? 'assets/branding/aniyomi_source.png'
                : 'assets/branding/seanime_source.png',
            fit: BoxFit.contain,
            cacheWidth: 128,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

class SourceTechnologyBadge extends StatelessWidget {
  const SourceTechnologyBadge({required this.label, super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: context.appPalette.background.withValues(alpha: .3),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: TetoBoxStyle.outline(context.appPalette)),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: context.appPalette.mutedText,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
