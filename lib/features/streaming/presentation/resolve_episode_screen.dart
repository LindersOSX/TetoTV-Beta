import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/player/application/playback_compatibility_feedback.dart';
import 'dart:async';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'dart:io';

import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/teto_status_banner.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/presentation/download_library_playback.dart';
import 'package:anime_tv/features/local_media/application/library_episode_source_service.dart';
import 'package:anime_tv/features/local_media/domain/library_episode_source.dart';
import 'package:anime_tv/features/downloads/application/downloaded_episode_source_service.dart';
import 'package:anime_tv/features/downloads/application/offline_catalog_providers.dart';
import 'package:anime_tv/features/downloads/data/android_direct_peer_download_worker.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/downloads/domain/downloaded_episode_asset.dart';
import 'package:anime_tv/features/downloads/domain/offline_media_metadata.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/web_stream_validator.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/presentation/library_tv_player_screen.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/streaming/application/debrid_resolver_factory.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/application/episode_release_search_cache.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/data/composite_release_source.dart';
import 'package:anime_tv/features/streaming/data/direct_torrent_stream_resolver.dart';
import 'package:anime_tv/features/streaming/data/real_debrid_client.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/episode_identity_guard.dart';
import 'package:anime_tv/features/streaming/domain/external_audio_track.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_preference.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/presentation/cached_download_file_dialog.dart';
import 'package:anime_tv/features/streaming/presentation/playback_setup_check.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_panel.dart';
import 'package:anime_tv/features/streaming/presentation/torrent_storage_guidance.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_source_descriptor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';

export 'package:anime_tv/features/streaming/application/episode_release_search_cache.dart'
    show configuredReleaseSourceProvider;
export 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';

typedef DebridStreamResolverFactory =
    StreamResolver Function({
      required DebridService service,
      required String token,
      required ReleaseSource source,
    });

final debridStreamResolverFactoryProvider =
    Provider<DebridStreamResolverFactory>((_) {
      return createDebridStreamResolver;
    });

typedef DirectTorrentStreamResolverFactory =
    StreamResolver Function({required ReleaseSource source});

final directTorrentStreamResolverFactoryProvider =
    Provider<DirectTorrentStreamResolverFactory>((_) {
      return ({required ReleaseSource source}) =>
          DirectTorrentStreamResolver(source);
    });

typedef DirectTorrentCapabilityReader =
    Future<DirectTorrentCapability> Function();

final directTorrentCapabilityReaderProvider =
    Provider<DirectTorrentCapabilityReader>((_) {
      return AndroidTvBridge.instance.getDirectTorrentCapability;
    });

String offlineDownloadPreparationMessage(Object error) {
  if (error is EpisodeIdentityMismatchException ||
      error is DebridProviderFailure ||
      error is DebridCacheMissException ||
      error is DebridCleanupFailureException) {
    return error.toString();
  }
  if (error is TimeoutException) {
    return 'The source provider took too long to prepare this download. Try again shortly.';
  }
  return 'This source could not be prepared for download. Try another source or check your streaming accounts.';
}

/// Provider availability, cache misses, throttling, and cleanup confirmation
/// failures are expected operational playback outcomes. They remain in the
/// bounded provider/playback diagnostics, but must not be mislabeled as an app
/// process crash by the anonymous handled-error reporter.
bool shouldRecordResolveCrashReport(Object error) =>
    error is! EpisodeIdentityMismatchException &&
    error is! DirectTorrentBusyException &&
    error is! DirectTorrentMetadataTimeoutException &&
    error is! DirectTorrentStorageException &&
    error is! DebridProviderFailure &&
    error is! DebridCacheMissException &&
    error is! DebridCleanupFailureException &&
    error is! WebStreamPreflightFailure;

/// A provider stream that failed the app-owned network/playability preflight.
///
/// This is expected source failover, not an application/process crash. Keep the
/// bounded reason code in provider diagnostics while preventing it from using
/// the anonymous crash-report quota.
class WebStreamPreflightFailure implements Exception {
  const WebStreamPreflightFailure(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'Web stream preflight failed ($reasonCode).';
}

String offlineDownloadPreparationReasonCode(Object error) {
  if (error is EpisodeIdentityMismatchException) return error.reasonCode;
  if (error is RealDebridException) {
    return 'real_debrid_${error.kind.name}';
  }
  if (error is DebridProviderFailure) {
    return 'debrid_${error.failureCategory.name}';
  }
  if (error is DebridCacheMissException) return 'debrid_cache_miss';
  if (error is DebridCleanupFailureException) return 'debrid_cleanup';
  if (error is TimeoutException) return 'timeout';
  if (error is FormatException) return 'invalid_response';
  return 'unexpected';
}

final webStreamPreflightProvider = Provider<WebStreamPreflight>(
  (_) => FeatureAvailability.webStreams
      ? const WebStreamValidator().validate
      : (_, _, {subtitleUri, audioTracks}) async {
          throw const WebStreamPreflightFailure('feature_unavailable');
        },
);

String _opaqueWebStreamIdentity(WebStreamResult stream) =>
    webStreamPlaybackVariantKey(stream);

String _boundedDiagnosticField(Object? value) {
  final safe = '${value ?? 'unknown'}'
      .replaceAll(RegExp(r'[^A-Za-z0-9._:-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_');
  return safe.length <= 80 ? safe : safe.substring(0, 80);
}

typedef LibraryPlaybackRouteOpener =
    Future<LibraryPlaybackResult?> Function(
      BuildContext context,
      LibraryPlaybackRequest request, {
      required bool automatic,
    });

final libraryPlaybackRouteOpenerProvider = Provider<LibraryPlaybackRouteOpener>(
  (_) => _openLibraryPlaybackRoute,
);

Future<LibraryPlaybackResult?> _openLibraryPlaybackRoute(
  BuildContext context,
  LibraryPlaybackRequest request, {
  required bool automatic,
}) async {
  LibraryPlaybackResult? result;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'library-episode-player'),
      builder: (_) => LibraryTvPlayerScreen(
        request: request,
        onPlaybackFinished: (value) => result = value,
        autoCloseOnPreparationFailure: automatic,
      ),
    ),
  );
  return result;
}

enum LibraryPlaybackRecoveryAction { finish, retryCompatibility, advanceSource }

LibraryPlaybackRecoveryAction libraryPlaybackRecoveryAction({
  required LibraryPlaybackResult? result,
  required bool supportsCompatibilityTranscode,
  required bool usedCompatibilityStream,
}) {
  if (result == null || !result.failed) {
    return LibraryPlaybackRecoveryAction.finish;
  }
  if (result.failureStage == LibraryPlaybackFailureStage.preparation) {
    return LibraryPlaybackRecoveryAction.advanceSource;
  }
  if (supportsCompatibilityTranscode && !usedCompatibilityStream) {
    return LibraryPlaybackRecoveryAction.retryCompatibility;
  }
  return LibraryPlaybackRecoveryAction.advanceSource;
}

class _LibraryPlaybackStartupException implements Exception {
  const _LibraryPlaybackStartupException();

  @override
  String toString() => 'Private library playback failed to start.';
}

typedef SeriesPreferencesWriter =
    Future<void> Function(int mediaId, SeriesPlaybackPreferences preferences);
typedef SeriesPreferencesReader =
    Future<SeriesPlaybackPreferences> Function(int mediaId);
typedef ResolveDeviceProfileReader = Future<TvDeviceProfile> Function();
typedef ResolveFailureCountsReader =
    Future<Map<String, int>> Function(String deviceKey);

final seriesPreferencesReaderProvider = Provider<SeriesPreferencesReader>(
  (_) => TetoTvDatabase.instance.seriesPreferences,
);

final seriesPreferencesWriterProvider = Provider<SeriesPreferencesWriter>(
  (_) => TetoTvDatabase.instance.saveSeriesPreferences,
);

final resolveDeviceProfileReaderProvider = Provider<ResolveDeviceProfileReader>(
  (_) => AndroidTvBridge.instance.getDeviceProfile,
);

final resolveFailureCountsReaderProvider = Provider<ResolveFailureCountsReader>(
  (ref) {
    final feedback = ref.watch(playbackCompatibilityFeedbackProvider);
    return (deviceKey) async => {
      ...await TetoTvDatabase.instance.failureCounts(deviceKey),
      ...await feedback.failureCounts(
        deviceKey,
        ref.read(settingsPreferencesProvider).preferredPlayer ==
                PreferredPlayer.media3
            ? 'media3'
            : 'mpv',
      ),
    };
  },
);

int tvPlaybackCompatibilityRank(
  ReleaseCandidate release, {
  TvDeviceProfile? device,
  int previousFailures = 0,
}) {
  return tvPlaybackCompatibilityScore(
    release,
    device: device,
    previousFailures: previousFailures,
  );
}

bool isTvSafeRelease(ReleaseCandidate release) =>
    tvPlaybackCompatibilityRank(release) == 0;

String debridCacheExhaustedMessage(DebridService service, int attempted) {
  final releases = attempted == 1 ? 'release' : '$attempted releases';
  return 'No instantly cached ${service.displayName} stream was found after '
      'checking $releases. TetoTV did not leave an uncached cloud download '
      'running.';
}

bool releaseMatchesStreamFilters(
  ReleaseCandidate release, {
  String language = 'all',
  String quality = 'any',
  String codec = 'any',
  String hdr = 'any',
  bool allowBatch = true,
}) {
  return automaticReleaseMatchesFilters(
    release,
    language: language,
    quality: quality,
    codec: codec,
    hdr: hdr,
    allowBatch: allowBatch,
  );
}

int compareStreamReleases(
  ReleaseCandidate left,
  ReleaseCandidate right, {
  TvDeviceProfile? device,
  Map<String, int> failureCounts = const {},
  String sortMode = 'compatibility',
  String? preferredProvider,
  String? preferredReleaseGroup,
  PlaybackAudioPreference? preferredAudio,
  String preferredAudioLanguage = 'auto',
  DebridStreamSort? rankingPreference,
}) {
  return compareAutomaticStreamReleases(
    left,
    right,
    device: device,
    failureCounts: failureCounts,
    sortMode: sortMode,
    preferredProvider: preferredProvider,
    preferredReleaseGroup: preferredReleaseGroup,
    preferredAudio: preferredAudio,
    preferredAudioLanguage: preferredAudioLanguage,
    rankingPreference: rankingPreference,
  );
}

int webStreamQualityRank(WebStreamResult stream) =>
    automaticWebStreamQualityRank(stream);

int compareWebStreamsByQuality(WebStreamResult left, WebStreamResult right) {
  return compareAutomaticWebStreamsByQuality(left, right);
}

int compareWebStreamsByAudioAndQuality(
  WebStreamResult left,
  WebStreamResult right,
  PlaybackAudioPreference preferredAudio,
) {
  return compareAutomaticWebStreamsByAudioAndQuality(
    left,
    right,
    preferredAudio,
  );
}

Iterable<String> _localStreamSearchTerms(String query) => query
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .map((term) => term.trim())
    .where((term) => term.isNotEmpty);

bool releaseMatchesLocalStreamSearch(ReleaseCandidate release, String query) {
  final terms = _localStreamSearchTerms(query);
  if (terms.isEmpty) return true;
  final searchable = [
    release.releaseName,
    release.provider,
    release.sourceId,
    release.quality,
    release.codec,
    release.sizeLabel,
    release.isDubbed ? 'dub dubbed dual audio' : 'sub subtitled',
    if (release.hasSubtitles) 'subtitles captions',
    if (release.isHdr) 'hdr',
    if (release.isBatch) 'batch',
    if (release.seeders > 0) '${release.seeders} seeders',
  ].whereType<String>().join(' ').toLowerCase();
  return terms.every(searchable.contains);
}

bool webStreamMatchesLocalSearch(WebStreamResult stream, String query) {
  final terms = _localStreamSearchTerms(query);
  if (terms.isEmpty) return true;
  final searchable = [
    stream.title,
    stream.providerName,
    stream.providerId,
    stream.quality,
    stream.subtitleLanguage,
    stream.uri.host,
    switch (stream.effectiveAudioCapability) {
      WebStreamAudioCapability.sub => 'sub subtitled',
      WebStreamAudioCapability.dub => 'dub dubbed english audio',
      WebStreamAudioCapability.subAndDub => 'sub dub dubbed dual multi audio',
      WebStreamAudioCapability.unknown => 'audio unknown',
    },
    if (stream.subtitleUri != null) 'subtitles captions',
  ].whereType<String>().join(' ').toLowerCase();
  return terms.every(searchable.contains);
}

bool libraryStreamMatchesLocalSearch(
  LibraryEpisodeSource source,
  String query,
) {
  final terms = _localStreamSearchTerms(query);
  if (terms.isEmpty) return true;
  final searchable = [
    source.title,
    source.subtitle,
    source.origin.name,
    'local library your media',
  ].join(' ').toLowerCase();
  return terms.every(searchable.contains);
}

bool downloadedStreamMatchesLocalSearch(
  DownloadedEpisodeAsset source,
  String query,
) {
  final terms = _localStreamSearchTerms(query);
  if (terms.isEmpty) return true;
  final job = source.job;
  final searchable = [
    job.seriesTitle,
    job.episodeTitle,
    job.sourceLabel,
    job.providerName,
    job.quality,
    job.audioLabel,
    'download downloaded offline local episode ${job.episode}',
  ].whereType<String>().join(' ').toLowerCase();
  return terms.every(searchable.contains);
}

/// A stable, episode-scoped revision for reacting to finished downloads.
///
/// Progress updates for unrelated, queued, or failed jobs intentionally do
/// not rebuild the source picker. A completed matching row does, including
/// changes made while this screen is already open.
String completedDownloadRevisionForEpisode(
  DownloadManagerState state, {
  required int anilistMediaId,
  required int episode,
  int? malMediaId,
  Iterable<String> seriesTitles = const [],
}) {
  final revisions = <String>[
    for (final job in state.jobs)
      if (job.status == DownloadJobStatus.completed &&
          downloadedJobMatchesEpisodeIdentity(
            job,
            anilistMediaId: anilistMediaId,
            malMediaId: malMediaId,
            episode: episode,
            seriesTitles: seriesTitles,
          ))
        '${job.id}|${job.updatedAt.microsecondsSinceEpoch}|'
            '${job.relativePath}|${job.expectedBytes}|${job.receivedBytes}',
  ]..sort();
  return '${state.initialized}|${revisions.join(';')}';
}

/// External caption/audio sidecars are not materialized by the offline worker.
/// Block these sources instead of saving an incomplete media file.
bool webStreamRequiresExternalSubtitleDownload(WebStreamResult stream) =>
    stream.subtitleUri != null || stream.externalAudioTracks.isNotEmpty;

/// Ranks automatic next-episode web candidates without changing the manual
/// picker order. The viewer's audio choice remains authoritative; within the
/// matching audio class, the exact provider used by the previous episode wins.
int compareAutoplayWebStreams(
  WebStreamResult left,
  WebStreamResult right, {
  required PlaybackAudioPreference preferredAudio,
  String? preferredWebProviderId,
  int? preferredQualityHeight,
  WebStreamQualityPreference qualityPreference =
      WebStreamQualityPreference.bestAvailable,
}) {
  return compareAutomaticAutoplayWebStreams(
    left,
    right,
    preferredAudio: preferredAudio,
    preferredWebProviderId: preferredWebProviderId,
    preferredQualityHeight: preferredQualityHeight,
    qualityPreference: qualityPreference,
  );
}

/// Automatic next-episode release affinity is deliberately stricter than the
/// manual picker preference: same provider or stable source + author/group,
/// then provider/source, author-only, and finally the existing global rank.
int compareAutoplayReleases(
  ReleaseCandidate left,
  ReleaseCandidate right, {
  TvDeviceProfile? device,
  Map<String, int> failureCounts = const {},
  String sortMode = 'compatibility',
  String? preferredProvider,
  String? preferredAuthor,
  String? preferredSourceId,
  String? existingPreferredProvider,
  String? existingPreferredReleaseGroup,
  PlaybackAudioPreference? preferredAudio,
  String preferredAudioLanguage = 'auto',
  DebridStreamSort? rankingPreference,
  int? preferredQualityHeight,
}) {
  return compareAutomaticAutoplayReleases(
    left,
    right,
    device: device,
    failureCounts: failureCounts,
    sortMode: sortMode,
    preferredProvider: preferredProvider,
    preferredAuthor: preferredAuthor,
    preferredSourceId: preferredSourceId,
    existingPreferredProvider: existingPreferredProvider,
    existingPreferredReleaseGroup: existingPreferredReleaseGroup,
    preferredAudio: preferredAudio,
    preferredAudioLanguage: preferredAudioLanguage,
    rankingPreference: rankingPreference,
    preferredQualityHeight: preferredQualityHeight,
  );
}

String? _normalizedProviderHint(String? value) =>
    _boundedHint(value, maxLength: 160)?.toLowerCase();

String? _normalizedAuthorHint(String? value) {
  final hint = _boundedHint(value, maxLength: 96);
  if (hint == null) return null;
  final extracted = releaseGroupKey(hint);
  if (extracted != null) return extracted;
  final normalized = hint
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  return normalized.isEmpty ? null : normalized;
}

String? _boundedHint(String? value, {required int maxLength}) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty || trimmed.length > maxLength) {
    return null;
  }
  return trimmed;
}

T _enumByName<T extends Enum>(List<T> values, String name, T fallback) {
  return values.where((value) => value.name == name).firstOrNull ?? fallback;
}

class _AutoplayCandidateTier {
  const _AutoplayCandidateTier({
    this.releases = const [],
    this.web = const [],
    this.library = const [],
    this.waiting = false,
  });

  final List<ReleaseCandidate> releases;
  final List<WebStreamResult> web;
  final List<LibraryEpisodeSource> library;
  final bool waiting;
}

class ResolveEpisodeScreen extends ConsumerStatefulWidget {
  const ResolveEpisodeScreen({
    required this.episode,
    this.preferredProvider,
    this.preferredAuthor,
    this.preferredSourceId,
    this.preferredWebProviderId,
    this.preferredQualityHeight,
    this.preferredAudio,
    this.watchPartyFollow = false,
    this.watchPartySourceClass,
    this.watchPartySourceFingerprint,
    this.watchPartySourceKey,
    this.clock = DateTime.now,
    super.key,
  });

  final EpisodeReference episode;
  final String? preferredProvider;
  final String? preferredAuthor;
  final String? preferredSourceId;
  final String? preferredWebProviderId;
  final int? preferredQualityHeight;
  final PlaybackAudioPreference? preferredAudio;
  final bool watchPartyFollow;
  final String? watchPartySourceClass;
  final String? watchPartySourceFingerprint;
  final String? watchPartySourceKey;
  final DateTime Function() clock;

  @override
  ConsumerState<ResolveEpisodeScreen> createState() =>
      _ResolveEpisodeScreenState();
}

// Each input record holds the source snapshots and the settings that actually
// affect its projection. Web progress alone should never re-rank torrents.
class _PickerMemo<T extends Object> {
  Object? _inputs;
  T? _value;

  T read(Object inputs, T Function() compute) {
    final value = _value;
    if (_inputs == inputs && value != null) return value;
    final next = compute();
    _inputs = inputs;
    return _value = next;
  }
}

class _PickerRows<T> {
  _PickerRows(this.items, String Function(T) rowIdentity)
    : keys = [for (final item in items) ValueKey(rowIdentity(item))] {
    for (var index = 0; index < keys.length; index++) {
      _indices.putIfAbsent(keys[index], () => index);
    }
  }

  final List<T> items;
  final List<ValueKey<String>> keys;
  final Map<Key, int> _indices = {};

  int? indexOf(Key key) => _indices[key];
}

typedef _TorrentPickerResults = ({
  _PickerRows<ReleaseCandidate> rows,
  List<DebridAccountHistoryItem> matchedHistory,
  List<DebridAccountHistoryItem> visibleHistory,
  Set<String> accountHashes,
});

enum _ManualRecoverySource { torrent, web }

enum _PickerFilterChange { audio, quality, size, reset }

typedef _EmptyPickerHint = ({
  String message,
  String label,
  VoidCallback onPressed,
});

class _ResolveEpisodeScreenState extends ConsumerState<ResolveEpisodeScreen> {
  final _hasTorrentForEpisode = _PickerMemo<bool>();
  final _torrentPickerResults = _PickerMemo<_TorrentPickerResults>();
  final _webPickerRows = _PickerMemo<_PickerRows<WebStreamResult>>();
  final _magnetController = TextEditingController();
  final _streamSearchController = TextEditingController();
  final _streamSearchFocusNode = FocusNode(debugLabel: 'stream-picker.search');
  bool _loadingAccount = true;
  bool _loadingReleases = false;
  bool _resolving = false;
  bool _showManual = false;
  bool _showAdvancedFilters = false;
  String _streamSearchQuery = '';
  double _progress = 0;
  String _status = 'Preparing…';
  String? _error;
  List<ReleaseCandidate> _releases = const [];
  List<WebStreamResult> _webStreams = const [];
  List<WebProviderFailure> _webFailures = const [];
  List<ReleaseSourceFailure> _releaseFailures = const [];
  List<LibraryEpisodeSource> _librarySources = const [];
  DownloadedEpisodeAsset? _downloadedAsset;
  List<String> _libraryFailures = const [];
  int _debridSourcesCompleted = 0;
  int _debridSourcesTotal = 0;
  int _webProvidersCompleted = 0;
  int _webProvidersTotal = 0;
  String _webDiagnosticSessionId = '';
  String _lastWebVisibilityDiagnosticSignature = '';
  List<String> _pendingDebridSources = const [];
  List<String> _pendingWebProviders = const [];
  int _releaseSearchGeneration = 0;
  int _downloadedAssetRefreshGeneration = 0;
  Set<DebridService> _connectedServices = const {};
  DebridService _debridService = DebridService.realDebrid;
  List<DebridAccountHistoryItem> _accountHistory = const [];
  bool _accountHistoryLoading = false;
  bool _accountHistoryFullLoaded = false;
  String? _accountHistoryError;
  String? _accountHistoryAccountDigest;
  bool _cachedMatchMenuOpening = false;
  bool _showAccountHistory = false;
  int _accountHistoryGeneration = 0;
  CancelToken? _accountHistoryCancelToken;
  _StreamLanguageFilter _languageFilter = _StreamLanguageFilter.dub;
  bool _languageFilterSelectedInPicker = false;
  _StreamQualityFilter _qualityFilter = _StreamQualityFilter.any;
  _StreamCodecFilter _codecFilter = _StreamCodecFilter.any;
  _StreamHdrFilter _hdrFilter = _StreamHdrFilter.any;
  _StreamSortMode _sortMode = _StreamSortMode.compatibility;
  bool _allowBatchStreams = true;
  SeriesPlaybackPreferences _seriesPreferences =
      const SeriesPlaybackPreferences();
  TvDeviceProfile _deviceProfile = const TvDeviceProfile.unknown();
  Map<String, int> _failureCounts = const {};
  ReleaseCandidate? _lastAttemptedRelease;
  int _resolveAttempt = 0;
  int _libraryResolveAttempt = 0;
  final Set<String> _failedResolveHashes = {};
  Set<String> _episodeRejectedHashes = const {};
  final Set<String> _failedAutoplayWebStreams = {};
  final _failedManualTorrents = <String>{};
  final _failedManualWeb = <String>{};
  _ManualRecoverySource? _manualRecoverySource;
  DirectTorrentStorageException? _torrentStorageFailure;
  int? _smallerTorrentLimit;
  final Set<String> _failedAutoPickLibrarySources = {};
  DateTime? _automaticResolveDeadline;
  bool _autoPlayStarted = false;
  bool _webSearchFinished = false;
  bool _webForegroundSearchFinished = false;
  bool _webSearchEnabled = false;
  bool _debridSearchFinished = false;
  bool _debridSearchEnabled = false;
  bool _librarySearchEnabled = false;
  bool _librarySearchFinished = true;
  bool _autoplayDebridExhausted = false;
  bool _autoplayBudgetExhausted = false;
  bool _preferredWebWaitExpired = false;
  bool _autoPickEnabledForOpen = false;
  bool _autoPickManualFallback = false;
  String? _autoPickNotice;
  bool _autoplayManualFallback = false;
  bool _returningFromResolver = false;
  bool _watchPartyDifferentSourceNotified = false;
  DirectTorrentCapability _torrentCapability =
      const DirectTorrentCapability.unsupported();
  bool get _directTorrentSupported => _torrentCapability.supported;
  bool _preparingDownload = false;
  bool _retryingWebProviders = false;
  Timer? _preferredWebWaitTimer;
  Timer? _autoPickDeadlineTimer;
  Timer? _webPickerRebuildTimer;

  static const _maxAutomaticResolveCandidates = 8;
  static const _automaticResolveTimeBudget = Duration(seconds: 45);
  static const _preferredWebProviderWaitBudget = Duration(seconds: 12);
  static const _webPickerRebuildInterval = Duration(milliseconds: 120);

  bool get _hasDebrid =>
      ref.read(settingsPreferencesProvider).debridStreamsEnabled &&
      _connectedServices.contains(_debridService);

  bool get _directTorrentEnabled =>
      ref.read(settingsPreferencesProvider).directTorrentStreamingEnabled &&
      _directTorrentSupported;

  bool get _canPlayTorrentReleases => _hasDebrid || _directTorrentEnabled;

  /// Existing Debrid playback remains the default whenever it is connected.
  /// Direct peer playback is used only when the user explicitly opted in and
  /// there is no usable Debrid account.
  bool get _useDirectTorrent => !_hasDebrid && _directTorrentEnabled;

  SettingsPreferences get _streamPreferences =>
      ref.read(settingsPreferencesProvider);

  String get _preferredSubtitleLanguageForPreparation {
    final settings = _streamPreferences;
    return preferredCaptionLanguageForPreparation(
      seriesLanguage: _seriesPreferences.subtitleLanguage,
      seriesPreferenceSet: _seriesPreferences.subtitlePreferenceSet,
      globalMode: settings.preferredCaptionMode,
      globalLanguage: settings.preferredCaptionLanguage,
    );
  }

  bool get _autoPickActive =>
      _autoPickEnabledForOpen && !_autoPickManualFallback;

  bool get _automaticSelectionActive =>
      widget.episode.autoPlay || _autoPickActive;

  /// Keeps one visual shell mounted while cached-release/Web candidates hand
  /// off through microtasks. The individual attempt flags briefly become
  /// false between candidates; rendering the picker/search state in that gap
  /// caused a full-screen flash on TVs.
  bool get _stableResolveShellVisible {
    if (_resolving) return true;
    if (_error != null ||
        _autoPickManualFallback ||
        _autoplayManualFallback ||
        _autoplayBudgetExhausted) {
      return false;
    }
    // Auto Pick owns the opening from the moment account/preferences loading
    // completes. Keeping this shell mounted while discovery chooses its first
    // priority tier prevents a one-frame flash of the manual picker.
    if (_autoPickActive &&
        (_loadingReleases || _autoPlayStarted || _automaticDiscoveryPending)) {
      return true;
    }
    final attemptedCandidate =
        _failedResolveHashes.isNotEmpty ||
        _failedAutoplayWebStreams.isNotEmpty ||
        _failedAutoPickLibrarySources.isNotEmpty;
    return attemptedCandidate &&
        (_automaticSelectionActive ||
            _automaticDiscoveryPending ||
            _lastAttemptedRelease != null);
  }

  bool get _automaticAllowsDebrid =>
      !_autoPickActive ||
      _streamPreferences.effectiveAutoPickSourcePriority.contains(
        AutoPickSourcePriority.debrid,
      );

  bool get _automaticAllowsWeb =>
      !_autoPickActive ||
      _streamPreferences.effectiveAutoPickSourcePriority.contains(
        AutoPickSourcePriority.web,
      );

  bool get _automaticAllowsLibrary =>
      _autoPickActive &&
      _streamPreferences.effectiveAutoPickSourcePriority.contains(
        AutoPickSourcePriority.yourMedia,
      );

