import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/player/application/account_playback_artwork_provider.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_presentation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Recovers one coherent title/part/artwork presentation without changing
/// playback identity. MPV, Media3, Downloads and Cached all consume this path.
///
/// Saved Debrid matches intentionally store public IDs, not cover URLs. Those
/// matches launch the normal catalog player, so filename-only recovery cannot
/// repair their artwork. Rehydrate the exact confirmed ID instead of searching
/// again, which could select the wrong season or split part.
final playbackPresencePresentationProvider = FutureProvider.autoDispose
    .family<
      PlaybackPresencePresentation?,
      ({int? catalogMediaId, LibraryPlaybackRequest? libraryRequest})
    >((ref, request) async {
      var id = request.catalogMediaId;
      final libraryRequest = request.libraryRequest;
      if (libraryRequest != null) {
        // A catalog ID must never bypass private-library isolation. Only the
        // existing account-file policy may authorize public filename lookup.
        if (!isAccountPlaybackRequest(libraryRequest)) return null;
        final identity = libraryRequest.watchPartyIdentity;
        if (identity == null) {
          if (!canLookUpAccountPlaybackArtwork(libraryRequest)) return null;
          return ref.watch(
            accountPlaybackPresentationProvider((
              name: libraryRequest.title,
              container: libraryRequest.releaseName,
            )).future,
          );
        }
        // An explicitly matched account file already has a confirmed part.
        // Do not rematch its filename to a base series or another sequel.
        id = identity.anilistMediaId;
      }

      if (id == null || id <= 0 || id > 100000000) return null;
      try {
        final anime = await ref
            .watch(animeDetailsProvider(id).future)
            .timeout(const Duration(seconds: 12));
        if (anime.id != id) return null;
        return presencePresentationFromAnime(anime);
      } catch (_) {
        // Playback remains available offline or during a catalog outage.
        return null;
      }
    });

final playbackPresenceArtworkProvider = FutureProvider.autoDispose
    .family<
      String?,
      ({int? catalogMediaId, LibraryPlaybackRequest? libraryRequest})
    >((ref, request) async {
      return (await ref.watch(
        playbackPresencePresentationProvider(request).future,
      ))?.artworkUrl;
    });

String? nonEmptyPlaybackArtwork(String? value) {
  final artwork = value?.trim();
  return artwork == null || artwork.isEmpty ? null : artwork;
}
