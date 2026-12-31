import 'dart:async';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/player/presentation/desktop_player_tools.dart';
import 'package:anime_tv/features/player/presentation/player_surface_interactions.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final desktop in [true, false]) {
    testWidgets('surface click/double-click stay distinct (desktop=$desktop)', (
      tester,
    ) async {
      var playback = 0;
      var hud = 0;
      var doubleTaps = 0;
      var control = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayerSurfaceInteractions(
              desktop: desktop,
              onTogglePlayback: () => playback++,
              onToggleHud: () => hud++,
              onDoubleTap: () => doubleTaps++,
              onDoubleTapDown: (_) {},
              onPointerActivity: () {},
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Colors.black),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: TextButton(
                      onPressed: () => control++,
                      child: const Text('HUD control'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(const Offset(100, 100));
      await tester.pump(const Duration(milliseconds: 350));
      expect(playback, desktop ? 1 : 0);
      expect(hud, desktop ? 0 : 1);
      await tester.tapAt(const Offset(100, 100));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(100, 100));
      await tester.pump(const Duration(milliseconds: 350));
      expect(doubleTaps, 1);
      expect(playback, desktop ? 1 : 0);
      await tester.tap(find.text('HUD control'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(control, 1);
      expect(playback, desktop ? 1 : 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final size in [const Size(640, 400), const Size(1280, 720)]) {
    testWidgets('desktop volume/fullscreen/back belong to the HUD at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playFocus = FocusNode();
      addTearDown(playFocus.dispose);
      final volume = StreamController<double>.broadcast();
      addTearDown(volume.close);
      var pauses = 0;
      var back = 0;
      var mute = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: PlayerSurfaceInteractions(
                desktop: true,
                onTogglePlayback: () => pauses++,
                onToggleHud: () {},
                onDoubleTap: () {},
                onDoubleTapDown: (_) {},
                onPointerActivity: () {},
                child: TetoPlayerChrome(
                  engineKey: 'desktop',
                  title:
                      'Long example episode title that should fit inside the player HUD',
                  streamLabel: 'Provider',
                  position: Duration.zero,
                  duration: const Duration(minutes: 24),
                  isPlaying: true,
                  playFocusNode: playFocus,
                  seekBackSeconds: 10,
                  seekForwardSeconds: 10,
                  onSeek: (_) {},
                  onRewind: () {},
                  onPlayPause: () => pauses++,
                  onForward: () {},
                  onAudio: () {},
                  onSubtitles: () {},
                  onPicture: () {},
                  onOptions: () {},
                  onDismiss: () {},
                  onBack: () => back++,
                  desktopControls: DesktopPlayerTools(
                    volume: volume.stream,
                    initialVolume: 70,
                    onVolume: (_) {},
                    onMute: () => mute++,
                    onInteraction: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final panel = tester.getRect(
        find.byKey(const ValueKey('desktop-bottom-player-chrome')),
      );
      final tools = tester.getRect(find.byType(DesktopPlayerTools));
      expect(panel.contains(tools.center), isTrue);
      expect(find.text('Provider'), findsOneWidget);
      await tester.tap(find.byTooltip('Mute / unmute (M)'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(mute, 1);
      expect(pauses, 0);
      await tester.tap(find.byTooltip('Back'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(back, 1);
      expect(pauses, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