  bool get _automaticDebridSearchPending =>
      _automaticAllowsDebrid &&
      !_autoplayDebridExhausted &&
      _debridSearchEnabled &&
      !_debridSearchFinished;

  bool get _automaticWebSearchPending =>
      _automaticAllowsWeb && _webSearchEnabled && !_webSearchFinished;

  bool get _automaticLibrarySearchPending =>
      _automaticAllowsLibrary &&
      _librarySearchEnabled &&
      !_librarySearchFinished;

  bool get _automaticDiscoveryPending =>
      _automaticDebridSearchPending ||
      _automaticWebSearchPending ||
      _automaticLibrarySearchPending;

  WatchPartySourceClass? get _hostSourceClass =>
      switch (widget.watchPartySourceClass) {
        'torrent' => WatchPartySourceClass.torrent,
        'web' => WatchPartySourceClass.web,
        _ => null,
      };

  String? get _hostSourceFingerprint {
    final value = widget.watchPartySourceFingerprint;
    return value != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(value)
        ? value
        : null;
  }

  String? get _hostSourceKey {
    final value = widget.watchPartySourceKey;
    return value != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(value)
        ? value
        : null;
  }

  int get _autoPickFailedAttemptCount =>
      _failedResolveHashes.length +
      _failedAutoplayWebStreams.length +
      _failedAutoPickLibrarySources.length;

  int get _autoPickRemainingAttemptBudget =>
      (_maxAutomaticResolveCandidates - _autoPickFailedAttemptCount).clamp(
        0,
        _maxAutomaticResolveCandidates,
      );

  DebridStreamSort get _debridRanking => switch (_sortMode) {
    _StreamSortMode.compatibility => DebridStreamSort.bestQuality,
    _StreamSortMode.seeders => DebridStreamSort.mostSeeded,
    _StreamSortMode.largest => DebridStreamSort.largestSize,
    _StreamSortMode.size => DebridStreamSort.smallestSize,
  };

  PlaybackAudioPreference get _preferredAudio =>
      widget.preferredAudio ??
      effectivePlaybackAudioPreference(
        globalPreference: ref.read(settingsPreferencesProvider).preferredAudio,
        seriesAudioLanguage: _seriesPreferences.audioLanguage,
        seriesOverride: _seriesPreferences.audioPreferenceSet,
      );

  String get _preferredAudioLanguage => preferredPlaybackAudioLanguage(
    globalPreference: _preferredAudio,
    globalLanguage: _streamPreferences.preferredAudioLanguage,
    seriesLanguage: _seriesPreferences.audioLanguage,
    seriesPreferenceSet: _seriesPreferences.audioPreferenceSet,
  );

  String get _preferredTorrentLanguage => preferredTorrentAudioLanguage(
    globalLanguage: _streamPreferences.preferredAudioLanguage,
    seriesLanguage: _seriesPreferences.audioLanguage,
    seriesPreferenceSet: _seriesPreferences.audioPreferenceSet,
  );

  bool get _offlineDownloadsEnabled =>
      ref.read(settingsPreferencesProvider).offlineDownloadsEnabled;

  PlaybackAudioPreference? get _requestedAudioFromFilter =>
      switch (_languageFilter) {
        _StreamLanguageFilter.all => null,
        _StreamLanguageFilter.sub => PlaybackAudioPreference.sub,
        _StreamLanguageFilter.dub => PlaybackAudioPreference.dub,
      };

