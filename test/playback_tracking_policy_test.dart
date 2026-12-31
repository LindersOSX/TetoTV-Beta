import 'dart:io';

import 'package:anime_tv/features/player/application/playback_tracking_policy.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool canStart({
    bool playing = true,
    bool buffering = false,
    bool decodedVideo = true,
    bool opening = false,
    bool closing = false,
    bool provisionalSeek = false,
    Duration position = const Duration(milliseconds: 1),
    Duration duration = Duration.zero,
    TrackerUpdateThreshold threshold = TrackerUpdateThreshold.playbackStart,
    bool playbackEnded = false,
  }) => playbackCanStartTracking(
    playing: playing,
    buffering: buffering,
    decodedVideo: decodedVideo,
    opening: opening,
    closing: closing,
    provisionalSeek: provisionalSeek,
    position: position,
    duration: duration,
    threshold: threshold,
    playbackEnded: playbackEnded,
  );

  test('playback-start timing does not need a known duration', () {
    expect(canStart(), isTrue);
  });

  test('the default delays episode and Watching updates until 75%', () {
    final threshold = const SettingsPreferences().trackerUpdateThreshold;
    expect(threshold, TrackerUpdateThreshold.threeQuarters);
    for (final seconds in [1, 50, 74]) {
      expect(
        canStart(
          threshold: threshold,
          duration: const Duration(seconds: 100),
          position: Duration(seconds: seconds),
        ),
        isFalse,
      );
    }
    expect(
      canStart(
        threshold: threshold,
        duration: const Duration(seconds: 100),
        position: const Duration(seconds: 75),
      ),
      isTrue,
    );
    expect(
      canStart(threshold: threshold, position: const Duration(seconds: 75)),
      isFalse,
    );
  });

  test(
    'percentage timing protects Planning/Completed until its selected point',
    () {
      const duration = Duration(seconds: 100);
      for (final selected in [
        (TrackerUpdateThreshold.halfway, 50),
        (TrackerUpdateThreshold.threeQuarters, 75),
        (TrackerUpdateThreshold.nearlyFinished, 90),
      ]) {
        expect(
          canStart(
            threshold: selected.$1,
            duration: duration,
            position: const Duration(seconds: 1),
          ),
          isFalse,
        );
        expect(
          canStart(
            threshold: selected.$1,
            duration: duration,
            position: Duration(seconds: selected.$2 - 1),
          ),
          isFalse,
        );
        expect(
          canStart(
            threshold: selected.$1,
            duration: duration,
            position: Duration(seconds: selected.$2),
          ),
          isTrue,
        );
        expect(
          canStart(threshold: selected.$1, position: duration),
          isFalse,
          reason: 'unknown duration',
        );
      }
      expect(
        canStart(
          threshold: TrackerUpdateThreshold.episodeEnd,
          duration: duration,
          position: duration,
        ),
        isFalse,
      );
      expect(
        canStart(
          threshold: TrackerUpdateThreshold.episodeEnd,
          duration: duration,
          position: duration,
          playing: false,
          playbackEnded: true,
        ),
        isTrue,
      );
      expect(
        canStart(
          threshold: TrackerUpdateThreshold.episodeEnd,
          duration: duration,
          position: duration,
          playbackEnded: true,
          opening: true,
        ),
        isFalse,
      );
    },
  );

  test('preparing a paused Watch Party stream does not add it to Watching', () {
    expect(
      canStart(playing: false, position: const Duration(minutes: 8)),
      isFalse,
    );
    expect(
      canStart(playing: true, position: const Duration(minutes: 8)),
      isTrue,
    );
  });

  test('failed opens, buffering, missing video, and teardown do not count', () {
    expect(canStart(opening: true), isFalse);
    expect(canStart(buffering: true), isFalse);
    expect(canStart(decodedVideo: false), isFalse);
    expect(canStart(closing: true), isFalse);
    expect(canStart(position: Duration.zero), isFalse);
    expect(canStart(position: const Duration(seconds: -1)), isFalse);
    expect(canStart(provisionalSeek: true), isFalse);
  });

  test('both engines notify the shared once-per-episode start path', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    for (final start in [
      '_videoParamsSubscription =',
      '_playingSubscription =',
      '_bufferingSubscription =',
      'void _onPosition(',
    ]) {
      final index = source.indexOf(start);
      expect(index, greaterThanOrEqualTo(0));
      expect(
        source.substring(index, index + 1300),
        contains('_maybeSyncWatching();'),
      );
    }
    final gate = source.substring(
      source.indexOf('void _maybeSyncWatching('),
      source.indexOf('Future<void> _syncWatching()'),
    );
    expect(gate, contains('_watchingHandled'));
    expect(gate, contains('_watchingSyncInFlight'));
    expect(
      gate.indexOf('_watchingSyncInFlight = true'),
      lessThan(gate.indexOf('_syncWatching();')),
    );
    expect(
      gate,
      contains('_playbackCanUpdateTracking(playbackEnded: playbackEnded)'),
    );
    final policy = source.substring(
      source.indexOf('bool _playbackCanUpdateTracking('),
      source.indexOf('void _maybeSyncWatching('),
    );
    expect(policy, contains('playbackCanStartTracking('));
    expect(
      policy,
      contains('settingsPreferencesProvider).trackerUpdateThreshold'),
    );
    expect(gate, contains('_animeFeaturesEnabled'));
    expect(
      source,
      contains('if (opened && attemptIsActive()) _maybeSyncWatching();'),
    );
    expect(source, contains('if (watching != null) await watching;'));
    final completed = source.substring(
      source.indexOf('void _handlePlaybackCompleted()'),
      source.indexOf('void _handlePlaybackCompleted()') + 3500,
    );
    expect(
      completed.indexOf('_maybeSyncWatching(playbackEnded: true)'),
      lessThan(completed.indexOf('unawaited(_syncProgress())')),
    );
  });
}
