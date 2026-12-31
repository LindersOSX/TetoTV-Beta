import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_presentation.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool isAccountPlaybackRequest(LibraryPlaybackRequest request) => DebridService
    .values
    .any((service) => request.sourceProviderId == 'account-${service.slug}');

bool canLookUpAccountPlaybackArtwork(LibraryPlaybackRequest request) =>
    isAccountPlaybackRequest(request) &&
    safePlaybackPresenceTitle(request.title) != null &&
    safePlaybackPresenceTitle(request.releaseName) != null &&
    DownloadFilenameHint.parse(request.title, container: request.releaseName) !=
        null;

/// Display-only title/part/episode/artwork: never updates a request, match store,
/// tracker, checkpoint, watch-party identity, or next-episode capability.
final accountPlaybackPresentationProvider = FutureProvider.autoDispose
    .family<PlaybackPresencePresentation?, ({String name, String container})>((
      ref,
      file,
    ) async {
      if (safePlaybackPresenceTitle(file.name) == null ||
          (file.container.isNotEmpty &&
              safePlaybackPresenceTitle(file.container) == null)) {
        return null;
      }
      final hint = DownloadFilenameHint.parse(
        file.name,
        container: file.container,
      );
      if (hint == null) return null;
      try {
        // Prefer the correct split part when a public episode crosswalk exists.
        final match = await ref
            .watch(automaticCachedDownloadMatchProvider(file).future)
            .timeout(const Duration(seconds: 30));
        final episode = match?.episode;
        if (episode != null) {
          // Once a part is verified, never replace it with the base-series
          // poster merely because its artwork is missing. Recover by exact ID.
          if (safeAccountPlaybackArtwork(episode.coverImageUrl) == null) {
            try {
              final anime = await ref
                  .watch(animeDetailsProvider(episode.anilistMediaId).future)
                  .timeout(const Duration(seconds: 12));
              if (anime.id == episode.anilistMediaId) {
                return presencePresentationFromAnime(
                  anime,
                  episode: episode.episode,
                  fallbackArtwork: episode.coverImageUrl,
                );
              }
            } catch (_) {
              // A confirmed title/episode is still useful without a poster.
            }
          }
          return presencePresentationFromEpisode(episode);
        }

        // Missing absolute-episode mapping must not discard an exact series
        // poster. Episode 1 here is only a title/season validation probe; its
        // identity is never returned, saved, or used to drive playback.
        final groups = await Future.wait(
          hint.searchQueries.map((query) async {
            try {
              return await ref
                  .watch(searchAnimeProvider(query).future)
                  .timeout(const Duration(seconds: 12));
            } catch (_) {
              return const <AnimeSummary>[];
            }
          }),
        );
        final artworkMatch = uniqueDownloadEpisodeMatch(
          DownloadFilenameHint(hint.title, 1, hint.season, hint.year),
          [
            for (final group in groups)
              ...group.where((anime) => !anime.isAdult),
          ],
        );
        if (artworkMatch == null) return null;
        // This probe verifies the series/season, not the selected episode.
        return PlaybackPresencePresentation(
          title: artworkMatch.title,
          titleEnglish: artworkMatch.titleEnglish,
          titleRomaji: artworkMatch.titleRomaji,
          artworkUrl: safeAccountPlaybackArtwork(artworkMatch.coverImageUrl),
        );
      } catch (_) {
        // Optional display metadata must never prevent opening the selected file.
        return null;
      }
    });

/// Kept as a projection so artwork and title recovery share one lookup.
final accountPlaybackArtworkProvider = FutureProvider.autoDispose
    .family<String?, ({String name, String container})>((ref, file) async {
      return (await ref.watch(
        accountPlaybackPresentationProvider(file).future,
      ))?.artworkUrl;
    });

PlaybackPresencePresentation presencePresentationFromEpisode(
  EpisodeReference episode,
) => PlaybackPresencePresentation(
  title: episode.title,
  titleEnglish: episode.titleEnglish,
  titleRomaji: episode.titleRomaji,
  episode: episode.episode,
  artworkUrl: safeAccountPlaybackArtwork(episode.coverImageUrl),
);

PlaybackPresencePresentation presencePresentationFromAnime(
  AnimeSummary anime, {
  int? episode,
  String? fallbackArtwork,
}) => PlaybackPresencePresentation(
  title: anime.title,
  titleEnglish: anime.titleEnglish,
  titleRomaji: anime.titleRomaji,
  episode: episode,
  artworkUrl:
      safeAccountPlaybackArtwork(anime.coverImageUrl) ??
      safeAccountPlaybackArtwork(fallbackArtwork),
);

/// Only credential-free public catalog CDN artwork may leave the device.
String? safeAccountPlaybackArtwork(String? value) {
  if (value == null ||
      value.length > 300 ||
      RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(value)) {
    return null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port != 443 ||
      !const {
        's4.anilist.co',
        's.anilist.co',
        'cdn.myanimelist.net',
        'media.kitsu.io',
        'media.kitsu.app',
      }.contains(uri.host.toLowerCase())) {
    return null;
  }
  return uri.toString();
}