  _StreamLanguageFilter get _pickerLanguageFilter {
    if (_languageFilterSelectedInPicker || !_webSearchEnabled) {
      return _languageFilter;
    }
    // A Web-only search opens on All regardless of the preferred audio mode.
    // Keep unreported Web audio visible initially. Once a viewer chooses Sub
    // or Dub, both torrent and Web results use their actual audio metadata.
    if (!_canPlayTorrentReleases) {
      return _StreamLanguageFilter.all;
    }
    if (_debridSearchFinished &&
        !_hasTorrentForEpisode.read(
          (
            widget.episode,
            _releases,
            _deviceProfile,
            _accountHistory,
            _debridService,
            _episodeRejectedHashes,
          ),
          () =>
              _releases.any(
                (release) =>
                    releaseCodecIsPlayableOnDevice(
                      release,
                      device: _deviceProfile,
                    ) &&
                    _releaseMatchesEpisodeIdentity(release),
              ) ||
              _accountHistory.any(_historyItemMatchesEpisode),
        )) {
      return _StreamLanguageFilter.all;
    }
    return _languageFilter;
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      settingsPreferencesProvider.select(
        (preferences) => preferences.offlineDownloadsEnabled,
      ),
      (previous, next) {
        if (previous == next) return;
        unawaited(_refreshDownloadedAsset());
      },
    );
    ref.listenManual(
      downloadManagerProvider.select(
        (state) => completedDownloadRevisionForEpisode(
          state,
          anilistMediaId: widget.episode.anilistMediaId,
          episode: widget.episode.episode,
          malMediaId: widget.episode.malMediaId,
          seriesTitles: {
            widget.episode.title,
            ?widget.episode.titleEnglish,
            ?widget.episode.titleRomaji,
            ...widget.episode.alternativeTitles,
          },
        ),
      ),
      (previous, next) {
        if (previous == next) return;
        unawaited(_refreshDownloadedAsset());
      },
    );
    unawaited(_initialize());
  }

  Future<DownloadedEpisodeAsset?> _refreshDownloadedAsset() async {
    final generation = ++_downloadedAssetRefreshGeneration;
    if (!_offlineDownloadsEnabled) {
      if (mounted && _downloadedAsset != null) {
        setState(() => _downloadedAsset = null);
      }
      return null;
    }
    DownloadedEpisodeAsset? asset;
    try {
      asset = await ref
          .read(downloadedEpisodeSourceServiceProvider)
          .completedEpisode(
            widget.episode.anilistMediaId,
            widget.episode.episode,
            malMediaId: widget.episode.malMediaId,
            seriesTitles: {
              widget.episode.title,
              ?widget.episode.titleEnglish,
              ?widget.episode.titleRomaji,
              ...widget.episode.alternativeTitles,
            },
          );
    } catch (_) {
      asset = null;
    }
    if (!mounted || generation != _downloadedAssetRefreshGeneration) {
      return _downloadedAsset;
    }
    final changed =
        asset?.job.id != _downloadedAsset?.job.id ||
        asset?.job.updatedAt != _downloadedAsset?.job.updatedAt;
    if (changed || (asset != null && _error != null)) {
      setState(() {
        _downloadedAsset = asset;
        // A valid local copy is a complete playable result even when every
        // network provider failed earlier in this search.
        if (asset != null) _error = null;
      });
    }
    return asset;
  }

  Future<void> _initialize({bool refreshSources = false}) async {
    await Future.wait([
      ref.read(userTorrentSourcesControllerProvider.notifier).load(),
      ref.read(settingsPreferencesProvider.notifier).load(),
      ref.read(libraryEpisodeSourceServiceProvider).loadConnections(),
    ]);
    if (!mounted) return;
    final tokenService = ref.read(debridTokenServiceProvider);
    final readSeriesPreferences = ref.read(seriesPreferencesReaderProvider);
    final readDeviceProfile = ref.read(resolveDeviceProfileReaderProvider);
    final readFailureCounts = ref.read(resolveFailureCountsReaderProvider);
    final readDirectTorrentCapability = ref.read(
      directTorrentCapabilityReaderProvider,
    );
    final globalPreferences = ref.read(settingsPreferencesProvider);
    final preferredDebrid = globalPreferences.debridProvider;
    final services = DebridService.values;
    final tokensAndProfile = await Future.wait<Object?>([
      for (final service in services) _usableToken(tokenService, service),
      readDeviceProfile(),
      readSeriesPreferences(
        widget.episode.anilistMediaId,
      ).catchError((_) => const SeriesPlaybackPreferences()),
      if (globalPreferences.directTorrentStreamingEnabled)
        readDirectTorrentCapability().catchError(
          (_) => const DirectTorrentCapability.unsupported(),
        )
      else
        Future.value(const DirectTorrentCapability.unsupported()),
    ]);
    final tokens = [
      for (var index = 0; index < services.length; index++)
        tokensAndProfile[index] as String?,
    ];
    final profile = tokensAndProfile[services.length] as TvDeviceProfile;
    final preferences =
        tokensAndProfile[services.length + 1] as SeriesPlaybackPreferences;
    final directTorrentCapability =
        tokensAndProfile[services.length + 2] as DirectTorrentCapability;
    Map<String, int> failures = const {};
    try {
      failures = await readFailureCounts(profile.key);
    } catch (_) {
      // Compatibility history improves sorting but is never required to find
      // or play a stream. A local database problem must not block discovery.
    }
    final connected = <DebridService>{
      for (var index = 0; index < services.length; index++)
        if (tokens[index]?.isNotEmpty == true) services[index],
    };
    if (!mounted) return;
    setState(() {
      _connectedServices = connected;
      if (connected.contains(preferredDebrid)) {
        _debridService = preferredDebrid;
      } else if (!connected.contains(_debridService) && connected.isNotEmpty) {
        _debridService = connected.first;
      }
      _loadingAccount = false;
      _deviceProfile = profile;
      _failureCounts = failures;
      _seriesPreferences = preferences;
      _torrentCapability = directTorrentCapability;
      _autoPickEnabledForOpen = globalPreferences.autoPickSourceEnabled;
      // The global choice is authoritative for automatic next-episode
      // playback. Previously every series started with its own default and a
      // failover candidate could silently overwrite it, causing dub/sub flips.
      _languageFilter = _preferredAudio == PlaybackAudioPreference.dub
          ? _StreamLanguageFilter.dub
          : _StreamLanguageFilter.sub;
      _languageFilterSelectedInPicker = false;
      _qualityFilter = _enumByName(
        _StreamQualityFilter.values,
        preferences.preferredQuality,
        _StreamQualityFilter.any,
      );
      _codecFilter = _enumByName(
        _StreamCodecFilter.values,
        preferences.preferredCodec,
        _StreamCodecFilter.any,
      );
      _hdrFilter = _enumByName(
        _StreamHdrFilter.values,
        preferences.preferredHdrMode,
        _StreamHdrFilter.any,
      );
      _sortMode = _pickerSortMode(globalPreferences.debridStreamSort);
      _allowBatchStreams = preferences.allowBatchStreams;
    });
    if (connected.isNotEmpty) unawaited(_loadAccountHistory());
    final downloadedAsset = await _refreshDownloadedAsset();
    if (!mounted) return;
    if (downloadedAsset != null &&
        (widget.episode.autoPlay || _autoPickActive)) {
      await _openDownloadedSource(downloadedAsset);
      return;
    }
    await _loadConfiguredReleases(refreshWeb: refreshSources);
  }

  Future<String?> _usableToken(
    DebridTokenService tokenService,
    DebridService service,
  ) async {
    try {
      return await tokenService.accessToken(service);
    } catch (_) {
      // Expired or unrefreshable credentials are not a connected service.
      // Resolution will remain available as soon as the user reconnects.
      return null;
    }
  }

  Future<void> _openSourceSettings(String route) async {
    await context.push(route);
    if (!mounted) return;
    setState(() => _loadingAccount = true);
    // Do not replay the cached empty search after a source was added/enabled.
    await _initialize(refreshSources: true);
  }

  Future<void> _checkPlaybackSetup() async {
    final route = await showPlaybackSetupCheck(
      context,
      webObservation: !_webSearchEnabled
          ? null
          : _webStreams.isNotEmpty
          ? WebSetupObservation.returnedStreams
          : _hasFailedWebProviders
          ? WebSetupObservation.failedProviders
          : !_webSearchFinished
          ? null
          : _webProvidersTotal == 0
          ? WebSetupObservation.noProviders
          : WebSetupObservation.noMatch,
      directSupported: _directTorrentSupported,
    );
    if (route != null && mounted) await _openSourceSettings(route);
  }

  Widget _withSetupCheck(Widget action) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 12,
    children: [
      action,
      _ActionButton(
        label: 'Check my setup',
        icon: Icons.fact_check_outlined,
        onPressed: _checkPlaybackSetup,
      ),
    ],
  );

  Future<void> _loadConfiguredReleases({bool refreshWeb = false}) async {
    if (_loadingReleases) return;
    _preferredWebWaitTimer?.cancel();
    _preferredWebWaitTimer = null;
    _autoPickDeadlineTimer?.cancel();
    _autoPickDeadlineTimer = null;
    final preferences = ref.read(settingsPreferencesProvider);
    final source = ref.read(configuredReleaseSourceProvider);
    final releaseSearchCache = ref.read(episodeReleaseSearchCacheProvider);
    final librarySourceService = ref.read(libraryEpisodeSourceServiceProvider);
    final shouldSearchDebrid = source != null && _canPlayTorrentReleases;
    final shouldSearchLibrary = librarySourceService.hasConnectedServer;
    if (widget.watchPartyFollow) {
      unawaited(
        TetoTvDatabase.instance.recordDiagnosticEvent(
          category: 'stream-search',
          message: 'Watch Party local source readiness',
          details: <String, Object?>{
            'phase': 'start',
            'kind': widget.episode.format?.toUpperCase() == 'MOVIE'
                ? 'movie'
                : 'episode',
            'status': shouldSearchDebrid
                ? 'torrent_search_started'
                : 'torrent_search_skipped',
            'reason_code': source == null
                ? 'no_torrent_source_configured'
                : !_canPlayTorrentReleases
                ? 'no_usable_torrent_playback'
                : 'ready',
            'watch_party_active': true,
          },
        ),
      );
    }
    var debridSearchFinished = !shouldSearchDebrid;
    final generation = ++_releaseSearchGeneration;
    _cancelWebPickerRebuild();
    setState(() {
      _loadingReleases = true;
      // A full refresh supersedes any selective retry. Its finally block may
      // belong to the previous generation, so reset this state here as well.
      _retryingWebProviders = false;
      _status = 'Searching enabled stream sources…';
      _error = null;
      _releases = const [];
      _webStreams = const [];
      _webFailures = const [];
      _releaseFailures = const [];
      _librarySources = const [];
      _libraryFailures = const [];
      _debridSourcesCompleted = 0;
      _debridSourcesTotal = 0;
      _webProvidersCompleted = 0;
      _webProvidersTotal = 0;
      _webDiagnosticSessionId = '';
      _lastWebVisibilityDiagnosticSignature = '';
      _pendingDebridSources = const [];
      _pendingWebProviders = const [];
      _debridSearchEnabled = shouldSearchDebrid;
      _debridSearchFinished = !shouldSearchDebrid;
      _webSearchEnabled = preferences.webStreamsEnabled;
      _webSearchFinished = !preferences.webStreamsEnabled;
      _webForegroundSearchFinished = !preferences.webStreamsEnabled;
      _librarySearchEnabled = shouldSearchLibrary;
      _librarySearchFinished = !shouldSearchLibrary;
      _autoplayDebridExhausted = false;
      _autoplayBudgetExhausted = false;
      _preferredWebWaitExpired = false;
      _autoPlayStarted = false;
      _automaticResolveDeadline = null;
      _autoPickNotice = null;
      _failedResolveHashes.clear();
      _failedManualTorrents.clear();
      _failedManualWeb.clear();
      _manualRecoverySource = null;
      _torrentStorageFailure = null;
      _smallerTorrentLimit = null;
      _episodeRejectedHashes = const {};
      _failedAutoplayWebStreams.clear();
      _failedAutoPickLibrarySources.clear();
    });
    if (_autoPickActive) {
      _automaticResolveDeadline = widget.clock().add(
        _automaticResolveTimeBudget,
      );
      _autoPickDeadlineTimer = Timer(_automaticResolveTimeBudget, () {
        if (!mounted || generation != _releaseSearchGeneration) return;
        _finishAutoPickWithManualFallback();
      });
    }
    if ((widget.episode.autoPlay && preferences.webStreamsEnabled) ||
        _autoPickActive) {
      _preferredWebWaitTimer = Timer(_preferredWebProviderWaitBudget, () {
        if (!mounted || generation != _releaseSearchGeneration) return;
        _preferredWebWaitExpired = true;
        if (_autoPlayStarted || _resolving) return;
        _tryStartAutoPlay(
          generation: generation,
          allowWebFallback: _debridSearchFinished,
        );
      });
    }

    void finishVisibleSearchIfReady() {
      if (!mounted ||
          generation != _releaseSearchGeneration ||
          (_debridSearchEnabled && !_debridSearchFinished) ||
          (_webSearchEnabled && !_webSearchFinished) ||
          (_librarySearchEnabled && !_librarySearchFinished)) {
        return;
      }
      setState(() {
        _loadingReleases = false;
        if (_downloadedAsset == null &&
            _releases.isEmpty &&
            _webStreams.isEmpty &&
            _librarySources.isEmpty) {
          if (!preferences.debridStreamsEnabled &&
              !preferences.directTorrentStreamingEnabled &&
              !preferences.webStreamsEnabled &&
              !shouldSearchLibrary) {
            _error = 'No stream source is enabled.';
          } else if (_releaseFailures.isNotEmpty && _hasFailedWebProviders) {
            _error = 'No enabled source completed successfully.';
          } else {
            _error = 'No playable streams were returned for this episode.';
          }
        }
      });
    }

    Future<void> loadDebridSources() async {
      if (!shouldSearchDebrid) return;
      try {
        final progressStream = releaseSearchCache.watch(
          widget.episode,
          refresh: refreshWeb,
        );
        await for (final progress in progressStream) {
          if (!mounted || generation != _releaseSearchGeneration) return;
          setState(() {
            // Android's codec list is authoritative only when it is present.
            // Hide a known unsupported codec (for example AV1 on an AVC-only
            // Google TV) before it can enter the picker, autoplay, failover,
            // Watch Party matching, or player alternatives. Unknown codec
            // labels and an unavailable inventory deliberately remain.
            _releases = progress.candidates
                .where(
                  (release) => releaseCodecIsPlayableOnDevice(
                    release,
                    device: _deviceProfile,
                  ),
                )
                .toList(growable: false);
            _releaseFailures = progress.failures;
            _debridSourcesCompleted = progress.completedSources;
            _debridSourcesTotal = progress.totalSources;
            _pendingDebridSources = progress.pendingSourceIds;
            if (progress.isComplete) {
              debridSearchFinished = true;
              _debridSearchFinished = true;
            }
          });
          if (progress.isComplete && widget.watchPartyFollow) {
            unawaited(
              TetoTvDatabase.instance.recordDiagnosticEvent(
                category: 'stream-search',
                message: 'Watch Party torrent search completed',
                details: <String, Object?>{
                  'phase': 'final',
                  'status': _releases.isEmpty ? 'no_results' : 'results',
                  'state': <Map<String, Object>>[
                    {'kind': 'releases', 'count': _releases.length},
                    {'kind': 'failed_addons', 'count': _releaseFailures.length},
                  ],
                },
              ),
            );
          }
          finishVisibleSearchIfReady();
          _tryStartAutoPlay(
            generation: generation,
            allowWebFallback: debridSearchFinished,
          );
          // Wait for all configured sources to finish their concurrent search
          // before starting cache checks. This avoids spending debrid requests
          // on the first source's result while better-ranked duplicates are
          // still arriving from the remaining repositories.
        }
      } finally {
        debridSearchFinished = true;
        _debridSearchFinished = true;
        finishVisibleSearchIfReady();
        _tryStartAutoPlay(generation: generation, allowWebFallback: true);
      }
    }

    Future<void> loadWebProviders() async {
      if (!preferences.webStreamsEnabled) return;
      try {
        await for (final progress
            in ref
                .read(webStreamAggregatorProvider)
                .watchSearchIncrementally(
                  widget.episode,
                  refresh: refreshWeb,
                )) {
          if (!mounted || generation != _releaseSearchGeneration) return;
          _acceptWebSearchProgress(progress, generation: generation);
          if (progress.isComplete) {
            _recordWebProviderVisibilityDiagnostic(phase: 'final');
          }
          finishVisibleSearchIfReady();
          _tryStartAutoPlay(
            generation: generation,
            allowWebFallback: debridSearchFinished,
          );
        }
      } catch (error) {
        if (!mounted || generation != _releaseSearchGeneration) return;
        setState(() {
          _webFailures = [
            WebProviderFailure(
              providerName: 'Web providers',
              message: error.toString(),
            ),
          ];
        });
      } finally {
        if (mounted && generation == _releaseSearchGeneration) {
          final completionChanged = !_webSearchFinished;
          _webSearchFinished = true;
          _webForegroundSearchFinished = true;
          if (completionChanged || _webPickerRebuildTimer != null) {
            _scheduleWebPickerRebuild(generation, immediate: true);
          }
          finishVisibleSearchIfReady();
          _tryStartAutoPlay(
            generation: generation,
            allowWebFallback: debridSearchFinished,
          );
        }
      }
    }

    Future<void> loadLibrarySources() async {
      if (!shouldSearchLibrary) return;
      try {
        await for (final result in librarySourceService.watchSearch(
          widget.episode,
        )) {
          if (!mounted || generation != _releaseSearchGeneration) return;
          setState(() {
            _librarySources = result.sources;
            _libraryFailures = result.unavailableServers;
          });
          finishVisibleSearchIfReady();
          _tryStartAutoPlay(
            generation: generation,
            allowWebFallback: debridSearchFinished,
          );
        }
      } catch (_) {
        if (!mounted || generation != _releaseSearchGeneration) return;
        setState(() => _libraryFailures = const ['Connected media server']);
      } finally {
        if (mounted && generation == _releaseSearchGeneration) {
          setState(() => _librarySearchFinished = true);
          finishVisibleSearchIfReady();
          _tryStartAutoPlay(
            generation: generation,
            allowWebFallback: debridSearchFinished,
          );
        }
      }
    }

    try {
      await Future.wait([
        loadDebridSources(),
        loadWebProviders(),
        loadLibrarySources(),
      ]);
      if (!mounted || generation != _releaseSearchGeneration) return;
      setState(() {
        _loadingReleases = false;
        if (_downloadedAsset == null &&
            _releases.isEmpty &&
            _webStreams.isEmpty &&
            _librarySources.isEmpty) {
          if (!preferences.debridStreamsEnabled &&
              !preferences.directTorrentStreamingEnabled &&
              !preferences.webStreamsEnabled &&
              !shouldSearchLibrary) {
            // USB/internal storage remains available in the source picker.
            _error = null;
          } else if (_releaseFailures.isNotEmpty && _hasFailedWebProviders) {
            _error = 'No enabled source completed successfully.';
          } else {
            _error = 'No playable streams were returned for this episode.';
          }
        }
      });
      _tryStartAutoPlay(generation: generation, allowWebFallback: true);
    } catch (error) {
      if (mounted && generation == _releaseSearchGeneration) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _releaseSearchGeneration) {
        setState(() => _loadingReleases = false);
      }
    }
  }

  void _acceptWebSearchProgress(
    WebStreamSearchProgress progress, {
    required int generation,
    bool isRetry = false,
  }) {
    final firstResults =
        _webStreams.isEmpty && progress.aggregation.streams.isNotEmpty;
    final foregroundFinished =
        !isRetry &&
        !_webForegroundSearchFinished &&
        progress.isForegroundComplete;
    // Resolution, diagnostics and autoplay see all results immediately. Only
    // the redraw can wait, so nearby provider completions share a frame.
    _webStreams = progress.aggregation.streams;
    _webFailures = progress.aggregation.failures;
    _webProvidersCompleted = progress.completedProviders;
    _webProvidersTotal = progress.totalProviders;
    _webDiagnosticSessionId = progress.diagnosticSessionId;
    _pendingWebProviders = progress.pendingProviderNames;
    if (isRetry) {
      if (_webStreams.isNotEmpty) _error = null;
    } else {
      if (progress.isForegroundComplete) _webForegroundSearchFinished = true;
      if (progress.isComplete) _webSearchFinished = true;
    }
    _scheduleWebPickerRebuild(
      generation,
      immediate: firstResults || foregroundFinished || progress.isComplete,
    );
  }

  void _cancelWebPickerRebuild() {
    _webPickerRebuildTimer?.cancel();
    _webPickerRebuildTimer = null;
  }

  void _scheduleWebPickerRebuild(int generation, {required bool immediate}) {
    if (immediate) {
      _cancelWebPickerRebuild();
      setState(() {});
      return;
    }
    // A throttle, not a debounce: ongoing discovery cannot postpone progress
    // indefinitely by repeatedly resetting the timer.
    _webPickerRebuildTimer ??= Timer(_webPickerRebuildInterval, () {
      _webPickerRebuildTimer = null;
      if (mounted && generation == _releaseSearchGeneration) {
        setState(() {});
      }
    });
  }

  Future<void> _retryFailedWebProviders() async {
    if (_retryingWebProviders || !_webSearchFinished) return;
    final providerIds = _retryableWebProviderIds;
    if (providerIds.isEmpty) return;
    final generation = _releaseSearchGeneration;
    final previousFailures = _webFailures;
    setState(() => _retryingWebProviders = true);
    var receivedProgress = false;
    try {
      await for (final progress
          in ref
              .read(webStreamAggregatorProvider)
              .retryProvidersIncrementally(widget.episode, providerIds)) {
        if (!mounted || generation != _releaseSearchGeneration) return;
        receivedProgress = true;
        _acceptWebSearchProgress(
          progress,
          generation: generation,
          isRetry: true,
        );
      }
      if (mounted && generation == _releaseSearchGeneration) {
        _recordWebProviderVisibilityDiagnostic(phase: 'retry_final');
      }
    } catch (_) {
      if (!mounted || generation != _releaseSearchGeneration) return;
      if (!receivedProgress) setState(() => _webFailures = previousFailures);
    } finally {
      if (mounted && generation == _releaseSearchGeneration) {
        _cancelWebPickerRebuild();
        setState(() => _retryingWebProviders = false);
      }
    }
  }

  Future<void> _loadAccountHistory({bool full = false}) async {
    final service = _debridService;
    final generation = ++_accountHistoryGeneration;
    _accountHistoryCancelToken?.cancel('Account history superseded');
    final cancelToken = CancelToken();
    _accountHistoryCancelToken = cancelToken;
    if (!mounted || !_connectedServices.contains(service)) return;
    setState(() {
      _accountHistoryLoading = true;
      _accountHistoryError = null;
      if (!full) {
        _accountHistory = const [];
        _accountHistoryAccountDigest = null;
        _accountHistoryFullLoaded = false;
      }
    });
    try {
      final token = await ref
          .read(debridTokenServiceProvider)
          .accessToken(service);
      if (token == null || token.isEmpty) {
        throw StateError(
          'Reconnect $service in Accounts to view your downloads.',
        );
      }
      final history = ref.read(debridAccountHistoryProvider);
      final accountDigest = await downloadAccountDigest(
        ref.read(secureStorageProvider),
        service,
        token,
      );
      final items = full
          ? await history.listAll(service, token, cancelToken: cancelToken)
          : await history.list(service, token, cancelToken: cancelToken);
      if (!mounted || generation != _accountHistoryGeneration) return;
      setState(() {
        _accountHistory = items;
        _accountHistoryAccountDigest = accountDigest;
        _accountHistoryFullLoaded = full;
      });
    } catch (_) {
      if (!mounted || generation != _accountHistoryGeneration) return;
      setState(
        () => _accountHistoryError =
            'Could not load your ${service.displayName} downloads. Try refreshing.',
      );
    } finally {
      if (mounted && generation == _accountHistoryGeneration) {
        setState(() => _accountHistoryLoading = false);
      }
    }
  }

  bool _historyItemMatchesEpisode(DebridAccountHistoryItem item) {
    if (!item.ready || item.service != _debridService) return false;
    final assessment = assessReleaseEpisodeIdentity(widget.episode, item.name);
    if (assessment.isMismatch ||
        _episodeRejectedHashes.contains(item.hash?.toLowerCase())) {
      return false;
    }
    if (item.hash != null &&
        _releases.any(
          (release) =>
              release.infoHash.toLowerCase() == item.hash!.toLowerCase() &&
              _releaseMatchesEpisodeIdentity(release),
        )) {
      return true;
    }
    if (assessment.isMatch &&
        torrentRequestedSeason(widget.episode, item.name) !=
            catalogSeasonNumber(widget.episode)) {
      return true; // Compact chapter numbering with a matching series stem.
    }
    String normalize(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    final name = normalize(item.name);
    final aliases = <String?>[
      widget.episode.title,
      widget.episode.titleEnglish,
      widget.episode.titleRomaji,
      widget.episode.titleNative,
      ...widget.episode.alternativeTitles,
    ];
    if (!aliases.any((value) {
      final alias = normalize(value ?? '');
      final rawAlias = (value ?? '').trim().toLowerCase();
      return (alias.length >= 4 && name.contains(alias)) ||
          (rawAlias.length >= 2 && item.name.toLowerCase().contains(rawAlias));
    })) {
      return false;
    }
    return true;
  }

  Future<bool> _openCachedMatchMenu(
    DebridAccountHistoryItem item, {
    bool onlyIfSaved = false,
  }) async {
    if (_cachedMatchMenuOpening || _resolving) return true;
    if (!item.ready) {
      setState(() => _error = 'This download is not ready to watch yet.');
      return true;
    }
    _cachedMatchMenuOpening = true;
    try {
      final token = await ref
          .read(debridTokenServiceProvider)
          .accessToken(item.service)
          .timeout(const Duration(seconds: 20));
      if (!mounted) return true;
      if (token == null) throw StateError('Account unavailable');
      final digest = await downloadAccountDigest(
        ref.read(secureStorageProvider),
        item.service,
        token,
      );
      if (!mounted) return true;
      if (digest != _accountHistoryAccountDigest ||
          item.service != _debridService) {
        throw StateError('Account changed');
      }
      final entry = DebridDownloadEntry(item, digest);
      if (onlyIfSaved) {
        final profile =
            (await ref.read(localProfileServiceProvider).snapshot())
                .activeProfileId ??
            'tracker';
        if (!mounted) return true;
        if (!await ref
            .read(downloadMatchStoreProvider)
            .hasItemChoices(profile, entry.itemKey)) {
          return false;
        }
      }
      if (!mounted) return true;
      await openDebridDownload(
        context,
        ref,
        entry,
        requireDownloadsEnabled: false,
      );
      return true;
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not open this account file. Refresh your downloads or reconnect the service, then try again.',
        );
      }
      return true;
    } finally {
      _cachedMatchMenuOpening = false;
    }
  }

  Future<void> _resolveAccountHistoryItem(DebridAccountHistoryItem item) async {
    if (_resolving || _cachedMatchMenuOpening) return;
    if (!item.ready) {
      setState(() => _error = 'This download is not ready to watch yet.');
      return;
    }
    // Explicit choices made here or in Downloads take precedence over the
    // current show's filename heuristic, including a persisted unmatch.
    if (await _openCachedMatchMenu(item, onlyIfSaved: true) || !mounted) return;
    if (!_historyItemMatchesEpisode(item)) {
      await _openManualAccountDownload(item);
      return;
    }
    final attempt = ++_resolveAttempt;
    setState(() {
      _resolving = true;
      _status = 'Opening your ${item.service.displayName} download…';
      _error = null;
    });
    try {
      final token = await ref
          .read(debridTokenServiceProvider)
          .accessToken(item.service);
      if (token == null || token.isEmpty) {
        throw StateError('Reconnect ${item.service.displayName} in Accounts.');
      }
      final ready = await ref
          .read(debridAccountHistoryProvider)
          .resolve(item, token, widget.episode);
      if (!mounted || attempt != _resolveAttempt) return;
      final selected = item.release;
      _prepareExactWatchPartySourceHandoff(selected);
      context.pushReplacement(
        Uri(
          path: '/player',
          queryParameters: {
            'source': ready.uri.toString(),
            'title': widget.episode.playbackDisplayTitle(
              ref.read(titleLanguagePreferenceProvider),
            ),
            'anilistId': '${widget.episode.anilistMediaId}',
            if (widget.episode.malMediaId != null)
              'malId': '${widget.episode.malMediaId}',
            'episode': '${widget.episode.episode}',
            'watchPartyTargetSourceKey': ?_hostSourceKey,
            'debrid': item.service.slug,
          },
        ).toString(),
        extra: PlaybackLaunch(
          stream: ready,
          episode: widget.episode,
          selectedRelease: selected,
          requestedAudio: _requestedAudioFromFilter,
        ),
      );
    } catch (error) {
      if (mounted && attempt == _resolveAttempt) {
        if (error is EpisodeIdentityMismatchException && _showAccountHistory) {
          await _openManualAccountDownload(item);
          return;
        }
        setState(
          () => _error = error is EpisodeIdentityMismatchException
              ? error.toString()
              : 'Could not open this account download. Try another item or refresh.',
        );
      }
    } finally {
      if (mounted && attempt == _resolveAttempt) {
        setState(() => _resolving = false);
      }
    }
  }

  Future<void> _openManualAccountDownload(DebridAccountHistoryItem item) async {
    final attempt = ++_resolveAttempt;
    setState(() {
      _resolving = true;
      _status = 'Loading video files from your download…';
      _error = null;
    });
    try {
      final token = await ref
          .read(debridTokenServiceProvider)
          .accessToken(item.service);
      if (token == null || token.isEmpty) {
        throw StateError('Reconnect the account before opening this download.');
      }
      if (!mounted || attempt != _resolveAttempt) return;
      final files = await ref
          .read(debridAccountHistoryProvider)
          .videoFiles(item, token);
      if (!mounted || attempt != _resolveAttempt) return;
      if (files.isEmpty) {
        setState(
          () => _error =
              'No ready-to-watch video files were found in this download.',
        );
        return;
      }
      final selected = await showTetoDialog<DebridAccountVideoFile>(
        context: context,
        builder: (_) =>
            CachedDownloadFileDialog(downloadName: item.name, files: files),
      );
      if (selected == null || !mounted || attempt != _resolveAttempt) return;
      setState(() => _status = 'Opening the video file you selected…');
      final ready = await selected.open();
      if (!mounted || attempt != _resolveAttempt) {
        await ready.playbackLease?.close();
        return;
      }
      // An explicit file choice is not evidence for the current catalog show.
      // Reuse the isolated player route: no anime tracking, checkpoints, skip
      // timing, auto-next, or automatic switching to another show's stream.
      final key = 'account:${item.service.slug}:${item.id}:${selected.id}';
      final title = selected.name.replaceAll('\\', '/').split('/').last;
      final result = await _openLibraryPlayer(
        LibraryPlaybackRequest(
          source: ready.uri,
          title: title,
          releaseName: item.name,
          streamLabel: title,
          sourceProviderId: 'account-${item.service.slug}',
          sourceProviderName: item.service.displayName,
          checkpointKey: key,
          timelineIdentity: key,
          headers: ready.headers,
          playbackLease: ready.playbackLease,
          requestedAudio: _requestedAudioFromFilter,
        ),
        automatic: false,
      );
      if (mounted && attempt == _resolveAttempt && result?.failed == true) {
        setState(
          () => _error =
              'This file could not play with your selected player. Try another player in Settings or choose a different file.',
        );
      }
    } catch (_) {
      if (mounted && attempt == _resolveAttempt) {
        setState(
          () => _error =
              'Could not open this account file. Refresh your downloads or reconnect the service, then try again.',
        );
      }
    } finally {
      if (mounted && attempt == _resolveAttempt) {
        setState(() => _resolving = false);
      }
    }
  }

  Future<void> _resolve(
    ReleaseSource source, {
    required ReleaseCandidate selected,
    bool userInitiated = false,
  }) async {
    if (_resolving) return;
    final attempt = ++_resolveAttempt;
    final useDirectTorrent = _useDirectTorrent;
    final resolutionStartedAt = widget.clock();
    final requestedAudio = _requestedAudioFromFilter;
    setState(() {
      _resolving = true;
      _progress = 0;
      _status = useDirectTorrent
          ? 'Connecting to torrent peers…'
          : 'Checking ${_debridService.displayName} for an instantly cached '
                'release…';
      _error = null;
      _lastAttemptedRelease = selected;
      _manualRecoverySource = null;
      _torrentStorageFailure = null;
    });
    try {
      late final StreamResolver resolver;
      if (useDirectTorrent) {
        resolver = ref.read(directTorrentStreamResolverFactoryProvider)(
          source: source,
        );
      } else {
        String? token;
        try {
          token = await ref
              .read(debridTokenServiceProvider)
              .accessToken(_debridService);
        } catch (_) {
          throw DebridProviderAccessException(
            _debridService,
            detail:
                'Your ${_debridService.displayName} connection could not be '
                'refreshed. Reconnect it in Accounts, then try again.',
          );
        }
        if (!mounted || attempt != _resolveAttempt) return;
        if (token == null || token.isEmpty) {
          setState(
            () =>
                _connectedServices = {..._connectedServices}
                  ..remove(_debridService),
          );
          throw DebridProviderAccessException(_debridService);
        }
        resolver = ref.read(debridStreamResolverFactoryProvider)(
          service: _debridService,
          token: token,
          source: source,
        );
      }
      await for (final state in resolver.resolve(widget.episode)) {
        if (!mounted || attempt != _resolveAttempt) {
          if (state case final StreamReady ready) {
            await ready.playbackLease?.close();
          }
          return;
        }
        switch (state) {
          case StreamCaching():
            setState(() {
              _progress = state.progress;
              _status = state.progress <= 0
                  ? 'Selecting the episode file…'
                  : '${useDirectTorrent ? 'Direct torrent' : _debridService.displayName} '
                        'is caching… '
                        '${(state.progress * 100).round()}%';
            });
          case StreamReady():
            try {
              verifyPlaybackEpisodeIdentity(
                episode: widget.episode,
                stream: state,
                release: selected,
              );
            } on EpisodeIdentityMismatchException {
              await state.playbackLease?.close();
              rethrow;
            }
            if (!mounted || attempt != _resolveAttempt) {
              await state.playbackLease?.close();
              return;
            }
            final playerUri = Uri(
              path: '/player',
              queryParameters: {
                'source': state.uri.toString(),
                'title': widget.episode.playbackDisplayTitle(
                  ref.read(titleLanguagePreferenceProvider),
                ),
                'anilistId': '${widget.episode.anilistMediaId}',
                if (widget.episode.malMediaId != null)
                  'malId': '${widget.episode.malMediaId}',
                'episode': '${widget.episode.episode}',
                'watchPartyTargetSourceKey': ?_hostSourceKey,
                if (state.debridService != null)
                  'debrid': state.debridService!.slug,
              },
            );
            final seenAlternativeHashes = <String>{
              selected.infoHash.toLowerCase(),
            };
            final alternatives = state.isDirectTorrent
                ? const <ReleaseCandidate>[]
                : (_filteredAndSortedReleases(
                        _releases,
                        ignoreOptionalFilters: true,
                      )
                      .where(
                        (item) => seenAlternativeHashes.add(
                          item.infoHash.toLowerCase(),
                        ),
                      )
                      .toList(growable: false)
                    ..sort((left, right) {
                      return compareAutoplayReleases(
                        left,
                        right,
                        device: _deviceProfile,
                        failureCounts: _failureCounts,
                        sortMode: 'compatibility',
                        preferredProvider: selected.provider,
                        preferredAuthor: releaseGroupKey(selected.releaseName),
                        preferredSourceId: selected.sourceId,
                        existingPreferredProvider:
                            _seriesPreferences.preferredReleaseProvider,
                        existingPreferredReleaseGroup:
                            _seriesPreferences.preferredReleaseGroup,
                        preferredAudio: _preferredAudio,
                        preferredAudioLanguage: _preferredTorrentLanguage,
                        rankingPreference: _debridRanking,
                        preferredQualityHeight: releaseQualityHeight(selected),
                      );
                    }));
            final directAlternatives =
                _autoplayWebCandidates(
                      _webStreams.where((stream) => stream.uri != state.uri),
                      preferredQualityHeight: releaseQualityHeight(selected),
                    )
                    .map(
                      (stream) => PlaybackStreamOption(
                        stream: _readyForWebStream(stream),
                        release: _releaseForWebStream(stream),
                      ),
                    )
                    .toList(growable: false);
            _prepareExactWatchPartySourceHandoff(selected);
            context.pushReplacement(
              playerUri.toString(),
              extra: PlaybackLaunch(
                stream: state,
                episode: widget.episode,
                selectedRelease: selected,
                requestedAudio: requestedAudio,
                alternatives: alternatives,
                directAlternatives: directAlternatives,
              ),
            );
            return;
        }
      }
    } catch (error, stackTrace) {
      if (mounted && attempt == _resolveAttempt) {
        final hash = selected.infoHash.toLowerCase();
        _failedResolveHashes.add(hash);
        if (error is EpisodeIdentityMismatchException) {
          _episodeRejectedHashes = {..._episodeRejectedHashes, hash};
          _lastAttemptedRelease = null;
        }
        if (error is DirectTorrentMetadataTimeoutException) {
          unawaited(
            _recordDirectTorrentMetadataTimeout(
              elapsed: widget.clock().difference(resolutionStartedAt),
            ),
          );
        }
        if (error case final RealDebridException realDebridError) {
          unawaited(
            _recordRealDebridFailure(realDebridError, selected.sourceId),
          );
        }
        if (userInitiated) {
          if (shouldRecordResolveCrashReport(error)) {
            unawaited(
              recordAnonymousHandledError(
                area: AnonymousErrorArea.playback,
                error: error,
                stack: stackTrace,
              ),
            );
          }
          setState(() {
            _failedManualTorrents.add(hash);
            final terminal =
                isTerminalDebridFailoverFailure(error) ||
                error is DirectTorrentBusyException;
            _torrentStorageFailure = error is DirectTorrentStorageException
                ? error
                : null;
            _manualRecoverySource =
                terminal || _torrentStorageFailure?.boundedBuffer == true
                ? null
                : _ManualRecoverySource.torrent;
            _status = 'Could not resolve this episode';
            _error = switch (error) {
              EpisodeIdentityAmbiguousException() =>
                'This source did not identify a single matching episode.',
              EpisodeIdentityMismatchException() =>
                'This source matched a different episode.',
              TimeoutException() => 'This source took too long to respond.',
              DebridCacheMissException() => debridCacheExhaustedMessage(
                _debridService,
                _failedManualTorrents.length,
              ),
              RealDebridException(canTryAnotherRelease: true) =>
                _exhaustedReleaseMessage(_failedManualTorrents.length),
              _ => error.toString().replaceFirst('Bad state: ', ''),
            };
          });
          return;
        }
        int compareRecovery(ReleaseCandidate left, ReleaseCandidate right) =>
            compareAutoplayReleases(
              left,
              right,
              device: _deviceProfile,
              failureCounts: _failureCounts,
              sortMode: 'compatibility',
              preferredProvider: selected.provider,
              preferredAuthor: releaseGroupKey(selected.releaseName),
              preferredSourceId: selected.sourceId,
              existingPreferredProvider:
                  _seriesPreferences.preferredReleaseProvider,
              existingPreferredReleaseGroup:
                  _seriesPreferences.preferredReleaseGroup,
              preferredAudio: _preferredAudio,
              preferredAudioLanguage: _preferredTorrentLanguage,
              rankingPreference: _debridRanking,
              preferredQualityHeight: releaseQualityHeight(selected),
            );
        final manuallyRanked = _filteredAndSortedReleases(_releases)
          ..sort(compareRecovery);
        final failOpen = _languageFilterSelectedInPicker
            ? const <ReleaseCandidate>[]
            : (_filteredAndSortedReleases(
                    _releases,
                    ignoreOptionalFilters: true,
                  )
                  .where((item) => !manuallyRanked.contains(item))
                  .toList(growable: false)
                ..sort(compareRecovery));
        final recoveryPool = <ReleaseCandidate>[...manuallyRanked, ...failOpen];
        final next = recoveryPool
            .where(
              (item) =>
                  !_failedResolveHashes.contains(item.infoHash.toLowerCase()),
            )
            .firstOrNull;
        final terminalProviderFailure =
            isTerminalDebridFailoverFailure(error) ||
            error is DirectTorrentBusyException;
        if (_autoPickActive && terminalProviderFailure) {
          // A provider-wide Debrid failure cannot be fixed by another torrent,
          // but an allowed Web candidate may still be usable.
          _autoplayDebridExhausted = true;
        }
        final withinFailoverBudget =
            (_autoPickActive
                ? _autoPickFailedAttemptCount < _maxAutomaticResolveCandidates
                : _failedResolveHashes.length <
                      _maxAutomaticResolveCandidates) &&
            (_automaticResolveDeadline == null ||
                widget.clock().isBefore(_automaticResolveDeadline!));
        final automaticTier = _autoPickActive ? _autoPickCandidateTier() : null;
        final hasAutomaticCandidate = automaticTier == null
            ? next != null ||
                  _webStreams.any(
                    (stream) => !_failedAutoplayWebStreams.contains(
                      _webStreamKey(stream),
                    ),
                  )
            : automaticTier.releases.isNotEmpty ||
                  automaticTier.web.isNotEmpty ||
                  automaticTier.library.isNotEmpty;
        final discoveryPending = _autoPickActive
            ? _automaticDiscoveryPending
            : (_debridSearchEnabled && !_debridSearchFinished) ||
                  (_webSearchEnabled && !_webSearchFinished);
        if (_automaticSelectionActive &&
            (!terminalProviderFailure || _autoPickActive) &&
            withinFailoverBudget &&
            (hasAutomaticCandidate || discoveryPending)) {
          setState(() {
            _resolving = false;
            _autoPlayStarted = false;
            _status = discoveryPending
                ? 'That release failed. Waiting for other sources…'
                : 'That release failed. Trying another stream…';
            _error = null;
          });
          Future<void>.microtask(
            () => _tryStartAutoPlay(
              generation: _releaseSearchGeneration,
              allowWebFallback: _debridSearchFinished,
            ),
          );
          return;
        }
        if (widget.episode.autoPlay &&
            !terminalProviderFailure &&
            !_debridSearchFinished &&
            withinFailoverBudget) {
          setState(() {
            _resolving = false;
            _autoPlayStarted = false;
            _status = 'That release failed. Waiting for other sources…';
            _error = null;
          });
          return;
        }
        if (widget.episode.autoPlay) {
          _autoplayDebridExhausted = true;
          final webCandidates = _webSearchEnabled
              ? _autoplayWebCandidates(_webStreams)
              : const <WebStreamResult>[];
          if (_webSearchEnabled &&
              (!_webSearchFinished || webCandidates.isNotEmpty)) {
            setState(() {
              _resolving = false;
              _autoPlayStarted = false;
              _status = _webSearchFinished
                  ? '${useDirectTorrent ? 'Direct torrent' : 'Debrid'} releases failed. Trying a web stream…'
                  : '${useDirectTorrent ? 'Direct torrent' : 'Debrid'} releases failed. Waiting for web providers…';
              _error = null;
            });
            if (_webSearchFinished) {
              Future<void>.microtask(
                () => _tryStartAutoPlay(
                  generation: _releaseSearchGeneration,
                  allowWebFallback: true,
                ),
              );
            }
            return;
          }
        }
        if (_autoPickActive) {
          _finishAutoPickWithManualFallback();
          return;
        }
        if (shouldRecordResolveCrashReport(error)) {
          unawaited(
            recordAnonymousHandledError(
              area: AnonymousErrorArea.playback,
              error: error,
              stack: stackTrace,
            ),
          );
        }
        final errorMessage = switch (error) {
          DebridCacheMissException() => debridCacheExhaustedMessage(
            _debridService,
            _failedResolveHashes.length,
          ),
          RealDebridException(canTryAnotherRelease: true) =>
            _exhaustedReleaseMessage(_failedResolveHashes.length),
          DebridProviderFailure(
            failureCategory: DebridFailureCategory.releaseUnavailable,
          ) =>
            _exhaustedReleaseMessage(_failedResolveHashes.length),
          _ => error.toString().replaceFirst('Bad state: ', ''),
        };
        setState(() {
          _error = errorMessage;
          _status = 'Could not resolve this episode';
        });
      }
    } finally {
      if (mounted && attempt == _resolveAttempt) {
        setState(() => _resolving = false);
      }
    }
  }

  void _tryStartAutoPlay({
    required int generation,
    required bool allowWebFallback,
  }) {
    if (!mounted ||
        generation != _releaseSearchGeneration ||
        !_automaticSelectionActive ||
        _autoPlayStarted ||
        _resolving) {
      return;
    }

    if (widget.watchPartyFollow && _hostSourceFingerprint != null) {
      if (_tryStartExactWatchPartySource()) return;
      if (_automaticDiscoveryPending && !_preferredWebWaitExpired) return;
      _notifyWatchPartyDifferentSource();
    }

    final tier = _automaticCandidateTier();
    if (tier.waiting) return;

    if (_autoPickActive) {
      final started = _tryStartAutoPickSourceClass(tier);
      if (!started && !_automaticDiscoveryPending) {
        _finishAutoPickWithManualFallback();
      }
      return;
    }

    final preferredWebProviderId = _boundedHint(
      widget.preferredWebProviderId,
      maxLength: 160,
    );
    if (widget.episode.autoPlay && preferredWebProviderId != null) {
      final exactWebCandidates = _autoplayWebCandidates(
        tier.web.where(
          (stream) =>
              stream.providerId == preferredWebProviderId &&
              webStreamAudioPreferenceRank(
                    stream,
                    _preferredAudio,
                    preferredLanguage: _preferredAudioLanguage,
                  ) <=
                  1,
        ),
      );
      if (exactWebCandidates.isNotEmpty) {
        // The matching provider may finish before the rest of discovery. Try
        // only its streams now; if preflight rejects all of them, wait for the
        // full provider set before choosing a different source.
        _startAutoplayWeb(exactWebCandidates);
        return;
      }
      if (!_webSearchFinished && !_preferredWebWaitExpired) return;
    }

    final allowNonPreferredFallback =
        _autoPickActive || allowWebFallback || _preferredWebWaitExpired;

    // Preserve the current source once inside the active strict/fail-open
    // tier, regardless of the viewer's global class preference. If that one
    // exact candidate fails, the normal Web/Debrid priority chooses the next
    // class instead of exhausting unrelated candidates from the old class.
    if (widget.episode.autoPlay &&
        !_autoplayDebridExhausted &&
        _canPlayTorrentReleases) {
      final exactReleaseCandidates = _exactAutoplayReleaseCandidates(
        tier.releases,
      );
      if (exactReleaseCandidates.isNotEmpty) {
        _startAutoplayRelease(exactReleaseCandidates);
        return;
      }
    }

    // A saved Web-first preference is allowed to start as soon as a usable
    // Web result arrives. Cross-class audio ranks are compared first, so a
    // matching Dub/Sub Debrid result still beats a mismatched Web result.
    if (_streamPreferences.streamSourcePriority ==
        StreamSourcePriority.webFirst) {
      final started = _tryStartRankedSourceClass(tier);
      if (started) return;
      if (_automaticWebSearchPending && !_preferredWebWaitExpired) {
        return;
      }
    }

    if (!allowNonPreferredFallback) return;
    final started = _tryStartRankedSourceClass(tier);
    if (!started && _autoPickActive && !_automaticDiscoveryPending) {
      _finishAutoPickWithManualFallback();
    }
  }

  bool _tryStartExactWatchPartySource() {
    final fingerprint = _hostSourceFingerprint;
    final sourceClass = _hostSourceClass;
    if (fingerprint == null || sourceClass == null) return false;
    bool matchesHostDescriptor(ReleaseCandidate release) {
      final descriptor = WatchPartySourceDescriptor.tryForRelease(
        release,
        requestedAudio: _preferredAudio,
      );
      return descriptor?.sourceClass == sourceClass &&
          descriptor?.fingerprint == fingerprint;
    }

    if (sourceClass == WatchPartySourceClass.torrent &&
        _canPlayTorrentReleases) {
      final exact = _releases
          .where(
            (release) =>
                !_failedResolveHashes.contains(
                  release.infoHash.toLowerCase(),
                ) &&
                _releaseMatchesEpisodeIdentity(release) &&
                matchesHostDescriptor(release),
          )
          .toList(growable: false);
      if (exact.isNotEmpty) {
        _startAutoplayRelease(exact);
        return true;
      }
    }
    if (sourceClass == WatchPartySourceClass.web && _webSearchEnabled) {
      final exact = _webStreams
          .where(
            (stream) =>
                !_failedAutoplayWebStreams.contains(_webStreamKey(stream)) &&
                matchesHostDescriptor(_releaseForWebStream(stream)),
          )
          .toList(growable: false);
      if (exact.isNotEmpty) {
        _startAutoplayWeb(exact);
        return true;
      }
    }
    return false;
  }

  void _notifyWatchPartyDifferentSource() {
    if (_watchPartyDifferentSourceNotified) return;
    _watchPartyDifferentSourceNotified = true;
    ref
        .read(watchPartyControllerProvider.notifier)
        .notifyDifferentSourceFallback(targetSourceKey: _hostSourceKey);
  }

  void _prepareExactWatchPartySourceHandoff(ReleaseCandidate release) {
    final targetSourceKey = _hostSourceKey;
    final fingerprint = _hostSourceFingerprint;
    final sourceClass = _hostSourceClass;
    if (!widget.watchPartyFollow ||
        targetSourceKey == null ||
        fingerprint == null ||
        sourceClass == null) {
      return;
    }
    final descriptor = WatchPartySourceDescriptor.tryForRelease(
      release,
      requestedAudio: _preferredAudio,
    );
    if (descriptor?.sourceClass != sourceClass ||
        descriptor?.fingerprint != fingerprint) {
      return;
    }
    ref
        .read(watchPartyControllerProvider.notifier)
        .prepareExactSourceHandoff(targetSourceKey: targetSourceKey);
  }

  bool _tryStartRankedSourceClass(_AutoplayCandidateTier tier) {
    final releases = tier.releases;
    final web = tier.web;
    final priority = _streamPreferences.streamSourcePriority;

    if (releases.isEmpty && web.isEmpty) return false;
    if (releases.isEmpty) {
      final webAudio = webStreamAudioPreferenceRank(
        web.first,
        _preferredAudio,
        preferredLanguage: _preferredTorrentLanguage,
      );
      if (_automaticDebridSearchPending &&
          !_preferredWebWaitExpired &&
          (priority == StreamSourcePriority.debridFirst || webAudio > 0)) {
        return false;
      }
      _startAutoplayWeb(web);
      return true;
    }
    if (web.isEmpty) {
      final releaseAudio = releaseAudioPreferenceRank(
        releases.first,
        _preferredAudio,
        preferredLanguage: _preferredTorrentLanguage,
      );
      if (_automaticWebSearchPending &&
          !_preferredWebWaitExpired &&
          (priority == StreamSourcePriority.webFirst || releaseAudio > 0)) {
        return false;
      }
      _startAutoplayRelease(releases);
      return true;
    }

    final sourceOrder = compareStreamSourceClasses(
      StreamSourceClass.debrid,
      StreamSourceClass.web,
      priority,
      leftAudioRank: releaseAudioPreferenceRank(
        releases.first,
        _preferredAudio,
        preferredLanguage: _preferredTorrentLanguage,
      ),
      rightAudioRank: webStreamAudioPreferenceRank(
        web.first,
        _preferredAudio,
        preferredLanguage: _preferredTorrentLanguage,
      ),
    );
    if (sourceOrder <= 0) {
      _startAutoplayRelease(releases);
    } else {
      _startAutoplayWeb(web);
    }
    return true;
  }

  bool _tryStartAutoPickSourceClass(_AutoplayCandidateTier tier) {
    final preferences = _streamPreferences;
    for (final source in preferences.effectiveAutoPickSourcePriority) {
      switch (source) {
        case AutoPickSourcePriority.debrid:
          if (tier.releases.isNotEmpty) {
            _startAutoplayRelease(tier.releases);
            return true;
          }
        case AutoPickSourcePriority.web:
          if (tier.web.isNotEmpty) {
            _startAutoplayWeb(tier.web);
            return true;
          }
        case AutoPickSourcePriority.yourMedia:
          if (tier.library.isNotEmpty) {
            _startAutoplayLibrary(tier.library);
            return true;
          }
      }
    }
    return false;
  }

  _AutoplayCandidateTier _autoplayCandidateTier() {
    var releases = !_autoplayDebridExhausted && _canPlayTorrentReleases
        ? _autoplayReleaseCandidates(_releases)
              .where(
                (release) =>
                    _releaseMatchesEpisodeIdentity(release) &&
                    !_failedResolveHashes.contains(
                      release.infoHash.toLowerCase(),
                    ),
              )
              .toList(growable: false)
        : const <ReleaseCandidate>[];
    var web = _webSearchEnabled
        ? _autoplayWebCandidates(_webStreams)
        : const <WebStreamResult>[];
    final languagePools = preferredAudioLanguagePools(
      releases: releases,
      webStreams: web,
      preferredAudio: _preferredAudio,
      preferredAudioLanguage: _preferredTorrentLanguage,
    );
    if (languagePools.isNotEmpty) {
      releases = languagePools.first.releases;
      web = languagePools.first.webStreams;
      if (_preferredTorrentLanguage != 'auto' &&
          _automaticDiscoveryPending &&
          !_preferredWebWaitExpired &&
          !releases.any(
            (r) =>
                releaseAudioPreferenceRank(
                  r,
                  _preferredAudio,
                  preferredLanguage: _preferredTorrentLanguage,
                ) ==
                0,
          ) &&
          !web.any(
            (s) =>
                webStreamAudioPreferenceRank(
                  s,
                  _preferredAudio,
                  preferredLanguage: _preferredTorrentLanguage,
                ) ==
                0,
          )) {
        return const _AutoplayCandidateTier(waiting: true);
      }
    }
    final strictReleases = releases
        .where(
          (release) =>
              releasePlaybackFailureCount(release, _failureCounts) == 0 &&
              automaticReleaseMatchesFilters(
                release,
                language: _languageFilter.name,
                quality: _qualityFilter.name,
                codec: _codecFilter.name,
                hdr: _hdrFilter.name,
                allowBatch: _allowBatchStreams,
              ),
        )
        .toList(growable: false);
    final strictWeb = web
        .where(
          (stream) => automaticWebStreamMatchesFilters(
            stream,
            language: _languageFilter.name,
            quality: _qualityFilter.name,
          ),
        )
        .toList(growable: false);
    if (strictReleases.isNotEmpty || strictWeb.isNotEmpty) {
      return _AutoplayCandidateTier(releases: strictReleases, web: strictWeb);
    }
    final discoveryPending =
        (_debridSearchEnabled && !_debridSearchFinished) ||
        (_webSearchEnabled && !_webSearchFinished);
    if (discoveryPending && !_preferredWebWaitExpired) {
      return const _AutoplayCandidateTier(waiting: true);
    }
    return _AutoplayCandidateTier(releases: releases, web: web);
  }

  _AutoplayCandidateTier _automaticCandidateTier() {
    if (!_autoPickActive) return _autoplayCandidateTier();
    return _autoPickCandidateTier();
  }

  _AutoplayCandidateTier _autoPickCandidateTier() {
    var releases =
        _automaticAllowsDebrid &&
            !_autoplayDebridExhausted &&
            _canPlayTorrentReleases
        ? _autoplayReleaseCandidates(
            _releases.where(_autoPickReleaseAudioAllowed),
          )
        : const <ReleaseCandidate>[];
    var web = _automaticAllowsWeb
        ? _autoplayWebCandidates(
            _webStreams.where(_autoPickWebStreamAudioAllowed),
          )
        : const <WebStreamResult>[];
    final library = _automaticAllowsLibrary && _librarySearchFinished
        ? unambiguousLibraryAutoPickSources(
                sources: _librarySources,
                episode: widget.episode,
              )
              .where(
                (source) =>
                    !_failedAutoPickLibrarySources.contains(source.stableKey),
              )
              .toList(growable: false)
        : const <LibraryEpisodeSource>[];

    final preferences = _streamPreferences;
    final qualityPriority = preferences.effectiveAutoPickQualityPriority;
    final sourcePriority = preferences.effectiveAutoPickSourcePriority;
    final libraryPriority = sourcePriority.indexOf(
      AutoPickSourcePriority.yourMedia,
    );
    // Library sources do not currently expose trustworthy audio-track
    // metadata, and Plex/device files may not expose a resolution either.
    // Keep that unknown metadata behind all configured network tiers in the
    // migrated default order. Moving Local sources earlier is an explicit opt-in
    // to let an exact local episode win at that source-priority position.
    final libraryWasPromoted =
        libraryPriority >= 0 && libraryPriority < sourcePriority.length - 1;
    final discoveryPending = _automaticDiscoveryPending;
    final canWaitForHigherPriority =
        discoveryPending && !_preferredWebWaitExpired;

    final configuredHeights = {
      for (final quality in qualityPriority) ?quality.targetHeight,
    };

    final languagePools = preferredAudioLanguagePools(
      releases: releases
          .where((r) => configuredHeights.contains(releaseQualityHeight(r)))
          .toList(),
      webStreams: web
          .where((s) => configuredHeights.contains(webStreamQualityHeight(s)))
          .toList(),
      preferredAudio: _preferredAudio,
      preferredAudioLanguage: _preferredTorrentLanguage,
    );
    if (languagePools.isNotEmpty) {
      releases = languagePools.first.releases;
      web = languagePools.first.webStreams;
      final hasLanguageMatch =
          _preferredTorrentLanguage == 'auto' ||
          releases.any(
            (r) =>
                releaseAudioPreferenceRank(
                  r,
                  _preferredAudio,
                  preferredLanguage: _preferredTorrentLanguage,
                ) ==
                0,
          ) ||
          web.any(
            (s) =>
                webStreamAudioPreferenceRank(
                  s,
                  _preferredAudio,
                  preferredLanguage: _preferredAudioLanguage,
                ) ==
                0,
          );
      if (!hasLanguageMatch &&
          canWaitForHigherPriority &&
          !libraryWasPromoted) {
        return const _AutoplayCandidateTier(waiting: true);
      }
    }

    // Quality/source priority applies among viable choices. A previously
    // rejected format must not be reselected just because its label says 4K.
    // Keep it as a bounded fail-open fallback if no healthy configured tier
    // appears, rather than permanently hiding it from manual or auto playback.
    final healthyReleases = releases
        .where(
          (release) =>
              releasePlaybackFailureCount(release, _failureCounts) == 0,
        )
        .toList(growable: false);
    final hasHealthyAlternative =
        healthyReleases.any(
          (release) =>
              configuredHeights.contains(releaseQualityHeight(release)),
        ) ||
        web.any(
          (stream) =>
              configuredHeights.contains(webStreamQualityHeight(stream)),
        );
    final selectableReleases = hasHealthyAlternative || canWaitForHigherPriority
        ? healthyReleases
        : releases;

    for (final quality in qualityPriority) {
      final targetHeight = quality.targetHeight;
      if (targetHeight == null) continue;
      final qualityReleases = selectableReleases
          .where((release) => releaseQualityHeight(release) == targetHeight)
          .toList(growable: false);
      final qualityWeb = web
          .where((stream) => webStreamQualityHeight(stream) == targetHeight)
          .toList(growable: false);
      final qualityLibrary = libraryWasPromoted
          ? library
          : const <LibraryEpisodeSource>[];

      if (qualityReleases.isEmpty &&
          qualityWeb.isEmpty &&
          qualityLibrary.isEmpty) {
        if (canWaitForHigherPriority &&
            (releases.isNotEmpty || web.isNotEmpty || library.isNotEmpty)) {
          return const _AutoplayCandidateTier(waiting: true);
        }
        continue;
      }

      // If the first source class for this exact quality is still searching,
      // briefly wait instead of allowing result arrival order to defeat the
      // user's explicit source priority. The bounded wait timer then fails
      // open to already-discovered candidates.
      if (canWaitForHigherPriority) {
        for (final source in sourcePriority) {
          final hasCandidates = switch (source) {
            AutoPickSourcePriority.debrid => qualityReleases.isNotEmpty,
            AutoPickSourcePriority.web => qualityWeb.isNotEmpty,
            AutoPickSourcePriority.yourMedia => qualityLibrary.isNotEmpty,
          };
          if (hasCandidates) break;
          final sourcePending = switch (source) {
            AutoPickSourcePriority.debrid => _automaticDebridSearchPending,
            AutoPickSourcePriority.web => _automaticWebSearchPending,
            AutoPickSourcePriority.yourMedia => _automaticLibrarySearchPending,
          };
          if (sourcePending) {
            return const _AutoplayCandidateTier(waiting: true);
          }
        }
      }

      return _AutoplayCandidateTier(
        releases: qualityReleases,
        web: qualityWeb,
        library: qualityLibrary,
      );
    }
    // In the default Debrid -> Web -> Local sources order, an exact library item
    // is the safe final fallback only after every configured/audio-matching
    // network tier is exhausted. Library Auto Pick waits for every connected
    // server so a fast first result cannot win before a conflicting remake or
    // season arrives; the manual picker remains progressively populated.
    if (_automaticDebridSearchPending || _automaticWebSearchPending) {
      return const _AutoplayCandidateTier(waiting: true);
    }
    if (library.isNotEmpty) return _AutoplayCandidateTier(library: library);
    if (_automaticLibrarySearchPending) {
      return const _AutoplayCandidateTier(waiting: true);
    }
    return const _AutoplayCandidateTier();
  }

  bool _autoPickReleaseAudioAllowed(ReleaseCandidate release) {
    final preferences = _streamPreferences;
    return switch (preferences.autoPickAudio) {
      AutoPickAudio.any => true,
      AutoPickAudio.dubOnly => releaseSupportsAudioPreference(
        release,
        PlaybackAudioPreference.dub,
      ),
      AutoPickAudio.subOnly => releaseSupportsAudioPreference(
        release,
        PlaybackAudioPreference.sub,
      ),
    };
  }

  bool _autoPickWebStreamAudioAllowed(WebStreamResult stream) {
    final preferences = _streamPreferences;
    return switch (preferences.autoPickAudio) {
      AutoPickAudio.any => true,
      AutoPickAudio.dubOnly => stream.supportsDubAudio,
      AutoPickAudio.subOnly => stream.supportsSubAudio,
    };
  }

  void _finishAutoPickWithManualFallback({String? notice}) {
    if (!_autoPickActive || !mounted) return;
    _autoPickDeadlineTimer?.cancel();
    _autoPickDeadlineTimer = null;
    final preferences = _streamPreferences;
    final quality = preferences.effectiveAutoPickQualityPriority
        .map((item) => item.displayName)
        .join(' → ');
    final audio = switch (preferences.autoPickAudio) {
      AutoPickAudio.any => 'Any audio',
      AutoPickAudio.dubOnly => 'Dub',
      AutoPickAudio.subOnly => 'Sub',
    };
    final source = preferences.effectiveAutoPickSourcePriority
        .map((item) => item.displayName)
        .join(' → ');
    final rules = [quality, audio, source].join(' + ');
    final fallbackNotice =
        notice ??
        (_autoPickFailedAttemptCount > 0
            ? 'Sources matching Auto Pick ($rules) failed to start. '
                  'Choose another source below.'
            : 'No source matched Auto Pick: $rules. '
                  'Choose from the full list below.');
    // Invalidate an in-flight Debrid resolver. Web preflights use the
    // cancellation guard in [_openWebStream] so provider discovery may keep
    // feeding the now-visible manual picker.
    _resolveAttempt++;
    _libraryResolveAttempt++;
    setState(() {
      _autoPickManualFallback = true;
      _autoPickNotice = fallbackNotice;
      _languageFilter = _StreamLanguageFilter.all;
      _languageFilterSelectedInPicker = true;
      if (widget.episode.autoPlay) _autoplayManualFallback = true;
      _autoPlayStarted = false;
      _resolving = false;
      _status = 'Choose a stream';
      _error = null;
    });
  }

  void _startAutoplayRelease(List<ReleaseCandidate> candidates) {
    _autoPlayStarted = true;
    unawaited(
      _resolveCandidate(
        candidates.first,
        continueAutomaticSequence: _failedResolveHashes.isNotEmpty,
      ),
    );
  }

  void _startAutoplayWeb(List<WebStreamResult> candidates) {
    _autoPlayStarted = true;
    _automaticResolveDeadline ??= widget.clock().add(
      _automaticResolveTimeBudget,
    );
    unawaited(_openWebStream(candidates.first, autoplayCandidates: candidates));
  }

  void _startAutoplayLibrary(List<LibraryEpisodeSource> candidates) {
    if (candidates.isEmpty || _autoPickRemainingAttemptBudget <= 0) {
      _finishAutoPickWithManualFallback();
      return;
    }
    _autoPlayStarted = true;
    _automaticResolveDeadline ??= widget.clock().add(
      _automaticResolveTimeBudget,
    );
    unawaited(_openLibrarySource(candidates.first, automatic: true));
  }

  List<ReleaseCandidate> _autoplayReleaseCandidates(
    Iterable<ReleaseCandidate> input, {
    int? preferredQualityHeight,
  }) {
    return rankAutomaticAutoplayReleases(
      input.where(
        (release) =>
            !_failedResolveHashes.contains(release.infoHash.toLowerCase()) &&
            _releaseMatchesEpisodeIdentity(release),
      ),
      language: _languageFilter.name,
      quality: _qualityFilter.name,
      codec: _codecFilter.name,
      hdr: _hdrFilter.name,
      allowBatch: _allowBatchStreams,
      preferredAudio: _preferredAudio,
      preferredAudioLanguage: _preferredTorrentLanguage,
      rankingPreference: _debridRanking,
      device: _deviceProfile,
      failureCounts: _failureCounts,
      sortMode: _sortMode.name,
      preferredProvider: widget.preferredProvider,
      preferredAuthor: widget.preferredAuthor,
      preferredSourceId: widget.preferredSourceId,
      existingPreferredProvider: _seriesPreferences.preferredReleaseProvider,
      existingPreferredReleaseGroup: _seriesPreferences.preferredReleaseGroup,
      preferredQualityHeight:
          preferredQualityHeight ?? widget.preferredQualityHeight,
    );
  }

  List<ReleaseCandidate> _exactAutoplayReleaseCandidates(
    Iterable<ReleaseCandidate> input,
  ) {
    final provider = _normalizedProviderHint(widget.preferredProvider);
    final sourceId = _boundedHint(widget.preferredSourceId, maxLength: 160);
    final author = _normalizedAuthorHint(widget.preferredAuthor);
    if (provider == null && sourceId == null) return const [];
    final ranked = _autoplayReleaseCandidates(input);
    if (ranked.isEmpty) return const [];
    final minimumAudio = ranked
        .map(
          (release) => releaseAudioPreferenceRank(
            release,
            _preferredAudio,
            preferredLanguage: _preferredTorrentLanguage,
          ),
        )
        .reduce((left, right) => left < right ? left : right);
    final minimumSafety = ranked
        .map(
          (release) => automaticPlaybackSafetyScore(
            release,
            device: _deviceProfile,
            previousFailures: releasePlaybackFailureCount(
              release,
              _failureCounts,
            ),
          ),
        )
        .reduce((left, right) => left < right ? left : right);
    final identityMatches = ranked
        .where(
          (release) =>
              !_failedResolveHashes.contains(release.infoHash.toLowerCase()) &&
              ((provider != null &&
                      _normalizedProviderHint(release.provider) == provider) ||
                  (sourceId != null && release.sourceId == sourceId)) &&
              automaticPlaybackSafetyScore(
                    release,
                    device: _deviceProfile,
                    previousFailures: releasePlaybackFailureCount(
                      release,
                      _failureCounts,
                    ),
                  ) ==
                  minimumSafety &&
              releaseAudioPreferenceRank(
                    release,
                    _preferredAudio,
                    preferredLanguage: _preferredTorrentLanguage,
                  ) ==
                  minimumAudio,
        )
        .toList(growable: false);
    if (author == null) return identityMatches;
    return identityMatches
        .where((release) => releaseGroupKey(release.releaseName) == author)
        .toList(growable: false);
  }

  List<WebStreamResult> _autoplayWebCandidates(
    Iterable<WebStreamResult> input, {
    int? preferredQualityHeight,
  }) {
    return rankAutomaticAutoplayWebStreams(
      input.where(
        (stream) =>
            !_failedAutoplayWebStreams.contains(_webStreamKey(stream)) &&
            _webStreamMatchesEpisodeIdentity(stream),
      ),
      language: _languageFilter.name,
      quality: _qualityFilter.name,
      preferredAudio: _preferredAudio,
      preferredAudioLanguage: _preferredAudioLanguage,
      preferredWebProviderId: widget.preferredWebProviderId,
      preferredQualityHeight:
          preferredQualityHeight ?? widget.preferredQualityHeight,
      qualityPreference: _streamPreferences.webStreamQuality,
    );
  }

  String _webStreamKey(WebStreamResult stream) =>
      _opaqueWebStreamIdentity(stream);

  List<WebStreamResult> _filteredWebStreams(
    Iterable<WebStreamResult> input, {
    bool ignoreOptionalFilters = false,
  }) {
    final language = _pickerLanguageFilter;
    final qualityPreference = _streamPreferences.webStreamQuality;
    final preferredAudio = _preferredAudio;
    final result = input.where((stream) {
      if (!_webStreamMatchesEpisodeIdentity(stream)) return false;
      if (ignoreOptionalFilters) return true;
      return _matchesWebPickerOptions(stream, language);
    }).toList();
    result.sort(
      (left, right) => compareWebStreamCandidates(
        left,
        right,
        quality: qualityPreference,
        preferredAudio: preferredAudio,
        useAudioPreference: false,
      ),
    );
    return _providerFairManualWebStreams(result);
  }

  bool _matchesWebPickerOptions(
    WebStreamResult stream,
    _StreamLanguageFilter language, [
    _PickerFilterChange? change,
  ]) {
    if (change == _PickerFilterChange.reset) return true;
    if (change != _PickerFilterChange.audio &&
        !webStreamMatchesAudioFilter(stream, language.name)) {
      return false;
    }
    if (change == _PickerFilterChange.quality) return true;
    final quality = (stream.quality ?? stream.title).toLowerCase();
    return switch (_qualityFilter) {
      _StreamQualityFilter.any => true,
      _StreamQualityFilter.p2160 =>
        quality.contains('2160') || quality.contains('4k'),
      _StreamQualityFilter.p1080 => quality.contains('1080'),
      _StreamQualityFilter.p720 => quality.contains('720'),
    };
  }

  void _recordWebProviderVisibilityDiagnostic({required String phase}) {
    if (_webDiagnosticSessionId.isEmpty) return;
    final visibleStreams = _filteredWebStreams(_webStreams);
    int rawAudioCount(WebStreamAudioCapability capability) => _webStreams
        .where((stream) => stream.effectiveAudioCapability == capability)
        .length;
    final rawUnknownAudioResults = rawAudioCount(
      WebStreamAudioCapability.unknown,
    );
    final rawSubAudioResults = rawAudioCount(WebStreamAudioCapability.sub);
    final rawDubAudioResults = rawAudioCount(WebStreamAudioCapability.dub);
    final rawDualAudioResults = rawAudioCount(
      WebStreamAudioCapability.subAndDub,
    );
    final unknownAudioFallbacks = _languageFilter == _StreamLanguageFilter.all
        ? 0
        : visibleStreams
              .where(
                (stream) =>
                    stream.effectiveAudioCapability ==
                    WebStreamAudioCapability.unknown,
              )
              .length;
    final strictAudioMatches = visibleStreams.length - unknownAudioFallbacks;
    final rawProviderCount = _webStreams
        .map(webStreamProviderIdentity)
        .toSet()
        .length;
    final visibleProviderCount = visibleStreams
        .map(webStreamProviderIdentity)
        .toSet()
        .length;
    final signature = [
      phase,
      _webDiagnosticSessionId,
      rawProviderCount,
      _webStreams.length,
      visibleProviderCount,
      visibleStreams.length,
      _pickerLanguageFilter.name,
      _qualityFilter.name,
      rawUnknownAudioResults,
      rawSubAudioResults,
      rawDubAudioResults,
      rawDualAudioResults,
      strictAudioMatches,
      unknownAudioFallbacks,
    ].join(':');
    if (signature == _lastWebVisibilityDiagnosticSignature) return;
    _lastWebVisibilityDiagnosticSignature = signature;
    unawaited(
      TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'provider-search',
        message: 'Web provider results after filters',
        severity: 'info',
        details: webProviderVisibilityDiagnosticDetails(
          phase: phase,
          diagnosticSessionId: _webDiagnosticSessionId,
          rawProviders: rawProviderCount,
          rawResults: _webStreams.length,
          visibleProviders: visibleProviderCount,
          visibleResults: visibleStreams.length,
          audioFilter: _pickerLanguageFilter.name,
          qualityFilter: _qualityFilter.name,
          rawUnknownAudioResults: rawUnknownAudioResults,
          rawSubAudioResults: rawSubAudioResults,
          rawDubAudioResults: rawDubAudioResults,
          rawDualAudioResults: rawDualAudioResults,
          strictAudioMatches: strictAudioMatches,
          unknownAudioFallbacks: unknownAudioFallbacks,
        ),
      ),
    );
  }

  bool get _hasFailedWebProviders => _webFailures.any(
    (failure) =>
        failure.status == WebProviderFailureStatus.failed ||
        failure.status == WebProviderFailureStatus.unavailable,
  );

  Set<String> get _retryableWebProviderIds => _webFailures
      .where(
        (failure) =>
            failure.status == WebProviderFailureStatus.failed ||
            failure.status == WebProviderFailureStatus.paused,
      )
      .map((failure) => failure.providerId?.trim().toLowerCase())
      .whereType<String>()
      .where((providerId) => providerId.isNotEmpty)
      .toSet();

  List<WebStreamResult> _providerFairManualWebStreams(
    List<WebStreamResult> ranked,
  ) {
    final buckets = <String, List<WebStreamResult>>{};
    for (final stream in ranked) {
      final provider = stream.providerId.trim().isEmpty
          ? stream.providerName.trim().toLowerCase()
          : stream.providerId.trim().toLowerCase();
      buckets.putIfAbsent(provider, () => []).add(stream);
    }
    final ordered = buckets.values.toList(growable: false);
    final longest = ordered.fold<int>(
      0,
      (length, bucket) => bucket.length > length ? bucket.length : length,
    );
    return [
      for (var offset = 0; offset < longest; offset++)
        for (final bucket in ordered)
          if (offset < bucket.length) bucket[offset],
    ];
  }

  ReleaseCandidate _releaseForWebStream(WebStreamResult stream) {
    return ReleaseCandidate(
      infoHash: watchPartyWebReleaseIdentity(
        providerId: stream.providerId,
        uri: stream.uri,
      ),
      magnetUri: '',
      releaseName: '${stream.providerName} / ${stream.title}',
      seeders: 0,
      sourceId: 'web:${stream.providerId}',
      quality: stream.quality,
      provider: stream.providerName,
      isDubbed: stream.supportsDubAudio,
      audioIntent: releaseAudioIntentForWebStream(stream),
      audioLanguages: stream.audioLanguages,
      hasSubtitles: stream.subtitleUri != null,
    );
  }

  StreamReady _readyForWebStream(
    WebStreamResult stream, {
    Uri? validatedUri,
    Map<String, String>? validatedHeaders,
    Uri? validatedSubtitleUri,
    String? mediaContentType,
    String? subtitleContentType,
    bool externalSubtitleRejected = false,
    List<ExternalAudioTrack> externalAudioTracks = const [],
    int rejectedExternalAudioTrackCount = 0,
    PlaybackResourceLease? playbackLease,
  }) {
    final release = _releaseForWebStream(stream);
    return StreamReady(
      uri: validatedUri ?? stream.uri,
      displayName: release.releaseName,
      headers: validatedHeaders ?? stream.headers,
      externalSubtitle: validatedUri == null
          ? stream.subtitleUri
          : validatedSubtitleUri,
      externalSubtitleLanguage: stream.subtitleLanguage,
      externalAudioTracks: externalAudioTracks,
      pendingExternalAudioTracks: validatedUri == null
          ? stream.externalAudioTracks
                .map(
                  (track) => PendingExternalAudioTrack(
                    uri: track.uri,
                    label: track.label,
                    language: track.language,
                    headers: track.headers,
                  ),
                )
                .toList(growable: false)
          : const [],
      rejectedExternalAudioTrackCount: rejectedExternalAudioTrackCount,
      mediaContentType: mediaContentType,
      subtitleContentType: subtitleContentType,
      externalSubtitleRejected: externalSubtitleRejected,
      playbackLease: playbackLease,
      providerId: stream.providerId,
      providerName: '${stream.providerName} web stream',
      providerEpisodeIdentity: stream.episodeIdentity,
      episodeFileNameHint: stream.episodeFileNameHint,
    );
  }

  Future<bool> _confirmSourceDownload({
    required String source,
    required String details,
  }) async {
    if (!mounted) return false;
    return await showTetoDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.download_for_offline_rounded),
            title: Text(context.tr("Download this episode?")),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Text(
                context.tr(
                  '{source}\n\n{details}\n\nThe episode will appear in Download Manager and, once finished, as the first source for this episode.',
                  {'source': source, 'details': details},
                ),
              ),
            ),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(context.tr("Cancel")),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.download_rounded),
                label: Text(context.tr("Download")),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _confirmDirectPeerDownload({bool debridFailed = false}) async {
    if (!mounted) return false;
    return await showTetoDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.public_rounded),
            title: Text(context.tr("Download from public torrent peers?")),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Text(
                '${debridFailed ? '${context.tr('Your Debrid service could not prepare this release.')} ' : ''}'
                '${context.tr('A direct torrent download makes your public IP address visible to peers and trackers and may upload data while the download runs. Only continue for content you are legally allowed to access.')}',
              ),
            ),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(context.tr("Cancel")),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.public_rounded),
                label: Text(context.tr("Download directly")),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<StreamReady> _prepareDebridDownload(ReleaseCandidate release) async {
    String? token;
    try {
      token = await ref
          .read(debridTokenServiceProvider)
          .accessToken(_debridService);
    } catch (_) {
      throw DebridProviderAccessException(_debridService);
    }
    if (token == null || token.isEmpty) {
      throw DebridProviderAccessException(_debridService);
    }
    final resolver = ref.read(debridStreamResolverFactoryProvider)(
      service: _debridService,
      token: token,
      source: _SelectedReleaseSource(release),
    );
    await for (final result
        in resolver
            .resolve(widget.episode)
            .timeout(const Duration(seconds: 60))) {
      if (result case final StreamReady ready) {
        if (ready.uri.scheme.toLowerCase() != 'https' ||
            ready.uri.host.isEmpty ||
            ready.uri.userInfo.isNotEmpty ||
            ready.uri.hasFragment) {
          await ready.playbackLease?.close();
          throw const FormatException(
            'The Debrid service did not return a downloadable HTTPS source.',
          );
        }
        return ready;
      }
    }
    throw StateError('The Debrid service returned no download source.');
  }

  Future<void> _downloadRelease(ReleaseCandidate release) async {
    if (!_offlineDownloadsEnabled) return;
    if (_preparingDownload) return;
    final details = [
      releaseAudioPickerLabel(release),
      release.quality,
      release.provider,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' • ');
    if (!await _confirmSourceDownload(
      source: release.releaseName.replaceAll('\n', ' • '),
      details: details.isEmpty ? 'Torrent source' : details,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _preparingDownload = true);
    _recordDownloadPreparationDiagnostic(
      sourceKind: 'torrent',
      stage: 'source_resolution',
      outcome: 'started',
    );
    StreamReady? debridReady;
    try {
      if (_hasDebrid) {
        try {
          debridReady = await _prepareDebridDownload(release);
          if (!mounted) return;
          await _enqueueOfflineDownload(
            OfflineDownloadRequest(
              anilistMediaId: widget.episode.anilistMediaId,
              malMediaId: widget.episode.malMediaId,
              episode: widget.episode.episode,
              seriesTitle: widget.episode.title,
              episodeTitle: 'Episode ${widget.episode.episode}',
              sourceLabel: release.releaseName,
              transport: DownloadTransport.https,
              sourceUri: debridReady.uri,
              providerId: _debridService.slug,
              providerName: _debridService.displayName,
              quality: release.quality,
              audioLabel: releaseAudioPickerLabel(release),
              mimeType: debridReady.mediaContentType,
              fileExtension: _offlineFileExtension(
                debridReady.uri,
                debridReady.mediaContentType,
              ),
              requestHeaders: debridReady.headers,
            ),
          );
          _recordDownloadPreparationDiagnostic(
            sourceKind: 'torrent',
            stage: 'queue_enqueue',
            outcome: 'succeeded',
            transport: 'debrid_https',
          );
          return;
        } catch (error) {
          if (isTerminalDebridFailoverFailure(error)) rethrow;
          if (!_directTorrentEnabled) rethrow;
          if (!await _confirmDirectPeerDownload(debridFailed: true)) return;
        } finally {
          await debridReady?.playbackLease?.close();
        }
      } else {
        if (!_directTorrentEnabled) {
          throw StateError(
            'Connect a Debrid service or enable Direct peer torrents in Settings.',
          );
        }
        if (!await _confirmDirectPeerDownload()) return;
      }
      if (!mounted) return;
      await _enqueueOfflineDownload(
        OfflineDownloadRequest(
          anilistMediaId: widget.episode.anilistMediaId,
          malMediaId: widget.episode.malMediaId,
          episode: widget.episode.episode,
          seriesTitle: widget.episode.title,
          episodeTitle: 'Episode ${widget.episode.episode}',
          sourceLabel: release.releaseName,
          transport: DownloadTransport.directPeer,
          providerId: release.sourceId,
          providerName: release.provider ?? 'Direct torrent',
          quality: release.quality,
          audioLabel: releaseAudioPickerLabel(release),
          mimeType: 'video/x-matroska',
          fileExtension: 'mkv',
          directPeerCapability: DirectPeerDownloadCapability(
            magnet: release.magnetUri,
            episode: widget.episode.episode,
            season: torrentCandidateRequestedSeason(widget.episode, release),
            absoluteEpisode: absoluteEpisodeNumber(widget.episode),
            requestedSpecial: episodeReferenceIsSpecial(widget.episode),
            allowSeasonRelativeBare: torrentContainerScopesRequestedSeason(
              release.releaseName,
              torrentCandidateRequestedSeason(widget.episode, release),
            ),
            requireNumberingSchemeEvidence:
                episodeReferenceHasUnresolvedSequelNumbering(widget.episode),
            preferredFileIndex: release.preferredFileIndex,
          ),
        ),
      );
      _recordDownloadPreparationDiagnostic(
        sourceKind: 'torrent',
        stage: 'queue_enqueue',
        outcome: 'succeeded',
        transport: 'direct_peer',
      );
    } catch (error) {
      _recordDownloadPreparationDiagnostic(
        sourceKind: 'torrent',
        stage: 'source_resolution',
        outcome: 'failed',
        reasonCode: offlineDownloadPreparationReasonCode(error),
      );
      if (mounted) {
        _showDownloadMessage(offlineDownloadPreparationMessage(error));
      }
    } finally {
      if (mounted) setState(() => _preparingDownload = false);
    }
  }

  Future<void> _downloadWebStream(WebStreamResult stream) async {
    if (!_offlineDownloadsEnabled) return;
    if (_preparingDownload) return;
    if (webStreamRequiresExternalSubtitleDownload(stream)) {
      _showDownloadMessage(
        context.tr(
          "This source uses separate audio or captions that cannot be saved in this beta. Choose another source.",
        ),
      );
      return;
    }
    final details = [
      stream.providerName,
      stream.effectiveAudioCapability.pickerLabel,
      stream.quality,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' • ');
    if (!await _confirmSourceDownload(source: stream.title, details: details)) {
      return;
    }
    if (!mounted) return;
    setState(() => _preparingDownload = true);
    _recordDownloadPreparationDiagnostic(
      sourceKind: 'web',
      stage: 'stream_preflight',
      outcome: 'started',
    );
    ValidatedWebStream? validation;
    try {
      validation = await ref.read(webStreamPreflightProvider)(
        stream.uri,
        stream.headers,
        subtitleUri: stream.subtitleUri,
        audioTracks: stream.externalAudioTracks,
      );
      if (!mounted) return;
      await _enqueueOfflineDownload(
        OfflineDownloadRequest(
          anilistMediaId: widget.episode.anilistMediaId,
          malMediaId: widget.episode.malMediaId,
          episode: widget.episode.episode,
          seriesTitle: widget.episode.title,
          episodeTitle: 'Episode ${widget.episode.episode}',
          sourceLabel: stream.title,
          transport: DownloadTransport.https,
          sourceUri: stream.uri,
          providerId: stream.providerId,
          providerName: stream.providerName,
          quality: stream.quality,
          audioLabel: stream.effectiveAudioCapability.pickerLabel,
          mimeType: validation.contentType,
          fileExtension: _offlineFileExtension(
            stream.uri,
            validation.contentType,
          ),
          requestHeaders: sanitizeWebStreamHeaders(stream.headers),
        ),
      );
      _recordDownloadPreparationDiagnostic(
        sourceKind: 'web',
        stage: 'queue_enqueue',
        outcome: 'succeeded',
        transport: 'https',
      );
    } catch (error) {
      _recordDownloadPreparationDiagnostic(
        sourceKind: 'web',
        stage: 'stream_preflight',
        outcome: 'failed',
        reasonCode: offlineDownloadPreparationReasonCode(error),
      );
      if (mounted) {
        _showDownloadMessage(
          context.tr(
            "This web source could not be prepared for download. Try another source.",
          ),
        );
      }
    } finally {
      await validation?.session?.close();
      if (mounted) setState(() => _preparingDownload = false);
    }
  }

  Future<void> _enqueueOfflineDownload(OfflineDownloadRequest request) async {
    final job = await ref
        .read(downloadManagerProvider.notifier)
        .enqueue(request);
    unawaited(_saveOfflineEpisodeMetadata(job));
    if (!mounted) return;
    _showDownloadMessage(
      context.tr("Episode {value1} was added to Download Manager.", {
        'value1': widget.episode.episode,
      }),
      showManager: true,
    );
  }

  Future<void> _saveOfflineEpisodeMetadata(DownloadJob job) async {
    try {
      await ref
          .read(downloadRepositoryProvider)
          .upsertEpisodeMetadata(
            OfflineEpisodeMetadata(
              anilistMediaId: widget.episode.anilistMediaId,
              episode: widget.episode.episode,
              duration: null,
              metadata: {
                'title': 'Episode ${widget.episode.episode}',
                'sourceLabel': job.sourceLabel,
                if (job.providerName != null) 'provider': job.providerName,
                if (job.quality != null) 'quality': job.quality,
                if (job.audioLabel != null) 'audio': job.audioLabel,
              },
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      AnimeSummary anime;
      try {
        anime = await ref.read(
          animeDetailsProvider(widget.episode.anilistMediaId).future,
        );
      } catch (_) {
        anime = AnimeSummary(
          id: widget.episode.anilistMediaId,
          idMal: widget.episode.malMediaId,
          title: widget.episode.title,
          titleEnglish: widget.episode.titleEnglish,
          titleRomaji: widget.episode.titleRomaji,
          titleNative: widget.episode.titleNative,
          description: 'Saved for offline playback.',
          episodes: widget.episode.episodeCount,
          score: null,
          coverImageUrl: widget.episode.coverImageUrl,
          synonyms: widget.episode.alternativeTitles,
          format: widget.episode.format,
          status: widget.episode.status,
          seasonYear: widget.episode.year,
          isAdult: widget.episode.isAdult,
        );
      }
      await ref.read(offlineCatalogSnapshotServiceProvider).pin(anime);
      ref.invalidate(offlineCatalogSnapshotsProvider);
    } catch (_) {
      // A download remains playable even if optional catalog artwork or
      // episode metadata cannot be cached on the first attempt.
    }
  }

  void _showDownloadMessage(String message, {bool showManager = false}) {
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: showManager
            ? SnackBarAction(
                label: context.tr("OPEN"),
                onPressed: () => router?.push('/downloads'),
              )
            : null,
      ),
    );
  }

  void _recordDownloadPreparationDiagnostic({
    required String sourceKind,
    required String stage,
    required String outcome,
    String? transport,
    String? reasonCode,
  }) {
    unawaited(
      TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'download',
        message: 'Offline download preparation',
        severity: outcome == 'failed' ? 'warning' : 'info',
        details: {
          'source_kind': sourceKind,
          'stage': stage,
          'outcome': outcome,
          'transport': ?transport,
          'reason': ?reasonCode,
        },
      ),
    );
  }

  String _offlineFileExtension(Uri uri, String? mimeType) {
    final mime = mimeType?.toLowerCase().split(';').first.trim();
    if (mime == 'application/vnd.apple.mpegurl' ||
        mime == 'application/x-mpegurl' ||
        uri.path.toLowerCase().endsWith('.m3u8')) {
      // The offline transfer writes a sanitized local playlist plus sibling
      // media resources. Keeping the .m3u8 extension lets MPV resolve those
      // relative references without exposing the upstream playlist.
      return 'm3u8';
    }
    if (mime == 'video/mp4') return 'mp4';
    if (mime == 'video/webm') return 'webm';
    if (mime == 'video/mp2t') return 'ts';
    if (mime == 'video/x-matroska') return 'mkv';
    final match = RegExp(r'\.([A-Za-z0-9]{2,5})$').firstMatch(uri.path);
    final extension = match?.group(1)?.toLowerCase();
    return const {'mkv', 'mp4', 'webm', 'm4v', 'ts'}.contains(extension)
        ? extension!
        : 'mkv';
  }

  Future<void> _openDownloadedSource(DownloadedEpisodeAsset asset) async {
    if (!mounted || _resolving) return;
    setState(() {
      _resolving = true;
      _status = 'Opening downloaded episode…';
      _error = null;
    });
    try {
      if (!await asset.file.exists() || await asset.file.length() <= 0) {
        throw const FileSystemException('Downloaded episode is unavailable.');
      }
      if (!mounted) return;
      final launch = downloadedEpisodePlaybackLaunch(
        asset: asset,
        episode: widget.episode,
        requestedAudio: _requestedAudioFromFilter,
      );
      final playerUri = Uri(
        path: '/player',
        queryParameters: {
          'source': launch.stream.uri.toString(),
          'title': widget.episode.playbackDisplayTitle(
            ref.read(titleLanguagePreferenceProvider),
          ),
          'anilistId': '${widget.episode.anilistMediaId}',
          if (widget.episode.malMediaId != null)
            'malId': '${widget.episode.malMediaId}',
          'episode': '${widget.episode.episode}',
          'watchPartyTargetSourceKey': ?_hostSourceKey,
        },
      );
      context.pushReplacement(playerUri.toString(), extra: launch);
    } on FileSystemException {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _downloadedAsset = null;
        _error = 'The downloaded episode is missing or incomplete.';
      });
      unawaited(_loadConfiguredReleases());
    }
  }

  Future<void> _openLibrarySource(
    LibraryEpisodeSource source, {
    bool automatic = false,
  }) async {
    if (_resolving) return;
    final generation = _releaseSearchGeneration;
    final requestedAudio = _requestedAudioFromFilter;
    if (automatic) {
      final deadlineExpired =
          _automaticResolveDeadline != null &&
          !widget.clock().isBefore(_automaticResolveDeadline!);
      if (!_autoPickActive ||
          _failedAutoPickLibrarySources.contains(source.stableKey) ||
          _autoPickRemainingAttemptBudget <= 0 ||
          deadlineExpired) {
        _finishAutoPickWithManualFallback();
        return;
      }
    }
    final attempt = ++_libraryResolveAttempt;
    setState(() {
      _resolving = true;
      _status = 'Opening ${source.origin.name} local source…';
      _error = null;
    });
    var retryAutomaticSelection = false;
    try {
      final service = ref.read(libraryEpisodeSourceServiceProvider);
      var request = await service.preparePlayback(
        source,
        watchPartyIdentity: _libraryWatchPartyIdentity,
        preferredSubtitleLanguage: _preferredSubtitleLanguageForPreparation,
        preferredAudioLanguage: _preferredAudioLanguage,
        requestedAudio: requestedAudio,
      );
      if (!mounted ||
          generation != _releaseSearchGeneration ||
          attempt != _libraryResolveAttempt ||
          (automatic && !_autoPickActive)) {
        return;
      }
      if (automatic) {
        // Unlike network streams, the private-library player is pushed above
        // this resolver. Stop the selection deadline while playback is active
        // so it cannot reveal a stale manual fallback underneath the player.
        _autoPickDeadlineTimer?.cancel();
        _autoPickDeadlineTimer = null;
      }
      var result = await _openLibraryPlayer(request, automatic: automatic);
      var recovery = libraryPlaybackRecoveryAction(
        result: result,
        supportsCompatibilityTranscode: source.supportsCompatibilityTranscode,
        usedCompatibilityStream: request.isCompatibilityStream,
      );
      if (recovery == LibraryPlaybackRecoveryAction.retryCompatibility) {
        if (!mounted ||
            generation != _releaseSearchGeneration ||
            attempt != _libraryResolveAttempt ||
            (automatic && !_autoPickActive)) {
          return;
        }
        setState(() {
          _status = 'Trying a compatible stream from the media server…';
          _error = null;
        });
        request = await service.preparePlayback(
          source,
          watchPartyIdentity: _libraryWatchPartyIdentity,
          preferredSubtitleLanguage: _preferredSubtitleLanguageForPreparation,
          preferredAudioLanguage: _preferredAudioLanguage,
          requestedAudio: requestedAudio,
          forceCompatibility: true,
        );
        if (!mounted ||
            generation != _releaseSearchGeneration ||
            attempt != _libraryResolveAttempt ||
            (automatic && !_autoPickActive)) {
          return;
        }
        result = await _openLibraryPlayer(request, automatic: automatic);
        recovery = libraryPlaybackRecoveryAction(
          result: result,
          supportsCompatibilityTranscode: source.supportsCompatibilityTranscode,
          // This came from the explicit compatibility branch. A failed retry
          // is terminal even if a lightweight service double omits the marker.
          usedCompatibilityStream: true,
        );
      }
      if (recovery == LibraryPlaybackRecoveryAction.finish && automatic) {
        _finishAutoPickWithManualFallback(
          notice: result?.completed == true
              ? 'Playback finished. Choose another source below.'
              : 'Playback closed. Choose a source below to play again.',
        );
        return;
      }
      if (recovery == LibraryPlaybackRecoveryAction.advanceSource) {
        throw const _LibraryPlaybackStartupException();
      }
    } catch (error, stackTrace) {
      if (!mounted ||
          generation != _releaseSearchGeneration ||
          attempt != _libraryResolveAttempt) {
        return;
      }
      if (automatic) {
        _failedAutoPickLibrarySources.add(source.stableKey);
        unawaited(
          recordAnonymousHandledError(
            area: AnonymousErrorArea.playback,
            error: error,
            stack: stackTrace,
          ),
        );
        final withinBudget =
            _autoPickFailedAttemptCount < _maxAutomaticResolveCandidates &&
            (_automaticResolveDeadline == null ||
                widget.clock().isBefore(_automaticResolveDeadline!));
        final remainingTier = _autoPickCandidateTier();
        final hasRemainingCandidate =
            remainingTier.releases.isNotEmpty ||
            remainingTier.web.isNotEmpty ||
            remainingTier.library.isNotEmpty;
        if (withinBudget &&
            (hasRemainingCandidate ||
                remainingTier.waiting ||
                _automaticDiscoveryPending)) {
          setState(() {
            _resolving = false;
            _autoPlayStarted = false;
            _status = _automaticDiscoveryPending
                ? 'That media item failed. Waiting for other sources…'
                : 'That media item failed. Trying another stream…';
            _error = null;
          });
          retryAutomaticSelection = true;
        } else {
          _finishAutoPickWithManualFallback();
        }
      } else {
        setState(() {
          _error =
              'This private-library episode could not be prepared. Refresh '
              'the media source and try again.';
        });
      }
    } finally {
      if (mounted &&
          generation == _releaseSearchGeneration &&
          attempt == _libraryResolveAttempt &&
          _resolving) {
        setState(() => _resolving = false);
      }
    }
    if (retryAutomaticSelection && mounted) {
      Future<void>.microtask(
        () => _tryStartAutoPlay(
          generation: generation,
          allowWebFallback: _debridSearchFinished,
        ),
      );
    }
  }

  Future<LibraryPlaybackResult?> _openLibraryPlayer(
    LibraryPlaybackRequest request, {
    required bool automatic,
  }) => ref.read(libraryPlaybackRouteOpenerProvider)(
    context,
    request,
    automatic: automatic,
  );

  LibraryWatchPartyIdentity get _libraryWatchPartyIdentity =>
      LibraryWatchPartyIdentity(
        anilistMediaId: widget.episode.anilistMediaId,
        episode: widget.episode.episode,
        title: widget.episode.displayTitle(
          ref.read(titleLanguagePreferenceProvider),
        ),
        episodeCount: widget.episode.episodeCount,
      );

  Future<void> _openWebStream(
    WebStreamResult stream, {
    List<WebStreamResult>? autoplayCandidates,
  }) async {
    if (!mounted || _resolving) return;
    // WidgetRef belongs to this route and becomes invalid as soon as the
    // resolver is replaced. Capture the long-lived dependencies before the
    // asynchronous preflight so a late completion never reads a disposed ref.
    final preflight = ref.read(webStreamPreflightProvider);
    final addonStore = ref.read(addonStoreProvider);
    final preferredAudio = _preferredAudio;
    final requestedAudio = _requestedAudioFromFilter;
    final hasConnectedDebrid = _hasDebrid;
    final fallbackDebridService = _debridService;
    final episode = widget.episode;
    final generation = _releaseSearchGeneration;
    final automatic = autoplayCandidates != null;
    bool autoPickCancelled() =>
        automatic && _autoPickEnabledForOpen && _autoPickManualFallback;
    final availableBudget = automatic
        ? (_autoPickActive
              ? _autoPickRemainingAttemptBudget
              : (_maxAutomaticResolveCandidates -
                        _failedAutoplayWebStreams.length)
                    .clamp(0, _maxAutomaticResolveCandidates))
        : 1;
    if (automatic && availableBudget <= 0) {
      if (_autoPickActive) {
        _finishAutoPickWithManualFallback();
        return;
      }
      setState(() {
        _resolving = false;
        _loadingReleases = false;
        _autoPlayStarted = true;
        _autoplayBudgetExhausted = true;
        _status = 'Automatic stream checks exhausted';
        _error = 'No playable stream passed the bounded preflight checks.';
      });
      return;
    }
    final seen = <String>{};
    final candidates = <WebStreamResult>[];
    for (final candidate in autoplayCandidates ?? [stream]) {
      final key = _webStreamKey(candidate);
      if ((automatic && _failedAutoplayWebStreams.contains(key)) ||
          !seen.add(key)) {
        continue;
      }
      candidates.add(candidate);
      if (candidates.length >= availableBudget) break;
    }
    if (candidates.isEmpty) {
      if (automatic) {
        _autoPlayStarted = false;
        if (_autoPickActive && !_automaticDiscoveryPending) {
          _finishAutoPickWithManualFallback();
        }
      }
      return;
    }
    final discoveredStreams = [..._webStreams];
    setState(() {
      _resolving = true;
      _status = 'Checking ${stream.providerName} stream…';
      _error = null;
      _manualRecoverySource = null;
      _torrentStorageFailure = null;
    });
    Object? lastError;
    for (final candidate in candidates) {
      if (!mounted ||
          generation != _releaseSearchGeneration ||
          autoPickCancelled()) {
        return;
      }
      if (automatic &&
          _automaticResolveDeadline != null &&
          !widget.clock().isBefore(_automaticResolveDeadline!)) {
        break;
      }
      setState(() => _status = 'Checking ${candidate.providerName} stream…');
      ValidatedWebStream? validated;
      var leaseTransferred = false;
      try {
        validated = await preflight(
          candidate.uri,
          candidate.headers,
          subtitleUri: candidate.subtitleUri,
          audioTracks: candidate.externalAudioTracks,
        );
        try {
          await addonStore.recordProviderSuccess(candidate.providerId);
        } catch (_) {
          // Provider health accounting is best-effort and never gates play.
        }
        if (!mounted ||
            generation != _releaseSearchGeneration ||
            autoPickCancelled()) {
          await validated.session?.close();
          return;
        }
        final release = _releaseForWebStream(candidate);
        final alternativeHashes = <String>{release.infoHash.toLowerCase()};
        final debridAlternatives = hasConnectedDebrid
            ? _autoplayReleaseCandidates(
                    _releases,
                    preferredQualityHeight: releaseQualityHeight(release),
                  )
                  .where(
                    (alternative) =>
                        !_failedResolveHashes.contains(
                          alternative.infoHash.toLowerCase(),
                        ) &&
                        alternativeHashes.add(
                          alternative.infoHash.toLowerCase(),
                        ),
                  )
                  .toList(growable: false)
            : const <ReleaseCandidate>[];
        await _rememberStreamSelection(release);
        if (!mounted ||
            generation != _releaseSearchGeneration ||
            autoPickCancelled()) {
          await validated.session?.close();
          return;
        }
        final ready = _readyForWebStream(
          candidate,
          validatedUri: validated.uri,
          validatedHeaders: validated.headers,
          validatedSubtitleUri: validated.subtitleUri,
          mediaContentType: validated.contentType,
          subtitleContentType: validated.subtitleContentType,
          externalSubtitleRejected: validated.subtitleRejected,
          externalAudioTracks: validated.audioTracks,
          rejectedExternalAudioTrackCount: validated.rejectedAudioTrackCount,
          playbackLease: validated.session,
        );
        verifyPlaybackEpisodeIdentity(
          episode: episode,
          stream: ready,
          release: release,
        );
        final alternativeSeen = <String>{};
        final directAlternatives = <WebStreamResult>[];
        for (final alternative in [...discoveredStreams, ...candidates]) {
          final key = _webStreamKey(alternative);
          if (key == _webStreamKey(candidate) || !alternativeSeen.add(key)) {
            continue;
          }
          directAlternatives.add(alternative);
        }
        directAlternatives.sort(
          (left, right) => compareAutoplayWebStreams(
            left,
            right,
            preferredAudio: preferredAudio,
            preferredWebProviderId: candidate.providerId,
            preferredQualityHeight: webStreamQualityHeight(candidate),
            qualityPreference: _streamPreferences.webStreamQuality,
          ),
        );
        final playerUri = Uri(
          path: '/player',
          queryParameters: {
            'source': validated.uri.toString(),
            'title': episode.playbackDisplayTitle(
              ref.read(titleLanguagePreferenceProvider),
            ),
            'anilistId': '${episode.anilistMediaId}',
            if (episode.malMediaId != null) 'malId': '${episode.malMediaId}',
            'episode': '${episode.episode}',
            'watchPartyTargetSourceKey': ?_hostSourceKey,
            if (debridAlternatives.isNotEmpty)
              'debrid': fallbackDebridService.slug,
          },
        );
        setState(() => _resolving = false);
        _prepareExactWatchPartySourceHandoff(release);
        context.pushReplacement(
          playerUri.toString(),
          extra: PlaybackLaunch(
            stream: ready,
            episode: episode,
            selectedRelease: release,
            requestedAudio: requestedAudio,
            alternatives: debridAlternatives,
            directAlternatives: directAlternatives
                .map(
                  (alternative) => PlaybackStreamOption(
                    stream: _readyForWebStream(alternative),
                    release: _releaseForWebStream(alternative),
                  ),
                )
                .toList(growable: false),
          ),
        );
        leaseTransferred = true;
        return;
      } catch (error, stackTrace) {
        if (!leaseTransferred) {
          await validated?.session?.close();
        }
        final failureReason = error is EpisodeIdentityMismatchException
            ? error.reasonCode
            : error is TimeoutException
            ? 'timeout'
            : 'validation_failed';
        final safeFailure = error is EpisodeIdentityMismatchException
            ? error
            : WebStreamPreflightFailure(failureReason);
        lastError = safeFailure;
        if (automatic) {
          _failedAutoplayWebStreams.add(_webStreamKey(candidate));
        } else if (mounted && generation == _releaseSearchGeneration) {
          _failedManualWeb.add(_webStreamKey(candidate));
        }
        if (shouldRecordResolveCrashReport(safeFailure)) {
          unawaited(
            recordAnonymousHandledError(
              area: AnonymousErrorArea.playback,
              error: safeFailure,
              stack: stackTrace,
            ),
          );
        }
        try {
          await addonStore.recordProviderFailure(
            candidate.providerId,
            safeFailure,
          );
        } catch (_) {
          // Provider health accounting is best-effort.
        }
        try {
          await TetoTvDatabase.instance.recordDiagnosticEvent(
            category: 'stream-preflight',
            message:
                'provider=${_boundedDiagnosticField(candidate.providerId)} '
                'stage=preflight status=failed reason=$failureReason',
          );
        } catch (_) {
          // Local diagnostics must never stop deterministic failover.
        }
      }
    }
    if (!mounted ||
        generation != _releaseSearchGeneration ||
        autoPickCancelled()) {
      return;
    }
    if (automatic && _automaticDebridSearchPending) {
      setState(() {
        _resolving = false;
        _autoPlayStarted = false;
        _status = _useDirectTorrent
            ? 'Web streams failed. Waiting for torrent sources…'
            : 'Web streams failed. Waiting for Debrid sources…';
        _error = null;
      });
      return;
    }
    final automaticBudgetExpired =
        automatic &&
        ((_automaticResolveDeadline != null &&
                !widget.clock().isBefore(_automaticResolveDeadline!)) ||
            (_autoPickActive
                ? _autoPickFailedAttemptCount >= _maxAutomaticResolveCandidates
                : _failedAutoplayWebStreams.length >=
                      _maxAutomaticResolveCandidates));
    if (automaticBudgetExpired) {
      if (_autoPickActive) {
        _finishAutoPickWithManualFallback();
        return;
      }
      setState(() {
        _resolving = false;
        _loadingReleases = false;
        _autoPlayStarted = true;
        _autoplayBudgetExhausted = true;
        _status = 'Automatic stream checks timed out';
        _error = (lastError ?? 'No playable stream passed preflight in time.')
            .toString()
            .replaceFirst('FormatException: ', '');
      });
      return;
    }
    if (automatic && _automaticWebSearchPending && !_preferredWebWaitExpired) {
      setState(() {
        _resolving = false;
        _autoPlayStarted = false;
        _status = 'Waiting for the remaining web providers…';
        _error = null;
      });
      return;
    }
    final remainingTier = _autoPickActive ? _autoPickCandidateTier() : null;
    final canRetryDebrid = remainingTier == null
        ? !_autoplayDebridExhausted &&
              _releases.any(
                (release) => !_failedResolveHashes.contains(
                  release.infoHash.toLowerCase(),
                ),
              )
        : remainingTier.releases.isNotEmpty;
    final canRetryWeb =
        remainingTier?.web.isNotEmpty ??
        _autoplayWebCandidates(_webStreams).isNotEmpty;
    final canRetryLibrary = remainingTier?.library.isNotEmpty ?? false;
    if (automatic && (canRetryDebrid || canRetryWeb || canRetryLibrary)) {
      setState(() {
        _resolving = false;
        _autoPlayStarted = false;
        _status = 'Trying another stream…';
        _error = null;
      });
      Future<void>.microtask(
        () => _tryStartAutoPlay(generation: generation, allowWebFallback: true),
      );
      return;
    }
    if (_autoPickActive) {
      _finishAutoPickWithManualFallback();
      return;
    }
    setState(() {
      _resolving = false;
      if (automatic) {
        // Once the preferred-provider discovery window has elapsed, an
        // exhausted candidate set is terminal even if unrelated providers
        // remain hung. Keep autoplay out of the manual picker and make Retry
        // start a genuinely fresh provider session.
        _loadingReleases = false;
        _autoplayBudgetExhausted = true;
        _autoPlayStarted = true;
      }
      _status = 'Stream check failed';
      if (!automatic) _manualRecoverySource = _ManualRecoverySource.web;
      _error = switch (lastError) {
        EpisodeIdentityMismatchException() =>
          'This source matched a different episode.',
        WebStreamPreflightFailure(reasonCode: 'timeout') =>
          'This source took too long to respond.',
        WebStreamPreflightFailure() =>
          'This web source did not return a playable video.',
        _ => 'No playable web stream passed preflight.',
      };
    });
  }

  void _resolveManual() {
    final magnet = _magnetController.text.trim();
    if (!magnet.startsWith('magnet:?')) {
      setState(() => _error = 'Enter a valid magnet URI.');
      return;
    }
    final source = _ManualReleaseSource(magnet);
    _beginResolveSequence();
    _resolve(
      source,
      selected: source.candidate(widget.episode),
      userInitiated: true,
    );
  }

  Future<void> _resolveCandidate(
    ReleaseCandidate candidate, {
    bool continueAutomaticSequence = false,
    bool userInitiated = false,
  }) async {
    if (!_canPlayTorrentReleases) {
      await context.push('/settings/accounts');
      if (!mounted) return;
      await _initialize();
      return;
    }
    if (!continueAutomaticSequence) _beginResolveSequence();
    await _rememberStreamSelection(candidate);
    if (!mounted) return;
    await _resolve(
      _SelectedReleaseSource(candidate),
      selected: candidate,
      userInitiated: userInitiated,
    );
  }

  void _selectTorrentManually(ReleaseCandidate candidate) =>
      unawaited(_resolveCandidate(candidate, userInitiated: true));

  ReleaseCandidate? _nextManualTorrent(
    List<ReleaseCandidate> visible, {
    required DirectTorrentStorageException? storageFailure,
    required int? smallerLimit,
  }) {
    final last = _lastAttemptedRelease;
    final height = last == null ? null : releaseQualityHeight(last);
    ReleaseCandidate? first;
    for (final item in visible) {
      if (_failedManualTorrents.contains(item.infoHash.toLowerCase())) continue;
      if (storageFailure != null &&
          (smallerLimit == null ||
              !isWithinTorrentSizeLimit(item, smallerLimit))) {
        continue;
      }
      if (height != null && releaseQualityHeight(item) == height) return item;
      first ??= item;
    }
    return first;
  }

  void _beginResolveSequence() {
    _failedResolveHashes.clear();
    _automaticResolveDeadline ??= widget.clock().add(
      _automaticResolveTimeBudget,
    );
  }

  String _exhaustedReleaseMessage(int attempted) {
    final subject = attempted == 1
        ? 'the selected release'
        : '$attempted different releases';
    return 'Real-Debrid could not provide $subject. Choose another authorized '
        'source or try again later.';
  }

  Future<void> _recordRealDebridFailure(
    RealDebridException error,
    String sourceId,
  ) async {
    try {
      await TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'debrid-resolution',
        message: 'Real-Debrid resolution failure',
        details: {
          'service': DebridService.realDebrid.slug,
          'kind': error.kind.name,
          if (error.code != null) 'code': error.code,
          'sourceId': _safeDiagnosticSourceId(sourceId),
        },
      );
    } catch (_) {
      // Diagnostics are best-effort and must never block failover.
    }
  }

  Future<void> _recordDirectTorrentMetadataTimeout({
    required Duration elapsed,
  }) async {
    try {
      await TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'direct-torrent-resolution',
        severity: 'warning',
        message: 'Direct torrent metadata unavailable',
        details: {
          'stage': 'metadata',
          'reason': 'metadata_timeout',
          'source_kind': 'direct_torrent',
          'elapsed_ms': elapsed.inMilliseconds.clamp(0, 86400000),
          'outcome': 'recoverable',
        },
      );
    } catch (_) {
      // A diagnostic write must not interrupt source failover or recovery.
    }
  }

  String _safeDiagnosticSourceId(String sourceId) {
    if (sourceId.contains('://')) return 'external-source';
    final withoutHashes = sourceId.replaceAll(
      RegExp(r'[a-f0-9]{32,64}', caseSensitive: false),
      'redacted',
    );
    return withoutHashes
        .replaceAll(RegExp(r'[^a-zA-Z0-9:._-]'), '_')
        .substring(0, withoutHashes.length.clamp(0, 64));
  }

  List<ReleaseCandidate> _filteredAndSortedReleases(
    Iterable<ReleaseCandidate> releases, {
    bool ignoreOptionalFilters = false,
  }) {
    final language = _pickerLanguageFilter;
    final preferredAudio = _preferredAudio;
    final preferredLanguage = _preferredTorrentLanguage;
    final filtered = releases.where((release) {
      return releaseCodecIsPlayableOnDevice(release, device: _deviceProfile) &&
          _releaseMatchesEpisodeIdentity(release) &&
          (ignoreOptionalFilters ||
              _matchesTorrentPickerOptions(release, language));
    }).toList();
    final accountHashes = {
      for (final item in _accountHistory)
        if (item.ready && item.service == _debridService && item.hash != null)
          item.hash!.toLowerCase(),
    };
    filtered.sort((left, right) {
      if (preferredLanguage != 'auto') {
        final language =
            releaseAudioPreferenceRank(
              left,
              preferredAudio,
              preferredLanguage: preferredLanguage,
            ).compareTo(
              releaseAudioPreferenceRank(
                right,
                preferredAudio,
                preferredLanguage: preferredLanguage,
              ),
            );
        if (language != 0) return language;
      }
      final leftOwned = accountHashes.contains(left.infoHash.toLowerCase());
      final rightOwned = accountHashes.contains(right.infoHash.toLowerCase());
      if (leftOwned != rightOwned) return leftOwned ? -1 : 1;
      return compareStreamReleases(
        left,
        right,
        device: _deviceProfile,
        failureCounts: _failureCounts,
        sortMode: _sortMode.name,
        preferredProvider: _seriesPreferences.preferredReleaseProvider,
        preferredReleaseGroup: _seriesPreferences.preferredReleaseGroup,
        preferredAudio: preferredAudio,
        preferredAudioLanguage: preferredLanguage,
        rankingPreference: _debridRanking,
      );
    });
    return filtered;
  }

  bool _matchesTorrentPickerOptions(
    ReleaseCandidate release,
    _StreamLanguageFilter language, [
    _PickerFilterChange? change,
  ]) =>
      change == _PickerFilterChange.reset ||
      releaseMatchesStreamFilters(
        release,
        language: change == _PickerFilterChange.audio ? 'all' : language.name,
        quality: change == _PickerFilterChange.quality
            ? 'any'
            : _qualityFilter.name,
        codec: _codecFilter.name,
        hdr: _hdrFilter.name,
        allowBatch: _allowBatchStreams,
      );

  List<DebridAccountHistoryItem> _matchedAccountHistoryForPicker(
    List<ReleaseCandidate> visibleReleases, {
    _PickerFilterChange? change,
  }) {
    final visibleHashes = {
      for (final release in visibleReleases) release.infoHash.toLowerCase(),
    };
    final filter =
        change == _PickerFilterChange.audio ||
            change == _PickerFilterChange.reset
        ? _StreamLanguageFilter.all
        : _pickerLanguageFilter;
    return [
          for (final item in _accountHistory)
            if (_historyItemMatchesEpisode(item) &&
                item.name.toLowerCase().contains(
                  _streamSearchQuery.toLowerCase(),
                ) &&
                (item.hash == null ||
                    !visibleHashes.contains(item.hash!.toLowerCase())))
              item,
        ]
        .where((item) {
          final matchingRelease = item.hash == null
              ? null
              : _releases
                    .where(
                      (release) =>
                          release.infoHash.toLowerCase() ==
                          item.hash!.toLowerCase(),
                    )
                    .firstOrNull;
          final release = matchingRelease ?? item.release;
          if (!releaseCodecIsPlayableOnDevice(
            release,
            device: _deviceProfile,
          )) {
            return false;
          }
          // A filename without a declared or recognizable audio mode belongs in
          // All, never a guessed Sub/Dub bucket.
          if (filter != _StreamLanguageFilter.all &&
              release.audioIntent == ReleaseAudioIntent.unknown &&
              releaseExplicitAudioPreference(release) == null &&
              !releaseAdvertisesDualAudio(release)) {
            return false;
          }
          return _matchesTorrentPickerOptions(release, filter, change);
        })
        .toList(growable: false);
  }

  bool _releaseMatchesEpisodeIdentity(ReleaseCandidate release) =>
      !_episodeRejectedHashes.contains(release.infoHash.toLowerCase()) &&
      !assessReleaseCandidateEpisodeIdentity(
        widget.episode,
        release,
      ).isMismatch;

  bool _webStreamMatchesEpisodeIdentity(WebStreamResult stream) =>
      !assessEpisodeCandidate(
        episode: widget.episode,
        label: stream.title,
        identity: stream.episodeIdentity,
        fileNameHint: stream.episodeFileNameHint,
      ).isMismatch;

  _TorrentPickerResults _visibleTorrentResults(
    _StreamLanguageFilter language,
  ) => _torrentPickerResults.read(
    (
      widget.episode,
      _releases,
      _accountHistory,
      _episodeRejectedHashes,
      _debridService,
      _deviceProfile,
      _failureCounts,
      _streamSearchQuery,
      _smallerTorrentLimit,
      _useDirectTorrent,
      language,
      _qualityFilter,
      _codecFilter,
      _hdrFilter,
      _sortMode,
      _allowBatchStreams,
      _preferredAudio,
      _preferredTorrentLanguage,
      _seriesPreferences.preferredReleaseProvider,
      _seriesPreferences.preferredReleaseGroup,
    ),
    () {
      final releases = _filteredAndSortedReleases(_releases)
          .where(
            (release) =>
                releaseMatchesLocalStreamSearch(release, _streamSearchQuery),
          )
          .where((release) {
            final limit = _useDirectTorrent ? _smallerTorrentLimit : null;
            return limit == null || isWithinTorrentSizeLimit(release, limit);
          })
          .toList(growable: false);
      final query = _streamSearchQuery.toLowerCase();
      return (
        rows: _PickerRows(
          releases,
          (release) => 'debrid:${release.infoHash.toLowerCase()}',
        ),
        matchedHistory: _matchedAccountHistoryForPicker(releases),
        visibleHistory: [
          for (final item in _accountHistory)
            if (item.service == _debridService &&
                item.name.toLowerCase().contains(query))
              item,
        ],
        accountHashes: {
          for (final item in _accountHistory)
            if (item.ready &&
                item.service == _debridService &&
                item.hash != null)
              item.hash!.toLowerCase(),
        },
      );
    },
  );

  _PickerRows<WebStreamResult> _visibleWebRows(
    _StreamLanguageFilter language,
  ) => _webPickerRows.read(
    (
      widget.episode,
      _webStreams,
      _streamSearchQuery,
      language,
      _qualityFilter,
      _streamPreferences.webStreamQuality,
      _preferredAudio,
    ),
    () => _PickerRows(
      _filteredWebStreams(_webStreams)
          .where(
            (stream) => webStreamMatchesLocalSearch(stream, _streamSearchQuery),
          )
          .toList(growable: false),
      (stream) => 'web:${_opaqueWebStreamIdentity(stream)}',
    ),
  );

  _EmptyPickerHint? _describeEmptyPicker(
    BuildContext context,
    _StreamLanguageFilter language,
  ) {
    final sizeLimit = _useDirectTorrent ? _smallerTorrentLimit : null;
    final hasAudio = language != _StreamLanguageFilter.all;
    final hasQuality = _qualityFilter != _StreamQualityFilter.any;
    final hasOther =
        _codecFilter != _StreamCodecFilter.any ||
        _hdrFilter != _StreamHdrFilter.any ||
        !_allowBatchStreams;
    if (!hasAudio && !hasQuality && sizeLimit == null && !hasOther) return null;

    // Evaluate only for a settled, empty picker. Count rows without sorting
    // or rehashing them, using the same safety and search gates as the picker.
    final releases = _releases
        .where(
          (release) =>
              releaseCodecIsPlayableOnDevice(release, device: _deviceProfile) &&
              _releaseMatchesEpisodeIdentity(release) &&
              releaseMatchesLocalStreamSearch(release, _streamSearchQuery),
        )
        .toList(growable: false);
    final web = _webStreams
        .where(
          (stream) =>
              _webStreamMatchesEpisodeIdentity(stream) &&
              webStreamMatchesLocalSearch(stream, _streamSearchQuery),
        )
        .toList(growable: false);

    for (final change in [
      if (hasAudio) _PickerFilterChange.audio,
      if (hasQuality) _PickerFilterChange.quality,
      if (sizeLimit != null) _PickerFilterChange.size,
      _PickerFilterChange.reset,
    ]) {
      final relaxSize =
          change == _PickerFilterChange.size ||
          change == _PickerFilterChange.reset;
      final torrents = releases
          .where(
            (release) =>
                _matchesTorrentPickerOptions(release, language, change) &&
                (relaxSize ||
                    sizeLimit == null ||
                    isWithinTorrentSizeLimit(release, sizeLimit)),
          )
          .toList(growable: false);
      final count =
          torrents.length +
          _matchedAccountHistoryForPicker(torrents, change: change).length +
          web
              .where(
                (stream) => _matchesWebPickerOptions(stream, language, change),
              )
              .length;
      if (count == 0) continue;
      final audio = context.tr(
        language == _StreamLanguageFilter.dub ? 'DUB' : 'SUB',
      );
      final quality = switch (_qualityFilter) {
        _StreamQualityFilter.p2160 => '4K',
        _StreamQualityFilter.p1080 => '1080p',
        _StreamQualityFilter.p720 => '720p',
        _StreamQualityFilter.any => '',
      };
      final message = switch (change) {
        _PickerFilterChange.audio => context.tr(
          'Sources matching the other filters: {count}. None match {audio}.',
          {'count': count, 'audio': audio},
        ),
        _PickerFilterChange.quality => context.tr(
          'Sources matching the other filters: {count}. None match {quality}.',
          {'count': count, 'quality': quality},
        ),
        _PickerFilterChange.size => context.tr(
          'No results have a known size within {size}. Sources without the limit: {count}.',
          {'count': count, 'size': torrentStorageSizeLabel(sizeLimit!)},
        ),
        _PickerFilterChange.reset => context.tr(
          'Sources hidden by the current filter combination: {count}.',
          {'count': count},
        ),
      };
      final label = switch (change) {
        _PickerFilterChange.audio =>
          count == 1
              ? context.tr('Show 1 source')
              : context.tr('Show all {count}', {'count': count}),
        _PickerFilterChange.quality => context.tr('Show all qualities'),
        _PickerFilterChange.size => context.tr('Remove size limit'),
        _PickerFilterChange.reset => context.tr('Reset filters'),
      };
      return (
        message: message,
        label: label,
        onPressed: () => _relaxPicker(change),
      );
    }
    return null;
  }

  void _relaxPicker(_PickerFilterChange change) {
    if (change == _PickerFilterChange.size) {
      setState(() => _smallerTorrentLimit = null);
      return;
    }
    _updatePicker(() {
      switch (change) {
        case _PickerFilterChange.audio:
          _languageFilter = _StreamLanguageFilter.all;
          _languageFilterSelectedInPicker = true;
        case _PickerFilterChange.quality:
          _qualityFilter = _StreamQualityFilter.any;
        case _PickerFilterChange.reset:
          _languageFilter = _StreamLanguageFilter.all;
          _languageFilterSelectedInPicker = true;
          _qualityFilter = _StreamQualityFilter.any;
          _codecFilter = _StreamCodecFilter.any;
          _hdrFilter = _StreamHdrFilter.any;
          _allowBatchStreams = true;
          _smallerTorrentLimit = null;
        case _PickerFilterChange.size:
          break;
      }
    });
  }

  Future<void> _rememberPickerPreferences() async {
    final writePreferences = ref.read(seriesPreferencesWriterProvider);
    if (_languageFilter != _StreamLanguageFilter.all) {
      unawaited(
        ref
            .read(settingsPreferencesProvider.notifier)
            .setPreferredAudio(
              _languageFilter == _StreamLanguageFilter.dub
                  ? PlaybackAudioPreference.dub
                  : PlaybackAudioPreference.sub,
            ),
      );
    }
    _seriesPreferences = _seriesPreferences.copyWith(
      preferredStreamLanguage: _languageFilter.name,
      preferredQuality: _qualityFilter.name,
      preferredCodec: _codecFilter.name,
      preferredHdrMode: _hdrFilter.name,
      allowBatchStreams: _allowBatchStreams,
      streamSortMode: _sortMode.name,
    );
    try {
      await writePreferences(widget.episode.anilistMediaId, _seriesPreferences);
    } catch (_) {
      // A local preference write must never block stream selection.
    }
  }

  Future<void> _rememberStreamSelection(ReleaseCandidate candidate) async {
    final writePreferences = ref.read(seriesPreferencesWriterProvider);
    _seriesPreferences = _seriesPreferences.copyWith(
      preferredReleaseProvider: candidate.provider,
      clearPreferredReleaseProvider: candidate.provider == null,
      preferredReleaseGroup: releaseGroupKey(candidate.releaseName),
      clearPreferredReleaseGroup:
          releaseGroupKey(candidate.releaseName) == null,
    );
    try {
      await writePreferences(widget.episode.anilistMediaId, _seriesPreferences);
    } catch (_) {
      // A local preference write must never block playback.
    }
  }

  void _updatePicker(VoidCallback update) {
    final previousLanguage = _pickerLanguageFilter;
    final previousQuality = _qualityFilter;
    setState(update);
    if (previousLanguage != _pickerLanguageFilter ||
        previousQuality != _qualityFilter) {
      _recordWebProviderVisibilityDiagnostic(phase: 'filter_changed');
    }
    unawaited(_rememberPickerPreferences());
  }

  /// Watch Together followers can enter this route with pushReplacement,
  /// leaving no route beneath it. Keep repeated Back activations idempotent
  /// and always provide a deterministic root destination.
  void _returnFromResolver() {
    if (!mounted || _returningFromResolver) return;
    _returningFromResolver = true;
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    if (widget.watchPartyFollow) {
      router.go('/watch-together');
      return;
    }
    final mediaId = widget.episode.anilistMediaId;
    router.go(mediaId > 0 ? '/anime/$mediaId' : '/');
  }

  void _updateStreamSort(_StreamSortMode value) {
    _updatePicker(() => _sortMode = value);
    unawaited(
      ref
          .read(settingsPreferencesProvider.notifier)
          .setDebridStreamSort(_debridRanking),
    );
  }

  String get _sourceSearchStatus {
    final progress = <String>[];
    if (_debridSourcesTotal > 0) {
      progress.add(
        '${_useDirectTorrent ? 'Torrent' : 'Debrid'} '
        '$_debridSourcesCompleted/$_debridSourcesTotal',
      );
    }
    if (_webProvidersTotal > 0) {
      progress.add(
        context.tr(
          _webForegroundSearchFinished && !_webSearchFinished
              ? 'Web {done}/{total} background'
              : 'Web {done}/{total}',
          {'done': _webProvidersCompleted, 'total': _webProvidersTotal},
        ),
      );
    }
    if (_librarySearchEnabled) {
      progress.add(
        context.tr(
          _librarySearchFinished ? 'Local sources ready' : 'Local sources',
        ),
      );
    }
    final pending = [..._pendingDebridSources, ..._pendingWebProviders];
    final pendingLabel = pending.take(3).join(', ');
    final remaining = pending.length - 3;
    final detail = pendingLabel.isEmpty
        ? ''
        : _webForegroundSearchFinished && !_webSearchFinished
        ? ' • ${context.tr('Still checking {providers}', {'providers': '$pendingLabel${remaining > 0 ? ' +$remaining' : ''}'})}'
        : ' • ${context.tr('Waiting for {providers}', {'providers': '$pendingLabel${remaining > 0 ? ' +$remaining' : ''}'})}';
    return '${progress.isEmpty ? context.tr('Starting providers') : progress.join(' • ')}$detail';
  }

  @override
  void dispose() {
    _releaseSearchGeneration++;
    _accountHistoryGeneration++;
    _accountHistoryCancelToken?.cancel('Episode picker closed');
    _preferredWebWaitTimer?.cancel();
    _autoPickDeadlineTimer?.cancel();
    _cancelWebPickerRebuild();
    _magnetController.dispose();
    _streamSearchController.dispose();
    _streamSearchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle = widget.episode.playbackDisplayTitle(
      ref.watch(titleLanguagePreferenceProvider),
    );
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _BackButton(onPressed: _returnFromResolver),
                const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            Expanded(child: Center(child: _body(context))),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loadingAccount) {
      return const TetoBrowseLoading();
    }
    if (_stableResolveShellVisible) {
      return SizedBox(
        key: const ValueKey('resolve-opening-shell'),
        width: 620,
        child: TetoBrowseStatus(
          icon: Icons.cloud_download_rounded,
          title: _status,
          message: 'Cached releases normally complete in a few seconds.',
          actions: LinearProgressIndicator(
            value: _progress <= 0 ? null : _progress,
            minHeight: 6,
            backgroundColor: context.appPalette.primaryText.withValues(
              alpha: .12,
            ),
            color: context.appPalette.accentBright,
          ),
        ),
      );
    }
    if (_loadingReleases &&
        !(_webSearchEnabled && _webForegroundSearchFinished) &&
        !_autoPickManualFallback &&
        ((_downloadedAsset == null &&
                _releases.isEmpty &&
                _webStreams.isEmpty &&
                _librarySources.isEmpty) ||
            (_automaticSelectionActive && !_autoPlayStarted))) {
      return SizedBox(
        key: const ValueKey('resolve-search-shell'),
        width: 620,
        child: TetoBrowseLoading(title: _status, message: _sourceSearchStatus),
      );
    }
    // This must remain reactive while the picker is open. The master
    // Downloads switch can change from Settings without recreating this
    // route; watching it here removes/restores long-press download actions
    // immediately even when there is no completed local asset to refresh.
    final sourcePreferences = ref.watch(settingsPreferencesProvider);
    final webBackgroundSearchPending =
        _webSearchEnabled &&
        _webForegroundSearchFinished &&
        !_webSearchFinished;
    // Only diagnose missing setup after discovery completes. A failed,
    // blocked, or still-loading provider is not an unconfigured source.
    final needsSourceSetup =
        !_showManual &&
        !_loadingReleases &&
        _downloadedAsset == null &&
        !_librarySearchEnabled &&
        _releases.isEmpty &&
        _webStreams.isEmpty &&
        _librarySources.isEmpty &&
        ref.watch(configuredReleaseSourceProvider) == null &&
        _webSearchEnabled &&
        _webSearchFinished &&
        _webProvidersTotal == 0 &&
        _webFailures.isEmpty;
    if (needsSourceSetup) {
      return _Message(
        icon: Icons.add_link_rounded,
        showSetupOptions: true,
        title: StreamSourceSetupNotice.title,
        body: widget.watchPartyFollow
            ? '${context.tr(StreamSourceSetupNotice.message)} '
                  '${context.tr('Each Watch Party device needs its own sources.')}'
            : StreamSourceSetupNotice.message,
        action: _withSetupCheck(
          _ActionButton(
            label: context.tr('Manage sources'),
            icon: Icons.add_link_rounded,
            onPressed: () => _openSourceSettings('/settings/marketplace'),
          ),
        ),
      );
    }
    final everyDiscoveredWebStreamFailed =
        _webStreams.isNotEmpty &&
        _webStreams.every(
          (stream) => _failedAutoplayWebStreams.contains(_webStreamKey(stream)),
        );
    final autoplayFallbacksExhausted =
        _autoplayBudgetExhausted ||
        (_autoplayDebridExhausted &&
            (!_webSearchEnabled ||
                (_webSearchFinished &&
                    (_webStreams.isEmpty || everyDiscoveredWebStreamFailed))));
    final autoplayHasNoResult =
        widget.episode.autoPlay &&
        !_autoplayManualFallback &&
        !_loadingReleases &&
        !_resolving &&
        ((_downloadedAsset == null &&
                _releases.isEmpty &&
                _webStreams.isEmpty &&
                _librarySources.isEmpty) ||
            autoplayFallbacksExhausted ||
            (_webSearchFinished &&
                everyDiscoveredWebStreamFailed &&
                _releases.isEmpty));
    if (autoplayHasNoResult) {
      return _Message(
        icon: Icons.error_outline_rounded,
        title: context.tr("No playable stream found"),
        body: widget.watchPartyFollow
            ? 'The host changed episodes, but TetoTV could not choose a '
                  'playable source automatically. Choose a source manually '
                  'or retry; you remain in the Watch Party.'
            : _error ??
                  'Automatic playback checked every available source. Try the '
                      'search again or go back to the episode page.',
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            TetoBackButton(onPressed: _returnFromResolver),
            if (widget.watchPartyFollow) ...[
              _ActionButton(
                label: context.tr("Choose source"),
                icon: Icons.list_rounded,
                onPressed: () => setState(() {
                  _autoplayManualFallback = true;
                  _autoPlayStarted = false;
                }),
              ),
            ],
            _ActionButton(
              label: context.tr("Retry"),
              icon: Icons.refresh_rounded,
              onPressed: () {
                setState(() => _autoplayManualFallback = false);
                _loadConfiguredReleases(refreshWeb: true);
              },
            ),
            _ActionButton(
              label: context.tr('Manage sources'),
              icon: Icons.settings_rounded,
              onPressed: () => _openSourceSettings('/settings/marketplace'),
            ),
            _ActionButton(
              label: 'Check my setup',
              icon: Icons.fact_check_outlined,
              onPressed: _checkPlaybackSetup,
            ),
          ],
        ),
      );
    }
    if (widget.episode.autoPlay && _autoPlayStarted) {
      return SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: context.appPalette.secondaryAccent,
            ),
            const SizedBox(height: 22),
            Text(
              context.tr("Opening the selected stream…"),
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    if (!_showManual &&
        (_downloadedAsset != null ||
            _canPlayTorrentReleases ||
            webBackgroundSearchPending ||
            _webStreams.isNotEmpty ||
            _librarySources.isNotEmpty)) {
      final language = _pickerLanguageFilter;
      final torrents = _visibleTorrentResults(language);
      final web = _visibleWebRows(language);
      final storageFailure = _useDirectTorrent ? _torrentStorageFailure : null;
      final smallerLimit = storageFailure == null
          ? null
          : smallerTorrentSizeLimit(
              _torrentCapability,
              storageFailure,
              _lastAttemptedRelease,
            );
      final bufferTooSmall =
          storageFailure?.boundedBuffer == true ||
          (storageFailure != null &&
              (_torrentCapability.minimumBufferBytes ?? 0) > 0);
      final nextTorrent =
          _manualRecoverySource == _ManualRecoverySource.torrent &&
              !_showAccountHistory &&
              !bufferTooSmall
          ? _nextManualTorrent(
              torrents.rows.items,
              storageFailure: storageFailure,
              smallerLimit: smallerLimit,
            )
          : null;
      final nextWeb =
          _manualRecoverySource == _ManualRecoverySource.web &&
              !_showAccountHistory
          ? web.items
                .where(
                  (item) => !_failedManualWeb.contains(_webStreamKey(item)),
                )
                .firstOrNull
          : null;
      final filteredLibrary = _librarySources
          .where(
            (source) =>
                libraryStreamMatchesLocalSearch(source, _streamSearchQuery),
          )
          .toList(growable: false);
      final filteredDownload = switch (_downloadedAsset) {
        final download?
            when sourcePreferences.offlineDownloadsEnabled &&
                downloadedStreamMatchesLocalSearch(
                  download,
                  _streamSearchQuery,
                ) =>
          download,
        _ => null,
      };
      final emptyHint =
          !_showAccountHistory &&
              !_loadingReleases &&
              !_retryingWebProviders &&
              torrents.rows.items.isEmpty &&
              torrents.matchedHistory.isEmpty &&
              web.items.isEmpty &&
              filteredLibrary.isEmpty &&
              filteredDownload == null
          ? _describeEmptyPicker(context, language)
          : null;
      return _StreamPicker(
        releaseRows: torrents.rows,
        matchedAccountHistory: torrents.matchedHistory,
        totalCount: _releases.length,
        webRows: web,
        webTotalCount: _webStreams.length,
        librarySources: filteredLibrary,
        libraryTotalCount: _librarySources.length,
        downloadedSource: filteredDownload,
        emptyHint: emptyHint,
        hasDownloadedSource:
            sourcePreferences.offlineDownloadsEnabled &&
            _downloadedAsset != null,
        libraryFailures: _libraryFailures,
        libraryEnabled: _librarySearchEnabled,
        failedWebProviders: _webFailures
            .where(
              (failure) =>
                  failure.status == WebProviderFailureStatus.failed ||
                  failure.status == WebProviderFailureStatus.unavailable,
            )
            .length,
        webFailures: _webFailures,
        retryableWebProviders: _retryableWebProviderIds.length,
        retryingWebProviders: _retryingWebProviders,
        failedDebridSources: _releaseFailures.length,
        isSearching: _loadingReleases || _retryingWebProviders,
        searchStatus: _retryingWebProviders
            ? context.tr('Retrying failed Web providers')
            : _sourceSearchStatus,
        debridEnabled: _canPlayTorrentReleases,
        directTorrentMode: _useDirectTorrent,
        webEnabled: sourcePreferences.webStreamsEnabled,
        connectedServices: _connectedServices,
        selectedService: _debridService,
        onServiceChanged: (value) {
          if (value == _debridService) return;
          setState(() {
            _debridService = value;
            _failedManualTorrents.clear();
            _manualRecoverySource = null;
            _lastAttemptedRelease = null;
            _torrentStorageFailure = null;
            _smallerTorrentLimit = null;
            _error = null;
          });
          unawaited(_loadAccountHistory(full: _showAccountHistory));
        },
        showAccountHistory: _showAccountHistory,
        onAccountHistoryChanged: (value) {
          setState(() => _showAccountHistory = value);
          if (value && !_accountHistoryFullLoaded) {
            unawaited(_loadAccountHistory(full: true));
          }
        },
        accountHistory: torrents.visibleHistory,
        accountHistoryLoading: _accountHistoryLoading,
        accountHistoryError: _accountHistoryError,
        onAccountHistoryRefresh: () =>
            unawaited(_loadAccountHistory(full: _showAccountHistory)),
        onAccountHistorySelected: (item) =>
            unawaited(_resolveAccountHistoryItem(item)),
        onAccountHistoryLongPressed: (item) =>
            unawaited(_openCachedMatchMenu(item)),
        accountHashes: torrents.accountHashes,
        filter: language,
        onFilterChanged: (value) => _updatePicker(() {
          _languageFilter = value;
          _languageFilterSelectedInPicker = true;
        }),
        qualityFilter: _qualityFilter,
        onQualityChanged: (value) =>
            _updatePicker(() => _qualityFilter = value),
        codecFilter: _codecFilter,
        onCodecChanged: (value) => _updatePicker(() => _codecFilter = value),
        hdrFilter: _hdrFilter,
        onHdrChanged: (value) => _updatePicker(() => _hdrFilter = value),
        sortMode: _sortMode,
        onSortChanged: _updateStreamSort,
        sourcePriority: sourcePreferences.streamSourcePriority,
        showAdvancedFilters: _showAdvancedFilters,
        onAdvancedFiltersChanged: (value) =>
            setState(() => _showAdvancedFilters = value),
        allowBatchStreams: _allowBatchStreams,
        onBatchChanged: (value) =>
            _updatePicker(() => _allowBatchStreams = value),
        onSelected: _selectTorrentManually,
        onReleaseDownload: sourcePreferences.offlineDownloadsEnabled
            ? _downloadRelease
            : null,
        onWebSelected: _openWebStream,
        onWebDownload: sourcePreferences.offlineDownloadsEnabled
            ? _downloadWebStream
            : null,
        onLibrarySelected: _openLibrarySource,
        onDownloadedSelected: _openDownloadedSource,
        autoPickNotice: _autoPickNotice,
        error: _error,
        torrentCapability: _useDirectTorrent ? _torrentCapability : null,
        torrentStorageFailure: storageFailure,
        smallerTorrentLimit: _useDirectTorrent ? _smallerTorrentLimit : null,
        onShowSmaller:
            smallerLimit != null &&
                smallerLimit != _smallerTorrentLimit &&
                torrents.rows.items.any(
                  (item) => isWithinTorrentSizeLimit(item, smallerLimit),
                )
            ? () => setState(() => _smallerTorrentLimit = smallerLimit)
            : null,
        onClearSizeLimit: () => setState(() => _smallerTorrentLimit = null),
        onCheckSetup: _checkPlaybackSetup,
        onTryNext: nextTorrent != null
            ? () => _resolveCandidate(nextTorrent, userInitiated: true)
            : nextWeb != null
            ? () => _openWebStream(nextWeb)
            : null,
        onRetry:
            _lastAttemptedRelease == null ||
                storageFailure != null ||
                _manualRecoverySource == _ManualRecoverySource.web
            ? null
            : () => _resolveCandidate(
                _lastAttemptedRelease!,
                userInitiated: true,
              ),
        onRefresh: _retryingWebProviders
            ? null
            : () => _loadConfiguredReleases(refreshWeb: true),
        onRetryFailedWebProviders:
            !_retryingWebProviders &&
                _webSearchFinished &&
                _retryableWebProviderIds.isNotEmpty
            ? _retryFailedWebProviders
            : null,
        searchController: _streamSearchController,
        searchFocusNode: _streamSearchFocusNode,
        searchQuery: _streamSearchQuery,
        onSearchChanged: (value) => setState(() {
          _streamSearchQuery = value.trim();
        }),
        onSearchCleared: () => setState(() {
          _streamSearchController.clear();
          _streamSearchQuery = '';
        }),
      );
    }
    if (_downloadedAsset == null &&
        !_canPlayTorrentReleases &&
        !webBackgroundSearchPending &&
        _webStreams.isEmpty &&
        _librarySources.isEmpty) {
      final localOnly =
          _librarySearchEnabled &&
          !sourcePreferences.debridStreamsEnabled &&
          !sourcePreferences.directTorrentStreamingEnabled &&
          !sourcePreferences.webStreamsEnabled;
      final localUnavailable = localOnly && _libraryFailures.isNotEmpty;
      final directTorrentUnavailable =
          sourcePreferences.directTorrentStreamingEnabled &&
          !_directTorrentSupported;
      final webSearchHadProviders =
          _webProvidersTotal > 0 || _webFailures.isNotEmpty;
      final torrentNeedsPlayback =
          ref.watch(configuredReleaseSourceProvider) != null;
      return _Message(
        icon: localOnly ? Icons.video_library_outlined : Icons.stream_rounded,
        showSetupOptions: !localOnly,
        title: localUnavailable
            ? context.tr("A local media server is unavailable")
            : localOnly
            ? context.tr("This episode is not in your local sources")
            : webSearchHadProviders
            ? context.tr('No playable stream found')
            : context.tr("No stream source is ready"),
        body: localUnavailable
            ? context.tr(
                'TetoTV could not search {servers}. Check the connection in Media sources and try again.',
                {'servers': _libraryFailures.join(', ')},
              )
            : localOnly
            ? 'TetoTV checked the connected Jellyfin/Plex libraries using '
                  'the catalog title aliases and exact episode number. Check '
                  'Media sources in Settings if the library name needs attention.'
            : webSearchHadProviders
            ? context.tr(
                'Your configured web sources did not return a playable stream for this episode. Check them in Manage sources or try again.',
              )
            : directTorrentUnavailable
            ? 'Direct torrent playback is unavailable on this device or CPU. '
                  'Connect a supported debrid service instead.'
            : torrentNeedsPlayback
            ? context.tr(
                'Your torrent manifest is configured. Connect a debrid account or enable Direct torrent in Streaming sources to play its releases.',
              )
            : widget.watchPartyFollow
            ? context.tr(
                'Watch Party searches for streams on each device. Check this device’s torrent add-ons and debrid account, then retry.',
              )
            : sourcePreferences.webStreamsEnabled
            ? context.tr(StreamSourceSetupNotice.message)
            : 'Connect a supported debrid service, or explicitly enable Direct '
                  'torrent in Streaming sources. Direct peer playback is off by '
                  'default and shows a privacy warning before it is enabled.',
        action: _withSetupCheck(
          _ActionButton(
            label: localOnly
                ? context.tr("Manage media sources")
                : webSearchHadProviders
                ? context.tr('Manage sources')
                : directTorrentUnavailable
                ? context.tr("Open accounts")
                : torrentNeedsPlayback
                ? context.tr('Open accounts')
                : sourcePreferences.webStreamsEnabled
                ? context.tr('Manage sources')
                : context.tr("Open accounts"),
            icon: localOnly
                ? Icons.video_library_rounded
                : Icons.settings_rounded,
            onPressed: () => _openSourceSettings(
              localOnly
                  ? '/settings/local-media'
                  : webSearchHadProviders
                  ? '/settings/marketplace'
                  : directTorrentUnavailable
                  ? '/settings/accounts'
                  : torrentNeedsPlayback
                  ? '/settings/accounts'
                  : sourcePreferences.webStreamsEnabled
                  ? '/settings/marketplace'
                  : '/settings/accounts',
            ),
          ),
        ),
      );
    }
    return _manualPanel(context);
  }

  Widget _manualPanel(BuildContext context) {
    final palette = context.appPalette;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        top: 12,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Container(
        width: 780,
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: palette.primaryText.withValues(alpha: .08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _releases.isNotEmpty
                  ? context.tr("Paste a magnet")
                  : context.tr("Add a release"),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              _releases.isNotEmpty
                  ? context.tr(
                      "Use a magnet for content you are authorized to access.",
                    )
                  : ref.read(configuredReleaseSourceProvider) != null
                  ? context.tr(
                      "Automatic matching did not return a playable stream. You can provide a magnet manually.",
                    )
                  : context.tr(
                      "No torrent source is configured. Add a source manifest in Marketplace, or paste a magnet for content you are authorized to access.",
                    ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 10),
              Text(
                error,
                style: TextStyle(
                  color: TetoStatusTone.error.foreground(palette),
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (_releases.isNotEmpty) ...[
              _ActionButton(
                label: context.tr("Back to streams"),
                icon: Icons.view_list_rounded,
                onPressed: () => setState(() => _showManual = false),
              ),
              const SizedBox(height: 14),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final input = TvTextInput(
                  controller: _magnetController,
                  autofocus: true,
                  labelText: context.tr("Magnet URI"),
                  hintText: context.tr("Select to type or paste a magnet link"),
                  keyboardTitle: context.tr("Enter magnet URI"),
                  onSubmitted: (_) => _resolveManual(),
                );
                final action = _ActionButton(
                  label: _useDirectTorrent
                      ? context.tr("Play direct torrent")
                      : context.tr("Send to {value1}", {
                          'value1': _debridService.displayName,
                        }),
                  icon: Icons.play_arrow_rounded,
                  onPressed: _resolveManual,
                );
                if (constraints.maxWidth < 600) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      input,
                      const SizedBox(height: 10),
                      Align(alignment: Alignment.centerRight, child: action),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: input),
                    const SizedBox(width: 14),
                    action,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedReleaseSource implements ReleaseSource {
  const _SelectedReleaseSource(this.release);

  final ReleaseCandidate release;

  @override
  String get id => release.sourceId;

  @override
  Future<List<ReleaseCandidate>> search(EpisodeReference episode) async => [
    release,
  ];
}

enum _StreamLanguageFilter { all, sub, dub }

enum _StreamQualityFilter { any, p2160, p1080, p720 }

enum _StreamCodecFilter { any, h264, hevc, av1 }

enum _StreamHdrFilter { any, sdr, hdr }

enum _StreamSortMode { compatibility, seeders, largest, size }

_StreamSortMode _pickerSortMode(DebridStreamSort preference) =>
    switch (preference) {
      DebridStreamSort.bestQuality => _StreamSortMode.compatibility,
      DebridStreamSort.mostSeeded => _StreamSortMode.seeders,
      DebridStreamSort.largestSize => _StreamSortMode.largest,
      DebridStreamSort.smallestSize => _StreamSortMode.size,
    };

class _PickerRowDelegate extends SliverChildBuilderDelegate {
  _PickerRowDelegate(
    super.builder, {
    required this.inputs,
    required super.childCount,
    required super.findChildIndexCallback,
  });

  final Object inputs;

  @override
  bool shouldRebuild(covariant _PickerRowDelegate oldDelegate) =>
      oldDelegate.inputs != inputs;
}

class _StreamPicker extends StatelessWidget {
  const _StreamPicker({
    required this.releaseRows,
    required this.matchedAccountHistory,
    required this.totalCount,
    required this.webRows,
    required this.webTotalCount,
    required this.librarySources,
    required this.libraryTotalCount,
    required this.downloadedSource,
    required this.emptyHint,
    required this.hasDownloadedSource,
    required this.libraryFailures,
    required this.libraryEnabled,
    required this.failedWebProviders,
    required this.webFailures,
    required this.retryableWebProviders,
    required this.retryingWebProviders,
    required this.failedDebridSources,
    required this.isSearching,
    required this.searchStatus,
    required this.debridEnabled,
    required this.directTorrentMode,
    required this.webEnabled,
    required this.connectedServices,
    required this.selectedService,
    required this.onServiceChanged,
    required this.showAccountHistory,
    required this.onAccountHistoryChanged,
    required this.accountHistory,
    required this.accountHistoryLoading,
    required this.accountHistoryError,
    required this.onAccountHistoryRefresh,
    required this.onAccountHistorySelected,
    required this.onAccountHistoryLongPressed,
    required this.accountHashes,
    required this.filter,
    required this.onFilterChanged,
    required this.qualityFilter,
    required this.onQualityChanged,
    required this.codecFilter,
    required this.onCodecChanged,
    required this.hdrFilter,
    required this.onHdrChanged,
    required this.sortMode,
    required this.onSortChanged,
    required this.sourcePriority,
    required this.showAdvancedFilters,
    required this.onAdvancedFiltersChanged,
    required this.allowBatchStreams,
    required this.onBatchChanged,
    required this.onSelected,
    required this.onReleaseDownload,
    required this.onWebSelected,
    required this.onWebDownload,
    required this.onLibrarySelected,
    required this.onDownloadedSelected,
    required this.autoPickNotice,
    required this.error,
    required this.torrentCapability,
    required this.torrentStorageFailure,
    required this.smallerTorrentLimit,
    required this.onShowSmaller,
    required this.onClearSizeLimit,
    required this.onCheckSetup,
    required this.onTryNext,
    required this.onRetry,
    required this.onRefresh,
    required this.onRetryFailedWebProviders,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSearchCleared,
  });

  final _PickerRows<ReleaseCandidate> releaseRows;
  List<ReleaseCandidate> get releases => releaseRows.items;
  final List<DebridAccountHistoryItem> matchedAccountHistory;
  final int totalCount;
  final _PickerRows<WebStreamResult> webRows;
  List<WebStreamResult> get webStreams => webRows.items;
  final int webTotalCount;
  final List<LibraryEpisodeSource> librarySources;
  final int libraryTotalCount;
  final DownloadedEpisodeAsset? downloadedSource;
  final _EmptyPickerHint? emptyHint;
  final bool hasDownloadedSource;
  final List<String> libraryFailures;
  final bool libraryEnabled;
  final int failedWebProviders;
  final List<WebProviderFailure> webFailures;
  final int retryableWebProviders;
  final bool retryingWebProviders;
  final int failedDebridSources;
  final bool isSearching;
  final String searchStatus;
  final bool debridEnabled;
  final bool directTorrentMode;
  final bool webEnabled;
  final Set<DebridService> connectedServices;
  final DebridService selectedService;
  final ValueChanged<DebridService> onServiceChanged;
  final bool showAccountHistory;
  final ValueChanged<bool> onAccountHistoryChanged;
  final List<DebridAccountHistoryItem> accountHistory;
  final bool accountHistoryLoading;
  final String? accountHistoryError;
  final VoidCallback onAccountHistoryRefresh;
  final ValueChanged<DebridAccountHistoryItem> onAccountHistorySelected;
  final ValueChanged<DebridAccountHistoryItem> onAccountHistoryLongPressed;
  final Set<String> accountHashes;
  final _StreamLanguageFilter filter;
  final ValueChanged<_StreamLanguageFilter> onFilterChanged;
  final _StreamQualityFilter qualityFilter;
  final ValueChanged<_StreamQualityFilter> onQualityChanged;
  final _StreamCodecFilter codecFilter;
  final ValueChanged<_StreamCodecFilter> onCodecChanged;
  final _StreamHdrFilter hdrFilter;
  final ValueChanged<_StreamHdrFilter> onHdrChanged;
  final _StreamSortMode sortMode;
  final ValueChanged<_StreamSortMode> onSortChanged;
  final StreamSourcePriority sourcePriority;
  final bool showAdvancedFilters;
  final ValueChanged<bool> onAdvancedFiltersChanged;
  final bool allowBatchStreams;
  final ValueChanged<bool> onBatchChanged;
  final ValueChanged<ReleaseCandidate> onSelected;
  final ValueChanged<ReleaseCandidate>? onReleaseDownload;
  final ValueChanged<WebStreamResult> onWebSelected;
  final ValueChanged<WebStreamResult>? onWebDownload;
  final ValueChanged<LibraryEpisodeSource> onLibrarySelected;
  final ValueChanged<DownloadedEpisodeAsset> onDownloadedSelected;
  final String? autoPickNotice;
  final String? error;
  final DirectTorrentCapability? torrentCapability;
  final DirectTorrentStorageException? torrentStorageFailure;
  final int? smallerTorrentLimit;
  final VoidCallback? onShowSmaller;
  final VoidCallback onClearSizeLimit;
  final VoidCallback onCheckSetup;
  final VoidCallback? onTryNext;
  final VoidCallback? onRetry;
  final VoidCallback? onRefresh;
  final VoidCallback? onRetryFailedWebProviders;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchCleared;

  List<Widget> get _debridSlivers => releases.isEmpty
      ? const []
      : [
          SliverToBoxAdapter(
            key: const ValueKey('torrent-section-header'),
            child: _StreamSectionHeader(
              icon: directTorrentMode
                  ? Icons.download_for_offline_outlined
                  : Icons.cloud_done_rounded,
              title: directTorrentMode
                  ? 'DIRECT TORRENT STREAMS'
                  : 'DEBRID STREAMS',
            ),
          ),
          SliverPadding(
            key: const ValueKey('torrent-section-rows'),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            sliver: SliverList(
              delegate: _PickerRowDelegate(
                (context, index) {
                  final release = releases[index];
                  return Padding(
                    key: releaseRows.keys[index],
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ReleaseCard(
                      release: release,
                      recommended: index == 0,
                      inAccount: accountHashes.contains(
                        release.infoHash.toLowerCase(),
                      ),
                      cached: accountHashes.contains(
                        release.infoHash.toLowerCase(),
                      ),
                      storage: torrentCapability,
                      onPressed: () => onSelected(release),
                      onLongPress: onReleaseDownload == null
                          ? null
                          : () => onReleaseDownload!(release),
                    ),
                  );
                },
                inputs: (
                  releaseRows,
                  accountHashes,
                  torrentCapability,
                  onSelected,
                  onReleaseDownload,
                ),
                childCount: releases.length,
                findChildIndexCallback: releaseRows.indexOf,
              ),
            ),
          ),
        ];

  List<Widget> get _matchedAccountSlivers => matchedAccountHistory.isEmpty
      ? const []
      : [
          const SliverToBoxAdapter(
            key: ValueKey('matched-account-section-header'),
            child: _StreamSectionHeader(
              icon: Icons.cloud_done_rounded,
              title: 'CACHED FOR THIS EPISODE',
            ),
          ),
          SliverPadding(
            key: const ValueKey('matched-account-section-rows'),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            sliver: SliverList.builder(
              itemCount: matchedAccountHistory.length,
              itemBuilder: (context, index) {
                final item = matchedAccountHistory[index];
                return Padding(
                  key: ValueKey(
                    'matched-account:${item.service.slug}:${item.id}',
                  ),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ReleaseCard(
                    release: item.release,
                    recommended: false,
                    inAccount: true,
                    cached: true,
                    onPressed: () => onAccountHistorySelected(item),
                    onLongPress: () => onAccountHistoryLongPressed(item),
                  ),
                );
              },
            ),
          ),
        ];

  List<Widget> get _webSlivers => webStreams.isEmpty
      ? const []
      : [
          const SliverToBoxAdapter(
            key: ValueKey('web-section-header'),
            child: _StreamSectionHeader(
              icon: Icons.language_rounded,
              title: 'WEB STREAMS',
            ),
          ),
          SliverPadding(
            key: const ValueKey('web-section-rows'),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            sliver: SliverList(
              delegate: _PickerRowDelegate(
                (context, index) {
                  final stream = webStreams[index];
                  return Padding(
                    key: webRows.keys[index],
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _WebStreamCard(
                      stream: stream,
                      onPressed: () => onWebSelected(stream),
                      onLongPress: onWebDownload == null
                          ? null
                          : () => onWebDownload!(stream),
                    ),
                  );
                },
                inputs: (webRows, onWebSelected, onWebDownload),
                childCount: webStreams.length,
                findChildIndexCallback: webRows.indexOf,
              ),
            ),
          ),
        ];

  List<Widget> get _librarySlivers => librarySources.isEmpty
      ? const []
      : [
          const SliverToBoxAdapter(
            key: ValueKey('library-section-header'),
            child: _StreamSectionHeader(
              icon: Icons.video_library_rounded,
              title: 'LOCAL SOURCES',
            ),
          ),
          SliverPadding(
            key: const ValueKey('library-section-rows'),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            sliver: SliverList.builder(
              itemCount: librarySources.length,
              findChildIndexCallback: (key) {
                if (key is! ValueKey<String>) return null;
                final index = librarySources.indexWhere(
                  (source) => 'library:${source.stableKey}' == key.value,
                );
                return index < 0 ? null : index;
              },
              itemBuilder: (context, index) {
                final source = librarySources[index];
                return Padding(
                  key: ValueKey('library:${source.stableKey}'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _LibraryStreamCard(
                    source: source,
                    ambiguous: librarySources.length > 1,
                    onPressed: () => onLibrarySelected(source),
                  ),
                );
              },
            ),
          ),
        ];

  List<Widget> get _downloadedSlivers => downloadedSource == null
      ? const []
      : [
          const SliverToBoxAdapter(
            key: ValueKey('downloaded-section-header'),
            child: _StreamSectionHeader(
              icon: Icons.download_done_rounded,
              title: 'AVAILABLE OFFLINE',
            ),
          ),
          SliverPadding(
            key: const ValueKey('downloaded-section-row'),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            sliver: SliverToBoxAdapter(
              child: _DownloadedStreamCard(
                source: downloadedSource!,
                onPressed: () => onDownloadedSelected(downloadedSource!),
              ),
            ),
          ),
        ];

  List<Widget> get _accountHistorySlivers => [
    const SliverToBoxAdapter(
      child: _StreamSectionHeader(
        icon: Icons.cloud_done_rounded,
        title: 'YOUR DEBRID DOWNLOADS',
      ),
    ),
    if ((accountHistoryLoading && accountHistory.isEmpty) ||
        accountHistoryError != null ||
        accountHistory.isEmpty)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: accountHistoryLoading
              ? const TetoBrowseLoading(
                  title: 'Loading your account downloads…',
                )
              : TetoBrowseStatus(
                  icon: accountHistoryError != null
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_done_rounded,
                  title: 'YOUR DEBRID DOWNLOADS',
                  message:
                      accountHistoryError ??
                      'No downloads were found in this account or search.',
                  actions: _CompactAction(
                    icon: Icons.refresh_rounded,
                    label: 'Refresh downloads',
                    onPressed: onAccountHistoryRefresh,
                  ),
                ),
        ),
      )
    else
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
        sliver: SliverList.builder(
          itemCount: accountHistory.length,
          itemBuilder: (context, index) {
            final item = accountHistory[index];
            return Padding(
              key: ValueKey('account:${item.service.slug}:${item.id}'),
              padding: const EdgeInsets.only(bottom: 12),
              child: _ReleaseCard(
                release: item.release,
                recommended: false,
                inAccount: true,
                cached: item.ready,
                accountStatus: item.ready ? 'READY' : 'NOT READY',
                onPressed: () => onAccountHistorySelected(item),
                onLongPress: () => onAccountHistoryLongPressed(item),
              ),
            );
          },
        ),
      ),
    if (accountHistoryLoading && accountHistory.isNotEmpty)
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: LocalizedText('Loading the rest of your account downloads…'),
        ),
      ),
  ];

  List<Widget> get _orderedStreamSlivers => showAccountHistory
      ? _accountHistorySlivers
      : switch (sourcePriority) {
          StreamSourcePriority.debridFirst => [
            ..._downloadedSlivers,
            ..._librarySlivers,
            ..._matchedAccountSlivers,
            ..._debridSlivers,
            ..._webSlivers,
            ..._emptyResultSlivers,
          ],
          StreamSourcePriority.webFirst => [
            ..._downloadedSlivers,
            ..._librarySlivers,
            ..._matchedAccountSlivers,
            ..._webSlivers,
            ..._debridSlivers,
            ..._emptyResultSlivers,
          ],
        };

  List<Widget> get _emptyResultSlivers =>
      releases.isNotEmpty ||
          matchedAccountHistory.isNotEmpty ||
          webStreams.isNotEmpty ||
          librarySources.isNotEmpty ||
          downloadedSource != null
      ? const []
      : [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 18),
              child: TetoBrowseStatus(
                icon: searchQuery.isEmpty
                    ? Icons.filter_alt_off_rounded
                    : Icons.search_off_rounded,
                title: isSearching && searchQuery.isEmpty
                    ? 'Loading'
                    : 'No matches found',
                indicator: isSearching && searchQuery.isEmpty
                    ? const CircularProgressIndicator()
                    : null,
                message: isSearching && searchQuery.isEmpty
                    ? 'Still searching providers…'
                    : emptyHint?.message ??
                          (searchQuery.isEmpty
                              ? 'No streams match the selected filters.'
                              : 'No streams match this search.'),
                actions: isSearching && searchQuery.isEmpty
                    ? null
                    : Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (emptyHint case final hint?)
                            _CompactAction(
                              icon: Icons.filter_alt_off_rounded,
                              label: hint.label,
                              onPressed: hint.onPressed,
                            ),
                          if (searchQuery.isNotEmpty)
                            _CompactAction(
                              icon: Icons.clear_rounded,
                              label: 'Clear search',
                              onPressed: onSearchCleared,
                            ),
                          if (!isSearching && emptyHint == null)
                            _CompactAction(
                              icon: Icons.fact_check_outlined,
                              label: 'Check my setup',
                              onPressed: onCheckSetup,
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ];

  KeyEventResult _handleSearchNavigation(BuildContext context, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final scope = FocusScope.of(context);
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      // RIGHT always exits the text input toward the adjacent primary filter
      // row. Reading-order fallback also covers the compact stacked header,
      // where there is no geometrically-right control.
      if (!scope.focusInDirection(TraversalDirection.right)) {
        scope.nextFocus();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      // DOWN leaves the search field for the closest visible row below it:
      // stream results on TV layouts, or primary filters on compact layouts.
      // Never let EditableText consume the key as cursor navigation.
      if (!scope.focusInDirection(TraversalDirection.down)) {
        scope.nextFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final orderedWebFailures = webFailures.toList(growable: false)
      ..sort((left, right) {
        int severity(WebProviderFailureStatus status) => switch (status) {
          WebProviderFailureStatus.failed => 0,
          WebProviderFailureStatus.unavailable => 1,
          WebProviderFailureStatus.paused => 2,
          WebProviderFailureStatus.noMatch => 3,
          WebProviderFailureStatus.advisory => 4,
        };
        final rank = severity(left.status).compareTo(severity(right.status));
        if (rank != 0) return rank;
        final provider = left.providerName.toLowerCase().compareTo(
          right.providerName.toLowerCase(),
        );
        return provider != 0
            ? provider
            : (left.providerId ?? '').compareTo(right.providerId ?? '');
      });
    final sourceIssueCount =
        failedWebProviders + failedDebridSources + libraryFailures.length;
    final providerNoticeCount = webFailures
        .where(
          (failure) =>
              failure.status == WebProviderFailureStatus.noMatch ||
              failure.status == WebProviderFailureStatus.advisory ||
              failure.status == WebProviderFailureStatus.paused,
        )
        .length;
    final sourceIssueDetails = [
      for (final failure in orderedWebFailures)
        '${failure.providerName}: ${context.tr(failure.message)}',
      if (failedDebridSources > 0)
        '$failedDebridSources ${directTorrentMode ? 'torrent manifest' : 'Debrid source'}(s) did not return a result.',
      for (final server in libraryFailures) '$server was unavailable.',
    ].join('\n');
    final providerStatusItems = [
      for (final failure in orderedWebFailures.take(4))
        '${failure.providerName}: ${context.tr(switch (failure.reason) {
          'catalog_only' => 'catalog only',
          'local_streaming_proxy' => 'local server required',
          'timeout' => 'timed out',
          _ => switch (failure.status) {
            WebProviderFailureStatus.noMatch => 'no match',
            WebProviderFailureStatus.advisory => 'repository warning',
            WebProviderFailureStatus.unavailable => 'unavailable',
            WebProviderFailureStatus.paused => 'paused',
            WebProviderFailureStatus.failed => 'error',
          },
        })}',
      if (orderedWebFailures.length > 4)
        context.tr('+{count} more', {'count': orderedWebFailures.length - 4}),
    ];
    final activeAdvancedFilters = [
      qualityFilter != _StreamQualityFilter.any,
      codecFilter != _StreamCodecFilter.any,
      hdrFilter != _StreamHdrFilter.any,
      !allowBatchStreams,
      sortMode != _StreamSortMode.compatibility,
    ].where((active) => active).length;
    return SizedBox(
      width: 1260,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final summaryParts = <String>[
                debridEnabled
                    ? directTorrentMode
                          ? context.tr('{count} Direct torrent', {
                              'count': totalCount,
                            })
                          : '$totalCount Debrid'
                    : context.tr('Torrent releases off'),
                webEnabled ? '$webTotalCount Web' : context.tr('Web off'),
                if (libraryEnabled)
                  context.tr('{count} Local', {'count': libraryTotalCount}),
                if (hasDownloadedSource) context.tr('1 Offline'),
                if (sourceIssueCount > 0)
                  context.tr('{count} issue(s)', {'count': sourceIssueCount}),
                if (providerNoticeCount > 0)
                  context.tr('{count} notice(s)', {
                    'count': providerNoticeCount,
                  }),
              ];
              final summary = summaryParts.join(' • ');
              final heading = SizedBox(
                width: constraints.maxWidth >= 1080 ? 270 : 220,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr("Choose your stream"),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              );
              final search = Focus(
                key: const ValueKey('stream-picker-search-navigation'),
                canRequestFocus: false,
                onKeyEvent: (node, event) =>
                    _handleSearchNavigation(context, event),
                child: TvTextInput(
                  key: const ValueKey('stream-picker-search-input'),
                  controller: searchController,
                  focusNode: searchFocusNode,
                  labelText: context.tr("Search sources"),
                  hintText: context.tr("Release, group, quality, codec…"),
                  keyboardTitle: context.tr("Search this stream list"),
                  onChanged: onSearchChanged,
                  onSubmitted: onSearchChanged,
                ),
              );
              final controls = _StreamPickerPrimaryControls(
                filter: filter,
                onFilterChanged: onFilterChanged,
                showAccountHistory: showAccountHistory,
                accountHistoryEnabled:
                    debridEnabled &&
                    connectedServices.contains(selectedService),
                onAccountHistoryChanged: onAccountHistoryChanged,
                showAdvancedFilters: showAdvancedFilters,
                activeAdvancedFilters: activeAdvancedFilters,
                onAdvancedFiltersChanged: onAdvancedFiltersChanged,
                onRefresh: onRefresh,
              );
              if (constraints.maxWidth < 820) {
                return Column(
                  key: const ValueKey('stream-picker-header-stacked'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 10),
                    search,
                    const SizedBox(height: 8),
                    controls,
                  ],
                );
              }
              return Row(
                key: const ValueKey('stream-picker-header-row'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  heading,
                  const SizedBox(width: 12),
                  Expanded(child: search),
                  const SizedBox(width: 10),
                  controls,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          if (debridEnabled && connectedServices.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final service in DebridService.values.where(
                  connectedServices.contains,
                ))
                  _FilterButton(
                    label: service.shortName,
                    selected: selectedService == service,
                    onPressed: () => onServiceChanged(service),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (isSearching) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: palette.secondaryAccent.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: palette.secondaryAccent.withValues(alpha: .2),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.secondaryAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.tr(
                        "{value1} • Available results can be selected now.",
                        {'value1': searchStatus},
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.primaryText.withValues(alpha: .7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (showAdvancedFilters) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: palette.primaryText.withValues(alpha: .08),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const _FilterLabel('QUALITY'),
                  for (final value in _StreamQualityFilter.values)
                    _FilterButton(
                      label: switch (value) {
                        _StreamQualityFilter.any => context.tr("ANY"),
                        _StreamQualityFilter.p2160 => '4K',
                        _StreamQualityFilter.p1080 => '1080P',
                        _StreamQualityFilter.p720 => '720P',
                      },
                      selected: qualityFilter == value,
                      onPressed: () => onQualityChanged(value),
                    ),
                  const _FilterLabel('CODEC'),
                  for (final value in _StreamCodecFilter.values)
                    _FilterButton(
                      label: switch (value) {
                        _StreamCodecFilter.any => context.tr("ANY"),
                        _StreamCodecFilter.h264 => 'H.264',
                        _StreamCodecFilter.hevc => context.tr("HEVC"),
                        _StreamCodecFilter.av1 => context.tr("AV1"),
                      },
                      selected: codecFilter == value,
                      onPressed: () => onCodecChanged(value),
                    ),
                  const _FilterLabel('COLOR'),
                  for (final value in _StreamHdrFilter.values)
                    _FilterButton(
                      label: value.name.toUpperCase(),
                      selected: hdrFilter == value,
                      onPressed: () => onHdrChanged(value),
                    ),
                  _FilterButton(
                    label: allowBatchStreams
                        ? context.tr("BATCHES ON")
                        : context.tr("BATCHES OFF"),
                    selected: allowBatchStreams,
                    onPressed: () => onBatchChanged(!allowBatchStreams),
                  ),
                  const _FilterLabel('SORT'),
                  for (final value in _StreamSortMode.values)
                    _FilterButton(
                      label: switch (value) {
                        _StreamSortMode.compatibility => context.tr("BEST"),
                        _StreamSortMode.seeders => context.tr("SEEDERS"),
                        _StreamSortMode.largest => context.tr("LARGEST"),
                        _StreamSortMode.size => context.tr("SMALLEST"),
                      },
                      selected: sortMode == value,
                      onPressed: () => onSortChanged(value),
                    ),
                ],
              ),
            ),
          ],
          if (autoPickNotice case final notice?) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('stream-picker-auto-pick-notice'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.secondaryAccent.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.secondaryAccent.withValues(alpha: .22),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 17,
                    color: palette.secondaryAccent,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      notice,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.primaryText.withValues(alpha: .76),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (torrentCapability case final capability?
              when !showAccountHistory) ...[
            if (torrentStorageFailure?.availableBytes != null ||
                capability.availableBytes != null ||
                smallerTorrentLimit != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if ((torrentStorageFailure?.availableBytes ??
                            capability.availableBytes)
                        case final free?)
                      LocalizedText(
                        'Free for torrent playback: {size}',
                        arguments: {'size': torrentStorageSizeLabel(free)},
                      ),
                    if ((capability.minimumBufferBytes ?? 0) > 0 &&
                        capability.reservedBytes != null)
                      LocalizedText(
                        'Buffer needs at least {size} free',
                        arguments: {
                          'size': torrentStorageSizeLabel(
                            capability.minimumBufferBytes! +
                                capability.reservedBytes!,
                          ),
                        },
                      ),
                    if (smallerTorrentLimit case final limit?)
                      _CompactAction(
                        icon: Icons.filter_alt_off_outlined,
                        label: context.tr('Clear size limit ({size})', {
                          'size': torrentStorageSizeLabel(limit),
                        }),
                        onPressed: onClearSizeLimit,
                      ),
                  ],
                ),
              ),
          ],
          if (error case final message?) ...[
            const SizedBox(height: 14),
            TetoStatusBanner(
              tone: TetoStatusTone.error,
              message: context.tr('Could not start this stream: {value1}', {
                'value1': context.tr(message),
              }),
              details: switch (torrentStorageFailure?.requiredBytes) {
                final required? => context.tr(
                  'This playback needs {size} free',
                  {'size': torrentStorageSizeLabel(required)},
                ),
                null => null,
              },
              actions: [
                if (onTryNext case final next?)
                  _CompactAction(
                    icon: Icons.skip_next_rounded,
                    label: 'Try next matching source',
                    onPressed: next,
                  ),
                if (onShowSmaller case final show?)
                  _CompactAction(
                    icon: Icons.filter_alt_outlined,
                    label: 'Show smaller releases',
                    onPressed: show,
                  ),
                if (onRetry case final retry?)
                  TetoRetryButton(onPressed: retry, compact: true),
              ],
            ),
          ],
          if (providerStatusItems.isNotEmpty) ...[
            const SizedBox(height: 8),
            Semantics(
              label: sourceIssueDetails,
              child: Container(
                key: const ValueKey('stream-picker-provider-status'),
                width: double.infinity,
                height: onRetryFailedWebProviders == null ? 30 : 42,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: palette.surfaceRaised.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: sourceIssueCount > 0
                        ? TetoStatusTone.warning.border(palette)
                        : palette.primaryText.withValues(alpha: .09),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      sourceIssueCount > 0
                          ? TetoStatusTone.warning.icon
                          : TetoStatusTone.info.icon,
                      size: 15,
                      color: sourceIssueCount > 0
                          ? TetoStatusTone.warning.foreground(palette)
                          : palette.mutedText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr("PROVIDERS • {value1}", {
                          'value1': providerStatusItems.join(' • '),
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.primaryText.withValues(alpha: .7),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (onRetryFailedWebProviders case final retry?) ...[
                      const SizedBox(width: 10),
                      TvFocusable(
                        key: const ValueKey(
                          'stream-picker-retry-failed-providers',
                        ),
                        onPressed: retry,
                        borderRadius: BorderRadius.circular(8),
                        focusScale: 1.025,
                        child: Container(
                          height: 28,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          color: palette.surface,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.replay_rounded, size: 15),
                              const SizedBox(width: 5),
                              Text(
                                context.tr("Retry failed ({value1})", {
                                  'value1': retryableWebProviders,
                                }),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (retryingWebProviders) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.secondaryAccent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (sourceIssueDetails.isNotEmpty && providerStatusItems.isEmpty)
            Semantics(
              label: sourceIssueDetails,
              child: const SizedBox.shrink(),
            ),
          const SizedBox(height: 18),
          Expanded(child: CustomScrollView(slivers: _orderedStreamSlivers)),
        ],
      ),
    );
  }
}

class _StreamPickerPrimaryControls extends StatefulWidget {
  const _StreamPickerPrimaryControls({
    required this.filter,
    required this.onFilterChanged,
    required this.showAccountHistory,
    required this.accountHistoryEnabled,
    required this.onAccountHistoryChanged,
    required this.showAdvancedFilters,
    required this.activeAdvancedFilters,
    required this.onAdvancedFiltersChanged,
    required this.onRefresh,
  });

  final _StreamLanguageFilter filter;
  final ValueChanged<_StreamLanguageFilter> onFilterChanged;
  final bool showAccountHistory;
  final bool accountHistoryEnabled;
  final ValueChanged<bool> onAccountHistoryChanged;
  final bool showAdvancedFilters;
  final int activeAdvancedFilters;
  final ValueChanged<bool> onAdvancedFiltersChanged;
  final VoidCallback? onRefresh;

  @override
  State<_StreamPickerPrimaryControls> createState() =>
      _StreamPickerPrimaryControlsState();
}

class _StreamPickerPrimaryControlsState
    extends State<_StreamPickerPrimaryControls> {
  late final List<FocusNode> _focusNodes = [
    FocusNode(debugLabel: 'stream-picker.all'),
    FocusNode(debugLabel: 'stream-picker.cached'),
    FocusNode(debugLabel: 'stream-picker.sub'),
    FocusNode(debugLabel: 'stream-picker.dub'),
    FocusNode(debugLabel: 'stream-picker.filters'),
    FocusNode(debugLabel: 'stream-picker.refresh'),
  ];

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handleHorizontalNavigation(int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    final target = index + delta;
    if (delta == 0 || target < 0 || target >= _focusNodes.length) {
      return KeyEventResult.ignored;
    }
    _focusNodes[target].requestFocus();
    return KeyEventResult.handled;
  }

  Widget _orderedControl(int index, Widget child) {
    return FocusTraversalOrder(
      order: NumericFocusOrder(index.toDouble()),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controls = <Widget>[
      for (final value in _StreamLanguageFilter.values) ...[
        _FilterButton(
          key: ValueKey('stream-picker-${value.name}'),
          label: switch (value) {
            _StreamLanguageFilter.all => context.tr("ALL"),
            _StreamLanguageFilter.sub => context.tr("SUB"),
            _StreamLanguageFilter.dub => context.tr("DUB"),
          },
          selected: !widget.showAccountHistory && widget.filter == value,
          onPressed: () {
            widget.onAccountHistoryChanged(false);
            widget.onFilterChanged(value);
          },
          focusNode:
              _focusNodes[value == _StreamLanguageFilter.all
                  ? 0
                  : value.index + 1],
          onKeyEvent: (node, event) => _handleHorizontalNavigation(
            value == _StreamLanguageFilter.all ? 0 : value.index + 1,
            event,
          ),
        ),
        if (value == _StreamLanguageFilter.all)
          _FilterButton(
            key: const ValueKey('stream-picker-cached'),
            label: 'Cached',
            selected: widget.showAccountHistory,
            enabled: widget.accountHistoryEnabled,
            onPressed: () => widget.onAccountHistoryChanged(true),
            focusNode: _focusNodes[1],
            onKeyEvent: (node, event) => _handleHorizontalNavigation(1, event),
          ),
      ],
      _CompactIconAction(
        key: const ValueKey('stream-picker-filters'),
        icon: widget.showAdvancedFilters
            ? Icons.tune_rounded
            : Icons.tune_outlined,
        label: widget.activeAdvancedFilters == 0
            ? (widget.showAdvancedFilters ? 'Hide filters' : 'More filters')
            : context.tr("Filters ({value1})", {
                'value1': widget.activeAdvancedFilters,
              }),
        badge: widget.activeAdvancedFilters,
        onPressed: () =>
            widget.onAdvancedFiltersChanged(!widget.showAdvancedFilters),
        focusNode: _focusNodes[4],
        onKeyEvent: (node, event) => _handleHorizontalNavigation(4, event),
      ),
      _CompactIconAction(
        key: const ValueKey('stream-picker-refresh'),
        icon: Icons.refresh_rounded,
        label: context.tr("Refresh"),
        onPressed: widget.onRefresh,
        enabled: widget.onRefresh != null,
        focusNode: _focusNodes[5],
        onKeyEvent: (node, event) => _handleHorizontalNavigation(5, event),
      ),
    ];
    final controlRow = Row(
      key: const ValueKey('stream-picker-primary-controls'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < controls.length; index++) ...[
          if (index > 0) const SizedBox(width: 6),
          _orderedControl(index, controls[index]),
        ],
      ],
    );
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 560) return controlRow;
          return SingleChildScrollView(
            key: const ValueKey('stream-picker-primary-controls-scroll'),
            scrollDirection: Axis.horizontal,
            child: controlRow,
          );
        },
      ),
    );
  }
}

class _StreamSectionHeader extends StatelessWidget {
  const _StreamSectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: context.appPalette.accentBright),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(title),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.appPalette.primaryText.withValues(alpha: .7),
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact source rows keep resolution on the left and provider details apart
/// from the release title. Tags can still wrap on phones and with larger text.
class _SourceCard extends StatelessWidget {
  const _SourceCard({
    super.key,
    required this.title,
    required this.provider,
    required this.icon,
    required this.onPressed,
    this.onLongPress,
    this.detail,
    this.quality,
    this.tags = const [],
    this.autofocus = false,
  });

  final String title;
  final String provider;
  final IconData icon;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final String? detail;
  final String? quality;
  final List<Widget> tags;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      autofocus: autofocus,
      onPressed: onPressed,
      onLongPress: onLongPress,
      focusScale: 1.015,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final trailingMetadata = constraints.maxWidth >= 900;
          return Container(
            key: const ValueKey('source-card-surface'),
            constraints: BoxConstraints(minHeight: compact ? 88 : 96),
            padding: EdgeInsets.all(compact ? 12 : 14),
            decoration: TetoBoxStyle.decoration(palette),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _SourceQualityTile(
                  quality: quality,
                  icon: icon,
                  compact: compact,
                ),
                SizedBox(width: compact ? 10 : 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.replaceAll('\n', ' • '),
                        key: const ValueKey('source-card-title'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (!trailingMetadata) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            provider,
                            if (detail?.isNotEmpty == true) detail!,
                          ].join(' • '),
                          key: const ValueKey('source-card-metadata'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.mutedText),
                        ),
                      ],
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Wrap(spacing: 6, runSpacing: 5, children: tags),
                      ],
                    ],
                  ),
                ),
                if (trailingMetadata) ...[
                  const SizedBox(width: 18),
                  SizedBox(
                    width: 170,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (detail?.isNotEmpty == true) ...[
                          Text(
                            detail!,
                            key: const ValueKey('source-card-metadata'),
                            textAlign: TextAlign.right,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.mutedText),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          provider,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(width: compact ? 8 : 16),
                Icon(
                  Icons.play_circle_fill_rounded,
                  color: palette.accentBright,
                  size: compact ? 22 : 28,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SourceQualityTile extends StatelessWidget {
  const _SourceQualityTile({
    required this.quality,
    required this.icon,
    required this.compact,
  });

  final String? quality;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final hasQuality = quality != null;
    return Container(
      key: const ValueKey('source-card-quality'),
      width: compact ? 52 : 68,
      height: compact ? 58 : 68,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: hasQuality
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.accent, palette.accentBright],
              ),
            )
          : TetoBoxStyle.decoration(
              palette,
              color: palette.accent.withValues(alpha: .12),
            ),
      child: hasQuality
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                quality!,
                style: TextStyle(
                  color: contrastForeground(palette.accent),
                  fontSize: compact ? 13 : 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            )
          : Icon(icon, size: compact ? 22 : 28, color: palette.accentBright),
    );
  }
}

