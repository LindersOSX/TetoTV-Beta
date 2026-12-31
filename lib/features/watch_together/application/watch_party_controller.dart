import 'dart:async';

import 'package:anime_tv/core/config/app_config.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_public_identity_provider.dart';
import 'package:anime_tv/features/watch_together/data/watch_party_client.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_source_descriptor.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_timeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final watchPartyClientProvider = Provider<WatchPartyClient>((ref) {
  final client = WatchPartyClient(baseUrl: AppConfig.watchTogetherBaseUrl);

  // Watch Parties can be opened directly from an episode or the player, so
  // the identity cannot be initialized only by WatchTogetherScreen. Keep the
  // long-lived client synchronized at provider scope without rebuilding the
  // controller (and disconnecting an active room) when tracker data finishes
  // loading or the selected profile changes.
  client.setPublicIdentity(ref.read(watchPartyPublicIdentityProvider));
  ref.listen<WatchPartyPublicIdentity?>(watchPartyPublicIdentityProvider, (
    _,
    identity,
  ) {
    client.setPublicIdentity(identity);
  });
  return client;
});

final watchPartyControllerProvider =
    StateNotifierProvider<WatchPartyController, WatchPartyState>((ref) {
      final client = ref.watch(watchPartyClientProvider);
      final controller = WatchPartyController(
        client,
        diagnostics: (message, details) =>
            TetoTvDatabase.instance.recordDiagnosticEvent(
              category: 'watch-party',
              message: message,
              details: details,
            ),
      );
      ref.listen<WatchPartyPublicIdentity?>(watchPartyPublicIdentityProvider, (
        previous,
        identity,
      ) {
        if (_samePublicIdentity(previous, identity)) return;
        unawaited(controller.refreshPublicIdentity(identity));
      });
      return controller;
    });

bool _samePublicIdentity(
  WatchPartyPublicIdentity? left,
  WatchPartyPublicIdentity? right,
) =>
    left?.displayName == right?.displayName &&
    left?.avatarUrl == right?.avatarUrl;

typedef WatchPartyDiagnosticsSink =
    Future<void> Function(String message, Map<String, Object?> details);
typedef WatchPartyIdentityRetryDelay = Future<void> Function(Duration delay);

const _watchPartyIdentityRetryDelays = <Duration>[
  Duration(milliseconds: 250),
  Duration(milliseconds: 750),
];

Future<void> _defaultWatchPartyIdentityRetryDelay(Duration delay) =>
    Future<void>.delayed(delay);

enum WatchPartyConnection { disconnected, connecting, connected, reconnecting }

/// Local presentation evidence only; never added to room payloads. Source
/// compatibility is not proof that playback has followed a host command.
enum WatchPartySyncFeedback {
  idle,
  waitingForStream,
  correcting,
  following,
  retrying,
}

class WatchPartyNotice {
  const WatchPartyNotice({
    required this.sequence,
    required this.message,
    this.eventType,
    this.displayName,
    this.actionText,
    this.avatarUrl,
  });

  final int sequence;
  final String message;
  final WatchPartyEventType? eventType;
  final String? displayName;
  final String? actionText;
  final String? avatarUrl;

  bool get isParticipantEvent =>
      eventType != null && displayName != null && actionText != null;
}

const watchPartyNoticeLifetime = Duration(seconds: 5);

class WatchPartyState {
  const WatchPartyState({
    this.connection = WatchPartyConnection.disconnected,
    this.session,
    this.snapshot,
    this.attachedMedia,
    this.browsingMedia,
    this.timelineMismatch = false,
    this.timelineCompatibility = WatchPartyTimelineCompatibility.unverified,
    this.guestSyncOffset = Duration.zero,
    this.membershipActionInFlight = false,
    this.syncFeedback = WatchPartySyncFeedback.idle,
    this.notices = const <WatchPartyNotice>[],
    this.message,
  });

  final WatchPartyConnection connection;
  final WatchPartySession? session;
  final WatchPartySnapshot? snapshot;
  final WatchPartyMedia? attachedMedia;
  final WatchPartyMedia? browsingMedia;

  WatchPartyMedia? get roomDisplayMedia =>
      snapshot?.media ??
      (isHost
          ? browsingMedia ?? snapshot?.previewMedia
          : snapshot?.previewMedia);
  final bool timelineMismatch;
  final WatchPartyTimelineCompatibility timelineCompatibility;
  final Duration guestSyncOffset;
  final bool membershipActionInFlight;
  final WatchPartySyncFeedback syncFeedback;
  final List<WatchPartyNotice> notices;
  final String? message;

  /// Compatibility view for code which only needs the oldest active notice.
  WatchPartyNotice? get notice => notices.isEmpty ? null : notices.first;

  bool get isBusy => connection == WatchPartyConnection.connecting;
  bool get isActive => session != null;
  bool get isHost => session?.role == WatchPartyRole.host;

  /// Guests hand playback authority to the host only while a concrete player
  /// is attached. Browsing the lobby before choosing matching media remains
  /// fully interactive.
  bool get guestPlaybackControlsLocked =>
      connection == WatchPartyConnection.connected &&
      session?.role == WatchPartyRole.guest &&
      attachedMedia != null;

  WatchPartyState copyWith({
    WatchPartyConnection? connection,
    Object? session = _unset,
    Object? snapshot = _unset,
    Object? attachedMedia = _unset,
    Object? browsingMedia = _unset,
    bool? timelineMismatch,
    WatchPartyTimelineCompatibility? timelineCompatibility,
    Duration? guestSyncOffset,
    bool? membershipActionInFlight,
    WatchPartySyncFeedback? syncFeedback,
    Object? notices = _unset,
    Object? message = _unset,
  }) => WatchPartyState(
    connection: connection ?? this.connection,
    session: identical(session, _unset)
        ? this.session
        : session as WatchPartySession?,
    snapshot: identical(snapshot, _unset)
        ? this.snapshot
        : snapshot as WatchPartySnapshot?,
    attachedMedia: identical(attachedMedia, _unset)
        ? this.attachedMedia
        : attachedMedia as WatchPartyMedia?,
    browsingMedia: identical(browsingMedia, _unset)
        ? this.browsingMedia
        : browsingMedia as WatchPartyMedia?,
    timelineMismatch: timelineMismatch ?? this.timelineMismatch,
    timelineCompatibility: timelineCompatibility ?? this.timelineCompatibility,
    guestSyncOffset: guestSyncOffset ?? this.guestSyncOffset,
    membershipActionInFlight:
        membershipActionInFlight ?? this.membershipActionInFlight,
    syncFeedback: syncFeedback ?? this.syncFeedback,
    notices: identical(notices, _unset)
        ? this.notices
        : notices as List<WatchPartyNotice>,
    message: identical(message, _unset) ? this.message : message as String?,
  );
}

const _unset = Object();

class WatchPartyController extends StateNotifier<WatchPartyState> {
  WatchPartyController(
    this._client, {
    this.diagnostics,
    WatchPartyIdentityRetryDelay? identityRetryDelay,
  }) : _identityRetryDelay =
           identityRetryDelay ?? _defaultWatchPartyIdentityRetryDelay,
       super(const WatchPartyState());

  final WatchPartyClient _client;
  final WatchPartyDiagnosticsSink? diagnostics;
  final WatchPartyIdentityRetryDelay _identityRetryDelay;
  Timer? _pollTimer;
  StreamSubscription<WatchPartyPlaybackSample>? _playbackSubscription;
  WatchPartyPlaybackPort? _playbackPort;
  WatchPartyPlaybackPort? _pendingPlaybackPort;
  WatchPartyPlaybackSample? _lastSample;
  WatchPartyRole? _playbackAttachedRole;
  String? _hostGateMediaKey;
  bool _hostStartPending = false;
  bool _hostBrowsing = false;
  bool _hostGateCommandInFlight = false;
  DateTime? _lastPublishedAt;
  int _generation = 0;
  bool _publishing = false;
  bool _publishAgain = false;
  bool _resyncPublishPending = false;
  Completer<bool>? _resyncPublishCompleter;
  bool _guestReady = false;
  WatchPartySession? _guestReadySession;
  Future<void> _guestReadyTail = Future<void>.value();
  bool _guestReconciliationInFlight = false;
  bool _guestReconcileAgain = false;
  WatchPartySnapshot? _pendingGuestSnapshot;
  int _lastGuestCommandRevision = -1;
  int _lastGuestResyncRevision = -1;
  DateTime? _lastGuestCommandAt;
  int _playbackAttachmentGeneration = 0;
  final Map<int, Timer> _noticeTimers = <int, Timer>{};
  final Map<String, String?> _participantAvatars = <String, String?>{};
  int _lastEventSequence = 0;
  int _localNoticeSequence = 1 << 30;
  bool _membershipActionInFlight = false;
  bool _identityRefreshInFlight = false;
  ({WatchPartyPublicIdentity? identity})? _pendingPublicIdentityUpdate;
  String? _pendingGuestSourceKey;
  int _pendingGuestSourceAfterAttachmentGeneration = -1;
  bool _pendingGuestAllowsDifferentSource = false;
  String? _acceptedGuestSourceKey;
  int _acceptedGuestSourceAttachmentGeneration = -1;
  bool _acceptedGuestAllowsDifferentSource = false;
  int _consecutivePollFailures = 0;
  bool _disposed = false;
  bool _previewPublishing = false;
  bool _previewUnsupported = false;

