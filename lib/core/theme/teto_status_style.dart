import 'package:anime_tv/core/theme/app_theme_palette.dart';
import 'package:flutter/material.dart';

/// Semantic colors stay recognizable across themes. Their surfaces still
/// come from the selected palette, and foregrounds adapt to their contrast.
enum TetoStatusTone {
  info(Icons.info_outline_rounded),
  success(Icons.check_circle_outline_rounded),
  warning(Icons.warning_amber_rounded),
  error(Icons.error_outline_rounded);

  const TetoStatusTone(this.icon);
  final IconData icon;

  Color _seed(AppThemePalette palette) => switch (this) {
    info => palette.accentBright,
    success => const Color(0xFF65D6A0),
    warning => const Color(0xFFFFC16B),
    error => const Color(0xFFFF8591),
  };

  Color surface(AppThemePalette palette) =>
      Color.alphaBlend(_seed(palette).withValues(alpha: .09), palette.surface);

  Color foreground(AppThemePalette palette, {Color? on, double tint = 0}) {
    final background = on ?? surface(palette);
    final seed = _seed(palette);
    final fallback = contrastForeground(background);
    for (final blend in const [0.0, .15, .3, .45, .6, .75, .9]) {
      final color = Color.lerp(seed, fallback, blend)!;
      final tinted = Color.alphaBlend(
        color.withValues(alpha: tint),
        background,
      );
      if (contrastRatio(color, tinted) >= 4.5) return color;
    }
    return fallback;
  }

  Color border(AppThemePalette palette, {Color? on}) =>
      foreground(palette, on: on).withValues(alpha: .45);

  Color text(AppThemePalette palette) {
    final background = surface(palette);
    return contrastRatio(palette.primaryText, background) >= 4.5
        ? palette.primaryText
        : contrastForeground(background);
  }
}
