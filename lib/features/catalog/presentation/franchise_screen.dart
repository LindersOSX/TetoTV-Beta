import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class FranchiseScreen extends ConsumerWidget {
  const FranchiseScreen({required this.mediaId, super.key});
  final int mediaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final franchise = ref.watch(franchiseProvider(mediaId));
    final preference = ref.watch(titleLanguagePreferenceProvider);
    return Scaffold(
      backgroundColor: context.appPalette == AppThemePalette.defaults
          ? Colors.black
          : context.appPalette.background,
      body: SafeArea(
        minimum: const EdgeInsets.fromLTRB(34, 24, 34, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TetoBackButton(autofocus: true, onPressed: context.pop),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Recommended watch order'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        context.tr(
                          'Prequels, sequels, movies, OVAs, specials, and spin-offs',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.appPalette.mutedText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: franchise.when(
                loading: () =>
                    const TetoBrowseLoading(title: 'Loading watch order'),
                error: (_, _) => TetoBrowseError(
                  title: 'Could not load watch order',
                  message:
                      'The catalog could not be reached. Please try again.',
                  onRetry: () => ref.invalidate(franchiseProvider(mediaId)),
                  onBack: context.pop,
                  autofocus: false,
                ),
                data: (entries) {
                  if (entries.isEmpty) {
                    return const TetoBrowseStatus(
                      icon: Icons.video_library_outlined,
                      title: 'No related titles',
                      message:
                          'The catalog has no watch order for this title yet.',
                    );
                  }
                  final badgeByMediaId = <int, String>{
                    for (var index = 0; index < entries.length; index++)
                      entries[index].anime.id:
                          '#${index + 1} · ${context.tr(entries[index].formatLabel)} · ${context.tr(entries[index].relationLabel)}',
                  };
                  return CatalogGrid(
                    items: [for (final entry in entries) entry.anime],
                    titlePreference: preference,
                    autofocus: false,
                    itemBadgeText: (anime) => badgeByMediaId[anime.id],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