  /// Browsing metadata has its own serialized endpoint, never the player queue.
  Future<void> previewShow(WatchPartyMedia media) async {
    if (_disposed || !state.isHost) return;
    final preview = media.asCatalogPreview();
    if (preview == null || state.browsingMedia == preview) return;
    state = state.copyWith(browsingMedia: preview);
    await _publishShowPreview();
  }

  Future<void> _publishShowPreview() async {
    if (_previewPublishing || _disposed || _previewUnsupported) return;
    _previewPublishing = true;
    try {
      while (!_disposed && !_previewUnsupported) {
        final session = state.session;
        final preview = state.browsingMedia;
        final generation = _generation;
        if (session == null ||
            !state.isHost ||
            preview == null ||
            state.snapshot?.previewMedia == preview ||
            state.snapshot?.media != null ||
            (!_hostBrowsing &&
                (_playbackPort != null || _pendingPlaybackPort != null))) {
          break;
        }
        try {
          final snapshot = await _client.updatePreview(
            session: session,
            media: preview,
          );
          if (_disposed ||
              generation != _generation ||
              state.session != session ||
              !state.isHost ||
              (!_hostBrowsing &&
                  (_playbackPort != null || _pendingPlaybackPort != null))) {
            break;
          }
          if (!_watchPartySnapshotIsOlder(snapshot, state.snapshot)) {
            state = state.copyWith(snapshot: snapshot);
          }
          if (state.browsingMedia == preview) break;
        } on WatchPartyClientException catch (error) {
          if (_disposed ||
              generation != _generation ||
              state.session != session) {
            break;
          }
          _previewUnsupported =
              error.code == 'not_found' || error.code == 'method_not_allowed';
          if (_previewUnsupported) {
            state = state.copyWith(
              message:
                  'Update the Watch Party server to share show previews with guests.',
            );
          }
          _recordDiagnostics('Watch Party show preview could not be shared', {
            'event': 'show_preview_failed',
            ...error.diagnosticDetails,
          });
          // A normal poll retries transient failures or a just-finished player
          // exit. Old servers are not hammered, and the room stays connected.
          break;
        }
      }
    } finally {
      _previewPublishing = false;
    }
  }

  Future<bool> create() async {
    if (_disposed || state.isBusy) return false;
    final generation = ++_generation;
    final previousSession = _disconnectLocally();
    state = const WatchPartyState(connection: WatchPartyConnection.connecting);
    await _sendLeaveBestEffort(previousSession);
    if (_disposed || generation != _generation) return false;
    var requestStep = 'create';
    try {
      final requestedIdentity = _client.publicIdentity;
      final created = await _client.create();
      if (generation != _generation) return false;
      requestStep = 'read_room';
      final snapshot = await _client.snapshot(created.session);
      if (generation != _generation) return false;
      state = state.copyWith(
        connection: WatchPartyConnection.connected,
        session: created.session,
        snapshot: snapshot,
        message: 'Room created. Share the code, then start an episode.',
      );
      _seedMembershipEvents(snapshot);
      _recordDiagnostics('Watch Party room created', {
        'event': 'room_created',
        'role': 'host',
        'participant_count': snapshot.participantCount,
      });
      final currentIdentity = _client.publicIdentity;
      if (!_samePublicIdentity(requestedIdentity, currentIdentity)) {
        unawaited(refreshPublicIdentity(currentIdentity));
      }
      _schedulePoll(generation, immediate: false);
      if (_lastSample != null) unawaited(_publishHostSample(force: true));
      return true;
    } on WatchPartyClientException catch (error) {
      _recordDiagnostics('Watch Party room creation failed', {
        'event': 'room_create_failed',
        'operation': 'room_create',
        'step': requestStep,
        'status': 'failed',
        ...error.diagnosticDetails,
      });
      if (generation == _generation) {
        state = WatchPartyState(message: watchPartyFriendlyError(error));
      }
      return false;
    }
  }

  Future<bool> join(String code) async {
    if (_disposed || state.isBusy) return false;
    final normalizedCode = normalizeWatchPartyCode(code);
    if (normalizedCode == null) {
      state = state.copyWith(
        message: watchPartyFriendlyError(
          const WatchPartyClientException('invalid_room_code'),
        ),
      );
      return false;
    }
    final generation = ++_generation;
    final previousSession = _disconnectLocally();
    state = const WatchPartyState(connection: WatchPartyConnection.connecting);
    await _sendLeaveBestEffort(previousSession);
    if (_disposed || generation != _generation) return false;
    try {
      final requestedIdentity = _client.publicIdentity;
      final joined = await _client.join(normalizedCode);
      if (generation != _generation) return false;
      state = state.copyWith(
        connection: WatchPartyConnection.connected,
        session: joined.session,
        snapshot: joined.snapshot,
        message: joined.snapshot.media == null
            ? 'Joined. Waiting for the host to choose an episode.'
            : 'Joined. Open the host episode when you are ready.',
      );
      _seedMembershipEvents(joined.snapshot);
      _recordDiagnostics('Watch Party room joined', {
        'event': 'room_joined',
        'role': 'guest',
        'participant_count': joined.snapshot.participantCount,
        'host_media_available': joined.snapshot.media != null,
      });
      final currentIdentity = _client.publicIdentity;
      if (!_samePublicIdentity(requestedIdentity, currentIdentity)) {
        unawaited(refreshPublicIdentity(currentIdentity));
      }
      _schedulePoll(generation, immediate: false);
      if (_playbackPort case final port?) {
        final sample = _lastSample;
        unawaited(
          _setGuestReady(
            sample?.ready == true &&
                _guestSampleMatchesRemoteMedia(
                  sample!.media,
                  joined.snapshot.media,
                  attachmentGeneration: _playbackAttachmentGeneration,
                  acceptedSourceKey: _acceptedGuestSourceKey,
                  acceptedSourceAttachmentGeneration:
                      _acceptedGuestSourceAttachmentGeneration,
                  acceptedAllowsDifferentSource:
                      _acceptedGuestAllowsDifferentSource,
                ),
            sessionOverride: joined.session,
            attachmentGeneration: _playbackAttachmentGeneration,
            attachmentPort: port,
          ),
        );
      }
      return true;
    } on WatchPartyClientException catch (error) {
      _recordDiagnostics('Watch Party room join failed', {
        'event': 'room_join_failed',
        'operation': 'room_join',
        'status': 'failed',
        ...error.diagnosticDetails,
      });
      if (generation == _generation) {
        state = WatchPartyState(message: watchPartyFriendlyError(error));
      }
      return false;
    }
  }

  Future<void> leave() async {
    if (_disposed) return;
    final departureGeneration = ++_generation;
    final previousSession = _disconnectLocally();
    state = const WatchPartyState(message: 'You left the Watch Party.');
    _recordDiagnostics('Watch Party room left', {'event': 'room_left'});
    await _sendLeaveBestEffort(previousSession);
    if (_disposed || departureGeneration != _generation) return;
  }

  /// Refreshes the room roster when a tracker profile finishes loading after
  /// room entry, or clears it when that profile is removed. Failures are
  /// deliberately non-fatal: playback and polling remain connected, and a
  /// later identity change can retry the refresh.
  Future<void> refreshPublicIdentity(WatchPartyPublicIdentity? identity) async {
    if (_disposed) return;
    _pendingPublicIdentityUpdate = (identity: identity);
    if (_identityRefreshInFlight) return;
    _identityRefreshInFlight = true;
    try {
      while (!_disposed) {
        final pendingUpdate = _pendingPublicIdentityUpdate;
        if (pendingUpdate == null) break;
        _pendingPublicIdentityUpdate = null;
        final pending = pendingUpdate.identity;
        final session = state.session;
        final generation = _generation;
        if (session == null) continue;
        var attempts = 0;
        while (_identityRefreshContextIsCurrent(session, generation)) {
          attempts += 1;
          try {
            final snapshot = await _client.updatePublicIdentity(
              session: session,
              identity: pending,
            );
            if (!_identityRefreshContextIsCurrent(session, generation)) break;
            await _acceptPolledSnapshot(session, snapshot);
            _recordDiagnostics('Watch Party public identity refreshed', {
              'event': 'public_identity_refreshed',
              'role': session.role.name,
              'avatar_shared': pending?.avatarUrl != null,
              'attempt_count': attempts,
            });
            break;
          } on WatchPartyClientException catch (error) {
            if (!_identityRefreshContextIsCurrent(session, generation)) break;
            final replacementQueued = _pendingPublicIdentityUpdate != null;
            final retryIndex = attempts - 1;
            final canRetry =
                !replacementQueued &&
                _publicIdentityRefreshIsTransient(error) &&
                retryIndex < _watchPartyIdentityRetryDelays.length;
            if (!canRetry) {
              // Old brokers return a permanent 404/405 for this append-only
              // operation. Do not disconnect the room or retry those errors.
              if (!replacementQueued) {
                _recordDiagnostics(
                  'Watch Party public identity refresh failed',
                  {
                    'event': 'public_identity_refresh_failed',
                    'role': session.role.name,
                    'avatar_shared': pending?.avatarUrl != null,
                    'operation': 'public_identity_refresh',
                    'status': 'failed',
                    ...error.diagnosticDetails,
                    'attempt_count': attempts,
                    'attempt': attempts,
                  },
                );
              }
              break;
            }
            await _identityRetryDelay(
              _watchPartyIdentityRetryDelays[retryIndex],
            );
            if (!_identityRefreshContextIsCurrent(session, generation) ||
                _pendingPublicIdentityUpdate != null) {
              break;
            }
          }
        }
      }
    } finally {
      _identityRefreshInFlight = false;
    }
  }

