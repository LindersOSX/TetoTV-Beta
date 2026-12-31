import 'dart:async';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'package:anime_tv/features/player/presentation/desktop_player_tools.dart';
import 'package:anime_tv/features/player/presentation/player_caption_picker.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:anime_tv/features/player/presentation/windows_player_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() async {
    await loadSetupCaptureFonts();
    if (captureSetupSources) {
      await (FontLoader(
        'Segoe UI',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    }
  });
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  testWidgets(
    'Windows audio list scrolls long labels and supports larger text',
    (tester) async {
      tester.view.physicalSize = const Size(640, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? selected;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('windows-menu-capture'),
          child: MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  child: const Text('Audio'),
                  onPressed: () async {
                    selected = await showPlayerTrackPicker<String>(
                      context: context,
                      title: 'Audio',
                      icon: Icons.audiotrack_rounded,
                      selectedValue: '0',
                      description: 'Choose an audio track for this video.',
                      options: [
                        for (var i = 0; i < 32; i++)
                          PlayerTrackOption(
                            value: '$i',
                            label: 'English — descriptive audio track $i',
                            detail: 'English · AAC stereo',
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Audio'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('windows-menu-capture')),
        'windows-audio-menu',
      );
      final target = find.text('English — descriptive audio track 31');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(selected, '31');
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );
  testWidgets(
    'Windows timeline commits keyboard seeks and blocks guest seeking',
    (tester) async {
      var seeks = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      Future<void> pump(bool enabled) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WindowsPlayerTimeline(
              position: const Duration(minutes: 1),
              duration: const Duration(minutes: 20),
              focusNode: focus,
              enabled: enabled,
              onSeek: (_) => seeks++,
            ),
          ),
        ),
      );
      await pump(true);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(seeks, 1);
      await pump(false);
      await tester.tap(find.byKey(const ValueKey('windows-player-timeline')));
      await tester.pumpAndSettle();
      expect(seeks, 1);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );
  for (final size in [
    const Size(640, 400),
    const Size(1280, 720),
    const Size(1920, 1080),
  ]) {
    testWidgets(
      'Windows HUD is compact and retains every control at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final play = FocusNode();
        addTearDown(play.dispose);
        var saves = 0, picks = 0;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: RepaintBoundary(
                  key: const ValueKey('windows-hud-capture'),
                  child: TetoPlayerChrome(
                    engineKey: 'windows-test',
                    title: 'TetoTV · Episode 12',
                    streamLabel: 'Provider',
                    position: const Duration(minutes: 4),
                    duration: const Duration(minutes: 24),
                    isPlaying: true,
                    playFocusNode: play,
                    seekBackSeconds: 10,
                    seekForwardSeconds: 10,
                    onSeek: (_) {},
                    onRewind: () {},
                    onForward: () {},
                    onPlayPause: () {},
                    onPreviousEpisode: () {},
                    onNextEpisode: () {},
                    onPlaybackSpeed: () {},
                    onAudio: () {},
                    onSubtitles: () => picks++,
                    onSaveSeriesCaptions: () => saves++,
                    onPicture: () {},
                    onSources: () {},
                    onWatchTogether: () {},
                    onOptions: () {},
                    onDismiss: () {},
                    onBack: () {},
                    desktopControls: DesktopPlayerTools(
                      volume: const Stream<double>.empty(),
                      initialVolume: 80,
                      onVolume: (_) {},
                      onMute: () {},
                      onInteraction: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final hud = tester.getRect(
          find.byKey(const ValueKey('windows-player-hud')),
        );
        expect(hud.height, lessThan(180));
        expect(find.byType(WindowsPlayerTimeline), findsOneWidget);
        expect(find.textContaining('D-pad controls'), findsNothing);
        final cc = find.byKey(const ValueKey('player-control-CC'));
        await tester.ensureVisible(cc);
        await tester.pumpAndSettle();
        await tester.longPress(cc);
        await tester.pumpAndSettle();
        expect(saves, 1);
        expect(picks, 0);
        await tester.tap(cc);
        // Let the HUD's double-click disambiguation finish before asserting
        // the single-click action. Double-clicking HUD space must not toggle
        // the fullscreen gesture on the underlying video surface.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(picks, 1);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('windows-hud-capture')),
          'windows-hud-${size.width.round()}',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: windows,
    );
  }

  testWidgets(
    'TV CC hold saves without opening the normal picker',
    (tester) async {
      var saves = 0, picks = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: TetoPlayerControl(
                icon: Icons.closed_caption,
                label: 'CC',
                iconOnly: true,
                focusNode: focus,
                onPressed: () => picks++,
                onLongPress: () => saves++,
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 220));
      expect(saves, 1);
      expect(picks, 0);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 220));
      expect(picks, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Windows captions use a live vertical menu and series save action',
    (tester) async {
      final tracks = StreamController<List<SubtitleTrack>>.broadcast();
      addTearDown(tracks.close);
      Object? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showPlayerCaptionPicker(
                    context: context,
                    initialTracks: [],
                    tracks: tracks.stream,
                    currentTrack: () => SubtitleTrack.no(),
                    canSaveForSeries: true,
                  );
                },
                child: const Text('Open captions'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open captions'));
      await tester.pumpAndSettle();
      expect(find.byType(TetoCompactMenu<Object>), findsOneWidget);
      expect(find.text('Select with D-pad'), findsNothing);
      tracks.add([const SubtitleTrack('en-1', 'English CC', 'eng')]);
      await tester.pumpAndSettle();
      expect(find.text('English CC'), findsOneWidget);
      await tester.tap(find.text('Save captions for this series'));
      await tester.pumpAndSettle();
      expect(result, PlayerCaptionMenuAction.saveForSeries);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('speed menu supports mouse selection and Escape', (tester) async {
    double? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showPlayerPlaybackSpeedPicker(
                  context: context,
                  current: 1,
                );
              },
              child: const Text('Speed'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('windows-player-menu')), findsOneWidget);
    await tester.tap(find.text('1.5x'));
    await tester.pumpAndSettle();
    expect(result, 1.5);
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('windows-player-menu')), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: windows);
}
