import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:flutter/widgets.dart';

/// Catalog duration is the average episode length, not the current playback
/// position. Missing or invalid duration never creates a placeholder or dot.
String catalogEpisodeCountLabel(
  BuildContext context, {
  required Object episodes,
  int? durationMinutes,
}) {
  final count = context.tr('{value1} episodes', {'value1': episodes});
  if (durationMinutes == null || durationMinutes <= 0) return count;
  return '$count • ${context.tr('{value1}m', {'value1': durationMinutes})}';
}
