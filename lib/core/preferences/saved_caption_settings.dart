import 'package:anime_tv/core/preferences/caption_position.dart';

enum CaptionPreferenceScope { global, series }

/// Portable preferences only: never persist episode-local track IDs or URLs.
class SavedCaptionSettings {
  const SavedCaptionSettings({
    this.mode = 'automatic',
    this.language = 'eng',
    this.textColor = 0xFFFFFFFF,
    this.backgroundColor = 0x00000000,
    this.outlineColor = 0xFF000000,
    this.outlineWidth = 2.5,
    this.textSize = 34,
    this.position = const CaptionPosition(),
  });

  final String mode;
  final String language;
  final int textColor, backgroundColor, outlineColor;
  final double outlineWidth, textSize;
  final CaptionPosition position;

  Map<String, Object?> toJson() => {
    'mode': mode,
    'language': language,
    'textColor': textColor,
    'backgroundColor': backgroundColor,
    'outlineColor': outlineColor,
    'outlineWidth': outlineWidth,
    'textSize': textSize,
    'position': position.encode(),
  };

  static SavedCaptionSettings? fromJson(Object? value) {
    if (value is! Map) return null;
    int color(String key, int fallback) =>
        value[key] is int ? (value[key] as int).clamp(0, 0xFFFFFFFF) : fallback;
    double number(String key, double fallback, double min, double max) {
      final number = value[key];
      return number is num && number.isFinite
          ? number.toDouble().clamp(min, max)
          : fallback;
    }

    final language = value['language'];
    return SavedCaptionSettings(
      mode: const {'automatic', 'enabled', 'disabled'}.contains(value['mode'])
          ? value['mode'] as String
          : 'automatic',
      language:
          language is String && RegExp(r'^[a-zA-Z-]{2,16}$').hasMatch(language)
          ? language
          : 'eng',
      textColor: color('textColor', 0xFFFFFFFF),
      backgroundColor: color('backgroundColor', 0),
      outlineColor: color('outlineColor', 0xFF000000),
      outlineWidth: number('outlineWidth', 2.5, 0, 8),
      textSize: number('textSize', 34, 12, 60),
      position: CaptionPosition.decode(
        value['position'] is String ? value['position'] as String : null,
      ),
    );
  }
}
