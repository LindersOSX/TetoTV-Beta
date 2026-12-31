import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/player/application/player_resume_policy.dart';
import 'package:anime_tv/features/player/application/player_track_updates.dart';
import 'package:anime_tv/features/player/presentation/player_audio_picker.dart';
import 'package:anime_tv/features/player/presentation/player_failure_message.dart';
import 'package:anime_tv/features/player/presentation/player_playback_error_panel.dart';
import 'package:anime_tv/features/player/presentation/tv_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);

  test('audio snapshots bound, deduplicate and retain the current track', () {
    expect(
      availablePlayerAudioTracks([
        AudioTrack.auto(),
        AudioTrack.no(),
        const AudioTrack('1', 'Japanese', 'jpn'),
        const AudioTrack('1', 'Duplicate', 'jpn'),
      ], const AudioTrack('2', 'English', 'eng')).map((t) => t.id),
      ['1', '2'],
    );
    expect(
      availablePlayerAudioTracks([
        for (var i = 0; i < 300; i++) AudioTrack('$i', null, null),
      ], const AudioTrack('late', null, null)).length,
      129,
    );
  });

  test(
    'audio and captions refresh on selection-only events and cancel both listeners',
    () async {
      var cancellations = 0;
      final choices = StreamController<Tracks>.broadcast(
        onCancel: () => cancellations++,
      );
      final selection = StreamController<Track>.broadcast(
        onCancel: () => cancellations++,
      );
      addTearDown(choices.close);
      addTearDown(selection.close);
      const snapshot = Tracks(audio: [AudioTrack('en', 'English', 'eng')]);
      final received = <Tracks>[];
      final subscription = playerTrackPickerUpdates(
        choices: choices.stream,
        selection: selection.stream,
        readChoices: () => snapshot,
      ).listen(received.add);
      selection.add(const Track(audio: AudioTrack('en', 'English', 'eng')));
      await Future<void>.delayed(Duration.zero);
      expect(received, [snapshot]);
      choices.add(snapshot);
      await Future<void>.delayed(Duration.zero);
      expect(received, [snapshot, snapshot]);
      await subscription.cancel();
      expect(cancellations, 2);
      expect(choices.hasListener, isFalse);
      expect(selection.hasListener, isFalse);
    },
  );

  for (final size in [
    const Size(360, 740),
    const Size(800, 360),
    const Size(1280, 720),
  ]) {
    testWidgets(
      'live Audio opens immediately, discovers and selects tracks at $size',
      (tester) async {
        final tracks = StreamController<List<AudioTrack>>.broadcast();
        addTearDown(tracks.close);
        Object? result;
        await _mount(
          tester,
          size,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showPlayerAudioPicker(
                  context: context,
                  initialTracks: [],
                  tracks: tracks.stream,
                  currentTrack: AudioTrack.auto,
                  expectsMultipleAudio: true,
                  canChooseStream: true,
                );
              },
              child: const Text('Open audio'),
            ),
          ),
        );
        await tester.tap(find.text('Open audio'));
        await tester.pumpAndSettle();
        expect(find.text('Checking for more audio tracks…'), findsOneWidget);
        expect(find.text('Choose another stream'), findsOneWidget);
        tracks.add([
          const AudioTrack('jp', 'Japanese', 'jpn'),
          const AudioTrack('en', 'English', 'eng'),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('Audio tracks (2 found)'), findsOneWidget);
        if (size.width != 800) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('consistency-capture')),
            'player-audio-${size.width.round()}',
          );
        }
        expect(
          result,
          isNull,
          reason: 'late discovery does not select or persist anything',
        );
        if (size.width == 360) {
          await tester.drag(find.byType(ListView), const Offset(300, 0));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('English').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('English').first);
        await tester.pumpAndSettle();
        expect(result, 'en');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('audio discovery times out without blocking remote Close', (
    tester,
  ) async {
    final tracks = StreamController<List<AudioTrack>>.broadcast();
    addTearDown(tracks.close);
    Object? result;
    await _mount(
      tester,
      const Size(360, 740),
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showPlayerAudioPicker(
            context: context,
            initialTracks: [],
            tracks: tracks.stream,
            currentTrack: AudioTrack.auto,
            expectsMultipleAudio: false,
            canChooseStream: false,
          ),
          child: const Text('Open audio'),
        ),
      ),
    );
    await tester.tap(find.text('Open audio'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Only tracks provided'), findsOneWidget);
    expect(find.text('Choose another stream'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, PlayerAudioMenuAction.close);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(360, 740), const Size(1280, 720)]) {
    testWidgets(
      'late tracks preserve and reveal remote Close, not its old index at $size',
      (tester) async {
        final tracks = StreamController<List<AudioTrack>>.broadcast();
        addTearDown(tracks.close);
        Object? result;
        await _mount(
          tester,
          size,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showPlayerAudioPicker(
                context: context,
                initialTracks: [],
                tracks: tracks.stream,
                currentTrack: AudioTrack.auto,
                expectsMultipleAudio: true,
                canChooseStream: false,
              ),
              child: const Text('Open audio'),
            ),
          ),
        );
        await tester.tap(find.text('Open audio'));
        await tester.pumpAndSettle();
        tracks.add([
          const AudioTrack('jp', 'Japanese', 'jpn'),
          const AudioTrack('en', 'English', 'eng'),
        ]);
        await tester.pumpAndSettle();
        final closeRect = tester.getRect(find.text('Close'));
        expect(closeRect.left, greaterThanOrEqualTo(0));
        expect(closeRect.right, lessThanOrEqualTo(size.width));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<TvFocusable>()
              ?.key,
          const ValueKey<Object>('en'),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(result, PlayerAudioMenuAction.close);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('unchanged native track ticks do not fight touch scrolling', (
    tester,
  ) async {
    final tracks = StreamController<List<AudioTrack>>.broadcast();
    addTearDown(tracks.close);
    await _mount(
      tester,
      const Size(360, 740),
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showPlayerAudioPicker(
            context: context,
            initialTracks: [],
            tracks: tracks.stream,
            currentTrack: AudioTrack.auto,
            expectsMultipleAudio: true,
            canChooseStream: true,
          ),
          child: const Text('Open audio'),
        ),
      ),
    );
    await tester.tap(find.text('Open audio'));
    await tester.pumpAndSettle();
    List<AudioTrack> snapshot() => [
      const AudioTrack('jp', 'Japanese', 'jpn'),
      const AudioTrack('en', 'English', 'eng'),
    ];
    tracks.add(snapshot());
    await tester.pumpAndSettle();
    final list = find.byType(ListView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    expect(scrollable.position.pixels, greaterThan(0));
    await tester.drag(list, const Offset(600, 0));
    await tester.pumpAndSettle();
    final touchPosition = scrollable.position.pixels;
    expect(touchPosition, closeTo(0, 1));
    tracks.add(snapshot());
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, closeTo(touchPosition, 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final usesMedia3 in [false, true]) {
    for (final size in [
      const Size(360, 740),
      const Size(800, 360),
      const Size(1280, 720),
    ]) {
      testWidgets(
        '${usesMedia3 ? 'Media3' : 'MPV'} options share caption/transport controls at $size',
        (tester) async {
          await _mount(
            tester,
            size,
            PlayerPlaybackOptionsDialog(
              usesMedia3: usesMedia3,
              decoderMode: PlaybackDecoderMode.hardwareSafe,
              videoFit: BoxFit.contain,
              playbackRate: 1,
              playbackSpeedEnabled: true,
              subtitleSize: 34,
              subtitlePosition: 100,
              subtitleDelayMs: 0,
              audioDelayMs: 0,
              highContrastSubtitles: false,
              hasAlternateStreams: true,
              hasDirectSources: true,
              canOpenExternally: false,
            ),
          );
          for (final text in [
            'Audio',
            'Closed captions',
            'Restart stream',
            'Try next stream',
            'Caption Studio',
            '12',
            '18',
            '28',
            '34',
            '42',
            '50',
            'Fit',
            'Fill screen',
            'Stretch',
          ]) {
            expect(find.text(text), findsOneWidget);
          }
          expect(
            find.text('Hardware direct'),
            usesMedia3 ? findsNothing : findsOneWidget,
          );
          expect(
            find.textContaining('Audio timing adjustments use decoded audio'),
            usesMedia3 ? findsOneWidget : findsNothing,
          );
          for (final text in [
            'Subs -500ms',
            'Subs +500ms',
            'Subs 0ms',
            'Audio -250ms',
            'Audio 0ms',
            'Audio +250ms',
          ]) {
            expect(find.text(text), findsOneWidget);
          }
          final selected = tester
              .widgetList<TvFocusable>(find.byType(TvFocusable))
              .where((f) => f.autofocus);
          expect(selected.length, 1);
          expect(tester.takeException(), isNull);
          if (size.width != 800) {
            await captureSetupSourcesWidget(
              tester,
              find.byKey(const ValueKey('consistency-capture')),
              'player-options-${usesMedia3 ? 'media3' : 'mpv'}-${size.width.round()}',
            );
          }
        },
      );
    }
  }

  testWidgets(
    'recovery hides source actions for a private file and offers focused options',
    (tester) async {
      var options = 0;
      await _mount(
        tester,
        const Size(360, 740),
        PlayerPlaybackErrorPanel(
          message: playerFailureMessage(
            'decoder failed on https://private.invalid/?token=secret',
            canChooseStream: false,
          ),
          controlsLocked: false,
          onRetry: () {},
          onChooseStream: null,
          onOptions: () => options++,
          onDismiss: () {},
          onExit: () {},
          resumePosition: const Duration(minutes: 12, seconds: 30),
        ),
        textScale: 1.4,
      );
      expect(find.text('Choose stream'), findsNothing);
      expect(find.text('Next stream'), findsNothing);
      expect(find.textContaining('12:30'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(options, 1);
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('consistency-capture')),
        'player-recovery-360',
      );
    },
  );

  test(
    'safe failure copy distinguishes access, decoder, connection and unknown',
    () {
      expect(
        playerFailureMessage('HTTP 403 https://private.invalid?token=secret'),
        contains('expired'),
      );
      expect(
        playerFailureMessage('DecoderInitializationException'),
        contains('decoded'),
      );
      expect(playerFailureMessage('SocketException'), contains('connection'));
      expect(
        playerFailureMessage('Unknown private password=secret'),
        contains('could not continue'),
      );
      expect(
        playerFailureMessage('codec failure', canChooseStream: false),
        isNot(contains('another stream')),
      );
      for (final raw in [
        '401 private-token',
        'unsupported private-token',
        'http private-token',
        'private-token',
      ]) {
        expect(playerFailureMessage(raw), isNot(contains('private-token')));
      }
    },
  );

  test(
    'short, late, overshooting and failed resume seeks are verified equally',
    () async {
      for (final target in [
        const Duration(seconds: 8),
        const Duration(minutes: 12),
      ]) {
        expect(
          playerResumeSeekVerified(target: target, actual: Duration.zero),
          isFalse,
        );
        expect(
          playerResumeSeekVerified(
            target: target,
            actual: target + const Duration(seconds: 8),
          ),
          isFalse,
        );
        var actual = Duration.zero;
        var seeks = 0;
        final restored = await restorePlayerResumePosition(
          target: target,
          isCurrent: () => true,
          position: () => actual,
          seek: (_) async {
            if (++seeks == 2) actual = target;
          },
          wait: (_) async {},
        );
        expect(restored, isTrue);
        expect(seeks, 2);
      }
    },
  );

  test(
    'resume failure is bounded and superseded seeks cannot commit',
    () async {
      var seeks = 0;
      var current = true;
      expect(
        await restorePlayerResumePosition(
          target: const Duration(minutes: 10),
          isCurrent: () => current,
          position: () => Duration.zero,
          seek: (_) async {
            seeks++;
            throw StateError('not indexed');
          },
          wait: (_) async {},
        ),
        isFalse,
      );
      expect(seeks, 3);
      seeks = 0;
      expect(
        await restorePlayerResumePosition(
          target: const Duration(minutes: 10),
          isCurrent: () => current,
          position: () => const Duration(minutes: 10),
          seek: (_) async {
            seeks++;
            current = false;
          },
          wait: (_) async {},
        ),
        isFalse,
      );
      expect(seeks, 1);
    },
  );

  test('the shared route uses one retry flow and retains loaded checkpoints', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    expect(source, contains('_retryInProgress = true'));
    expect(
      source,
      contains('Future<void> _retryPlayback() => _retryCurrentStream('),
    );
    expect(
      source,
      contains('play: _playbackError != null || _player.state.playing'),
    );
    expect(
      source,
      contains(
        'resume = checkpoint.position;\n            _pendingInheritedResume = resume;',
      ),
    );
    expect(source, contains('await restorePlayerResumePosition('));
    expect(source, contains('showPlayerAudioPicker('));
    expect(source, contains('showPlayerCaptionPicker('));
    expect(source, contains('_audioPickerOpen = false'));
    expect(
      source,
      contains("_tr('Could not change audio. Please try again.')"),
    );
  });
}

Future<void> _mount(
  WidgetTester tester,
  Size size,
  Widget child, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('consistency-capture'),
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
