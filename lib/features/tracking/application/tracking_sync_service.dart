import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/settings/application/simkl_account_controller.dart';
import 'package:anime_tv/features/tracking/data/anilist_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/kitsu_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/myanimelist_tracking_repository.dart';
import 'package:anime_tv/features/tracking/data/simkl_account_session.dart';
import 'package:anime_tv/features/tracking/data/simkl_tracking_repository.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _trackingOutboxKey = 'tracking_progress_outbox_v1';
const _unavailableProfileScope = '!profile-unavailable';

Timer _systemTrackingTimer(Duration delay, void Function() callback) =>
    Timer(delay, callback);

final trackingSyncServiceProvider = Provider<TrackingSyncService>((ref) {
  final service = TrackingSyncService(
    ref.watch(secureStorageProvider),
    ref.watch(trackingTokenServiceProvider),
    simklSessionRegistry: ref.watch(simklAccountSessionRegistryProvider),
    onProgressDelivered: () {
      ref.invalidate(trackingHomeProvider);
      ref.invalidate(linkedTrackingProgressProvider);
      ref.invalidate(trackingListProvider);
    },
    statusRecorder: (details) => TetoTvDatabase.instance.recordDiagnosticEvent(
      category: 'tracking-sync',
      message: 'Tracker update delivery status',
      details: details,
    ),
  );
  ref.onDispose(service.dispose);
  return service;
});

final trackingOutboxFlushProvider = FutureProvider<void>(
  (ref) => ref.watch(trackingSyncServiceProvider).flush(),
);

final pendingTrackingSyncProvider =
    FutureProvider.autoDispose<Set<TrackingProvider>>((ref) {
      final service = ref.watch(trackingSyncServiceProvider);
      final subscription = service.outboxChanges.listen((_) {
        ref.invalidateSelf();
      });
      ref.onDispose(() => unawaited(subscription.cancel()));
      return service.pendingProviders();
    });

/// Callback type for resolving an access token for a given [TrackingProvider].
typedef TokenLookup = Future<String?> Function(TrackingProvider);

/// Callback type for reading the non-secret active account slot.
typedef TrackingProfileLookup = Future<String?> Function(TrackingProvider);

typedef TrackingVerifiedProfileLookup =
    Future<String?> Function(TrackingProvider provider, String accessToken);

/// Injectable timer factory used to verify retry/debounce behavior without
/// sleeping in unit tests.
typedef TrackingTimerFactory =
    Timer Function(Duration delay, void Function() callback);

/// Records delivery stages without titles, IDs, tokens, or API error text.
typedef TrackingSyncStatusRecorder =
    Future<void> Function(Map<String, Object?> details);

class TrackingSyncService with WidgetsBindingObserver {
  TrackingSyncService(
    this._storage,
    TrackingTokenService tokenService, {
    required this._simklSessionRegistry,
    this._resumeDebounce = const Duration(milliseconds: 400),
    List<Duration> retryDelays = const [
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ],
    this._timerFactory = _systemTrackingTimer,
    this._observeLifecycle = true,
    this.onProgressDelivered,
    this.statusRecorder,
  }) : _tokenLookup = tokenService.accessToken,
       _profileLookup = tokenService.activeProfileId,
       _verifiedProfileLookup = tokenService.verifiedActiveProfileId,
       _retryDelays = List.unmodifiable(retryDelays) {
    if (_observeLifecycle) WidgetsBinding.instance.addObserver(this);
  }

  /// Constructs a service suitable for unit tests, accepting raw lookups
  /// instead of a concrete [TrackingTokenService]. Timers and lifecycle
  /// observation stay disabled unless the test explicitly enables them.
  TrackingSyncService.withLookup(
    this._storage,
    this._tokenLookup, {
    TrackingProfileLookup? profileLookup,
    TrackingVerifiedProfileLookup? verifiedProfileLookup,
    this._simklSessionRegistry,
    this._resumeDebounce = const Duration(milliseconds: 400),
    List<Duration> retryDelays = const [],
    this._timerFactory = _systemTrackingTimer,
    this._observeLifecycle = false,
    this.onProgressDelivered,
    this.statusRecorder,
  }) : _profileLookup = profileLookup ?? _noActiveProfile,
       _verifiedProfileLookup =
           verifiedProfileLookup ?? _noVerifiedActiveProfile,
       _retryDelays = List.unmodifiable(retryDelays) {
    if (_observeLifecycle) WidgetsBinding.instance.addObserver(this);
  }

