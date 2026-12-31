import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/preferences/caption_language.dart';

enum PlayerCaptionMenuAction { studio, saveForSeries, useGlobalDefaults }

typedef SeriesCaptionTrackIntent = ({
  String language,
  CaptionTrackPreference role,
});

/// Language always wins over role. Ties retain source order; native track IDs
/// and ordering may change completely between episodes or playback engines.
SubtitleTrack? preferredPlayerCaptionTrack(
  List<SubtitleTrack> tracks, {
  required String language,
  CaptionTrackPreference preference = CaptionTrackPreference.automatic,
}) {
  SubtitleTrack? best;
  var bestScore = 0;
  for (final track in tracks.take(128)) {
    if (track.id == 'auto' || track.id == 'no') continue;
    final score = playerTrackLanguageScore(
      language: track.language,
      title: track.title,
      preferredLanguage: language,
      subtitle: true,
      captionPreference: preference,
    );
    if (score > bestScore) {
      best = track;
      bestScore = score;
    }
  }
  return best;
}

List<SubtitleTrack> availablePlayerCaptionTracks(
  List<SubtitleTrack> tracks,
  SubtitleTrack current,
) {
  final result = [SubtitleTrack.no()];
  final seen = {'no', 'auto'};
  for (final track in tracks.take(128)) {
    if (seen.add(track.id)) result.add(track);
  }
  // Preserve the selection even if its late external track is not published,
  // or it falls beyond the bounded native list.
  if (seen.add(current.id)) result.add(current);
  return result;
}

String? _captionFallbackDescription(
  BuildContext context,
  List<SubtitleTrack> available,
  SubtitleTrack current,
  SeriesCaptionTrackIntent? intent,
) {
  if (intent == null || available.length == 1) return null;
  bool matches(SubtitleTrack track) =>
      track.id != 'auto' &&
      track.id != 'no' &&
      playerTrackLanguageScore(
            language: track.language,
            title: track.title,
            preferredLanguage: intent.language,
            subtitle: true,
            captionPreference: intent.role,
          ) >
          0 &&
      (intent.role == CaptionTrackPreference.automatic ||
          captionTrackPreferenceForTitle(track.title) == intent.role);
  if (available.any(matches)) return null;
  final saved = switch (intent.role) {
    CaptionTrackPreference.automatic => context.tr(
      preferredCaptionLanguageOptions
              .where(
                (language) =>
                    language.code == canonicalPlayerLanguage(intent.language),
              )
              .firstOrNull
              ?.label ??
          intent.language,
    ),
    CaptionTrackPreference.full => context.tr('Full subtitles'),
    CaptionTrackPreference.signsAndSongs => context.tr('Signs & Songs'),
    CaptionTrackPreference.hearingImpaired => context.tr(
      'Hearing impaired (SDH)',
    ),
  };
  return switch (current.id) {
    'no' => context.tr(
      'Saved caption choice ({saved}) is unavailable. Captions are off for this episode only.',
      {'saved': saved},
    ),
    'auto' => context.tr(
      'Saved caption choice ({saved}) is unavailable on this source. Your series preference is unchanged.',
      {'saved': saved},
    ),
    _ => context.tr(
      'Using {track} for this episode only. Saved choice ({saved}) is unavailable.',
      {
        'saved': saved,
        'track':
            current.title ?? current.language ?? context.tr('Another track'),
      },
    ),
  };
}

/// Opens immediately and updates as native embedded/sidecar tracks arrive.
/// A typed action cannot collide with an engine-provided track ID.
Future<Object?> showPlayerCaptionPicker({
  required BuildContext context,
  required List<SubtitleTrack> initialTracks,
  required Stream<List<SubtitleTrack>> tracks,
  required SubtitleTrack Function() currentTrack,
  CaptionPreferenceScope? preferenceScope,
  SeriesCaptionTrackIntent? savedSeriesTrack,
  bool canSaveForSeries = false,
  bool canUseGlobalDefaults = false,
}) => showTetoDialog<Object>(
  context: context,
  barrierColor: PlatformCapabilities.windows ? const Color(0x33000000) : null,
  builder: (context) => StreamBuilder<List<SubtitleTrack>>(
    stream: tracks,
    initialData: initialTracks,
    builder: (context, snapshot) {
      final current = currentTrack();
      final available = availablePlayerCaptionTracks(
        snapshot.data ?? [],
        current,
      );
      final fallback = _captionFallbackDescription(
        context,
        available,
        current,
        savedSeriesTrack,
      );
      return PlayerTrackPicker<Object>(
        title: context.tr('Closed captions'),
        icon: Icons.closed_caption_rounded,
        selectedValue: current.id,
        description:
            fallback ??
            (available.length == 1
                ? context.tr(
                    'No selectable caption tracks yet. Caption Studio changes appearance; it cannot add missing captions.',
                  )
                : preferenceScope == null
                ? null
                : preferenceScope == CaptionPreferenceScope.series
                ? context.tr(
                    'Choices are saved for this series. Change the scope in Caption Studio.',
                  )
                : context.tr(
                    'Choices use global defaults. Change the scope in Caption Studio.',
                  )),
        options: [
          for (final track in available)
            PlayerTrackOption<Object>(
              value: track.id,
              label: track.id == 'no'
                  ? context.tr('Off')
                  : track.title ??
                        track.language ??
                        context.tr('Track {value1}', {'value1': track.id}),
              detail: track.id == 'no'
                  ? context.tr('Disable captions')
                  : track.language,
              icon: track.id == 'no'
                  ? Icons.closed_caption_disabled_rounded
                  : Icons.closed_caption_rounded,
            ),
          PlayerTrackOption<Object>(
            value: PlayerCaptionMenuAction.studio,
            label: context.tr('Caption Studio'),
            icon: Icons.tune_rounded,
          ),
          if (canSaveForSeries)
            PlayerTrackOption<Object>(
              value: PlayerCaptionMenuAction.saveForSeries,
              label: context.tr('Save captions for this series'),
              icon: Icons.bookmark_added_outlined,
            ),
          if (canUseGlobalDefaults)
            PlayerTrackOption<Object>(
              value: PlayerCaptionMenuAction.useGlobalDefaults,
              label: context.tr('Use global caption defaults'),
              icon: Icons.public_rounded,
            ),
        ],
      );
    },
  ),
);
