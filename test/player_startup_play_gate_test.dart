import 'dart:async';
import 'dart:io';

import 'package:anime_tv/features/player/application/player_startup_play_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('slow file readiness does not consume the startup intent', () async {
    final h = _StartupHarness()..ready = false;
    h.onPlay = () async => h.playing = true;
    h.onWait = () {
      if (h.polls == 3) h.ready = true;
      if (h.ready && h.playing) h.position += const Duration(milliseconds: 250);
    };
    await h.run();
    expect(h.plays, 1);
    expect(h.polls, greaterThanOrEqualTo(3));
    expect(h.position, greaterThan(Duration.zero));
  });

  test(
    'optimistic playing then a late native pause gets reconfirmed',
    () async {
      final h = _StartupHarness()..playing = true;
      h.onPlay = () async => h.playing = true;
      h.onWait = () {
        if (h.polls == 1) h.playing = false;
        if (h.plays >= 2) h.position += const Duration(milliseconds: 250);
      };
      await h.run();
      expect(h.plays, 2);
      // Once startup really advances, this must never become auto-resume.
      h.playing = false;
      await h.run();
      expect(h.plays, 2);
    },
  );

  test('a deliberate pause cancels pending and later confirmations', () async {
    final h = _StartupHarness();
    h.onWait = () => h.gate.cancel();
    await h.run();
    await h.run();
    expect(h.plays, 1);
  });

  test('paused and watch-party opens never request autoplay', () async {
    final h = _StartupHarness();
    h.gate.begin(1, play: false);
    await h.run();
    expect(h.plays, 0);
    h.gate.begin(2, play: true);
    h.gate.begin(3, play: false);
    await h.run(revision: 2);
    await h.run(revision: 3);
    expect(h.plays, 0);
  });

  test('a brief inactive transition suspends without losing intent', () async {
    final h = _StartupHarness()..foreground = false;
    h.onPlay = () async => h.playing = true;
    h.onWait = () {
      if (h.polls == 4) h.foreground = true;
      if (h.playing) h.position += const Duration(milliseconds: 250);
    };
    await h.run();
    expect(h.plays, 1);
    expect(h.polls, greaterThanOrEqualTo(4));
  });

  test(
    'real backgrounding or an inactive route cancels without playing',
    () async {
      final h = _StartupHarness()..foreground = false;
      h.onWait = () {
        h.gate.cancel();
        h.foreground = true;
      };
      await h.run();
      expect(h.plays, 0);
      h.gate.begin(2, play: true);
      h.active = false;
      await h.run(revision: 2);
      expect(h.plays, 0);
    },
  );

  test('a seek jump and buffering are not proof of actual playback', () async {
    final h = _StartupHarness()..playing = true;
    h.onPlay = () async => h.playing = true;
    h.onWait = () {
      if (h.polls == 1) h.position = const Duration(minutes: 12);
      if (h.polls == 2) {
        h.buffering = true;
        h.position += const Duration(milliseconds: 250);
      }
      if (h.polls == 3) {
        h.buffering = false;
        h.seeking = true;
        h.position += const Duration(milliseconds: 250);
      }
      if (h.polls == 4) {
        h.seeking = false;
        h.playing = false;
      }
      if (h.plays >= 2) h.position += const Duration(milliseconds: 250);
    };
    await h.run();
    expect(h.plays, 2);
  });

  test(
    'failed play is retryable but commands and startup window are bounded',
    () async {
      final h = _StartupHarness();
      h.onPlay = () async => throw StateError('native play failed');
      await h.run();
      expect(h.plays, 3);
      expect(h.polls, 24);
      await h.run();
      expect(h.plays, 3);
    },
  );

  test(
    'completed media must never be restarted by startup confirmation',
    () async {
      final h = _StartupHarness()..completed = true;
      await h.run();
      expect(h.plays, 0);
    },
  );

  test('duplicate readiness callbacks share one confirmation', () async {
    final h = _StartupHarness();
    final pending = Completer<void>();
    h.onPlay = () => pending.future;
    final first = h.run();
    await h.run();
    expect(h.plays, 1);
    h.gate.cancel();
    pending.complete();
    await first;
    expect(h.plays, 1);
  });

  test('a stale in-flight play cannot consume a newer open', () async {
    final h = _StartupHarness();
    final pending = Completer<void>();
    h.onPlay = () => pending.future;
    final first = h.run();
    h.gate.begin(2, play: true);
    pending.complete();
    await first;
    h.onPlay = () async => h.playing = true;
    h.onWait = () => h.position += const Duration(milliseconds: 250);
    await h.run(revision: 2);
    expect(h.plays, 2);
  });

  final source = File(
    'lib/features/player/presentation/tv_player_screen.dart',
  ).readAsStringSync();
  String method(String start, String end) {
    final begin = source.indexOf(start);
    final finish = source.indexOf(end, begin + start.length);
    expect(begin, greaterThanOrEqualTo(0));
    expect(finish, greaterThan(begin));
    return source.substring(begin, finish);
  }

  test('MPV readiness confirms explicit play, never toggles playback', () {
    final confirm = method(
      'Future<void> _confirmMpvStartupPlay()',
      'Future<bool> _openMedia(',
    );
    for (final guard in [
      '_canApplyTrackSelection',
      '_usesMedia3',
      '_watchPartyActive',
      '_performanceInForeground',
      '_confirmingExit',
      '_mediaOpenInProgress',
      'revision != _mediaOpenRevision',
    ]) {
      expect(confirm, contains(guard));
    }
    expect(confirm, contains('_startupPlay.confirm('));
    expect(confirm, contains('seeking: _performanceSeekDepth > 0'));
    expect(confirm, contains('await _player.play()'));
    expect(confirm, isNot(contains('playOrPause')));
    expect(confirm, isNot(contains('Timer')));
    expect(source, contains('unawaited(_confirmMpvStartupPlay())'));
    final open = method(
      'Future<int?> _openCurrentMedia(',
      'Future<void> _confirmMpvStartupPlay()',
    );
    expect(open, contains('play: play && !_usesMedia3'));
    expect(open, contains('unawaited(_confirmMpvStartupPlay())'));
  });

  test('user pause, backgrounding, exit and handoff cancel autoplay', () {
    for (final range in [
      ['void _playOrPauseLocal()', 'bool get _skipFocusAvailable'],
      ['void _handleMediaAction(', 'Future<void> _matchContentFrameRate()'],
      ['Future<void> _confirmExit()', 'void dispose()'],
      [
        'Future<bool> _prepareForEngineHandoff(',
        'void _recordPlayerTeardownStage(',
      ],
      [
        'void didChangeAppLifecycleState(',
        'Future<String?> _readPlaybackPerformanceProperty(',
      ],
      [
        'Future<void> _openExternalPlayer()',
        'Future<void> _openAudioTrackPicker()',
      ],
    ]) {
      expect(method(range[0], range[1]), contains('_startupPlay.cancel()'));
    }
    expect(source, contains('if (active) _startupPlay.cancel()'));
    final partyPause = source.substring(
      source.indexOf('pause: () => _trackPlayerMutation('),
      source.indexOf('seekTo: (position) => _trackPlayerMutation('),
    );
    expect(partyPause, contains('_startupPlay.cancel()'));
    final lifecycle = method(
      'void didChangeAppLifecycleState(',
      'Future<String?> _readPlaybackPerformanceProperty(',
    );
    expect(lifecycle, contains('AppLifecycleState.paused'));
    expect(lifecycle, contains('AppLifecycleState.hidden'));
    expect(lifecycle, contains('AppLifecycleState.detached'));
    expect(
      lifecycle,
      isNot(contains('if (!_performanceInForeground) _startupPlay.cancel()')),
    );
  });
}

class _StartupHarness {
  _StartupHarness() {
    gate.begin(1, play: true);
  }
  final gate = PlayerStartupPlayGate();
  var active = true;
  var foreground = true;
  var ready = true;
  var playing = false;
  var buffering = false;
  var seeking = false;
  var completed = false;
  var position = Duration.zero;
  var polls = 0;
  var plays = 0;
  void Function()? onWait;
  Future<void> Function()? onPlay;

  Future<void> run({int revision = 1}) => gate.confirm(
    revision,
    isActive: () => active,
    canPlay: () => foreground,
    snapshot: () => PlayerStartupSnapshot(
      mediaReady: ready,
      playing: playing,
      position: position,
      buffering: buffering,
      seeking: seeking,
      completed: completed,
    ),
    play: () async {
      plays++;
      await onPlay?.call();
    },
    wait: (_) async {
      polls++;
      onWait?.call();
    },
    maxPolls: 24,
  );
}
