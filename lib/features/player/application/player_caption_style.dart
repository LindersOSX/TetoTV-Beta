import 'package:anime_tv/core/preferences/caption_position.dart';

/// One appearance contract for initial opens, live HUD changes and both engines.
class PlayerCaptionStyle {
  const PlayerCaptionStyle({
    required this.textSize,
    required this.textColor,
    required this.backgroundColor,
    required this.outlineColor,
    required this.outlineWidth,
    this.position = const CaptionPosition(),
    this.fallbackPosition = 100,
  });

  final double textSize;
  final int textColor;
  final int backgroundColor;
  final int outlineColor;
  final double outlineWidth;
  final CaptionPosition position;
  final int fallbackPosition;

  // Preserve authored ASS styling for untouched defaults. Explicit custom
  // appearance must be allowed to override embedded text sizes/colors.
  bool get overridesSourceStyle =>
      textSize != 34 ||
      textColor != 0xFFFFFFFF ||
      backgroundColor != 0 ||
      outlineColor != 0xFF000000 ||
      outlineWidth != 2.5;

  Map<String, String> get mpvProperties => {
    'sub-font-size': '55',
    'sub-scale': '${textSize.clamp(12, 60) / 34}',
    'sub-border-size': '${outlineWidth.clamp(0, 8)}',
    'sub-border-color': _mpvColor(outlineColor),
    'sub-color': _mpvColor(textColor),
    'sub-back-color': _mpvColor(backgroundColor),
    'sub-border-style': ((backgroundColor >> 24) & 0xFF) == 0
        ? 'outline-and-shadow'
        : 'background-box',
    // Explicit positioning must also work for authored ASS alignment tags.
    // Original mode restores the existing authored-style behavior.
    'sub-ass-override': position.enabled
        ? 'strip'
        : overridesSourceStyle
        ? 'force'
        : 'scale',
    'sub-align-y': position.enabled ? position.anchor.name : 'bottom',
    'sub-margin-y':
        !position.enabled || position.anchor == CaptionPositionAnchor.center
        ? '34'
        : '${(position.anchor == CaptionPositionAnchor.top ? position.safePercent : 100 - position.safePercent) * 7.2}',
    'sub-pos': position.enabled
        ? '${position.anchor == CaptionPositionAnchor.center ? 100 + position.safePercent - 50 : 100}'
        : '${fallbackPosition.clamp(0, 100)}',
  };

  Map<String, Object> get media3Options => {
    'subtitleSize': textSize.clamp(12, 60),
    'subtitleColor': textColor,
    'subtitleOutlineColor': outlineColor,
    'subtitleOutlineWidth': outlineWidth.clamp(0, 8),
    'subtitleBackground': backgroundColor,
    'subtitleBold': true,
    'subtitleOverrideStyles': overridesSourceStyle,
    'subtitlePosition': position.enabled
        ? position.safePercent
        : fallbackPosition.clamp(0, 100),
    'subtitleOverridePosition': position.enabled,
    'subtitleVerticalAnchor': position.anchor.name,
  };

  static String _mpvColor(int argb) =>
      '#${(argb & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
