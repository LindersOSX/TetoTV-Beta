import 'dart:async';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/application/downloaded_episode_source_service.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/downloads/domain/downloaded_episode_asset.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/downloads/presentation/download_match_dialog.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/presentation/library_tv_player_screen.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/presentation/cached_download_file_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

Future<String> _profile(WidgetRef ref) async =>
    (await ref.read(localProfileServiceProvider).snapshot()).activeProfileId ??
    'tracker';

Future<bool> _stillAllowed(
  BuildContext context,
  WidgetRef ref,
  String profile, {
  bool requireDownloadsEnabled = true,
}) async =>
    context.mounted &&
    (!requireDownloadsEnabled || ref.read(downloadLibraryEnabledProvider)) &&
    await _profile(ref) == profile;

Future<void> openLocalDownload(
  BuildContext context,
  WidgetRef ref,
  DownloadJob job,
) async {
  try {
    if (!ref.read(downloadLibraryEnabledProvider)) return;
    final profile = await _profile(ref);
    final asset = await ref
        .read(downloadedEpisodeSourceServiceProvider)
        .completedJob(job.id);
    if (!context.mounted) return;
    if (asset == null) {
      _error(context, 'This downloaded episode is missing or incomplete.');
      return;
    }
    final key = 'local:${job.id}';
    final match = await showTetoDialog<DownloadEpisodeMatch>(
      context: context,
      blurBackground: false,
      builder: (_) => DownloadMatchDialog(
        name: '${job.seriesTitle} • Episode ${job.episode}',
        containerName: job.seriesTitle,
        fileKey: key,
        profile: profile,
        defaultEpisode: EpisodeReference(
          anilistMediaId: job.anilistMediaId,
          malMediaId: job.malMediaId,
          title: job.seriesTitle,
          episode: job.episode,
        ),
      ),
    );
    if (!context.mounted || match == null) return;
    if (!await _stillAllowed(context, ref, profile) || !context.mounted) return;
    // Re-verify after the dialog: Delete or queue reconciliation may have
    // removed the file while the selection was open.
    final current = await ref
        .read(downloadedEpisodeSourceServiceProvider)
        .completedJob(job.id);
    if (!context.mounted) return;
    if (current == null) {
      _error(context, 'This downloaded episode is missing or incomplete.');
      return;
    }
    if (!await _stillAllowed(context, ref, profile) || !context.mounted) return;
    final episode = match.episode;
    if (episode != null) {
      await _openMatched(
        context,
        downloadedEpisodePlaybackLaunch(
          asset: current,
          episode: episode,
          useConfirmedEpisodeLabel: true,
        ),
      );
    } else {
      await _openUnmatched(
        context,
        ready: StreamReady(
          uri: current.playbackUri,
          displayName: job.seriesTitle,
          mediaContentType: job.mimeType,
          isDownloaded: true,
        ),
        key: key,
        title: job.seriesTitle,
        providerId: 'offline-download',
        providerName: 'Downloaded episode',
        downloadedAsset: current,
      );
    }
  } catch (_) {
    if (context.mounted) {
      _error(
        context,
        'This download could not be opened. Try Refresh or another file.',
      );
    }
  }
}