String _sourceQualityLabel(String? quality, {int height = 0}) =>
    switch (height) {
      >= 4320 => '8K',
      >= 2160 => '4K',
      > 0 => '${height}P',
      _ => quality?.trim().isNotEmpty == true ? quality!.toUpperCase() : 'AUTO',
    };

// Stremio-style titles often append the filename and emoji metadata as extra
// lines. Only shorten presentation; identity checks/search retain releaseName.
String _releaseCardDisplayTitle(ReleaseCandidate release) {
  final lines = release.releaseName.trim().split(RegExp(r'\r?\n'));
  final first = lines.firstWhere(
    (line) => line.trim().isNotEmpty,
    orElse: () => '',
  );
  final title = first
      .replaceFirst(RegExp(r'\s*(?:👤|💾|⚙️?).*$', unicode: true), '')
      .trim();
  return title.isNotEmpty ? title : release.releaseName.trim();
}

Color _cachedSourceColor(BuildContext context) =>
    TetoStatusTone.success.foreground(
      context.appPalette,
      on: TetoBoxStyle.fill(context.appPalette),
      tint: .13,
    );

class _DownloadedStreamCard extends StatelessWidget {
  const _DownloadedStreamCard({required this.source, required this.onPressed});

  final DownloadedEpisodeAsset source;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final job = source.job;
    return _SourceCard(
      key: const ValueKey('stream-picker-downloaded-source'),
      autofocus: true,
      onPressed: onPressed,
      icon: Icons.offline_pin_rounded,
      quality: _sourceQualityLabel(job.quality),
      title: job.episodeTitle?.trim().isNotEmpty == true
          ? job.episodeTitle!
          : context.tr('Downloaded episode {value1}', {'value1': job.episode}),
      provider: job.providerName ?? context.tr('Available offline'),
      tags: [
        _MetaPill(
          label: context.tr('Available offline'),
          color: context.appPalette.accentBright,
        ),
        if (job.audioLabel?.isNotEmpty == true)
          _MetaPill(label: job.audioLabel!),
      ],
    );
  }
}