  bool _identityRefreshContextIsCurrent(
    WatchPartySession session,
    int generation,
  ) =>
      !_disposed &&
      generation == _generation &&
      state.session?.token == session.token;

  Future<bool> transferHost(WatchPartyParticipant participant) =>
      _runMembershipAction(participant, transfer: true);

  Future<bool> kick(WatchPartyParticipant participant) =>
      _runMembershipAction(participant, transfer: false);

  Future<bool> _runMembershipAction(
    WatchPartyParticipant participant, {
    required bool transfer,
  }) async {
    final session = state.session;
    final snapshot = state.snapshot;
    final participantId = participant.participantId;
    if (_membershipActionInFlight ||
        session == null ||
        session.role != WatchPartyRole.host ||
        snapshot == null ||
        participant.role != WatchPartyRole.guest ||
        participantId == null) {
      return false;
    }
    _membershipActionInFlight = true;
    state = state.copyWith(membershipActionInFlight: true, message: null);
    try {
      final updated = transfer
          ? await _client.transferHost(
              session: session,
              participantId: participantId,
              baseRosterRevision: snapshot.rosterRevision,
            )
          : await _client.kick(
              session: session,
              participantId: participantId,
              baseRosterRevision: snapshot.rosterRevision,
            );
      if (_disposed || state.session != session) return false;
      await _acceptPolledSnapshot(session, updated);
      if (!_disposed && state.session?.token == session.token) {
        state = state.copyWith(
          message: transfer
              ? 'Host controls transferred to ${participant.displayName}.'
              : '${participant.displayName} was removed from the room.',
        );
      }
      return true;
    } on WatchPartyClientException catch (error) {
      _recordDiagnostics('Watch Party participant action failed', {
        'operation': transfer ? 'transfer_host' : 'kick_participant',
        'status': 'failed',
        ...error.diagnosticDetails,
      });
      if (!_disposed && state.session == session) {
        if (error.code == 'stale_roster' ||
            error.code == 'participant_not_found') {
          _schedulePoll(_generation, immediate: true);
        }
        state = state.copyWith(message: watchPartyFriendlyError(error));
      }
      return false;
    } finally {
      _membershipActionInFlight = false;
      if (!_disposed && state.session != null) {
        state = state.copyWith(membershipActionInFlight: false);
      }
    }
  }

  Future<void> attachPlayback({
    required WatchPartyPlaybackPort port,
    required WatchPartyMedia media,
  }) async {
    if (_disposed) return;
    final attachmentGeneration = ++_playbackAttachmentGeneration;
    _hostBrowsing = false;
    _pendingPlaybackPort = port;
    final previousSubscription = _playbackSubscription;
    _playbackSubscription = null;
    _playbackPort = null;
    await previousSubscription?.cancel();
    if (_disposed || attachmentGeneration != _playbackAttachmentGeneration) {
      if (identical(_pendingPlaybackPort, port)) {
        _pendingPlaybackPort = null;
      }
      return;
    }
    _pendingPlaybackPort = null;
    _playbackPort = port;
    _playbackAttachedRole = state.session?.role;
    _lastSample = null;
    _hostGateMediaKey = null;
    _hostStartPending = state.isHost;
    _resetGuestReconciliation();
    _acceptedGuestSourceKey = null;
    _acceptedGuestSourceAttachmentGeneration = -1;
    _acceptedGuestAllowsDifferentSource = false;
    _acceptPendingGuestSourceForAttachment(attachmentGeneration);
    state = state.copyWith(
      attachedMedia: media,
      browsingMedia: null,
      syncFeedback: WatchPartySyncFeedback.waitingForStream,
      timelineMismatch: false,
      timelineCompatibility: WatchPartyTimelineCompatibility.unverified,
      guestSyncOffset: Duration.zero,
    );
    _playbackSubscription = port.snapshots.listen((sample) {
      _lastSample = sample;
      if (state.attachedMedia != sample.media) {
        state = state.copyWith(attachedMedia: sample.media);
      }
      if (state.isHost) {
        _syncHostStartGate(allowStart: false);
        unawaited(_publishHostSample(force: false));
      } else if (state.session case final session?
          when session.role == WatchPartyRole.guest) {
        unawaited(
          _handleGuestPlaybackSample(
            session: session,
            port: port,
            attachmentGeneration: attachmentGeneration,
            sample: sample,
          ),
        );
      }
    });
    if (state.session case final session?
        when session.role == WatchPartyRole.guest) {
      await _setGuestReady(
        false,
        sessionOverride: session,
        attachmentGeneration: attachmentGeneration,
        attachmentPort: port,
        force: true,
      );
    }
  }

  Future<void> _handleGuestPlaybackSample({
    required WatchPartySession session,
    required WatchPartyPlaybackPort port,
    required int attachmentGeneration,
    required WatchPartyPlaybackSample sample,
  }) async {
    final observedSnapshot = state.snapshot;
    final readyForObservedMedia =
        sample.ready &&
        _guestSampleMatchesRemoteMedia(
          sample.media,
          observedSnapshot?.media,
          attachmentGeneration: attachmentGeneration,
          acceptedSourceKey: _acceptedGuestSourceKey,
          acceptedSourceAttachmentGeneration:
              _acceptedGuestSourceAttachmentGeneration,
          acceptedAllowsDifferentSource: _acceptedGuestAllowsDifferentSource,
        );
    await _setGuestReady(
      readyForObservedMedia,
      sessionOverride: session,
      attachmentGeneration: attachmentGeneration,
      attachmentPort: port,
    );
    if (_disposed ||
        attachmentGeneration != _playbackAttachmentGeneration ||
        !identical(_playbackPort, port) ||
        state.session != session) {
      return;
    }
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    if (readyForObservedMedia &&
        !_guestSampleMatchesRemoteMedia(
          sample.media,
          snapshot.media,
          attachmentGeneration: attachmentGeneration,
          acceptedSourceKey: _acceptedGuestSourceKey,
          acceptedSourceAttachmentGeneration:
              _acceptedGuestSourceAttachmentGeneration,
          acceptedAllowsDifferentSource: _acceptedGuestAllowsDifferentSource,
        )) {
      await _setGuestReady(
        false,
        sessionOverride: session,
        attachmentGeneration: attachmentGeneration,
        attachmentPort: port,
        force: true,
      );
      return;
    }
    await _applyGuestSnapshot(snapshot);
  }

  /// Publishes a paused, empty target when the host confirms leaving playback.
  /// This shares the normal publish queue, so a late playing sample cannot
  /// resurrect the old episode. Network requests never block decoder teardown.
  /// Engine switches and automatic next episodes do not call this operation.
  void hostStartedBrowsing(WatchPartyPlaybackPort port) {
    if (_disposed ||
        !state.isHost ||
        _hostBrowsing ||
        (!identical(_playbackPort, port) &&
            !identical(_pendingPlaybackPort, port))) {
      return;
    }
    _hostBrowsing = true;
    _hostStartPending = false;
    _recordDiagnostics('Watch Party host is browsing', {
      'event': 'host_browsing',
    });
    unawaited(_publishHostSample(force: true));
  }