Future<void> openDebridDownload(
  BuildContext context,
  WidgetRef ref,
  DebridDownloadEntry entry, {
  bool requireDownloadsEnabled = true,
}) async {
  StreamReady? opened;
  bool handedToPlayer = false;
  try {
    if (requireDownloadsEnabled && !ref.read(downloadLibraryEnabledProvider)) {
      return;
    }
    final profile = await _profile(ref);
    final tokens = ref.read(debridTokenServiceProvider);
    final storage = ref.read(secureStorageProvider);
    final history = ref.read(debridAccountHistoryProvider);
    final token = await tokens
        .accessToken(entry.item.service)
        .timeout(const Duration(seconds: 20));
    if (token == null ||
        await downloadAccountDigest(storage, entry.item.service, token) !=
            entry.accountDigest) {
      throw StateError('Account changed');
    }
    final files = await history
        .videoFiles(entry.item, token)
        .timeout(const Duration(seconds: 30));
    if (!context.mounted) return;
    if (files.isEmpty) {
      _error(context, 'This download has no available video files.');
      return;
    }
    final selected = await showTetoDialog<DebridAccountVideoFile>(
      context: context,
      blurBackground: false,
      builder: (_) => CachedDownloadFileDialog(
        downloadName: entry.item.name,
        files: files,
        onFileLongPress: (file) => Navigator.of(context).pop(file),
        description:
            'Choose the video to watch. You can match it to an anime episode or play without matching.',
      ),
    );
    if (!context.mounted || selected == null) return;
    final key = entry.fileKey(selected);
    final match = await showTetoDialog<DownloadEpisodeMatch>(
      context: context,
      blurBackground: false,
      builder: (_) => DownloadMatchDialog(
        name: selected.name,
        containerName: entry.item.name,
        profile: profile,
        fileKey: key,
        itemKey: entry.itemKey,
        requireDownloadsEnabled: requireDownloadsEnabled,
      ),
    );
    if (!context.mounted || match == null) return;
    if (!await _stillAllowed(
          context,
          ref,
          profile,
          requireDownloadsEnabled: requireDownloadsEnabled,
        ) ||
        !context.mounted) {
      return;
    }
    final currentToken = await tokens
        .accessToken(entry.item.service)
        .timeout(const Duration(seconds: 20));
    if (currentToken == null ||
        await downloadAccountDigest(
              storage,
              entry.item.service,
              currentToken,
            ) !=
            entry.accountDigest) {
      throw StateError('Account changed');
    }
    // Refresh the provider capability after a potentially long matching dialog.
    // Never fall back to the first file if the selected video disappeared.
    final currentFiles = await history
        .videoFiles(entry.item, currentToken)
        .timeout(const Duration(seconds: 30));
    if (!context.mounted) return;
    if (!await _stillAllowed(
          context,
          ref,
          profile,
          requireDownloadsEnabled: requireDownloadsEnabled,
        ) ||
        !context.mounted) {
      return;
    }
    final current = currentFiles
        .where(
          (file) =>
              file.id == selected.id &&
              file.name == selected.name &&
              file.size == selected.size,
        )
        .firstOrNull;
    if (current == null) throw StateError('File changed');
    opened = await openDownloadVideoWithTimeout(current.open);
    if (!context.mounted) return;
    if (!await _stillAllowed(
          context,
          ref,
          profile,
          requireDownloadsEnabled: requireDownloadsEnabled,
        ) ||
        !context.mounted) {
      return;
    }
    final finalToken = await tokens
        .accessToken(entry.item.service)
        .timeout(const Duration(seconds: 20));
    if (!context.mounted) return;
    if (finalToken == null ||
        await downloadAccountDigest(storage, entry.item.service, finalToken) !=
            entry.accountDigest) {
      throw StateError('Account changed');
    }
    if (!context.mounted) return;
    if (!await _stillAllowed(
          context,
          ref,
          profile,
          requireDownloadsEnabled: requireDownloadsEnabled,
        ) ||
        !context.mounted) {
      return;
    }
    final episode = match.episode;
    if (episode != null) {
      // User-confirmed mappings deliberately use the public episode label,
      // not a private filename which may have incorrect numbering. Existing
      // route identity guards remain intact; no mismatch bypass is introduced.
      final label = '${episode.title} • Episode ${episode.episode}';
      final stream = StreamReady(
        uri: opened.uri,
        displayName: label,
        debridService: entry.item.service,
        headers: opened.headers,
        mediaContentType: opened.mediaContentType,
        playbackLease: opened.playbackLease,
        providerId: 'account-${entry.item.service.slug}',
        providerName: entry.item.service.displayName,
        providerEpisodeIdentity: ProviderEpisodeIdentity(
          episodeNumber: episode.episode,
        ),
      );
      final navigation = _openMatched(
        context,
        PlaybackLaunch(
          stream: stream,
          episode: episode,
          selectedRelease: ReleaseCandidate(
            infoHash: key,
            magnetUri: '',
            releaseName: label,
            seeders: 0,
            sourceId: stream.providerId!,
            provider: stream.providerName,
          ),
        ),
      );
      handedToPlayer = true;
      await navigation;
    } else {
      await _openUnmatched(
        context,
        ready: opened,
        key: key,
        title: selected.name.split(RegExp(r'[/\\]')).last,
        containerName: entry.item.name,
        providerId: 'account-${entry.item.service.slug}',
        providerName: entry.item.service.displayName,
        onHandoff: () => handedToPlayer = true,
      );
    }
  } catch (_) {
    if (context.mounted) {
      _error(
        context,
        'This Debrid download could not be opened. Check its status, then Refresh and try again.',
      );
    }
  } finally {
    if (!handedToPlayer) await _closeDownloadCapability(opened);
  }
}

/// Future.timeout does not cancel a provider opener. Close a capability which
/// arrives after the caller has already timed out, instead of leaking it.
Future<StreamReady> openDownloadVideoWithTimeout(
  Future<StreamReady> Function() open, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  var abandoned = false;
  final pending = open();
  try {
    return await pending.timeout(
      timeout,
      onTimeout: () {
        abandoned = true;
        throw TimeoutException('Download preparation timed out.');
      },
    );
  } finally {
    if (abandoned) {
      unawaited(
        pending.then((stream) async {
          await _closeDownloadCapability(stream);
        }, onError: (Object _, StackTrace _) {}),
      );
    }
  }
}

Future<void> _closeDownloadCapability(StreamReady? stream) async {
  try {
    await stream?.playbackLease?.close();
  } catch (_) {
    // A cleanup error must not replace a usable UI error or escape from a
    // late timed-out preparation future.
  }
}

Future<void> _openMatched(BuildContext context, PlaybackLaunch launch) {
  final episode = launch.episode;
  final route = Uri(
    path: '/player',
    queryParameters: {
      'source': launch.stream.uri.toString(),
      'title': launch.stream.displayName,
      'anilistId': '${episode.anilistMediaId}',
      'episode': '${episode.episode}',
      if (episode.malMediaId != null) 'malId': '${episode.malMediaId}',
      if (launch.stream.debridService != null)
        'debrid': launch.stream.debridService!.slug,
    },
  );
  return context.push<void>(route.toString(), extra: launch);
}

Future<void> _openUnmatched(
  BuildContext context, {
  required StreamReady ready,
  required String key,
  required String title,
  required String providerId,
  required String providerName,
  String? containerName,
  DownloadedEpisodeAsset? downloadedAsset,
  VoidCallback? onHandoff,
}) async {
  final request = LibraryPlaybackRequest(
    source: ready.uri,
    title: title,
    releaseName: containerName ?? title,
    streamLabel: title,
    checkpointKey: key,
    timelineIdentity: key,
    sourceProviderId: providerId,
    sourceProviderName: providerName,
    headers: ready.headers,
    mediaContentType: ready.mediaContentType,
    playbackLease: ready.playbackLease,
    downloadedAsset: downloadedAsset,
  );
  final navigation = Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => LibraryTvPlayerScreen(request: request),
    ),
  );
  onHandoff?.call();
  await navigation;
}

void _error(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(context.tr(message))));