class _LibraryStreamCard extends StatelessWidget {
  const _LibraryStreamCard({
    required this.source,
    required this.ambiguous,
    required this.onPressed,
  });

  final LibraryEpisodeSource source;
  final bool ambiguous;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _SourceCard(
    title: source.title,
    provider: source.subtitle,
    icon: switch (source.origin) {
      LibraryEpisodeOrigin.device => Icons.video_file_rounded,
      LibraryEpisodeOrigin.jellyfin => Icons.live_tv_rounded,
      LibraryEpisodeOrigin.plex => Icons.connected_tv_rounded,
    },
    detail: ambiguous
        ? context.tr('Multiple exact matches; choose manually')
        : null,
    onPressed: onPressed,
  );
}

class _WebStreamCard extends StatelessWidget {
  const _WebStreamCard({
    required this.stream,
    required this.onPressed,
    required this.onLongPress,
  });

  final WebStreamResult stream;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => _SourceCard(
    title: stream.displayTitle ?? stream.title,
    provider: stream.displayProvider ?? stream.providerName,
    detail: stream.displayDetails,
    icon: Icons.language_rounded,
    quality: _sourceQualityLabel(
      stream.quality,
      height: webStreamQualityHeight(stream),
    ),
    onPressed: onPressed,
    onLongPress: onLongPress,
    tags: [
      _MetaPill(label: stream.effectiveAudioCapability.pickerLabel),
      if (stream.subtitleUri != null)
        _MetaPill(
          label: context.tr(
            const {
                  'en',
                  'eng',
                  'english',
                }.contains(stream.subtitleLanguage?.trim().toLowerCase())
                ? 'English captions'
                : 'Captions',
          ),
        ),
    ],
  );
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({
    required this.release,
    required this.onPressed,
    required this.onLongPress,
    required this.recommended,
    this.inAccount = false,
    this.cached = false,
    this.accountStatus,
    this.storage,
  });

