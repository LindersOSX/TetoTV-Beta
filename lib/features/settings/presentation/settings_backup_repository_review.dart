import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter/material.dart';

/// Read-only: reviewing a URL never fetches a repository or approves code.
class SettingsBackupRepositoryReview extends StatelessWidget {
  const SettingsBackupRepositoryReview({required this.links, super.key});
  final List<SettingsBackupSourceLink> links;

  @override
  Widget build(BuildContext context) {
    if (links.isEmpty) return const SizedBox.shrink();
    final palette = context.appPalette;
    return Column(
      key: const ValueKey('backup-repository-review'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LocalizedText(
          'These repository and source links are included in this import. Access parameters are hidden.',
        ),
        for (var i = 0; i < links.length; i++) ...[
          const SizedBox(height: 16),
          Text(
            context.tr(switch (links[i].kind) {
              SettingsBackupLinkKind.animeRepositories =>
                'Anime extension repositories',
              SettingsBackupLinkKind.mangaRepositories =>
                'Manga extension repositories',
              SettingsBackupLinkKind.webRepositories =>
                'Web extension repositories',
              SettingsBackupLinkKind.torrentManifests =>
                'Torrent source manifests',
              SettingsBackupLinkKind.mangaCatalogs => 'Manga catalogs',
            }),
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: palette.accentBright),
          ),
          const SizedBox(height: 4),
          SelectableText(
            links[i].url,
            key: ValueKey('backup-repository-link-$i'),
            textDirection: TextDirection.ltr,
          ),
        ],
      ],
    );
  }
}
