import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/poster_metadata_overlay.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Describes the anime's versions, never the audio tracks of a selected stream.
/// Keep an original-language tag visible while English-dub metadata loads.
class PosterAudioBadge extends ConsumerWidget {
  const PosterAudioBadge({
    required this.malId,
    required this.hasJapaneseVoiceCast,
    this.countryOfOrigin,
    super.key,
  });
  final int? malId;
  final bool hasJapaneseVoiceCast;
  final String? countryOfOrigin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = _posterAvailability(
      ref.watch(animeDubCatalogProvider).valueOrNull,
      malId: malId,
    );
    final (label, explanation) = _audioLabel(availability);
    return Semantics(
      label: context.tr(explanation),
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Container(
            key: ValueKey('poster-audio-$malId'),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xEC20252B),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: Colors.white.withValues(alpha: .18)),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The version tag shares the score/year strip across every anime row.
class PosterAnimeMetadataOverlay extends ConsumerWidget {
  const PosterAnimeMetadataOverlay({
    this.score,
    this.releaseYear,
    this.status,
    this.malId,
    this.hasJapaneseVoiceCast = false,
    this.countryOfOrigin,
    this.showAudio = true,
    super.key,
  });
  final double? score;
  final int? releaseYear;
  final String? status;
  final int? malId;
  final bool hasJapaneseVoiceCast;
  final String? countryOfOrigin;
  final bool showAudio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = showAudio
        ? _posterAvailability(
            ref.watch(animeDubCatalogProvider).valueOrNull,
            malId: malId,
          )
        : null;
    final (label, explanation) = availability == null
        ? (null, null)
        : _audioLabel(availability);
    if (score == null && releaseYear == null && label == null) {
      return const SizedBox.shrink();
    }
    return PosterMetadataOverlay(
      score: score,
      releaseYear: releaseYear,
      audioLabel: label,
      audioExplanation: explanation == null ? null : context.tr(explanation),
    );
  }
}

AnimeAudioAvailability _posterAvailability(
  AnimeDubCatalog? catalog, {
  required int? malId,
}) => malId != null && catalog?.dubbedIds.contains(malId) == true
    ? AnimeAudioAvailability.subAndDub
    : AnimeAudioAvailability.sub;

(String, String) _audioLabel(AnimeAudioAvailability availability) =>
    switch (availability) {
      AnimeAudioAvailability.sub => (
        'SUB',
        'Original-language version; English dub not confirmed',
      ),
      AnimeAudioAvailability.dub => ('DUB', 'English dub listed'),
      AnimeAudioAvailability.subAndDub => (
        'DUB/SUB',
        'Original-language version and English dub listed',
      ),
    };