  final FlutterSecureStorage _storage;
  final TokenLookup _tokenLookup;
  final TrackingProfileLookup _profileLookup;
  final TrackingVerifiedProfileLookup _verifiedProfileLookup;
  final SimklAccountSessionRegistry? _simklSessionRegistry;
  final Duration _resumeDebounce;
  final List<Duration> _retryDelays;
  final TrackingTimerFactory _timerFactory;
  final bool _observeLifecycle;
  final void Function()? onProgressDelivered;
  final TrackingSyncStatusRecorder? statusRecorder;

  void _recordStatus(
    TrackingProvider provider,
    String stage, {
    String? reason,
    Object? error,
  }) {
    final recorder = statusRecorder;
    if (recorder == null) return;
    unawaited(() async {
      try {
        final details = <String, Object?>{
          'provider': provider.slug,
          'stage': stage,
        };
        if (reason != null) details['reason'] = reason;
        if (error != null) details['error_type'] = error.runtimeType.toString();
        await recorder(details);
      } catch (_) {
        // Diagnostic storage never participates in tracking delivery.
      }
    }());
  }

  Future<void> _outboxTail = Future<void>.value();
  Future<void> _flushTail = Future<void>.value();
  final _outboxChanges = StreamController<void>.broadcast();
  Timer? _scheduledFlush;
  int _retryAttempt = 0;
  bool _disposed = false;

  Stream<void> get outboxChanges => _outboxChanges.stream;

  /// Returns only tracker names for pending updates belonging to linked,
  /// active accounts. This never refreshes credentials or contacts a tracker.
  Future<Set<TrackingProvider>> pendingProviders() async => Set.unmodifiable(
    (await _activePendingRows()).map((item) => item.provider),
  );

  Future<bool> isEpisodeSyncPending({
    required int completedEpisodes,
    int? anilistMediaId,
    int? malMediaId,
  }) async {
    final matches = await _activePendingRows((item) {
      if (item.markWatching || item.completedEpisodes < completedEpisodes) {
        return false;
      }
      return switch (item.provider) {
        TrackingProvider.anilist => item.mediaId == anilistMediaId,
        TrackingProvider.myAnimeList => item.mediaId == malMediaId,
        _ =>
          (anilistMediaId != null && item.anilistMediaId == anilistMediaId) ||
              (malMediaId != null && item.malMediaId == malMediaId),
      };
    });
    return matches.isNotEmpty;
  }

  Future<List<_PendingProgress>> _activePendingRows([
    bool Function(_PendingProgress)? matches,
  ]) async {
    final pending = await _withOutboxLock(
      () => _readOutboxUnlocked(repair: false),
    );
    final rows = matches == null ? pending : pending.where(matches).toList();
    final active = <TrackingProvider, String?>{};
    for (final provider in rows.map((item) => item.provider).toSet()) {
      final token = await _storage.read(key: provider.tokenStorageKey);
      if (token == null || token.trim().isEmpty) continue;
      final external = _usesExternalIds(provider);
      final profile = _normalizeProfileId(
        external
            ? await _verifiedProfileLookup(provider, token)
            : await _profileLookup(provider),
      );
      if (external && profile == null) continue;
      if (await _storage.read(key: provider.tokenStorageKey) != token) continue;
      active[provider] = profile;
    }
    return [
      for (final item in rows)
        if (active.containsKey(item.provider) &&
            _sameProfile(item.profileId, active[item.provider]))
          item,
    ];
  }

  Future<bool> syncEpisode({
    required int completedEpisodes,
    int? anilistMediaId,
    int? malMediaId,
  }) => _syncUpdate(
    completedEpisodes: completedEpisodes,
    anilistMediaId: anilistMediaId,
    malMediaId: malMediaId,
  );

  /// Called at the player's configured threshold to change list membership.
  /// The separate episode action handles watched-episode progress.
  /// Use the same durable, account-scoped queue as completion updates.
  Future<bool> syncWatching({int? anilistMediaId, int? malMediaId}) =>
      _syncUpdate(
        completedEpisodes: 0,
        anilistMediaId: anilistMediaId,
        malMediaId: malMediaId,
        markWatching: true,
      );

