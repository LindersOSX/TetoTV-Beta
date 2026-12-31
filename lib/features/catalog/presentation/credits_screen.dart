import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CreditsScreen extends ConsumerWidget {
  const CreditsScreen({required this.mediaId, super.key});
  final int mediaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(animeDetailsProvider(mediaId));
    final preference = ref.watch(titleLanguagePreferenceProvider);
    return Scaffold(
      backgroundColor: context.appPalette.background,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TetoBackButton(
                  key: const ValueKey('credits-back'),
                  autofocus: true,
                  onPressed: context.pop,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Cast & crew'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        details.asData?.value.displayTitle(preference) ?? '',
                        maxLines: 1,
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
              child: details.when(
                loading: () => const TetoBrowseLoading(),
                error: (_, _) => TetoBrowseStatus(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load credits',
                  message: 'Check your connection and try again.',
                  actions: TetoRetryButton(
                    onPressed: () =>
                        ref.invalidate(animeDetailsProvider(mediaId)),
                  ),
                ),
                data: (anime) => _CreditsContent(anime: anime),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditsContent extends StatelessWidget {
  const _CreditsContent({required this.anime});
  final AnimeSummary anime;

  @override
  Widget build(BuildContext context) {
    if (anime.studios.isEmpty &&
        anime.characters.isEmpty &&
        anime.staff.isEmpty) {
      return const TetoBrowseStatus(
        icon: Icons.people_outline_rounded,
        title: 'No credits available',
        message:
            'The catalog has no cast or crew information for this show yet.',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // All entries are built so remote traversal can reach the next row even
        // before it scrolls into view. Cast is bounded by the details query.
        final columns = (constraints.maxWidth / 310).floor().clamp(1, 5);
        final cardWidth =
            (constraints.maxWidth - (columns - 1) * 12 - 8) / columns;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (anime.studios.isNotEmpty) ...[
                const _CreditHeading('Studios'),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final studio in anime.studios)
                      _CreditLink(
                        key: ValueKey('studio-${studio.id}'),
                        route:
                            '/studio/${studio.id}?name=${Uri.encodeComponent(studio.name)}',
                        label: studio.name,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.apartment_rounded,
                                size: 20,
                                color: context.appPalette.accentBright,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  studio.name,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
              ],
              if (anime.characters.isNotEmpty) ...[
                const _CreditHeading('Characters & English cast'),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final character in anime.characters)
                      SizedBox(
                        width: cardWidth,
                        child: _CharacterCard(character: character),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
              ],
              if (anime.staff.isNotEmpty) ...[
                const _CreditHeading('Staff'),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final person in anime.staff)
                      SizedBox(
                        width: cardWidth,
                        child: _CreditLink(
                          key: ValueKey('staff-${person.id}'),
                          route:
                              '/staff/${person.id}?name=${Uri.encodeComponent(person.name)}',
                          label: person.name,
                          child: SizedBox(
                            height:
                                68 *
                                MediaQuery.textScalerOf(context).scale(14) /
                                14,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 52,
                                  child: NetworkArtwork(
                                    url: person.imageUrl,
                                    cacheWidth: 120,
                                    icon: Icons.person_outline_rounded,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    person.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CreditHeading extends StatelessWidget {
  const _CreditHeading(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      context.tr(label).toUpperCase(),
      style: TextStyle(
        color: context.appPalette.accentBright,
        fontSize: 12,
        fontWeight: FontWeight.w900,
        letterSpacing: 1,
      ),
    ),
  );
}

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({required this.character});
  final AnimeCharacter character;

  @override
  Widget build(BuildContext context) {
    final voice = character.voiceActor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CreditLink(
          key: ValueKey('character-${character.id}'),
          route: '/character/${character.id}',
          label: character.name,
          child: SizedBox(
            height: 98 * MediaQuery.textScalerOf(context).scale(14) / 14,
            child: Row(
              children: [
                SizedBox(
                  width: 70,
                  child: NetworkArtwork(
                    url: character.imageUrl,
                    cacheWidth: 160,
                    icon: Icons.person_outline_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        character.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (character.role != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          context.tr(switch (character.role) {
                            'MAIN' => 'Main character',
                            'SUPPORTING' => 'Supporting character',
                            _ => 'Character',
                          }),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.appPalette.mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
        if (voice != null) ...[
          const SizedBox(height: 5),
          _CreditLink(
            key: ValueKey('voice-${character.id}-${voice.id}'),
            route: '/staff/${voice.id}?name=${Uri.encodeComponent(voice.name)}',
            label: context.tr('Voice actor: {name}', {'name': voice.name}),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              child: Row(
                children: [
                  Icon(
                    Icons.mic_rounded,
                    size: 18,
                    color: context.appPalette.accentBright,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('EN: {value1}', {'value1': voice.name}),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Each character and actor is independently selectable. Popping a profile
/// restores the exact card, including when it was below the fold.
class _CreditLink extends StatefulWidget {
  const _CreditLink({
    required this.route,
    required this.label,
    required this.child,
    super.key,
  });
  final String route;
  final String label;
  final Widget child;

  @override
  State<_CreditLink> createState() => _CreditLinkState();
}

class _CreditLinkState extends State<_CreditLink> {
  final _focusNode = FocusNode();
  bool _opening = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await context.push<void>(widget.route);
    } finally {
      if (mounted) {
        _opening = false;
        _focusNode.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    button: true,
    child: TvFocusable(
      focusNode: _focusNode,
      onPressed: _open,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: widget.child,
      ),
    ),
  );
}
