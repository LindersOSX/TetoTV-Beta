import 'package:flutter/widgets.dart';

/// Aligns the label's letter body with a centered icon, not the line's leading.
/// Use the current font's baseline and scaled cap-height target so changing
/// font metrics or accessibility text size cannot move the label independently.
/// Descenders remain below that shared baseline, as in normal typography.
double iconLabelVerticalOffset(BuildContext context, TextStyle style) {
  final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
  final scaler = MediaQuery.textScalerOf(context);
  final painter = TextPainter(
    text: TextSpan(text: 'H', style: effectiveStyle),
    textDirection: Directionality.of(context),
    textScaler: scaler,
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  )..layout();
  final line = painter.computeLineMetrics().single;
  // Roboto and the app's Noto font have a cap height of about .72 em.
  final halfCapHeight = scaler.scale(effectiveStyle.fontSize ?? 14) * .36;
  final offset = line.height / 2 + halfCapHeight - line.baseline;
  painter.dispose();
  return offset;
}