  Future<bool> _syncUpdate({
    required int completedEpisodes,
    int? anilistMediaId,
    int? malMediaId,
    bool markWatching = false,
  }) async {
    final targets = <({TrackingProvider provider, int mediaId})>[
      if (anilistMediaId != null)
        (provider: TrackingProvider.anilist, mediaId: anilistMediaId),
      if (malMediaId != null)
        (provider: TrackingProvider.myAnimeList, mediaId: malMediaId),
    ];
    if (targets.isEmpty) return false;

    // Resolve only the non-secret account slot before persistence. Token
    // lookup and every possible network operation happen after this write.
    final pending = <_PendingProgress>[];
    for (final target in targets) {
      pending.add(
        _PendingProgress(
          provider: target.provider,
          profileId: await _profileScope(target.provider),
          mediaId: target.mediaId,
          completedEpisodes: completedEpisodes,
          markWatching: markWatching,
        ),
      );
    }
    await _mutateOutbox((current) => [...current, ...pending]);
    for (final target in targets) {
      _recordStatus(target.provider, 'queued');
    }

    for (final provider in const [
      TrackingProvider.kitsu,
      TrackingProvider.simkl,
    ]) {
      try {
        final token = await _tokenLookup(provider);
        if (token != null && token.isNotEmpty) {
          final profile = _normalizeProfileId(
            await _verifiedProfileLookup(provider, token),
          );
          // Never persist an externally mapped update under an unverified or
          // stale account slot. A later playback update can enqueue it once
          // pairing has bound the token to its non-secret profile identity.
          if (profile != null) {
            final externalPending = _PendingProgress(
              provider: provider,
              profileId: profile,
              mediaId: anilistMediaId ?? malMediaId!,
              anilistMediaId: anilistMediaId,
              malMediaId: malMediaId,
              completedEpisodes: completedEpisodes,
              markWatching: markWatching,
            );
            pending.add(externalPending);
            await _mutateOutbox((current) => [...current, externalPending]);
            _recordStatus(provider, 'queued');
          }
        }
      } catch (_) {
        // One temporarily unreadable external tracker must not block the
        // direct AniList/MAL updates or the other linked tracker.
      }
    }

    _cancelScheduledFlush();
    await _requestFlush();
    return _finishSync(pending);
  }

  Future<bool> _finishSync(List<_PendingProgress> pending) async {
    final remaining = await _readOutbox();
    return pending.every(
      (target) => !remaining.any(
        (item) =>
            item.outboxKey == target.outboxKey &&
            item.completedEpisodes >= target.completedEpisodes,
      ),
    );
  }

