import 'package:anime_tv/features/player/application/playback_compatibility_feedback.dart';
import 'package:anime_tv/features/player/application/player_smoothness_policy.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'dart:async';
import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/desktop/desktop_workflow_scope.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/features/player/presentation/desktop_player_tools.dart';
import 'package:anime_tv/features/player/presentation/desktop_mini_player_chrome.dart';
import 'package:anime_tv/features/player/presentation/player_surface_interactions.dart';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/features/settings/domain/scoped_caption_settings.dart';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/telemetry/anonymous_usage_reporter.dart';
import 'package:anime_tv/core/diagnostics/playback_diagnostic_recorder.dart';
import 'package:anime_tv/core/diagnostics/playback_performance_monitor.dart';
import 'package:anime_tv/core/diagnostics/playback_session_diagnostics.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'desktop_playback_shortcuts.dart';
import 'package:anime_tv/core/preferences/caption_language.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/player/application/audio_track_selector.dart';
import 'package:anime_tv/features/player/application/external_player_proxy_lease_keeper.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/features/downloads/data/offline_download_locations.dart';
import 'package:anime_tv/features/player/application/library_playback_session.dart';
import 'package:anime_tv/features/player/application/media3_platform_player.dart';
import 'package:anime_tv/features/player/application/playback_audio_diagnostics.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/features/player/application/playback_tracking_policy.dart';
import 'package:anime_tv/features/player/application/player_teardown_cleanup.dart';
import 'package:anime_tv/features/player/application/player_startup_play_gate.dart';
import 'package:anime_tv/features/player/application/player_caption_style.dart';
import 'package:anime_tv/features/player/application/player_resume_policy.dart';
import 'package:anime_tv/features/player/application/player_track_updates.dart';
import 'package:anime_tv/features/player/application/caption_preview_capture.dart';
import 'package:anime_tv/features/catalog/application/filler_episode_providers.dart';
import 'package:anime_tv/features/catalog/domain/filler_episode_lookup.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/local_media/domain/library_episode_source.dart';
import 'package:anime_tv/features/player/application/filler_episode_navigation.dart';
import 'package:anime_tv/features/player/application/next_episode_prewarm_policy.dart';
import 'package:anime_tv/features/player/application/skip_segment_service.dart';
import 'package:anime_tv/features/player/data/aniskip_cache_store.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_metadata.dart';
import 'package:anime_tv/features/player/domain/playback_presence_presentation.dart';
import 'package:anime_tv/features/player/presentation/filler_skip_notification.dart';
import 'package:anime_tv/features/player/presentation/media3_video_surface.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:anime_tv/features/player/presentation/player_resolution_badge.dart';
import 'package:anime_tv/features/player/presentation/player_caption_picker.dart';
import 'package:anime_tv/features/player/presentation/player_audio_picker.dart';
import 'package:anime_tv/features/player/presentation/player_failure_message.dart';
import 'package:anime_tv/features/player/presentation/player_failover_coordinator.dart';
import 'package:anime_tv/features/player/presentation/player_failover_notification.dart';
import 'package:anime_tv/features/player/presentation/player_paused_metadata_overlay.dart';
import 'package:anime_tv/features/player/presentation/player_playback_error_panel.dart';
import 'package:anime_tv/features/player/presentation/player_presentation_palette.dart';
import 'package:anime_tv/features/player/presentation/player_route_exit.dart';
import 'package:anime_tv/features/player/presentation/player_stream_source_picker.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:anime_tv/features/player/presentation/watch_party_player_status.dart';
import 'package:anime_tv/features/player/presentation/watch_party_player_dialog.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/web_stream_validator.dart';
import 'package:anime_tv/features/marketplace/data/web_playback_proxy.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/caption_studio_screen.dart';
import 'package:anime_tv/features/streaming/application/debrid_resolver_factory.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/application/next_episode_preparation_controller.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/episode_identity_guard.dart';
import 'package:anime_tv/features/streaming/domain/external_audio_track.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_preference.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/tracking/application/tracking_sync_service.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_media_follower.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_playback_coordinator.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_timeline.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/player/application/playback_presence_artwork_provider.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
// media_kit_video has no public Android surface-detach API. The concrete
// controller is needed to drain its wid listener before Player.dispose marks
// the native player disposed.
// ignore: implementation_imports
import 'package:media_kit_video/src/video_controller/android_video_controller/android_video_controller.dart';

const tetoTvVideoControllerConfiguration = VideoControllerConfiguration(
  enableHardwareAcceleration: true,
  // Start on MediaCodec because Android TV devices consistently render it
  // more smoothly than libmpv's auto-safe probing path. Decoded-format checks
  // still correct software-only profiles; rendering loss instead recovers to
  // a more compatible source, rather than forcing heavy 4K software decoding.
  vo: 'gpu',
  hwdec: 'mediacodec',
  androidAttachSurfaceAfterVideoParameters: true,
);

// Native playback commands normally complete immediately, but a broken
// platform callback must not keep an engine handoff or route disposal pending
// forever. New mutations are already closed before either drain begins.
const _playerMutationReleaseTimeout = Duration(seconds: 5);
const _playerSubscriptionCancelTimeout = Duration(seconds: 1);
const _playerExitPauseTimeout = Duration(seconds: 1);
const _playerStopReleaseTimeout = Duration(seconds: 2);
const _playerPersistenceCleanupTimeout = Duration(seconds: 2);
const _playerPlatformCleanupTimeout = Duration(seconds: 2);

enum PlaybackDecoderMode { hardwareSafe, hardwareDirect, software }

/// Only this native preflight rejection guarantees that the current player
/// was left untouched. Other failures may occur after releasing the old
/// decoder, and must still reach the normal playback failure UI/recovery.
Future<bool> requestMedia3DecoderChange(
  Media3PlatformPlayer player,
  PlaybackDecoderMode mode,
) async {
  try {
    await player.setDecoderMode(
      mode == PlaybackDecoderMode.software ? 'software' : 'hardware',
    );
    return true;
  } on PlatformException catch (error) {
    if (error.code == 'media3_unsupported') return false;
    rethrow;
  }
}

/// The alternate built-in backend is Android-only. Persisted preferences must
/// not try to create an Android platform view on another platform.
bool useBuiltInMedia3({
  required PreferredPlayer preference,
  required TargetPlatform platform,
  required bool isWeb,
}) =>
    !isWeb &&
    platform == TargetPlatform.android &&
    preference == PreferredPlayer.media3;

/// The AFTKRT Fire TV has produced green/corrupt 2160p HEVC output through
/// Media3's SurfaceView while the same stream renders with MPV. Keep Media3's
/// TextureView path on that device until the firmware's SurfaceView output can
/// be validated. Other devices retain the viewer's rendering preference.
bool media3SurfaceViewForDevice({
  required bool requested,
  required String manufacturer,
  required String model,
}) =>
    requested &&
    !(manufacturer.toLowerCase() == 'amazon' &&
        model.toLowerCase() == 'aftkrt');

/// Decides whether a sidecar registered by a provider or private library may
/// remain selected after the viewer's saved caption intent is reapplied.
///
/// Automatic mode may accept the resolver's best available sidecar. A manual
/// global On choice and every explicit per-series choice must match the saved
/// language so an unrelated provider default cannot replace it next episode.
bool shouldKeepRegisteredExternalCaption({
  required bool subtitlesEnabled,
  required bool hasPerSeriesPreference,
  required PreferredCaptionMode globalMode,
  required String? externalLanguage,
  required String requestedLanguage,
}) {
  if (!subtitlesEnabled) return false;
  final languageMatches =
      externalLanguage != null && externalLanguage == requestedLanguage;
  if (hasPerSeriesPreference || globalMode == PreferredCaptionMode.enabled) {
    return languageMatches;
  }
  return globalMode == PreferredCaptionMode.automatic &&
      (externalLanguage == null || languageMatches);
}

/// Whether an asynchronous media-open attempt still owns the player state it
/// was started for. A newer open or a source replacement must make the older
/// attempt ineligible to publish success or transfer stream ownership.
bool playerMediaOpenCanCommit({
  required int expectedRevision,
  required int activeRevision,
  required Object expectedStream,
  required Object activeStream,
}) =>
    expectedRevision == activeRevision &&
    identical(expectedStream, activeStream);

typedef _PlaybackMenuResult = ({String type, Object value});

String hwdecForPlaybackMode(
  PlaybackDecoderMode mode, {
  TargetPlatform? platform,
}) => switch (mode) {
  PlaybackDecoderMode.hardwareSafe =>
    (platform ?? defaultTargetPlatform) == TargetPlatform.android
        ? 'mediacodec'
        : 'auto-safe',
  PlaybackDecoderMode.hardwareDirect =>
    (platform ?? defaultTargetPlatform) == TargetPlatform.android
        ? 'mediacodec'
        : 'auto',
  PlaybackDecoderMode.software => 'no',
};

String playbackDecoderLabel(PlaybackDecoderMode mode) => switch (mode) {
  PlaybackDecoderMode.hardwareSafe => 'Automatic (adaptive)',
  PlaybackDecoderMode.hardwareDirect => 'Hardware direct',
  PlaybackDecoderMode.software => 'Software compatibility',
};

bool isH264TenBitVideoProfile({
  String? codec,
  String? profile,
  String? format,
  String? pixelFormat,
  String? hardwarePixelFormat,
}) {
  final description = [
    codec,
    profile,
    format,
    pixelFormat,
    hardwarePixelFormat,
  ].whereType<String>().join(' ').toLowerCase();
  final isH264 =
      description.contains('h264') ||
      description.contains('h.264') ||
      description.contains('avc');
  final isTenBit = RegExp(
    r'(?:high[ ._-]?10|hi10p|10[ ._-]?bit|yuv\d+p10|p010)',
  ).hasMatch(description);
  return isH264 && isTenBit;
}

bool resumeSeekNeedsRetry(Duration target, Duration actual) =>
    !playerResumeSeekVerified(target: target, actual: actual);

/// Keeps a checkpoint authoritative until the active engine actually reaches it.
/// A decoder or host can fail while ordinary playback has already advanced
/// several seconds; recovery must not mistake that progress for a successful
/// resume seek and silently restart far behind the saved checkpoint.
Duration effectivePlayerResumePosition({
  required Duration position,
  Duration? pendingResume,
}) {
  if (pendingResume != null &&
      !playerResumeTargetReached(target: pendingResume, actual: position)) {
    return pendingResume;
  }
  return position;
}

/// Avoids clamping an inherited checkpoint to a transient startup duration.
/// Library sessions accept an unknown duration, but clamp progress when a
/// positive duration is supplied. Some demuxers briefly expose a partial
/// duration before the inherited seek completes.
Duration effectivePlayerProgressDuration({
  required Duration duration,
  required Duration effectivePosition,
  Duration? pendingResume,
}) {
  if (pendingResume != null &&
      duration > Duration.zero &&
      duration < effectivePosition) {
    return Duration.zero;
  }
  return duration;
}

bool playerResumeTargetReached({
  required Duration target,
  required Duration actual,
  Duration tolerance = const Duration(seconds: 2),
}) => playerResumeSeekVerified(
  target: target,
  actual: actual,
  tolerance: tolerance,
);

/// Detects the terminal jump some network demuxers emit when a response ends
/// early. In that failure mode MPV reports both position and duration as the
/// exact duration even though the last playable frame was far from the end.
///
/// Natural completion is accepted when playback was already close to the end.
/// An explicit, recently committed seek to the end is also accepted so a
/// viewer dragging the scrubber fully right never causes an automatic source
/// switch.
bool shouldFailOverPrematureNetworkCompletion({
  required bool isNetworkStream,
  required Duration position,
  required Duration duration,
  required Duration lastPlayablePosition,
  required DateTime completedAt,
  DateTime? lastCommittedEndSeekAt,
  Duration? lastCommittedEndSeekTarget,
  Duration naturalEndWindow = const Duration(seconds: 20),
  Duration recentEndSeekWindow = const Duration(seconds: 12),
  Duration endSeekTolerance = const Duration(seconds: 2),
}) {
  if (!isNetworkStream || duration <= Duration.zero || position != duration) {
    return false;
  }

  final naturalEndStart = duration > naturalEndWindow
      ? duration - naturalEndWindow
      : Duration.zero;
  if (lastPlayablePosition >= naturalEndStart) return false;

  final seekAt = lastCommittedEndSeekAt;
  final seekTarget = lastCommittedEndSeekTarget;
  if (seekAt != null && seekTarget != null) {
    final seekAge = completedAt.difference(seekAt);
    final endSeekStart = duration > endSeekTolerance
        ? duration - endSeekTolerance
        : Duration.zero;
    if (!seekAge.isNegative &&
        seekAge <= recentEndSeekWindow &&
        seekTarget >= endSeekStart) {
      return false;
    }
  }

  return true;
}

/// Stream class never disables MPV when the viewer explicitly selects it.
/// The saved app preference chooses the default engine; fresh installs now use
/// Media3, independently of whether the source is web or debrid-backed.
bool preferMpvForInitialStream(StreamReady stream) => true;

/// Scrubbing shows the target time only. Commit one seek when the thumb or
/// D-pad key is released; never decode/capture provisional thumbnail frames.
bool supportsProvisionalSeekPreview(StreamReady stream) => false;

typedef ExternalPlayerTarget = ({Uri? uri, String? localPath});

/// Returns only media that can be handed to another app without disclosing a
/// private-server credential or provider request header.
///
/// File paths are restricted twice: this Flutter boundary accepts only a
/// completed TetoTV download under `offline_downloads`, then Android resolves
/// and verifies the canonical path again before granting temporary read
/// access through FileProvider.
ExternalPlayerTarget? externalPlayerTargetForStream(StreamReady stream) {
  if (stream.isDirectTorrent ||
      stream.headers.isNotEmpty ||
      (stream.providerId?.startsWith('http-addon:') ?? false)) {
    return null;
  }
  final uri = stream.uri;
  if (uri.userInfo.isNotEmpty || uri.hasFragment) return null;
  final mediaType = stream.mediaContentType
      ?.split(';')
      .first
      .trim()
      .toLowerCase();
  final downloadedHls =
      stream.isDownloaded &&
      (uri.path.toLowerCase().endsWith('.m3u8') ||
          const {
            'application/vnd.apple.mpegurl',
            'application/x-mpegurl',
            'application/mpegurl',
          }.contains(mediaType));
  // A completed offline HLS episode is a private bundle. Android's external
  // handoff currently grants one file only, so another app could open the
  // playlist but not its sibling segments. Keep this source in TetoTV/MPV.
  if (downloadedHls) return null;
  switch (uri.scheme.toLowerCase()) {
    case 'http':
    case 'https':
      return uri.host.isEmpty ? null : (uri: uri, localPath: null);
    case 'content':
      return uri.authority.isEmpty ? null : (uri: uri, localPath: null);
    case 'file':
      if (!stream.isDownloaded || uri.hasQuery) return null;
      final path = PlatformCapabilities.windows
          ? uri.toFilePath(windows: true)
          : uri.path;
      return _isTetoOfflineDownloadPath(path)
          ? (uri: null, localPath: path)
          : null;
    case '':
      if (!stream.isDownloaded || uri.hasQuery) return null;
      final path = uri.toString();
      return _isTetoOfflineDownloadPath(path)
          ? (uri: null, localPath: path)
          : null;
    default:
      return null;
  }
}

/// Library sessions are private by default. Only device/local/downloaded
/// providers may leave TetoTV; Plex, Jellyfin, and unknown private servers
/// must stay in-app so their authenticated proxy details cannot leak.
bool externalPlayerLibraryProviderAllowed(String? providerId) {
  if (providerId == null) return true;
  final normalized = providerId.trim().toLowerCase();
  return normalized.contains('device') ||
      normalized.contains('local') ||
      normalized.contains('download');
}

bool configuredExternalPlayerEligible({
  required SettingsPreferences preferences,
  required bool watchPartyActive,
  required StreamReady stream,
  String? libraryProviderId,
}) {
  return preferences.externalPlayerEnabled &&
      preferences.preferredPlayer == PreferredPlayer.external &&
      normalizeExternalPlayerPackageName(
            preferences.selectedExternalPlayerPackage,
          ) !=
          null &&
      !watchPartyActive &&
      externalPlayerLibraryProviderAllowed(libraryProviderId) &&
      externalPlayerTargetForStream(stream) != null;
}

bool _isTetoOfflineDownloadPath(String path) {
  final normalized = path.replaceAll('\\', '/');
  if (PlatformCapabilities.windows &&
      OfflineDownloadLocations.instance.roots.values.any(
        (root) => normalized.toLowerCase().startsWith(
          '${root.replaceAll('\\', '/').toLowerCase()}/',
        ),
      )) {
    return true;
  }
  return normalized.isNotEmpty &&
      RegExp(r'(^|/)offline_downloads/[^/]+').hasMatch(normalized);
}

/// Watch Party guests follow the host timeline and never expose a local skip
/// action. Hosts and standalone viewers remain eligible even with a hidden
/// transport HUD.
bool playerCanUseSkipMarkers({required bool guestControlsLocked}) =>
    !guestControlsLocked;

bool isLikelyVideoDecodeFailure(String message) {
  if (isLikelyAuxiliaryCodecFailure(message: message)) return false;
  final value = message.toLowerCase();
  return const [
    'mediacodec',
    'could not open codec',
    'failed to initialize a decoder',
    'decoder for codec',
    'unsupported codec',
    'video decoder',
    'video codec',
    'failed to decode',
    'hardware decoding',
    'video output',
    'surface',
  ].any(value.contains);
}

enum AutomaticVideoDecoderRecovery {
  unrelated,
  softwareFallback,
  normalSourceRecovery,
}

bool isLikelyAuxiliaryCodecFailure({
  required String message,
  String? currentAudioCodec,
}) {
  final words =
      ' ${message.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} ';
  const knownAudioCodecs = <String>{
    'truehd',
    'eac3',
    'ac3',
    'dts',
    'aac',
    'flac',
    'opus',
  };
  if (knownAudioCodecs.any((codec) => words.contains(' $codec ')) ||
      words.contains(' audio codec ') ||
      words.contains(' audio decoder ')) {
    return true;
  }
  final selectedCodec = currentAudioCodec?.trim().toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9]+'),
    '',
  );
  if (selectedCodec == null || selectedCodec.length < 3) return false;
  return words.replaceAll(' ', '').contains(selectedCodec);
}

/// Decides whether an engine error is allowed to reopen the video decoder.
///
/// Once MPV has published decoded video parameters, an unqualified codec-open
/// error is commonly from a late audio or subtitle track. Reopening the whole
/// source with software *video* decoding in that state can make otherwise
/// smooth TV playback stutter. Explicit video/MediaCodec failures still use
/// the existing compatibility fallback.
AutomaticVideoDecoderRecovery automaticVideoDecoderRecovery({
  required String message,
  required bool decodedVideoObserved,
  String? currentAudioCodec,
}) {
  if (isLikelyAuxiliaryCodecFailure(
    message: message,
    currentAudioCodec: currentAudioCodec,
  )) {
    return AutomaticVideoDecoderRecovery.normalSourceRecovery;
  }
  if (!isLikelyVideoDecodeFailure(message)) {
    return AutomaticVideoDecoderRecovery.unrelated;
  }
  if (!decodedVideoObserved) {
    return AutomaticVideoDecoderRecovery.softwareFallback;
  }
  final value = message.toLowerCase();
  final explicitlyVideo = const [
    'mediacodec',
    'video decoder',
    'video codec',
    'video output',
    'hardware decoding',
    'hwdec',
    'video surface',
    'surface',
  ].any(value.contains);
  return explicitlyVideo
      ? AutomaticVideoDecoderRecovery.softwareFallback
      : AutomaticVideoDecoderRecovery.normalSourceRecovery;
}

String? automaticVideoDecoderRecoveryReasonCode({
  required AutomaticVideoDecoderRecovery recovery,
  required bool decodedVideoObserved,
}) => recovery == AutomaticVideoDecoderRecovery.normalSourceRecovery
    ? decodedVideoObserved
          ? 'auxiliary_codec_error_after_video'
          : 'audio_codec_open_failed'
    : null;

bool automaticDecoderFailureNeedsLibraryRecovery({
  required bool automatic,
  required bool hasLibrarySession,
  required Object error,
}) =>
    automatic &&
    hasLibrarySession &&
    classifyLibraryPlaybackStartupFailure(error) != null;

Duration? playerSeekOffsetForKey(
  LogicalKeyboardKey key, {
  int backSeconds = 10,
  int forwardSeconds = 10,
}) {
  if (key == LogicalKeyboardKey.keyJ || key == LogicalKeyboardKey.mediaRewind) {
    return Duration(seconds: -backSeconds);
  }
  if (key == LogicalKeyboardKey.keyL ||
      key == LogicalKeyboardKey.mediaFastForward) {
    return Duration(seconds: forwardSeconds);
  }
  return null;
}

/// Whether a compatibility stream needs the media server's audio picker.
///
/// A transcoded stream normally exposes only the selected audio stream to MPV,
/// so the server capability is the only way to reach the other tracks. Direct
/// play continues to use MPV's embedded-track picker.
@visibleForTesting
bool shouldUseLibraryServerAudioPicker({
  required LibraryPlaybackRequest? request,
  required int embeddedTrackCount,
}) {
  if (request == null ||
      !request.isCompatibilityStream ||
      request.serverAudioTracks.length < 2 ||
      request.onServerAudioTrackSelected == null) {
    return false;
  }
  return embeddedTrackCount < request.serverAudioTracks.length;
}

/// Re-prepares a compatibility stream with an exact server audio track and
/// gives the replacement capability to the owning library player route.
@visibleForTesting
Future<bool> handoffLibraryServerAudioTrack({
  required LibraryPlaybackRequest request,
  required String trackId,
  required Duration position,
  required Future<bool> Function(LibraryPlaybackRequest request) handoff,
}) async {
  final prepare = request.onServerAudioTrackSelected;
  if (prepare == null ||
      trackId == request.selectedServerAudioTrackId ||
      !request.serverAudioTracks.any((track) => track.id == trackId)) {
    return false;
  }
  final replacement = await prepare(
    trackId,
    position.isNegative ? Duration.zero : position,
  );
  return handoff(replacement);
}

String _formatPlayerDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '${value.inMinutes}:$seconds';
}

String? _normalizedPlayerHudText(String? value, {required int maxLength}) {
  final normalized = value
      ?.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (normalized == null || normalized.isEmpty) return null;
  if (normalized.length <= maxLength) return normalized;
  return '${normalized.substring(0, maxLength).trimRight()}…';
}

class TvPlayerScreen extends ConsumerStatefulWidget {
  const TvPlayerScreen({
    required this.source,
    required this.title,
    required this.debridService,
    required this.launch,
    this.subtitle,
    this.anilistMediaId,
    this.malMediaId,
    this.episode,
    this.coverImageUrl,
    this.libraryPlayback,
    this.onLibraryEpisodeHandoff,
    super.key,
  });

  final String source;
  final String title;
  final DebridService debridService;
  final PlaybackLaunch launch;
  final String? subtitle;
  final int? anilistMediaId;
  final int? malMediaId;
  final int? episode;
  final String? coverImageUrl;
  final LibraryPlaybackSession? libraryPlayback;
  final Future<bool> Function(LibraryPlaybackRequest request)?
  onLibraryEpisodeHandoff;

  @override
  ConsumerState<TvPlayerScreen> createState() => _TvPlayerScreenRouterState();
}

class _TvPlayerScreenRouterState extends ConsumerState<TvPlayerScreen> {
  late String _activeSource;
  late PlaybackLaunch _activeLaunch;
  Duration? _resumeOverride;
  late final WatchPartyPlaybackCoordinator _watchPartyPlayback;
  late final WatchPartyController _watchPartyController;
  late final WatchPartyPlaybackAffinityController _watchPartyAffinity;
  late final AnonymousUsageReporter _anonymousUsageReporter;
  final Object _watchPartyAffinityOwner = Object();
  final Object _anonymousUsageOwner = Object();
  int _watchPartyAffinityRevision = 0;

  bool get _isLibraryPlayback => widget.libraryPlayback != null;
  int? get _anilistMediaId => _isLibraryPlayback
      ? null
      : widget.anilistMediaId ?? _activeLaunch.episode.anilistMediaId;
  int? get _malMediaId => _isLibraryPlayback
      ? null
      : widget.malMediaId ?? _activeLaunch.episode.malMediaId;
  int? get _episodeNumber => _isLibraryPlayback
      ? null
      : widget.episode ?? _activeLaunch.episode.episode;
  String? get _coverImageUrl =>
      widget.coverImageUrl ?? _activeLaunch.episode.coverImageUrl;

  @override
  void initState() {
    super.initState();
    _anonymousUsageReporter = ref.read(anonymousUsageReporterProvider);
    _anonymousUsageReporter.beginStreaming(_anonymousUsageOwner);
    _activeSource = widget.source;
    _activeLaunch = widget.launch;
    _watchPartyAffinity = ref.read(watchPartyPlaybackAffinityProvider.notifier);
    _scheduleWatchPartyAffinity();
    final libraryResume = widget.libraryPlayback?.request.initialPosition;
    if (libraryResume != null && libraryResume > Duration.zero) {
      _resumeOverride = libraryResume;
    }
    final libraryRequest = widget.libraryPlayback?.request;
    final libraryWatchIdentity = libraryRequest?.watchPartyIdentity;
    _watchPartyPlayback = libraryRequest == null
        ? WatchPartyPlaybackCoordinator(
            episode: _activeLaunch.episode,
            release: _activeLaunch.selectedRelease,
            requestedAudio: _activeLaunch.requestedAudio,
          )
        : libraryWatchIdentity != null
        ? WatchPartyPlaybackCoordinator.publicCatalogEpisode(
            anilistMediaId: libraryWatchIdentity.anilistMediaId,
            episode: libraryWatchIdentity.episode,
            title: libraryWatchIdentity.title,
          )
        : WatchPartyPlaybackCoordinator.privateMedia(
            checkpointKey: libraryRequest.checkpointKey,
            timelineIdentity: libraryRequest.timelineIdentity,
            displayTitle: libraryRequest.watchPartyDisplayTitle,
          );
    _watchPartyController = ref.read(watchPartyControllerProvider.notifier);
    unawaited(
      _watchPartyController.attachPlayback(
        port: _watchPartyPlayback,
        media: _watchPartyPlayback.media,
      ),
    );
  }

  @override
  void dispose() {
    _anonymousUsageReporter.endStreaming(_anonymousUsageOwner);
    _watchPartyAffinityRevision++;
    unawaited(
      Future<void>(() {
        _watchPartyAffinity.unbind(_watchPartyAffinityOwner);
      }),
    );
    unawaited(() async {
      try {
        await _watchPartyController.detachPlayback(_watchPartyPlayback);
      } finally {
        await _watchPartyPlayback.dispose();
      }
    }());
    unawaited(_activeLaunch.stream.playbackLease?.close());
    super.dispose();
  }

  Future<void> _adoptPlaybackStream(
    StreamReady stream,
    ReleaseCandidate release,
  ) async {
    final previous = _activeLaunch.stream;
    final adoptedKey = playbackStreamOptionAttemptKey(
      PlaybackStreamOption(stream: stream, release: release),
    );
    _activeSource = stream.uri.toString();
    _activeLaunch = PlaybackLaunch(
      stream: stream,
      episode: _activeLaunch.episode,
      selectedRelease: release,
      requestedAudio: _activeLaunch.requestedAudio,
      alternatives: _activeLaunch.alternatives
          .where((candidate) => candidate.infoHash != release.infoHash)
          .toList(growable: false),
      directAlternatives: _activeLaunch.directAlternatives
          .where(
            (option) => playbackStreamOptionAttemptKey(option) != adoptedKey,
          )
          .toList(growable: false),
    );
    _watchPartyPlayback.updateMedia(
      episode: _activeLaunch.episode,
      release: release,
      requestedAudio: _activeLaunch.requestedAudio,
    );
    _scheduleWatchPartyAffinity();
    if (!identical(previous.playbackLease, stream.playbackLease)) {
      try {
        await previous.playbackLease?.close();
      } catch (_) {
        // The new stream already owns playback. Expiry remains a safe
        // backstop if a platform request prevents immediate proxy teardown.
      }
    }
  }

