import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:anime_tv/features/catalog/presentation/expandable_synopsis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CharacterDetailsScreen extends ConsumerWidget {
  const CharacterDetailsScreen({required this.characterId, super.key});
  final int characterId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(characterDetailsProvider(characterId));
    return Scaffold(
      backgroundColor: context.appPalette.background,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TetoBackButton(autofocus: true, onPressed: context.pop),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    context.tr('Character'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: details.when(
                loading: () => const TetoBrowseLoading(),
                error: (_, _) => TetoBrowseStatus(
                  icon: Icons.person_off_outlined,
                  title: 'Could not load character',
                  message: 'Check your connection and try again.',
                  actions: TetoRetryButton(
                    onPressed: () =>
                        ref.invalidate(characterDetailsProvider(characterId)),
                  ),
                ),
                data: (character) => _CharacterProfile(
                  key: ValueKey(character.id),
                  character: character,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharacterProfile extends StatefulWidget {
  const _CharacterProfile({required this.character, super.key});
  final CatalogCharacterDetails character;

  @override
  State<_CharacterProfile> createState() => _CharacterProfileState();
}

class _CharacterProfileState extends State<_CharacterProfile> {
  bool _showSpoilers = false;

  @override
  Widget build(BuildContext context) {
    final character = widget.character;
    final biography = character.biography(showSpoilers: _showSpoilers);
    final birthday = character.birthMonth == null || character.birthDay == null
        ? null
        : TetoLocalizations.of(context).monthDay(
            DateTime(2000, character.birthMonth!, character.birthDay!),
          );
    final facts = <String, String?>{
      'Age': character.age,
      'Gender': character.gender,
      'Birthday': birthday,
      'Blood type': character.bloodType,
    };
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(character.name, style: Theme.of(context).textTheme.headlineMedium),
        if (character.nativeName != null &&
            character.nativeName != character.name) ...[
          const SizedBox(height: 5),
          Text(
            character.nativeName!,
            style: TextStyle(color: context.appPalette.mutedText),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final fact in facts.entries)
              if (fact.value != null &&
                  plainCharacterBiography(fact.value!).isNotEmpty)
                Container(
                  constraints: const BoxConstraints(maxWidth: 240),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: TetoBoxStyle.decoration(context.appPalette),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(fact.key),
                        style: TextStyle(
                          color: context.appPalette.mutedText,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        plainCharacterBiography(fact.value!),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          context.tr('About'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        ExpandableSynopsis(
          key: ValueKey(_showSpoilers),
          text: biography.isEmpty
              ? context.tr('No biography available yet.')
              : biography,
          maxLines: 6,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
        ),
        if (character.hasSpoilers) ...[
          const SizedBox(height: 14),
          TvFocusable(
            key: const ValueKey('character-spoilers'),
            onPressed: () => setState(() => _showSpoilers = !_showSpoilers),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: TetoBoxStyle.decoration(context.appPalette),
              child: Text(
                context.tr(_showSpoilers ? 'Hide spoilers' : 'Show spoilers'),
              ),
            ),
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final portrait = ClipRRect(
          borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
          child: SizedBox(
            width: compact ? 140 : 200,
            height: compact ? 196 : 280,
            child: NetworkArtwork(
              url: character.imageUrl,
              cacheWidth: 400,
              icon: Icons.person_outline_rounded,
            ),
          ),
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [portrait, const SizedBox(height: 20), info],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    portrait,
                    const SizedBox(width: 28),
                    Expanded(child: info),
                  ],
                ),
        );
      },
    );
  }
}