  Future<void> flush() async {
    _cancelScheduledFlush();
    await _requestFlush();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _disposed) return;
    _retryAttempt = 0;
    _scheduleFlush(_resumeDebounce);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelScheduledFlush();
    if (_observeLifecycle) WidgetsBinding.instance.removeObserver(this);
    unawaited(_outboxChanges.close());
  }

  Future<void> _requestFlush() => _serializeFlush(_flushOutbox);

  Future<void> _flushOutbox() async {
    if (_disposed) return;
    final pending = await _readOutbox();
    if (pending.isEmpty) {
      _retryAttempt = 0;
      return;
    }

    var retryableFailure = false;
    var deliveredProgress = false;
    final completed = <String, int>{};
    final activeProfiles = <TrackingProvider, String?>{};
    final unavailableProfiles = <TrackingProvider>{};

    // A failed start update must not arrive after a successful completion and
    // move the title back into Watching. Deliver membership first and retain
    // dependent progress until that account/title's start row has settled.
    final waitingForWatching = {
      for (final item in pending)
        if (item.markWatching) item.identityKey,
    };
    final ordered = [
      ...pending.where((item) => item.markWatching),
      ...pending.where((item) => !item.markWatching),
    ];

    for (final item in ordered) {
      if (!item.markWatching && waitingForWatching.contains(item.identityKey)) {
        _recordStatus(item.provider, 'deferred');
        continue;
      }
      String? token;
      if (_usesExternalIds(item.provider)) {
        try {
          token = await _tokenLookup(item.provider);
          if (token == null || token.isEmpty) {
            _recordStatus(item.provider, 'deferred', reason: 'token_missing');
            continue;
          }
          final verifiedProfile = _normalizeProfileId(
            await _verifiedProfileLookup(item.provider, token),
          );
          if (verifiedProfile == null ||
              !_sameProfile(item.profileId, verifiedProfile)) {
            _recordStatus(
              item.provider,
              'deferred',
              reason: 'profile_mismatch',
            );
            continue;
          }
        } catch (error) {
          retryableFailure = true;
          _recordStatus(
            item.provider,
            'deferred',
            reason: 'session_error',
            error: error,
          );
          continue;
        }
      }

      String? activeProfile;
      if (_usesExternalIds(item.provider)) {
        // The token-bound check above replaces the generic active-slot check.
        activeProfile = item.profileId;
      } else if (activeProfiles.containsKey(item.provider)) {
        activeProfile = activeProfiles[item.provider];
      } else if (unavailableProfiles.contains(item.provider)) {
        retryableFailure = true;
        continue;
      } else {
        try {
          activeProfile = await _profileLookup(item.provider);
          activeProfiles[item.provider] = _normalizeProfileId(activeProfile);
          activeProfile = activeProfiles[item.provider];
        } catch (error) {
          unavailableProfiles.add(item.provider);
          retryableFailure = true;
          _recordStatus(
            item.provider,
            'deferred',
            reason: 'profile_unavailable',
            error: error,
          );
          continue;
        }
      }
      if (!_sameProfile(item.profileId, activeProfile)) {
        _recordStatus(item.provider, 'deferred', reason: 'profile_mismatch');
        continue;
      }

      try {
        token ??= await _tokenLookup(item.provider);
        if (token == null || token.isEmpty) {
          _recordStatus(item.provider, 'deferred', reason: 'token_missing');
          continue;
        }

        // A profile can be switched while MAL refreshes its access token. Read
        // the slot again before using that token and retain the queued row if
        // the account changed.
        final verifiedProfile = _normalizeProfileId(
          _usesExternalIds(item.provider)
              ? await _verifiedProfileLookup(item.provider, token)
              : await _profileLookup(item.provider),
        );
        if (_usesExternalIds(item.provider) && verifiedProfile == null) {
          _recordStatus(
            item.provider,
            'deferred',
            reason: 'profile_unverified',
          );
          continue;
        }
        if (!_sameProfile(item.profileId, verifiedProfile)) {
          _recordStatus(item.provider, 'deferred', reason: 'profile_mismatch');
          continue;
        }

        final repository = buildRepository(item.provider, token);
        final externalRepository = switch (repository) {
          ExternalIdTrackingRepository value => value,
          _ => null,
        };
        final completionRepository = switch (repository) {
          AutomaticCompletionTrackingRepository value => value,
          _ => null,
        };
        if (!item.markWatching && completionRepository != null) {
          await completionRepository.updateProgressAndCompletion(
            ids: TrackingMediaIds(
              anilistId: item.provider == TrackingProvider.anilist
                  ? item.mediaId
                  : item.anilistMediaId,
              malId: item.provider == TrackingProvider.myAnimeList
                  ? item.mediaId
                  : item.malMediaId,
            ),
            completedEpisodes: item.completedEpisodes,
          );
        } else if (_usesExternalIds(item.provider) &&
            externalRepository != null) {
          final ids = TrackingMediaIds(
            anilistId: item.anilistMediaId,
            malId: item.malMediaId,
          );
          if (item.markWatching) {
            await externalRepository.updateStatusByIds(
              ids: ids,
              status: TrackingListStatus.watching,
            );
          } else {
            await externalRepository.updateProgressByIds(
              ids: ids,
              completedEpisodes: item.completedEpisodes,
            );
          }
        } else if (item.markWatching) {
          await repository.updateStatus(
            mediaId: item.mediaId,
            status: TrackingListStatus.watching,
          );
        } else {
          await repository.updateProgress(
            mediaId: item.mediaId,
            completedEpisodes: item.completedEpisodes,
          );
        }
        completed[item.outboxKey] = item.completedEpisodes;
        if (item.markWatching) waitingForWatching.remove(item.identityKey);
        deliveredProgress = true;
        _recordStatus(item.provider, 'delivered');
      } on TrackingMediaMappingNotFoundException {
        // Kitsu has authoritatively reported that neither stable catalog ID
        // maps to a title. Retrying cannot change that response, so remove
        // this row instead of waking the app forever. Network/API failures
        // still take the retryable path below.
        completed[item.outboxKey] = item.completedEpisodes;
        if (item.markWatching) waitingForWatching.remove(item.identityKey);
        _recordStatus(
          item.provider,
          'skipped',
          reason: 'media_mapping_missing',
        );
      } catch (error) {
        retryableFailure = true;
        _recordStatus(
          item.provider,
          'deferred',
          reason: 'provider_error',
          error: error,
        );
      }
    }

    if (completed.isNotEmpty) {
      await _mutateOutbox(
        (current) => [
          for (final item in current)
            if (completed[item.outboxKey] == null ||
                item.completedEpisodes > completed[item.outboxKey]!)
              item,
        ],
      );
      if (deliveredProgress) {
        try {
          onProgressDelivered?.call();
        } catch (_) {
          // A stale UI listener must not turn a delivered update into a
          // failed sync or requeue it for a different account.
        }
      }
    }

    if (retryableFailure) {
      _scheduleRetry();
    } else {
      _retryAttempt = 0;
    }
  }

  /// Creates a [TrackingRepository] for the given [provider] and [token].
  ///
  /// Override in tests to inject a fake repository.
  TrackingRepository buildRepository(TrackingProvider provider, String token) {
    return switch (provider) {
      TrackingProvider.anilist => AniListTrackingRepository(accessToken: token),
      TrackingProvider.myAnimeList => MyAnimeListTrackingRepository(
        accessToken: token,
      ),
      TrackingProvider.kitsu => KitsuTrackingRepository(accessToken: token),
      TrackingProvider.simkl => SimklTrackingRepository(
        accessToken: token,
        clientIdLoader: () => _storage.read(key: simklClientIdStorageKey),
        sessionRegistry:
            _simklSessionRegistry ??
            (throw StateError('SIMKL account sessions are unavailable.')),
        cacheScopeLoader: () =>
            _verifiedProfileLookup(TrackingProvider.simkl, token),
      ),
    };
  }

  Future<String?> _profileScope(TrackingProvider provider) async {
    try {
      return _normalizeProfileId(await _profileLookup(provider));
    } catch (error) {
      // A row with an unknown account can never be delivered safely. Let the
      // playback caller retry rather than silently persisting a dead row.
      _recordStatus(
        provider,
        'deferred',
        reason: 'profile_unavailable',
        error: error,
      );
      throw StateError('tracking_profile_unavailable');
    }
  }

  Future<List<_PendingProgress>> _readOutbox() =>
      _withOutboxLock(_readOutboxUnlocked);

  Future<List<_PendingProgress>> _readOutboxUnlocked({
    bool repair = true,
  }) async {
    final value = await _storage.read(key: _trackingOutboxKey);
    if (value == null || value.isEmpty) return [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is! List) throw const FormatException('Invalid outbox root.');
      final items = <_PendingProgress>[];
      for (final value in decoded) {
        if (value is! Map) continue;
        final item = _PendingProgress.tryParse(value);
        if (item != null) items.add(item);
      }
      final canonical = _deduplicate(items);
      if (repair &&
          (canonical.length != decoded.length ||
              canonical.length != items.length)) {
        await _writeOutboxUnlocked(canonical);
      }
      return canonical;
    } catch (_) {
      if (!repair) rethrow;
      // An invalid root cannot be repaired, but one malformed row in an array
      // is skipped above without destroying every other pending update.
      await _storage.delete(key: _trackingOutboxKey);
      return [];
    }
  }

  Future<void> _mutateOutbox(
    List<_PendingProgress> Function(List<_PendingProgress> current) mutation,
  ) => _withOutboxLock(() async {
    final current = await _readOutboxUnlocked();
    await _writeOutboxUnlocked(_deduplicate(mutation(current)));
  });

  Future<void> _writeOutboxUnlocked(List<_PendingProgress> items) async {
    if (items.isEmpty) {
      await _storage.delete(key: _trackingOutboxKey);
    } else {
      await _storage.write(
        key: _trackingOutboxKey,
        value: jsonEncode(items.map((item) => item.toJson()).toList()),
      );
    }
    if (!_disposed) _outboxChanges.add(null);
  }

  List<_PendingProgress> _deduplicate(List<_PendingProgress> items) {
    final result = <String, _PendingProgress>{};
    for (final item in items) {
      final existing = result[item.outboxKey];
      if (existing == null ||
          item.completedEpisodes > existing.completedEpisodes) {
        result[item.outboxKey] = item;
      }
    }
    return result.values.toList(growable: false);
  }

  Future<T> _withOutboxLock<T>(Future<T> Function() operation) {
    final previous = _outboxTail;
    final release = Completer<void>();
    _outboxTail = release.future;
    return () async {
      await previous;
      try {
        return await operation();
      } finally {
        release.complete();
      }
    }();
  }

  Future<T> _serializeFlush<T>(Future<T> Function() operation) {
    final previous = _flushTail;
    final release = Completer<void>();
    _flushTail = release.future;
    return () async {
      await previous;
      try {
        return await operation();
      } finally {
        release.complete();
      }
    }();
  }

  void _scheduleRetry() {
    if (_disposed || _retryDelays.isEmpty) return;
    final index = _retryAttempt.clamp(0, _retryDelays.length - 1);
    _retryAttempt = (_retryAttempt + 1).clamp(0, _retryDelays.length);
    _scheduleFlush(_retryDelays[index]);
  }

  void _scheduleFlush(Duration delay) {
    if (_disposed) return;
    _scheduledFlush?.cancel();
    _scheduledFlush = _timerFactory(delay, () {
      _scheduledFlush = null;
      if (!_disposed) unawaited(_requestFlush());
    });
  }

  void _cancelScheduledFlush() {
    _scheduledFlush?.cancel();
    _scheduledFlush = null;
  }
}

