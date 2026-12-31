import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/layout/poster_card_geometry.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Same reserved caption, typography and visibility settings as Manga shelves.
/// A long title cannot shrink the adjacent poster artwork.
class MangaPosterCaption extends ConsumerWidget {
  const MangaPosterCaption({
    required this.title,
    required this.subtitle,
    this.progress,
    super.key,
  });
  final String title;
  final String subtitle;
  final double? progress;
  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    height:
        (ref.watch(settingsPreferencesProvider).showCardSubtitles
            ? defaultPosterCaptionHeight
            : 46) *
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              height: 1.05,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          if (ref.watch(
            settingsPreferencesProvider.select((p) => p.showCardSubtitles),
          ))
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: context.appPalette.mutedText,
              ),
            ),
          if (progress != null) ...[
            const SizedBox(height: 5),
            LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              color: context.appPalette.accentBright,
              backgroundColor: context.appPalette.primaryText.withValues(
                alpha: .18,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