  Future<void> detachPlayback(WatchPartyPlaybackPort port) async {
    if (_disposed) return;
    final activeAttachment = identical(_playbackPort, port);
    final pendingAttachment = identical(_pendingPlaybackPort, port);
    if (!activeAttachment && !pendingAttachment) return;
    final attachmentGeneration = ++_playbackAttachmentGeneration;
    if (pendingAttachment) _pendingPlaybackPort = null;
    final subscription = activeAttachment ? _playbackSubscription : null;
    _playbackSubscription = null;
    _playbackPort = null;
    _lastSample = null;
    _playbackAttachedRole = null;
    _hostGateMediaKey = null;
    _hostStartPending = false;
    _acceptedGuestSourceKey = null;
    _acceptedGuestSourceAttachmentGeneration = -1;
    _acceptedGuestAllowsDifferentSource = false;
    _resetGuestReconciliation();
    final session = state.session;
    final readyFuture = session?.role == WatchPartyRole.guest
        ? _setGuestReady(
            false,
            sessionOverride: session,
            force: true,
            allowAfterDispose: true,
          )
        : Future<void>.value();
    final cancellation = subscription?.cancel() ?? Future<void>.value();
    // Player routes detach from State.dispose. Notify listeners in a microtask
    // so Riverpod is never mutated while Flutter unmounts the tree, without
    // leaving a zero-duration Timer behind in widget tests.
    await Future<void>.value();
    if (!_disposed &&
        attachmentGeneration == _playbackAttachmentGeneration &&
        _playbackPort == null &&
        _pendingPlaybackPort == null) {
      state = state.copyWith(
        attachedMedia: null,
        syncFeedback: WatchPartySyncFeedback.idle,
        timelineMismatch: false,
        timelineCompatibility: WatchPartyTimelineCompatibility.unverified,
        guestSyncOffset: Duration.zero,
      );
    }
    await cancellation;
    await readyFuture;
  }

  Future<void> setGuestReady(bool ready) => _setGuestReady(ready);

  void clearMessage() {
    if (state.message != null) state = state.copyWith(message: null);
  }