  final ReleaseCandidate release;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final bool recommended;
  final bool inAccount;
  final bool cached;
  final String? accountStatus;
  final DirectTorrentCapability? storage;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final capability = storage;
    final estimate =
        capability == null || capability.minimumBufferBytes != 0 || inAccount
        ? null
        : estimatedTorrentStorageBytes(capability, release);
    return _SourceCard(
      title: _releaseCardDisplayTitle(release),
      provider: release.provider ?? context.tr('User source'),
      quality: _sourceQualityLabel(
        release.quality,
        height: releaseQualityHeight(release),
      ),
      icon: inAccount
          ? Icons.cloud_done_rounded
          : Icons.play_circle_outline_rounded,
      onPressed: onPressed,
      onLongPress: onLongPress,
      detail: [
        if (release.seeders > 0) '${release.seeders} seeders',
        if (release.sizeLabel != null) release.sizeLabel!,
        if (estimate != null)
          context.tr('Est. {size} free needed', {
            'size': torrentStorageSizeLabel(estimate),
          }),
      ].join(' • '),
      tags: [
        if (!inAccount) _MetaPill(label: releaseAudioPickerLabel(release)),
        if (cached || inAccount)
          _MetaPill(
            label: context.tr(cached ? 'CACHED' : 'IN YOUR DEBRID'),
            color: cached ? _cachedSourceColor(context) : palette.accentBright,
          ),
        if (accountStatus != null) _MetaPill(label: context.tr(accountStatus!)),
        if (recommended)
          _MetaPill(
            label: context.tr('RECOMMENDED'),
            color: palette.accentBright,
          ),
        if (isTvSafeRelease(release)) _MetaPill(label: context.tr('TV SAFE')),
        if (release.hasSubtitles && release.isDubbed)
          _MetaPill(label: context.tr('SUBTITLES')),
        if (release.codec case final codec?) _MetaPill(label: codec),
        if (release.isHdr) _MetaPill(label: context.tr('HDR')),
        if (release.isBatch) _MetaPill(label: context.tr('BATCH')),
      ],
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.enabled = true,
    this.focusNode,
    this.onKeyEvent,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final bool enabled;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      onPressed: onPressed,
      enabled: enabled,
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      borderRadius: BorderRadius.circular(999),
      focusScale: 1.03,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.accentBright : palette.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: !enabled
                ? palette.mutedText.withValues(alpha: .6)
                : selected
                ? contrastForeground(palette.accentBright)
                : palette.primaryText,
          ),
        ),
      ),
    );
  }
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 7, right: 1),
    child: Text(
      context.tr(label),
      style: TextStyle(
        color: context.appPalette.mutedText,
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 1,
      ),
    ),
  );
}

