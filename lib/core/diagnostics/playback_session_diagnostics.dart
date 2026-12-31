import 'package:anime_tv/core/diagnostics/playback_performance_diagnostics.dart';

const playbackSessionDiagnosticComponent = 'playback-session';
const playbackSessionDiagnosticSchema = 'tetotv-playback-sessions-v2';
const maximumPlaybackSessionTimelines = 24;
const maximumPlaybackSessionTimelineEvents = 20;

enum PlaybackDiagnosticStage {
  sourceSelected('source_selected'),
  streamOpened('stream_opened'),
  decoderSelected('decoder_selected'),
  audioTrackSelected('audio_track_selected'),
  fallbackAttempted('fallback_attempted'),
  finalOutcome('final_outcome');

  const PlaybackDiagnosticStage(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticAudioIntent {
  sub('sub'),
  dub('dub'),
  unknown('unknown');

  const PlaybackDiagnosticAudioIntent(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticAudioCapability {
  sub('sub'),
  dub('dub'),
  multi('multi'),
  unknown('unknown');

  const PlaybackDiagnosticAudioCapability(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticAudioLanguage {
  english('english'),
  japanese('japanese'),
  other('other'),
  unknown('unknown');

  const PlaybackDiagnosticAudioLanguage(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticAudioPreferenceSource {
  seriesOverride('series_override'),
  pickerSelection('picker_selection'),
  sourceLabel('source_label'),
  globalPreference('global_preference'),
  unknown('unknown');

  const PlaybackDiagnosticAudioPreferenceSource(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticSourceKind {
  torrent('torrent'),
  web('web'),
  plex('plex'),
  jellyfin('jellyfin'),
  local('local'),
  privateLibrary('private_library'),
  unknown('unknown');

  const PlaybackDiagnosticSourceKind(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticDecoder {
  hardwareAdaptive('hardware_adaptive'),
  hardwareDirect('hardware_direct'),
  softwareCompatibility('software_compatibility'),
  unknown('unknown');

  const PlaybackDiagnosticDecoder(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticFallbackKind {
  source('source'),
  decoder('decoder'),
  libraryCompatibility('library_compatibility'),
  retry('retry');

  const PlaybackDiagnosticFallbackKind(this.wireValue);

  final String wireValue;
}

enum PlaybackDiagnosticOutcome {
  working('working'),
  completed('completed'),
  failed('failed'),
  exitedAfterStart('exited_after_start'),
  exitedBeforeStart('exited_before_start');

  const PlaybackDiagnosticOutcome(this.wireValue);

  final String wireValue;
}

class PlaybackDiagnosticInterruption {
  const PlaybackDiagnosticInterruption({
    required this.timestamp,
    required this.reasonCode,
  });

  final DateTime timestamp;
  final String reasonCode;
}

/// Builds privacy-safe playback timelines from the bounded diagnostic event
/// ring. Only a strict vocabulary of technical fields is copied. Free-form
/// messages and unknown context never enter a playback session summary.
Map<String, Object?> derivePlaybackSessionDiagnostics(
  Object? rawEvents, {
  Object? performanceSnapshots,
  Iterable<PlaybackDiagnosticInterruption> interruptions =
      const <PlaybackDiagnosticInterruption>[],
}) {
  final performanceByAttempt = <(String, int), Map<String, Object?>>{};
  if (performanceSnapshots is Iterable) {
    for (final raw in performanceSnapshots.take(24)) {
      final safe = sanitizePlaybackPerformanceSnapshot(raw);
      if (safe.isEmpty) continue;
      final key = (safe['sessionId']! as String, safe['attempt']! as int);
      final previous = performanceByAttempt[key];
      if (previous == null ||
          (safe['updatedAt']! as String).compareTo(
                previous['updatedAt']! as String,
              ) >
              0) {
        performanceByAttempt[key] = safe;
      }
    }
  }
  final grouped = <String, List<Map<String, Object?>>>{};
  if (rawEvents is Iterable) {
    for (final raw in rawEvents) {
      if (raw is! Map ||
          raw['component'] != playbackSessionDiagnosticComponent) {
        continue;
      }
      final context = raw['context'];
      if (context is! Map) continue;
      final sessionId = context['session_id']?.toString();
      final stage = _knownValue(
        context['stage'],
        PlaybackDiagnosticStage.values.map((value) => value.wireValue),
      );
      final timestamp = DateTime.tryParse(
        raw['timestamp']?.toString() ?? '',
      )?.toUtc();
      if (sessionId == null ||
          !RegExp(r'^pbs-[A-Za-z0-9_-]{16,40}$').hasMatch(sessionId) ||
          stage == null ||
          timestamp == null) {
        continue;
      }
      final sequence = _boundedInt(context['sequence'], maximum: 10000);
      final status = _knownValue(context['status'], _playbackStatuses);
      final sourceKind = _knownValue(
        context['source_kind'],
        PlaybackDiagnosticSourceKind.values.map((value) => value.wireValue),
      );
      final decoder = _knownValue(
        context['decoder'],
        PlaybackDiagnosticDecoder.values.map((value) => value.wireValue),
      );
      final codec = _safeCodec(context['codec']);
      final decoderName = _safeCodec(context['decoder_name']);
      final requestedAudio = _knownValue(
        context['requested_audio'],
        PlaybackDiagnosticAudioIntent.values.map((value) => value.wireValue),
      );
      final sourceAudioMode = _knownValue(
        context['source_audio_mode'],
        PlaybackDiagnosticAudioCapability.values.map(
          (value) => value.wireValue,
        ),
      );
      final selectedAudioLanguage = _knownValue(
        context['selected_audio_language'],
        PlaybackDiagnosticAudioLanguage.values.map((value) => value.wireValue),
      );
      final audioPreferenceSource = _knownValue(
        context['audio_preference_source'],
        PlaybackDiagnosticAudioPreferenceSource.values.map(
          (value) => value.wireValue,
        ),
      );
      final audioTrackCount = _boundedInt(
        context['audio_track_count'],
        maximum: 128,
      );
      final audioPreferenceMatched = context['audio_preference_matched'] is bool
          ? context['audio_preference_matched'] as bool
          : null;
      final fallbackKind = _knownValue(
        context['fallback_kind'],
        PlaybackDiagnosticFallbackKind.values.map((value) => value.wireValue),
      );
      final reasonCode = _safeReasonCode(context['reason_code']);
      final quality = _safeQuality(context['quality']);
      final cached = context['cached'] is bool
          ? context['cached'] as bool
          : null;
      final seekable = context['seekable'] is bool
          ? context['seekable'] as bool
          : null;
      final attempt = _boundedInt(context['attempt'], maximum: 1000);
      final elapsed = _boundedInt(
        context['elapsed_ms'],
        maximum: const Duration(days: 2).inMilliseconds,
      );
      final position = _boundedInt(
        context['position_ms'],
        maximum: const Duration(days: 2).inMilliseconds,
      );
      final duration = _boundedInt(
        context['duration_ms'],
        maximum: const Duration(days: 2).inMilliseconds,
      );
      final event = <String, Object?>{
        'timestamp': timestamp.toIso8601String(),
        'sequence': ?sequence,
        'stage': stage,
        'status': ?status,
        'sourceKind': ?sourceKind,
        'decoder': ?decoder,
        'codec': ?codec,
        'decoderName': ?decoderName,
        'requestedAudio': ?requestedAudio,
        'sourceAudioMode': ?sourceAudioMode,
        'selectedAudioLanguage': ?selectedAudioLanguage,
        'audioPreferenceSource': ?audioPreferenceSource,
        'audioTrackCount': ?audioTrackCount,
        'audioPreferenceMatched': ?audioPreferenceMatched,
        'fallbackKind': ?fallbackKind,
        'reasonCode': ?reasonCode,
        'quality': ?quality,
        'cached': ?cached,
        'seekable': ?seekable,
        'attempt': ?attempt,
        'elapsedMs': ?elapsed,
        'positionMs': ?position,
        'durationMs': ?duration,
      };
      grouped.putIfAbsent(sessionId, () => []).add(event);
    }
  }

  final sessions = <Map<String, Object?>>[];
  for (final entry in grouped.entries) {
    final timeline = entry.value
      ..sort((left, right) {
        final sequence = ((left['sequence'] as int?) ?? 0).compareTo(
          (right['sequence'] as int?) ?? 0,
        );
        if (sequence != 0) return sequence;
        return left['timestamp'].toString().compareTo(
          right['timestamp'].toString(),
        );
      });
    final boundedTimeline =
        timeline.length > maximumPlaybackSessionTimelineEvents
        ? timeline.sublist(
            timeline.length - maximumPlaybackSessionTimelineEvents,
          )
        : timeline;
    final sourceKind = _lastField(boundedTimeline, 'sourceKind') ?? 'unknown';
    final decoder = _lastField(boundedTimeline, 'decoder') ?? 'unknown';
    // MediaKit's selected track may initially contain only its ID. The bounded
    // read-only MPV probe later knows the codec, so correlate that evidence by
    // BOTH session and attempt. Never borrow metrics from a previous fallback.
    int? attempt;
    for (final event in timeline) {
      final value = event['attempt'];
      if (value is int && (attempt == null || value > attempt)) attempt = value;
    }
    final performance = attempt == null
        ? null
        : performanceByAttempt[(entry.key, attempt)];
    final metrics = performance?['summary'] as Map<String, Object?>?;
    final codec =
        metrics?['codec'] ?? _lastField(boundedTimeline, 'codec') ?? 'unknown';
    final decoderName =
        metrics?['decoderName'] ??
        _lastField(boundedTimeline, 'decoderName') ??
        'unknown';
    final requestedAudio =
        _lastField(boundedTimeline, 'requestedAudio') ?? 'unknown';
    final sourceAudioMode =
        _lastField(boundedTimeline, 'sourceAudioMode') ?? 'unknown';
    final selectedAudioLanguage =
        _lastField(boundedTimeline, 'selectedAudioLanguage') ?? 'unknown';
    final audioPreferenceSource =
        _lastField(boundedTimeline, 'audioPreferenceSource') ?? 'unknown';
    final audioPreferenceMatched = _lastBool(
      boundedTimeline,
      'audioPreferenceMatched',
    );
    final outcomeEvents = boundedTimeline.where(
      (event) =>
          event['stage'] == PlaybackDiagnosticStage.finalOutcome.wireValue,
    );
    final finalOutcome = outcomeEvents.isEmpty
        ? 'in_progress'
        : outcomeEvents.last['status']?.toString() ?? 'in_progress';
    final finalReasonCode = outcomeEvents.isEmpty
        ? _lastField(boundedTimeline, 'reasonCode')
        : outcomeEvents.last['reasonCode']?.toString() ??
              _lastField(boundedTimeline, 'reasonCode');
    final fallbackCount = boundedTimeline
        .where(
          (event) =>
              event['stage'] ==
              PlaybackDiagnosticStage.fallbackAttempted.wireValue,
        )
        .length;
    final observedStages = <String>{
      for (final event in boundedTimeline) event['stage']!.toString(),
    };
    sessions.add({
      'sessionId': entry.key,
      'startedAt': boundedTimeline.first['timestamp'],
      'lastEventAt': boundedTimeline.last['timestamp'],
      'finalOutcome': finalOutcome,
      'finalReasonCode': ?finalReasonCode,
      'sourceKind': sourceKind,
      'decoder': decoder,
      'codec': codec,
      'decoderName': decoderName,
      if (metrics != null) ...{
        'metricsAttempt': attempt,
        'engine': performance!['engine'],
        'activeHwdec': ?metrics['activeHwdec'],
        'width': ?metrics['width'],
        'height': ?metrics['height'],
      },
      'requestedAudio': requestedAudio,
      'sourceAudioMode': sourceAudioMode,
      'selectedAudioLanguage': selectedAudioLanguage,
      'audioPreferenceSource': audioPreferenceSource,
      'audioPreferenceMatched': ?audioPreferenceMatched,
      'fallbackAttempts': fallbackCount,
      'observedStageCount': observedStages.length,
      'eventCount': boundedTimeline.length,
      'droppedTimelineEvents': timeline.length - boundedTimeline.length,
      'timeline': boundedTimeline,
    });
  }
  final safeInterruptions =
      interruptions
          .map(
            (value) => PlaybackDiagnosticInterruption(
              timestamp: value.timestamp.toUtc(),
              reasonCode: value.reasonCode,
            ),
          )
          .toList(growable: false)
        ..sort((left, right) => left.timestamp.compareTo(right.timestamp));
  final interruptionReasonsBySessionId = <Object?, String>{};
  for (final interruption in safeInterruptions) {
    final timestamp = interruption.timestamp;
    Map<String, Object?>? nearest;
    DateTime? nearestLastEvent;
    for (final session in sessions) {
      if (session['finalOutcome'] != 'in_progress') continue;
      final lastEventAt = DateTime.tryParse(
        session['lastEventAt']?.toString() ?? '',
      )?.toUtc();
      if (lastEventAt == null) continue;
      final delay = timestamp.difference(lastEventAt);
      if (delay.isNegative || delay > const Duration(minutes: 5)) continue;
      if (nearestLastEvent == null || lastEventAt.isAfter(nearestLastEvent)) {
        nearest = session;
        nearestLastEvent = lastEventAt;
      }
    }
    if (nearest != null) {
      interruptionReasonsBySessionId[nearest['sessionId']] =
          interruption.reasonCode;
    }
  }
  for (final session in sessions) {
    if (session['finalOutcome'] != 'in_progress') continue;
    final lastEventAt = DateTime.tryParse(
      session['lastEventAt']?.toString() ?? '',
    )?.toUtc();
    if (lastEventAt == null) continue;
    final interruptionReason =
        interruptionReasonsBySessionId[session['sessionId']];
    if (interruptionReason != null) {
      session['finalOutcome'] = 'failed';
      session['finalReasonCode'] = interruptionReason;
      continue;
    }
    final superseded = sessions.any((candidate) {
      if (identical(candidate, session)) return false;
      final candidateStart = DateTime.tryParse(
        candidate['startedAt']?.toString() ?? '',
      )?.toUtc();
      return candidateStart != null && candidateStart.isAfter(lastEventAt);
    });
    if (superseded) {
      session['finalOutcome'] = 'failed';
      session['finalReasonCode'] = 'session_superseded';
    }
  }
  sessions.sort(
    (left, right) => right['lastEventAt'].toString().compareTo(
      left['lastEventAt'].toString(),
    ),
  );
  final boundedSessions = sessions
      .take(maximumPlaybackSessionTimelines)
      .toList(growable: false);
  final working = boundedSessions.cast<Map<String, Object?>?>().firstWhere(
    (session) => _workingOutcomes.contains(session!['finalOutcome']),
    orElse: () => null,
  );
  final failed = boundedSessions.cast<Map<String, Object?>?>().firstWhere(
    (session) => session!['finalOutcome'] == 'failed',
    orElse: () => null,
  );
  return {
    'playbackSessionSchema': playbackSessionDiagnosticSchema,
    // Keep legacy outcome values and comparison keys stable while making their
    // limited meaning explicit in both local and shared reports.
    'playbackSessionOutcomeMeaning': {
      'working':
          'Playback startup was observed; this does not establish smooth playback.',
      'completed':
          'Playback reached completion; this does not establish smooth playback.',
      'exited_after_start':
          'The player was exited after startup was observed; this does not establish smooth playback.',
      'exited_before_start':
          'The player was exited before startup was observed.',
      'failed':
          'A failure was recorded or inferred from interruption; inspect finalReasonCode and timeline.',
      'in_progress': 'No final outcome is retained for this session.',
      'startupSignal':
          'Video dimensions became available; this is not a rendered-frame callback. Legacy decoded_video_observed means the same startup signal as video_parameters_available.',
      'comparisonWorking':
          'The newest working, completed, or exited_after_start session; not a known-smooth control or proof of the same media source.',
      'decoder':
          'The selected decoder policy, not confirmation of the decoder actually active in the engine.',
      'smoothnessEvidence':
          'Inspect playbackPerformance samples matched by sessionId and attempt; sampled data cannot establish perfectly smooth playback.',
    },
    'playbackSessionWindow': {
      'ordering': 'newest-first',
      'capacity': maximumPlaybackSessionTimelines,
      'retainedCount': boundedSessions.length,
      'droppedForCapacity': sessions.length - boundedSessions.length,
      'timelineEventCapacity': maximumPlaybackSessionTimelineEvents,
    },
    'playbackSessions': boundedSessions,
    'playbackSessionComparison': {
      'available': working != null && failed != null,
      if (working != null) 'working': _comparisonSide(working),
      if (failed != null) 'failed': _comparisonSide(failed),
      if (working != null && failed != null)
        'differences': {
          'sourceKindChanged': working['sourceKind'] != failed['sourceKind'],
          'decoderChanged': working['decoder'] != failed['decoder'],
          'codecChanged': working['codec'] != failed['codec'],
          'decoderNameChanged': working['decoderName'] != failed['decoderName'],
          'requestedAudioChanged':
              working['requestedAudio'] != failed['requestedAudio'],
          'sourceAudioModeChanged':
              working['sourceAudioMode'] != failed['sourceAudioMode'],
          'selectedAudioLanguageChanged':
              working['selectedAudioLanguage'] !=
              failed['selectedAudioLanguage'],
          'audioPreferenceMatchedChanged':
              working['audioPreferenceMatched'] !=
              failed['audioPreferenceMatched'],
          'fallbackAttemptDelta':
              ((failed['fallbackAttempts'] as int?) ?? 0) -
              ((working['fallbackAttempts'] as int?) ?? 0),
          'observedStageDelta':
              ((failed['observedStageCount'] as int?) ?? 0) -
              ((working['observedStageCount'] as int?) ?? 0),
        },
    },
  };
}

const _playbackStatuses = <String>{
  'selected',
  'opened',
  'open_failed',
  'selected_automatically',
  'selected_by_user',
  'attempted',
  'working',
  'completed',
  'failed',
  'exited_after_start',
  'exited_before_start',
};

const _workingOutcomes = <String>{'working', 'completed', 'exited_after_start'};

Map<String, Object?> _comparisonSide(Map<String, Object?> session) => {
  'sessionId': session['sessionId'],
  'startedAt': session['startedAt'],
  'lastEventAt': session['lastEventAt'],
  'finalOutcome': session['finalOutcome'],
  'finalReasonCode': ?session['finalReasonCode'],
  'sourceKind': session['sourceKind'],
  'decoder': session['decoder'],
  'codec': session['codec'],
  'decoderName': session['decoderName'],
  'metricsAttempt': ?session['metricsAttempt'],
  'engine': ?session['engine'],
  'activeHwdec': ?session['activeHwdec'],
  'width': ?session['width'],
  'height': ?session['height'],
  'requestedAudio': session['requestedAudio'],
  'sourceAudioMode': session['sourceAudioMode'],
  'selectedAudioLanguage': session['selectedAudioLanguage'],
  'audioPreferenceSource': session['audioPreferenceSource'],
  'audioPreferenceMatched': ?session['audioPreferenceMatched'],
  'fallbackAttempts': session['fallbackAttempts'],
  'observedStageCount': session['observedStageCount'],
  'eventCount': session['eventCount'],
};

String? _knownValue(Object? value, Iterable<String> allowed) {
  final normalized = value?.toString().trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return null;
  return allowed.contains(normalized) ? normalized : null;
}

String? _lastField(List<Map<String, Object?>> events, String field) {
  for (final event in events.reversed) {
    final value = event[field];
    if (value is String && value.isNotEmpty) return value;
  }
  return null;
}

bool? _lastBool(List<Map<String, Object?>> events, String field) {
  for (final event in events.reversed) {
    final value = event[field];
    if (value is bool) return value;
  }
  return null;
}

int? _boundedInt(Object? value, {required int maximum}) {
  if (value is! num) return null;
  final result = value.toInt();
  return result >= 0 && result <= maximum ? result : null;
}

String? _safeReasonCode(Object? value) {
  final normalized = value?.toString().trim().toLowerCase();
  if (normalized == null ||
      !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(normalized)) {
    return null;
  }
  return normalized;
}

String? _safeQuality(Object? value) {
  final normalized = value?.toString().trim().toLowerCase();
  if (normalized == null ||
      !RegExp(r'^(?:unknown|auto|4k|[1-9][0-9]{2,3}p)$').hasMatch(normalized)) {
    return null;
  }
  return normalized;
}

String? _safeCodec(Object? value) {
  final normalized = value?.toString().trim().toLowerCase();
  if (normalized == null ||
      !RegExp(r'^[a-z0-9][a-z0-9._+-]{0,63}$').hasMatch(normalized)) {
    return null;
  }
  return normalized;
}