Future<String?> _noActiveProfile(TrackingProvider _) async => null;

Future<String?> _noVerifiedActiveProfile(TrackingProvider _, String _) async =>
    null;

String? _normalizeProfileId(String? value) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? null : normalized;
}

bool _sameProfile(String? queued, String? active) =>
    queued != _unavailableProfileScope && queued == active;

class _PendingProgress {
  const _PendingProgress({
    required this.provider,
    required this.profileId,
    required this.mediaId,
    this.anilistMediaId,
    this.malMediaId,
    required this.completedEpisodes,
    this.markWatching = false,
  });

  final TrackingProvider provider;
  final String? profileId;
  final int mediaId;
  final int? anilistMediaId;
  final int? malMediaId;
  final int completedEpisodes;
  final bool markWatching;

  String get identityKey {
    final identity = _usesExternalIds(provider)
        ? anilistMediaId != null
              ? 'anilist:$anilistMediaId'
              : 'mal:${malMediaId ?? mediaId}'
        : '$mediaId';
    return '${provider.slug}:${profileId ?? '<legacy>'}:$identity';
  }

  String get outboxKey => markWatching ? '$identityKey:watching' : identityKey;

  static _PendingProgress? tryParse(Map<dynamic, dynamic> json) {
    final providerSlug = json['provider'];
    final mediaId = json['media_id'];
    final completedEpisodes = json['completed_episodes'];
    final profileId = json['profile_id'];
    final anilistMediaId = json['anilist_media_id'];
    final malMediaId = json['mal_media_id'];
    final action = json['action'];
    if (providerSlug is! String ||
        mediaId is! num ||
        mediaId.toInt() <= 0 ||
        completedEpisodes is! num ||
        completedEpisodes.toInt() < 0 ||
        (action != null && action != 'watching') ||
        (profileId != null && profileId is! String) ||
        (anilistMediaId != null &&
            (anilistMediaId is! num || anilistMediaId.toInt() <= 0)) ||
        (malMediaId != null &&
            (malMediaId is! num || malMediaId.toInt() <= 0))) {
      return null;
    }
    TrackingProvider? provider;
    for (final candidate in TrackingProvider.values) {
      if (candidate.slug == providerSlug) {
        provider = candidate;
        break;
      }
    }
    if (provider == null) return null;
    final normalizedProfile = profileId is String
        ? _normalizeProfileId(profileId)
        : null;
    if (normalizedProfile != null && normalizedProfile.length > 100) {
      return null;
    }
    return _PendingProgress(
      provider: provider,
      profileId: normalizedProfile,
      mediaId: mediaId.toInt(),
      anilistMediaId: anilistMediaId is num ? anilistMediaId.toInt() : null,
      malMediaId: malMediaId is num ? malMediaId.toInt() : null,
      completedEpisodes: completedEpisodes.toInt(),
      markWatching: action == 'watching',
    );
  }

  Map<String, dynamic> toJson() => {
    'provider': provider.slug,
    'profile_id': profileId,
    'media_id': mediaId,
    if (anilistMediaId != null) 'anilist_media_id': anilistMediaId,
    if (malMediaId != null) 'mal_media_id': malMediaId,
    'completed_episodes': completedEpisodes,
    if (markWatching) 'action': 'watching',
  };
}

bool _usesExternalIds(TrackingProvider provider) =>
    provider == TrackingProvider.kitsu || provider == TrackingProvider.simkl;
