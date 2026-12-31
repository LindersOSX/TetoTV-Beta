import 'dart:io';

import 'package:anime_tv/features/player/application/media3_platform_player.dart';
import 'package:anime_tv/features/player/presentation/media3_video_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final useSurfaceView in [false, true]) {
    testWidgets(
      'built-in Media3 ${useSurfaceView ? "SurfaceView" : "TextureView"} renders, seeks, selects captions and reopens',
      (tester) async {
        // Deliberately do not call MediaKit.ensureInitialized(): this test must
        // render through Android Media3 without opening the MPV engine.
        final backend = Media3PlatformPlayer();
        final player = Player(platformPlayer: backend);
        final errors = <String>[];
        final subscription = player.stream.error.listen(errors.add);
        final temporary = await Directory.systemTemp.createTemp(
          'tetotv-media3-smoke-',
        );
        final asset = await rootBundle.load('assets/videos/mpv_smoke.mp4');
        final videoFile = await File(
          '${temporary.path}/sample.mp4',
        ).writeAsBytes(asset.buffer.asUint8List());
        addTearDown(() async {
          await subscription.cancel();
          await player.dispose();
          await temporary.delete(recursive: true);
        });
        var hudTapCount = 0;
        Widget playerView() => MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: Media3VideoSurface(
                    player: backend,
                    useSurfaceView: useSurfaceView,
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: TextButton(
                    onPressed: () => hudTapCount++,
                    child: const Text('TetoTV shared HUD'),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pumpWidget(playerView());

        Future<void> waitUntil(bool Function() condition) async {
          final watch = Stopwatch()..start();
          while (!condition() && watch.elapsed < const Duration(seconds: 30)) {
            await tester.pump(const Duration(milliseconds: 200));
          }
          expect(
            condition(),
            isTrue,
            reason:
                'Media3 did not reach expected state; errors=$errors; '
                'subtitles=${player.state.tracks.subtitle.map((t) => '${t.id}:${t.language}').toList()}; '
                'selected=${player.state.track.subtitle.id}',
          );
        }

        await player.open(Media(videoFile.path));
        await waitUntil(
          () =>
              (player.state.width ?? 0) > 0 &&
              player.state.position.inMilliseconds > 500,
        );
        expect(
          await backend.readProperty('tetotv-rendered-frame-count'),
          isNotNull,
        );
        await tester.tap(find.text('TetoTV shared HUD'));
        await tester.pump();
        expect(
          hudTapCount,
          1,
          reason: 'Flutter HUD must remain above the video',
        );
        await player.pause();
        await waitUntil(() => !player.state.playing);
        await player.seek(const Duration(seconds: 1));
        await waitUntil(
          () => (player.state.position.inMilliseconds - 1000).abs() < 300,
        );
        await player.setRate(1.25);
        await waitUntil(() => player.state.rate == 1.25);
        await backend.setOptions({
          'subtitleSize': 28,
          'subtitlePosition': 88,
          'fit': 'contain',
        });
        await player.setSubtitleTrack(
          SubtitleTrack.data(
            'WEBVTT\n\n00:00.000 --> 00:30.000\nMedia3 caption smoke test\n',
            title: 'English test',
            language: 'en',
          ),
        );
        await waitUntil(
          () => player.state.tracks.subtitle.any((t) => t.language == 'en'),
        );
        await player.setSubtitleTrack(SubtitleTrack.no());
        await waitUntil(() => player.state.track.subtitle.id == 'no');
        await player.play();
        await waitUntil(() => player.state.playing);
        final english = await File(
          '${temporary.path}/english.vtt',
        ).writeAsString('WEBVTT\n\n00:00.000 --> 00:30.000\nEnglish sidecar\n');
        final spanish = await File(
          '${temporary.path}/spanish.vtt',
        ).writeAsString('WEBVTT\n\n00:00.000 --> 00:30.000\nSpanish sidecar\n');
        await player.open(
          Media(
            videoFile.path,
            extras: {
              'mimeType': 'video/mp4',
              'subtitles': [
                {
                  'uri': english.uri.toString(),
                  'title': 'English',
                  'language': 'en',
                  'mimeType': 'text/vtt',
                },
                {
                  'uri': spanish.uri.toString(),
                  'title': 'Spanish',
                  'language': 'es',
                  'mimeType': 'text/vtt',
                },
              ],
            },
          ),
          play: false,
        );
        await waitUntil(
          () => (player.state.width ?? 0) > 0 && !player.state.buffering,
        );
        expect(player.state.playing, isFalse);
        await waitUntil(
          () =>
              player.state.tracks.subtitle
                  .where((t) => t.id.startsWith('sidecar:'))
                  .length ==
              2,
        );
        await player.setSubtitleTrack(
          SubtitleTrack.uri(
            spanish.uri.toString(),
            title: 'Spanish',
            language: 'es',
          ),
        );
        await waitUntil(() => player.state.track.subtitle.language == 'es');
        expect(
          player.state.tracks.subtitle
              .where((t) => t.id.startsWith('sidecar:'))
              .length,
          2,
        );
        final selectedAudio = player.state.tracks.audio.firstWhere(
          (track) => track.id != 'auto' && track.id != 'no',
        );
        await player.setAudioTrack(selectedAudio);
        await waitUntil(() => player.state.track.audio.id == selectedAudio.id);
        try {
          await backend.setDecoderMode('software');
        } on PlatformException catch (error) {
          // Some emulator images expose only a hardware-tagged decoder. The
          // non-mutating preflight rejection is valid; playback must survive it.
          expect(error.code, 'media3_unsupported');
        }
        await waitUntil(
          () =>
              (player.state.width ?? 0) > 0 &&
              !player.state.buffering &&
              player.state.track.audio.id == selectedAudio.id &&
              player.state.track.subtitle.language == 'es',
        );
        expect(player.state.playing, isFalse);
        expect(player.state.rate, 1.25);
        await backend.setDecoderMode('hardware');
        await waitUntil(
          () =>
              (player.state.width ?? 0) > 0 &&
              !player.state.buffering &&
              player.state.track.audio.id == selectedAudio.id &&
              player.state.track.subtitle.language == 'es',
        );
        expect(player.state.playing, isFalse);
        final screenshot = await backend.screenshot(format: 'image/png');
        expect(screenshot, isNotNull);
        expect(screenshot!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        // Real native timing changes preserve pause, rate and explicit track choices.
        for (final offset in [250, -250, 0]) {
          await backend.setOptions({
            'audioDelayMs': offset,
            'subtitleDelayMs': offset,
          });
          await waitUntil(
            () =>
                (player.state.width ?? 0) > 0 &&
                !player.state.buffering &&
                player.state.track.audio.id == selectedAudio.id &&
                player.state.track.subtitle.language == 'es',
          );
          expect(player.state.playing, isFalse);
          expect(player.state.rate, 1.25);
          expect(
            await backend.readProperty('tetotv-audio-delay-ms'),
            '$offset',
          );
          if (offset != 0) {
            await player.play();
            await tester.pump(const Duration(milliseconds: 400));
            await player.pause();
            await tester.pump(const Duration(milliseconds: 200));
            final sampleRate = int.parse(
              (await backend.readProperty('tetotv-audio-sample-rate'))!,
            );
            final frames = await backend.readProperty(
              offset > 0
                  ? 'tetotv-audio-timing-inserted-frames'
                  : 'tetotv-audio-timing-dropped-frames',
            );
            expect(int.parse(frames!), sampleRate * offset.abs() ~/ 1000);
            final positionBeforeRateChange = player.state.position;
            await player.setRate(1.5);
            await waitUntil(
              () =>
                  (player.state.width ?? 0) > 0 &&
                  !player.state.buffering &&
                  player.state.rate == 1.5,
            );
            expect(player.state.playing, isFalse);
            expect(
              (player.state.position - positionBeforeRateChange).inMilliseconds
                  .abs(),
              lessThanOrEqualTo(250),
            );
            await player.setRate(1.25);
            await waitUntil(
              () =>
                  (player.state.width ?? 0) > 0 &&
                  !player.state.buffering &&
                  player.state.rate == 1.25,
            );
          }
        }
        // Both native surface types capture a genuinely post-seek JPEG while paused.
        await player.seek(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 80));
        final preview = await backend.seekPreview(const Duration(seconds: 1));
        expect(preview, isNotNull);
        expect(preview!.bytes.take(2), [255, 216]);
        expect(
          (preview.position.inMilliseconds - 1000).abs(),
          lessThanOrEqualTo(500),
        );
        expect(player.state.playing, isFalse);

        final timed = await File(
          '${temporary.path}/timed.vtt',
        ).writeAsString('WEBVTT\n\n00:02.000 --> 00:02.400\nTiming test\n');
        await player.setSubtitleTrack(
          SubtitleTrack.uri(
            timed.uri.toString(),
            title: 'Timing',
            language: 'en',
          ),
        );
        await waitUntil(() => player.state.track.subtitle.language == 'en');
        for (final check in [
          (500, 2100, 0),
          (500, 2600, 1),
          (-500, 1600, 1),
          (-500, 2100, 0),
        ]) {
          await backend.setOptions({'subtitleDelayMs': check.$1});
          await player.seek(Duration(milliseconds: check.$2));
          final captionWait = Stopwatch()..start();
          while (captionWait.elapsed < const Duration(seconds: 3)) {
            await tester.pump(const Duration(milliseconds: 200));
            if (await backend.readProperty('tetotv-subtitle-cue-count') ==
                    '${check.$3}' &&
                captionWait.elapsed >= const Duration(milliseconds: 600)) {
              break;
            }
          }
          expect(
            await backend.readProperty('tetotv-subtitle-cue-count'),
            '${check.$3}',
            reason:
                'offset=${check.$1}, target=${check.$2}, actual=${player.state.position}, duration=${player.state.duration}, selection=${player.state.track.subtitle.id}',
          );
          expect(player.state.playing, isFalse);
        }
        await backend.setOptions({'audioDelayMs': 250, 'subtitleDelayMs': 500});
        await player.setSubtitleTrack(
          SubtitleTrack.uri(
            spanish.uri.toString(),
            title: 'Spanish',
            language: 'es',
          ),
        );
        await waitUntil(() => player.state.track.subtitle.language == 'es');
        for (final fit in ['cover', 'fill', 'contain']) {
          await backend.setOptions({'fit': fit});
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
        }
        // Recreate only the native view (not the player) to exercise lifecycle
        // recovery without losing selected tracks or the overlaid Flutter HUD.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(playerView());
        await tester.pump(const Duration(milliseconds: 500));
        expect(player.state.track.subtitle.language, 'es');
        await tester.tap(find.text('TetoTV shared HUD'));
        expect(hudTapCount, 2);
        await player.play();
        await waitUntil(() => player.state.playing);
        await player.open(
          Media(
            videoFile.path,
            start: const Duration(seconds: 1),
            end: const Duration(seconds: 2),
          ),
        );
        await waitUntil(() => player.state.completed);
        expect(player.state.duration, const Duration(seconds: 2));
        expect(
          player.state.position.inMilliseconds,
          inInclusiveRange(1900, 2100),
        );
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await player.dispose();
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
