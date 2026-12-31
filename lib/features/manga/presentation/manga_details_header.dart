import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/features/catalog/presentation/expandable_synopsis.dart';
import 'package:flutter/material.dart';

/// Shared show-style hierarchy for extension and OPDS manga details.
/// Cover loading remains owned by MangaArtwork and its existing trust boundary.
class MangaDetailsHeader extends StatelessWidget {
  const MangaDetailsHeader({
    required this.title,
    required this.cover,
    required this.subtitle,
    this.description,
    this.descriptionLoading = false,
    this.descriptionSource,
    this.author,
    this.artist,
    this.genre,
    this.synopsisFocusNode,
    this.onSynopsisKeyEvent,
    super.key,
  });
  final String title;
  final Widget cover;
  final String subtitle;
  final String? description;
  final bool descriptionLoading;
  final String? descriptionSource;
  final String? author;
  final String? artist;
  final String? genre;
  final FocusNode? synopsisFocusNode;
  final FocusOnKeyEventCallback? onSynopsisKeyEvent;

  String _plain(String value) => value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .trim();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 600;
      final palette = context.appPalette;
      return Container(
        key: const ValueKey('manga-details-header'),
        padding: EdgeInsets.all(compact ? 16 : 24),
        decoration: TetoBoxStyle.translucentPanelDecoration(palette),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
                  child: SizedBox(
                    width: compact ? 96 : 150,
                    height: compact ? 134 : 210,
                    child: cover,
                  ),
                ),
                SizedBox(width: compact ? 16 : 26),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: compact ? 4 : 3,
                        overflow: TextOverflow.ellipsis,
                        style:
                            (compact
                                    ? Theme.of(context).textTheme.titleLarge
                                    : Theme.of(
                                        context,
                                      ).textTheme.headlineMedium)
                                ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.mutedText,
                        ),
                      ),
                      if (author?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 12),
                        Text(
                          _plain(author!),
                          style: TextStyle(
                            color: palette.accentBright,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (artist?.trim().isNotEmpty == true &&
                          artist != author) ...[
                        const SizedBox(height: 4),
                        Text(
                          _plain(artist!),
                          style: TextStyle(color: palette.mutedText),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (genre?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 16),
              Text(
                _plain(genre!),
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: palette.accentBright),
              ),
            ],
            if (description?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 16),
              Text(
                context.tr('About this manga'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              ExpandableSynopsis(
                text: _plain(description!),
                focusNode: synopsisFocusNode,
                onKeyEvent: onSynopsisKeyEvent,
                maxLines: 6,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.45),
              ),
              if (descriptionSource != null) ...[
                const SizedBox(height: 8),
                Text(
                  context.tr('Synopsis from {source}', {
                    'source': descriptionSource!,
                  }),
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: palette.mutedText),
                ),
              ],
            ] else ...[
              const SizedBox(height: 16),
              if (descriptionLoading)
                Row(
                  children: [
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(context.tr('Loading description…'))),
                  ],
                )
              else
                Text(
                  context.tr('No description available for this manga.'),
                  style: TextStyle(color: palette.mutedText),
                ),
            ],
          ],
        ),
      );
    },
  );
}
