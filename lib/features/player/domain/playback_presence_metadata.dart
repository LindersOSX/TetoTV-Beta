import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_presentation.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';

/// Display-only metadata for Android media controls and Discord activity.
/// Filename hints never create catalog identities or enable anime side effects.
class PlaybackPresenceMetadata {
  const PlaybackPresenceMetadata({
    required this.title,
    required this.episode,
    this.shareDiscordPresence = true,
  });

  final String title;

  /// Zero means unknown, not the synthetic Episode 1 used by the private player.
  final int episode;

  /// System media controls remain available even when private-library activity
  /// must be excluded from the optional Discord connection.
  final bool shareDiscordPresence;
}

PlaybackPresenceMetadata playbackPresenceMetadata({
  required EpisodeReference catalogEpisode,
  required TitleLanguagePreference titlePreference,
  LibraryPlaybackRequest? libraryRequest,
  PlaybackPresencePresentation? presentation,
}) {
  final recoveredTitle = presentation?.displayTitle(titlePreference);
  if (libraryRequest == null) {
    return PlaybackPresenceMetadata(
      title: recoveredTitle ?? catalogEpisode.displayTitle(titlePreference),
      episode: catalogEpisode.episode,
    );
  }
  final accountFile = DebridService.values.any(
    (service) => libraryRequest.sourceProviderId == 'account-${service.slug}',
  );
  final publicIdentity = libraryRequest.watchPartyIdentity;
  if (publicIdentity != null) {
    return PlaybackPresenceMetadata(
      title: (accountFile ? recoveredTitle : null) ?? publicIdentity.title,
      episode: publicIdentity.episode,
      shareDiscordPresence: accountFile,
    );
  }
  final label = libraryRequest.title.trim();
  if (_unsafePrivateLabel(label)) return _privateMedia;
  if (accountFile) {
    // The viewer explicitly selected this account file, not the catalog show
    // behind the Cached tab. Do not borrow that show's title, ID or episode.
    final hint = DownloadFilenameHint.parse(
      label,
      container: libraryRequest.releaseName,
    );
    if (hint != null && !_unsafePrivateLabel(hint.displayTitle)) {
      final recoveredEpisode = presentation?.episode;
      return PlaybackPresenceMetadata(
        title: recoveredTitle ?? hint.displayTitle,
        episode:
            recoveredTitle != null &&
                recoveredEpisode != null &&
                recoveredEpisode > 0 &&
                recoveredEpisode <= 100000
            ? recoveredEpisode
            : hint.episode,
      );
    }
    return _privateMedia;
  }
  // Keep friendly private-library labels, but never send a device path, raw
  // filename or URL as an activity. Unknown media must not claim Episode 1.
  if (_filenameLabel.hasMatch(label) ||
      RegExp(r'^(?:[A-Za-z]:[/\\]|[/\\])').hasMatch(label)) {
    return _privateMedia;
  }
  return PlaybackPresenceMetadata(
    title: label,
    episode: 0,
    shareDiscordPresence: false,
  );
}

const _privateMedia = PlaybackPresenceMetadata(
  title: 'Private media',
  episode: 0,
  shareDiscordPresence: false,
);
final _filenameLabel = RegExp(
  r'\.(?:mkv|mp4|m4v|avi|mov|webm|ts|m2ts|mpg|mpeg|wmv)$',
  caseSensitive: false,
);

bool _unsafePrivateLabel(String label) =>
    label.isEmpty ||
    label.length > 1000 ||
    RegExp(
      r'[\x00-\x1f\x7f]|[a-z][a-z0-9+.-]*://',
      caseSensitive: false,
    ).hasMatch(label);
