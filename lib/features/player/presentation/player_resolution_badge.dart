import 'dart:math' as math;

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Decoder-reported video pixels, never the screen size or release filename.
@immutable
class PlayerVideoResolution {
  const PlayerVideoResolution._(this.width, this.height);

  static PlayerVideoResolution? fromDimensions(int? width, int? height) =>
      width != null && height != null && width > 0 && height > 0
      ? PlayerVideoResolution._(width, height)
      : null;

  final int width;
  final int height;

  // Preserve non-standard/cropped dimensions instead of advertising a higher
  // tier. Use the short edge so portrait/rotated video has the same label.
  String get label => switch (math.min(width, height)) {
    2160 => '4K',
    4320 => '8K',
    final pixels => '${pixels}p',
  };
}

/// A passive status pill: no extra D-pad stop, action or always-on overlay.
class PlayerResolutionBadge extends StatelessWidget {
  const PlayerResolutionBadge({
    required this.resolution,
    this.embedded = false,
    super.key,
  });

  final PlayerVideoResolution resolution;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final description = context
        .tr('Current video resolution: {resolution} ({width} × {height})', {
          'resolution': resolution.label,
          'width': resolution.width,
          'height': resolution.height,
        });
    return Semantics(
      label: description,
      child: ExcludeSemantics(
        child: Tooltip(
          message: description,
          excludeFromSemantics: true,
          child: Container(
            key: const ValueKey('player-resolution-pill'),
            padding: embedded
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: embedded
                ? null
                : BoxDecoration(
                    color: palette.accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: palette.accent.withValues(alpha: .35),
                    ),
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!embedded) ...[
                  Icon(
                    Icons.aspect_ratio_rounded,
                    size: 14,
                    color: palette.accentBright,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  resolution.label,
                  maxLines: 1,
                  style: TextStyle(
                    color: palette.accentBright,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
