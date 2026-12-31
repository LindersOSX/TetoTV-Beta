import 'dart:convert';

enum CaptionPositionAnchor { top, center, bottom }

enum CaptionPositionPreset { original, bottom, raised, center, top, custom }

/// A text-cue anchor and its vertical screen percentage. Untouched installs
/// retain authored positioning (and existing per-show height preferences).
class CaptionPosition {
  const CaptionPosition({
    this.enabled = false,
    this.anchor = CaptionPositionAnchor.bottom,
    this.percent = 95,
  });

  final bool enabled;
  final CaptionPositionAnchor anchor;
  final double percent;

  // Reserve space for the cue to grow inward instead of positioning a top
  // edge at the very bottom (or a bottom edge at the very top) of the frame.
  double get minimum => anchor == CaptionPositionAnchor.top ? 5 : 20;
  double get maximum => anchor == CaptionPositionAnchor.bottom ? 95 : 80;
  double get safePercent => percent.isFinite
      ? percent.clamp(minimum, maximum)
      : anchor == CaptionPositionAnchor.top
      ? 5
      : anchor == CaptionPositionAnchor.center
      ? 50
      : 95;

  static CaptionPosition fromPreset(CaptionPositionPreset preset) =>
      switch (preset) {
        CaptionPositionPreset.original => const CaptionPosition(),
        CaptionPositionPreset.bottom ||
        CaptionPositionPreset.custom => const CaptionPosition(enabled: true),
        CaptionPositionPreset.raised => const CaptionPosition(
          enabled: true,
          percent: 82,
        ),
        CaptionPositionPreset.center => const CaptionPosition(
          enabled: true,
          anchor: CaptionPositionAnchor.center,
          percent: 50,
        ),
        CaptionPositionPreset.top => const CaptionPosition(
          enabled: true,
          anchor: CaptionPositionAnchor.top,
          percent: 5,
        ),
      };

  CaptionPositionPreset get preset {
    if (!enabled) return CaptionPositionPreset.original;
    for (final value in CaptionPositionPreset.values) {
      if (value != CaptionPositionPreset.original &&
          value != CaptionPositionPreset.custom &&
          this == fromPreset(value)) {
        return value;
      }
    }
    return CaptionPositionPreset.custom;
  }

  String encode() => jsonEncode({
    'enabled': enabled,
    'anchor': anchor.name,
    'percent': safePercent,
  });

  static CaptionPosition decode(String? value) {
    if (value == null || value.length > 256) return const CaptionPosition();
    try {
      final raw = jsonDecode(value);
      if (raw is! Map ||
          raw['enabled'] is! bool ||
          raw['percent'] is! num ||
          !(raw['percent'] as num).isFinite) {
        return const CaptionPosition();
      }
      final anchor = CaptionPositionAnchor.values
          .where((v) => v.name == raw['anchor'])
          .firstOrNull;
      if (anchor == null) return const CaptionPosition();
      return CaptionPosition(
        enabled: raw['enabled'] as bool,
        anchor: anchor,
        percent: (raw['percent'] as num).toDouble().clamp(5, 95),
      );
    } catch (_) {
      return const CaptionPosition();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CaptionPosition &&
      enabled == other.enabled &&
      anchor == other.anchor &&
      safePercent == other.safePercent;
  @override
  int get hashCode => Object.hash(enabled, anchor, safePercent);
}

extension CaptionPositionPresetLabel on CaptionPositionPreset {
  String get label => switch (this) {
    CaptionPositionPreset.original => 'Original position',
    CaptionPositionPreset.bottom => 'Bottom',
    CaptionPositionPreset.raised => 'Raised',
    CaptionPositionPreset.center => 'Center',
    CaptionPositionPreset.top => 'Top',
    CaptionPositionPreset.custom => 'Custom position',
  };
}
