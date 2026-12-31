import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:flutter/material.dart';

/// Inline counterpart to the shared browse error/empty states. The caller
/// owns its actions and focus targets, so using a banner does not move focus.
class TetoStatusBanner extends StatelessWidget {
  const TetoStatusBanner({
    required this.tone,
    required this.message,
    this.title,
    this.details,
    this.actions = const [],
    super.key,
  });

  final TetoStatusTone tone;
  final String message;
  final String? title;
  final String? details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final theme = Theme.of(context).textTheme;
    final text = tone.text(palette);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(TetoUiSpace.control),
        decoration: BoxDecoration(
          color: tone.surface(palette),
          border: Border.all(color: tone.border(palette)),
          borderRadius: BorderRadius.circular(TetoUiSpace.surfaceRadius),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(tone.icon, color: tone.foreground(palette), size: 20),
            const SizedBox(width: TetoUiSpace.control),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title case final title?)
                    Text(title, style: theme.titleSmall?.copyWith(color: text)),
                  Text(message, style: theme.bodyMedium?.copyWith(color: text)),
                  if (details case final details?) ...[
                    const SizedBox(height: TetoUiSpace.compact),
                    Text(
                      details,
                      style: theme.bodySmall?.copyWith(color: text),
                    ),
                  ],
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: TetoUiSpace.compact),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: TetoUiSpace.compact,
                      runSpacing: TetoUiSpace.compact,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