class _CompactAction extends StatelessWidget {
  const _CompactAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      focusScale: 1.03,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 7),
            Flexible(
              child: LocalizedText(
                label,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactIconAction extends StatelessWidget {
  const _CompactIconAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.badge = 0,
    this.focusNode,
    this.onKeyEvent,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool enabled;
  final int badge;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Tooltip(
      message: label,
      child: TvFocusable(
        onPressed: onPressed ?? () {},
        enabled: enabled,
        focusNode: focusNode,
        onKeyEvent: onKeyEvent,
        borderRadius: BorderRadius.circular(10),
        focusScale: 1.03,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          color: context.appPalette.surface.withValues(
            alpha: enabled ? 1 : 0.55,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 20),
              if (badge > 0)
                Positioned(
                  top: -8,
                  right: -10,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: context.appPalette.accentBright,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badge',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: contrastForeground(
                          context.appPalette.accentBright,
                        ),
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? context.appPalette.mutedText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: resolvedColor.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: resolvedColor,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: .5,
        ),
      ),
    );
  }
}

class _ManualReleaseSource implements ReleaseSource {
  const _ManualReleaseSource(this.magnet);

  final String magnet;

  @override
  String get id => 'manual';

  @override
  Future<List<ReleaseCandidate>> search(EpisodeReference episode) async {
    return [candidate(episode)];
  }

  ReleaseCandidate candidate(EpisodeReference episode) {
    return ReleaseCandidate(
      infoHash: Uri.parse(magnet).queryParameters['xt'] ?? '',
      magnetUri: magnet,
      releaseName: '${episode.title} Episode ${episode.episode}',
      seeders: 0,
      sourceId: id,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    this.showSetupOptions = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget action;
  final bool showSetupOptions;

  @override
  Widget build(BuildContext context) => showSetupOptions
      ? StreamSourceSetupPanel(
          icon: icon,
          title: title,
          message: body,
          action: action,
        )
      : TetoBrowseStatus(
          icon: icon,
          title: title,
          message: body,
          actions: action,
        );
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TetoBackButton(autofocus: true, onPressed: onPressed);
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      onPressed: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: TetoBoxStyle.decoration(palette),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: palette.accentBright, size: 19),
            const SizedBox(width: 8),
            Flexible(
              child: LocalizedText(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: palette.primaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