  Future<bool> resyncParty() async {
    if (_disposed ||
        state.session?.role != WatchPartyRole.host ||
        _lastSample?.ready != true) {
      return false;
    }
    final previousRevision = state.snapshot?.resyncRevision ?? 0;
    final completion = _resyncPublishCompleter ??= Completer<bool>();
    await _publishHostSample(force: true, forceResync: true);
    final succeeded = await completion.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => false,
    );
    if (identical(_resyncPublishCompleter, completion)) {
      if (!completion.isCompleted) completion.complete(false);
      _resyncPublishCompleter = null;
    }
    if (succeeded) {
      state = state.copyWith(message: 'Resync sent to everyone in the party.');
    }
    _recordDiagnostics('Watch Party host resync', {
      'event': 'host_resync',
      'status': succeeded ? 'sent' : 'not_sent',
      'resync_revision': state.snapshot?.resyncRevision ?? previousRevision,
    });
    return succeeded;
  }

  void adjustGuestSyncOffset(Duration delta) {
    if (_disposed || state.session?.role != WatchPartyRole.guest) return;
    final milliseconds = (state.guestSyncOffset + delta).inMilliseconds.clamp(
      -120000,
      120000,
    );
    final offset = Duration(milliseconds: milliseconds);
    state = state.copyWith(
      guestSyncOffset: offset,
      message: offset == Duration.zero
          ? 'Local sync adjustment reset.'
          : 'Local sync adjusted ${offset.isNegative ? 'earlier' : 'later'} '
                'by ${offset.abs().inSeconds} seconds.',
    );
    if (state.snapshot case final snapshot?) {
      unawaited(_applyGuestSnapshot(snapshot));
    }
  }

  void resetGuestSyncOffset() {
    if (state.guestSyncOffset == Duration.zero) return;
    adjustGuestSyncOffset(-state.guestSyncOffset);
  }

  void notifyDifferentSourceFallback({String? targetSourceKey}) {
    if (_disposed || state.session?.role != WatchPartyRole.guest) return;
    _prepareGuestSourceHandoff(targetSourceKey, allowsDifferentSource: true);
    _enqueueMembershipNotice(
      WatchPartyNotice(
        sequence: ++_localNoticeSequence,
        message:
            'The host’s exact stream is not available here. Using another local source.',
      ),
    );
  }

  /// Marks the next player attachment as the resolver-confirmed exact host
  /// source. This generation gate prevents the old same-episode player from
  /// becoming ready while still allowing harmless provider metadata
  /// differences around the same source fingerprint.
  void prepareExactSourceHandoff({required String targetSourceKey}) {
    if (_disposed || state.session?.role != WatchPartyRole.guest) return;
    _prepareGuestSourceHandoff(targetSourceKey, allowsDifferentSource: false);
  }

  void _prepareGuestSourceHandoff(
    String? targetSourceKey, {
    required bool allowsDifferentSource,
  }) {
    if (targetSourceKey == null ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(targetSourceKey)) {
      return;
    }
    // Acceptance applies only to the next player attachment. Merely showing
    // the fallback notice must never let the still-mounted old source report
    // itself ready after a same-episode host source change.
    _pendingGuestSourceKey = targetSourceKey;
    _pendingGuestSourceAfterAttachmentGeneration =
        _playbackAttachmentGeneration;
    _pendingGuestAllowsDifferentSource = allowsDifferentSource;
  }

  void _schedulePoll(int generation, {required bool immediate}) {
    _pollTimer?.cancel();
    final failureScale = 1 << _consecutivePollFailures.clamp(0, 3);
    _pollTimer = Timer(
      immediate ? Duration.zero : Duration(milliseconds: 1200 * failureScale),
      () {
        unawaited(_poll(generation));
      },
    );
  }

  Future<void> _poll(int generation) async {
    final session = state.session;
    if (session == null || generation != _generation) return;
    try {
      final snapshot = await _client.snapshot(session);
      if (generation != _generation) return;
      _consecutivePollFailures = 0;
      await _acceptPolledSnapshot(session, snapshot);
    } on WatchPartyClientException catch (error) {
      if (generation != _generation) return;
      _recordDiagnostics('Watch Party poll interrupted', {
        'operation': 'room_poll',
        'status': 'failed',
        ...error.diagnosticDetails,
        'retry_count': _consecutivePollFailures,
      });
      if (error.code == 'party_not_found' ||
          error.code == 'invalid_party_token' ||
          error.code == 'party_token_required' ||
          error.code == 'removed_from_party') {
        final message = watchPartyFriendlyError(error);
        final terminalGeneration = ++_generation;
        _disconnectLocally();
        if (_disposed || terminalGeneration != _generation) return;
        state = WatchPartyState(message: message);
        if (error.code == 'removed_from_party') {
          _enqueueMembershipNotice(
            WatchPartyNotice(
              sequence: ++_localNoticeSequence,
              message: message,
              eventType: WatchPartyEventType.kicked,
              displayName: 'You',
              actionText: 'were kicked from the party',
            ),
          );
        }
        return;
      }
      _consecutivePollFailures = (_consecutivePollFailures + 1).clamp(0, 3);
      state = state.copyWith(
        connection: WatchPartyConnection.reconnecting,
        message: watchPartyFriendlyError(error),
      );
    } finally {
      if (generation == _generation && state.session != null) {
        _schedulePoll(generation, immediate: false);
      }
    }
  }

  Future<void> _acceptPolledSnapshot(
    WatchPartySession requestedSession,
    WatchPartySnapshot snapshot,
  ) async {
    if (_disposed || state.session != requestedSession) return;
    final wasReconnecting =
        state.connection == WatchPartyConnection.reconnecting;
    final currentSnapshot = state.snapshot;
    if (_watchPartySnapshotIsOlder(snapshot, currentSnapshot)) {
      if (wasReconnecting) {
        state = state.copyWith(
          connection: WatchPartyConnection.connected,
          message: 'Watch Party reconnected.',
        );
      }
      return;
    }
    final roleChanged = requestedSession.role != snapshot.role;
    final nextSession = roleChanged
        ? requestedSession.withRole(snapshot.role)
        : requestedSession;
    if (roleChanged) {
      _hostBrowsing = false;
      _resetGuestReconciliation();
      _resetGuestSourceAcceptance();
      _guestReady = false;
      _guestReadySession = null;
      _lastPublishedAt = null;
      _playbackAttachedRole = snapshot.role;
      final sample = _lastSample;
      // Promotion must take over the existing player, not treat it as a new
      // solo-room startup. Demotion invalidates any pending host command.
      _hostGateMediaKey = snapshot.role == WatchPartyRole.host && sample != null
          ? _watchPartyHostGateMediaKey(sample.media)
          : null;
      // Do not autoplay on promotion: a guest seek may still be pending in
      // the native decoder. Host controls unlock immediately, but no new
      // play/pause command may overlap that previous guest command.
      _hostStartPending = false;
      _recordDiagnostics('Watch Party role changed', {
        'event': 'role_changed',
        'role': snapshot.role.name,
      });
    }
    state = state.copyWith(
      connection: WatchPartyConnection.connected,
      session: nextSession,
      snapshot: snapshot,
      browsingMedia: roleChanged ? null : state.browsingMedia,
      timelineMismatch: roleChanged ? false : state.timelineMismatch,
      timelineCompatibility: roleChanged
          ? WatchPartyTimelineCompatibility.unverified
          : state.timelineCompatibility,
      guestSyncOffset: roleChanged ? Duration.zero : state.guestSyncOffset,
      message: wasReconnecting ? 'Watch Party reconnected.' : state.message,
    );
    if (snapshot.role == WatchPartyRole.guest &&
        currentSnapshot?.media != snapshot.media) {
      _recordDiagnostics('Watch Party host media changed', {
        'event': 'guest_host_media_changed',
        'media_kind': snapshot.media?.kind ?? 'none',
        'has_catalog_target': snapshot.media?.isCatalogEpisode == true,
        'has_source_descriptor': snapshot.media?.sourceDescriptor != null,
      });
    }
    _ingestMembershipEvents(snapshot);
    if (snapshot.role == WatchPartyRole.guest &&
        currentSnapshot?.media != null &&
        snapshot.media == null) {
      _enqueueMembershipNotice(
        WatchPartyNotice(
          sequence: ++_localNoticeSequence,
          message: 'The host is browsing for a new show. Playback is paused.',
        ),
      );
    }
    if (snapshot.role == WatchPartyRole.host) _syncHostStartGate();
    if (snapshot.role == WatchPartyRole.host &&
        snapshot.media == null &&
        state.browsingMedia != null) {
      unawaited(_publishShowPreview());
    }

    if (snapshot.role == WatchPartyRole.guest) {
      final port = _playbackPort;
      if (roleChanged && port != null) {
        final sample = _lastSample;
        await _setGuestReady(
          sample?.ready == true &&
              _guestSampleMatchesRemoteMedia(
                sample!.media,
                snapshot.media,
                attachmentGeneration: _playbackAttachmentGeneration,
                acceptedSourceKey: _acceptedGuestSourceKey,
                acceptedSourceAttachmentGeneration:
                    _acceptedGuestSourceAttachmentGeneration,
                acceptedAllowsDifferentSource:
                    _acceptedGuestAllowsDifferentSource,
              ),
          sessionOverride: nextSession,
          attachmentGeneration: _playbackAttachmentGeneration,
          attachmentPort: port,
          force: true,
        );
      }
      // Room liveness must never depend on a native player command finishing.
      // A decoder or Surface transition can leave seek/play/pause pending; the
      // next poll still needs to observe host recovery and release guest-only
      // controls. Guest reconciliation owns its own serialized queue.
      unawaited(_applyGuestSnapshot(snapshot));
    } else if ((_lastSample != null || _hostBrowsing) &&
        ((_hostBrowsing && snapshot.media != null) ||
            _resyncPublishPending ||
            roleChanged ||
            DateTime.now().toUtc().difference(
                  _lastPublishedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                ) >=
                const Duration(milliseconds: 2200))) {
      await _publishHostSample(force: true);
    }
  }

  Future<void> _publishHostSample({
    required bool force,
    bool forceResync = false,
  }) async {
    if (_disposed) return;
    final session = state.session;
    final sample = _lastSample;
    final browsing = _hostBrowsing;
    if (session == null ||
        session.role != WatchPartyRole.host ||
        (!browsing && (sample == null || !sample.ready))) {
      return;
    }
    final media = browsing ? null : sample!.media;
    final playing = !browsing && sample!.playing;
    final last = _lastPublishedAt;
    final now = DateTime.now().toUtc();
    final currentSnapshot = state.snapshot;
    final previousResyncRevision = currentSnapshot?.resyncRevision ?? 0;
    final immediateChange =
        currentSnapshot == null ||
        currentSnapshot.media != media ||
        currentSnapshot.playing != playing ||
        (currentSnapshot.expectedPositionAt(now) -
                    (browsing ? Duration.zero : sample!.position))
                .abs() >
            const Duration(seconds: 3);
    final publishingNewMedia = !browsing && currentSnapshot?.media != media;
    if (!force &&
        !immediateChange &&
        last != null &&
        now.difference(last) < const Duration(milliseconds: 2200)) {
      return;
    }
    if (_publishing) {
      _publishAgain = true;
      _resyncPublishPending = _resyncPublishPending || forceResync;
      return;
    }
    _publishing = true;
    final requestResync = forceResync || _resyncPublishPending;
    _resyncPublishPending = false;
    try {
      final elapsed = playing
          ? now.difference(sample.sampledAt)
          : Duration.zero;
      final position = browsing
          ? Duration.zero
          : (sample?.position ?? Duration.zero) + elapsed;
      final duration = sample?.duration ?? Duration.zero;
      final snapshot = await _client.updateState(
        session: session,
        baseRevision: state.snapshot?.revision ?? 0,
        media: media,
        playing: playing,
        position: !browsing && position > duration && duration > Duration.zero
            ? duration
            : position,
        forceResync: requestResync,
      );
      if (!_disposed &&
          state.session == session &&
          !_watchPartySnapshotIsOlder(snapshot, state.snapshot)) {
        _lastPublishedAt = now;
        state = state.copyWith(
          connection: WatchPartyConnection.connected,
          snapshot: snapshot,
          timelineMismatch: false,
          timelineCompatibility: WatchPartyTimelineCompatibility.exact,
        );
        _syncHostStartGate();
        if (publishingNewMedia) {
          _recordDiagnostics('Watch Party host media published', {
            'event': 'host_media_published',
            'media_kind': media!.kind,
            'has_catalog_target': media.isCatalogEpisode,
            'has_source_descriptor': media.sourceDescriptor != null,
          });
        }
        if (requestResync) {
          _completeResyncPublish(
            snapshot.resyncRevision > previousResyncRevision,
          );
        }
      }
    } on WatchPartyClientException catch (error) {
      _recordDiagnostics('Watch Party host media publish failed', {
        'event': 'host_media_publish_failed',
        'operation': 'host_media_publish',
        'status': 'failed',
        ...error.diagnosticDetails,
        'new_media': publishingNewMedia,
      });
      if (error.code == 'stale_revision' || error.code == 'host_required') {
        _schedulePoll(_generation, immediate: true);
      }
      if (requestResync &&
          (error.code == 'stale_revision' ||
              error.code == 'timeout' ||
              error.code == 'network_unavailable' ||
              error.code == 'rate_limited')) {
        _resyncPublishPending = true;
        // Do not immediately replay the same stale revision or hammer a
        // temporarily unavailable broker. The poll refreshes the revision and
        // then `_acceptPolledSnapshot` retries the pending resync once.
        _publishAgain = false;
        if (error.code != 'stale_revision') {
          _schedulePoll(_generation, immediate: false);
        }
      } else if (requestResync) {
        _completeResyncPublish(false);
      }
      if (!_disposed && state.session == session) {
        final reconnecting =
            error.code == 'timeout' ||
            error.code == 'network_unavailable' ||
            error.code == 'rate_limited';
        state = state.copyWith(
          connection: reconnecting
              ? WatchPartyConnection.reconnecting
              : state.connection,
          message: watchPartyFriendlyError(error),
        );
      }
    } finally {
      _publishing = false;
      if (_publishAgain && !_disposed) {
        _publishAgain = false;
        final pendingResync = _resyncPublishPending;
        _resyncPublishPending = false;
        unawaited(_publishHostSample(force: true, forceResync: pendingResync));
      }
    }
  }

  /// A room being joined is not enough: each connected guest must finish
  /// opening the current media before the host starts its clock. This also
  /// pauses an already-running host when another guest joins mid-session.
  /// With no guests, only the local player and published media need to be ready.
  void _syncHostStartGate({bool allowStart = true}) {
    final port = _playbackPort;
    final sample = _lastSample;
    if (_disposed ||
        !state.isHost ||
        _hostBrowsing ||
        _playbackAttachedRole != WatchPartyRole.host ||
        _guestReconciliationInFlight ||
        port == null ||
        sample == null) {
      return;
    }
    final mediaKey = _watchPartyHostGateMediaKey(sample.media);
    if (mediaKey != _hostGateMediaKey) {
      _hostGateMediaKey = mediaKey;
      _hostStartPending = true;
    }
    final snapshot = state.snapshot;
    final everyoneReady =
        state.connection == WatchPartyConnection.connected &&
        snapshot?.media != null &&
        _watchPartyHostGateMediaKey(snapshot!.media!) == mediaKey &&
        watchPartyAllGuestsReady(
          participantCount: snapshot.participantCount,
          readyCount: snapshot.readyCount,
        );
    if (!everyoneReady) {
      if (sample.playing) {
        _hostStartPending = true;
        _runHostGateCommand(port: port, mediaKey: mediaKey, play: false);
      }
      return;
    }
    if (allowStart && sample.ready && _hostStartPending) {
      _runHostGateCommand(port: port, mediaKey: mediaKey, play: true);
    }
  }

  void _runHostGateCommand({
    required WatchPartyPlaybackPort port,
    required String mediaKey,
    required bool play,
  }) {
    if (_hostGateCommandInFlight) return;
    final controllerGeneration = _generation;
    final attachmentGeneration = _playbackAttachmentGeneration;
    final session = state.session;
    _hostGateCommandInFlight = true;
    unawaited(() async {
      try {
        if (play) {
          await port.play();
          if (!_disposed &&
              state.isHost &&
              state.session == session &&
              controllerGeneration == _generation &&
              attachmentGeneration == _playbackAttachmentGeneration &&
              identical(_playbackPort, port) &&
              _hostGateMediaKey == mediaKey) {
            _hostStartPending = false;
          }
        } else {
          await port.pause();
        }
        _recordDiagnostics('Watch Party host start gate', {
          'event': play ? 'all_guests_ready_start' : 'waiting_for_guests_pause',
          'state': <Map<String, Object>>[
            {
              'kind': 'connected_viewers',
              'count': state.snapshot?.participantCount ?? 0,
            },
            {'kind': 'ready_viewers', 'count': state.snapshot?.readyCount ?? 0},
          ],
        });
      } catch (_) {
        // A player handoff may replace this port while the command is in
        // flight. The next player sample or room poll retries safely.
      } finally {
        _hostGateCommandInFlight = false;
      }
    }());
  }

  Future<void> _applyGuestSnapshot(WatchPartySnapshot snapshot) async {
    final pending = _pendingGuestSnapshot;
    if (pending == null || snapshot.revision >= pending.revision) {
      _pendingGuestSnapshot = snapshot;
    }
    if (_guestReconciliationInFlight) {
      _guestReconcileAgain = true;
      return;
    }
    _guestReconciliationInFlight = true;
    try {
      do {
        _guestReconcileAgain = false;
        final latest = _pendingGuestSnapshot;
        _pendingGuestSnapshot = null;
        if (latest != null) await _reconcileGuestSnapshot(latest);
      } while (_guestReconcileAgain || _pendingGuestSnapshot != null);
    } finally {
      _guestReconciliationInFlight = false;
    }
  }

  Future<void> _reconcileGuestSnapshot(WatchPartySnapshot snapshot) async {
    final port = _playbackPort;
    final attachmentGeneration = _playbackAttachmentGeneration;
    final controllerGeneration = _generation;
    final sample = _lastSample;
    final remoteMedia = snapshot.media;
    if (port == null ||
        _hostGateCommandInFlight ||
        sample == null ||
        !_guestCommandContextIsCurrent(
          snapshot: snapshot,
          port: port,
          attachmentGeneration: attachmentGeneration,
          controllerGeneration: controllerGeneration,
        )) {
      return;
    }
    if (remoteMedia == null) {
      _setSyncFeedback(WatchPartySyncFeedback.idle);
      // The host cleared the room target to browse. Keep the viewer on their
      // current frame; do not seek to zero or require a ready/matching source.
      if (!sample.playing) return;
      if (snapshot.revision == _lastGuestCommandRevision &&
          DateTime.now().toUtc().difference(
                _lastGuestCommandAt ?? DateTime.fromMillisecondsSinceEpoch(0),
              ) <
              const Duration(milliseconds: 650)) {
        return;
      }
      try {
        await port.pause();
      } catch (_) {
        _recordDiagnostics('Watch Party browsing pause failed', {
          'event': 'guest_browsing_pause_failed',
          'reason': 'player_error',
          'revision': snapshot.revision,
        });
      }
      if (_guestCommandContextIsCurrent(
        snapshot: snapshot,
        port: port,
        attachmentGeneration: attachmentGeneration,
        controllerGeneration: controllerGeneration,
      )) {
        _lastGuestCommandRevision = snapshot.revision;
        _lastGuestCommandAt = DateTime.now().toUtc();
      }
      return;
    }
    // A website host intentionally has no app catalog/source capability, so
    // it publishes `private`. Let that timeline control only the media the
    // guest explicitly opened and marked ready. The warning below makes the
    // unverifiable identity/coarse-sync tradeoff visible.
    final remotePrivateTimeline = remoteMedia.kind == 'private';
    final sameEpisode =
        remotePrivateTimeline ||
        (sample.media.kind == remoteMedia.kind &&
            sample.media.anilistId == remoteMedia.anilistId &&
            sample.media.episode == remoteMedia.episode);
    if (!sameEpisode) {
      _setSyncFeedback(WatchPartySyncFeedback.waitingForStream);
      return;
    }
    final remotePrivateTimelineUnverified =
        remotePrivateTimeline &&
        (sample.media.kind != 'private' ||
            sample.media.timelineFingerprint == null ||
            remoteMedia.timelineFingerprint == null);
    final exactFingerprint =
        !remotePrivateTimelineUnverified &&
        sample.media.timelineFingerprint != null &&
        sample.media.timelineFingerprint == remoteMedia.timelineFingerprint &&
        !_watchPartySourceFingerprintsConflict(
          sample.media.sourceDescriptor,
          remoteMedia.sourceDescriptor,
        );
    final hostPosition = snapshot.expectedPositionAt(DateTime.now().toUtc());
    final timelineMapping = mapWatchPartyTimeline(
      hostPosition: hostPosition,
      host: remoteMedia.timelineProfile,
      guest: sample.media.timelineProfile,
      exactFingerprint: exactFingerprint,
      guestOffset: state.guestSyncOffset,
    );
    final compatibility = remotePrivateTimelineUnverified
        ? WatchPartyTimelineCompatibility.unverified
        : timelineMapping.compatibility;
    final timelineMismatch =
        compatibility == WatchPartyTimelineCompatibility.differentCut ||
        compatibility == WatchPartyTimelineCompatibility.unverified;
    if (timelineMismatch != state.timelineMismatch ||
        compatibility != state.timelineCompatibility) {
      final driftMilliseconds = (sample.position - timelineMapping.position)
          .abs()
          .inMilliseconds
          .clamp(0, 24 * 60 * 60 * 1000);
      state = state.copyWith(
        timelineMismatch: timelineMismatch,
        timelineCompatibility: compatibility,
        message: switch (compatibility) {
          WatchPartyTimelineCompatibility.adjusted =>
            'Different source detected. Watch Party aligned its timeline.',
          WatchPartyTimelineCompatibility.differentCut =>
            'This source uses a different cut. Choose the host source or adjust sync.',
          WatchPartyTimelineCompatibility.unverified =>
            'Source timing could not be verified. Make sure you opened the same episode as the host.',
          _ => state.message,
        },
      );
      _recordDiagnostics('Watch Party timeline checked', {
        'event': 'timeline_checked',
        'compatibility': compatibility.name,
        'same_episode': sameEpisode,
        'exact_source': exactFingerprint,
        'timeline_mapping_used': timelineMapping.usedTimelineMapping,
        'drift_ms': driftMilliseconds,
        'host_resync_revision': snapshot.resyncRevision,
      });
    }
    if (!sample.ready ||
        !_guestSampleMatchesRemoteMedia(
          sample.media,
          remoteMedia,
          attachmentGeneration: attachmentGeneration,
          acceptedSourceKey: _acceptedGuestSourceKey,
          acceptedSourceAttachmentGeneration:
              _acceptedGuestSourceAttachmentGeneration,
          acceptedAllowsDifferentSource: _acceptedGuestAllowsDifferentSource,
        )) {
      _setSyncFeedback(WatchPartySyncFeedback.waitingForStream);
      return;
    }
    final target = timelineMapping.position;
    final forceResync = snapshot.resyncRevision > _lastGuestResyncRevision;
    final commandCooldownActive =
        !forceResync &&
        snapshot.revision == _lastGuestCommandRevision &&
        DateTime.now().toUtc().difference(
              _lastGuestCommandAt ?? DateTime.fromMillisecondsSinceEpoch(0),
            ) <
            const Duration(milliseconds: 650);
    if (commandCooldownActive) return;
    var issuedCommand = false;
    try {
      final seekThreshold = forceResync
          ? const Duration(milliseconds: 150)
          : timelineMapping.usedTimelineMapping
          ? const Duration(milliseconds: 900)
          : timelineMismatch
          ? const Duration(seconds: 2)
          : const Duration(milliseconds: 1250);
      if ((sample.position - target).abs() > seekThreshold) {
        if (!_guestCommandContextIsCurrent(
          snapshot: snapshot,
          port: port,
          attachmentGeneration: attachmentGeneration,
          controllerGeneration: controllerGeneration,
        )) {
          return;
        }
        _setSyncFeedback(WatchPartySyncFeedback.correcting);
        await port.seekTo(target);
        issuedCommand = true;
        _recordDiagnostics('Watch Party guest timeline corrected', {
          'event': 'guest_seek_applied',
          'compatibility': compatibility.name,
          'forced_by_host': forceResync,
          'timeline_mapping_used': timelineMapping.usedTimelineMapping,
          'drift_ms': (sample.position - target).abs().inMilliseconds.clamp(
            0,
            24 * 60 * 60 * 1000,
          ),
        });
      }
      if (!_guestCommandContextIsCurrent(
        snapshot: snapshot,
        port: port,
        attachmentGeneration: attachmentGeneration,
        controllerGeneration: controllerGeneration,
      )) {
        return;
      }
      if (snapshot.playing != sample.playing) {
        _setSyncFeedback(WatchPartySyncFeedback.correcting);
        if (snapshot.playing) {
          await port.play();
        } else {
          await port.pause();
        }
        issuedCommand = true;
      }
    } catch (error) {
      if (_guestCommandContextIsCurrent(
        snapshot: snapshot,
        port: port,
        attachmentGeneration: attachmentGeneration,
        controllerGeneration: controllerGeneration,
      )) {
        _lastGuestCommandRevision = snapshot.revision;
        _lastGuestCommandAt = DateTime.now().toUtc();
        state = state.copyWith(
          message: 'Watch Party could not resync playback. Retrying shortly.',
          syncFeedback: WatchPartySyncFeedback.retrying,
        );
        _recordDiagnostics('Watch Party guest command failed', {
          'event': 'guest_command_failed',
          'reason': 'player_error',
          'revision': snapshot.revision,
        });
      }
      return;
    }
    if (issuedCommand &&
        _guestCommandContextIsCurrent(
          snapshot: snapshot,
          port: port,
          attachmentGeneration: attachmentGeneration,
          controllerGeneration: controllerGeneration,
        )) {
      _lastGuestCommandRevision = snapshot.revision;
      _lastGuestCommandAt = DateTime.now().toUtc();
    }
    if (_guestCommandContextIsCurrent(
      snapshot: snapshot,
      port: port,
      attachmentGeneration: attachmentGeneration,
      controllerGeneration: controllerGeneration,
    )) {
      _lastGuestResyncRevision = snapshot.resyncRevision;
      _setSyncFeedback(WatchPartySyncFeedback.following);
    }
  }

  void _setSyncFeedback(WatchPartySyncFeedback feedback) {
    if (_disposed || state.syncFeedback == feedback) return;
    state = state.copyWith(syncFeedback: feedback);
  }

  bool _guestCommandContextIsCurrent({
    required WatchPartySnapshot snapshot,
    required WatchPartyPlaybackPort port,
    required int attachmentGeneration,
    required int controllerGeneration,
  }) {
    final session = state.session;
    final currentSnapshot = state.snapshot;
    return !_disposed &&
        state.connection == WatchPartyConnection.connected &&
        controllerGeneration == _generation &&
        attachmentGeneration == _playbackAttachmentGeneration &&
        identical(_playbackPort, port) &&
        session?.role == WatchPartyRole.guest &&
        session?.roomCode == snapshot.roomCode &&
        currentSnapshot?.role == WatchPartyRole.guest &&
        currentSnapshot?.revision == snapshot.revision;
  }

  void _resetGuestReconciliation() {
    _guestReconcileAgain = false;
    _pendingGuestSnapshot = null;
    _lastGuestCommandRevision = -1;
    _lastGuestResyncRevision = -1;
    _lastGuestCommandAt = null;
  }

  void _recordDiagnostics(String message, Map<String, Object?> details) {
    final sink = diagnostics;
    if (sink == null) return;
    try {
      unawaited(sink(message, details).catchError((_) {}));
    } catch (_) {
      // Diagnostics must never interrupt room control or playback.
    }
  }

  void _completeResyncPublish(bool succeeded) {
    final completion = _resyncPublishCompleter;
    if (completion != null && !completion.isCompleted) {
      completion.complete(succeeded);
    }
  }

  void _acceptPendingGuestSourceForAttachment(int attachmentGeneration) {
    final pendingSourceKey = _pendingGuestSourceKey;
    if (pendingSourceKey == null ||
        attachmentGeneration <= _pendingGuestSourceAfterAttachmentGeneration) {
      return;
    }
    final remoteSourceKey = state.snapshot?.media?.sourceDescriptor?.sourceKey;
    final allowsDifferentSource = _pendingGuestAllowsDifferentSource;
    _pendingGuestSourceKey = null;
    _pendingGuestSourceAfterAttachmentGeneration = -1;
    _pendingGuestAllowsDifferentSource = false;
    if (remoteSourceKey != pendingSourceKey) return;
    _acceptedGuestSourceKey = pendingSourceKey;
    _acceptedGuestSourceAttachmentGeneration = attachmentGeneration;
    _acceptedGuestAllowsDifferentSource = allowsDifferentSource;
  }

  void _resetGuestSourceAcceptance() {
    _pendingGuestSourceKey = null;
    _pendingGuestSourceAfterAttachmentGeneration = -1;
    _pendingGuestAllowsDifferentSource = false;
    _acceptedGuestSourceKey = null;
    _acceptedGuestSourceAttachmentGeneration = -1;
    _acceptedGuestAllowsDifferentSource = false;
  }

  void _seedMembershipEvents(WatchPartySnapshot snapshot) {
    _clearMembershipNotices();
    _rememberParticipantAvatars(snapshot.participants);
    for (final event in snapshot.events) {
      if (event.sequence > _lastEventSequence) {
        _lastEventSequence = event.sequence;
      }
    }
  }

  void _ingestMembershipEvents(WatchPartySnapshot snapshot) {
    _rememberParticipantAvatars(snapshot.participants);
    final notices = <WatchPartyNotice>[];
    for (final event in snapshot.events) {
      if (event.sequence <= _lastEventSequence) continue;
      _lastEventSequence = event.sequence;
      final message = switch (event.type) {
        WatchPartyEventType.joined =>
          '${event.displayName} joined the Watch Party.',
        WatchPartyEventType.left =>
          '${event.displayName} left the Watch Party.',
        WatchPartyEventType.kicked =>
          '${event.displayName} was removed from the Watch Party.',
        WatchPartyEventType.hostTransferred =>
          'Host controls transferred to ${event.displayName}.',
      };
      final actionText = switch (event.type) {
        WatchPartyEventType.joined => 'joined the party',
        WatchPartyEventType.left => 'left the party',
        WatchPartyEventType.kicked => 'was kicked from the party',
        WatchPartyEventType.hostTransferred => 'is now the host',
      };
      notices.add(
        WatchPartyNotice(
          sequence: event.sequence,
          message: message,
          eventType: event.type,
          displayName: event.displayName,
          actionText: actionText,
          avatarUrl: _participantAvatars[event.displayName],
        ),
      );
    }
    _enqueueMembershipNotices(notices);
  }

  void _rememberParticipantAvatars(
    Iterable<WatchPartyParticipant> participants,
  ) {
    final counts = <String, int>{};
    final safeAvatars = <String, String?>{};
    for (final participant in participants.take(maximumWatchPartyRosterSize)) {
      final identity = WatchPartyPublicIdentity.tryCreate(
        displayName: participant.displayName,
        avatarUrl: participant.avatarUrl,
      );
      if (identity == null) continue;
      counts.update(
        identity.displayName,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
      safeAvatars[identity.displayName] = identity.avatarUrl;
    }
    for (final entry in counts.entries) {
      if (entry.value == 1) {
        // A currently present participant with no avatar must replace any
        // cached value for that name. Otherwise a later person reusing the
        // same display name could be shown with the previous person's PFP.
        _participantAvatars[entry.key] = safeAvatars[entry.key];
      } else {
        // Events contain only a public display name. Do not attach an avatar
        // when duplicate names make that association ambiguous.
        _participantAvatars.remove(entry.key);
      }
    }
    while (_participantAvatars.length > maximumWatchPartyRosterSize * 2) {
      _participantAvatars.remove(_participantAvatars.keys.first);
    }
  }

  void _enqueueMembershipNotice(WatchPartyNotice notice) =>
      _enqueueMembershipNotices(<WatchPartyNotice>[notice]);

  void _enqueueMembershipNotices(Iterable<WatchPartyNotice> incoming) {
    if (_disposed) return;
    final merged = <int, WatchPartyNotice>{
      for (final notice in state.notices) notice.sequence: notice,
    };
    final added = <WatchPartyNotice>[];
    for (final notice in incoming) {
      if (merged.containsKey(notice.sequence)) continue;
      merged[notice.sequence] = notice;
      added.add(notice);
    }
    if (added.isEmpty) return;

    state = state.copyWith(
      notices: List<WatchPartyNotice>.unmodifiable(merged.values),
    );
    for (final notice in added) {
      _noticeTimers.remove(notice.sequence)?.cancel();
      _noticeTimers[notice.sequence] = Timer(watchPartyNoticeLifetime, () {
        _removeMembershipNotice(notice.sequence);
      });
    }
  }

  void _removeMembershipNotice(int sequence) {
    _noticeTimers.remove(sequence)?.cancel();
    if (_disposed ||
        !state.notices.any((notice) => notice.sequence == sequence)) {
      return;
    }
    state = state.copyWith(
      notices: List<WatchPartyNotice>.unmodifiable(
        state.notices.where((notice) => notice.sequence != sequence),
      ),
    );
  }

  void _clearMembershipNotices() {
    for (final timer in _noticeTimers.values) {
      timer.cancel();
    }
    _noticeTimers.clear();
    _participantAvatars.clear();
    _lastEventSequence = 0;
    if (!_disposed && state.notices.isNotEmpty) {
      state = state.copyWith(notices: const <WatchPartyNotice>[]);
    }
  }

  Future<void> _setGuestReady(
    bool ready, {
    WatchPartySession? sessionOverride,
    int? attachmentGeneration,
    WatchPartyPlaybackPort? attachmentPort,
    bool force = false,
    bool allowAfterDispose = false,
  }) {
    if (_disposed && !allowAfterDispose) return Future<void>.value();
    final session = sessionOverride ?? state.session;
    if (session?.role != WatchPartyRole.guest) return Future<void>.value();
    final previous = _guestReadyTail;
    final operation = () async {
      try {
        await previous;
      } catch (_) {
        // A failed readiness request must not block later cleanup.
      }
      final attachmentGuarded = attachmentGeneration != null;
      if (ready &&
          (_disposed ||
              (attachmentGuarded &&
                  (attachmentGeneration != _playbackAttachmentGeneration ||
                      !identical(_playbackPort, attachmentPort))) ||
              (!_disposed && state.session != session))) {
        return;
      }
      if (_disposed && !allowAfterDispose) return;
      if (!force &&
          identical(_guestReadySession, session) &&
          _guestReady == ready) {
        return;
      }
      try {
        final snapshot = await _client.setReady(
          session: session!,
          ready: ready,
        );
        _guestReadySession = session;
        _guestReady = ready;
        if (_disposed) return;
        final attachmentStillCurrent =
            !attachmentGuarded ||
            (attachmentGeneration == _playbackAttachmentGeneration &&
                identical(_playbackPort, attachmentPort));
        final currentRevision = state.snapshot?.revision ?? -1;
        if (state.session == session &&
            attachmentStillCurrent &&
            snapshot.revision >= currentRevision &&
            !_watchPartySnapshotIsOlder(snapshot, state.snapshot)) {
          state = state.copyWith(snapshot: snapshot);
        }
      } on WatchPartyClientException catch (error) {
        _recordDiagnostics('Watch Party readiness update failed', {
          'operation': 'guest_ready',
          'status': 'failed',
          ...error.diagnosticDetails,
        });
        if (!_disposed && state.session == session) {
          state = state.copyWith(message: watchPartyFriendlyError(error));
        }
      }
    }();
    _guestReadyTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  WatchPartySession? _disconnectLocally() {
    _previewUnsupported = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _pendingPublicIdentityUpdate = null;
    final session = state.session;
    _guestReady = false;
    _guestReadySession = null;
    _lastPublishedAt = null;
    _hostGateMediaKey = null;
    _hostStartPending = false;
    _resetGuestReconciliation();
    _resetGuestSourceAcceptance();
    _hostBrowsing = false;
    _clearMembershipNotices();
    _consecutivePollFailures = 0;
    return session;
  }

  Future<void> _sendLeaveBestEffort(WatchPartySession? session) async {
    if (session == null) return;
    try {
      await _client.leave(session);
    } on WatchPartyClientException catch (error) {
      _recordDiagnostics('Watch Party leave request failed', {
        'operation': 'room_leave',
        'status': 'failed',
        ...error.diagnosticDetails,
      });
    } catch (_) {
      // Local exit must not depend on room-service reachability.
    }
  }

  @override
  void dispose() {
    final session = state.session;
    final shouldClearGuestReady =
        session?.role == WatchPartyRole.guest &&
        (_playbackPort != null ||
            _pendingPlaybackPort != null ||
            (identical(_guestReadySession, session) && _guestReady));
    _disposed = true;
    ++_generation;
    ++_playbackAttachmentGeneration;
    _pollTimer?.cancel();
    for (final timer in _noticeTimers.values) {
      timer.cancel();
    }
    _noticeTimers.clear();
    _participantAvatars.clear();
    _completeResyncPublish(false);
    _resyncPublishCompleter = null;
    final subscription = _playbackSubscription;
    _playbackSubscription = null;
    _playbackPort = null;
    _pendingPlaybackPort = null;
    _playbackAttachedRole = null;
    unawaited(subscription?.cancel());
    if (shouldClearGuestReady) {
      unawaited(
        _setGuestReady(
          false,
          sessionOverride: session,
          force: true,
          allowAfterDispose: true,
        ),
      );
    }
    super.dispose();
  }
}

/// The broker's participant count is the number of connected guests. Include
/// the host when presenting the total party audience to any active member.
int watchPartyViewerCount(WatchPartyState state) => state.session == null
    ? 0
    : ((state.snapshot?.participantCount ?? 0) + 1).clamp(
        1,
        maximumWatchPartyRosterSize,
      );

/// Counts exclude the host, so a solo room has no guests to wait for. Any
/// connected guest still resolving must be ready before the host starts.
bool watchPartyAllGuestsReady({
  required int participantCount,
  required int readyCount,
}) => participantCount >= 0 && readyCount == participantCount;

String _watchPartyHostGateMediaKey(WatchPartyMedia media) =>
    media.kind == 'anilist'
    ? 'anilist:${media.anilistId}:${media.episode}:${media.format ?? ''}:${media.sourceDescriptor?.sourceKey ?? ''}'
    : 'private:${media.title}';

String watchPartyAudienceLabel(int count) {
  final safeCount = count < 0 ? 0 : count;
  return '$safeCount ${safeCount == 1 ? 'person' : 'people'} watching';
}

String watchPartyFriendlyError(WatchPartyClientException error) =>
    switch (error.code) {
      'invalid_room_code' => 'Enter the six-digit room code.',
      'party_not_found' => 'That room ended or expired.',
      'party_full' => 'That room is full.',
      'party_capacity_reached' =>
        'Watch Party is temporarily at capacity. Try again shortly.',
      'invalid_party_token' || 'party_token_required' =>
        'This room session expired. Join again with the room code.',
      'removed_from_party' => 'The host removed you from this Watch Party.',
      'stale_roster' ||
      'participant_not_found' => 'The participant list changed. Try again.',
      'host_required' => 'Host controls moved to another participant.',
      'method_not_allowed' || 'not_found' =>
        'This room service does not support participant management yet.',
      'rate_limited' => 'Too many room requests. Wait a minute and try again.',
      'timeout' || 'network_unavailable' =>
        'Watch Party cannot reach the room service right now.',
      _ => 'Watch Party could not complete that request.',
    };

bool _publicIdentityRefreshIsTransient(WatchPartyClientException error) =>
    error.code == 'timeout' ||
    error.code == 'network_unavailable' ||
    switch (error.statusCode) {
      final status? => status >= 500 && status <= 599,
      null => false,
    };

bool _watchPartySnapshotIsOlder(
  WatchPartySnapshot candidate,
  WatchPartySnapshot? current,
) =>
    current != null &&
    (candidate.revision < current.revision ||
        candidate.rosterRevision < current.rosterRevision ||
        candidate.previewRevision < current.previewRevision);

bool _watchPartySourceFingerprintsConflict(
  WatchPartySourceDescriptor? local,
  WatchPartySourceDescriptor? remote,
) =>
    local != null &&
    remote != null &&
    (local.sourceClass != remote.sourceClass ||
        local.fingerprint != remote.fingerprint);

bool _guestSampleMatchesRemoteMedia(
  WatchPartyMedia local,
  WatchPartyMedia? remote, {
  required int attachmentGeneration,
  required String? acceptedSourceKey,
  required int acceptedSourceAttachmentGeneration,
  required bool acceptedAllowsDifferentSource,
}) {
  if (remote == null) return false;
  // A website host publishes an opaque private file identity that the app
  // cannot resolve. The guest's explicit local choice is therefore the only
  // readiness assertion available for that legacy/coarse-sync mode.
  if (remote.kind == 'private') return true;
  final sameEpisode =
      local.kind == remote.kind &&
      local.anilistId == remote.anilistId &&
      local.episode == remote.episode &&
      (remote.format == null || local.format == remote.format);
  if (!sameEpisode) return false;
  final remoteDescriptor = remote.sourceDescriptor;
  if (remoteDescriptor == null) return true;
  if (local.sourceDescriptor == remoteDescriptor) return true;
  final acceptedHandoff =
      acceptedSourceKey == remoteDescriptor.sourceKey &&
      acceptedSourceAttachmentGeneration == attachmentGeneration;
  if (!acceptedHandoff) return false;
  if (acceptedAllowsDifferentSource) return true;
  final localDescriptor = local.sourceDescriptor;
  return localDescriptor?.sourceClass == remoteDescriptor.sourceClass &&
      localDescriptor?.fingerprint == remoteDescriptor.fingerprint;
}
