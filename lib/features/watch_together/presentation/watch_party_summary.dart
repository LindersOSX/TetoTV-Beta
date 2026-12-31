import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_timeline.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_public_artwork.dart';
import 'package:flutter/material.dart';

export 'package:anime_tv/features/watch_together/domain/watch_party_public_artwork.dart'
    show watchPartyPublicCover;

class WatchPartyMediaCard extends StatelessWidget {
  const WatchPartyMediaCard({
    required this.media,
    required this.titlePreference,
    super.key,
  });
  final WatchPartyMedia? media;
  final TitleLanguagePreference titlePreference;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final current = media;
    return Container(
      key: const ValueKey('watch-party-media-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: TetoBoxStyle.decoration(palette),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 76,
              height: 110,
              child: ExcludeSemantics(
                child: NetworkArtwork(
                  key: const ValueKey('watch-party-show-artwork'),
                  url: current?.isCatalogShow == true
                      ? watchPartyPublicCover(current?.coverUrl)
                      : null,
                  icon: current?.kind == 'private'
                      ? Icons.lock_outline_rounded
                      : Icons.movie_outlined,
                  cacheWidth: 240,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  current == null
                      ? context.tr('Waiting for an episode')
                      : current.displayTitle(titlePreference),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  current == null
                      ? context.tr(
                          'The host can choose a show while this room stays open.',
                        )
                      : current.isCatalogEpisode
                      ? context.tr('Episode {value1}', {
                          'value1': current.episode ?? 1,
                        })
                      : current.isCatalogShow
                      ? context.tr('Browsing for the next episode')
                      : context.tr(
                          'Private video • media stays on each device',
                        ),
                  style: TextStyle(color: palette.mutedText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

({String title, String detail, IconData icon}) watchPartySyncPresentation(
  WatchPartyState state,
) {
  if (state.connection != WatchPartyConnection.connected) {
    return (
      title: 'Waiting for connection',
      detail: 'Playback synchronization resumes when the room reconnects.',
      icon: Icons.wifi_off_rounded,
    );
  }
  if (state.snapshot?.media == null) {
    if (state.roomDisplayMedia?.isCatalogShow == true) {
      return (
        title: 'Choosing an episode',
        detail: 'The host is looking at this show. Playback has not started.',
        icon: Icons.video_library_outlined,
      );
    }
    return (
      title: 'Waiting for an episode',
      detail: 'The host can choose a show while this room stays open.',
      icon: Icons.video_library_outlined,
    );
  }
  if (state.isHost) {
    final snapshot = state.snapshot!;
    if (!watchPartyAllGuestsReady(
      participantCount: snapshot.participantCount,
      readyCount: snapshot.readyCount,
    )) {
      return (
        title: 'Waiting for guests',
        detail: 'Playback waits until everyone has a stream ready.',
        icon: Icons.hourglass_top_rounded,
      );
    }
    return (
      title: snapshot.playing ? 'Party playing' : 'Host paused',
      detail: 'Host timeline • everyone follows this player',
      icon: snapshot.playing
          ? Icons.play_circle_outline_rounded
          : Icons.pause_circle_outline_rounded,
    );
  }
  if (state.attachedMedia == null ||
      state.syncFeedback == WatchPartySyncFeedback.waitingForStream) {
    return (
      title: 'Open a matching stream',
      detail:
          'Choose this episode on your device. Readiness is automatic once playback is prepared.',
      icon: Icons.play_circle_outline_rounded,
    );
  }
  if (state.syncFeedback == WatchPartySyncFeedback.retrying) {
    return (
      title: 'Retrying synchronization',
      detail:
          'The player could not follow the last command. TetoTV will retry automatically.',
      icon: Icons.sync_problem_rounded,
    );
  }
  if (state.syncFeedback == WatchPartySyncFeedback.correcting) {
    return (
      title: 'Aligning playback',
      detail: 'Adjusting this player to the host timeline.',
      icon: Icons.sync_rounded,
    );
  }
  if (state.timelineCompatibility ==
          WatchPartyTimelineCompatibility.differentCut ||
      state.timelineCompatibility ==
          WatchPartyTimelineCompatibility.unverified) {
    return (
      title: 'Check scene timing',
      detail:
          'The same scene is not verified. Choose a matching source or use the local sync adjustment.',
      icon: Icons.compare_arrows_rounded,
    );
  }
  if (state.syncFeedback != WatchPartySyncFeedback.following) {
    return (
      title: 'Checking synchronization',
      detail: 'Preparing this player to follow the host timeline.',
      icon: Icons.sync_rounded,
    );
  }
  return (
    title: state.snapshot!.playing ? 'Following host' : 'Host paused',
    detail:
        'Playback commands follow the host. Source alignment is checked separately.',
    icon: Icons.check_circle_outline_rounded,
  );
}

class WatchPartyHealthPanel extends StatelessWidget {
  const WatchPartyHealthPanel({
    required this.state,
    this.compact = false,
    super.key,
  });
  final WatchPartyState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final sync = watchPartySyncPresentation(state);
    final connection = switch (state.connection) {
      WatchPartyConnection.connected => 'Connected',
      WatchPartyConnection.connecting => 'Connecting',
      WatchPartyConnection.reconnecting => 'Reconnecting',
      WatchPartyConnection.disconnected => 'Disconnected',
    };
    if (compact) {
      final connected = state.connection == WatchPartyConnection.connected;
      return Row(
        children: [
          Icon(
            connected ? sync.icon : Icons.wifi_off_rounded,
            color: palette.accentBright,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(connected ? sync.title : connection),
              key: const ValueKey('watch-party-sync-summary'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      );
    }
    // The existing broker count excludes the host.
    final guestCount = (state.snapshot?.participantCount ?? 0).clamp(
      0,
      maximumWatchPartyGuestCount,
    );
    final ready = (state.snapshot?.readyCount ?? 0).clamp(0, guestCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _StatusPill(
              icon: state.connection == WatchPartyConnection.connected
                  ? Icons.wifi_rounded
                  : Icons.wifi_off_rounded,
              label: context.tr(connection),
            ),
            _StatusPill(
              icon: Icons.people_outline_rounded,
              label: context.tr('{ready} of {total} guests ready', {
                'ready': ready,
                'total': guestCount,
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(sync.icon, color: palette.accentBright, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(sync.title),
                    key: const ValueKey('watch-party-sync-summary'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(sync.detail),
                    style: TextStyle(color: palette.mutedText),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: TetoBoxStyle.decoration(
      context.appPalette,
      color: context.appPalette.surfaceRaised,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: context.appPalette.accentBright),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