  @override
  void didUpdateWidget(covariant TvPlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.episode != widget.episode ||
        oldWidget.launch.selectedRelease.infoHash !=
            widget.launch.selectedRelease.infoHash) {
      final previousLease = _activeLaunch.stream.playbackLease;
      _activeSource = widget.source;
      _activeLaunch = widget.launch;
      _watchPartyPlayback.updateMedia(
        episode: _activeLaunch.episode,
        release: _activeLaunch.selectedRelease,
        requestedAudio: _activeLaunch.requestedAudio,
      );
      _scheduleWatchPartyAffinity();
      if (!identical(previousLease, _activeLaunch.stream.playbackLease)) {
        unawaited(previousLease?.close());
      }
      _resumeOverride = null;
    }
  }

  void _scheduleWatchPartyAffinity() {
    final release = _activeLaunch.selectedRelease;
    final stream = _activeLaunch.stream;
    final affinity = widget.libraryPlayback != null
        ? const WatchPartyPlaybackAffinity()
        : WatchPartyPlaybackAffinity(
            preferredProvider: release.provider,
            preferredAuthor: releaseGroupKey(release.releaseName),
            preferredSourceId: release.sourceId,
            preferredWebProviderId: stream.providerId,
            preferredQualityHeight: releaseQualityHeight(release),
            preferredAudio:
                _activeLaunch.requestedAudio ??
                releaseExplicitAudioPreference(release),
          );
    final revision = ++_watchPartyAffinityRevision;
    unawaited(
      Future<void>(() {
        if (!mounted || revision != _watchPartyAffinityRevision) return;
        _watchPartyAffinity.bind(_watchPartyAffinityOwner, affinity);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isLibraryPlayback
        ? widget.title
        : _activeLaunch.episode.playbackDisplayTitle(
            ref.watch(titleLanguagePreferenceProvider),
          );
    return MpvTvPlayerScreen(
      source: _activeSource,
      title: title,
      debridService: widget.debridService,
      launch: _activeLaunch,
      watchPartyPlayback: _watchPartyPlayback,
      libraryPlayback: widget.libraryPlayback,
      onLibraryEpisodeHandoff: widget.onLibraryEpisodeHandoff,
      subtitle: _activeLaunch.stream.externalSubtitle?.toString(),
      anilistMediaId: _anilistMediaId,
      malMediaId: _malMediaId,
      episode: _episodeNumber,
      coverImageUrl: _coverImageUrl,
      initialPosition: _resumeOverride,
      onStreamAdopted: _adoptPlaybackStream,
    );
  }
}

class MpvTvPlayerScreen extends ConsumerStatefulWidget {
  const MpvTvPlayerScreen({
    required this.source,
    required this.title,
    required this.debridService,
    required this.launch,
    this.watchPartyPlayback,
    this.libraryPlayback,
    this.onLibraryEpisodeHandoff,
    required this.onStreamAdopted,
    this.initialPosition,
    this.subtitle,
    this.anilistMediaId,
    this.malMediaId,
    this.episode,
    this.coverImageUrl,
    super.key,
  });

  final String source;
  final String title;
  final DebridService debridService;
  final PlaybackLaunch launch;
  final WatchPartyPlaybackCoordinator? watchPartyPlayback;
  final LibraryPlaybackSession? libraryPlayback;
  final Future<bool> Function(LibraryPlaybackRequest request)?
  onLibraryEpisodeHandoff;
  final Future<void> Function(StreamReady stream, ReleaseCandidate release)
  onStreamAdopted;
  final Duration? initialPosition;
  final String? subtitle;
  final int? anilistMediaId;
  final int? malMediaId;
  final int? episode;
  final String? coverImageUrl;

  @override
  ConsumerState<MpvTvPlayerScreen> createState() => _MpvTvPlayerScreenState();
}

class _MpvTvPlayerScreenState extends ConsumerState<MpvTvPlayerScreen>
    with WidgetsBindingObserver {
  // Async player callbacks must never look up inherited widgets after a
  // handoff/disposal. Refresh this UI-only snapshot when the locale changes.
  TetoLocalizations _uiLocalizations = const TetoLocalizations(
    AppLanguage.english,
  );
  String _tr(String source, [Map<String, Object> arguments = const {}]) =>
      _uiLocalizations.text(source, arguments);

  late final Player _player;
  double _lastDesktopVolume = 100;
  VideoController? _controller;
  late final bool _usesMedia3;
  late bool _media3SurfaceViewEnabled;
  Future<void>? _media3SurfaceCompatibility;
  Media3PlatformPlayer? _media3Player;
  String get _engineKey => _usesMedia3 ? 'media3' : 'mpv';
  String get _engineLabel => _usesMedia3 ? 'Media3 (Built in)' : 'MPV';
  late final TetoTvDatabase _database;
  late TitleLanguagePreference _checkpointTitlePreference;
  late final AniSkipClient _aniSkipClient;
  late final PlaybackDiagnosticSessionRecorder _playbackDiagnostics;
  late final PlaybackPerformanceMonitor _playbackPerformance;
  int? _performanceOpenAttempt;
  int _performanceSeekDepth = 0;
  bool _performanceInForeground = true;
  double? _performanceAndroidDisplayFps;
  late final NextEpisodePreparationController _nextEpisodePreparation;
  late final WatchPartyPlaybackEngineHandle _watchPartyHandle;
  late final WatchPartyPlaybackCoordinator _watchPartyPlayback;
  late final WatchPartyPlayerRouteHandoffController _watchPartyRouteHandoff;
  late final bool _ownsWatchPartyPlayback;
  final Object _watchPartyRouteHandoffOwner = Object();

  Map<String, String> get _httpHeaders => {
    'Accept': '*/*',
    'User-Agent': 'TetoTV/1.10 Android $_engineKey',
    ..._currentStream.headers,
  };
  final _playerRootFocus = FocusNode(debugLabel: 'player.root');
  final _transportFocusScope = FocusScopeNode(
    debugLabel: 'player.transport.scope',
  );
  final _playControlFocus = FocusNode(debugLabel: 'player.play');
  final _progressControlFocus = FocusNode(debugLabel: 'player.progress');
  final _skipControlFocus = FocusNode(debugLabel: 'player.skip-segment');
  final _watchTogetherFocus = FocusNode(debugLabel: 'player.watch-together');
  final _playbackSpeedFocus = FocusNode(debugLabel: 'player.playback-speed');
  final _hiddenHudDpadSeek = HiddenPlayerDpadSeekRepeater();
  Timer? _controlsTimer;
  Timer? _videoWatchdog;
  Timer? _performanceWatchdog;
  StreamSubscription<Duration>? _progressSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<Tracks>? _tracksSubscription;
  StreamSubscription<String>? _errorSubscription;
  bool _controlsVisible = true;
  bool _desktopVolumeDragging = false;
  int _skipHudInteractionVersion = 0;
  bool _progressScrubActive = false;
  int _hudAutoHideHoldCount = 0;
  int _positionEventGeneration = 0;
  bool _progressHandled = false;
  bool _watchingHandled = false;
  bool _watchingSyncInFlight = false;
  Future<void>? _watchingSyncFuture;
  DateTime? _watchingRetryAfter;
  bool _trackingTargetMissingReported = false;
  DateTime? _progressRetryAfter;
  bool _completionHandled = false;
  bool _libraryCompletionThresholdHandled = false;
  final PlayerHandoffGate _episodeHandoff = PlayerHandoffGate();
  final PlayerFailoverNoticeGate _failoverNoticeGate =
      PlayerFailoverNoticeGate();
  final PlaybackAudioDiagnosticEventGate _audioDiagnosticEventGate =
      PlaybackAudioDiagnosticEventGate();
  bool _preferredAudioSelected = false;
  bool _mediaOpenInProgress = false;
  int _mediaOpenVerifications = 0;
  int _mediaOpenRevision = 0;
  final PlayerStartupPlayGate _startupPlay = PlayerStartupPlayGate();
  bool _preferredSubtitleSelected = false;
  String? _trackMessage;
  String? _playbackError;
  bool _playbackErrorDismissed = false;
  bool _retryInProgress = false;
  bool _audioPickerOpen = false;

  bool get _playbackErrorVisible =>
      _playbackError != null && !_playbackErrorDismissed;
  StreamSubscription<void>? _completedSubscription;
  List<SkipSegment> _skips = const [];
  Timer? _skipLoadTimer;
  final SkipSegmentRetryGate _skipLoadRetryGate = SkipSegmentRetryGate();
  Duration? _skipDurationCandidate;
  bool _skipLoadInFlight = false;
  bool _skipLoadComplete = false;
  int _skipLoadAttempts = 0;
  int _skipDurationRestarts = 0;
  int _skipLoadGeneration = 0;
  bool _skipLoadExhaustedTransientFailure = false;
  bool _skipTimingUnavailableNoticeShown = false;
  SkipSegment? _activeSkip;
  bool _canSkipNow = false;
  StreamSubscription<VideoParams>? _videoParamsSubscription;
  bool _videoFrameSeen = false;
  bool _softwareFallbackUsed = false;
  bool _changingDecoder = false;
  String? _media3DecoderSwitchError;
  String? _media3OpenError;
  int _watchdogAttempts = 0;
  final _smoothnessPolicy = PlayerSmoothnessPolicy();
  final _smoothnessClock = Stopwatch()..start();
  bool _checkingPerformance = false;
  bool _checkingDecodedVideo = false;
  bool _playbackPersistenceReady = false;
  bool _watchPartyStreamOpened = false;
  PlaybackDecoderMode _decoderMode = PlaybackDecoderMode.hardwareSafe;
  BoxFit _videoFit = BoxFit.contain;
  double _playbackRate = 1;
  double _subtitleSize = 34;
  int _subtitlePosition = 100;
  int _subtitleDelayMs = 0;
  int _audioDelayMs = 0;
  bool _highContrastSubtitles = false;
  late String _source;
  late ReleaseCandidate _currentRelease;
  late StreamReady _currentStream;
  List<PlaybackStreamOption> _directStreamOptions = const [];
  StreamSubscription<WebStreamSearchProgress>? _sourceDiscoverySubscription;
  final Set<String> _failedDirectStreamKeys = {};
  final Set<ReleaseCandidate> _attemptedReleaseAlternatives = {};
  bool _failingOver = false;
  bool _manualSourceSelectionInProgress = false;
  int _sourceSelectionGeneration = 0;
  bool _prewarming = false;
  bool _prewarmed = false;
  final NextEpisodePrewarmRetryPolicy _prewarmRetry =
      NextEpisodePrewarmRetryPolicy();
  late NextEpisodePrewarmSettingsKey _prewarmSettingsKey;
  bool _preserveNextEpisodePreparation = false;
  DateTime _lastCheckpointSave = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMediaSessionUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  bool _playerHasStartedPlayback = false;
  bool _lastPlayerPlaying = false;
  CatalogEpisodeMetadata? _pausedHudEpisodeMetadata;
  int _pausedHudMetadataGeneration = 0;
  StreamSubscription<MediaAction>? _mediaActionSubscription;
  StreamSubscription<Uri>? _desktopSubtitleSubscription;
  StreamSubscription<MethodCall>? _desktopWorkflowSubscription;
  DesktopMiniPlayerController? _desktopMiniController;
  SeriesPlaybackPreferences _seriesPreferences =
      const SeriesPlaybackPreferences();
  bool _seriesPreferencesReady = false;
  PlaybackAudioPreference _audioPreference = PlaybackAudioPreference.dub;
  late PlaybackAudioPreference? _requestedAudio;
  Duration? _queuedSeekTarget;
  Completer<void>? _seekDrainCompleter;
  Future<VerifiedSkipSeekResult>? _skipSeekOperation;
  bool _skipInProgress = false;
  int _seekBackSeconds = 10;
  int _seekForwardSeconds = 10;
  Color _captionTextColor = Colors.white;
  Color _captionBackgroundColor = Colors.transparent;
  Color _captionOutlineColor = Colors.black;
  double _captionOutlineWidth = 2.5;
  CaptionPosition _captionPosition = const CaptionPosition();
  bool _captionPickerOpen = false;

  PlayerCaptionStyle get _captionStyle => PlayerCaptionStyle(
    textSize: _subtitleSize,
    textColor: _captionTextColor.toARGB32(),
    backgroundColor:
        (_highContrastSubtitles
                ? const Color(0xDD000000)
                : _captionBackgroundColor)
            .toARGB32(),
    outlineColor: _captionOutlineColor.toARGB32(),
    outlineWidth: _captionOutlineWidth,
    position: _captionPosition,
    fallbackPosition: _subtitlePosition,
  );
  final PlayerSkipAutoFocusGate _skipAutoFocusGate = PlayerSkipAutoFocusGate();
  final Set<String> _consumedSkipSegments = {};
  final Set<String> _suppressedAutomaticSkipSegments = {};
  final Set<String> _diagnosticActivatedSkipKeys = {};
  bool _allowExit = false;
  bool _confirmingExit = false;
  TapDownDetails? _touchDoubleTapDetails;
  bool _reportedPlaybackSuccess = false;
  bool _engineHandoffInProgress = false;
  bool _handoffAttemptActive = false;
  bool _handoffReleaseFailed = false;
  bool _playerReleasedForHandoff = false;
  bool _nativePlaybackStateClearedForHandoff = false;
  bool _routePopScheduled = false;
  bool _libraryStartupFailureExitScheduled = false;
  Duration? _pendingHandoffPosition;
  final PlayerReleaseCoordinator _handoffRelease = PlayerReleaseCoordinator(
    waitTimeout: const Duration(seconds: 12),
  );
  final Set<Future<void>> _playerMutationOperations = <Future<void>>{};
  Future<void> _mediaOpenQueue = Future<void>.value();
  Duration? _pendingInheritedResume;
  bool _lastResumeSeekSucceeded = true;
  Duration _lastPlayablePosition = Duration.zero;
  DateTime? _lastCommittedEndSeekAt;
  Duration? _lastCommittedEndSeekTarget;
  String? _watchPartyStatus;
  bool _watchPartyActive = false;
  int? _watchPartyWatchingCount;
  bool _guestControlsLocked = false;
  DateTime _lastGuestControlNotice = DateTime.fromMillisecondsSinceEpoch(0);
  int _diagnosticStreamOpenAttempt = 0;
  int _diagnosticConfirmedOpenAttempt = -1;
  int _diagnosticFallbackAttempt = 0;
  int _diagnosticWorkingOpenAttempt = -1;
  String? _diagnosticDecodedVideoSignature;
  Duration _lastDiagnosticPosition = Duration.zero;
  Duration _lastDiagnosticDuration = Duration.zero;
  PlaybackDiagnosticOutcome? _diagnosticLastOutcome;

  bool get _hasUntriedDirectStream => hasUntriedDirectWebStream(
    current: _currentStream,
    options: _directStreamOptions,
    currentFallbackProviderId: _currentRelease.sourceId,
    currentRelease: _currentRelease,
    failedStreamKeys: _failedDirectStreamKeys,
  );
  PlaybackAudioPreference get _effectiveAudioPreference =>
      preferredAudioPreferenceForRelease(
        release: _currentRelease,
        globalPreference: _audioPreference,
        requestedAudio: _requestedAudio,
        seriesAudioLanguage: _seriesPreferences.audioLanguage,
        seriesOverride: _seriesPreferences.audioPreferenceSet,
      );
  String get _effectiveAudioLanguage => preferredPlaybackAudioLanguage(
    globalPreference: _effectiveAudioPreference,
    globalLanguage: ref
        .read(settingsPreferencesProvider)
        .preferredAudioLanguage,
    seriesLanguage: _seriesPreferences.audioLanguage,
    seriesPreferenceSet: _seriesPreferences.audioPreferenceSet,
  );
  bool get _animeFeaturesEnabled => widget.libraryPlayback == null;
  void Function()? _removeWindowsLifecycle;
  ExternalPlayerTarget? get _externalPlayerTarget {
    if (_watchPartyActive ||
        !ref.read(settingsPreferencesProvider).externalPlayerEnabled ||
        !externalPlayerLibraryProviderAllowed(
          widget.libraryPlayback?.request.sourceProviderId,
        )) {
      return null;
    }
    return externalPlayerTargetForStream(_currentStream);
  }

  /// A private-library stream may still have a verified public catalog
  /// identity when it was opened from the unified episode picker. That
  /// identity is sufficient for episode navigation and community skip timing,
  /// but never enables tracker writes, anime checkpoints, or provider
  /// discovery for the private stream itself.
  LibraryWatchPartyIdentity? get _libraryCatalogIdentity =>
      widget.libraryPlayback?.request.watchPartyIdentity;
  bool get _catalogEpisodeFeaturesEnabled =>
      _animeFeaturesEnabled ||
      widget.libraryPlayback?.request.isolation.nextEpisodeEnabled == true;
  bool get _skipSegmentFeaturesEnabled =>
      _animeFeaturesEnabled ||
      widget.libraryPlayback?.request.isolation.aniSkipEnabled == true;
  int? get _catalogAnilistMediaId => _animeFeaturesEnabled
      ? widget.anilistMediaId
      : _libraryCatalogIdentity?.anilistMediaId;
  int? get _catalogMalMediaId => _animeFeaturesEnabled
      ? widget.malMediaId
      : widget.launch.episode.malMediaId;
  int? get _catalogEpisodeNumber =>
      _animeFeaturesEnabled ? widget.episode : _libraryCatalogIdentity?.episode;

  String get _pausedHudEpisodeTitle {
    final metadataTitle = _normalizedPlayerHudText(
      _pausedHudEpisodeMetadata?.title,
      maxLength: 180,
    );
    if (metadataTitle != null) return metadataTitle;
    if (!_animeFeaturesEnabled) {
      final libraryTitle = _normalizedPlayerHudText(
        widget.libraryPlayback?.request.title,
        maxLength: 180,
      );
      if (libraryTitle != null) return libraryTitle;
    }
    final episode = _catalogEpisodeNumber ?? widget.launch.episode.episode;
    return episode > 0 ? 'Episode $episode' : 'Episode';
  }

  String get _pausedHudDescription =>
      _normalizedPlayerHudText(
        _pausedHudEpisodeMetadata?.synopsis,
        maxLength: 1600,
      ) ??
      '';

  PlaybackPresencePresentation? _resolvedPresencePresentation;
  ProviderSubscription<AsyncValue<PlaybackPresencePresentation?>>?
  _presencePresentationSubscription;
  int _presencePresentationGeneration = 0;

  String? get _mediaSessionArtworkUrl =>
      _resolvedPresencePresentation?.artworkUrl ??
      nonEmptyPlaybackArtwork(widget.coverImageUrl) ??
      nonEmptyPlaybackArtwork(widget.launch.episode.coverImageUrl);

  void _listenForPresenceArtwork() {
    final generation = ++_presencePresentationGeneration;
    _presencePresentationSubscription?.close();
    _resolvedPresencePresentation = null;
    final request = widget.libraryPlayback?.request;
    _presencePresentationSubscription = ref.listenManual(
      playbackPresencePresentationProvider((
        catalogMediaId: _animeFeaturesEnabled
            ? widget.anilistMediaId ?? widget.launch.episode.anilistMediaId
            : null,
        libraryRequest: request,
      )),
      (_, next) {
        final presentation = next.asData?.value;
        if (!mounted ||
            generation != _presencePresentationGeneration ||
            _engineHandoffInProgress ||
            _playerReleasedForHandoff ||
            presentation == null ||
            presentation == _resolvedPresencePresentation) {
          return;
        }
        _resolvedPresencePresentation = presentation;
        unawaited(_updateMediaSession(force: true));
      },
      fireImmediately: true,
    );
  }

  Future<void> _loadPausedHudMetadata() async {
    final mediaId = _catalogAnilistMediaId;
    final episode = _catalogEpisodeNumber;
    if (mediaId == null || mediaId <= 0 || episode == null || episode <= 0) {
      return;
    }
    final generation = ++_pausedHudMetadataGeneration;
    final catalog = ref.read(catalogClientProvider);
    // Missing optional metadata is deliberately fail-open and can never delay
    // media playback.
    CatalogEpisodeMetadata? episodeMetadata;
    try {
      episodeMetadata = (await catalog.episodeMetadata(mediaId))[episode];
    } catch (_) {
      // Playback and its controls remain independent of metadata uptime.
    }
    if (!mounted || generation != _pausedHudMetadataGeneration) return;
    setState(() {
      _pausedHudEpisodeMetadata = episodeMetadata;
    });
  }

  PlaybackDiagnosticSourceKind get _diagnosticSourceKind {
    final libraryProvider = widget.libraryPlayback?.request.sourceProviderId
        .trim()
        .toLowerCase();
    if (libraryProvider != null) {
      if (libraryProvider.contains('plex')) {
        return PlaybackDiagnosticSourceKind.plex;
      }
      if (libraryProvider.contains('jellyfin')) {
        return PlaybackDiagnosticSourceKind.jellyfin;
      }
      if (libraryProvider.contains('device') ||
          libraryProvider.contains('local')) {
        return PlaybackDiagnosticSourceKind.local;
      }
      return PlaybackDiagnosticSourceKind.privateLibrary;
    }
    return _currentStream.isWebStream
        ? PlaybackDiagnosticSourceKind.web
        : PlaybackDiagnosticSourceKind.torrent;
  }

  PlaybackDiagnosticDecoder get _diagnosticDecoder => switch (_decoderMode) {
    PlaybackDecoderMode.hardwareSafe =>
      PlaybackDiagnosticDecoder.hardwareAdaptive,
    PlaybackDecoderMode.hardwareDirect =>
      PlaybackDiagnosticDecoder.hardwareDirect,
    PlaybackDecoderMode.software =>
      PlaybackDiagnosticDecoder.softwareCompatibility,
  };

  String? get _diagnosticQuality {
    final height = releaseQualityHeight(_currentRelease);
    return height > 0 ? '${height}p' : null;
  }

  PlaybackDiagnosticAudioIntent get _diagnosticRequestedAudio {
    if (_seriesPreferences.audioPreferenceSet) {
      return playbackDiagnosticAudioIntent(
        playbackAudioPreferenceForLanguage(_seriesPreferences.audioLanguage),
      );
    }
    return playbackDiagnosticAudioIntent(_effectiveAudioPreference);
  }

  PlaybackDiagnosticAudioPreferenceSource
  get _diagnosticAudioPreferenceSource =>
      playbackDiagnosticAudioPreferenceSource(
        release: _currentRelease,
        seriesOverride: _seriesPreferences.audioPreferenceSet,
        requestedAudio: _requestedAudio,
      );

  void _recordDiagnosticAudioTrackSelected({
    required AudioTrack track,
    required Iterable<AudioTrack> tracks,
    required bool preferenceMatched,
  }) {
    if (!_audioDiagnosticEventGate.shouldRecord(
      mediaRevision: _mediaOpenRevision,
      track: track,
      preferenceMatched: preferenceMatched,
    )) {
      return;
    }
    unawaited(
      _playbackDiagnostics.audioTrackSelected(
        requestedAudio: _diagnosticRequestedAudio,
        selectedAudioLanguage: playbackDiagnosticAudioLanguage(track),
        audioPreferenceSource: _diagnosticAudioPreferenceSource,
        audioTrackCount: playbackDiagnosticAudioTrackCount(tracks),
        preferenceMatched: preferenceMatched,
      ),
    );
  }

  void _recordDiagnosticSourceSelected({required bool automatic}) {
    final sourceKind = _diagnosticSourceKind;
    unawaited(
      _playbackDiagnostics.sourceSelected(
        sourceKind: sourceKind,
        quality: _diagnosticQuality,
        automatic: automatic,
        cached: sourceKind == PlaybackDiagnosticSourceKind.torrent
            ? !_currentStream.isDirectTorrent
            : null,
        requestedAudio: _diagnosticRequestedAudio,
        sourceAudioCapability: playbackDiagnosticAudioCapability(
          _currentRelease,
        ),
        audioPreferenceSource: _diagnosticAudioPreferenceSource,
      ),
    );
  }

  void _recordDiagnosticDecoderSelected({
    required bool automatic,
    String? reasonCode,
    String? decoderName,
    bool includeCurrentCodec = false,
  }) {
    unawaited(
      _playbackDiagnostics.decoderSelected(
        decoder: _diagnosticDecoder,
        automatic: automatic,
        codec: includeCurrentCodec ? _player.state.track.video.codec : null,
        decoderName: decoderName,
        reasonCode: reasonCode,
      ),
    );
  }

  void _recordDiagnosticOutcome(
    PlaybackDiagnosticOutcome outcome, {
    String? reasonCode,
  }) {
    _diagnosticLastOutcome = outcome;
    if (outcome == PlaybackDiagnosticOutcome.failed) {
      _playbackPerformance.failed();
    } else if (outcome == PlaybackDiagnosticOutcome.completed) {
      _playbackPerformance.endAttempt();
      _performanceOpenAttempt = null;
    }
    final currentPosition = _player.state.position;
    final currentDuration = _player.state.duration;
    final diagnosticPosition = currentPosition > Duration.zero
        ? currentPosition
        : _lastDiagnosticPosition;
    final diagnosticDuration = currentDuration > Duration.zero
        ? currentDuration
        : _lastDiagnosticDuration;
    unawaited(
      _playbackDiagnostics.finalOutcome(
        outcome: outcome,
        reasonCode: reasonCode,
        position: diagnosticPosition,
        duration: diagnosticDuration,
      ),
    );
  }

  void _recordDiagnosticWorkingOutcome() {
    // Video parameters may arrive while Player.open is still completing. Do
    // not let that asynchronous event put "working" ahead of the corresponding
    // verified stream-open result in the serialized diagnostic timeline.
    if (_diagnosticConfirmedOpenAttempt != _diagnosticStreamOpenAttempt) return;
    if (_diagnosticWorkingOpenAttempt == _diagnosticStreamOpenAttempt) return;
    _diagnosticWorkingOpenAttempt = _diagnosticStreamOpenAttempt;
    _recordDiagnosticOutcome(PlaybackDiagnosticOutcome.working);
  }

  void _recordDiagnosticStreamOpenResult({
    required int attempt,
    required bool succeeded,
    String? reasonCode,
  }) {
    if (!succeeded && attempt == _performanceOpenAttempt) {
      _playbackPerformance.failed();
    }
    unawaited(
      _playbackDiagnostics.streamOpened(
        sourceKind: _diagnosticSourceKind,
        succeeded: succeeded,
        codec: _player.state.track.video.codec,
        reasonCode: reasonCode,
        attempt: attempt,
      ),
    );
    if (!succeeded) return;
    _diagnosticConfirmedOpenAttempt = attempt;
    if (_videoFrameSeen) _recordDiagnosticWorkingOutcome();
  }

  bool get _hasNextEpisodeControl =>
      _catalogEpisodeFeaturesEnabled &&
      _catalogAnilistMediaId != null &&
      _catalogAnilistMediaId! > 0 &&
      _catalogEpisodeNumber != null &&
      _catalogEpisodeNumber! > 0;

  bool get _hasPreviousEpisodeControl => _hasNextEpisodeControl;

  bool get _previousEpisodeControlEnabled =>
      _hasPreviousEpisodeControl &&
      !_episodeHandoff.isEntered &&
      playerPreviousEpisodeAvailable(_catalogEpisodeNumber);

  bool get _nextEpisodeControlEnabled {
    if (!_hasNextEpisodeControl || _episodeHandoff.isEntered) return false;
    final episodeCount = widget.launch.episode.episodeCount;
    return episodeCount == null || _catalogEpisodeNumber! < episodeCount;
  }

  Future<void> _bootstrapPlayback() async {
    Duration? resume = widget.initialPosition;
    try {
      var appearance = ref.read(settingsPreferencesProvider);
      _audioPreference = appearance.preferredAudio;
      _seekBackSeconds = appearance.seekBackSeconds;
      _seekForwardSeconds = appearance.seekForwardSeconds;
      _captionTextColor = Color(appearance.captionTextColor);
      _captionBackgroundColor = Color(appearance.captionBackgroundColor);
      _captionOutlineColor = Color(appearance.captionOutlineColor);
      _captionOutlineWidth = appearance.captionOutlineWidth;
      _captionPosition = appearance.captionPosition;
      _subtitleSize = appearance.captionTextSize;
      if (_catalogAnilistMediaId case final mediaId?) {
        _seriesPreferences = await _database.seriesPreferences(mediaId);
        _seriesPreferencesReady = true;
        appearance = effectiveCaptionSettings(appearance, _seriesPreferences);
        _captionTextColor = Color(appearance.captionTextColor);
        _captionBackgroundColor = Color(appearance.captionBackgroundColor);
        _captionOutlineColor = Color(appearance.captionOutlineColor);
        _captionOutlineWidth = appearance.captionOutlineWidth;
        _captionPosition = appearance.captionPosition;
        if (_seriesPreferences.audioPreferenceSet) {
          _audioPreference =
              playbackAudioPreferenceForLanguage(
                _seriesPreferences.audioLanguage,
              ) ??
              _audioPreference;
        }
        _decoderMode = _usesMedia3
            ? PlaybackDecoderMode.hardwareSafe
            : switch (_seriesPreferences.decoder) {
                'hardware-direct' when !_usesMedia3 =>
                  PlaybackDecoderMode.hardwareDirect,
                'software' => PlaybackDecoderMode.software,
                _ => PlaybackDecoderMode.hardwareSafe,
              };
        _videoFit = switch (_seriesPreferences.videoFit) {
          'cover' => BoxFit.cover,
          'fill' => BoxFit.fill,
          _ => BoxFit.contain,
        };
        // Appearance has one owner: Caption Studio. Legacy per-show size
        // snapshots must not silently shadow a newly applied global value.
        _subtitleSize = appearance.captionTextSize;
        _subtitlePosition = _seriesPreferences.subtitlePosition;
        _subtitleDelayMs = _seriesPreferences.subtitleDelayMs;
        _audioDelayMs = _seriesPreferences.audioDelayMs;
        _highContrastSubtitles = _seriesPreferences.highContrastSubtitles;
        if (_animeFeaturesEnabled &&
            resume == null &&
            !widget.launch.episode.startFromBeginning &&
            widget.episode != null) {
          final checkpoint = await _database.checkpoint(
            mediaId,
            widget.episode!,
          );
          if (checkpoint != null &&
              !checkpoint.completed &&
              checkpoint.position > const Duration(seconds: 15) &&
              checkpoint.progress < .95) {
            resume = checkpoint.position;
            _pendingInheritedResume = resume;
          }
        }
      }
      if (!_usesMedia3 &&
          _decoderMode == PlaybackDecoderMode.hardwareSafe &&
          releaseRequiresSoftwareDecoder(_currentRelease)) {
        _decoderMode = PlaybackDecoderMode.software;
        _softwareFallbackUsed = true;
      }
      _applyCaptionDefaultForRelease(_currentRelease);
      _watchPartyPlayback.updateRequestedAudio(_effectiveAudioPreference);
      if (_media3SurfaceCompatibility case final compatibility?) {
        await compatibility;
      }
      if (!mounted || _engineHandoffInProgress) return;
      if (await _openConfiguredDefaultPlayer(appearance, resume: resume)) {
        return;
      }
      if (!mounted || _engineHandoffInProgress) return;
      _recordDiagnosticSourceSelected(
        automatic: widget.launch.episode.autoPlay,
      );
      _recordDiagnosticDecoderSelected(
        automatic: true,
        reasonCode: _softwareFallbackUsed ? 'codec_compatibility' : null,
      );
      try {
        final opened = await _openMedia(
          resume: resume,
          propagateFailure: true,
          requireDecodedVideo: _animeFeaturesEnabled,
        );
        if (!opened) return;
      } catch (error) {
        if (!mounted || _engineHandoffInProgress) return;
        await _tryNextStream(error.toString());
        return;
      }
      if (resume != null && mounted && !_engineHandoffInProgress) {
        _showTrackMessage(
          _lastResumeSeekSucceeded
              ? _tr("Resumed at {value1}", {
                  'value1': _formatPlayerDuration(resume),
                })
              : _tr("Could not restore the saved position"),
        );
      }
    } finally {
      _playbackPersistenceReady = true;
      // The initial position/duration callbacks can arrive while persistence
      // is still guarded. Publish the newly ready sample explicitly so a
      // Watch Party host does not remain invisible until the next player tick.
      if (mounted && !_engineHandoffInProgress) {
        _publishWatchPartyPlayback();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _usesMedia3 = useBuiltInMedia3(
      preference: ref.read(settingsPreferencesProvider).preferredPlayer,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
    );
    // Settings changes apply on the next open. Resolve the known device
    // compatibility choice before the first Media3 source is opened.
    _media3SurfaceViewEnabled =
        _usesMedia3 &&
        ref.read(settingsPreferencesProvider).media3SurfaceViewEnabled;
    if (_media3SurfaceViewEnabled) {
      _media3SurfaceCompatibility = _applyMedia3DeviceSurfaceCompatibility();
    }
    final initialParty = ref.read(watchPartyControllerProvider);
    _watchPartyStatus = watchPartyPlayerStatus(initialParty);
    _watchPartyActive = initialParty.isActive;
    _watchPartyWatchingCount = initialParty.isActive
        ? watchPartyViewerCount(initialParty)
        : null;
    _guestControlsLocked = initialParty.guestPlaybackControlsLocked;
    ref.listenManual(watchPartyControllerProvider, (_, next) {
      final status = watchPartyPlayerStatus(next);
      final locked = next.guestPlaybackControlsLocked;
      final active = next.isActive;
      final watchingCount = next.isActive ? watchPartyViewerCount(next) : null;
      if (!mounted ||
          status == _watchPartyStatus &&
              locked == _guestControlsLocked &&
              active == _watchPartyActive &&
              watchingCount == _watchPartyWatchingCount) {
        return;
      }
      final becameLocked = locked && !_guestControlsLocked;
      final activityChanged = active != _watchPartyActive;
      if (locked) {
        _hiddenHudDpadSeek.cancel();
      }
      setState(() {
        _watchPartyStatus = status;
        _watchPartyActive = active;
        _watchPartyWatchingCount = watchingCount;
        _guestControlsLocked = locked;
        if (locked) {
          _queuedSeekTarget = null;
        }
      });
      if (activityChanged) {
        if (active) _startupPlay.cancel();
        if (active && _playbackRate != 1) {
          unawaited(_resetPlaybackRateForWatchParty());
        }
        _maybePrewarmNextEpisode(
          position: _player.state.position,
          duration: _player.state.duration,
        );
      }
      if (becameLocked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_guestControlsLocked) return;
          _showControls();
          _watchTogetherFocus.requestFocus();
          _showGuestControlLockMessage();
        });
      }
    });
    // Final checkpoints and preferences are written during State.dispose,
    // after Riverpod has invalidated ConsumerState.ref.
    _database = ref.read(tetoTvDatabaseProvider);
    _checkpointTitlePreference = ref.read(titleLanguagePreferenceProvider);
    ref.listenManual(titleLanguagePreferenceProvider, (_, next) {
      _checkpointTitlePreference = next;
    });
    _aniSkipClient = AniSkipClient(
      cacheStore: TetoTvAniSkipCacheStore(_database),
    );
    _nextEpisodePreparation = ref.read(
      nextEpisodePreparationControllerProvider,
    );
    _prewarmSettingsKey = NextEpisodePrewarmSettingsKey.fromSettings(
      ref.read(settingsPreferencesProvider),
    );
    ref.listenManual(settingsPreferencesProvider, (previous, next) {
      if (previous != null &&
          (previous.captionTextSize != next.captionTextSize ||
              previous.captionTextColor != next.captionTextColor ||
              previous.captionBackgroundColor != next.captionBackgroundColor ||
              previous.captionOutlineColor != next.captionOutlineColor ||
              previous.captionOutlineWidth != next.captionOutlineWidth ||
              previous.captionPosition != next.captionPosition)) {
        _syncCaptionAppearance(
          effectiveCaptionSettings(next, _seriesPreferences),
        );
      }
      final key = NextEpisodePrewarmSettingsKey.fromSettings(next);
      if (key == _prewarmSettingsKey) return;
      _prewarmSettingsKey = key;
      _invalidateNextEpisodePreparation();
    });
    _source = widget.source;
    _currentRelease = widget.launch.selectedRelease;
    _currentStream = widget.launch.stream;
    _requestedAudio = widget.launch.requestedAudio;
    unawaited(_loadPausedHudMetadata());
    _playbackDiagnostics = PlaybackDiagnosticSessionRecorder(
      database: _database,
    );
    _pendingInheritedResume = widget.initialPosition;
    _directStreamOptions = mergePlaybackStreamOptions([
      PlaybackStreamOption(stream: _currentStream, release: _currentRelease),
      ...widget.launch.directAlternatives.where(
        (option) => playbackEpisodeIdentityIsCompatible(
          episode: widget.launch.episode,
          stream: option.stream,
          release: option.release,
        ),
      ),
    ], const []);
    _ownsWatchPartyPlayback = widget.watchPartyPlayback == null;
    final libraryPlayback = widget.libraryPlayback;
    final libraryWatchIdentity = libraryPlayback?.request.watchPartyIdentity;
    _watchPartyPlayback =
        widget.watchPartyPlayback ??
        (libraryPlayback == null
            ? WatchPartyPlaybackCoordinator(
                episode: widget.launch.episode,
                release: widget.launch.selectedRelease,
                requestedAudio: widget.launch.requestedAudio,
              )
            : libraryWatchIdentity != null
            ? WatchPartyPlaybackCoordinator.publicCatalogEpisode(
                anilistMediaId: libraryWatchIdentity.anilistMediaId,
                episode: libraryWatchIdentity.episode,
                title: libraryWatchIdentity.title,
              )
            : WatchPartyPlaybackCoordinator.privateMedia(
                checkpointKey: libraryPlayback.request.checkpointKey,
                timelineIdentity: libraryPlayback.request.timelineIdentity,
                displayTitle: libraryPlayback.request.watchPartyDisplayTitle,
              ));
    // Inject the Android backend into the same state/stream contract. MPV is
    // never initialized when the viewer explicitly selects built-in Media3.
    unawaited(
      AndroidTvBridge.instance.recordPlayerCrashPhase(
        media3: _usesMedia3,
        phase: PlayerCrashPhase.initializing,
      ),
    );
    if (_usesMedia3) _media3Player = Media3PlatformPlayer();
    _player = Player(
      platformPlayer: _media3Player,
      configuration: const PlayerConfiguration(
        title: 'TetoTV',
        // Debrid streams are seekable HTTP sources; a 48 MiB cache keeps
        // playback smooth without starving low-memory Fire TV devices.
        bufferSize: 48 * 1024 * 1024,
        libass: true,
        libassAndroidFont: 'assets/fonts/NotoSans-Regular.ttf',
        libassAndroidFontName: 'Noto Sans',
      ),
    );
    if (!_usesMedia3) {
      _controller = VideoController(
        _player,
        configuration: PlatformCapabilities.android
            ? tetoTvVideoControllerConfiguration
            : const VideoControllerConfiguration(
                enableHardwareAcceleration: true,
                hwdec: 'auto-safe',
              ),
      );
    }
    _listenForPresenceArtwork();
    _performanceInForeground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _playbackPerformance = PlaybackPerformanceMonitor(
      sessionId: _playbackDiagnostics.sessionId,
      engine: _engineKey,
      readProperty: _readPlaybackPerformanceProperty,
      context: () => PlaybackPerformanceContext(
        position: _player.state.position,
        duration: _player.state.duration,
        playing: _player.state.playing,
        buffering: _player.state.buffering,
        seeking: _performanceSeekDepth > 0,
        hudVisible: _controlsVisible,
        inForeground: _performanceInForeground && !_engineHandoffInProgress,
        playbackSpeed: _player.state.rate,
        androidDisplayFps: _performanceAndroidDisplayFps,
      ),
      persist: _database.savePlaybackPerformanceSnapshot,
    );
    WidgetsBinding.instance.addObserver(this);
    _watchPartyHandle = _watchPartyPlayback.bindEngine(
      engine: _engineKey,
      play: () => _trackPlayerMutation(() async {
        if (_playerReleasedForHandoff) return;
        await _player.play();
      }),
      pause: () => _trackPlayerMutation(() async {
        if (_playerReleasedForHandoff) return;
        _startupPlay.cancel();
        await _player.pause();
      }),
      seekTo: (position) => _trackPlayerMutation(() async {
        if (_playerReleasedForHandoff) return;
        _pendingInheritedResume = null;
        await _seekWithPerformanceDiagnostics(position, userInitiated: false);
        _recordCommittedSeek(position);
      }),
    );
    _watchPartyRouteHandoff = ref.read(watchPartyPlayerRouteHandoffProvider)
      ..bind(
        _watchPartyRouteHandoffOwner,
        () => _prepareForEngineHandoff(_effectiveHandoffPosition()),
        onReleasedPlayerAbandoned: () async {
          if (!mounted || !_playerReleasedForHandoff) return;
          await _popPlayerRouteAfterHandoff(Navigator.of(context));
        },
      );
    _progressSubscription = _player.stream.position.listen(_onPosition);
    _durationSubscription = _player.stream.duration.listen((duration) {
      if (duration > Duration.zero) _lastDiagnosticDuration = duration;
      if (_skipSegmentFeaturesEnabled) {
        _scheduleSkipSegmentLoad(duration);
      }
      _reportLibraryPlayback();
      _publishWatchPartyPlayback();
    });
    _errorSubscription = _player.stream.error.listen((message) {
      if (_usesMedia3 && _changingDecoder) {
        // A replacement decoder can fail before the native method reply.
        // Preserve that failure for the transaction instead of dropping it.
        _media3DecoderSwitchError = message;
        return;
      }
      if (_usesMedia3 &&
          (_mediaOpenInProgress || _mediaOpenVerifications > 0)) {
        // Preserve asynchronous codec-init failures for the current open's
        // verification. Starting another source here would race that open;
        // discarding the error would wait for a no-frame timeout instead.
        _media3OpenError = message;
        return;
      }
      // Reopening MPV can briefly replay the error which caused the reopen.
      // The in-flight mutation owns that result; starting source failover at
      // the same time races two opens against one native player.
      if (_changingDecoder ||
          _mediaOpenInProgress ||
          _mediaOpenVerifications > 0 ||
          _engineHandoffInProgress ||
          _playbackError != null) {
        return;
      }
      // Plex/Jellyfin can replace an unsupported audio or video codec with a
      // compatibility stream. Prefer that typed recovery over reopening the
      // same private source with a video-only decoder change.
      if (widget.libraryPlayback != null &&
          _handleLibraryStartupFailure(message)) {
        return;
      }
      final decoderRecovery = automaticVideoDecoderRecovery(
        message: message,
        decodedVideoObserved: _videoFrameSeen,
        currentAudioCodec: _player.state.track.audio.codec,
      );
      if (decoderRecovery ==
          AutomaticVideoDecoderRecovery.normalSourceRecovery) {
        // Preserve the already-decoding hardware path and use the ordinary
        // source/audio failover. The fixed override makes future reports show
        // why a video decoder reopen was intentionally avoided without ever
        // storing the raw engine error or codec name.
        unawaited(
          _tryNextStream(
            message,
            diagnosticReasonCode: automaticVideoDecoderRecoveryReasonCode(
              recovery: decoderRecovery,
              decodedVideoObserved: _videoFrameSeen,
            ),
          ),
        );
        return;
      }
      if (!_usesMedia3 &&
          decoderRecovery == AutomaticVideoDecoderRecovery.softwareFallback &&
          !_softwareFallbackUsed &&
          !_hasUntriedDirectStream) {
        unawaited(_restartWithSoftwareDecoder(message));
        return;
      }
      if (widget.libraryPlayback != null) {
        _showLibraryRuntimeError();
        return;
      }
      unawaited(_tryNextStream(message));
    });
    _completedSubscription = _player.stream.completed.listen((completed) {
      if (completed) _handlePlaybackCompleted();
    });
    _videoParamsSubscription = _player.stream.videoParams.listen((params) {
      if (params.w == null || params.h == null) return;
      if (_usesMedia3 && _changingDecoder) return;
      _playbackPerformance.markVideoParametersAvailable();
      _videoFrameSeen = true;
      unawaited(_confirmMpvStartupPlay());
      _maybeSyncWatching();
      if (!_reportedPlaybackSuccess) {
        _reportedPlaybackSuccess = true;
        unawaited(_recordEngineSuccess());
      }
      final diagnosticSignature = '$_mediaOpenRevision:${_decoderMode.name}';
      if (_diagnosticDecodedVideoSignature != diagnosticSignature) {
        _diagnosticDecodedVideoSignature = diagnosticSignature;
        _recordDiagnosticDecoderSelected(
          automatic: true,
          reasonCode: 'video_parameters_available',
          includeCurrentCodec: true,
        );
      }
      _recordDiagnosticWorkingOutcome();
      _videoWatchdog?.cancel();
      debugPrint('\n--- PLAYBACK DIAGNOSTICS ---');
      debugPrint('Resolution: ${params.w}x${params.h}');
      debugPrint('Pixel format: ${params.pixelformat ?? "unknown"}');
      debugPrint('Hardware Pixel format: ${params.hwPixelformat ?? "unknown"}');
      debugPrint('Color matrix: ${params.colormatrix ?? "unknown"}');
      debugPrint('Color levels (range): ${params.colorlevels ?? "unknown"}');
      debugPrint('Primaries (HDR/SDR): ${params.primaries ?? "unknown"}');
      debugPrint('Gamma: ${params.gamma ?? "unknown"}');
      debugPrint(
        'Video Codec: ${_player.state.track.video.codec ?? "unknown"}',
      );
      debugPrint(
        'Audio Codec: ${_player.state.track.audio.codec ?? "unknown"}',
      );
      debugPrint('Player/Backend: $_engineLabel');
      if (!_usesMedia3) {
        debugPrint('VO/hwdec: gpu / ${hwdecForPlaybackMode(_decoderMode)}');
      }
      debugPrint('----------------------------\n');
      unawaited(_matchContentFrameRate());
      unawaited(_inspectDecodedVideo(params));
    });
    _lastPlayerPlaying = _player.state.playing;
    _playerHasStartedPlayback = _lastPlayerPlaying;
    _playingSubscription = _player.stream.playing.listen((playing) {
      final wasPlaying = _lastPlayerPlaying;
      _lastPlayerPlaying = playing;
      if (playing && !_playerHasStartedPlayback) {
        unawaited(
          AndroidTvBridge.instance.recordPlayerCrashPhase(
            media3: _usesMedia3,
            phase: PlayerCrashPhase.playing,
          ),
        );
      }
      if (playing) _playerHasStartedPlayback = true;
      _maybeSyncWatching();
      if (playing && _watchPartyActive && !_videoFrameSeen) {
        _startVideoWatchdog();
      }
      if (mounted && wasPlaying && !playing && !_engineHandoffInProgress) {
        // A paused player keeps its HUD available so the episode synopsis can
        // be read. It can still be dismissed immediately with Back or a tap.
        _controlsTimer?.cancel();
        if (!_controlsVisible) setState(() => _controlsVisible = true);
      } else if (mounted && !wasPlaying && playing && _controlsVisible) {
        _scheduleControlsHide();
      }
      _playbackPerformance.stateChanged();
      _reportLibraryPlayback(force: true);
      _publishWatchPartyPlayback();
      unawaited(_updateMediaSession(force: true));
    });
    _bufferingSubscription = _player.stream.buffering.listen((_) {
      _playbackPerformance.stateChanged();
      _maybeSyncWatching();
    });
    _mediaActionSubscription = AndroidTvBridge.instance.mediaActions.listen(
      _handleMediaAction,
    );
    if (PlatformCapabilities.windows) {
      _desktopMiniController = ref.read(desktopMiniPlayerProvider.notifier);
      _desktopSubtitleSubscription = desktopSubtitleDrops.stream.listen((
        uri,
      ) async {
        if (!mounted ||
            _engineHandoffInProgress ||
            _playbackErrorVisible ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        try {
          await _player.setSubtitleTrack(
            SubtitleTrack.uri(uri.toString(), title: 'Local subtitles'),
          );
          if (mounted) _showTrackMessage(_tr('Local subtitles loaded'));
        } catch (_) {
          if (mounted) {
            _showTrackMessage(_tr('This subtitle file could not be loaded.'));
          }
        }
      });
      _desktopWorkflowSubscription = WindowsDesktopBridge.events.listen((
        event,
      ) {
        if (event.method == 'windowHiddenToTray' && !_engineHandoffInProgress) {
          unawaited(_player.pause().catchError((Object _) {}));
          unawaited(
            _persistPlayback(
              _effectiveHandoffPosition(),
              force: true,
            ).catchError((Object _) {}),
          );
        }
      });
      _removeWindowsLifecycle = WindowsLifecycle.instance.register(
        onClose: () => _prepareForEngineHandoff(_effectiveHandoffPosition()),
        onSuspend: () async {
          if (_engineHandoffInProgress || _playerReleasedForHandoff) return;
          _startupPlay.cancel();
          await _player.pause();
          await _persistPlayback(_effectiveHandoffPosition(), force: true);
        },
      );
    }
    unawaited(_bootstrapPlayback());
    if (_skipSegmentFeaturesEnabled) {
      _scheduleSkipSegmentLoad(_player.state.duration);
    }
    if (_animeFeaturesEnabled) {
      unawaited(_startWebSourceDiscovery());
    }
    _scheduleControlsHide();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _playControlFocus.requestFocus();
      if (_currentStream.externalSubtitleRejected) {
        _showTrackMessage(
          _tr(
            "External subtitles were blocked because they were unsafe or unsupported.",
          ),
        );
      }
    });
  }

  Future<void> _applyMedia3DeviceSurfaceCompatibility() async {
    try {
      final profile = await AndroidTvBridge.instance.getDeviceProfile().timeout(
        const Duration(seconds: 2),
      );
      if (!mounted || !_media3SurfaceViewEnabled) return;
      final enabled = media3SurfaceViewForDevice(
        requested: _media3SurfaceViewEnabled,
        manufacturer: profile.manufacturer,
        model: profile.model,
      );
      if (!enabled) setState(() => _media3SurfaceViewEnabled = false);
    } catch (_) {
      // Keep the selected rendering mode if the device bridge is unavailable.
    }
  }

  bool get _canApplyTrackSelection =>
      mounted && !_engineHandoffInProgress && !_playerReleasedForHandoff;

  @override
  void didUpdateWidget(covariant MpvTvPlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.launch.episode != widget.launch.episode ||
        oldWidget.libraryPlayback?.request != widget.libraryPlayback?.request) {
      // A reused route must not keep another episode's resolved part/cover or
      // accept its late lookup after a new file has been selected.
      _listenForPresenceArtwork();
      if (_canApplyTrackSelection) {
        unawaited(_updateMediaSession(force: true));
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _uiLocalizations = TetoLocalizations.of(context);
    _updatePerformanceDisplayRate();
  }

  @override
  void didChangeMetrics() => _updatePerformanceDisplayRate();

  void _updatePerformanceDisplayRate() {
    if (!mounted || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    // Cached while the context is live; persistence during dispose must not
    // perform an inherited-widget lookup. This is display Hz, not source FPS.
    _performanceAndroidDisplayFps = View.maybeOf(context)?.display.refreshRate;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _performanceInForeground = state == AppLifecycleState.resumed;
    // Android can briefly become inactive during startup focus/display changes.
    // Suspend confirmation there; only a real background transition cancels it.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _startupPlay.cancel();
    } else if (_performanceInForeground) {
      unawaited(_confirmMpvStartupPlay());
    }
    _playbackPerformance.stateChanged();
    if (!_performanceInForeground) unawaited(_playbackPerformance.flush());
  }

  Future<String?> _readPlaybackPerformanceProperty(String property) async {
    if (!_canApplyTrackSelection || _mediaOpenInProgress) return null;
    if (_media3Player case final media3?) {
      return media3.readProperty(property);
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return null;
    // The monitor probes only after Player.open has completed. Skipping the
    // initialization awaits prevents a delayed read from crossing disposal.
    // All properties are fixed, optional scalar counters; never dump metadata.
    return platform.getProperty(property, waitForInitialization: false);
  }

  Future<void> _seekWithPerformanceDiagnostics(
    Duration position, {
    bool userInitiated = true,
  }) async {
    _smoothnessPolicy.reset();
    _performanceSeekDepth++;
    _playbackPerformance.noteSeek(userInitiated: userInitiated);
    try {
      await _player.seek(position);
    } finally {
      _performanceSeekDepth--;
      _playbackPerformance.stateChanged();
    }
  }

  void _onTracksChanged(int mediaRevision) {
    unawaited(_runTrackedTrackSelection(mediaRevision));
  }

  Future<void> _runTrackedTrackSelection(int mediaRevision) async {
    try {
      await _trackPlayerMutation(
        () => _serializeMediaOpen(() async {
          // A tracks event may have been queued before the previous media was
          // replaced. Never trust its payload: the settled player snapshot is
          // the only list that can belong to the active media revision. The
          // shared media queue also prevents a checked track command from
          // landing on media opened while that command was in flight.
          await Future<void>.delayed(Duration.zero);
          if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) {
            return;
          }
          await _selectPreferredTracks(
            _player.state.tracks,
            expectedMediaRevision: mediaRevision,
          );
        }),
      );
    } catch (error, stackTrace) {
      if (_canApplyTrackSelection) {
        debugPrint('MPV track selection failed: $error\n$stackTrace');
      }
    }
  }

  Future<void> _applyPreferredAudio(
    Tracks tracks, {
    int? expectedMediaRevision,
  }) async {
    final mediaRevision = expectedMediaRevision ?? _mediaOpenRevision;
    if (_preferredAudioSelected ||
        _mediaOpenInProgress ||
        mediaRevision != _mediaOpenRevision ||
        !_canApplyTrackSelection) {
      return;
    }
    final device = await AndroidTvBridge.instance.getDeviceProfile();
    // Device-profile lookup crosses the platform channel. The player route can
    // begin an engine handoff while it is pending, so never resume against a
    // player whose release has already started.
    if (_preferredAudioSelected ||
        _mediaOpenInProgress ||
        mediaRevision != _mediaOpenRevision ||
        !_canApplyTrackSelection) {
      return;
    }
    final globalAudioLanguage = ref
        .read(settingsPreferencesProvider)
        .preferredAudioLanguage;
    final useLanguagePreference =
        _seriesPreferences.audioPreferenceSet || globalAudioLanguage != 'auto';
    final preferred = useLanguagePreference
        ? preferredAudioTrackForLanguage(
            tracks.audio,
            language: _effectiveAudioLanguage,
            preferSurround: device.hasHdmiAudio,
            // A demuxer may announce its default track before publishing the
            // rest. Do not lock a temporary fallback.
            allowFallback: false,
          )
        : preferredAudioTrack(
            tracks.audio,
            preference: _effectiveAudioPreference,
            preferSurround: device.hasHdmiAudio,
            allowFallback: false,
          );
    if (preferred == null || !_canApplyTrackSelection) return;
    final matchesPreference = useLanguagePreference
        ? playerTrackMatchesAudioLanguage(preferred, _effectiveAudioLanguage)
        : playerTrackMatchesAudioPreference(
            preferred,
            _effectiveAudioPreference,
          );
    if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
    await _player.setAudioTrack(preferred);
    if (mediaRevision != _mediaOpenRevision ||
        _mediaOpenInProgress ||
        !_canApplyTrackSelection) {
      return;
    }
    _recordDiagnosticAudioTrackSelected(
      track: preferred,
      tracks: tracks.audio,
      preferenceMatched: matchesPreference,
    );
    // A failed engine command must remain retryable on the next track snapshot.
    _preferredAudioSelected = matchesPreference;
  }

  Future<void> _applyPreferredSubtitle(
    Tracks tracks, {
    int? expectedMediaRevision,
  }) async {
    final mediaRevision = expectedMediaRevision ?? _mediaOpenRevision;
    if (_preferredSubtitleSelected ||
        _mediaOpenInProgress ||
        mediaRevision != _mediaOpenRevision ||
        !_canApplyTrackSelection) {
      return;
    }
    if (!_seriesPreferences.subtitleEnabled) {
      if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
      await _player.setSubtitleTrack(SubtitleTrack.no());
      if (mediaRevision != _mediaOpenRevision ||
          _mediaOpenInProgress ||
          !_canApplyTrackSelection) {
        return;
      }
      _preferredSubtitleSelected = true;
      return;
    }
    final language = _seriesPreferences.subtitleLanguage.toLowerCase();
    final trackPreference =
        _seriesPreferences.captionScope == CaptionPreferenceScope.series &&
            _seriesPreferences.subtitlePreferenceSet
        ? _seriesPreferences.subtitleTrackPreference
        : CaptionTrackPreference.automatic;
    final preferred = preferredPlayerCaptionTrack(
      tracks.subtitle,
      language: language,
      preference: trackPreference,
    );
    if (preferred == null) {
      // A container default in another language is not the viewer's saved
      // caption choice. Disable it for this episode, but deliberately leave
      // selection retryable so a matching track published later can recover.
      if (_player.state.track.subtitle.id == 'no' || !_canApplyTrackSelection) {
        return;
      }
      if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    if (!_canApplyTrackSelection) return;
    if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
    if (_player.state.track.subtitle.id != preferred.id) {
      await _player.setSubtitleTrack(preferred);
      if (_canApplyTrackSelection && mediaRevision == _mediaOpenRevision) {
        _recordCaptionPreferenceDiagnostic(
          'restored',
          selected: captionTrackPreferenceForTitle(preferred.title),
        );
      }
    }
    if (mediaRevision != _mediaOpenRevision ||
        _mediaOpenInProgress ||
        !_canApplyTrackSelection) {
      return;
    }
    // Keep a same-language fallback retryable when the requested signs/SDH
    // track has not arrived yet. Never replace the saved role with a fallback.
    _preferredSubtitleSelected =
        trackPreference == CaptionTrackPreference.automatic ||
        captionTrackPreferenceForTitle(preferred.title) == trackPreference;
  }

  Future<void> _selectPreferredTracks(
    Tracks tracks, {
    int? expectedMediaRevision,
  }) async {
    final mediaRevision = expectedMediaRevision ?? _mediaOpenRevision;
    if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
    await _applyPreferredAudio(tracks, expectedMediaRevision: mediaRevision);
    if (mediaRevision != _mediaOpenRevision || _mediaOpenInProgress) return;
    await _applyPreferredSubtitle(tracks, expectedMediaRevision: mediaRevision);
  }

  void _applyAutomaticSubtitleDefaultForRelease(
    ReleaseCandidate release, {
    required String preferredLanguage,
  }) {
    if (_seriesPreferences.subtitlePreferenceSet) return;
    _seriesPreferences = _seriesPreferences.copyWith(
      subtitleLanguage: preferredLanguage,
      subtitleEnabled: subtitlesEnabledForAudioPreference(
        release,
        _effectiveAudioPreference,
      ),
    );
  }

  void _applyCaptionDefaultForRelease(ReleaseCandidate release) {
    if (_catalogAnilistMediaId == null ||
        _seriesPreferences.captionScope == CaptionPreferenceScope.global) {
      _seriesPreferences = _seriesPreferences.copyWith(
        subtitlePreferenceSet: false,
      );
    } else if (_seriesPreferences.captionSettings case final saved?) {
      _seriesPreferences = _seriesPreferences.copyWith(
        subtitlePreferenceSet: saved.mode != 'automatic',
        subtitleLanguage: saved.language,
        subtitleEnabled: saved.mode != 'disabled',
      );
    }
    if (_seriesPreferences.subtitlePreferenceSet) return;
    final preferences = effectiveCaptionSettings(
      ref.read(settingsPreferencesProvider),
      _seriesPreferences,
    );
    switch (preferences.preferredCaptionMode) {
      case PreferredCaptionMode.automatic:
        _applyAutomaticSubtitleDefaultForRelease(
          release,
          preferredLanguage: preferences.preferredCaptionLanguage,
        );
      case PreferredCaptionMode.enabled:
        _seriesPreferences = _seriesPreferences.copyWith(
          subtitleLanguage: preferences.preferredCaptionLanguage,
          subtitleEnabled: true,
        );
      case PreferredCaptionMode.disabled:
        _seriesPreferences = _seriesPreferences.copyWith(
          subtitleEnabled: false,
        );
    }
  }

  void _onPosition(Duration position) {
    if (position > Duration.zero) _lastDiagnosticPosition = position;
    final duration = _player.state.duration;
    if (duration <= Duration.zero || position != duration) {
      _lastPlayablePosition = position;
    }
    _positionEventGeneration++;
    final pendingResume = _pendingInheritedResume;
    if (pendingResume != null &&
        playerResumeTargetReached(target: pendingResume, actual: position)) {
      _pendingInheritedResume = null;
    }
    final effectivePosition = effectivePlayerResumePosition(
      position: position,
      pendingResume: _pendingInheritedResume,
    );
    // A scene-preview seek is provisional until the thumb is released. Do not
    // checkpoint it, update trackers, or fan it out to Watch Party guests.
    if (_progressScrubActive) return;
    _maybeSyncWatching();
    _reportLibraryPlayback(position: effectivePosition);
    _publishWatchPartyPlayback(position: position);
    if (_skipSegmentFeaturesEnabled) _checkSkips(position);
    if (_playbackPersistenceReady) {
      unawaited(_persistPlayback(effectivePosition));
      unawaited(_updateMediaSession());
    }
    if (_skipSegmentFeaturesEnabled) _scheduleSkipSegmentLoad(duration);
    final completionThreshold = ref
        .read(settingsPreferencesProvider)
        .trackerUpdateThreshold;
    final libraryPlayback = widget.libraryPlayback;
    if (_playbackCanUpdateTracking() &&
        !_libraryCompletionThresholdHandled &&
        libraryPlayback != null &&
        trackerUpdateThresholdReached(
          position: effectivePosition,
          duration: duration,
          threshold: completionThreshold,
        )) {
      _libraryCompletionThresholdHandled = true;
      libraryPlayback.markCompleted(
        position: effectivePosition,
        duration: duration,
        playing: _player.state.playing,
      );
    }
    if (duration.inSeconds > 0) {
      _maybePrewarmNextEpisode(position: position, duration: duration);
    }
    if (_mediaOpenInProgress ||
        _mediaOpenVerifications > 0 ||
        !_playerHasStartedPlayback ||
        !_videoFrameSeen) {
      return;
    }
    if (_progressHandled) return;
    final retryAfter = _progressRetryAfter;
    if (retryAfter != null && DateTime.now().isBefore(retryAfter)) return;
    if (!_playbackCanUpdateTracking()) {
      return;
    }
    if (widget.episode == null ||
        (widget.anilistMediaId == null && widget.malMediaId == null)) {
      _recordMissingTrackingTarget();
      return;
    }
    _progressHandled = true;
    unawaited(_syncProgress());
  }

  void _recordMissingTrackingTarget() {
    if (_trackingTargetMissingReported || !_animeFeaturesEnabled) return;
    _trackingTargetMissingReported = true;
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'tracking-playback',
        severity: 'warning',
        message: 'Automatic episode progress has no catalog target',
        details: {
          'episode_known': widget.episode != null,
          'tracker_media_known':
              widget.anilistMediaId != null || widget.malMediaId != null,
        },
      ),
    );
  }

  void _reportLibraryPlayback({Duration? position, bool force = false}) {
    final effectivePosition = effectivePlayerResumePosition(
      position: position ?? _player.state.position,
      pendingResume: _pendingInheritedResume,
    );
    final effectiveDuration = effectivePlayerProgressDuration(
      duration: _player.state.duration,
      effectivePosition: effectivePosition,
      pendingResume: _pendingInheritedResume,
    );
    widget.libraryPlayback?.report(
      position: effectivePosition,
      duration: effectiveDuration,
      playing: _player.state.playing,
      force: force,
    );
  }

  void _publishWatchPartyPlayback({Duration? position}) {
    if (_engineHandoffInProgress || _playerReleasedForHandoff) return;
    final duration = _player.state.duration;
    _watchPartyPlayback.publish(
      _watchPartyHandle,
      position: position ?? _player.state.position,
      duration: duration,
      playing: _player.state.playing,
      // Watch Party members verify the media open while paused. Duration and
      // position can still reflect the previous source during a handoff.
      ready: watchPartyPlaybackIsReady(
        persistenceReady: _playbackPersistenceReady,
        streamOpened:
            _watchPartyStreamOpened &&
            _mediaOpenVerifications == 0 &&
            !_mediaOpenInProgress,
      ),
    );
  }

  void _checkSkips(Duration position) {
    if (_skipInProgress) return;
    final active = activeSkipSegmentAt(
      segments: _skips,
      position: position,
      consumed: _consumedSkipSegments,
    );
    if (!playerCanUseSkipMarkers(guestControlsLocked: _guestControlsLocked)) {
      if (active != null) {
        final key = 'guest:${active.kind.name}:${active.start.inMilliseconds}';
        if (_diagnosticActivatedSkipKeys.add(key)) {
          _recordSkipSegmentActionDiagnostic(
            status: 'suppressed_for_guest',
            segment: active,
            automatic: false,
            position: position,
          );
        }
      }
      if (_canSkipNow || _activeSkip != null) {
        final skipHadFocus = _skipControlFocus.hasFocus;
        setState(() {
          _canSkipNow = false;
          _activeSkip = null;
        });
        _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
      }
      return;
    }
    if (active != null) {
      final settings = ref.read(settingsPreferencesProvider);
      final autoSkip = shouldAutomaticallySkipSegment(
        active,
        autoSkipIntros: settings.autoSkipIntros,
        autoSkipOutros: settings.autoSkipOutros,
      );
      final key = skipSegmentKey(active);
      if (_diagnosticActivatedSkipKeys.add('host:$key')) {
        _recordSkipSegmentActionDiagnostic(
          status: 'marker_activated',
          segment: active,
          automatic: autoSkip,
          position: position,
        );
      }
      if (autoSkip &&
          !_skipInProgress &&
          !_suppressedAutomaticSkipSegments.contains(key)) {
        if (mounted) {
          final skipHadFocus = _skipControlFocus.hasFocus;
          setState(() {
            _activeSkip = null;
            _canSkipNow = false;
          });
          _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
        }
        unawaited(_autoSkipSegment(active));
        return;
      }
    }
    final canSkip = active != null;
    if (_canSkipNow != canSkip) {
      final skipHadFocus = !canSkip && _skipControlFocus.hasFocus;
      setState(() {
        _canSkipNow = canSkip;
        _activeSkip = active;
      });
      if (canSkip) {
        _focusSkipOnce(active);
      } else {
        _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
      }
    } else if (!identical(_activeSkip, active)) {
      final skipHadFocus = active == null && _skipControlFocus.hasFocus;
      setState(() => _activeSkip = active);
      if (active != null) {
        _focusSkipOnce(active);
      } else {
        _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
      }
    }
  }

  void _recoverFocusAfterSkipDismissed({required bool skipHadFocus}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _engineHandoffInProgress) return;
      switch (playerSkipDismissFocusTarget(
        skipHadFocus: skipHadFocus,
        skipStillAvailable: _skipFocusAvailable,
        controlsVisible: _controlsVisible,
        guestControlsLocked: _guestControlsLocked,
      )) {
        case PlayerSkipDismissFocusTarget.none:
          return;
        case PlayerSkipDismissFocusTarget.playerRoot:
          _playerRootFocus.requestFocus();
        case PlayerSkipDismissFocusTarget.playControl:
          _playControlFocus.requestFocus();
        case PlayerSkipDismissFocusTarget.watchPartyControl:
          _watchTogetherFocus.requestFocus();
      }
    });
  }

  Future<void> _autoSkipSegment(SkipSegment segment) async {
    final segmentKey = skipSegmentKey(segment);
    if (_skipInProgress ||
        _engineHandoffInProgress ||
        _blockGuestLocalControl(notify: false)) {
      return;
    }
    final expectedStream = _currentStream;
    final expectedSource = _source;
    _skipInProgress = true;
    final target = safeSkipSegmentTarget(
      requested: segment.end,
      duration: _player.state.duration,
    );
    _recordSkipSegmentActionDiagnostic(
      status: 'automatic_action_started',
      segment: segment,
      automatic: true,
      position: _player.state.position,
      target: target,
    );
    VerifiedSkipSeekResult? seekResult;
    try {
      final duration = _player.state.duration;
      final wasPlaying = _player.state.playing;
      seekResult = await _seekForSkip(target);
      if (!seekResult.verified) throw StateError('skip seek failed');
      _consumedSkipSegments.add(segmentKey);
      _recordSkipSegmentActionDiagnostic(
        status: 'seek_succeeded',
        segment: segment,
        automatic: true,
        position: _player.state.position,
        target: target,
        seekSucceeded: true,
        postSeekPosition: seekResult.position,
        seekAttempts: seekResult.attempts,
        seekVerified: true,
      );
      if (mounted && !_engineHandoffInProgress) {
        _showTrackMessage(
          segment.kind == SkipSegmentKind.opening
              ? _tr("Intro skipped")
              : _tr("Outro skipped"),
        );
      }
      if (!wasPlaying &&
          segment.kind == SkipSegmentKind.ending &&
          skipSegmentReachesPlaybackEnd(
            requestedEnd: segment.end,
            duration: duration,
          )) {
        _handlePlaybackCompleted();
      }
    } catch (_) {
      final sourceStillActive =
          identical(_currentStream, expectedStream) &&
          _source == expectedSource;
      if (sourceStillActive) {
        // The verified seek already makes a few bounded attempts. If all of
        // them fail, keep the marker visible for a manual retry instead of
        // immediately re-entering auto-skip on every position update.
        _suppressedAutomaticSkipSegments.add(segmentKey);
        _recordSkipSegmentActionDiagnostic(
          status: 'seek_failed',
          segment: segment,
          automatic: true,
          position: _player.state.position,
          target: target,
          seekSucceeded: false,
          postSeekPosition: seekResult?.position ?? _player.state.position,
          seekAttempts: seekResult?.attempts ?? 0,
          seekVerified: false,
        );
        _consumedSkipSegments.remove(segmentKey);
        if (mounted && !_engineHandoffInProgress) {
          _showTrackMessage(_tr("Could not skip this segment"));
        }
      }
    } finally {
      _skipInProgress = false;
      if (mounted && !_engineHandoffInProgress) {
        _checkSkips(_player.state.position);
      }
    }
  }

  void _focusSkipOnce(SkipSegment segment) {
    final key = skipSegmentKey(segment);
    if (!shouldAutoFocusSkipAction(
      controlsVisible: _controlsVisible,
      transportFocused: _transportFocusScope.hasFocus,
      playerRouteIsCurrent: ModalRoute.of(context)?.isCurrent ?? true,
      handoffInProgress: _engineHandoffInProgress,
    )) {
      return;
    }
    if (!_skipAutoFocusGate.claim(key)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _activeSkip == segment &&
          shouldAutoFocusSkipAction(
            controlsVisible: _controlsVisible,
            transportFocused: _transportFocusScope.hasFocus,
            playerRouteIsCurrent: ModalRoute.of(context)?.isCurrent ?? true,
            handoffInProgress: _engineHandoffInProgress,
          )) {
        _skipControlFocus.requestFocus();
      }
    });
  }

  void _scheduleSkipSegmentLoad(
    Duration duration, {
    Duration delay = const Duration(milliseconds: 1200),
  }) {
    if (!_skipSegmentFeaturesEnabled) return;
    if (_skipLoadInFlight ||
        _engineHandoffInProgress ||
        duration <= Duration.zero) {
      return;
    }
    if (_skipLoadComplete) {
      if (_skipLoadExhaustedTransientFailure) return;
      final completedDuration = _skipDurationCandidate;
      if (_skips.isNotEmpty ||
          completedDuration == null ||
          skipSegmentLookupDurationsEquivalent(completedDuration, duration)) {
        return;
      }
      // A Web/HLS demuxer can publish a short provisional duration, then its
      // complete VOD duration later. Reopen an empty/partial lookup when that
      // happens even if the provisional request returned a clean no-match. Do
      // not use the wider marker-acceptance tolerance for this decision.
      _skipLoadComplete = false;
      _skipLoadAttempts = 0;
      _skipDurationRestarts = 0;
    }
    final previous = _skipDurationCandidate;
    _skipDurationCandidate = duration;
    if (previous != null &&
        (previous - duration).abs() <= const Duration(seconds: 1) &&
        _skipLoadTimer?.isActive == true) {
      return;
    }
    _skipLoadTimer?.cancel();
    final generation = _skipLoadGeneration;
    final guardedDelay = _skipLoadRetryGate.guard(delay);
    _skipLoadTimer = Timer(guardedDelay, () {
      if (generation != _skipLoadGeneration) return;
      unawaited(_loadSkipSegments(duration, generation: generation));
    });
  }

  Future<int?> _resolveSkipMalMediaId() async {
    if (!_skipSegmentFeaturesEnabled) return null;
    final known = _catalogMalMediaId ?? widget.launch.episode.malMediaId;
    if (known != null && known > 0) return known;
    final anilistId =
        _catalogAnilistMediaId ?? widget.launch.episode.anilistMediaId;
    if (anilistId <= 0) return null;
    try {
      return (await ref.read(catalogClientProvider).details(anilistId)).idMal;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadSkipSegments(
    Duration duration, {
    required int generation,
  }) async {
    if (_skipLoadComplete ||
        _skipLoadInFlight ||
        generation != _skipLoadGeneration ||
        _engineHandoffInProgress ||
        !mounted) {
      return;
    }
    _skipLoadInFlight = true;
    _skipLoadAttempts++;
    var externalFailed = false;
    var externalStatus = 'not_requested';
    var externalProbeCount = 0;
    var externalDurationFallbackUsed = false;
    var externalRuntimeProbesExhausted = false;
    var externalTransientFailure = false;
    var externalTerminalFailure = false;
    var externalStatusClass = 'not_requested';
    var externalLookupSource = AniSkipLookupSource.network.diagnosticCode;
    String? externalFailureReason;
    var externalTransientFailureCount = 0;
    try {
      final episode = _catalogEpisodeNumber ?? widget.launch.episode.episode;
      final malMediaId = await _resolveSkipMalMediaId();
      final Future<List<SkipSegment>> externalFuture;
      if (malMediaId == null || episode <= 0) {
        externalStatus = 'catalog_mapping_unavailable';
        externalStatusClass = 'mapping_unavailable';
        externalFailureReason = 'catalog_mapping_unavailable';
        externalFuture = Future<List<SkipSegment>>.value(const <SkipSegment>[]);
      } else {
        externalStatus = 'requested';
        externalFuture = _aniSkipClient
            .lookup(
              malMediaId: malMediaId,
              episode: episode,
              episodeDuration: duration,
              allowRuntimeFallback: _currentStream.isWebStream,
            )
            .then((result) {
              externalStatusClass = result.status.diagnosticCode;
              externalLookupSource = result.source.diagnosticCode;
              externalFailureReason = result.failureReason?.diagnosticCode;
              externalTransientFailureCount = result.transientFailureCount;
              externalTransientFailure =
                  result.segments.isEmpty && result.hasTransientFailure;
              externalTerminalFailure =
                  result.segments.isEmpty &&
                  result.status == AniSkipLookupStatus.permanentFailure;
              externalFailed = externalTransientFailure;
              externalProbeCount = result.probeCount;
              externalDurationFallbackUsed = result.usedDurationFallback;
              externalRuntimeProbesExhausted =
                  _currentStream.isWebStream &&
                  result.segments.isEmpty &&
                  result.runtimeFallbackSearchComplete;
              externalStatus = result.segments.isEmpty
                  ? switch (result.status) {
                      AniSkipLookupStatus.transientFailure ||
                      AniSkipLookupStatus.partialTransientFailure =>
                        'request_failed',
                      AniSkipLookupStatus.permanentFailure =>
                        'request_rejected',
                      _ when externalRuntimeProbesExhausted =>
                        'no_match_after_nearby_runtimes',
                      _ => 'no_match',
                    }
                  : result.source == AniSkipLookupSource.staleCache
                  ? 'found_stale_cache'
                  : result.source == AniSkipLookupSource.freshCache
                  ? 'found_cache'
                  : result.usedDurationFallback
                  ? 'found_nearby_runtime'
                  : 'found';
              return result.segments;
            })
            .catchError((_) {
              externalFailed = true;
              externalTransientFailure = true;
              externalStatusClass = 'unexpected_failure';
              externalFailureReason = 'unexpected_error';
              externalTransientFailureCount++;
              externalStatus = 'request_failed';
              return const <SkipSegment>[];
            });
      }
      if (malMediaId == null && _skipSegmentFeaturesEnabled) {
        externalFailed = true;
      }
      final embedded = await _embeddedChapterSkipsWithRetry(duration);
      if (generation != _skipLoadGeneration) return;
      if (mounted && !_engineHandoffInProgress && embedded.isNotEmpty) {
        setState(() => _skips = embedded);
        _publishWatchPartyTimelineAnchors();
        _checkSkips(_player.state.position);
      }
      final external = await externalFuture;
      if (!mounted ||
          generation != _skipLoadGeneration ||
          _engineHandoffInProgress) {
        return;
      }
      final currentDuration = _player.state.duration;
      // HLS/Web manifests often refine their duration for several seconds
      // after MPV opens them. AniSkip already tolerates small container and
      // credit differences, so do not discard valid markers merely because a
      // Web playlist settled a few seconds away from the first duration event.
      if (!skipSegmentDurationsCompatible(duration, currentDuration)) {
        _skipDurationCandidate = currentDuration;
        _recordSkipSegmentDiagnostic(
          status: 'duration_changed',
          externalStatus: externalStatus,
          embeddedCount: embedded.length,
          externalCount: external.length,
          requestedDuration: duration,
          currentDuration: currentDuration,
          communityProbeCount: externalProbeCount,
          durationFallbackUsed: externalDurationFallbackUsed,
          communityStatusClass: externalStatusClass,
          communityLookupSource: externalLookupSource,
          communityFailureReason: externalFailureReason,
          communityTransientFailureCount: externalTransientFailureCount,
        );
        if (_skipDurationRestarts++ < 8) {
          _skipLoadAttempts = (_skipLoadAttempts - 1).clamp(0, 4);
        }
        return;
      }
      setState(() => _skips = mergeSkipSegments(embedded, external));
      _publishWatchPartyTimelineAnchors();
      _checkSkips(_player.state.position);
      _skipLoadComplete = skipSegmentLookupIsComplete(
        isWebStream: _currentStream.isWebStream,
        externalFailed: externalFailed,
        hasMarkers: _skips.isNotEmpty,
        attempts: _skipLoadAttempts,
        transientExternalFailure: externalTransientFailure,
        terminalExternalFailure: externalTerminalFailure,
        runtimeProbesExhausted: externalRuntimeProbesExhausted,
      );
      _recordSkipSegmentDiagnostic(
        status: _skips.isEmpty ? 'no_markers' : 'markers_ready',
        externalStatus: externalStatus,
        embeddedCount: embedded.length,
        externalCount: external.length,
        requestedDuration: duration,
        currentDuration: currentDuration,
        communityProbeCount: externalProbeCount,
        durationFallbackUsed: externalDurationFallbackUsed,
        communityStatusClass: externalStatusClass,
        communityLookupSource: externalLookupSource,
        communityFailureReason: externalFailureReason,
        communityTransientFailureCount: externalTransientFailureCount,
      );
    } catch (_) {
      if (generation != _skipLoadGeneration) return;
      // Chapter and community skip data are optional playback enhancements.
      externalFailed = true;
      externalTransientFailure = true;
      externalStatus = 'request_failed';
      if (externalStatusClass == 'not_requested') {
        externalStatusClass = 'unexpected_failure';
      }
      externalFailureReason ??= 'unexpected_error';
      _skipLoadComplete = skipSegmentLookupIsComplete(
        isWebStream: _currentStream.isWebStream,
        externalFailed: true,
        hasMarkers: _skips.isNotEmpty,
        attempts: _skipLoadAttempts,
        transientExternalFailure: true,
      );
      _recordSkipSegmentDiagnostic(
        status: 'load_failed',
        externalStatus: externalStatus,
        embeddedCount: 0,
        externalCount: 0,
        requestedDuration: duration,
        currentDuration: _player.state.duration,
        communityStatusClass: externalStatusClass,
        communityLookupSource: externalLookupSource,
        communityFailureReason: externalFailureReason,
        communityTransientFailureCount: externalTransientFailureCount,
      );
    } finally {
      if (generation == _skipLoadGeneration) {
        _skipLoadInFlight = false;
        if (externalTransientFailure &&
            _skipLoadAttempts >= skipSegmentTotalTransientLookupAttemptLimit) {
          _skipLoadComplete = true;
          _skipLoadExhaustedTransientFailure = true;
        } else if (!externalTransientFailure) {
          _skipLoadExhaustedTransientFailure = false;
        }
        if (mounted &&
            externalTransientFailure &&
            _skips.isEmpty &&
            !_skipTimingUnavailableNoticeShown) {
          _skipTimingUnavailableNoticeShown = true;
          _showTrackMessage(
            _tr("Intro/outro timing is temporarily unavailable"),
          );
        }
        final retryDelay = skipSegmentLookupRetryDelay(
          lookupComplete: _skipLoadComplete,
          transientExternalFailure: externalTransientFailure,
          attempts: _skipLoadAttempts,
        );
        if (mounted && retryDelay != null) {
          _skipLoadRetryGate.defer(retryDelay);
          _scheduleSkipSegmentLoad(_player.state.duration, delay: retryDelay);
        } else if (!externalTransientFailure) {
          _skipLoadRetryGate.reset();
        }
      }
    }
  }

  void _resetSkipSegmentsForSourceChange() {
    final skipHadFocus = _skipControlFocus.hasFocus;
    _skipLoadGeneration++;
    _skipLoadTimer?.cancel();
    _skipLoadRetryGate.reset();
    _skipLoadInFlight = false;
    _skipLoadComplete = false;
    _skipLoadAttempts = 0;
    _skipDurationRestarts = 0;
    _skipDurationCandidate = null;
    _skipLoadExhaustedTransientFailure = false;
    _skipTimingUnavailableNoticeShown = false;
    _consumedSkipSegments.clear();
    _suppressedAutomaticSkipSegments.clear();
    _diagnosticActivatedSkipKeys.clear();
    _skipAutoFocusGate.reset();
    setState(() {
      _skips = const [];
      _activeSkip = null;
      _canSkipNow = false;
    });
    _watchPartyPlayback.updateTimelineAnchors(const []);
    _publishWatchPartyPlayback();
    _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
    _scheduleSkipSegmentLoad(_player.state.duration);
  }

  void _recordSkipSegmentDiagnostic({
    required String status,
    required String externalStatus,
    required int embeddedCount,
    required int externalCount,
    required Duration requestedDuration,
    required Duration currentDuration,
    int communityProbeCount = 0,
    bool durationFallbackUsed = false,
    String? communityStatusClass,
    String? communityLookupSource,
    String? communityFailureReason,
    int communityTransientFailureCount = 0,
  }) {
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-skip-segments',
        message: 'Skip segment lookup',
        details: <String, Object?>{
          'status': status,
          'source_kind': _diagnosticSourceKind.name,
          'catalog_mapping_available':
              externalStatus != 'catalog_mapping_unavailable',
          'attempt': _skipLoadAttempts,
          'embedded_marker_count': embeddedCount,
          'community_marker_count': externalCount,
          'community_status': externalStatus,
          'community_status_class': ?communityStatusClass,
          'community_lookup_source': ?communityLookupSource,
          'community_failure_reason': ?communityFailureReason,
          'community_transient_failure_count': communityTransientFailureCount,
          'community_probe_count': communityProbeCount,
          'duration_fallback_used': durationFallbackUsed,
          'requested_duration_ms': requestedDuration.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'current_duration_ms': currentDuration.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
        },
      ),
    );
  }

  void _recordSkipSegmentActionDiagnostic({
    required String status,
    required SkipSegment segment,
    required bool automatic,
    required Duration position,
    Duration? target,
    bool? seekSucceeded,
    Duration? postSeekPosition,
    int? seekAttempts,
    bool? seekVerified,
  }) {
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-skip-segments',
        message: 'Skip segment action',
        details: <String, Object?>{
          'status': status,
          'source_kind': _diagnosticSourceKind.name,
          'segment_kind': segment.kind.name,
          'marker_source': segment.source.name,
          'automatic': automatic,
          'seek_succeeded': ?seekSucceeded,
          'seek_verified': ?seekVerified,
          'seek_attempts': ?seekAttempts,
          'watch_party_active': _watchPartyActive,
          'guest_controls_locked': _guestControlsLocked,
          'controls_visible': _controlsVisible,
          'marker_count': _skips.length.clamp(0, 32),
          'matching_marker_count': _skips
              .where((candidate) => candidate.kind == segment.kind)
              .length
              .clamp(0, 16),
          'position_ms': position.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'marker_start_ms': segment.start.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'marker_end_ms': segment.end.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'target_ms': ?target?.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'post_seek_position_ms': ?postSeekPosition?.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
          'duration_ms': _player.state.duration.inMilliseconds.clamp(
            0,
            const Duration(hours: 24).inMilliseconds,
          ),
        },
      ),
    );
  }

  void _publishWatchPartyTimelineAnchors() {
    SkipSegment? firstOf(SkipSegmentKind kind) => _skips
        .where((segment) => segment.kind == kind)
        .fold<SkipSegment?>(
          null,
          (current, candidate) =>
              current == null || candidate.start < current.start
              ? candidate
              : current,
        );

    final anchors = <WatchPartyTimelineAnchor>[];
    void add(
      SkipSegmentKind segmentKind,
      WatchPartyTimelineAnchorKind startKind,
      WatchPartyTimelineAnchorKind endKind,
    ) {
      final segment = firstOf(segmentKind);
      if (segment == null) return;
      anchors
        ..add(
          WatchPartyTimelineAnchor(kind: startKind, position: segment.start),
        )
        ..add(WatchPartyTimelineAnchor(kind: endKind, position: segment.end));
    }

    add(
      SkipSegmentKind.recap,
      WatchPartyTimelineAnchorKind.recapStart,
      WatchPartyTimelineAnchorKind.recapEnd,
    );
    add(
      SkipSegmentKind.opening,
      WatchPartyTimelineAnchorKind.openingStart,
      WatchPartyTimelineAnchorKind.openingEnd,
    );
    add(
      SkipSegmentKind.ending,
      WatchPartyTimelineAnchorKind.endingStart,
      WatchPartyTimelineAnchorKind.endingEnd,
    );
    _watchPartyPlayback.updateTimelineAnchors(anchors);
    _publishWatchPartyPlayback();
  }

  Future<List<SkipSegment>> _embeddedChapterSkipsWithRetry(
    Duration duration,
  ) async {
    for (var attempt = 0; attempt < 6; attempt++) {
      if (_engineHandoffInProgress) return const [];
      final segments = await _embeddedChapterSkips(duration);
      if (segments.isNotEmpty) return segments;
      if (attempt < 5) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    return const [];
  }

  Future<List<SkipSegment>> _embeddedChapterSkips(Duration duration) async {
    final platform = _player.platform;
    if (platform is! NativePlayer && platform is! Media3PlatformPlayer) {
      return const [];
    }
    Future<String> readChapterProperty(String property) async {
      if (platform is Media3PlatformPlayer) {
        return await platform.readProperty(property) ?? '';
      }
      return (platform as NativePlayer).getProperty(property);
    }

    try {
      final count = int.tryParse(
        await readChapterProperty('chapter-list/count'),
      );
      if (count == null || count <= 0 || count > 100) return const [];
      final chapters = <MediaChapter>[];
      for (var index = 0; index < count; index++) {
        final title = await readChapterProperty('chapter-list/$index/title');
        final seconds = double.tryParse(
          await readChapterProperty('chapter-list/$index/time'),
        );
        if (seconds == null || seconds < 0) continue;
        chapters.add(
          MediaChapter(
            title: title,
            start: Duration(milliseconds: (seconds * 1000).round()),
          ),
        );
      }
      return skipSegmentsFromChapters(chapters, duration);
    } catch (_) {
      return const [];
    }
  }

  Future<bool> _openPreparedNextEpisode(
    StateController<Set<int>> unavailableNoticeController,
  ) async {
    final mediaId = _catalogAnilistMediaId;
    final currentEpisode = _catalogEpisodeNumber;
    if (mediaId == null || currentEpisode == null) return false;
    final preparation = ref.read(nextEpisodePreparationControllerProvider);
    final prepared = await preparation.take(
      mediaId,
      currentEpisode,
      currentRequest: _nextEpisodePreparationRequest(),
    );
    if (prepared == null) return false;
    if (!prepared.hasCompatibleEpisodeIdentity) {
      // Keep the current engine alive and return to ordinary next-episode
      // resolution. This is the last in-memory boundary before handoff, so a
      // stale or malformed prepared candidate cannot make the router reject
      // playback only after the current player has already been released.
      await prepared.close();
      return false;
    }
    final privateRequest = prepared.privateLibraryRequest;
    if (privateRequest != null && widget.onLibraryEpisodeHandoff == null) {
      await prepared.close();
      return false;
    }
    if (!mounted || _engineHandoffInProgress) {
      await prepared.close();
      return true;
    }
    final requestedEpisode = currentEpisode + 1;
    if (prepared.fillerDecision.dataUnavailable &&
        consumeFillerUnavailableNotice(unavailableNoticeController, mediaId)) {
      showFillerDataUnavailableNotice(context, episode: requestedEpisode);
    }
    unawaited(showFillerSkipNotification(context, prepared.fillerDecision));
    if (!mounted || _engineHandoffInProgress) {
      await prepared.close();
      return true;
    }
    final handoffPosition = _effectiveHandoffPosition();
    if (!await _prepareForEngineHandoff(handoffPosition)) {
      await prepared.close();
      return true;
    }
    if (!mounted) {
      await prepared.close();
      return true;
    }
    _preserveNextEpisodePreparation = true;
    if (privateRequest != null) {
      try {
        final adopted = await widget.onLibraryEpisodeHandoff!(privateRequest);
        if (adopted) return true;
      } catch (_) {
        // The current engine is already released. Cleanup and close the route
        // rather than allowing a private request to fall into public routing.
      }
      _preserveNextEpisodePreparation = false;
      await prepared.close();
      if (mounted) await _popPlayerRouteAfterHandoff(Navigator.of(context));
      return true;
    }
    try {
      final navigation = GoRouter.of(context).pushReplacement<void>(
        preparedNextEpisodePlayerLocation(
          prepared,
          titleLanguage: ref.read(titleLanguagePreferenceProvider),
        ),
        extra: prepared.launch,
      );
      unawaited(
        navigation.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) async {
            _preserveNextEpisodePreparation = false;
            await prepared.close();
            if (mounted) {
              await _popPlayerRouteAfterHandoff(Navigator.of(context));
            }
          },
        ),
      );
    } catch (_) {
      _preserveNextEpisodePreparation = false;
      await prepared.close();
      if (mounted) await _popPlayerRouteAfterHandoff(Navigator.of(context));
    }
    return true;
  }

  Map<String, String> _episodeResolveQuery(AnimeSummary details, int episode) {
    final mediaId = _catalogAnilistMediaId ?? details.id;
    final malMediaId = _catalogMalMediaId ?? details.idMal;
    final preferredProvider = _animeFeaturesEnabled
        ? _currentRelease.provider?.trim()
        : null;
    final preferredSourceId = _animeFeaturesEnabled
        ? _currentRelease.sourceId.trim()
        : '';
    final preferredAuthor = _animeFeaturesEnabled
        ? releaseGroupKey(_currentRelease.releaseName)
        : null;
    final preferredWebProviderId = _animeFeaturesEnabled
        ? _currentStream.providerId?.trim()
        : null;
    final preferredQualityHeight = _animeFeaturesEnabled
        ? releaseQualityHeight(_currentRelease)
        : 0;
    return {
      'anilistId': mediaId.toString(),
      'title': details.title,
      'synonyms': details.synonyms.join('|'),
      'episode': episode.toString(),
      'autoplay': '1',
      'preferredAudio': _effectiveAudioPreference.name,
      if (preferredProvider != null && preferredProvider.isNotEmpty)
        'preferredProvider': preferredProvider,
      if (preferredSourceId.isNotEmpty) 'preferredSourceId': preferredSourceId,
      if (preferredAuthor != null && preferredAuthor.isNotEmpty)
        'preferredAuthor': preferredAuthor,
      if (preferredWebProviderId != null && preferredWebProviderId.isNotEmpty)
        'preferredWebProviderId': preferredWebProviderId,
      if (preferredQualityHeight > 0)
        'preferredQualityHeight': preferredQualityHeight.toString(),
      if (details.seasonYear != null) 'year': details.seasonYear.toString(),
      if (details.coverImageUrl != null) 'cover': details.coverImageUrl!,
      if (malMediaId != null) 'malId': malMediaId.toString(),
      if (details.titleEnglish != null) 'titleEnglish': details.titleEnglish!,
      if (details.titleRomaji != null) 'titleRomaji': details.titleRomaji!,
      if (details.titleNative != null) 'titleNative': details.titleNative!,
      if (details.status != null) 'status': details.status!,
      if (details.format != null) 'format': details.format!,
      if (details.episodes != null) 'episodeCount': details.episodes.toString(),
      if (details.isAdult) 'isAdult': '1',
    };
  }

  Future<bool> _replaceWithResolvedEpisode({
    required AnimeSummary details,
    required int episode,
    required Duration handoffPosition,
  }) async {
    final query = _episodeResolveQuery(details, episode);
    if (!await _prepareForEngineHandoff(handoffPosition)) return false;
    if (!mounted) return false;
    try {
      final navigation = GoRouter.of(context).pushReplacement<void>(
        Uri(path: '/resolve', queryParameters: query).toString(),
      );
      unawaited(
        navigation.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) async {
            if (mounted) {
              await _popPlayerRouteAfterHandoff(Navigator.of(context));
            }
          },
        ),
      );
    } catch (_) {
      // Playback is already released. Fall back to the normal player-route
      // pop instead of leaving a hidden, non-interactive screen behind.
      if (mounted) await _popPlayerRouteAfterHandoff(Navigator.of(context));
    }
    return true;
  }

  Future<void> _playPreviousEpisode() async {
    if (_blockGuestLocalControl()) return;
    final mediaId = _catalogAnilistMediaId;
    final currentEpisode = _catalogEpisodeNumber;
    if (!mounted ||
        mediaId == null ||
        currentEpisode == null ||
        currentEpisode <= 1) {
      return;
    }
    if (!_episodeHandoff.tryEnter()) return;
    setState(() {});
    try {
      final details = await ref.read(animeDetailsProvider(mediaId).future);
      if (!mounted) return;
      final previousEpisode = currentEpisode - 1;
      if (!isEpisodeAvailableForPlayback(details, previousEpisode)) return;
      await _replaceWithResolvedEpisode(
        details: details,
        episode: previousEpisode,
        // Moving backward is not completion. Preserve the current checkpoint
        // instead of marking this episode watched as Next Episode does.
        handoffPosition: _effectiveHandoffPosition(),
      );
    } catch (_) {
      // Keep the current player active when catalog metadata or navigation is
      // unavailable. A later manual Previous action may retry safely.
    } finally {
      if (!_engineHandoffInProgress) {
        _episodeHandoff.leave();
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _playNextEpisode() async {
    if (_blockGuestLocalControl()) return;
    final mediaId = _catalogAnilistMediaId;
    final currentEpisode = _catalogEpisodeNumber;
    if (!mounted || mediaId == null || currentEpisode == null) {
      return;
    }
    if (!_episodeHandoff.tryEnter()) return;
    setState(() {});
    try {
      final unavailableNoticeController = ref.read(
        fillerUnavailableNotifiedSeriesProvider.notifier,
      );
      if (await _openPreparedNextEpisode(unavailableNoticeController)) return;
      if (!mounted) return;
      final fillerRepository = ref.read(fillerEpisodeRepositoryProvider);
      final skipFillerEpisodes = _seriesPreferences.skipFillerEpisodes;
      final details = await ref.read(animeDetailsProvider(mediaId).future);
      if (!mounted) return;
      final requestedEpisode = currentEpisode + 1;
      if (!isEpisodeAvailableForPlayback(details, requestedEpisode)) {
        return; // No more episodes
      }
      final totalEpisodes = episodeNavigationCeiling(
        requestedEpisode: requestedEpisode,
        declaredTotalEpisodes: details.episodes,
        nextAiringEpisode: details.nextAiringEpisode,
      );
      final decision = await resolveFillerEpisodeNavigation(
        repository: fillerRepository,
        identity: FillerSeriesIdentity.fromAnime(details),
        requestedEpisode: requestedEpisode,
        totalEpisodes: totalEpisodes,
        skipEnabled: skipFillerEpisodes,
      );
      if (!mounted) return;
      final nextEp = decision.episode;
      if (nextEp != null && !isEpisodeAvailableForPlayback(details, nextEp)) {
        return;
      }
      if (decision.dataUnavailable &&
          consumeFillerUnavailableNotice(
            unavailableNoticeController,
            mediaId,
          )) {
        showFillerDataUnavailableNotice(context, episode: requestedEpisode);
      }
      unawaited(showFillerSkipNotification(context, decision));
      if (!mounted || nextEp == null) return;
      if (!mounted) return;
      await _replaceWithResolvedEpisode(
        details: details,
        episode: nextEp,
        handoffPosition: _effectiveHandoffPosition(),
      );
    } catch (_) {
      // Completion remains on the current player when the next episode cannot
      // be prepared. A later manual Next action may retry the handoff.
    } finally {
      if (!_engineHandoffInProgress) {
        _episodeHandoff.leave();
        if (mounted) setState(() {});
      }
    }
  }

  bool _playbackCanUpdateTracking({bool playbackEnded = false}) =>
      playbackCanStartTracking(
        playing: _player.state.playing,
        buffering: _player.state.buffering,
        decodedVideo: _videoFrameSeen,
        opening:
            _mediaOpenInProgress ||
            _mediaOpenVerifications > 0 ||
            _changingDecoder,
        closing: _engineHandoffInProgress || _playerReleasedForHandoff,
        provisionalSeek: _progressScrubActive,
        position: _player.state.position,
        duration: _player.state.duration,
        threshold: ref.read(settingsPreferencesProvider).trackerUpdateThreshold,
        playbackEnded: playbackEnded,
      );

  void _maybeSyncWatching({bool playbackEnded = false}) {
    if (!mounted ||
        !_animeFeaturesEnabled ||
        _watchingHandled ||
        _watchingSyncInFlight ||
        widget.episode == null ||
        (widget.anilistMediaId == null && widget.malMediaId == null)) {
      return;
    }
    final retryAfter = _watchingRetryAfter;
    if (retryAfter != null && DateTime.now().isBefore(retryAfter)) return;
    if (!_playbackCanUpdateTracking(playbackEnded: playbackEnded)) {
      return;
    }
    // Claim before the first await: position/playing/buffering may all notify
    // in one frame. Pause/resume and same-episode failover must not resend it.
    _watchingSyncInFlight = true;
    _watchingSyncFuture = _syncWatching();
    unawaited(_watchingSyncFuture);
  }

  Future<void> _syncWatching() async {
    try {
      final service = ref.read(trackingSyncServiceProvider);
      final delivered = await service.syncWatching(
        anilistMediaId: widget.anilistMediaId,
        malMediaId: widget.malMediaId,
      );
      // False means safely queued, not lost. The service owns network retries.
      _watchingHandled = true;
      unawaited(
        _database
            .recordDiagnosticEvent(
              category: 'tracking-playback',
              message: delivered
                  ? 'Automatic Watching status delivered'
                  : 'Automatic Watching status queued',
            )
            .catchError((_) {}),
      );
      if (mounted && delivered) ref.invalidate(trackingHomeProvider);
    } catch (error) {
      // A failed local queue write is retryable on later playback events.
      // Network failures are retained and retried by TrackingSyncService.
      _watchingRetryAfter = DateTime.now().add(const Duration(seconds: 30));
      unawaited(
        _database
            .recordDiagnosticEvent(
              category: 'tracking-playback',
              severity: 'warning',
              message: 'Automatic Watching status could not be queued',
              details: {'error_type': error.runtimeType.toString()},
            )
            .catchError((_) {}),
      );
    } finally {
      _watchingSyncInFlight = false;
    }
  }

  Future<void> _syncProgress() async {
    final episode = widget.episode;
    if (!_animeFeaturesEnabled || episode == null) return;
    final anilistMediaId = widget.anilistMediaId;
    final malMediaId = widget.malMediaId;
    final mediaRevision = _mediaOpenRevision;
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'tracking-playback',
        message: 'Automatic episode progress triggered',
        details: {
          'anilist_target': anilistMediaId != null,
          'mal_target': malMediaId != null,
          'threshold': ref
              .read(settingsPreferencesProvider)
              .trackerUpdateThreshold
              .name,
        },
      ),
    );
    TrackingSyncService? service;
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        if (!mounted && service == null) {
          throw StateError('player_closed_before_tracking_queue');
        }
        final TrackingSyncService trackingService =
            service ?? ref.read(trackingSyncServiceProvider);
        service = trackingService;
        // Both actions use the selected threshold. Preserve Watching-before-
        // progress ordering without making network work block the player HUD.
        final watching = _watchingSyncFuture;
        if (watching != null) await watching;
        final synced = await trackingService.syncEpisode(
          completedEpisodes: episode,
          anilistMediaId: anilistMediaId,
          malMediaId: malMediaId,
        );
        unawaited(
          _database.recordDiagnosticEvent(
            category: 'tracking-playback',
            message: synced
                ? 'Automatic episode progress delivered'
                : 'Automatic episode progress queued',
            details: {'attempt': attempt},
          ),
        );
        if (mounted) {
          ref.invalidate(
            linkedTrackingProgressProvider((
              anilistMediaId: anilistMediaId,
              malMediaId: malMediaId,
            )),
          );
          if (synced) {
            ref.invalidate(trackingHomeProvider);
          } else if (mediaRevision == _mediaOpenRevision) {
            unawaited(
              _showPendingProgressMessage(
                trackingService,
                episode: episode,
                anilistMediaId: anilistMediaId,
                malMediaId: malMediaId,
                mediaRevision: mediaRevision,
              ),
            );
          }
        }
        return;
      } catch (error) {
        if (attempt == 1) {
          await Future<void>.delayed(const Duration(seconds: 3));
          continue;
        }
        _progressRetryAfter = DateTime.now().add(const Duration(seconds: 30));
        if (mounted) _progressHandled = false;
        unawaited(
          _database.recordDiagnosticEvent(
            category: 'tracking-playback',
            severity: 'warning',
            message: 'Automatic episode progress could not be queued',
            details: {'error_type': error.runtimeType.toString()},
          ),
        );
      }
    }
  }

  Future<int?> _openCurrentMedia({
    required int diagnosticAttempt,
    required bool play,
    required StreamReady expectedStream,
    required String expectedSource,
    required Map<String, String> expectedHeaders,
  }) async {
    final revision = ++_mediaOpenRevision;
    _startupPlay.begin(revision, play: play && !_usesMedia3);
    _mediaOpenInProgress = true;
    _media3OpenError = null;
    _preferredAudioSelected = false;
    _preferredSubtitleSelected = false;
    await _tracksSubscription?.cancel();
    _tracksSubscription = null;
    if (!playerMediaOpenCanCommit(
          expectedRevision: revision,
          activeRevision: _mediaOpenRevision,
          expectedStream: expectedStream,
          activeStream: _currentStream,
        ) ||
        !_canApplyTrackSelection) {
      if (revision == _mediaOpenRevision) _mediaOpenInProgress = false;
      return null;
    }
    _performanceOpenAttempt = diagnosticAttempt;
    _playbackPerformance.beginAttempt(
      attempt: diagnosticAttempt,
      sourceKind: _diagnosticSourceKind.wireValue,
      requestedDecoder: _diagnosticDecoder.wireValue,
    );
    try {
      final externalAudioTracks = expectedStream.externalAudioTracks
          .where(
            (track) =>
                WebPlaybackProxy.instance.isOwnedPlaybackProxyUri(track.uri),
          )
          .take(8)
          .toList(growable: false);
      await _player.open(
        Media(
          expectedSource,
          httpHeaders: expectedHeaders,
          extras: {
            if (expectedStream.mediaContentType != null)
              'mimeType': expectedStream.mediaContentType,
            if (_usesMedia3)
              'subtitles': [
                for (final track
                    in widget.libraryPlayback?.request.externalSubtitleTracks ??
                        const <LibraryExternalSubtitleTrack>[])
                  {
                    'uri': track.uri.toString(),
                    'title': track.label,
                    'language': track.language,
                    'mimeType': track.contentType,
                  },
                if ((widget
                            .libraryPlayback
                            ?.request
                            .externalSubtitleTracks
                            .isEmpty ??
                        true) &&
                    expectedStream.externalSubtitle != null &&
                    expectedStream.externalSubtitle!.scheme != 'asset')
                  {
                    'uri': expectedStream.externalSubtitle.toString(),
                    'title': 'External subtitles',
                    'language': expectedStream.externalSubtitleLanguage,
                    if (expectedStream.subtitleContentType != null)
                      'mimeType': expectedStream.subtitleContentType,
                  },
              ],
            if (_usesMedia3 && externalAudioTracks.isNotEmpty)
              'audioTracks': [
                for (final track in externalAudioTracks)
                  {
                    'uri': track.uri.toString(),
                    'title': track.label,
                    'language': track.language,
                    'mimeType': track.contentType,
                  },
              ],
          },
        ),
        play: play,
      );
      _throwIfMedia3OpenFailed(revision);
      if (!_usesMedia3 && externalAudioTracks.isNotEmpty) {
        final platform = _player.platform;
        if (platform is NativePlayer) {
          final attachment = await attachOptionalExternalAudioTracks(
            tracks: externalAudioTracks,
            isCurrent: () =>
                playerMediaOpenCanCommit(
                  expectedRevision: revision,
                  activeRevision: _mediaOpenRevision,
                  expectedStream: expectedStream,
                  activeStream: _currentStream,
                ) &&
                _canApplyTrackSelection,
            attach: (track) async {
              await platform.command([
                'audio-add',
                track.uri.toString(),
                'auto',
                track.label ?? 'External audio',
                track.language ?? 'auto',
              ]);
            },
          );
          unawaited(
            _database.recordDiagnosticEvent(
              category: 'player-external-audio',
              message: 'External audio attachment',
              details: <String, Object?>{
                'engine': 'mpv',
                'requested_count': attachment.requestedCount,
                'attached_count': attachment.attachedCount,
                'failed_count': attachment.failedCount,
                'stale_count': attachment.staleCount,
                'preflight_rejected_count': expectedStream
                    .rejectedExternalAudioTrackCount
                    .clamp(0, 64),
              },
            ),
          );
        }
      }
    } catch (_) {
      _playbackPerformance.failed();
      rethrow;
    } finally {
      if (revision == _mediaOpenRevision) {
        _mediaOpenInProgress = false;
      }
    }
    if (!playerMediaOpenCanCommit(
          expectedRevision: revision,
          activeRevision: _mediaOpenRevision,
          expectedStream: expectedStream,
          activeStream: _currentStream,
        ) ||
        !_canApplyTrackSelection) {
      _playbackPerformance.endAttempt();
      _performanceOpenAttempt = null;
      return null;
    }
    // Native open completion is distinct from video parameters and from
    // natural timeline advancement. None alone proves smooth rendering.
    _playbackPerformance.opened();
    _tracksSubscription = _player.stream.tracks.listen(
      (_) => _onTracksChanged(revision),
    );
    try {
      // Track events can arrive before Player.open completes. Re-read the
      // settled snapshot here so an early selection cannot be overwritten by
      // MPV finishing the open with the container's default track.
      await _selectPreferredTracks(_player.state.tracks);
    } catch (error, stackTrace) {
      if (_canApplyTrackSelection) {
        debugPrint('MPV startup track selection failed: $error\n$stackTrace');
      }
    }
    // Do not hold the source-open queue while startup buffering settles.
    unawaited(_confirmMpvStartupPlay());
    _throwIfMedia3OpenFailed(revision);
    return revision;
  }

  void _throwIfMedia3OpenFailed(int revision) {
    if (_usesMedia3 && revision == _mediaOpenRevision) {
      final error = _media3OpenError;
      if (error != null) throw StateError(error);
    }
  }

  Future<void> _confirmMpvStartupPlay() async {
    if (!_canApplyTrackSelection ||
        _usesMedia3 ||
        _watchPartyActive ||
        _confirmingExit ||
        _mediaOpenInProgress) {
      return;
    }
    final revision = _mediaOpenRevision;
    await _startupPlay.confirm(
      revision,
      isActive: () =>
          _canApplyTrackSelection &&
          revision == _mediaOpenRevision &&
          !_watchPartyActive &&
          !_confirmingExit &&
          _playbackError == null,
      canPlay: () => _performanceInForeground && !_mediaOpenInProgress,
      snapshot: () {
        final state = _player.state;
        final params = state.videoParams;
        return PlayerStartupSnapshot(
          mediaReady: (params.w ?? 0) > 0 && (params.h ?? 0) > 0,
          playing: state.playing,
          position: state.position,
          buffering: state.buffering,
          seeking: _performanceSeekDepth > 0 || _progressScrubActive,
          completed: state.completed,
        );
      },
      play: () => _trackPlayerMutation(() async {
        if (!_canApplyTrackSelection ||
            revision != _mediaOpenRevision ||
            _watchPartyActive ||
            !_performanceInForeground ||
            _confirmingExit) {
          return;
        }
        await _player.play();
      }),
    );
  }

  Future<bool> _openMedia({
    Duration? resume,
    bool propagateFailure = false,
    bool requireDecodedVideo = false,
    bool? play,
  }) async {
    var opened = false;
    final expectedStream = _currentStream;
    final expectedSource = _source;
    final expectedHeaders = Map<String, String>.of(_httpHeaders);
    await _trackPlayerMutation(
      () => _serializeMediaOpen(() async {
        int? mediaRevision;

        bool attemptIsActive() {
          final revision = mediaRevision;
          return mounted &&
              !_engineHandoffInProgress &&
              !_playerReleasedForHandoff &&
              identical(expectedStream, _currentStream) &&
              (revision == null ||
                  playerMediaOpenCanCommit(
                    expectedRevision: revision,
                    activeRevision: _mediaOpenRevision,
                    expectedStream: expectedStream,
                    activeStream: _currentStream,
                  ));
        }

        if (!attemptIsActive()) return;

        _mediaOpenVerifications++;
        _watchPartyStreamOpened = false;
        if (_watchPartyActive) _publishWatchPartyPlayback();
        _completionHandled = false;
        _libraryCompletionThresholdHandled = false;
        _resetCompletionObservation(resume ?? Duration.zero);
        _lastResumeSeekSucceeded = resume == null || resume <= Duration.zero;
        if (resume != null && resume > Duration.zero) {
          _pendingInheritedResume = resume;
        }
        final diagnosticOpenAttempt = ++_diagnosticStreamOpenAttempt;
        _playbackPerformance.endAttempt();
        _performanceOpenAttempt = null;
        final persistenceWasReady = _playbackPersistenceReady;
        if (resume != null) _playbackPersistenceReady = false;
        // Watchdogs from the previous candidate must not inspect or mutate a
        // newly opening source. Verified opens restart fresh watchdogs below.
        _videoWatchdog?.cancel();
        _performanceWatchdog?.cancel();
        if (requireDecodedVideo) {
          // A retry can reuse this screen after the previous media already
          // rendered. Only a frame from this open attempt may satisfy readiness.
          _videoFrameSeen = false;
        }
        try {
          await _configureNativePlayback();
          if (!attemptIsActive()) return;
          mediaRevision = await _openCurrentMedia(
            diagnosticAttempt: diagnosticOpenAttempt,
            play: (play ?? true) && !_watchPartyActive,
            expectedStream: expectedStream,
            expectedSource: expectedSource,
            expectedHeaders: expectedHeaders,
          );
          if (mediaRevision == null || !attemptIsActive()) return;
          await _applySubtitle(
            expectedMediaRevision: mediaRevision,
            expectedStream: expectedStream,
          );
          if (!attemptIsActive()) return;
          if (resume != null && resume > Duration.zero) {
            _lastResumeSeekSucceeded = await _restoreResumePosition(resume);
            if (!attemptIsActive()) return;
          }
          if (requireDecodedVideo && !_watchPartyActive) {
            final readinessRevision = mediaRevision;
            final mediaReady = await waitForPlayerMediaReadiness(
              hasDecodedVideo: () {
                _throwIfMedia3OpenFailed(readinessRevision);
                return _videoFrameSeen &&
                    playerMediaOpenCanCommit(
                      expectedRevision: readinessRevision,
                      activeRevision: _mediaOpenRevision,
                      expectedStream: expectedStream,
                      activeStream: _currentStream,
                    );
              },
              isActive: attemptIsActive,
              maxPolls: playerMediaReadinessMaxPolls(
                isWebStream: expectedStream.isWebStream,
                mediaContentType: expectedStream.mediaContentType,
              ),
            );
            if (!mediaReady) {
              // Route disposal, handoff, and supersession are cancellation, not
              // evidence that this candidate failed.
              if (!attemptIsActive()) return;
              throw const PlayerMediaReadinessException();
            }
          }
          if (!attemptIsActive()) return;
          _throwIfMedia3OpenFailed(mediaRevision);
          _recordDiagnosticStreamOpenResult(
            attempt: diagnosticOpenAttempt,
            succeeded: true,
          );
          _startVideoWatchdog();
          _startPerformanceWatchdog();
          _watchPartyStreamOpened = true;
          opened = true;
        } catch (error, stackTrace) {
          // A newer source owns player and lease state. The superseded attempt
          // must not publish failure or make its caller adopt the old stream.
          if (!attemptIsActive()) return;
          final reasonCode = playbackDiagnosticFailureReasonCode(error);
          _recordDiagnosticStreamOpenResult(
            attempt: diagnosticOpenAttempt,
            succeeded: false,
            reasonCode: reasonCode,
          );
          if (_handleLibraryStartupFailure(error)) return;
          if (propagateFailure) rethrow;
          _recordDiagnosticOutcome(
            PlaybackDiagnosticOutcome.failed,
            reasonCode: reasonCode,
          );
          if (mounted && !_engineHandoffInProgress) {
            unawaited(
              recordAnonymousHandledError(
                area: AnonymousErrorArea.playback,
                error: error,
                stack: stackTrace,
              ),
            );
            _showPlaybackError(error.toString());
          }
        } finally {
          if (persistenceWasReady) _playbackPersistenceReady = true;
          _mediaOpenVerifications--;
          if (opened && attemptIsActive()) _maybeSyncWatching();
          if (_watchPartyActive && attemptIsActive()) {
            _publishWatchPartyPlayback();
          }
        }
      }),
    );
    return opened;
  }

  Future<void> _trackPlayerMutation(Future<void> Function() action) async {
    if (_engineHandoffInProgress) return;
    final operation = action();
    _playerMutationOperations.add(operation);
    try {
      await operation;
    } finally {
      _playerMutationOperations.remove(operation);
    }
  }

  Future<void> _serializeMediaOpen(Future<void> Function() action) async {
    final previous = _mediaOpenQueue;
    final release = Completer<void>();
    _mediaOpenQueue = release.future;
    try {
      try {
        await previous;
      } catch (_) {
        // A failed predecessor must not poison every later retry.
      }
      if (_engineHandoffInProgress || _playerReleasedForHandoff) return;
      await action();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  void _handlePlaybackCompleted() {
    if (_completionHandled ||
        _engineHandoffInProgress ||
        _playbackError != null) {
      return;
    }
    final duration = _player.state.duration;
    final position = _player.state.position;
    final lastPlayablePosition = _lastPlayablePosition;
    if (_animeFeaturesEnabled &&
        shouldFailOverPrematureNetworkCompletion(
          isNetworkStream: _currentPlaybackUsesNetwork,
          position: position,
          duration: duration,
          lastPlayablePosition: lastPlayablePosition,
          completedAt: DateTime.now(),
          lastCommittedEndSeekAt: _lastCommittedEndSeekAt,
          lastCommittedEndSeekTarget: _lastCommittedEndSeekTarget,
        )) {
      unawaited(
        _tryNextStream(
          'The network stream ended unexpectedly before the episode finished.',
          resumePosition: lastPlayablePosition,
        ),
      );
      return;
    }
    _completionHandled = true;
    _recordDiagnosticOutcome(PlaybackDiagnosticOutcome.completed);
    _maybeSyncWatching(playbackEnded: true);
    final libraryPlayback = widget.libraryPlayback;
    if (libraryPlayback != null) {
      libraryPlayback.markCompleted(
        position: _player.state.duration,
        duration: _player.state.duration,
      );
      // Guests wait for the host's media transition. Popping their private
      // player here races the Watch Party route follower at episode end.
      if (_blockGuestLocalControl(notify: false)) return;
      if (_catalogEpisodeFeaturesEnabled &&
          _seriesPreferences.autoplayNextEpisode) {
        unawaited(_completeCatalogLinkedLibraryPlayback());
      } else {
        unawaited(_returnToStreamPicker());
      }
      return;
    }
    if (!_progressHandled &&
        widget.episode != null &&
        (widget.anilistMediaId != null || widget.malMediaId != null)) {
      _progressHandled = true;
      unawaited(_syncProgress());
    } else if (!_progressHandled) {
      _recordMissingTrackingTarget();
    }
    unawaited(_offerNextEpisode());
  }

  Future<void> _completeCatalogLinkedLibraryPlayback() async {
    await _playNextEpisode();
    // A failed catalog lookup or a final episode must retain the established
    // library behavior: close back to the unified picker rather than leaving
    // an ended player on screen. A successful handoff owns route teardown.
    if (mounted && !_engineHandoffInProgress) {
      await _returnToStreamPicker();
    }
  }

  Future<VerifiedSkipSeekResult> _seekForSkip(
    Duration target, {
    bool supersedeInheritedResume = false,
  }) {
    if (_engineHandoffInProgress || _blockGuestLocalControl(notify: false)) {
      return Future<VerifiedSkipSeekResult>.value(
        VerifiedSkipSeekResult(
          verified: false,
          position: _player.state.position,
          attempts: 0,
        ),
      );
    }
    final expectedStream = _currentStream;
    final expectedSource = _source;
    late final Future<VerifiedSkipSeekResult> operation;
    operation =
        (() async {
          if (supersedeInheritedResume) _pendingInheritedResume = null;
          final result = await performVerifiedSkipSeek(
            target: target,
            seek: (position) => _seekWithPerformanceDiagnostics(
              position,
              userInitiated: supersedeInheritedResume,
            ),
            currentPosition: () => _player.state.position,
            isCanceled: () =>
                _engineHandoffInProgress ||
                _playerReleasedForHandoff ||
                !identical(_currentStream, expectedStream) ||
                _source != expectedSource,
          );
          if (result.verified) {
            _recordCommittedSeek(target);
          }
          return result;
        })().whenComplete(() {
          if (identical(_skipSeekOperation, operation)) {
            _skipSeekOperation = null;
          }
        });
    _skipSeekOperation = operation;
    return operation;
  }

  Future<void> _waitForPlayerMutations() async {
    while (_playerMutationOperations.isNotEmpty) {
      await Future.wait(List<Future<void>>.of(_playerMutationOperations));
    }
  }

  Future<bool> _restoreResumePosition(Duration resume) async {
    final revision = _mediaOpenRevision;
    bool isCurrent() =>
        mounted &&
        !_engineHandoffInProgress &&
        !_playerReleasedForHandoff &&
        revision == _mediaOpenRevision;
    if (!isCurrent()) return false;
    if (_player.state.duration <= Duration.zero) {
      try {
        await _player.stream.duration
            .firstWhere((duration) => duration > Duration.zero)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Some streams do not expose duration until after their first seek.
      }
    }
    final restored = await restorePlayerResumePosition(
      target: resume,
      isCurrent: isCurrent,
      position: () => _player.state.position,
      seek: (resume) =>
          _seekWithPerformanceDiagnostics(resume, userInitiated: false),
    );
    if (restored && isCurrent()) {
      _recordCommittedSeek(resume);
      _pendingInheritedResume = null;
      return true;
    }
    return false;
  }

  Duration _effectiveHandoffPosition() {
    return effectivePlayerResumePosition(
      position: _player.state.position,
      pendingResume: _pendingInheritedResume,
    );
  }

  bool get _currentPlaybackUsesNetwork {
    if (_currentStream.isDownloaded) return false;
    final scheme = _currentStream.uri.scheme.toLowerCase();
    return _currentStream.isWebStream ||
        _currentStream.debridService != null ||
        _currentStream.isDirectTorrent ||
        scheme == 'http' ||
        scheme == 'https';
  }

  void _resetCompletionObservation(Duration position) {
    _lastPlayablePosition = position.isNegative ? Duration.zero : position;
    _lastCommittedEndSeekAt = null;
    _lastCommittedEndSeekTarget = null;
  }

  void _recordCommittedSeek(Duration target) {
    final duration = _player.state.duration;
    final safeTarget = target.isNegative ? Duration.zero : target;
    if (duration <= Duration.zero) {
      _lastPlayablePosition = safeTarget;
      _lastCommittedEndSeekAt = null;
      _lastCommittedEndSeekTarget = null;
      return;
    }

    const endTolerance = Duration(seconds: 2);
    final endStart = duration > endTolerance
        ? duration - endTolerance
        : Duration.zero;
    if (safeTarget >= endStart) {
      _lastCommittedEndSeekAt = DateTime.now();
      _lastCommittedEndSeekTarget = safeTarget;
      return;
    }

    _lastPlayablePosition = safeTarget;
    _lastCommittedEndSeekAt = null;
    _lastCommittedEndSeekTarget = null;
  }

  Future<void> _configureNativePlayback() async {
    if (_media3Player case final media3?) {
      await media3.setDecoderMode(
        _decoderMode == PlaybackDecoderMode.software ? 'software' : 'hardware',
      );
      await _applyMedia3Options();
      return;
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final properties = <String, String>{
      'hwdec': hwdecForPlaybackMode(_decoderMode),
      'hwdec-software-fallback': '1',
      'vd-lavc-check-hw-profile': 'yes',
      'framedrop': 'vo',
      'demuxer-lavf-probesize': '67108864',
      'demuxer-lavf-analyzeduration': '10',
      'network-timeout': '20',
      'cache': 'yes',
      'cache-pause-initial': 'yes',
      'cache-pause-wait': '2',
      'cache-secs': '45',
      'demuxer-readahead-secs': '20',
      'demuxer-max-bytes': '${48 * 1024 * 1024}',
      'demuxer-max-back-bytes': '${8 * 1024 * 1024}',
      'video-sync': 'audio',
      'interpolation': 'no',
      'deband': 'no',
      'scale': 'bilinear',
      'cscale': 'bilinear',
      'dscale': 'bilinear',
      'sub-pos': '$_subtitlePosition',
      // Apply the complete Caption Studio appearance on the first open too.
      ..._captionStyle.mpvProperties,
      'sub-delay': '${_subtitleDelayMs / 1000}',
      'audio-delay': '${_audioDelayMs / 1000}',
    };
    for (final property in properties.entries) {
      try {
        await platform.setProperty(property.key, property.value);
      } catch (_) {
        // libmpv builds vary slightly; unsupported tuning must not block play.
      }
    }
    await _configureNativeAudioPreference(platform);
  }

  Future<void> _configureNativeAudioPreference(NativePlayer platform) async {
    final properties = mpvPreferredAudioStartupProperties(
      _effectiveAudioLanguage,
    );
    for (final property in properties.entries) {
      try {
        await platform.setProperty(property.key, property.value);
      } catch (_) {
        // Language tags are advisory. Title-based late selection below still
        // handles containers whose MPV build rejects an optional property.
      }
    }
  }

  void _syncCaptionAppearance(SettingsPreferences appearance) {
    if (!_canApplyTrackSelection) return;
    setState(() {
      // A newly applied Studio appearance takes precedence over the legacy
      // per-show high-contrast background, which is not part of its preview.
      _highContrastSubtitles = false;
      _subtitleSize = appearance.captionTextSize;
      _captionTextColor = Color(appearance.captionTextColor);
      _captionBackgroundColor = Color(appearance.captionBackgroundColor);
      _captionOutlineColor = Color(appearance.captionOutlineColor);
      _captionOutlineWidth = appearance.captionOutlineWidth;
      _captionPosition = appearance.captionPosition;
    });
    unawaited(_refreshCaptionAppearance());
  }

  Future<void> _refreshCaptionAppearance() async {
    try {
      await _trackPlayerMutation(
        () => _serializeMediaOpen(() async {
          if (_canApplyTrackSelection) await _applyPlayerTuning();
        }),
      );
    } catch (_) {
      if (_canApplyTrackSelection) {
        _showTrackMessage(_tr('Caption settings could not be applied.'));
      }
    }
  }

  Future<void> _applyPlayerTuning() async {
    if (_usesMedia3) {
      await _applyMedia3Options();
      return;
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final properties = <String, String>{
      ..._captionStyle.mpvProperties,
      'sub-delay': '${_subtitleDelayMs / 1000}',
      'audio-delay': '${_audioDelayMs / 1000}',
    };
    for (final property in properties.entries) {
      try {
        await platform.setProperty(property.key, property.value);
      } catch (_) {
        // Keep playback alive on mpv builds missing an optional property.
      }
    }
  }

  Future<void> _applyMedia3Options() async {
    final media3 = _media3Player;
    if (media3 == null || !_canApplyTrackSelection) return;
    await media3.setOptions({
      ..._captionStyle.media3Options,
      'fit': switch (_videoFit) {
        BoxFit.cover => 'cover',
        BoxFit.fill => 'fill',
        _ => 'contain',
      },
      'audioLanguage': _effectiveAudioLanguage,
      'subtitleDelayMs': _subtitleDelayMs.clamp(-5000, 5000),
      'audioDelayMs': _audioDelayMs.clamp(-5000, 5000),
    });
  }

  Future<void> _applySubtitle({
    required int expectedMediaRevision,
    required StreamReady expectedStream,
  }) async {
    bool revisionIsActive() =>
        playerMediaOpenCanCommit(
          expectedRevision: expectedMediaRevision,
          activeRevision: _mediaOpenRevision,
          expectedStream: expectedStream,
          activeStream: _currentStream,
        ) &&
        !_mediaOpenInProgress &&
        _canApplyTrackSelection;

    if (!revisionIsActive()) return;
    var externalSubtitleSelected = false;
    String? externalSubtitleLanguage;
    final libraryTracks =
        widget.libraryPlayback?.request.externalSubtitleTracks ?? const [];
    if (libraryTracks.isNotEmpty) {
      try {
        final preferred = libraryTracks.first;
        if (!revisionIsActive()) return;
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(
            preferred.uri.toString(),
            title: preferred.label,
            language: preferred.language,
          ),
        );
        if (!revisionIsActive()) return;
        externalSubtitleSelected = true;
        final normalizedLanguage = canonicalPlayerTrackLanguage(
          language: preferred.language,
          title: preferred.label,
        );
        externalSubtitleLanguage = normalizedLanguage.isEmpty
            ? null
            : normalizedLanguage;
        final platform = _player.platform;
        if (platform is NativePlayer) {
          for (final track in libraryTracks.skip(1)) {
            if (!revisionIsActive()) return;
            await platform.command([
              'sub-add',
              track.uri.toString(),
              'auto',
              track.label,
              track.language ?? 'auto',
            ]);
          }
        } else if (platform is Media3PlatformPlayer) {
          for (final track in libraryTracks.skip(1)) {
            if (!revisionIsActive()) return;
            await platform.addSubtitleTrack(
              SubtitleTrack.uri(
                track.uri.toString(),
                title: track.label,
                language: track.language,
              ),
              select: false,
            );
          }
        }
      } catch (_) {
        if (revisionIsActive()) {
          _showTrackMessage(_tr("External captions could not be loaded"));
        }
      }
    }
    if (!revisionIsActive()) return;
    final subtitle = expectedStream.externalSubtitle?.toString();
    if (libraryTracks.isEmpty && subtitle != null && subtitle.isNotEmpty) {
      try {
        final normalizedLanguage = canonicalPlayerLanguage(
          expectedStream.externalSubtitleLanguage,
        );
        externalSubtitleLanguage = normalizedLanguage.isEmpty
            ? null
            : normalizedLanguage;
        if (subtitle.startsWith('asset:///')) {
          final assetKey = subtitle.substring('asset:///'.length);
          final data = await rootBundle.loadString(assetKey);
          if (!revisionIsActive()) return;
          await _player.setSubtitleTrack(
            SubtitleTrack.data(
              data,
              title: 'Bundled styled subtitles',
              language: externalSubtitleLanguage,
            ),
          );
        } else {
          if (!revisionIsActive()) return;
          await _player.setSubtitleTrack(
            SubtitleTrack.uri(
              subtitle,
              title: 'External subtitles',
              language: externalSubtitleLanguage,
            ),
          );
        }
        if (!revisionIsActive()) return;
        externalSubtitleSelected = true;
      } catch (_) {
        if (revisionIsActive()) {
          _showTrackMessage(_tr("External captions could not be loaded"));
        }
      }
    }
    if (!revisionIsActive()) return;
    // Register external tracks before reapplying the saved per-series intent.
    // Selecting an external track above can temporarily enable captions even
    // when the viewer explicitly chose Off, so every registration pass must
    // remain eligible for a final preference selection.
    _preferredSubtitleSelected = false;
    final requestedLanguage = canonicalPlayerLanguage(
      _seriesPreferences.subtitleLanguage,
    );
    final keepRegisteredExternalCaption =
        externalSubtitleSelected &&
        (_seriesPreferences.captionScope == CaptionPreferenceScope.global ||
            !_seriesPreferences.subtitlePreferenceSet ||
            _seriesPreferences.subtitleTrackPreference ==
                CaptionTrackPreference.automatic) &&
        shouldKeepRegisteredExternalCaption(
          subtitlesEnabled: _seriesPreferences.subtitleEnabled,
          hasPerSeriesPreference: _seriesPreferences.subtitlePreferenceSet,
          globalMode: ref
              .read(settingsPreferencesProvider)
              .preferredCaptionMode,
          externalLanguage: externalSubtitleLanguage,
          requestedLanguage: requestedLanguage,
        );
    if (keepRegisteredExternalCaption) {
      // An automatic On default may keep the resolver's chosen sidecar. An
      // explicit per-series or global On language may keep it only when the
      // provider or library supplied matching language metadata.
      _preferredSubtitleSelected = true;
      return;
    }
    try {
      await _applyPreferredSubtitle(
        _player.state.tracks,
        expectedMediaRevision: expectedMediaRevision,
      );
    } catch (error, stackTrace) {
      if (_canApplyTrackSelection) {
        debugPrint(
          'MPV post-registration caption selection failed: '
          '$error\n$stackTrace',
        );
      }
    }
  }

  Future<void> _persistPlayback(
    Duration position, {
    bool force = false,
    bool refreshProviders = true,
  }) async {
    if (!_playbackPersistenceReady) return;
    final effectivePosition = effectivePlayerResumePosition(
      position: position,
      pendingResume: _pendingInheritedResume,
    );
    if (widget.libraryPlayback != null) {
      _reportLibraryPlayback(position: effectivePosition, force: force);
      return;
    }
    final mediaId = widget.anilistMediaId;
    final episode = widget.episode;
    if (mediaId == null || episode == null) return;
    var now = DateTime.now();
    if (!force &&
        now.difference(_lastCheckpointSave) < const Duration(seconds: 10)) {
      return;
    }
    final duration = effectivePlayerProgressDuration(
      duration: _player.state.duration,
      effectivePosition: effectivePosition,
      pendingResume: _pendingInheritedResume,
    );
    if (duration <= Duration.zero) return;
    if (!now.isAfter(_lastCheckpointSave)) {
      now = _lastCheckpointSave.add(const Duration(milliseconds: 1));
    }
    _lastCheckpointSave = now;
    final completed =
        effectivePosition.inMilliseconds / duration.inMilliseconds >= .93;
    final displayTitle = widget.launch.episode.displayTitle(
      _checkpointTitlePreference,
    );
    final posterUrl = widget.coverImageUrl;
    await _database.saveCheckpoint(
      PlaybackCheckpoint(
        anilistMediaId: mediaId,
        malMediaId: widget.malMediaId,
        episode: episode,
        title: displayTitle,
        coverImageUrl: posterUrl,
        position: completed ? duration : effectivePosition,
        duration: duration,
        updatedAt: now,
        completed: completed,
      ),
    );
    if (refreshProviders && (force || completed) && mounted) {
      ref.invalidate(recentPlaybackProvider);
      ref.invalidate(latestPlaybackProvider(mediaId));
    }
    if (!completed && effectivePosition > const Duration(seconds: 30)) {
      await AndroidTvBridge.instance.publishWatchNext(
        mediaId: mediaId,
        episode: episode,
        title: displayTitle,
        posterUrl: posterUrl,
        position: effectivePosition,
        duration: duration,
      );
    } else if (completed) {
      await AndroidTvBridge.instance.removeWatchNext(mediaId);
    }
  }

  Future<void> _updateMediaSession({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastMediaSessionUpdate) < const Duration(seconds: 5)) {
      return;
    }
    _lastMediaSessionUpdate = now;
    final metadata = playbackPresenceMetadata(
      catalogEpisode: widget.launch.episode,
      titlePreference: ref.read(titleLanguagePreferenceProvider),
      libraryRequest: widget.libraryPlayback?.request,
      presentation: _resolvedPresencePresentation,
    );
    await AndroidTvBridge.instance.updateMediaSession(
      title: metadata.title,
      episode: metadata.episode,
      shareDiscordPresence: metadata.shareDiscordPresence,
      position: _player.state.position,
      duration: _player.state.duration,
      playing: _player.state.playing,
      artworkUrl: _mediaSessionArtworkUrl,
      seekBackSeconds: _seekBackSeconds,
      seekForwardSeconds: _seekForwardSeconds,
      playbackRate: _playbackRate,
    );
  }

  void _handleMediaAction(MediaAction action) {
    if (_engineHandoffInProgress) return;
    if (_blockGuestLocalControl()) return;
    switch (action.action) {
      case 'toggle':
        _startupPlay.cancel();
        unawaited(_player.state.playing ? _player.pause() : _player.play());
      case 'play':
        _startupPlay.cancel();
        unawaited(_player.play());
      case 'pause':
        _startupPlay.cancel();
        unawaited(_player.pause());
      case 'seekTo':
        unawaited(_seekTo(Duration(milliseconds: action.value ?? 0)));
      case 'seekBy':
        unawaited(_seekBy(Duration(milliseconds: action.value ?? 0)));
      case 'next':
        unawaited(_playNextEpisode());
      case 'previous':
        unawaited(_seekBy(-_player.state.position));
    }
  }

  Future<void> _matchContentFrameRate() async {
    if (_media3Player case final media3?) {
      final value = await media3.readProperty('container-fps');
      final fps = double.tryParse(value ?? '');
      if (fps != null && fps >= 20 && fps <= 120 && _canApplyTrackSelection) {
        await AndroidTvBridge.instance.setPreferredFrameRate(fps);
      }
      return;
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    for (final property in const ['container-fps', 'estimated-vf-fps']) {
      try {
        final value = await platform.getProperty(property);
        final fps = double.tryParse(value);
        if (fps != null && fps >= 20 && fps <= 120) {
          await AndroidTvBridge.instance.setPreferredFrameRate(fps);
          return;
        }
      } catch (_) {
        // Try the next libmpv property.
      }
    }
  }

  Future<StreamReady?> _resolveRelease(
    ReleaseCandidate release,
    EpisodeReference episode, {
    DebridTokenService? tokenService,
  }) async {
    if (!mounted || _engineHandoffInProgress) return null;
    final DebridTokenService capturedTokenService =
        tokenService ?? ref.read(debridTokenServiceProvider);
    String? token;
    try {
      token = await capturedTokenService.accessToken(widget.debridService);
    } catch (_) {
      throw DebridProviderAccessException(
        widget.debridService,
        detail:
            'Your ${widget.debridService.displayName} connection could not be '
            'refreshed. Reconnect it in Accounts, then try again.',
      );
    }
    if (!mounted || _engineHandoffInProgress) return null;
    if (token == null || token.isEmpty) {
      throw DebridProviderAccessException(widget.debridService);
    }
    final source = SingleReleaseSource(release);
    final resolver = createDebridStreamResolver(
      service: widget.debridService,
      token: token,
      source: source,
    );
    await for (final resolution in resolver.resolve(episode)) {
      if (!mounted || _engineHandoffInProgress) {
        if (resolution case final StreamReady ready) {
          await ready.playbackLease?.close();
        }
        return null;
      }
      if (resolution is StreamReady) {
        try {
          verifyPlaybackEpisodeIdentity(
            episode: episode,
            stream: resolution,
            release: release,
          );
        } on EpisodeIdentityMismatchException {
          await resolution.playbackLease?.close();
          rethrow;
        }
        if (!mounted || _engineHandoffInProgress) {
          await resolution.playbackLease?.close();
          return null;
        }
        return resolution;
      }
    }
    return null;
  }

  Future<void> _recordStreamFailureBestEffort({
    required String deviceKey,
    required String infoHash,
    required Object reason,
  }) async {
    try {
      await _database.recordStreamFailure(
        deviceKey: deviceKey,
        infoHash: infoHash,
        reason: reason.toString(),
        reportIncident: false,
      );
    } catch (_) {
      // Failure history is diagnostic state. A database write must never stop
      // the player from trying the next candidate.
    }
  }

  Future<void> _tryNextStream(
    String reason, {
    bool notify = true,
    Duration? resumePosition,
    String? diagnosticReasonCode,
    bool preferCompatibleStream = false,
  }) async {
    if (!mounted ||
        _engineHandoffInProgress ||
        _playbackError != null ||
        _failingOver ||
        _manualSourceSelectionInProgress) {
      return;
    }
    // Private-library recovery is owned by the typed library route. Falling
    // through to anime provider discovery here could mix a private Plex,
    // Jellyfin, or device-file session with an unrelated catalog episode.
    if (widget.libraryPlayback != null) return;
    final failoverGeneration = ++_sourceSelectionGeneration;

    bool failoverIsActive() =>
        mounted &&
        !_engineHandoffInProgress &&
        playerFailoverGenerationIsActive(
          expectedGeneration: failoverGeneration,
          activeGeneration: _sourceSelectionGeneration,
          manualSourceSelectionInProgress: _manualSourceSelectionInProgress,
        );

    final failoverReasonCode =
        diagnosticReasonCode ?? playbackDiagnosticFailureReasonCode(reason);
    preferCompatibleStream =
        preferCompatibleStream ||
        failoverReasonCode == 'codec_compatibility' ||
        failoverReasonCode == 'performance_degraded';
    unawaited(
      _playbackDiagnostics.fallbackAttempted(
        fallbackKind: PlaybackDiagnosticFallbackKind.source,
        sourceKind: _diagnosticSourceKind,
        decoder: _diagnosticDecoder,
        codec: _player.state.track.video.codec,
        reasonCode: failoverReasonCode,
        attempt: ++_diagnosticFallbackAttempt,
      ),
    );
    _failingOver = true;
    final position = resumePosition ?? _effectiveHandoffPosition();
    final tokenService = ref.read(debridTokenServiceProvider);
    Object? terminalFailure;
    try {
      final classOrder = playerFailoverClassOrder(
        currentIsWeb: _currentStream.isWebStream,
      );
      final profile = await AndroidTvBridge.instance.getDeviceProfile();
      if (!failoverIsActive()) return;
      await _recordStreamFailureBestEffort(
        deviceKey: profile.key,
        infoHash: _currentRelease.infoHash,
        reason: reason,
      );
      if (!failoverIsActive()) return;
      if (preferCompatibleStream) {
        await ref
            .read(playbackCompatibilityFeedbackProvider)
            .recordFailure(
              deviceKey: profile.key,
              engine: _engineKey,
              release: _currentRelease,
            )
            .timeout(const Duration(seconds: 2), onTimeout: () {});
        if (!failoverIsActive()) return;
      }
      Future<bool> tryReleaseCandidates(
        Iterable<ReleaseCandidate> candidates,
      ) async {
        for (final candidate in candidates.take(12)) {
          _attemptedReleaseAlternatives.add(candidate);
          final previousSource = _source;
          final previousRelease = _currentRelease;
          final previousStream = _currentStream;
          final previousPreferences = _seriesPreferences;
          final previousAudioSelected = _preferredAudioSelected;
          final previousSubtitleSelected = _preferredSubtitleSelected;
          final previousSoftwareFallbackUsed = _softwareFallbackUsed;
          final previousDecoderMode = _decoderMode;
          final previousVideoFrameSeen = _videoFrameSeen;
          StreamReady? resolvedStream;
          try {
            final ready = await _resolveRelease(
              candidate,
              widget.launch.episode,
              tokenService: tokenService,
            );
            resolvedStream = ready;
            if (!failoverIsActive()) {
              await resolvedStream?.playbackLease?.close();
              return false;
            }
            if (ready == null) {
              await _recordStreamFailureBestEffort(
                deviceKey: profile.key,
                infoHash: candidate.infoHash,
                reason: 'Fallback resolution returned no playable stream.',
              );
              if (!failoverIsActive()) return false;
              continue;
            }
            if (!failoverIsActive()) {
              await ready.playbackLease?.close();
              return false;
            }
            _source = ready.uri.toString();
            _currentRelease = candidate;
            _currentStream = ready;
            _applyCaptionDefaultForRelease(candidate);
            _preferredAudioSelected = false;
            _preferredSubtitleSelected = false;
            _softwareFallbackUsed = false;
            _decoderMode = releaseRequiresSoftwareDecoder(candidate)
                ? PlaybackDecoderMode.software
                : PlaybackDecoderMode.hardwareSafe;
            _softwareFallbackUsed =
                _decoderMode == PlaybackDecoderMode.software;
            _videoFrameSeen = false;
            _recordDiagnosticSourceSelected(automatic: true);
            _recordDiagnosticDecoderSelected(
              automatic: true,
              reasonCode: 'source_fallback',
            );
            final opened = await _openMedia(
              resume: position,
              propagateFailure: true,
              requireDecodedVideo: true,
            );
            if (!opened ||
                !failoverIsActive() ||
                !identical(_currentStream, ready)) {
              await ready.playbackLease?.close();
              resolvedStream = null;
              if (failoverIsActive() && identical(_currentStream, ready)) {
                _source = previousSource;
                _currentRelease = previousRelease;
                _currentStream = previousStream;
                _seriesPreferences = previousPreferences;
                _preferredAudioSelected = previousAudioSelected;
                _preferredSubtitleSelected = previousSubtitleSelected;
                _softwareFallbackUsed = previousSoftwareFallbackUsed;
                _decoderMode = previousDecoderMode;
                _videoFrameSeen = previousVideoFrameSeen;
              }
              return false;
            }
            if (!failoverIsActive()) {
              await ready.playbackLease?.close();
              return false;
            }
            await widget.onStreamAdopted(ready, candidate);
            if (!failoverIsActive()) return false;
            _invalidateNextEpisodePreparation();
            _resetSkipSegmentsForSourceChange();
            setState(() => _playbackError = null);
            if (notify) {
              _showAutomaticFailoverNotice(reason, ready, candidate);
            }
            return true;
          } catch (error) {
            // Resolution may fail before `_currentStream` points at the new
            // candidate. Close only the lease created by this attempt; the
            // previous playing stream still owns its lease until adoption.
            final attemptStream = resolvedStream;
            final attemptStillOwnsState = attemptStream == null
                ? identical(_currentStream, previousStream)
                : identical(_currentStream, attemptStream);
            if (attemptStream != null) {
              await attemptStream.playbackLease?.close();
            }
            if (!failoverIsActive()) return false;
            if (!attemptStillOwnsState) return false;
            _source = previousSource;
            _currentRelease = previousRelease;
            _currentStream = previousStream;
            _seriesPreferences = previousPreferences;
            _preferredAudioSelected = previousAudioSelected;
            _preferredSubtitleSelected = previousSubtitleSelected;
            _softwareFallbackUsed = previousSoftwareFallbackUsed;
            _decoderMode = previousDecoderMode;
            _videoFrameSeen = previousVideoFrameSeen;
            await _recordStreamFailureBestEffort(
              deviceKey: profile.key,
              infoHash: candidate.infoHash,
              reason: error,
            );
            if (isTerminalDebridFailoverFailure(error)) {
              terminalFailure = error;
              return false;
            }
            // Continue only through candidate-specific/cache-miss failures.
          }
        }
        return false;
      }

      final currentQualityHeight = releaseQualityHeight(_currentRelease);
      await _waitForInFlightDirectDiscovery();
      if (!failoverIsActive()) return;
      final allDirectCandidates = _remainingDirectFailoverCandidates(
        preferCompatibleStream: preferCompatibleStream,
        device: profile,
      );
      final allReleaseCandidates = _remainingReleaseFailoverCandidates(
        preferCompatibleStream: preferCompatibleStream,
        device: profile,
      );
      final audioRankTiers = playerFailoverAudioRankTiers([
        for (final option in allDirectCandidates)
          releaseAudioPreferenceRank(option.release, _effectiveAudioPreference),
        for (final candidate in allReleaseCandidates)
          releaseAudioPreferenceRank(candidate, _effectiveAudioPreference),
      ]);
      for (final audioRank in audioRankTiers) {
        for (final sameQuality in playerFailoverSameQualityTiers(
          currentQualityHeight: currentQualityHeight,
          preferCompatibleStream: preferCompatibleStream,
        )) {
          final directCandidates = allDirectCandidates.where(
            (option) =>
                releaseAudioPreferenceRank(
                      option.release,
                      _effectiveAudioPreference,
                    ) ==
                    audioRank &&
                playerFailoverCandidateIsInQualityTier(
                  candidateQualityHeight: releaseQualityHeight(option.release),
                  currentQualityHeight: currentQualityHeight,
                  sameQuality: sameQuality,
                ),
          );
          final releaseCandidates = allReleaseCandidates.where(
            (candidate) =>
                releaseAudioPreferenceRank(
                      candidate,
                      _effectiveAudioPreference,
                    ) ==
                    audioRank &&
                playerFailoverCandidateIsInQualityTier(
                  candidateQualityHeight: releaseQualityHeight(candidate),
                  currentQualityHeight: currentQualityHeight,
                  sameQuality: sameQuality,
                ),
          );
          for (final streamClass in classOrder) {
            final opened = switch (streamClass) {
              PlayerFailoverClass.directWeb => await _switchToNextDirectStream(
                position,
                expectedSourceGeneration: failoverGeneration,
                candidates: directCandidates,
                failoverReason: reason,
                notify: notify,
                deviceKey: profile.key,
              ),
              PlayerFailoverClass.debrid =>
                playerFailoverClassIsAvailable(
                      streamClass,
                      debridAvailable: terminalFailure == null,
                    )
                    ? await tryReleaseCandidates(releaseCandidates)
                    : false,
            };
            if (opened) return;
            if (!failoverIsActive()) return;
          }
        }
      }
      if (failoverIsActive()) {
        final message =
            terminalFailure?.toString() ??
            'Every compatible stream failed. $reason';
        // Keep the provider and player history local. The failed session
        // outcome below reports the terminal incident once, with its reason.
        if (_currentStream.providerId case final providerId?) {
          await _database.recordProviderFailure(
            providerId,
            message,
            reportIncident: false,
          );
        } else {
          final device = await AndroidTvBridge.instance.getDeviceProfile();
          await _database.recordPlayerFailure(device.key, _engineKey);
        }
        await _database.recordDiagnosticEvent(
          category: 'player-$_engineKey',
          message: message,
          reportIncident: false,
        );
        _recordDiagnosticOutcome(
          PlaybackDiagnosticOutcome.failed,
          reasonCode: terminalFailure == null
              ? 'all_fallbacks_failed'
              : playbackDiagnosticFailureReasonCode(terminalFailure),
        );
        _showPlaybackError(message);
      }
    } finally {
      _failingOver = false;
    }
  }

  Future<bool> _switchToNextDirectStream(
    Duration position, {
    required int expectedSourceGeneration,
    Iterable<PlaybackStreamOption>? candidates,
    Object? failoverReason,
    bool notify = true,
    required String deviceKey,
  }) async {
    bool failoverIsActive() =>
        mounted &&
        !_engineHandoffInProgress &&
        playerFailoverGenerationIsActive(
          expectedGeneration: expectedSourceGeneration,
          activeGeneration: _sourceSelectionGeneration,
          manualSourceSelectionInProgress: _manualSourceSelectionInProgress,
        );

    if (!failoverIsActive()) {
      return false;
    }
    if (_currentStream.isWebStream) {
      _failedDirectStreamKeys.add(
        playbackStreamReadyAttemptKey(
          _currentStream,
          fallbackProviderId: _currentRelease.sourceId,
          release: _currentRelease,
        ),
      );
    }
    final opened = await openFirstViablePlayerCandidate(
      candidates: candidates ?? _remainingDirectFailoverCandidates(),
      resumePosition: position,
      isActive: failoverIsActive,
      attempt: (candidate, resumePosition) async {
        _failedDirectStreamKeys.add(playbackStreamOptionAttemptKey(candidate));
        final previousSource = _source;
        final previousRelease = _currentRelease;
        final previousStream = _currentStream;
        final previousPreferences = _seriesPreferences;
        final previousAudioSelected = _preferredAudioSelected;
        final previousSubtitleSelected = _preferredSubtitleSelected;
        final previousSoftwareFallbackUsed = _softwareFallbackUsed;
        final previousDecoderMode = _decoderMode;
        final previousVideoFrameSeen = _videoFrameSeen;
        PlaybackStreamOption? preparedOption;
        try {
          final option = await _preflightDirectStream(candidate, silent: true);
          preparedOption = option;
          if (!failoverIsActive()) {
            await option?.stream.playbackLease?.close();
            return false;
          }
          if (option == null) return false;
          if (validatedRedirectWasAlreadyAttempted(
            requested: candidate,
            validated: option,
            attemptedStreamKeys: _failedDirectStreamKeys,
          )) {
            await option.stream.playbackLease?.close();
            return false;
          }
          if (!failoverIsActive()) {
            await option.stream.playbackLease?.close();
            return false;
          }
          _failedDirectStreamKeys.add(playbackStreamOptionAttemptKey(option));
          _currentStream = option.stream;
          _currentRelease = option.release;
          _source = option.stream.uri.toString();
          _applyCaptionDefaultForRelease(option.release);
          _preferredAudioSelected = false;
          _preferredSubtitleSelected = false;
          _softwareFallbackUsed = false;
          _decoderMode = releaseRequiresSoftwareDecoder(option.release)
              ? PlaybackDecoderMode.software
              : PlaybackDecoderMode.hardwareSafe;
          _softwareFallbackUsed = _decoderMode == PlaybackDecoderMode.software;
          _videoFrameSeen = false;
          _recordDiagnosticSourceSelected(automatic: true);
          _recordDiagnosticDecoderSelected(
            automatic: true,
            reasonCode: 'source_fallback',
          );
          final opened = await _openMedia(
            resume: resumePosition,
            propagateFailure: true,
            requireDecodedVideo: true,
          );
          if (!opened ||
              !failoverIsActive() ||
              !identical(_currentStream, option.stream)) {
            await option.stream.playbackLease?.close();
            preparedOption = null;
            if (failoverIsActive() &&
                identical(_currentStream, option.stream)) {
              _source = previousSource;
              _currentRelease = previousRelease;
              _currentStream = previousStream;
              _seriesPreferences = previousPreferences;
              _preferredAudioSelected = previousAudioSelected;
              _preferredSubtitleSelected = previousSubtitleSelected;
              _softwareFallbackUsed = previousSoftwareFallbackUsed;
              _decoderMode = previousDecoderMode;
              _videoFrameSeen = previousVideoFrameSeen;
            }
            return false;
          }
          if (!failoverIsActive()) {
            await option.stream.playbackLease?.close();
            return false;
          }
          await widget.onStreamAdopted(option.stream, option.release);
          if (!failoverIsActive()) return false;
          _invalidateNextEpisodePreparation();
          _resetSkipSegmentsForSourceChange();
          preparedOption = null;
          setState(() => _playbackError = null);
          if (notify) {
            _showAutomaticFailoverNotice(
              failoverReason,
              option.stream,
              option.release,
            );
          }
          return true;
        } catch (error) {
          final attemptStream = preparedOption?.stream;
          final attemptStillOwnsState = attemptStream == null
              ? identical(_currentStream, previousStream)
              : identical(_currentStream, attemptStream);
          await attemptStream?.playbackLease?.close();
          if (!failoverIsActive()) return false;
          if (!attemptStillOwnsState) return false;
          _source = previousSource;
          _currentRelease = previousRelease;
          _currentStream = previousStream;
          _seriesPreferences = previousPreferences;
          _preferredAudioSelected = previousAudioSelected;
          _preferredSubtitleSelected = previousSubtitleSelected;
          _softwareFallbackUsed = previousSoftwareFallbackUsed;
          _decoderMode = previousDecoderMode;
          _videoFrameSeen = previousVideoFrameSeen;
          await _recordStreamFailureBestEffort(
            deviceKey: deviceKey,
            infoHash: candidate.release.infoHash,
            reason: error,
          );
          rethrow;
        }
      },
    );
    return opened != null;
  }

  Future<void> _waitForInFlightDirectDiscovery() async {
    if (_remainingDirectFailoverCandidates().isNotEmpty) {
      return;
    }
    await _startWebSourceDiscovery();
    if (!mounted || _engineHandoffInProgress) return;
    await waitForPlayerFailoverCandidates(
      snapshot: _remainingDirectFailoverCandidates,
      isActive: () => mounted && !_engineHandoffInProgress,
    );
  }

  List<ReleaseCandidate> _remainingReleaseFailoverCandidates({
    bool preferCompatibleStream = false,
    TvDeviceProfile? device,
  }) {
    final candidates = widget.launch.alternatives
        .where(
          (candidate) =>
              !_attemptedReleaseAlternatives.contains(candidate) &&
              !assessEpisodeIdentityLabel(
                label: candidate.releaseName,
                requestedEpisode: widget.launch.episode.episode,
                requestedSeason: catalogSeasonNumber(widget.launch.episode),
              ).isMismatch,
        )
        .toList();
    return rankAutomaticPlayerFailoverCandidates(
      candidates: candidates,
      audioRank: (candidate) =>
          releaseAudioPreferenceRank(candidate, _effectiveAudioPreference),
      qualityRank: (candidate) => automaticQualityAffinityRank(
        releaseQualityHeight(candidate),
        preferCompatibleStream ? 1080 : releaseQualityHeight(_currentRelease),
      ),
      affinityRank: _releaseFailoverAffinity,
      compatibilityRank: preferCompatibleStream
          ? (candidate) =>
                tvPlaybackCompatibilityScore(candidate, device: device)
          : null,
    );
  }

  List<PlaybackStreamOption> _remainingDirectFailoverCandidates({
    bool preferCompatibleStream = false,
    TvDeviceProfile? device,
  }) {
    final candidates = _directStreamOptions
        .where(
          (option) =>
              option.stream.isWebStream &&
              !_failedDirectStreamKeys.contains(
                playbackStreamOptionAttemptKey(option),
              ),
        )
        .toList();
    final currentProvider = _currentStream.providerId?.trim().toLowerCase();
    int affinityRank(PlaybackStreamOption option) {
      final provider = option.stream.providerId?.trim().toLowerCase();
      final providerRank =
          provider != null && provider.isNotEmpty && provider == currentProvider
          ? 0
          : 1;
      return (providerRank * 4) + _releaseFailoverAffinity(option.release);
    }

    return rankAutomaticPlayerFailoverCandidates(
      candidates: candidates,
      audioRank: (option) =>
          releaseAudioPreferenceRank(option.release, _effectiveAudioPreference),
      qualityRank: (option) => automaticQualityAffinityRank(
        releaseQualityHeight(option.release),
        preferCompatibleStream ? 1080 : releaseQualityHeight(_currentRelease),
      ),
      affinityRank: affinityRank,
      compatibilityRank: preferCompatibleStream
          ? (option) =>
                tvPlaybackCompatibilityScore(option.release, device: device)
          : null,
    );
  }

  int _releaseFailoverAffinity(ReleaseCandidate candidate) {
    final currentProvider = _currentRelease.provider?.trim().toLowerCase();
    final candidateProvider = candidate.provider?.trim().toLowerCase();
    final sameProvider =
        currentProvider != null &&
        currentProvider.isNotEmpty &&
        candidateProvider == currentProvider;
    final sameSource =
        _currentRelease.sourceId.trim().toLowerCase() ==
        candidate.sourceId.trim().toLowerCase();
    final currentAuthor = releaseGroupKey(_currentRelease.releaseName);
    final sameAuthor =
        currentAuthor != null &&
        releaseGroupKey(candidate.releaseName) == currentAuthor;
    if ((sameProvider || sameSource) && sameAuthor) return 0;
    if (sameProvider || sameSource) return 1;
    if (sameAuthor) return 2;
    return 3;
  }

  Future<void> _retryCurrentStream({bool? play}) async {
    if (!mounted ||
        _retryInProgress ||
        !_canApplyTrackSelection ||
        _blockGuestLocalControl()) {
      return;
    }
    _retryInProgress = true;
    final position = _effectiveHandoffPosition();
    if (mounted) setState(() => _playbackError = null);
    unawaited(
      _playbackDiagnostics.fallbackAttempted(
        fallbackKind: PlaybackDiagnosticFallbackKind.retry,
        sourceKind: _diagnosticSourceKind,
        decoder: _diagnosticDecoder,
        codec: _player.state.track.video.codec,
        reasonCode: 'user_retry',
        attempt: ++_diagnosticFallbackAttempt,
      ),
    );
    try {
      final opened = await _openMedia(
        resume: position,
        propagateFailure: true,
        requireDecodedVideo: _animeFeaturesEnabled,
        play: play,
      );
      if (opened) {
        _showTrackMessage(
          _lastResumeSeekSucceeded
              ? _tr("Stream restarted")
              : _tr("Could not restore the saved position"),
        );
        _showControls(focusControls: true);
      }
    } catch (error) {
      _showPlaybackError(error.toString());
    } finally {
      _retryInProgress = false;
    }
  }

  Future<void> _returnToStreamPicker() async {
    final navigator = Navigator.of(context);
    final position = _effectiveHandoffPosition();
    _pendingHandoffPosition = position;
    if (!await _prepareForEngineHandoff(position)) return;
    await _popPlayerRouteAfterHandoff(navigator);
  }

  bool _handleLibraryStartupFailure(
    Object error, {
    bool allowAfterStartup = false,
  }) {
    final session = widget.libraryPlayback;
    if (session == null) return false;
    if (_libraryStartupFailureExitScheduled) return true;
    final failure = classifyLibraryPlaybackStartupFailure(error);
    if (failure == null) return false;

    // A decoder error immediately after a saved-position seek is still a
    // startup failure. Compare against the request's resume point rather than
    // absolute media time so a resumed episode can use the server fallback.
    final startupBoundary =
        session.request.initialPosition + const Duration(seconds: 10);
    if (!allowAfterStartup &&
        _reportedPlaybackSuccess &&
        _player.state.position > startupBoundary) {
      return false;
    }

    _libraryStartupFailureExitScheduled = true;
    session.markFailed(failure);
    final diagnosticReasonCode = playbackDiagnosticFailureReasonCode(error);
    unawaited(
      _playbackDiagnostics.fallbackAttempted(
        fallbackKind: PlaybackDiagnosticFallbackKind.libraryCompatibility,
        sourceKind: _diagnosticSourceKind,
        decoder: _diagnosticDecoder,
        codec: _player.state.track.video.codec,
        reasonCode: diagnosticReasonCode,
        attempt: ++_diagnosticFallbackAttempt,
      ),
    );
    _recordDiagnosticOutcome(
      PlaybackDiagnosticOutcome.failed,
      reasonCode: diagnosticReasonCode,
    );
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-$_engineKey',
        severity: 'error',
        message: 'Private library playback could not start',
        details: {'failureKind': failure.diagnosticCode},
      ),
    );
    unawaited(_returnToStreamPicker());
    return true;
  }

  void _showLibraryRuntimeError() {
    if (!mounted || _engineHandoffInProgress) return;
    _recordDiagnosticOutcome(
      PlaybackDiagnosticOutcome.failed,
      reasonCode: 'library_runtime',
    );
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-$_engineKey',
        severity: 'error',
        message: 'Private library playback stopped after startup',
        details: const {'failureKind': 'runtime'},
      ),
    );
    _showPlaybackError(
      'Your private media stream stopped unexpectedly. '
      'Retry it or choose another source.',
    );
  }

  Future<void> _popPlayerRouteAfterHandoff(NavigatorState navigator) async {
    if (!mounted || _routePopScheduled || !_playerReleasedForHandoff) return;
    ref
        .read(watchPartyControllerProvider.notifier)
        .hostStartedBrowsing(_watchPartyPlayback);
    final route = ModalRoute.of(context);
    if (route == null) return;
    final router = GoRouter.maybeOf(context);
    final mediaId = _catalogAnilistMediaId;
    final fallbackLocation = widget.libraryPlayback != null
        ? '/settings/local-media'
        : mediaId != null && mediaId > 0
        ? '/anime/$mediaId'
        : '/';
    _routePopScheduled = true;
    setState(() => _allowExit = true);
    _recordPlayerTeardownStage('route_exit_started');
    final result = await exitReleasedPlayerRoute(
      releaseCompleted: _playerReleasedForHandoff,
      route: route,
      navigator: navigator,
      router: router,
      fallbackLocation: fallbackLocation,
    );
    final exited =
        result != ReleasedPlayerRouteExit.unsafe &&
        result != ReleasedPlayerRouteExit.blocked;
    _recordPlayerTeardownStage('route_exit_completed', completed: exited);
    if (exited || !mounted) return;
    // A no-op/failed navigation must not permanently latch Closing player.
    // The engine remains released; Retry exits the route without reopening it.
    setState(() {
      _routePopScheduled = false;
      _handoffReleaseFailed = true;
    });
  }

  Future<void> _recordEngineSuccess() async {
    if (_currentStream.providerId case final providerId?) {
      await _database.recordProviderSuccess(providerId);
      return;
    }
    final device = await AndroidTvBridge.instance.getDeviceProfile();
    await _database.recordPlayerSuccess(device.key, _engineKey);
  }

  Future<void> _detachAndroidVideoOutputBeforeRelease() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final controller = _controller;
    if (controller == null) return;

    try {
      final platformController = await controller.platform.future;
      if (platformController is! AndroidVideoController) return;

      // SurfaceProducer sends an asynchronous wid=0 update when Flutter
      // unmounts the Texture. AndroidVideoController's listener seeks after
      // applying that update, so allowing it to run after Player.dispose()
      // produces "[Player] has been disposed". Stop future producers first,
      // detach while the Player is alive, then use the controller's own lock
      // as the completion barrier for every listener already in flight.
      platformController.wid.removeListener(platformController.widListener);
      await platformController.videoParamsSubscription?.cancel();
      platformController.videoParamsSubscription = null;
      platformController.wid.value = 0;
      await platformController.widListener();
    } catch (_) {
      // Decoder release remains authoritative if an already-broken video
      // output cannot finish its best-effort surface detach.
    }
  }

  Future<bool> _prepareForEngineHandoff(Duration position) async {
    if (_playerReleasedForHandoff && _nativePlaybackStateClearedForHandoff) {
      return mounted;
    }
    if (_handoffAttemptActive) return false;
    _startupPlay.cancel();
    _playbackPerformance.endAttempt();
    _performanceOpenAttempt = null;
    _handoffAttemptActive = true;
    _handoffReleaseFailed = false;
    _pendingHandoffPosition ??= position;
    _engineHandoffInProgress = true;
    _queuedSeekTarget = null;
    _recordPlayerTeardownStage('cleanup_started');
    // Stop party commands/samples before draining and releasing the decoder.
    // The room stays active; only this exiting engine is detached.
    _watchPartyPlayback.unbindEngine(_watchPartyHandle);
    _hiddenHudDpadSeek.cancel();
    _controlsTimer?.cancel();
    _videoWatchdog?.cancel();
    _performanceWatchdog?.cancel();
    if (mounted) {
      setState(() {
        _controlsVisible = false;
        _trackMessage = null;
      });
    }

    final commandsDrained = await runBestEffortPlayerCleanup(() async {
      // Remove the texture from the widget tree before stopping libmpv.
      // Starting another native engine while mpv still owns its Surface/audio
      // session can terminate the process on resource-constrained TV firmware.
      await WidgetsBinding.instance.endOfFrame;
      await _waitForPlayerMutations().timeout(_playerMutationReleaseTimeout);
      _videoWatchdog?.cancel();
      _performanceWatchdog?.cancel();
      _queuedSeekTarget = null;
      await _waitForSeekDrain();
      final skipSeek = _skipSeekOperation;
      if (skipSeek != null) await skipSeek;
    }, timeout: _playerMutationReleaseTimeout);
    _recordPlayerTeardownStage('commands_drained', completed: commandsDrained);
    await runBestEffortPlayerCleanup(() async {
      await _persistPlayback(position, force: true);
    }, timeout: _playerPersistenceCleanupTimeout);
    await runBestEffortPlayerCleanup(() async {
      await _saveSeriesPreferences();
    }, timeout: _playerPersistenceCleanupTimeout);
    Future<void> cancelBestEffort(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        // Stream callbacks guard on _engineHandoffInProgress. Cancel every
        // remaining subscription even when one stream cleanup fails.
      }
    }

    try {
      // Start every cancellation before applying one collective deadline. A
      // broken subscription can neither skip its siblings nor indefinitely
      // delay the authoritative native decoder release below.
      await Future.wait<void>([
        cancelBestEffort(() async {
          await _progressSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _durationSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _tracksSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _errorSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _completedSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _videoParamsSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _playingSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _bufferingSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _mediaActionSubscription?.cancel();
        }),
        cancelBestEffort(() async {
          await _sourceDiscoverySubscription?.cancel();
        }),
      ]).timeout(_playerSubscriptionCancelTimeout);
    } catch (_) {
      // Every callback is already gated by _engineHandoffInProgress. Let any
      // pathological cancellation finish in the background while ownership
      // teardown continues.
    }
    Future<void> releasePlayer() async {
      final stopped = await runBestEffortPlayerCleanup(() async {
        await _player.stop();
      }, timeout: _playerStopReleaseTimeout);
      _recordPlayerTeardownStage('stop_finished', completed: stopped);
      // Media3 stop is queued behind prior commands. A stuck guest seek must
      // not prevent reaching dispose, which bypasses that queue and remains
      // the only authority on whether the decoder really relinquished itself.
      await _detachAndroidVideoOutputBeforeRelease();
      _recordPlayerTeardownStage('native_release_started');
      await _player.dispose();
      _recordPlayerTeardownStage('native_release_completed', completed: true);
      _playerReleasedForHandoff = true;
    }

    final released = await _handoffRelease.release(releasePlayer);
    if (!released) {
      _handoffAttemptActive = false;
      _handoffReleaseFailed = true;
      final reasonCode = playerReleaseFailureCode(_handoffRelease.lastFailure);
      _recordPlayerReleaseDiagnostic(status: 'failed');
      if (mounted) {
        setState(() {
          _trackMessage =
              reasonCode == 'media3_release_pending' ||
                  (_usesMedia3 && reasonCode == 'timeout')
              ? _tr(
                  'Media3 cleanup is taking longer than expected. Wait a moment and press Exit to retry; restart TetoTV if it continues.',
                )
              : _tr(
                  'Could not release the player safely. Press Exit to retry.',
                );
        });
      }
      return false;
    }
    final media3Release = _player is Media3PlatformPlayer
        ? (_player as Media3PlatformPlayer).releaseDiagnostic
        : const <String, Object?>{};
    if (media3Release['status'] == 'completed_after_wait') {
      _recordPlayerReleaseDiagnostic(status: 'completed_after_wait');
    }
    final mediaSessionCleared = await runBestEffortPlayerCleanup(() async {
      await AndroidTvBridge.instance.clearMediaSession();
    }, timeout: _playerPlatformCleanupTimeout);
    final frameRateCleared = await runBestEffortPlayerCleanup(() async {
      await AndroidTvBridge.instance.clearPreferredFrameRate();
    }, timeout: _playerPlatformCleanupTimeout);
    _recordPlayerTeardownStage(
      'platform_cleanup_completed',
      completed: mediaSessionCleared && frameRateCleared,
    );
    _nativePlaybackStateClearedForHandoff = true;
    _handoffAttemptActive = false;
    return mounted;
  }

  void _recordPlayerTeardownStage(String stage, {bool? completed}) {
    const stages = {
      'cleanup_started',
      'commands_drained',
      'stop_finished',
      'native_release_started',
      'native_release_completed',
      'platform_cleanup_completed',
      'route_exit_started',
      'route_exit_completed',
    };
    if (!stages.contains(stage)) return;
    final crashPhase = switch (stage) {
      'cleanup_started' => PlayerCrashPhase.closing,
      'native_release_started' => PlayerCrashPhase.nativeReleaseStarted,
      'native_release_completed' => PlayerCrashPhase.nativeReleaseCompleted,
      _ => null,
    };
    if (crashPhase != null) {
      unawaited(
        AndroidTvBridge.instance.recordPlayerCrashPhase(
          media3: _usesMedia3,
          phase: crashPhase,
        ),
      );
    }
    unawaited(
      _database
          .recordDiagnosticEvent(
            category: 'player-release',
            severity: completed == false ? 'warning' : 'info',
            message: 'Player teardown lifecycle stage',
            details: {
              'stage': stage,
              'engine': _engineKey,
              'status': completed == null
                  ? 'started'
                  : completed
                  ? 'completed'
                  : 'incomplete',
            },
          )
          .catchError((_) {}),
    );
  }

  void _recordPlayerReleaseDiagnostic({
    required String status,
    Object? failure,
  }) {
    final cause =
        failure ?? (status == 'failed' ? _handoffRelease.lastFailure : null);
    final releaseDetails = _player is Media3PlatformPlayer
        ? (_player as Media3PlatformPlayer).releaseDiagnostic
        : const <String, Object?>{};
    final recordedReasonCode = releaseDetails['reason_code'];
    final reasonCode = cause == null && recordedReasonCode is String
        ? recordedReasonCode
        : playerReleaseFailureCode(cause);
    final diagnosticFailure = PlayerReleaseDiagnosticFailure(
      engine: _engineKey,
      reasonCode: reasonCode,
    );
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-release',
        severity: status == 'failed' ? 'error' : 'warning',
        message: status == 'failed'
            ? 'Player teardown did not complete'
            : 'Player teardown completed after a bounded wait',
        details: <String, Object?>{
          'stage': 'release_waiting',
          'status': status,
          'engine': _engineKey,
          'reason_code': reasonCode,
          'attempt_count': _handoffRelease.attemptCount.clamp(0, 8),
          if (releaseDetails['wait_elapsed_ms'] is int)
            'wait_elapsed_ms': releaseDetails['wait_elapsed_ms'],
          if (releaseDetails['timeout_ms'] is int)
            'timeout_ms': releaseDetails['timeout_ms'],
          if (releaseDetails['playback_thread_alive'] is bool)
            'playback_thread_alive': releaseDetails['playback_thread_alive'],
          if (_usesMedia3) 'surface_view': _media3SurfaceViewEnabled,
        },
      ),
    );
    if (status == 'failed') {
      unawaited(
        AndroidTvBridge.instance.recordPlayerCrashPhase(
          media3: _usesMedia3,
          phase: PlayerCrashPhase.releaseFailed,
        ),
      );
      // This is caught application damage rather than a process crash. Submit
      // it through the loaded, user-disableable handled-error channel so a
      // future customer report includes the otherwise invisible failure.
      unawaited(
        recordAnonymousHandledError(
          area: AnonymousErrorArea.playback,
          error: diagnosticFailure,
          stack: _handoffRelease.lastFailureStackTrace,
        ),
      );
    }
  }

  void _showAutomaticFailoverNotice(
    Object? reason,
    StreamReady stream,
    ReleaseCandidate release,
  ) {
    showPlayerFailoverNotice(
      context,
      gate: _failoverNoticeGate,
      destination: playerFailoverDestination(
        isWebStream: stream.isWebStream,
        providerName: stream.providerName ?? release.provider,
        quality: release.quality,
      ),
      reason: reason,
    );
  }

  NextEpisodePreparationRequest _nextEpisodePreparationRequest() {
    if (widget.libraryPlayback != null) {
      return NextEpisodePreparationRequest.catalogLinkedLibrary(
        episode: widget.launch.episode,
        seriesPreferences: _seriesPreferences,
        debridService: widget.debridService,
        requestedAudio: widget.libraryPlayback!.request.requestedAudio,
        preferredOrigin:
            switch (widget.libraryPlayback!.request.sourceProviderId) {
              'library-device' => LibraryEpisodeOrigin.device,
              'library-jellyfin' => LibraryEpisodeOrigin.jellyfin,
              'library-plex' => LibraryEpisodeOrigin.plex,
              _ => null,
            },
      );
    }
    return NextEpisodePreparationRequest(
      currentLaunch: PlaybackLaunch(
        stream: _currentStream,
        episode: widget.launch.episode,
        selectedRelease: _currentRelease,
        requestedAudio: _requestedAudio,
        alternatives: widget.launch.alternatives,
        directAlternatives: _directStreamOptions,
      ),
      seriesPreferences: _seriesPreferences,
      debridService: widget.debridService,
    );
  }

  void _maybePrewarmNextEpisode({
    required Duration position,
    required Duration duration,
  }) {
    if (!mounted ||
        !_catalogEpisodeFeaturesEnabled ||
        _guestControlsLocked ||
        _engineHandoffInProgress ||
        _currentStream.isDirectTorrent ||
        _catalogEpisodeNumber == null ||
        !shouldPrepareNextEpisode(position: position, duration: duration)) {
      return;
    }
    if (_prewarmed) {
      if (_nextEpisodePreparation.hasReady(_nextEpisodePreparationRequest())) {
        return;
      }
      _prewarmed = false;
      _prewarmRetry.resetGeneration();
    }
    if (_prewarming || !_prewarmRetry.canAttempt(DateTime.now())) return;
    unawaited(_prewarmNextEpisode());
  }

  void _invalidateNextEpisodePreparation() {
    _prewarmRetry.resetGeneration();
    _prewarming = false;
    _prewarmed = false;
    _maybePrewarmNextEpisode(
      position: _player.state.position,
      duration: _player.state.duration,
    );
  }

  Future<void> _prewarmNextEpisode() async {
    if (!mounted ||
        !_catalogEpisodeFeaturesEnabled ||
        _guestControlsLocked ||
        _engineHandoffInProgress ||
        _prewarming ||
        _prewarmed ||
        _catalogEpisodeNumber == null) {
      return;
    }
    final generation = _prewarmRetry.generation;
    _prewarming = true;
    final preparation = ref.read(nextEpisodePreparationControllerProvider);
    try {
      final outcome = await preparation.warmWithOutcome(
        _nextEpisodePreparationRequest(),
      );
      final prepared = outcome.prepared;
      if (!mounted ||
          _engineHandoffInProgress ||
          !_prewarmRetry.isCurrent(generation)) {
        return;
      }
      _prewarmed = prepared != null;
      if (prepared == null) {
        if (outcome.isTerminal) {
          _prewarmRetry.recordTerminal(generation);
        } else {
          _prewarmRetry.recordFailure(generation, DateTime.now());
        }
      } else {
        _prewarmRetry.recordSuccess(generation);
      }
    } catch (_) {
      // Prewarming is intentionally invisible and never blocks playback.
      if (mounted && _prewarmRetry.isCurrent(generation)) {
        _prewarmRetry.recordFailure(generation, DateTime.now());
      }
    } finally {
      if (mounted && _prewarmRetry.isCurrent(generation)) {
        _prewarming = false;
      }
    }
  }

  Future<void> _saveSeriesPreferences() async {
    final mediaId = _catalogAnilistMediaId;
    if (mediaId == null || !_seriesPreferencesReady) return;
    final audio = _player.state.track.audio;
    // Some dual-audio containers label a stream (for example, "English
    // Dub") without setting its ISO language field. Persist the normalized
    // title in that case so the next episode does not silently fall back to
    // the previous Japanese preference.
    final audioLanguage = persistedPlayerAudioLanguage(
      storedLanguage: _seriesPreferences.audioLanguage,
      audioPreferenceSet: _seriesPreferences.audioPreferenceSet,
      observedLanguage: audio.language,
      observedTitle: audio.title,
    );
    _seriesPreferences = _seriesPreferences.copyWith(
      audioLanguage: audioLanguage,
      // Retain the legacy field for old databases without creating new
      // per-series appearance overrides that conflict with Caption Studio.
      subtitleSize: _seriesPreferences.subtitleSize,
      subtitlePosition: _subtitlePosition,
      subtitleDelayMs: _subtitleDelayMs,
      audioDelayMs: _audioDelayMs,
      decoder: _usesMedia3
          ? _seriesPreferences.decoder
          : switch (_decoderMode) {
              PlaybackDecoderMode.hardwareDirect => 'hardware-direct',
              PlaybackDecoderMode.software => 'software',
              _ => 'hardware-safe',
            },
      videoFit: switch (_videoFit) {
        BoxFit.cover => 'cover',
        BoxFit.fill => 'fill',
        _ => 'contain',
      },
      highContrastSubtitles: _highContrastSubtitles,
    );
    if (_animeFeaturesEnabled) {
      final releaseGroup = releaseGroupKey(_currentRelease.releaseName);
      _seriesPreferences = _seriesPreferences.copyWith(
        preferredReleaseProvider: _currentRelease.provider,
        clearPreferredReleaseProvider: _currentRelease.provider == null,
        preferredReleaseGroup: releaseGroup,
        clearPreferredReleaseGroup: releaseGroup == null,
      );
    }
    await _database.saveSeriesPreferences(mediaId, _seriesPreferences);
  }

  Future<void> _saveDecoderPreference() async {
    if (_usesMedia3) return;
    final mediaId = _catalogAnilistMediaId;
    if (mediaId == null) return;
    _seriesPreferences = _seriesPreferences.copyWith(
      decoder: switch (_decoderMode) {
        PlaybackDecoderMode.hardwareDirect => 'hardware-direct',
        PlaybackDecoderMode.software => 'software',
        _ => 'hardware-safe',
      },
    );
    await _database.saveSeriesPreferences(mediaId, _seriesPreferences);
  }

  Future<void> _offerNextEpisode() async {
    if (_blockGuestLocalControl(notify: false)) return;
    if (!_catalogEpisodeFeaturesEnabled) return;
    if (!mounted ||
        _catalogEpisodeNumber == null ||
        _catalogAnilistMediaId == null) {
      return;
    }
    try {
      await _persistPlayback(_player.state.duration, force: true);
    } catch (_) {
      // Completion still needs to remain usable when checkpoint storage or the
      // platform watch-next provider is temporarily unavailable.
    }
    if (!mounted || _engineHandoffInProgress) return;
    if (!_seriesPreferences.autoplayNextEpisode) return;
    await _playNextEpisode();
  }

  void _startVideoWatchdog() {
    _videoWatchdog?.cancel();
    if (_playbackError != null) return;
    _watchdogAttempts = 0;
    // Party participants intentionally hold a verified stream paused until
    // every device is ready. A paused stream cannot produce a decoded frame.
    if (_watchPartyActive && !_player.state.playing) return;
    _scheduleVideoWatchdogCheck();
  }

  void _scheduleVideoWatchdogCheck() {
    _videoWatchdog = Timer(const Duration(seconds: 8), () {
      if (!mounted ||
          _playbackError != null ||
          _videoFrameSeen ||
          _changingDecoder) {
        return;
      }
      _watchdogAttempts++;
      if ((_player.state.buffering ||
              _player.state.position < const Duration(seconds: 2)) &&
          _watchdogAttempts < 4) {
        _scheduleVideoWatchdogCheck();
        return;
      }
      if (_usesMedia3 || _hasUntriedDirectStream || _softwareFallbackUsed) {
        if (_handleLibraryStartupFailure(
          'No video frames were rendered.',
          allowAfterStartup: true,
        )) {
          return;
        }
        unawaited(_tryNextStream('No video frames were rendered.'));
      } else {
        unawaited(
          _restartWithSoftwareDecoder('No video frames were rendered.'),
        );
      }
    });
  }

  Future<void> _restartWithSoftwareDecoder(Object reason) => _switchDecoder(
    PlaybackDecoderMode.software,
    automatic: true,
    reason: reason.toString(),
  );

  void _startPerformanceWatchdog() {
    _performanceWatchdog?.cancel();
    if (_playbackError != null) return;
    // This recovery heuristic was calibrated against MPV's cumulative VO
    // counter. Media3 still reports diagnostics, but must not inherit a
    // different engine's automatic software-decoder switching threshold.
    if (_usesMedia3) return;
    _smoothnessPolicy.reset();
    _performanceWatchdog = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_checkPlaybackPerformance()),
    );
  }

  Future<String?> _optionalNativeProperty(
    NativePlayer platform,
    String name,
  ) async {
    try {
      final value = await platform.getProperty(name);
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  Future<void> _inspectDecodedVideo(VideoParams params) async {
    if (_playbackError != null ||
        _checkingDecodedVideo ||
        _changingDecoder ||
        _decoderMode == PlaybackDecoderMode.software) {
      return;
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    _checkingDecodedVideo = true;
    try {
      final values = await Future.wait([
        _optionalNativeProperty(platform, 'current-tracks/video/codec'),
        _optionalNativeProperty(platform, 'current-tracks/video/codec-profile'),
        _optionalNativeProperty(platform, 'current-tracks/video/format-name'),
        _optionalNativeProperty(platform, 'video-dec-params/pixelformat'),
        _optionalNativeProperty(platform, 'hwdec-current'),
      ]);
      if (!mounted || _playbackError != null) return;
      final hardwareDecoder = values[4];
      if (hardwareDecoder == null || hardwareDecoder == 'no') return;
      if (isH264TenBitVideoProfile(
        codec: values[0] ?? _player.state.track.video.codec,
        profile: values[1],
        format: values[2],
        pixelFormat: values[3] ?? params.pixelformat,
        hardwarePixelFormat: params.hwPixelformat,
      )) {
        await _switchDecoder(
          PlaybackDecoderMode.software,
          automatic: true,
          reason: '10-bit H.264 detected; corrected video mode enabled',
        );
      }
    } finally {
      _checkingDecodedVideo = false;
    }
  }

  Future<void> _checkPlaybackPerformance() async {
    if (_playbackError != null ||
        _checkingPerformance ||
        _changingDecoder ||
        _failingOver ||
        _manualSourceSelectionInProgress ||
        _engineHandoffInProgress ||
        _playerReleasedForHandoff) {
      _smoothnessPolicy.reset();
      return;
    }
    if (!_player.state.playing ||
        _player.state.buffering ||
        !_performanceInForeground ||
        _performanceSeekDepth > 0 ||
        _seekDrainCompleter != null ||
        _queuedSeekTarget != null) {
      _smoothnessPolicy.reset();
      return;
    }
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final revision = _mediaOpenRevision;
    _checkingPerformance = true;
    try {
      final value = await platform
          .getProperty('frame-drop-count', waitForInitialization: false)
          .timeout(const Duration(milliseconds: 500));
      final fps = double.tryParse(
        await _optionalNativeProperty(
              platform,
              'container-fps',
            ).timeout(const Duration(milliseconds: 500)) ??
            '',
      );
      if (!mounted ||
          !_canApplyTrackSelection ||
          revision != _mediaOpenRevision ||
          _changingDecoder ||
          _failingOver ||
          _manualSourceSelectionInProgress) {
        return;
      }
      final degraded = _smoothnessPolicy.observe(
        tick: _smoothnessClock.elapsed,
        droppedFrames: int.tryParse(value),
        sourceFps: fps,
        playbackRate: _playbackRate,
        eligible:
            _player.state.playing &&
            !_player.state.buffering &&
            _performanceInForeground &&
            _performanceSeekDepth == 0 &&
            _seekDrainCompleter == null &&
            _queuedSeekTarget == null,
      );
      if (!degraded) return;
      const reason = 'This stream is dropping too many frames on this device.';
      // Rendering loss is not evidence that software decoding is faster.
      // Prefer another verified source, retaining position and audio intent.
      if (widget.libraryPlayback != null) {
        _handleLibraryStartupFailure(reason, allowAfterStartup: true);
        return;
      }
      await _tryNextStream(
        reason,
        diagnosticReasonCode: 'performance_degraded',
        preferCompatibleStream: true,
      );
    } catch (_) {
      // Frame statistics are optional across libmpv builds.
      _smoothnessPolicy.reset();
    } finally {
      _checkingPerformance = false;
    }
  }

  Future<void> _switchDecoder(
    PlaybackDecoderMode mode, {
    bool automatic = false,
    String? reason,
  }) => _trackPlayerMutation(
    () => _serializeMediaOpen(() async {
      if (_changingDecoder || mode == _decoderMode) return;
      final media3 = _media3Player;
      if (media3 != null) {
        await _switchMedia3Decoder(
          media3,
          mode,
          automatic: automatic,
          reason: reason,
        );
        return;
      }
      final diagnosticReasonCode = automatic
          ? playbackDiagnosticFailureReasonCode(reason)
          : 'user_decoder_change';
      if (automatic) {
        unawaited(
          _playbackDiagnostics.fallbackAttempted(
            fallbackKind: PlaybackDiagnosticFallbackKind.decoder,
            sourceKind: _diagnosticSourceKind,
            decoder: switch (mode) {
              PlaybackDecoderMode.hardwareSafe =>
                PlaybackDiagnosticDecoder.hardwareAdaptive,
              PlaybackDecoderMode.hardwareDirect =>
                PlaybackDiagnosticDecoder.hardwareDirect,
              PlaybackDecoderMode.software =>
                PlaybackDiagnosticDecoder.softwareCompatibility,
            },
            codec: _player.state.track.video.codec,
            reasonCode: diagnosticReasonCode,
            attempt: ++_diagnosticFallbackAttempt,
          ),
        );
      }
      _changingDecoder = true;
      _decoderMode = mode;
      _recordDiagnosticDecoderSelected(
        automatic: automatic,
        reasonCode: diagnosticReasonCode,
      );
      _softwareFallbackUsed = mode == PlaybackDecoderMode.software;
      _videoWatchdog?.cancel();
      final position = _effectiveHandoffPosition();
      final wasPlaying = _player.state.playing;
      final diagnosticOpenAttempt = ++_diagnosticStreamOpenAttempt;
      _playbackPerformance.endAttempt();
      _performanceOpenAttempt = null;
      final persistenceWasReady = _playbackPersistenceReady;
      _playbackPersistenceReady = false;
      try {
        _resetCompletionObservation(position);
        final platform = _player.platform;
        if (platform is NativePlayer) {
          await platform.setProperty('hwdec', hwdecForPlaybackMode(mode));
          await platform.setProperty('hwdec-software-fallback', '1');
          await _configureNativeAudioPreference(platform);
        }
        _preferredAudioSelected = false;
        _preferredSubtitleSelected = false;
        _videoFrameSeen = false;
        final expectedStream = _currentStream;
        final mediaRevision = await _openCurrentMedia(
          diagnosticAttempt: diagnosticOpenAttempt,
          play: automatic || wasPlaying,
          expectedStream: expectedStream,
          expectedSource: _source,
          expectedHeaders: Map<String, String>.of(_httpHeaders),
        );
        if (mediaRevision == null) return;
        _recordDiagnosticStreamOpenResult(
          attempt: diagnosticOpenAttempt,
          succeeded: true,
        );
        if (position > Duration.zero) await _restoreResumePosition(position);
        if (!playerMediaOpenCanCommit(
          expectedRevision: mediaRevision,
          activeRevision: _mediaOpenRevision,
          expectedStream: expectedStream,
          activeStream: _currentStream,
        )) {
          return;
        }
        await _applySubtitle(
          expectedMediaRevision: mediaRevision,
          expectedStream: expectedStream,
        );
        await _applyPlayerTuning();
        await _saveDecoderPreference();
        _startVideoWatchdog();
        _startPerformanceWatchdog();
        if (mounted) {
          setState(() => _playbackError = null);
          _showTrackMessage(
            automatic
                ? reason ??
                      'Video failed to start; software compatibility enabled'
                : _tr("{value1} enabled", {
                    'value1': playbackDecoderLabel(mode),
                  }),
          );
        }
      } catch (error) {
        final failureReasonCode = playbackDiagnosticFailureReasonCode(error);
        _recordDiagnosticStreamOpenResult(
          attempt: diagnosticOpenAttempt,
          succeeded: false,
          reasonCode: failureReasonCode,
        );
        if (automaticDecoderFailureNeedsLibraryRecovery(
              automatic: automatic,
              hasLibrarySession: widget.libraryPlayback != null,
              error: error,
            ) &&
            _handleLibraryStartupFailure(error)) {
          return;
        }
        _recordDiagnosticOutcome(
          PlaybackDiagnosticOutcome.failed,
          reasonCode: failureReasonCode,
        );
        _showPlaybackError(error.toString());
      } finally {
        if (persistenceWasReady) _playbackPersistenceReady = true;
        _changingDecoder = false;
      }
    }),
  );

  Future<void> _switchMedia3Decoder(
    Media3PlatformPlayer platform,
    PlaybackDecoderMode mode, {
    required bool automatic,
    String? reason,
  }) async {
    final expectedRevision = _mediaOpenRevision;
    final expectedStream = _currentStream;
    final position = _effectiveHandoffPosition();
    _changingDecoder = true;
    _media3DecoderSwitchError = null;
    try {
      final accepted = await requestMedia3DecoderChange(platform, mode);
      if (!_canApplyTrackSelection ||
          !playerMediaOpenCanCommit(
            expectedRevision: expectedRevision,
            activeRevision: _mediaOpenRevision,
            expectedStream: expectedStream,
            activeStream: _currentStream,
          )) {
        return;
      }
      final synchronousPlaybackError = _media3DecoderSwitchError;
      if (synchronousPlaybackError != null) {
        throw StateError(synchronousPlaybackError);
      }
      if (!accepted) {
        // Rejected before native mutation: keep the current selection, active
        // performance attempt, watchdog, captions and saved MPV preferences.
        _showTrackMessage(
          _tr(
            "That decoder is unavailable for this video in Media3 on this device. Your current decoder is unchanged.",
          ),
        );
        return;
      }

      // Native already recreated this same media item at its current position,
      // retaining play/pause intent, tracks, sidecars, speed and options. An
      // additional open would reset those selections and recreate it twice.
      _decoderMode = mode;
      _softwareFallbackUsed = mode == PlaybackDecoderMode.software;
      _recordDiagnosticDecoderSelected(
        automatic: automatic,
        reasonCode: automatic
            ? playbackDiagnosticFailureReasonCode(reason)
            : 'user_decoder_change',
      );
      _resetCompletionObservation(position);
      _videoFrameSeen =
          _player.state.videoParams.w != null &&
          _player.state.videoParams.h != null;
      final attempt = ++_diagnosticStreamOpenAttempt;
      _performanceOpenAttempt = attempt;
      _playbackPerformance.beginAttempt(
        attempt: attempt,
        sourceKind: _diagnosticSourceKind.wireValue,
        requestedDecoder: _diagnosticDecoder.wireValue,
      );
      _playbackPerformance.opened(videoParametersAvailable: _videoFrameSeen);
      _recordDiagnosticStreamOpenResult(attempt: attempt, succeeded: true);
      if (_videoFrameSeen) _recordDiagnosticWorkingOutcome();
      _changingDecoder = false;
      _startVideoWatchdog();
      _startPerformanceWatchdog();
      setState(() => _playbackError = null);
      _showTrackMessage(
        _tr("{value1} enabled", {'value1': playbackDecoderLabel(mode)}),
      );
    } catch (error) {
      if (!_canApplyTrackSelection) return;
      final reasonCode = playbackDiagnosticFailureReasonCode(error);
      if (automaticDecoderFailureNeedsLibraryRecovery(
            automatic: automatic,
            hasLibrarySession: widget.libraryPlayback != null,
            error: error,
          ) &&
          _handleLibraryStartupFailure(error)) {
        return;
      }
      _recordDiagnosticOutcome(
        PlaybackDiagnosticOutcome.failed,
        reasonCode: reasonCode,
      );
      _showPlaybackError(error.toString());
    } finally {
      _changingDecoder = false;
      _media3DecoderSwitchError = null;
    }
  }

  // Options and the failure panel share the same verified reopen transaction.
  // A healthy paused video stays paused; retrying a failed video requests play.
  Future<void> _retryPlayback() => _retryCurrentStream(
    play: _playbackError != null || _player.state.playing,
  );

  Stream<WebStreamSearchProgress> _webSourceSearch({bool refresh = false}) =>
      ref
          .read(webStreamAggregatorProvider)
          .watchSearchIncrementally(widget.launch.episode, refresh: refresh);

  Future<void> _startWebSourceDiscovery({bool restart = false}) async {
    if (!_animeFeaturesEnabled) return;
    if (!mounted || _engineHandoffInProgress) return;
    final webStreamsEnabled = ref
        .read(settingsPreferencesProvider)
        .webStreamsEnabled;
    final aggregator = ref.read(webStreamAggregatorProvider);
    final episode = widget.launch.episode;
    if (!webStreamsEnabled) return;
    if (_sourceDiscoverySubscription != null && !restart) return;
    await _sourceDiscoverySubscription?.cancel();
    if (!mounted || _engineHandoffInProgress) return;
    _sourceDiscoverySubscription = aggregator
        .watchSearchIncrementally(episode)
        .listen((progress) {
          if (!mounted || _engineHandoffInProgress) return;
          _mergeDirectStreamOptions(
            progress.aggregation.streams.map(playbackOptionForWebStream),
          );
        }, onError: (_) {});
  }

  void _mergeDirectStreamOptions(Iterable<PlaybackStreamOption> options) {
    final merged = mergePlaybackStreamOptions(
      _directStreamOptions,
      options.where(
        (option) => playbackEpisodeIdentityIsCompatible(
          episode: widget.launch.episode,
          stream: option.stream,
          release: option.release,
        ),
      ),
    );
    final before = _directStreamOptions
        .map(playbackStreamOptionAttemptKey)
        .join('\n');
    final after = merged.map(playbackStreamOptionAttemptKey).join('\n');
    if (before == after) return;
    setState(() => _directStreamOptions = merged);
  }

  Future<PlaybackStreamOption?> _preflightDirectStream(
    PlaybackStreamOption option, {
    bool silent = false,
  }) async {
    if (!mounted || _engineHandoffInProgress) return null;
    if (!option.stream.isWebStream) return option;
    if (!silent) {
      _showTrackMessage(
        _tr("Checking {value1}...", {
          'value1': playbackStreamOptionLabel(option),
        }),
      );
    }
    try {
      final validated = await const WebStreamValidator().validate(
        option.stream.uri,
        option.stream.headers,
        subtitleUri: option.stream.externalSubtitle,
        audioTracks: option.stream.pendingExternalAudioTracks
            .map(
              (track) => WebExternalAudioTrack(
                uri: track.uri,
                label: track.label,
                language: track.language,
                headers: track.headers,
              ),
            )
            .toList(growable: false),
      );
      if (!mounted || _engineHandoffInProgress) {
        await validated.session?.close();
        return null;
      }
      final validatedOption = PlaybackStreamOption(
        stream: StreamReady(
          uri: validated.uri,
          displayName: option.stream.displayName,
          headers: validated.headers,
          externalSubtitle: validated.subtitleUri,
          externalSubtitleLanguage: option.stream.externalSubtitleLanguage,
          mediaContentType: validated.contentType,
          subtitleContentType: validated.subtitleContentType,
          externalSubtitleRejected: validated.subtitleRejected,
          externalAudioTracks: validated.audioTracks,
          rejectedExternalAudioTrackCount: validated.rejectedAudioTrackCount,
          playbackLease: validated.session,
          providerId: option.stream.providerId,
          providerName: option.stream.providerName,
          providerEpisodeIdentity: option.stream.providerEpisodeIdentity,
          episodeFileNameHint: option.stream.episodeFileNameHint,
        ),
        release: option.release,
      );
      return validatedOption;
    } catch (error) {
      if (!mounted || _engineHandoffInProgress) return null;
      _failedDirectStreamKeys.add(playbackStreamOptionAttemptKey(option));
      if (!silent) {
        _showTrackMessage(
          'That source is unavailable: '
          "${error.toString().replaceFirst('FormatException: ', '')}",
        );
      }
      if (silent) rethrow;
      return null;
    }
  }

  Future<void> _openStreamSourcePicker() async {
    if (_blockGuestLocalControl()) return;
    _controlsTimer?.cancel();
    final selected = await _withHudAutoHideSuspended(
      () => showPlayerStreamSourcePicker(
        context: context,
        initialOptions: _directStreamOptions,
        selectedUri: _currentStream.uri,
        selectedStreamKey: playbackStreamReadyAttemptKey(
          _currentStream,
          fallbackProviderId: _currentRelease.sourceId,
          release: _currentRelease,
        ),
        onOptionsChanged: (options) {
          if (mounted) setState(() => _directStreamOptions = options);
        },
        discover:
            (_currentStream.isWebStream || _currentStream.isDirectTorrent) &&
                ref.read(settingsPreferencesProvider).webStreamsEnabled
            ? _webSourceSearch
            : null,
      ),
    );
    if (!mounted) return;
    if (_blockGuestLocalControl()) {
      _showControls(focusControls: true);
      return;
    }
    if (selected == null ||
        playbackStreamOptionAttemptKey(selected) ==
            playbackStreamReadyAttemptKey(
              _currentStream,
              fallbackProviderId: _currentRelease.sourceId,
              release: _currentRelease,
            )) {
      _showControls();
      return;
    }

    // Keep the current generation while validating the user's choice. If an
    // automatic failover starts during this await, let it finish (or fail)
    // before cancelling it; otherwise its unadopted candidate could be closed
    // while it is still the only restorable stream.
    final manualSelectionStartGeneration = _sourceSelectionGeneration;
    final option = await _preflightDirectStream(selected);
    if (!mounted ||
        manualSelectionStartGeneration != _sourceSelectionGeneration ||
        _failingOver) {
      await option?.stream.playbackLease?.close();
      return;
    }
    if (option == null) {
      _showControls();
      return;
    }
    // A deliberate source choice is authoritative. Invalidate automatic
    // failover only after preflight succeeds and no failover is in flight.
    _manualSourceSelectionInProgress = true;
    late final Duration resume;
    late final String previousSource;
    late final StreamReady previousStream;
    late final ReleaseCandidate previousRelease;
    late final SeriesPlaybackPreferences previousPreferences;
    late final List<PlaybackStreamOption> previousDirectStreamOptions;
    late final PlaybackDecoderMode previousDecoderMode;
    late final bool previousSoftwareFallbackUsed;
    late final bool previousVideoFrameSeen;
    try {
      final manualSourceGeneration = ++_sourceSelectionGeneration;
      resume = _effectiveHandoffPosition();
      previousSource = _source;
      previousStream = _currentStream;
      previousRelease = _currentRelease;
      previousPreferences = _seriesPreferences;
      previousDirectStreamOptions = _directStreamOptions;
      previousDecoderMode = _decoderMode;
      previousSoftwareFallbackUsed = _softwareFallbackUsed;
      previousVideoFrameSeen = _videoFrameSeen;
      final selectedProvider = playbackStreamOptionProviderIdentity(option);
      final previousProvider = playbackStreamOptionProviderIdentity(
        PlaybackStreamOption(stream: previousStream, release: previousRelease),
      );
      final selectedKey = playbackStreamOptionAttemptKey(selected);
      final previousKey = playbackStreamOptionAttemptKey(
        PlaybackStreamOption(stream: previousStream, release: previousRelease),
      );
      _failedDirectStreamKeys.clear();
      _currentStream = option.stream;
      _source = option.stream.uri.toString();
      _currentRelease = option.release;
      _applyCaptionDefaultForRelease(option.release);
      _directStreamOptions = mergePlaybackStreamOptions(
        [option],
        _directStreamOptions.where((candidate) {
          final provider = playbackStreamOptionProviderIdentity(candidate);
          final candidateKey = playbackStreamOptionAttemptKey(candidate);
          if (provider == selectedProvider && candidateKey == selectedKey) {
            return false;
          }
          if (provider == previousProvider && candidateKey == previousKey) {
            return false;
          }
          return true;
        }),
      );
      _preferredAudioSelected = false;
      _preferredSubtitleSelected = false;
      _softwareFallbackUsed = false;
      _decoderMode = releaseRequiresSoftwareDecoder(option.release)
          ? PlaybackDecoderMode.software
          : PlaybackDecoderMode.hardwareSafe;
      _softwareFallbackUsed = _decoderMode == PlaybackDecoderMode.software;
      _videoFrameSeen = false;
      unawaited(
        _playbackDiagnostics.fallbackAttempted(
          fallbackKind: PlaybackDiagnosticFallbackKind.source,
          sourceKind: _diagnosticSourceKind,
          decoder: _diagnosticDecoder,
          codec: _player.state.track.video.codec,
          reasonCode: 'manual_source_change',
          attempt: ++_diagnosticFallbackAttempt,
        ),
      );
      _recordDiagnosticSourceSelected(automatic: false);
      _recordDiagnosticDecoderSelected(
        automatic: true,
        reasonCode: 'manual_source_change',
      );
      if (mounted) setState(() => _playbackError = null);
      final opened = await _openMedia(
        resume: resume,
        propagateFailure: true,
        requireDecodedVideo: true,
      );
      if (!opened || !identical(_currentStream, option.stream)) {
        await option.stream.playbackLease?.close();
        if (mounted &&
            manualSourceGeneration == _sourceSelectionGeneration &&
            identical(_currentStream, option.stream)) {
          _source = previousSource;
          _currentStream = previousStream;
          _currentRelease = previousRelease;
          _seriesPreferences = previousPreferences;
          _directStreamOptions = previousDirectStreamOptions;
          _decoderMode = previousDecoderMode;
          _softwareFallbackUsed = previousSoftwareFallbackUsed;
          _videoFrameSeen = previousVideoFrameSeen;
        }
        return;
      }
      if (!mounted || _engineHandoffInProgress) {
        await option.stream.playbackLease?.close();
        return;
      }
      await widget.onStreamAdopted(option.stream, option.release);
      _invalidateNextEpisodePreparation();
      _resetSkipSegmentsForSourceChange();
      if (option.stream.externalSubtitleRejected) {
        _showTrackMessage(
          _tr("Playing without the unsafe or unsupported external subtitles."),
        );
      }
      _showTrackMessage(
        _tr("Playing {value1}", {'value1': playbackStreamOptionLabel(option)}),
      );
      _showControls();
    } catch (_) {
      if (!identical(_currentStream, option.stream)) {
        await option.stream.playbackLease?.close();
        return;
      }
      await option.stream.playbackLease?.close();
      _source = previousSource;
      _currentStream = previousStream;
      _currentRelease = previousRelease;
      _seriesPreferences = previousPreferences;
      _directStreamOptions = previousDirectStreamOptions;
      _decoderMode = previousDecoderMode;
      _softwareFallbackUsed = previousSoftwareFallbackUsed;
      _videoFrameSeen = previousVideoFrameSeen;
      if (mounted && !_engineHandoffInProgress) {
        final restored = await _openMedia(resume: resume);
        if (restored) {
          _showTrackMessage(
            _tr("That source could not start. Restored the previous stream."),
          );
        }
      }
      return;
    } finally {
      _manualSourceSelectionInProgress = false;
    }
  }

  // TODO: Remove after older persisted player-route labels are migrated.
  // ignore: unused_element
  static String _streamOptionLabel(PlaybackStreamOption option) {
    final quality = option.release.quality?.trim();
    final provider =
        option.stream.providerName ??
        option.release.provider ??
        option.release.sourceId;
    return [
      if (quality != null && quality.isNotEmpty) quality,
      provider,
    ].join(' • ');
  }

  Future<void> _openPlaybackMenu() async {
    if (_blockGuestLocalControl()) return;
    _controlsTimer?.cancel();
    if (mounted) setState(() => _controlsVisible = true);
    final result = await _withHudAutoHideSuspended(
      () => showTetoDialog<_PlaybackMenuResult>(
        context: context,
        barrierColor: PlatformCapabilities.windows
            ? const Color(0x33000000)
            : const Color(0xD9000000),
        builder: (context) => PlayerPlaybackOptionsDialog(
          usesMedia3: _usesMedia3,
          decoderMode: _decoderMode,
          videoFit: _videoFit,
          playbackRate: _playbackRate,
          playbackSpeedEnabled: !_watchPartyActive,
          subtitleSize: _subtitleSize,
          subtitlePosition: _subtitlePosition,
          subtitleDelayMs: _subtitleDelayMs,
          audioDelayMs: _audioDelayMs,
          highContrastSubtitles: _highContrastSubtitles,
          hasAlternateStreams: widget.launch.alternatives.any(
            (candidate) => !_attemptedReleaseAlternatives.contains(candidate),
          ),
          hasDirectSources:
              _currentStream.isWebStream || _currentStream.isDirectTorrent,
          canOpenExternally: _externalPlayerTarget != null,
        ),
      ),
    );
    if (!mounted) return;
    if (_blockGuestLocalControl()) {
      _showControls(focusControls: true);
      return;
    }
    if (result == null) {
      _scheduleControlsHide();
      return;
    }
    switch (result.type) {
      case 'decoder':
        await _switchDecoder(result.value as PlaybackDecoderMode);
      case 'fit':
        setState(() => _videoFit = result.value as BoxFit);
        _showTrackMessage(_fitLabel(_videoFit));
      case 'rate':
        await _setPlaybackRate(result.value as double);
      case 'external':
        await _openExternalPlayer();
      case 'subtitleSize':
        setState(() => _subtitleSize = result.value as double);
        await ref
            .read(settingsPreferencesProvider.notifier)
            .setCaptionTextSize(_subtitleSize);
        _showTrackMessage(
          _tr("Subtitle size {value1}", {'value1': _subtitleSize.round()}),
        );
      case 'subtitlePosition':
        setState(() {
          _subtitlePosition = result.value as int;
          _captionPosition = const CaptionPosition();
        });
        _showTrackMessage(
          _tr("Subtitle position {value1}%", {'value1': _subtitlePosition}),
        );
      case 'subtitleDelay':
        if (!await _applyMedia3Timing(subtitleDelayMs: result.value as int)) {
          return;
        }
        setState(() => _subtitleDelayMs = result.value as int);
        _showTrackMessage(
          _tr("Subtitle delay {value1}ms", {'value1': _subtitleDelayMs}),
        );
      case 'audioDelay':
        if (!await _applyMedia3Timing(audioDelayMs: result.value as int)) {
          return;
        }
        setState(() => _audioDelayMs = result.value as int);
        _showTrackMessage(
          _tr("Audio delay {value1}ms", {'value1': _audioDelayMs}),
        );
      case 'contrast':
        setState(() => _highContrastSubtitles = result.value as bool);
        _showTrackMessage(
          _highContrastSubtitles
              ? _tr("High contrast subtitles on")
              : _tr("High contrast subtitles off"),
        );
      case 'captionStudio':
        await _openCaptionStudio();
      case 'audio':
        await _openAudioTrackPicker();
      case 'captions':
        await _openSubtitleTrackPicker();
      case 'nextStream':
        setState(() => _playbackError = null);
        await _tryNextStream('Stream changed manually.', notify: false);
      case 'sources':
        await _openStreamSourcePicker();
      case 'retry':
        await _retryPlayback();
    }
    if (!mounted) return;
    await _refreshCaptionAppearance();
    if (!mounted) return;
    await _saveSeriesPreferences();
    if (!mounted) return;
    _scheduleControlsHide();
  }

  Future<void> _openPlaybackSpeedPicker() async {
    if (_blockGuestLocalControl()) return;
    if (_watchPartyActive) {
      _showTrackMessage(_tr("Playback speed stays at 1x during a Watch Party"));
      return;
    }
    _controlsTimer?.cancel();
    final selected = await _withHudAutoHideSuspended(
      () => showPlayerPlaybackSpeedPicker(
        context: context,
        current: _playbackRate,
      ),
    );
    if (!mounted) return;
    if (selected != null) await _setPlaybackRate(selected);
    _showControls();
  }

  Future<void> _openExternalPlayer() async {
    final target = _externalPlayerTarget;
    if (target == null) {
      _showTrackMessage(
        _tr("External playback is unavailable for this source"),
      );
      return;
    }
    String? packageName =
        ref.read(settingsPreferencesProvider).preferredPlayer ==
            PreferredPlayer.external
        ? ref.read(settingsPreferencesProvider).selectedExternalPlayerPackage
        : null;
    if (PlatformCapabilities.windows && packageName == null) {
      final installed = await AndroidTvBridge.instance
          .installedExternalVideoPlayers();
      if (!mounted) return;
      if (installed.isEmpty) {
        _showTrackMessage(_tr('No compatible external player is installed'));
        return;
      }
      packageName = await _withHudAutoHideSuspended(
        () => showPlayerTrackPicker<String>(
          context: context,
          title: _tr('External player'),
          icon: Icons.open_in_new_rounded,
          selectedValue: installed.first.packageName,
          options: [
            for (final player in installed)
              PlayerTrackOption(value: player.packageName, label: player.label),
          ],
        ),
      );
      if (!mounted || packageName == null) return;
    }
    final wasPlaying = _player.state.playing;
    _startupPlay.cancel();
    var pausedForHandoff = false;
    try {
      if (wasPlaying) {
        await _player.pause();
        pausedForHandoff = true;
      }
      final opened = await AndroidTvBridge.instance.openExternalPlayer(
        uri: target.uri,
        localPath: target.localPath,
        mediaContentType: _currentStream.mediaContentType,
        packageName: packageName,
        position: _effectiveHandoffPosition(),
      );
      if (!opened) {
        throw PlatformException(
          code: 'EXTERNAL_PLAYER_OPEN',
          message: 'The external player did not open.',
        );
      }
      if (mounted) _showTrackMessage(_tr("Opened in external player"));
    } on PlatformException catch (error) {
      if (error.code == 'EXTERNAL_PLAYER_MISSING' &&
          ref.read(settingsPreferencesProvider).preferredPlayer ==
              PreferredPlayer.external) {
        unawaited(
          ref
              .read(settingsPreferencesProvider.notifier)
              .fallBackToMpvAndClearExternalPlayer(),
        );
      }
      if (pausedForHandoff) {
        try {
          await _player.play();
        } catch (_) {}
      }
      if (!mounted) return;
      _showTrackMessage(
        error.code == 'EXTERNAL_PLAYER_MISSING'
            ? _tr("No compatible external player is installed")
            : _tr("Could not open an external player"),
      );
    } catch (_) {
      if (pausedForHandoff) {
        try {
          await _player.play();
        } catch (_) {}
      }
      if (mounted) {
        _showTrackMessage(_tr("Could not open an external player"));
      }
    }
  }

  Future<bool> _openConfiguredDefaultPlayer(
    SettingsPreferences preferences, {
    required Duration? resume,
  }) async {
    if (!configuredExternalPlayerEligible(
      preferences: preferences,
      watchPartyActive: _watchPartyActive,
      stream: _currentStream,
      libraryProviderId: widget.libraryPlayback?.request.sourceProviderId,
    )) {
      return false;
    }
    final target = externalPlayerTargetForStream(_currentStream)!;
    final navigator = Navigator.of(context);
    var retainedProxyLease = false;
    try {
      retainedProxyLease = await ExternalPlayerProxyLeaseKeeper.instance
          .retainForHandoff(target.uri);
      final opened = await AndroidTvBridge.instance.openExternalPlayer(
        uri: target.uri,
        localPath: target.localPath,
        mediaContentType: _currentStream.mediaContentType,
        packageName: preferences.selectedExternalPlayerPackage,
        position: resume,
      );
      if (!opened) {
        if (retainedProxyLease) {
          await ExternalPlayerProxyLeaseKeeper.instance.release();
        }
        return false;
      }
      if (!mounted) return true;
      final released = await _prepareForEngineHandoff(resume ?? Duration.zero);
      if (released) await _popPlayerRouteAfterHandoff(navigator);
      return true;
    } on PlatformException catch (error) {
      if (retainedProxyLease) {
        await ExternalPlayerProxyLeaseKeeper.instance.release();
      }
      if (error.code == 'EXTERNAL_PLAYER_MISSING') {
        await ref
            .read(settingsPreferencesProvider.notifier)
            .fallBackToMpvAndClearExternalPlayer();
      }
      if (mounted) {
        _showTrackMessage(
          error.code == 'EXTERNAL_PLAYER_MISSING'
              ? _tr("Default player is unavailable — using MPV")
              : _tr("That app could not open this stream — using MPV"),
        );
      }
      return false;
    } catch (_) {
      if (retainedProxyLease) {
        await ExternalPlayerProxyLeaseKeeper.instance.release();
      }
      if (mounted) {
        _showTrackMessage(_tr("External player failed — using MPV"));
      }
      return false;
    }
  }

  Future<void> _setPlaybackRate(double rate) async {
    if (_watchPartyActive || !playerPlaybackSpeedValues.contains(rate)) return;
    await _player.setRate(rate);
    if (!mounted) return;
    setState(() => _playbackRate = rate);
    unawaited(_updateMediaSession(force: true));
    _showTrackMessage(
      _tr("Playback speed {value1}", {
        'value1': playerPlaybackSpeedLabel(rate),
      }),
    );
  }

  Future<bool> _applyMedia3Timing({
    int? subtitleDelayMs,
    int? audioDelayMs,
  }) async {
    final media3 = _media3Player;
    if (media3 == null) return mounted;
    final revision = _mediaOpenRevision;
    try {
      await _trackPlayerMutation(
        () => _serializeMediaOpen(() async {
          if (!_canApplyTrackSelection || revision != _mediaOpenRevision) {
            return;
          }
          await media3.setOptions({
            'subtitleDelayMs': (subtitleDelayMs ?? _subtitleDelayMs).clamp(
              -5000,
              5000,
            ),
            'audioDelayMs': (audioDelayMs ?? _audioDelayMs).clamp(-5000, 5000),
          });
        }),
      );
      return _canApplyTrackSelection && revision == _mediaOpenRevision;
    } catch (_) {
      if (mounted) {
        _showTrackMessage(
          _tr(
            'Playback timing could not be applied. Try again or restart the stream.',
          ),
        );
        _scheduleControlsHide();
      }
      return false;
    }
  }

  Future<void> _resetPlaybackRateForWatchParty() async {
    await _player.setRate(1);
    if (!mounted || _playbackRate == 1) return;
    setState(() => _playbackRate = 1);
    unawaited(_updateMediaSession(force: true));
    _showTrackMessage(_tr("Playback speed reset to 1x for Watch Party sync"));
  }

  Future<void> _openWatchParty() async {
    _controlsTimer?.cancel();
    if (mounted) setState(() => _controlsVisible = true);
    await _withHudAutoHideSuspended(() => showWatchPartyPlayerDialog(context));
    if (!mounted) return;
    _showControls();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controlsVisible) _watchTogetherFocus.requestFocus();
    });
  }

  void _cycleFit() {
    if (_blockGuestLocalControl()) return;
    final next = switch (_videoFit) {
      BoxFit.contain => BoxFit.cover,
      BoxFit.cover => BoxFit.fill,
      _ => BoxFit.contain,
    };
    setState(() => _videoFit = next);
    unawaited(_saveSeriesPreferences());
    _showTrackMessage(_fitLabel(next));
  }

  static String _fitLabel(BoxFit fit) => switch (fit) {
    BoxFit.cover => 'Picture: Fill screen',
    BoxFit.fill => 'Picture: Stretch',
    _ => 'Picture: Fit',
  };

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final desktopKeyboard =
        PlatformCapabilities.windows &&
        PlatformCapabilities.windows &&
        event.deviceType != KeyEventDeviceType.gamepad;
    if (_engineHandoffInProgress) {
      _hiddenHudDpadSeek.cancel();
      if (_handoffReleaseFailed) {
        return handlePlayerReleaseRecoveryKey(
          event,
          onRetry: () => unawaited(_confirmExit()),
        );
      }
      return KeyEventResult.handled;
    }

    if (_playbackErrorVisible) {
      // The recovery focus scope owns navigation and activation. In
      // particular, Down must not hide the HUD or steal the panel's focus.
      if (event.logicalKey == LogicalKeyboardKey.goBack ||
          event.logicalKey == LogicalKeyboardKey.browserBack ||
          event.logicalKey == LogicalKeyboardKey.escape) {
        if (event is KeyUpEvent) _dismissPlaybackError();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (!desktopKeyboard &&
        _hiddenHudDpadSeek.handleKeyEvent(
          event: event,
          controlsVisible: _controlsVisible,
          enabled: !_guestControlsLocked,
          onSeek: (key, {required bool repeated}) {
            final seconds = key == LogicalKeyboardKey.arrowLeft
                ? -_seekBackSeconds
                : _seekForwardSeconds;
            unawaited(_seekBy(Duration(seconds: seconds)));
          },
          onBlocked: _showGuestControlLockMessage,
        )) {
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (desktopKeyboard &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isAltPressed ||
            HardwareKeyboard.instance.isMetaPressed ||
            (key.keyLabel.length == 1 &&
                RegExp('[a-zA-Z]').hasMatch(key.keyLabel)))) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && _controlsVisible) {
      // D-pad movement within an already visible HUD is an interaction too.
      // The skip affordance may have hidden after its translucent timeout.
      if (_canSkipNow && _activeSkip != null) {
        setState(() => _skipHudInteractionVersion++);
      }
      if (key == LogicalKeyboardKey.arrowUp &&
          _canSkipNow &&
          _activeSkip != null &&
          !_skipControlFocus.hasPrimaryFocus) {
        // The skip action floats above the transport row. Give every control
        // the same one-press route to it instead of requiring the viewer to
        // traverse horizontally to the far edge of the HUD first.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _skipFocusAvailable) _skipControlFocus.requestFocus();
        });
        _showControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown &&
          _skipControlFocus.hasPrimaryFocus) {
        _playControlFocus.requestFocus();
        _showControls();
        return KeyEventResult.handled;
      }
    }
    if (consumeHiddenPlayerHudDownRepeat(
      key: key,
      isRepeat: event is KeyRepeatEvent,
      controlsVisible: _controlsVisible,
    )) {
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        key == LogicalKeyboardKey.arrowDown &&
        _controlsVisible) {
      _hideControls();
      return KeyEventResult.handled;
    }
    final directionalKey =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    final controlsWereHidden = !_controlsVisible;
    _showControls(focusControls: controlsWereHidden && directionalKey);
    if (!node.hasPrimaryFocus &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    if (node.hasPrimaryFocus && directionalKey) {
      _showControls(focusControls: true);
      return KeyEventResult.handled;
    }
    if (!desktopKeyboard) {
      if (playerSeekOffsetForKey(
            key,
            backSeconds: _seekBackSeconds,
            forwardSeconds: _seekForwardSeconds,
          )
          case final offset?) {
        _seekBy(offset);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        (!desktopKeyboard && key == LogicalKeyboardKey.keyK)) {
      _playOrPauseLocal();
      return KeyEventResult.handled;
    }
    if (!desktopKeyboard && key == LogicalKeyboardKey.keyS) {
      unawaited(_openSubtitleTrackPicker());
      return KeyEventResult.handled;
    }
    if (!desktopKeyboard && key == LogicalKeyboardKey.keyI && _canSkipNow) {
      _skipCurrentSegment();
      return KeyEventResult.handled;
    }
    if ((!desktopKeyboard && key == LogicalKeyboardKey.keyM) ||
        key == LogicalKeyboardKey.contextMenu ||
        key == LogicalKeyboardKey.gameButtonY) {
      unawaited(_openPlaybackMenu());
      return KeyEventResult.handled;
    }
    if (!desktopKeyboard && key == LogicalKeyboardKey.keyC) {
      if (_blockGuestLocalControl()) return KeyEventResult.handled;
      if (_softwareFallbackUsed) {
        _showTrackMessage(_tr("Compatibility decoder is already enabled"));
      } else {
        unawaited(
          _switchDecoder(
            PlaybackDecoderMode.software,
            reason: 'User selected the compatibility decoder.',
          ),
        );
      }
      return KeyEventResult.handled;
    }
    if ((!desktopKeyboard && key == LogicalKeyboardKey.keyA) ||
        key == LogicalKeyboardKey.gameButtonX) {
      _cycleFit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _seekBy(Duration offset) async {
    if (_engineHandoffInProgress || _blockGuestLocalControl()) return;
    _queuedSeekTarget = playerSeekTarget(
      position: _queuedSeekTarget ?? _player.state.position,
      offset: offset,
      duration: _player.state.duration,
    );
    await _drainSeekQueue();
  }

  Future<void> _seekTo(Duration target) async {
    if (_engineHandoffInProgress || _blockGuestLocalControl()) return;
    _queuedSeekTarget = playerScrubTarget(
      target: target,
      duration: _player.state.duration,
    );
    await _drainSeekQueue();
  }

  Future<void> _drainSeekQueue() async {
    final activeDrain = _seekDrainCompleter;
    if (activeDrain != null) {
      await activeDrain.future;
      // A target can arrive after the active loop observed an empty queue but
      // before its completer was cleared. Start a new drain instead of leaving
      // that final touch/D-pad commit stranded indefinitely.
      if (_queuedSeekTarget != null) await _drainSeekQueue();
      return;
    }
    final drain = Completer<void>();
    _seekDrainCompleter = drain;
    try {
      while (_queuedSeekTarget != null) {
        if (_guestControlsLocked) {
          _queuedSeekTarget = null;
          break;
        }
        final target = _queuedSeekTarget!;
        _queuedSeekTarget = null;
        _pendingInheritedResume = null;
        await _seekWithPerformanceDiagnostics(target);
        _recordCommittedSeek(target);
      }
    } catch (_) {
      _queuedSeekTarget = null;
      if (mounted && !_engineHandoffInProgress) {
        _showTrackMessage(_tr("Could not seek to that position"));
      }
    } finally {
      if (identical(_seekDrainCompleter, drain)) {
        _seekDrainCompleter = null;
      }
      if (!drain.isCompleted) drain.complete();
    }
  }

  Future<void> _waitForSeekDrain() async {
    final drain = _seekDrainCompleter;
    if (drain != null) await drain.future;
  }

  Future<void> _openAudioTrackPicker() async {
    if (_audioPickerOpen || !_canApplyTrackSelection) return;
    if (_blockGuestLocalControl()) return;
    _audioPickerOpen = true;
    final revision = _mediaOpenRevision;
    try {
      await _showAudioTrackPicker();
    } catch (_) {
      if (_canApplyTrackSelection && revision == _mediaOpenRevision) {
        _showTrackMessage(_tr('Could not change audio. Please try again.'));
        _showControls();
      }
    } finally {
      _audioPickerOpen = false;
    }
  }

  Future<void> _showAudioTrackPicker() async {
    final mediaRevision = _mediaOpenRevision;
    _controlsTimer?.cancel();
    final libraryRequest = widget.libraryPlayback?.request;
    final expectsMultipleAudio = releaseAdvertisesMultipleAudio(
      _currentRelease.releaseName,
    );
    // Only server-managed audio needs a bounded classification window before
    // choosing between embedded tracks and a typed library handoff. Ordinary
    // files and web streams go straight to the live picker below.
    final tracks =
        libraryRequest != null && libraryRequest.serverAudioTracks.isNotEmpty
        ? await _withHudAutoHideSuspended(
            () => waitForStableTrackSnapshot<List<AudioTrack>>(
              read: () async {
                if (!mounted || _engineHandoffInProgress) {
                  return const <AudioTrack>[];
                }
                return _player.state.tracks.audio
                    .where((track) => track.id != 'auto' && track.id != 'no')
                    .toList(growable: false);
              },
              signature: mediaKitAudioTrackSignature,
              hasTracks: (tracks) => tracks.isNotEmpty,
              // A stable first track is not proof that demuxing is finished. Always
              // use the short bounded window for a possible second track; release
              // names advertising dual audio receive the longer window below.
              isComplete: (tracks) => tracks.length >= 2,
              maximumWait: expectsMultipleAudio
                  ? const Duration(seconds: 5)
                  : const Duration(seconds: 2),
            ),
          )
        : availablePlayerAudioTracks(
            _player.state.tracks.audio,
            _player.state.track.audio,
          );
    if (!mounted ||
        _engineHandoffInProgress ||
        mediaRevision != _mediaOpenRevision) {
      return;
    }
    if (_blockGuestLocalControl()) {
      _showControls(focusControls: true);
      return;
    }
    final List<LibraryServerAudioTrack> serverTracks =
        libraryRequest?.serverAudioTracks ?? const <LibraryServerAudioTrack>[];
    if (libraryRequest != null &&
        shouldUseLibraryServerAudioPicker(
          request: libraryRequest,
          embeddedTrackCount: tracks.length,
        )) {
      final String selectedValue =
          libraryRequest.selectedServerAudioTrackId ?? serverTracks.first.id;
      final selectedId = await _withHudAutoHideSuspended(
        () => showPlayerTrackPicker<String>(
          context: context,
          title: _tr("Audio tracks ({value1} found)", {
            'value1': serverTracks.length,
          }),
          icon: Icons.audiotrack_rounded,
          selectedValue: selectedValue,
          options: serverTracks
              .map(
                (track) => PlayerTrackOption<String>(
                  value: track.id,
                  label: track.label,
                  detail: track.language == null
                      ? null
                      : captionLanguageDisplayName(
                          canonicalPlayerLanguage(track.language),
                        ),
                  icon: Icons.surround_sound_rounded,
                ),
              )
              .toList(growable: false),
        ),
      );
      if (!mounted ||
          _engineHandoffInProgress ||
          mediaRevision != _mediaOpenRevision) {
        return;
      }
      if (_blockGuestLocalControl()) return;
      if (selectedId == null) {
        if (mounted) _showControls();
        return;
      }
      if (selectedId == libraryRequest.selectedServerAudioTrackId) {
        _showControls();
        return;
      }
      final selected = serverTracks.firstWhere(
        (track) => track.id == selectedId,
      );
      final handoff = widget.onLibraryEpisodeHandoff;
      if (handoff == null) {
        _showTrackMessage(_tr("This server audio track could not be selected"));
        return;
      }
      _showTrackMessage(_tr("Switching audio track…"));
      try {
        final adopted = await handoffLibraryServerAudioTrack(
          request: libraryRequest,
          trackId: selectedId,
          position: _effectiveHandoffPosition(),
          handoff: (replacement) async {
            if (!mounted || mediaRevision != _mediaOpenRevision) return false;
            return handoff(replacement);
          },
        );
        if (!mounted || mediaRevision != _mediaOpenRevision) return;
        if (!adopted && mounted) {
          _showTrackMessage(
            _tr("This server audio track could not be selected"),
          );
        }
        if (adopted) {
          final language = canonicalPlayerLanguage(selected.language);
          if (language.isNotEmpty) {
            _seriesPreferences = _seriesPreferences.copyWith(
              audioLanguage: language,
              audioPreferenceSet: true,
            );
            await _saveSeriesPreferences();
          }
        }
      } catch (_) {
        if (mounted) {
          _showTrackMessage(
            _tr("This server audio track could not be selected"),
          );
          _showControls();
        }
      }
      return;
    }
    _controlsTimer?.cancel();
    final selectedId = await _withHudAutoHideSuspended(
      () => showPlayerAudioPicker(
        context: context,
        initialTracks: _player.state.tracks.audio,
        tracks: _liveTrackPickerUpdates().map((tracks) => tracks.audio),
        currentTrack: () => _player.state.track.audio,
        expectsMultipleAudio: expectsMultipleAudio,
        canChooseStream: _animeFeaturesEnabled && _currentStream.isWebStream,
      ),
    );
    if (!mounted) return;
    if (_blockGuestLocalControl()) {
      _showControls(focusControls: true);
      return;
    }
    if (selectedId == null || selectedId == PlayerAudioMenuAction.close) {
      _showControls();
      return;
    }
    if (mediaRevision != _mediaOpenRevision || _engineHandoffInProgress) return;
    if (selectedId == PlayerAudioMenuAction.chooseStream) {
      await _openStreamSourcePicker();
      return;
    }
    final selected = availablePlayerAudioTracks(
      _player.state.tracks.audio,
      _player.state.track.audio,
    ).where((track) => track.id == selectedId).firstOrNull;
    if (selected == null) {
      _showTrackMessage(_tr('Could not change audio. Please try again.'));
      _showControls();
      return;
    }
    var applied = false;
    await _trackPlayerMutation(
      () => _serializeMediaOpen(() async {
        if (!mounted ||
            _engineHandoffInProgress ||
            mediaRevision != _mediaOpenRevision ||
            !_canApplyTrackSelection) {
          return;
        }
        final previousAudioLanguage = _seriesPreferences.audioLanguage;
        final previousAudioPreferenceSet =
            _seriesPreferences.audioPreferenceSet;
        await _player.setAudioTrack(selected);
        if (!mounted ||
            _engineHandoffInProgress ||
            mediaRevision != _mediaOpenRevision ||
            !_canApplyTrackSelection) {
          return;
        }
        _preferredAudioSelected = true;
        final selectedLanguage = persistedPlayerAudioLanguage(
          storedLanguage: _seriesPreferences.audioLanguage,
          audioPreferenceSet: _seriesPreferences.audioPreferenceSet,
          observedLanguage: selected.language,
          observedTitle: selected.title,
          manualSelection: true,
        );
        _seriesPreferences = _seriesPreferences.copyWith(
          audioLanguage: selectedLanguage,
          audioPreferenceSet: true,
        );
        _watchPartyPlayback.updateRequestedAudio(_effectiveAudioPreference);
        _publishWatchPartyPlayback();
        await _saveSeriesPreferences();
        _recordDiagnosticAudioTrackSelected(
          track: selected,
          tracks: tracks,
          preferenceMatched: playerTrackMatchesAudioLanguage(
            selected,
            _seriesPreferences.audioLanguage,
          ),
        );
        if (playerAudioIntentChanged(
          previousLanguage: previousAudioLanguage,
          previousPreferenceSet: previousAudioPreferenceSet,
          nextLanguage: _seriesPreferences.audioLanguage,
          nextPreferenceSet: _seriesPreferences.audioPreferenceSet,
        )) {
          _invalidateNextEpisodePreparation();
        }
        applied = true;
      }),
    );
    if (!applied) return;
    _showTrackMessage(
      _tr("Audio: {value1}", {
        'value1': selected.title ?? selected.language ?? 'Track ${selected.id}',
      }),
    );
    _showControls();
  }

  Future<void> _skipCurrentSegment() async {
    if (_skipInProgress ||
        _engineHandoffInProgress ||
        _blockGuestLocalControl()) {
      return;
    }
    final segment = _activeSkip;
    if (segment == null) return;
    final expectedStream = _currentStream;
    final expectedSource = _source;
    _skipInProgress = true;
    final target = safeSkipSegmentTarget(
      requested: segment.end,
      duration: _player.state.duration,
    );
    final segmentKey = skipSegmentKey(segment);
    _recordSkipSegmentActionDiagnostic(
      status: 'manual_action_started',
      segment: segment,
      automatic: false,
      position: _player.state.position,
      target: target,
    );
    if (mounted) {
      final skipHadFocus = _skipControlFocus.hasFocus;
      setState(() {
        _activeSkip = null;
        _canSkipNow = false;
      });
      _recoverFocusAfterSkipDismissed(skipHadFocus: skipHadFocus);
    }
    VerifiedSkipSeekResult? seekResult;
    try {
      final duration = _player.state.duration;
      final wasPlaying = _player.state.playing;
      seekResult = await _seekForSkip(target, supersedeInheritedResume: true);
      if (!seekResult.verified) throw StateError('skip seek failed');
      _consumedSkipSegments.add(segmentKey);
      _recordSkipSegmentActionDiagnostic(
        status: 'seek_succeeded',
        segment: segment,
        automatic: false,
        position: _player.state.position,
        target: target,
        seekSucceeded: true,
        postSeekPosition: seekResult.position,
        seekAttempts: seekResult.attempts,
        seekVerified: true,
      );
      if (mounted && !_engineHandoffInProgress) {
        _showTrackMessage(segment.actionLabel.replaceFirst('Skip', 'Skipped'));
      }
      if (!wasPlaying &&
          segment.kind == SkipSegmentKind.ending &&
          skipSegmentReachesPlaybackEnd(
            requestedEnd: segment.end,
            duration: duration,
          )) {
        _handlePlaybackCompleted();
      }
    } catch (_) {
      final sourceStillActive =
          identical(_currentStream, expectedStream) &&
          _source == expectedSource;
      if (sourceStillActive) {
        _recordSkipSegmentActionDiagnostic(
          status: 'seek_failed',
          segment: segment,
          automatic: false,
          position: _player.state.position,
          target: target,
          seekSucceeded: false,
          postSeekPosition: seekResult?.position ?? _player.state.position,
          seekAttempts: seekResult?.attempts ?? 0,
          seekVerified: false,
        );
        _consumedSkipSegments.remove(segmentKey);
        if (mounted && !_engineHandoffInProgress) {
          _showTrackMessage(_tr("Could not skip this segment"));
        }
      }
    } finally {
      _skipInProgress = false;
      if (mounted && !_engineHandoffInProgress) {
        _checkSkips(_player.state.position);
      }
    }
  }

  Future<void> _openSubtitleTrackPicker() async {
    if (_captionPickerOpen || !_canApplyTrackSelection) return;
    if (_blockGuestLocalControl()) return;
    _captionPickerOpen = true;
    try {
      await _showSubtitleTrackPicker();
    } finally {
      _captionPickerOpen = false;
    }
  }

  Stream<Tracks> _liveTrackPickerUpdates() => playerTrackPickerUpdates(
    choices: _player.stream.tracks,
    selection: _player.stream.track,
    readChoices: () => _player.state.tracks,
  );

  bool _captionDefaultsSaving = false;

  void _recordCaptionPreferenceDiagnostic(
    String stage, {
    CaptionTrackPreference? selected,
  }) {
    // Role/scope only: no title, episode-local ID, sidecar URL or account data.
    unawaited(
      _database.recordDiagnosticEvent(
        category: 'player-captions',
        message: 'Caption preference selection',
        details: {
          'stage': stage,
          'engine': _usesMedia3 ? 'media3' : 'mpv',
          'status': _seriesPreferences.captionScope.name,
          'mode': _seriesPreferences.subtitleTrackPreference.name,
          if (selected != null) 'kind': selected.name,
        },
      ),
    );
  }

  Future<void> _saveCurrentCaptionsForSeries() async {
    if (_captionDefaultsSaving || !_canApplyTrackSelection) return;
    if (_blockGuestLocalControl()) return;
    final mediaId = _catalogAnilistMediaId;
    if (mediaId == null || !_seriesPreferencesReady) {
      _showTrackMessage(
        _tr('Series caption defaults are not available for this video.'),
      );
      return;
    }
    final revision = _mediaOpenRevision;
    _captionDefaultsSaving = true;
    try {
      await _serializeMediaOpen(() async {
        if (!_canApplyTrackSelection || revision != _mediaOpenRevision) return;
        final track = _player.state.track.subtitle;
        if (track.id == 'auto') {
          _showTrackMessage(_tr('Choose a caption track or Off first.'));
          return;
        }
        final appearance =
            effectiveCaptionSettings(
              ref.read(settingsPreferencesProvider),
              _seriesPreferences,
            ).copyWith(
              captionTextColor: _captionTextColor.toARGB32(),
              captionBackgroundColor: _captionBackgroundColor.toARGB32(),
              captionOutlineColor: _captionOutlineColor.toARGB32(),
              captionOutlineWidth: _captionOutlineWidth,
              captionTextSize: _subtitleSize,
              captionPosition: _captionPosition,
            );
        final saved =
            rememberSeriesCaptionSelection(
              series: _seriesPreferences,
              appearance: appearance,
              enabled: track.id != 'no',
              language: canonicalPlayerTrackLanguage(
                language: track.language,
                title: track.title,
              ),
              trackPreference: track.id == 'no'
                  ? null
                  : captionTrackPreferenceForTitle(track.title),
            ).copyWith(
              highContrastSubtitles: _highContrastSubtitles,
              subtitleDelayMs: _subtitleDelayMs,
              subtitlePosition: _subtitlePosition,
            );
        await _database.saveSeriesPreferences(mediaId, saved);
        if (!_canApplyTrackSelection || revision != _mediaOpenRevision) return;
        _seriesPreferences = saved;
        _recordCaptionPreferenceDiagnostic('saved');
        _invalidateNextEpisodePreparation();
        _showTrackMessage(_tr('Captions saved for this series'));
      });
    } catch (_) {
      if (mounted && revision == _mediaOpenRevision) {
        _showTrackMessage(_tr('Could not save captions. Please try again.'));
      }
    } finally {
      _captionDefaultsSaving = false;
      if (mounted && revision == _mediaOpenRevision) _showControls();
    }
  }

  bool get _canUseGlobalCaptionDefaults =>
      _catalogAnilistMediaId != null &&
      _seriesPreferencesReady &&
      _seriesPreferences.captionScope == CaptionPreferenceScope.series &&
      (_seriesPreferences.subtitlePreferenceSet ||
          _seriesPreferences.captionSettings != null);

  Future<void> _useGlobalCaptionsForSeries() async {
    final mediaId = _catalogAnilistMediaId;
    if (mediaId == null ||
        !_canUseGlobalCaptionDefaults ||
        _captionDefaultsSaving ||
        !_canApplyTrackSelection ||
        _blockGuestLocalControl()) {
      return;
    }
    final revision = _mediaOpenRevision;
    _captionDefaultsSaving = true;
    bool isCurrent() =>
        _canApplyTrackSelection && revision == _mediaOpenRevision;
    try {
      await _trackPlayerMutation(
        () => _serializeMediaOpen(() async {
          if (!isCurrent()) return;
          final latest = await _database.seriesPreferences(mediaId);
          if (!isCurrent()) return;
          await _database.saveSeriesPreferences(
            mediaId,
            useGlobalCaptionDefaults(latest),
          );
          if (!isCurrent()) return;
          _seriesPreferences = useGlobalCaptionDefaults(_seriesPreferences);
          _preferredSubtitleSelected = false;
          _applyCaptionDefaultForRelease(_currentRelease);
          _invalidateNextEpisodePreparation();
          await _applyPreferredSubtitle(
            _player.state.tracks,
            expectedMediaRevision: revision,
          );
        }),
      );
      if (!isCurrent()) return;
      _syncCaptionAppearance(ref.read(settingsPreferencesProvider));
      _showTrackMessage(_tr('Using global captions for this series.'));
    } catch (_) {
      if (isCurrent()) {
        _showTrackMessage(_tr('Caption settings could not be applied.'));
      }
    } finally {
      _captionDefaultsSaving = false;
      if (isCurrent()) _showControls(focusControls: true);
    }
  }

  Future<void> _showSubtitleTrackPicker() async {
    final mediaRevision = _mediaOpenRevision;
    _controlsTimer?.cancel();
    final selectedId = await _withHudAutoHideSuspended(
      () => showPlayerCaptionPicker(
        context: context,
        initialTracks: _player.state.tracks.subtitle,
        tracks: _liveTrackPickerUpdates().map((tracks) => tracks.subtitle),
        currentTrack: () => _player.state.track.subtitle,
        preferenceScope: _catalogAnilistMediaId == null
            ? CaptionPreferenceScope.global
            : _seriesPreferences.captionScope,
        canSaveForSeries:
            _catalogAnilistMediaId != null && _seriesPreferencesReady,
        canUseGlobalDefaults: _canUseGlobalCaptionDefaults,
        savedSeriesTrack:
            _canUseGlobalCaptionDefaults &&
                _seriesPreferences.subtitlePreferenceSet &&
                _seriesPreferences.subtitleEnabled
            ? (
                language: _seriesPreferences.subtitleLanguage,
                role: _seriesPreferences.subtitleTrackPreference,
              )
            : null,
      ),
    );
    if (!mounted || mediaRevision != _mediaOpenRevision) return;
    if (_blockGuestLocalControl()) {
      _showControls(focusControls: true);
      return;
    }
    if (selectedId == null) {
      _showControls();
      return;
    }
    if (selectedId == PlayerCaptionMenuAction.studio) {
      await _openCaptionStudio();
      return;
    }
    if (selectedId == PlayerCaptionMenuAction.saveForSeries) {
      await _saveCurrentCaptionsForSeries();
      return;
    }
    if (selectedId == PlayerCaptionMenuAction.useGlobalDefaults) {
      await _useGlobalCaptionsForSeries();
      return;
    }
    final selected = availablePlayerCaptionTracks(
      _player.state.tracks.subtitle,
      _player.state.track.subtitle,
    ).where((track) => track.id == selectedId).firstOrNull;
    if (selected == null) {
      _showTrackMessage(_tr('Could not change captions. Please try again.'));
      _showControls();
      return;
    }
    if (_engineHandoffInProgress || !_canApplyTrackSelection) return;
    var applied = false;
    try {
      await _trackPlayerMutation(
        () => _serializeMediaOpen(() async {
          if (!mounted ||
              _engineHandoffInProgress ||
              mediaRevision != _mediaOpenRevision ||
              !_canApplyTrackSelection) {
            return;
          }
          await _player.setSubtitleTrack(selected);
          if (!mounted || _engineHandoffInProgress) return;
          if (mediaRevision != _mediaOpenRevision || !_canApplyTrackSelection) {
            return;
          }
          _preferredSubtitleSelected = true;
          final selectedLanguage = canonicalPlayerTrackLanguage(
            language: selected.language,
            title: selected.title,
          );
          _seriesPreferences = _seriesPreferences.copyWith(
            subtitleLanguage: selectedLanguage.isEmpty
                ? _seriesPreferences.subtitleLanguage
                : selectedLanguage,
            subtitleEnabled: selected.id != 'no',
            subtitlePreferenceSet: true,
            subtitleTrackPreference: selected.id == 'no'
                ? _seriesPreferences.subtitleTrackPreference
                : captionTrackPreferenceForTitle(selected.title),
          );
          if (_catalogAnilistMediaId == null ||
              !_seriesPreferencesReady ||
              _seriesPreferences.captionScope ==
                  CaptionPreferenceScope.global) {
            await ref
                .read(settingsPreferencesProvider.notifier)
                .setPreferredCaptionSelection(
                  mode: selected.id == 'no'
                      ? PreferredCaptionMode.disabled
                      : PreferredCaptionMode.enabled,
                  language: selectedLanguage.isEmpty
                      ? _seriesPreferences.subtitleLanguage
                      : selectedLanguage,
                );
          } else {
            final appearance =
                effectiveCaptionSettings(
                  ref.read(settingsPreferencesProvider),
                  _seriesPreferences,
                ).copyWith(
                  preferredCaptionMode: selected.id == 'no'
                      ? PreferredCaptionMode.disabled
                      : PreferredCaptionMode.enabled,
                  preferredCaptionLanguage: _seriesPreferences.subtitleLanguage,
                );
            _seriesPreferences = _seriesPreferences.copyWith(
              captionSettings: captureCaptionSettings(appearance),
            );
            await _saveSeriesPreferences();
            _recordCaptionPreferenceDiagnostic('saved');
          }
          _invalidateNextEpisodePreparation();
          applied = true;
        }),
      );
    } catch (error, stackTrace) {
      if (mounted && !_engineHandoffInProgress) {
        debugPrint('MPV caption preference failed: $error\n$stackTrace');
        _showTrackMessage(_tr("Could not change captions. Please try again."));
        _showControls();
      }
      return;
    }
    if (!applied) return;
    _showTrackMessage(
      selected.id == 'no'
          ? _tr("Subtitles: Off")
          : _tr('Subtitles: {track}', {
              'track':
                  selected.title ??
                  selected.language ??
                  _tr('Track {value1}', {'value1': selected.id}),
            }),
    );
    _showControls();
  }

  bool _captionStudioOpening = false;

  Future<void> _openCaptionStudio() async {
    if (_captionStudioOpening ||
        !_canApplyTrackSelection ||
        _blockGuestLocalControl()) {
      return;
    }
    _captionStudioOpening = true;
    final revision = _mediaOpenRevision;
    final viewport = MediaQuery.sizeOf(context);
    final videoFit = _videoFit;
    final engine = _usesMedia3 ? PreferredPlayer.media3 : PreferredPlayer.mpv;
    try {
      await _withHudAutoHideSuspended(() async {
        // Both engines expose their video surface without HUD or caption text.
        // Capture before the route covers/detaches the Android video view.
        final frame = await captureCaptionPreviewFrame(
          capture: () => _player.screenshot(format: 'image/jpeg'),
          isCurrent: () =>
              _canApplyTrackSelection && revision == _mediaOpenRevision,
        );
        if (!mounted ||
            !_canApplyTrackSelection ||
            revision != _mediaOpenRevision) {
          return;
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => CaptionStudioScreen(
              playerOverride: engine,
              playbackFrame: frame,
              playbackViewport: viewport,
              videoFit: videoFit,
              seriesMediaId: _seriesPreferencesReady
                  ? _catalogAnilistMediaId
                  : null,
              seriesTitle: widget.launch.episode.title,
            ),
          ),
        );
      });
    } finally {
      _captionStudioOpening = false;
    }
    if (!_canApplyTrackSelection || revision != _mediaOpenRevision) return;
    {
      try {
        if (_catalogAnilistMediaId case final mediaId?
            when _seriesPreferencesReady) {
          final latest = await _database.seriesPreferences(mediaId);
          _seriesPreferences = _seriesPreferences.copyWith(
            captionScope: latest.captionScope,
            captionSettings: latest.captionSettings,
            subtitlePreferenceSet: latest.subtitlePreferenceSet,
            subtitleTrackPreference: latest.subtitleTrackPreference,
            subtitleLanguage: latest.subtitleLanguage,
            subtitleEnabled: latest.subtitleEnabled,
          );
        }
        if (!_canApplyTrackSelection || revision != _mediaOpenRevision) return;
        _syncCaptionAppearance(
          effectiveCaptionSettings(
            ref.read(settingsPreferencesProvider),
            _seriesPreferences,
          ),
        );
        await _trackPlayerMutation(
          () => _serializeMediaOpen(() async {
            if (!_canApplyTrackSelection || revision != _mediaOpenRevision) {
              return;
            }
            _preferredSubtitleSelected = false;
            _applyCaptionDefaultForRelease(_currentRelease);
            await _applyPreferredSubtitle(
              _player.state.tracks,
              expectedMediaRevision: revision,
            );
            if (_canApplyTrackSelection && revision == _mediaOpenRevision) {
              await _saveSeriesPreferences();
            }
          }),
        );
      } catch (_) {
        if (_canApplyTrackSelection) {
          _showTrackMessage(_tr('Caption settings could not be applied.'));
        }
      }
    }
    if (_canApplyTrackSelection) _showControls(focusControls: true);
  }

  Future<void> _showPendingProgressMessage(
    TrackingSyncService service, {
    required int episode,
    required int? anilistMediaId,
    required int? malMediaId,
    required int mediaRevision,
  }) async {
    try {
      final pending = await service.isEpisodeSyncPending(
        completedEpisodes: episode,
        anilistMediaId: anilistMediaId,
        malMediaId: malMediaId,
      );
      if (pending &&
          mounted &&
          _mediaOpenRevision == mediaRevision &&
          _trackMessage == null) {
        _showTrackMessage('Saved locally · Sync pending');
      }
    } catch (_) {
      // Status feedback must not cause playback or sync to retry.
    }
  }

  void _showTrackMessage(String message) {
    if (!mounted) return;
    final localizedMessage = _tr(message);
    setState(() => _trackMessage = localizedMessage);
    Timer(const Duration(seconds: 2), () {
      if (mounted && _trackMessage == localizedMessage) {
        setState(() => _trackMessage = null);
      }
    });
  }

  void _showGuestControlLockMessage() {
    final now = DateTime.now();
    if (now.difference(_lastGuestControlNotice) < const Duration(seconds: 2)) {
      return;
    }
    _lastGuestControlNotice = now;
    _showTrackMessage(
      _tr("Only the host can control playback while you are synced"),
    );
  }

  bool _blockGuestLocalControl({bool notify = true}) {
    if (!_guestControlsLocked) return false;
    if (notify) _showGuestControlLockMessage();
    return true;
  }

  void _playOrPauseLocal() {
    if (_blockGuestLocalControl()) return;
    _startupPlay.cancel();
    if (_playbackError != null) {
      unawaited(_retryCurrentStream());
      return;
    }
    unawaited(_player.playOrPause());
  }

  bool get _skipFocusAvailable =>
      !_playbackErrorVisible &&
      !_guestControlsLocked &&
      _canSkipNow &&
      _activeSkip != null;

  void _requestPrimaryPlayerFocus() {
    if (_playbackErrorVisible) return;
    if (_skipFocusAvailable) {
      _skipControlFocus.requestFocus();
    } else if (_guestControlsLocked) {
      _watchTogetherFocus.requestFocus();
    } else {
      _playControlFocus.requestFocus();
    }
  }

  void _showControls({
    bool focusControls = false,
    bool pointerInteraction = false,
  }) {
    if (_playbackErrorVisible) return;
    _hiddenHudDpadSeek.cancel();
    final wasHidden = !_controlsVisible;
    if (mounted && wasHidden) setState(() => _controlsVisible = true);
    if (focusControls ||
        (wasHidden && _skipFocusAvailable && !pointerInteraction)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _requestPrimaryPlayerFocus();
      });
    }
    _scheduleControlsHide();
  }

  void _handlePlayerHudInteraction() {
    if (_engineHandoffInProgress) return;
    if (mounted) setState(() => _skipHudInteractionVersion++);
    _showControls();
  }

  bool get _hudAutoHideSuspended =>
      _playbackErrorVisible ||
      _desktopVolumeDragging ||
      _progressScrubActive ||
      _hudAutoHideHoldCount > 0;

  void _showPlaybackError(String message) {
    if (!mounted || _engineHandoffInProgress) return;
    _controlsTimer?.cancel();
    _videoWatchdog?.cancel();
    _performanceWatchdog?.cancel();
    _hiddenHudDpadSeek.cancel();
    _startupPlay.cancel();
    setState(() {
      _playbackError = _tr(
        playerFailureMessage(message, canChooseStream: _animeFeaturesEnabled),
      );
      _playbackErrorDismissed = false;
      _controlsVisible = false;
      _trackMessage = null;
    });
  }

  void _dismissPlaybackError() {
    if (!mounted || !_playbackErrorVisible) return;
    // Keep the terminal failure latched until an explicit retry/source
    // change. Repeated native DNS errors must not restart automatic recovery.
    setState(() => _playbackErrorDismissed = true);
    _showControls(focusControls: true);
  }

  void _retryNextStreamAfterError() {
    if (!mounted || _guestControlsLocked || _failingOver) return;
    setState(() => _playbackError = null);
    unawaited(_tryNextStream('Selected after failure', notify: false));
  }

  Future<T> _withHudAutoHideSuspended<T>(Future<T> Function() operation) async {
    _hudAutoHideHoldCount += 1;
    _controlsTimer?.cancel();
    if (mounted && !_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    try {
      return await operation();
    } finally {
      if (_hudAutoHideHoldCount > 0) _hudAutoHideHoldCount -= 1;
      if (mounted && _controlsVisible && !_hudAutoHideSuspended) {
        _scheduleControlsHide();
      }
    }
  }

  void _handleProgressScrubInteraction(bool active) {
    if (_progressScrubActive == active) return;
    _controlsTimer?.cancel();
    if (mounted) {
      setState(() {
        _progressScrubActive = active;
        if (active) _controlsVisible = true;
      });
    } else {
      _progressScrubActive = active;
    }
    if (active) {
      return;
    }
    // Preview seeks deliberately suppress persistent and synchronized side
    // effects. Commit after the final seek drains; if MPV emits that final
    // position itself, its newer event generation already owns the commit.
    unawaited(_commitProgressScrubPosition(_positionEventGeneration));
    if (mounted && _controlsVisible) _scheduleControlsHide();
  }

  Future<void> _commitProgressScrubPosition(int observedGeneration) async {
    await _waitForSeekDrain();
    if (!mounted ||
        _engineHandoffInProgress ||
        _progressScrubActive ||
        _positionEventGeneration != observedGeneration) {
      return;
    }
    _onPosition(_player.state.position);
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    if (_hudAutoHideSuspended ||
        (_playerHasStartedPlayback && !_player.state.playing)) {
      return;
    }
    _controlsTimer = Timer(playerControlsIdleTimeout, () {
      if (mounted && !_hudAutoHideSuspended) _hideControls();
    });
  }

  void _hideControls() {
    _controlsTimer?.cancel();
    if (_hudAutoHideSuspended) return;
    if (mounted && _controlsVisible) {
      setState(() => _controlsVisible = false);
    }
    if (_skipFocusAvailable) {
      _skipControlFocus.requestFocus();
    } else {
      _playerRootFocus.requestFocus();
    }
  }

  Future<void> _setDesktopVolume(double volume) async {
    if (_engineHandoffInProgress) return;
    final next = volume.clamp(0, 100).toDouble();
    if (next > 0) _lastDesktopVolume = next;
    try {
      await _player.setVolume(next);
    } catch (_) {
      if (mounted) {
        _showTrackMessage(_tr('Could not change volume. Try again.'));
      }
    }
  }

  void _muteDesktopVolume() {
    final current = _player.state.volume;
    if (current > 0) _lastDesktopVolume = current.clamp(0, 100);
    unawaited(_setDesktopVolume(current > 0 ? 0 : _lastDesktopVolume));
  }

  void _handleSurfaceTap() {
    if (_engineHandoffInProgress || _playbackErrorVisible) return;
    if (_controlsVisible) {
      _hideControls();
    } else {
      _showControls();
    }
  }

  void _handleDesktopSurfaceTap() {
    if (_engineHandoffInProgress ||
        _playbackErrorVisible ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _playOrPauseLocal();
    _showControls(pointerInteraction: true);
  }

  void _handleDesktopVolumeInteraction(bool active) {
    if (!mounted || _desktopVolumeDragging == active) return;
    _desktopVolumeDragging = active;
    _controlsTimer?.cancel();
    if (!active && _controlsVisible && !_hudAutoHideSuspended) {
      _scheduleControlsHide();
    }
  }

  void _handleSurfaceDoubleTap() {
    if (_engineHandoffInProgress || _playbackErrorVisible) return;
    if (PlatformCapabilities.windows) {
      unawaited(ref.read(desktopFullscreenProvider.notifier).toggle());
      return;
    }
    final details = _touchDoubleTapDetails;
    if (details == null || !mounted) return;
    final width = MediaQuery.sizeOf(context).width;
    final x = details.localPosition.dx;
    if (x < width / 3) {
      unawaited(_seekBy(Duration(seconds: -_seekBackSeconds)));
    } else if (x > width * 2 / 3) {
      unawaited(_seekBy(Duration(seconds: _seekForwardSeconds)));
    } else {
      _playOrPauseLocal();
    }
    _showControls();
  }

  Future<void> _confirmExit() async {
    if (_confirmingExit || _routePopScheduled || !mounted) return;
    if (_engineHandoffInProgress) {
      if (_handoffAttemptActive || !_handoffReleaseFailed) return;
      final navigator = Navigator.of(context);
      final position = _pendingHandoffPosition ?? Duration.zero;
      if (await _prepareForEngineHandoff(position)) {
        await _popPlayerRouteAfterHandoff(navigator);
      }
      return;
    }
    _confirmingExit = true;
    _startupPlay.cancel();
    // The HUD idle timer belongs to the player route, not the modal. If it
    // fires while the confirmation is open it hides the controls and requests
    // the video surface focus through the dialog on some Android TV devices.
    _controlsTimer?.cancel();
    final wasPlaying = _player.state.playing;
    final shouldTemporarilyPause = wasPlaying && !_guestControlsLocked;
    bool? exit;
    try {
      if (shouldTemporarilyPause) {
        // A decoder that is already failing may reject pause. Exiting must
        // remain reachable even in that state, so the dialog is independent
        // of a successful pause acknowledgement.
        await runBestEffortPlayerCleanup(
          () => _trackPlayerMutation(() async {
            await _player.pause();
          }),
          timeout: _playerExitPauseTimeout,
        );
      }
      if (!mounted) return;
      exit = await _withHudAutoHideSuspended(
        () => showPlayerExitConfirmation(context),
      );
    } catch (_) {
      // A transient route/dialog failure must not permanently consume Back.
      exit = false;
    } finally {
      _confirmingExit = false;
    }
    if (!mounted) return;
    if (exit == true) {
      ref
          .read(watchPartyControllerProvider.notifier)
          .hostStartedBrowsing(_watchPartyPlayback);
      final navigator = Navigator.of(context);
      final position = _effectiveHandoffPosition();
      _pendingHandoffPosition = position;
      if (await _prepareForEngineHandoff(position)) {
        await _popPlayerRouteAfterHandoff(navigator);
      }
    } else {
      // A role/media change can begin a route handoff while this dialog is
      // open. Dismissing it must not resume an engine already being released,
      // or override the new host after this participant became a guest.
      if (_engineHandoffInProgress || _playerReleasedForHandoff) return;
      if (shouldTemporarilyPause && !_guestControlsLocked) {
        await runBestEffortPlayerCleanup(
          () => _trackPlayerMutation(() async {
            await _player.play();
          }),
          timeout: _playerExitPauseTimeout,
        );
      }
      if (mounted && !_engineHandoffInProgress) {
        _showControls(focusControls: true);
      }
    }
  }

  Future<void> _releaseAfterUnexpectedRouteDispose() async {
    _recordPlayerTeardownStage('cleanup_started');
    final released = await _handoffRelease.release(() async {
      final commandsDrained = await runBestEffortPlayerCleanup(() async {
        await _waitForPlayerMutations().timeout(_playerMutationReleaseTimeout);
      }, timeout: _playerMutationReleaseTimeout);
      _recordPlayerTeardownStage(
        'commands_drained',
        completed: commandsDrained,
      );
      final stopped = await runBestEffortPlayerCleanup(() async {
        await _player.stop();
      }, timeout: _playerStopReleaseTimeout);
      _recordPlayerTeardownStage('stop_finished', completed: stopped);
      await _detachAndroidVideoOutputBeforeRelease();
      _recordPlayerTeardownStage('native_release_started');
      await _player.dispose();
      _recordPlayerTeardownStage('native_release_completed', completed: true);
    });
    if (!released) {
      // All dependencies used here were cached during initState. Never read a
      // provider after widget disposal begins. The shared recorder admits only
      // its fixed category and scalar/allowlisted release fields, and also
      // forwards its typed failure through opted-in handled-error reporting.
      _recordPlayerReleaseDiagnostic(status: 'failed');
      return;
    }
    final media3Release = _player is Media3PlatformPlayer
        ? (_player as Media3PlatformPlayer).releaseDiagnostic
        : const <String, Object?>{};
    if (media3Release['status'] == 'completed_after_wait') {
      _recordPlayerReleaseDiagnostic(status: 'completed_after_wait');
    }
  }

  @override
  void dispose() {
    _startupPlay.cancel();
    _removeWindowsLifecycle?.call();
    _desktopSubtitleSubscription?.cancel();
    _desktopWorkflowSubscription?.cancel();
    unawaited(_desktopMiniController?.set(false));
    _presencePresentationGeneration++;
    _presencePresentationSubscription?.close();
    if (_diagnosticLastOutcome != PlaybackDiagnosticOutcome.failed &&
        _diagnosticLastOutcome != PlaybackDiagnosticOutcome.completed) {
      _recordDiagnosticOutcome(
        _reportedPlaybackSuccess
            ? PlaybackDiagnosticOutcome.exitedAfterStart
            : PlaybackDiagnosticOutcome.exitedBeforeStart,
      );
    }
    unawaited(
      AndroidTvBridge.instance.recordPlayerCrashPhase(
        media3: _usesMedia3,
        phase: PlayerCrashPhase.routeDisposed,
      ),
    );
    WidgetsBinding.instance.removeObserver(this);
    _playbackPerformance.dispose();
    _bufferingSubscription?.cancel();
    _watchPartyRouteHandoff.unbind(_watchPartyRouteHandoffOwner);
    _watchPartyPlayback.unbindEngine(_watchPartyHandle);
    if (_ownsWatchPartyPlayback) unawaited(_watchPartyPlayback.dispose());
    _skipLoadTimer?.cancel();
    _durationSubscription?.cancel();
    if (!_preserveNextEpisodePreparation && _catalogEpisodeNumber != null) {
      final request = _nextEpisodePreparationRequest();
      unawaited(
        _nextEpisodePreparation.abandon(
          request.mediaId,
          request.currentEpisode,
          currentRequest: request,
        ),
      );
    }
    if (!_engineHandoffInProgress && !_playerReleasedForHandoff) {
      unawaited(
        _persistPlayback(
          _effectiveHandoffPosition(),
          force: true,
          refreshProviders: false,
        ),
      );
      unawaited(_saveSeriesPreferences());
    }
    if (!_nativePlaybackStateClearedForHandoff) {
      unawaited(AndroidTvBridge.instance.clearMediaSession());
      unawaited(AndroidTvBridge.instance.clearPreferredFrameRate());
    }
    _controlsTimer?.cancel();
    _hiddenHudDpadSeek.dispose();
    _videoWatchdog?.cancel();
    _performanceWatchdog?.cancel();
    if (!_engineHandoffInProgress) {
      _progressSubscription?.cancel();
      _tracksSubscription?.cancel();
      _errorSubscription?.cancel();
      _completedSubscription?.cancel();
      _videoParamsSubscription?.cancel();
      _playingSubscription?.cancel();
      _mediaActionSubscription?.cancel();
      _sourceDiscoverySubscription?.cancel();
    }
    // Unexpected route disposal does not pass through the awaited handoff
    // path. Close the mutation gate before releasing libmpv and join any
    // already-running async track callback inside the release coordinator.
    _engineHandoffInProgress = true;
    _playerRootFocus.dispose();
    _transportFocusScope.dispose();
    _playControlFocus.dispose();
    _progressControlFocus.dispose();
    _skipControlFocus.dispose();
    _watchTogetherFocus.dispose();
    _playbackSpeedFocus.dispose();
    if (!_playerReleasedForHandoff) {
      unawaited(_releaseAfterUnexpectedRouteDispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final watchPartyEnabled = ref.watch(
      settingsPreferencesProvider.select(
        (preferences) => preferences.showWatchTogether,
      ),
    );
    return PopScope(
      canPop: _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_playbackErrorVisible) {
            _dismissPlaybackError();
          } else {
            unawaited(_confirmExit());
          }
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: DesktopPlaybackShortcuts(
          enabled: !_engineHandoffInProgress && !_playbackErrorVisible,
          onToggle: _playOrPauseLocal,
          onFullscreen: () =>
              unawaited(ref.read(desktopFullscreenProvider.notifier).toggle()),
          onSeek: (direction) => unawaited(
            _seekBy(
              Duration(
                seconds: direction < 0
                    ? -_seekBackSeconds
                    : _seekForwardSeconds,
              ),
            ),
          ),
          onVolume: (delta) =>
              unawaited(_setDesktopVolume(_player.state.volume + delta)),
          onMute: _muteDesktopVolume,
          onPreviousEpisode: _previousEpisodeControlEnabled
              ? () => unawaited(_playPreviousEpisode())
              : null,
          onNextEpisode: _nextEpisodeControlEnabled
              ? () => unawaited(_playNextEpisode())
              : null,
          onAudio: _openAudioTrackPicker,
          onSubtitles: _openSubtitleTrackPicker,
          onOptions: _openPlaybackMenu,
          onPicture: _cycleFit,
          onCompatibilityDecoder: () {
            if (_blockGuestLocalControl()) return;
            if (_softwareFallbackUsed) {
              _showTrackMessage(
                _tr('Compatibility decoder is already enabled'),
              );
            } else {
              unawaited(
                _switchDecoder(
                  PlaybackDecoderMode.software,
                  reason: 'User selected the compatibility decoder.',
                ),
              );
            }
          },
          onSkipSegment: _canSkipNow
              ? () => unawaited(_skipCurrentSegment())
              : null,
          child: Focus(
            focusNode: _playerRootFocus,
            autofocus: true,
            onKeyEvent: _handleKey,
            child: PlayerSurfaceInteractions(
              desktop: PlatformCapabilities.windows,
              onTogglePlayback: _handleDesktopSurfaceTap,
              onToggleHud: _handleSurfaceTap,
              onPointerActivity: () {
                if (!_engineHandoffInProgress &&
                    !_playbackErrorVisible &&
                    ModalRoute.of(context)?.isCurrent == true) {
                  _showControls(pointerInteraction: true);
                }
              },
              onDoubleTapDown: (details) => _touchDoubleTapDetails = details,
              onDoubleTap: _handleSurfaceDoubleTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!_engineHandoffInProgress && _media3Player != null)
                    Media3VideoSurface(
                      player: _media3Player!,
                      fit: _videoFit,
                      useSurfaceView: _media3SurfaceViewEnabled,
                    )
                  else if (!_engineHandoffInProgress)
                    Video(
                      controller: _controller!,
                      controls: NoVideoControls,
                      fit: _videoFit,
                      subtitleViewConfiguration: SubtitleViewConfiguration(
                        style: TextStyle(
                          color: _captionTextColor,
                          fontSize: _subtitleSize,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(
                              color: Colors.black,
                              blurRadius: 5,
                              offset: Offset(2, 2),
                            ),
                          ],
                          backgroundColor: _highContrastSubtitles
                              ? const Color(0xDD000000)
                              : _captionBackgroundColor,
                        ),
                      ),
                    )
                  else
                    ColoredBox(
                      key: ValueKey('mpv-engine-handoff-shield'),
                      color: Colors.black,
                      child: _handoffReleaseFailed
                          ? PlayerReleaseRecoveryPanel(
                              onRetry: () => unawaited(_confirmExit()),
                            )
                          : Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    color: palette.secondaryAccent,
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    _tr('Closing player…'),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ],
                              ),
                            ),
                    ),
                  if (!_engineHandoffInProgress && _playbackError == null)
                    StreamBuilder<bool>(
                      stream: _player.stream.buffering,
                      initialData: _player.state.buffering,
                      builder: (context, snapshot) {
                        if (snapshot.data != true) {
                          return const SizedBox.shrink();
                        }
                        return Center(
                          child: CircularProgressIndicator(
                            color: palette.secondaryAccent,
                          ),
                        );
                      },
                    ),
                  if (!_engineHandoffInProgress)
                    Positioned(
                      left: 34 + MediaQuery.paddingOf(context).left,
                      right: 34 + MediaQuery.paddingOf(context).right,
                      top: 28 + MediaQuery.paddingOf(context).top,
                      child: StreamBuilder<bool>(
                        stream: _player.stream.playing,
                        initialData: _player.state.playing,
                        builder: (context, snapshot) {
                          final paused = snapshot.data == false;
                          return PlayerPausedMetadataOverlay(
                            visible:
                                !ref.watch(desktopMiniPlayerProvider) &&
                                _controlsVisible &&
                                _playerHasStartedPlayback &&
                                paused &&
                                !_completionHandled &&
                                _playbackError == null,
                            episodeTitle: _pausedHudEpisodeTitle,
                            episodeNumber: _catalogEpisodeNumber,
                            descriptionMaxWidth:
                                MediaQuery.sizeOf(context).width * .5,
                            description: _pausedHudDescription,
                          );
                        },
                      ),
                    ),
                  if (!_engineHandoffInProgress)
                    ExcludeFocus(
                      excluding: !_controlsVisible || _playbackErrorVisible,
                      child: IgnorePointer(
                        ignoring: !_controlsVisible || _playbackErrorVisible,
                        child: AnimatedOpacity(
                          opacity: _controlsVisible && !_playbackErrorVisible
                              ? 1
                              : 0,
                          duration: _controlsVisible
                              ? Duration.zero
                              : TetoUiMotion.duration(
                                  context,
                                  TetoUiMotion.hud,
                                ),
                          curve: TetoUiMotion.curve,
                          child: FocusScope(
                            node: _transportFocusScope,
                            child: _UnifiedMpvPlayerChrome(
                              onMute: _muteDesktopVolume,
                              desktopControls: PlatformCapabilities.windows
                                  ? DesktopPlayerTools(
                                      volume: _player.stream.volume,
                                      initialVolume: _player.state.volume,
                                      onInteraction:
                                          _handlePlayerHudInteraction,
                                      onVolume: (value) =>
                                          unawaited(_setDesktopVolume(value)),
                                      onMute: _muteDesktopVolume,
                                      onVolumeInteractionChanged:
                                          _handleDesktopVolumeInteraction,
                                    )
                                  : null,
                              onBack: PlatformCapabilities.windows
                                  ? () => unawaited(_confirmExit())
                                  : null,
                              player: _player,
                              backdropBlurEnabled:
                                  _controlsVisible && !_playbackErrorVisible,
                              engineKey: _engineKey,
                              title: widget.title,
                              streamLabel:
                                  _currentStream.providerName ??
                                  '${widget.debridService.displayName} stream',
                              partyStatus: watchPartyPlayerStatus(
                                ref.read(watchPartyControllerProvider),
                                compact: true,
                                localizations: _uiLocalizations,
                              ),
                              watchingCount: _watchPartyWatchingCount,
                              playbackControlsLocked: _guestControlsLocked,
                              playFocusNode: _playControlFocus,
                              progressFocusNode: _progressControlFocus,
                              seekBackSeconds: _seekBackSeconds,
                              seekForwardSeconds: _seekForwardSeconds,
                              onSeek: _seekTo,
                              onSeekPreview:
                                  supportsProvisionalSeekPreview(_currentStream)
                                  ? (target) {
                                      unawaited(_seekTo(target));
                                    }
                                  : null,
                              onRewind: () =>
                                  _seekBy(Duration(seconds: -_seekBackSeconds)),
                              onPlayPause: _playOrPauseLocal,
                              onForward: () => _seekBy(
                                Duration(seconds: _seekForwardSeconds),
                              ),
                              onPreviousEpisode: _hasPreviousEpisodeControl
                                  ? () => unawaited(_playPreviousEpisode())
                                  : null,
                              previousEpisodeEnabled:
                                  _previousEpisodeControlEnabled,
                              onNextEpisode: _hasNextEpisodeControl
                                  ? () => unawaited(_playNextEpisode())
                                  : null,
                              nextEpisodeEnabled: _nextEpisodeControlEnabled,
                              onAudio: _openAudioTrackPicker,
                              onSubtitles: _openSubtitleTrackPicker,
                              onSaveSeriesCaptions: () =>
                                  unawaited(_saveCurrentCaptionsForSeries()),
                              onFit: _cycleFit,
                              playbackRate: _playbackRate,
                              onPlaybackSpeed: _openPlaybackSpeedPicker,
                              playbackSpeedFocusNode: _playbackSpeedFocus,
                              playbackSpeedEnabled: !_watchPartyActive,
                              onSources:
                                  _animeFeaturesEnabled &&
                                      (_currentStream.isWebStream ||
                                          _currentStream.isDirectTorrent)
                                  ? _openStreamSourcePicker
                                  : null,
                              onWatchTogether: watchPartyEnabled
                                  ? _openWatchParty
                                  : null,
                              watchTogetherFocusNode: _watchTogetherFocus,
                              onInteraction: _handlePlayerHudInteraction,
                              onScrubInteractionChanged:
                                  _handleProgressScrubInteraction,
                              onOptions: _openPlaybackMenu,
                              onDismiss: _hideControls,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!_playbackErrorVisible &&
                      !_guestControlsLocked &&
                      _canSkipNow &&
                      _activeSkip != null)
                    AnimatedPositioned(
                      duration: TetoUiMotion.duration(
                        context,
                        TetoUiMotion.reveal,
                      ),
                      curve: Curves.easeOutCubic,
                      right: MediaQuery.sizeOf(context).width < 720 ? 18 : 38,
                      bottom: playerSkipOverlayBottomInset(
                        viewport: MediaQuery.sizeOf(context),
                        desktopControls: PlatformCapabilities.windows,
                        controlsVisible: _controlsVisible,
                        safeAreaBottom: MediaQuery.paddingOf(context).bottom,
                        textScaleFactor: MediaQuery.textScalerOf(
                          context,
                        ).scale(1),
                        expandedHeader:
                            _watchPartyStatus != null ||
                            _watchPartyWatchingCount != null,
                        scrubbing: _progressScrubActive,
                      ),
                      child: TetoSkipSegmentOverlay(
                        key: ValueKey(
                          'player-skip-${skipSegmentKey(_activeSkip!)}',
                        ),
                        focusNode: _skipControlFocus,
                        controlsVisible: _controlsVisible,
                        hudInteractionVersion: _skipHudInteractionVersion,
                        onHidden: () {
                          if (_skipControlFocus.hasFocus) {
                            _playControlFocus.requestFocus();
                          }
                        },
                        label: _tr(_activeSkip!.actionLabel),
                        onPressed: () {
                          _handlePlayerHudInteraction();
                          unawaited(_skipCurrentSegment());
                        },
                      ),
                    ),
                  if (_playbackErrorVisible)
                    Positioned.fill(
                      child: PlayerPlaybackErrorPanel(
                        message: _playbackError!,
                        resumePosition: _effectiveHandoffPosition(),
                        controlsLocked: _guestControlsLocked,
                        onRetry: () => unawaited(_retryCurrentStream()),
                        onNextStream: _animeFeaturesEnabled
                            ? _retryNextStreamAfterError
                            : null,
                        onChooseStream: _animeFeaturesEnabled
                            ? () => unawaited(_returnToStreamPicker())
                            : null,
                        onOptions: () => unawaited(_openPlaybackMenu()),
                        onDismiss: _dismissPlaybackError,
                        onExit: () => unawaited(_confirmExit()),
                      ),
                    ),
                  if (_trackMessage case final message?
                      when !_playbackErrorVisible)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.playerSurface(
                            defaultColor: const Color(0xEE0A0A0A),
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          message,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnifiedMpvPlayerChrome extends ConsumerWidget {
  const _UnifiedMpvPlayerChrome({
    required this.player,
    required this.onMute,
    required this.backdropBlurEnabled,
    required this.engineKey,
    required this.title,
    required this.streamLabel,
    this.partyStatus,
    this.watchingCount,
    required this.playbackControlsLocked,
    required this.playFocusNode,
    required this.progressFocusNode,
    required this.seekBackSeconds,
    required this.seekForwardSeconds,
    required this.onSeek,
    this.onSeekPreview,
    required this.onRewind,
    required this.onPlayPause,
    required this.onForward,
    this.onPreviousEpisode,
    this.previousEpisodeEnabled = true,
    this.onNextEpisode,
    this.nextEpisodeEnabled = true,
    required this.onAudio,
    required this.onSubtitles,
    required this.onSaveSeriesCaptions,
    required this.onFit,
    required this.playbackRate,
    required this.onPlaybackSpeed,
    required this.playbackSpeedFocusNode,
    required this.playbackSpeedEnabled,
    this.onSources,
    this.onWatchTogether,
    required this.watchTogetherFocusNode,
    required this.onInteraction,
    required this.onScrubInteractionChanged,
    required this.onOptions,
    required this.onDismiss,
    this.desktopControls,
    this.onBack,
  });

  final Player player;
  final VoidCallback onMute;
  final Widget? desktopControls;
  final VoidCallback? onBack;
  final bool backdropBlurEnabled;
  final String engineKey;
  final String title;
  final String streamLabel;
  final String? partyStatus;
  final int? watchingCount;
  final bool playbackControlsLocked;
  final FocusNode playFocusNode;
  final FocusNode progressFocusNode;
  final int seekBackSeconds;
  final int seekForwardSeconds;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration>? onSeekPreview;
  final VoidCallback onRewind;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;
  final VoidCallback? onPreviousEpisode;
  final bool previousEpisodeEnabled;
  final VoidCallback? onNextEpisode;
  final bool nextEpisodeEnabled;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback onSaveSeriesCaptions;
  final VoidCallback onFit;
  final double playbackRate;
  final VoidCallback onPlaybackSpeed;
  final FocusNode playbackSpeedFocusNode;
  final bool playbackSpeedEnabled;
  final VoidCallback? onSources;
  final VoidCallback? onWatchTogether;
  final FocusNode watchTogetherFocusNode;
  final VoidCallback onInteraction;
  final ValueChanged<bool> onScrubInteractionChanged;
  final VoidCallback onOptions;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder<VideoParams>(
      key: ObjectKey(player),
      stream: player.stream.videoParams,
      initialData: player.state.videoParams,
      builder: (context, videoSnapshot) => StreamBuilder<Duration>(
        stream: player.stream.position,
        initialData: player.state.position,
        builder: (context, positionSnapshot) => StreamBuilder<Duration>(
          stream: player.stream.duration,
          initialData: player.state.duration,
          builder: (context, durationSnapshot) => StreamBuilder<bool>(
            stream: player.stream.playing,
            initialData: player.state.playing,
            builder: (context, playingSnapshot) =>
                ref.watch(desktopMiniPlayerProvider)
                ? DesktopMiniPlayerChrome(
                    title: title,
                    partyStatus: partyStatus,
                    watchingCount: watchingCount,
                    videoResolution: PlayerVideoResolution.fromDimensions(
                      videoSnapshot.data?.w,
                      videoSnapshot.data?.h,
                    ),
                    playing: playingSnapshot.data ?? false,
                    position: positionSnapshot.data ?? Duration.zero,
                    duration: durationSnapshot.data ?? Duration.zero,
                    onPlay: onPlayPause,
                    onSeek: onSeek,
                    onMute: onMute,
                    onBack: onBack,
                    locked: playbackControlsLocked,
                  )
                : TetoPlayerChrome(
                    videoResolution: PlayerVideoResolution.fromDimensions(
                      videoSnapshot.data?.w,
                      videoSnapshot.data?.h,
                    ),
                    desktopControls: desktopControls,
                    onBack: onBack,
                    engineKey: engineKey,
                    backdropBlurEnabled: backdropBlurEnabled,
                    partyStatus: partyStatus,
                    watchingCount: watchingCount,
                    playbackControlsLocked: playbackControlsLocked,
                    title: title,
                    streamLabel: streamLabel,
                    position: positionSnapshot.data ?? Duration.zero,
                    duration: durationSnapshot.data ?? Duration.zero,
                    isPlaying: playingSnapshot.data ?? false,
                    playFocusNode: playFocusNode,
                    progressFocusNode: progressFocusNode,
                    seekBackSeconds: seekBackSeconds,
                    seekForwardSeconds: seekForwardSeconds,
                    onSeek: onSeek,
                    onSeekPreview: onSeekPreview,
                    onRewind: onRewind,
                    onPlayPause: onPlayPause,
                    onForward: onForward,
                    onPreviousEpisode: onPreviousEpisode,
                    previousEpisodeEnabled: previousEpisodeEnabled,
                    onNextEpisode: onNextEpisode,
                    nextEpisodeEnabled: nextEpisodeEnabled,
                    onAudio: onAudio,
                    onSubtitles: onSubtitles,
                    onSaveSeriesCaptions: onSaveSeriesCaptions,
                    onPicture: onFit,
                    onPlaybackSpeed: onPlaybackSpeed,
                    playbackSpeed: playbackRate,
                    playbackSpeedFocusNode: playbackSpeedFocusNode,
                    playbackSpeedEnabled: playbackSpeedEnabled,
                    onSources: onSources,
                    onWatchTogether: onWatchTogether,
                    watchTogetherFocusNode: watchTogetherFocusNode,
                    onInteraction: onInteraction,
                    onScrubInteractionChanged: onScrubInteractionChanged,
                    onOptions: onOptions,
                    onDismiss: onDismiss,
                    footerHint: desktopControls == null
                        ? 'D-pad controls  |  J/L seek  |  Menu/Y options'
                        : desktopPlaybackShortcutHint(
                            DesktopShortcutScope.bindingsOf(context),
                          ),
                  ),
          ),
        ),
      ),
    );
  }
}

class PlayerPlaybackOptionsDialog extends StatelessWidget {
  const PlayerPlaybackOptionsDialog({
    super.key,
    this.usesMedia3 = false,
    required this.decoderMode,
    required this.videoFit,
    required this.playbackRate,
    required this.playbackSpeedEnabled,
    required this.subtitleSize,
    required this.subtitlePosition,
    required this.subtitleDelayMs,
    required this.audioDelayMs,
    required this.highContrastSubtitles,
    required this.hasAlternateStreams,
    required this.hasDirectSources,
    required this.canOpenExternally,
  });

  final bool usesMedia3;
  final PlaybackDecoderMode decoderMode;
  final BoxFit videoFit;
  final double playbackRate;
  final bool playbackSpeedEnabled;
  final double subtitleSize;
  final int subtitlePosition;
  final int subtitleDelayMs;
  final int audioDelayMs;
  final bool highContrastSubtitles;
  final bool hasAlternateStreams;
  final bool hasDirectSources;
  final bool canOpenExternally;

  void _close(BuildContext context, String type, Object value) {
    Navigator.of(context).pop<_PlaybackMenuResult>((type: type, value: value));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final panel = SafeArea(
      child: SingleChildScrollView(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: PlatformCapabilities.windows ? 440 : 900,
          ),
          padding: EdgeInsets.all(PlatformCapabilities.windows ? 14 : 22),
          decoration: BoxDecoration(
            color: palette.playerSurface(),
            borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
            border: Border.all(color: TetoBoxStyle.outline(palette)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.tune_rounded, color: palette.accentBright),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          context.tr("Playback options"),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    context.tr("Changes apply immediately"),
                    style: TextStyle(color: palette.mutedText, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _OptionSection(
                title: context.tr('Audio & captions'),
                children: [
                  _OptionChip(
                    label: context.tr('Audio'),
                    icon: Icons.audiotrack_rounded,
                    onPressed: () => _close(context, 'audio', true),
                  ),
                  _OptionChip(
                    label: context.tr('Closed captions'),
                    icon: Icons.closed_caption_rounded,
                    onPressed: () => _close(context, 'captions', true),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("DECODER"),
                children: [
                  for (final mode in PlaybackDecoderMode.values.where(
                    (mode) =>
                        !usesMedia3 ||
                        mode != PlaybackDecoderMode.hardwareDirect,
                  ))
                    _OptionChip(
                      label: context.tr(playbackDecoderLabel(mode)),
                      selected: decoderMode == mode,
                      autofocus: decoderMode == mode,
                      onPressed: () => _close(context, 'decoder', mode),
                    ),
                  _OptionChip(
                    label: context.tr("Restart stream"),
                    icon: Icons.refresh_rounded,
                    onPressed: () => _close(context, 'retry', true),
                  ),
                  if (hasAlternateStreams)
                    _OptionChip(
                      label: context.tr("Try next stream"),
                      icon: Icons.swap_horiz_rounded,
                      onPressed: () => _close(context, 'nextStream', true),
                    ),
                  if (hasDirectSources)
                    _OptionChip(
                      label: context.tr("Sources & quality"),
                      icon: Icons.video_library_rounded,
                      onPressed: () => _close(context, 'sources', true),
                    ),
                  if (canOpenExternally)
                    _OptionChip(
                      label: context.tr("Open externally"),
                      icon: Icons.open_in_new_rounded,
                      onPressed: () => _close(context, 'external', true),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("PICTURE"),
                children: [
                  _OptionChip(
                    label: context.tr("Fit"),
                    selected: videoFit == BoxFit.contain,
                    onPressed: () => _close(context, 'fit', BoxFit.contain),
                  ),
                  _OptionChip(
                    label: context.tr("Fill screen"),
                    selected: videoFit == BoxFit.cover,
                    onPressed: () => _close(context, 'fit', BoxFit.cover),
                  ),
                  _OptionChip(
                    label: context.tr("Stretch"),
                    selected: videoFit == BoxFit.fill,
                    onPressed: () => _close(context, 'fit', BoxFit.fill),
                  ),
                ],
              ),
              if (playbackSpeedEnabled) ...[
                const SizedBox(height: 12),
                _OptionSection(
                  title: context.tr("SPEED"),
                  children: [
                    for (final rate in playerPlaybackSpeedValues)
                      _OptionChip(
                        label: playerPlaybackSpeedLabel(rate),
                        selected: playbackRate == rate,
                        onPressed: () => _close(context, 'rate', rate),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("SUBTITLE SIZE"),
                children: [
                  for (final size in playerCaptionSizeValues)
                    _OptionChip(
                      label: playerCaptionSizeLabel(size),
                      selected: subtitleSize == size,
                      onPressed: () => _close(context, 'subtitleSize', size),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("SUBTITLE STYLE"),
                children: [
                  _OptionChip(
                    label: context.tr('Caption Studio'),
                    icon: Icons.tune_rounded,
                    onPressed: () => _close(context, 'captionStudio', true),
                  ),
                  for (final position in const [78, 90, 100])
                    _OptionChip(
                      label: switch (position) {
                        78 => context.tr("Higher"),
                        90 => context.tr("Raised"),
                        _ => context.tr("Bottom"),
                      },
                      selected: subtitlePosition == position,
                      onPressed: () =>
                          _close(context, 'subtitlePosition', position),
                    ),
                  _OptionChip(
                    label: highContrastSubtitles
                        ? context.tr("High contrast on")
                        : context.tr("High contrast off"),
                    selected: highContrastSubtitles,
                    onPressed: () =>
                        _close(context, 'contrast', !highContrastSubtitles),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("SUBTITLE SYNC"),
                children: [
                  for (final delay in const [-500, -250, 0, 250, 500])
                    _OptionChip(
                      label: context.tr("Subs {value1}{value2}ms", {
                        'value1': delay > 0 ? '+' : '',
                        'value2': delay,
                      }),
                      selected: subtitleDelayMs == delay,
                      onPressed: () => _close(context, 'subtitleDelay', delay),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _OptionSection(
                title: context.tr("AUDIO SYNC"),
                children: [
                  for (final delay in const [-250, 0, 250])
                    _OptionChip(
                      label: context.tr("Audio {value1}{value2}ms", {
                        'value1': delay > 0 ? '+' : '',
                        'value2': delay,
                      }),
                      selected: audioDelayMs == delay,
                      onPressed: () => _close(context, 'audioDelay', delay),
                    ),
                  if (usesMedia3)
                    Text(
                      context.tr(
                        'Audio timing adjustments use decoded audio instead of passthrough. Positive offsets delay; negative offsets advance.',
                      ),
                      style: TextStyle(color: palette.mutedText, fontSize: 12),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (PlatformCapabilities.windows) {
      return TetoAnchoredPanel(
        maxWidth: 440,
        maxHeight: 560,
        child: Material(type: MaterialType.transparency, child: panel),
      );
    }
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: panel,
    );
  }
}

class _OptionSection extends StatelessWidget {
  const _OptionSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final label = Text(
          title,
          style: TextStyle(
            color: palette.mutedText,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        );
        final options = Wrap(spacing: 7, runSpacing: 7, children: children);
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, const SizedBox(height: 7), options],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 112, child: label),
            Expanded(child: options),
          ],
        );
      },
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool selected;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final foreground = selected
        ? palette.playerPrimaryActionText()
        : palette.playerPrimaryText();
    if (PlatformCapabilities.windows) {
      return Tooltip(
        message: label,
        child: TextButton(
          autofocus: autofocus,
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: foreground,
            backgroundColor: selected
                ? palette.accent
                : palette.playerSelectableSurface(),
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final value?) ...[
                Icon(value, size: 16),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return TvFocusable(
      autofocus: autofocus,
      onPressed: onPressed,
      focusScale: 1.025,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        color: selected ? palette.accent : palette.playerSelectableSurface(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon case final value?) ...[
              Icon(value, size: 16),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DebridOnlyPlaybackScreen extends StatelessWidget {
  const DebridOnlyPlaybackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Scaffold(
      backgroundColor: palette.playerBackground(),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 68, color: palette.secondaryAccent),
            const SizedBox(height: 18),
            Text(
              context.tr("Playback blocked"),
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: 620,
              child: Text(
                context.tr(
                  "TetoTV only accepts streams resolved through a connected supported debrid account.",
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.mutedText, fontSize: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
