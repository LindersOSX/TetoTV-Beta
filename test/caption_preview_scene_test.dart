import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/core/layout/interface_scaling.dart';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/features/player/presentation/caption_preview_scene.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final preset in [
    CaptionPositionPreset.top,
    CaptionPositionPreset.center,
    CaptionPositionPreset.raised,
    CaptionPositionPreset.bottom,
  ]) {
    testWidgets('preview anchors $preset inside the video frame', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 640,
              height: 360,
              child: CaptionPreviewScene(
                preferences: SettingsPreferences(
                  captionPosition: CaptionPosition.fromPreset(preset),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final frame = tester.getRect(
        find.byKey(const ValueKey('caption-preview-playback-viewport')),
      );
      final text = tester.getRect(
        find.byKey(const ValueKey('caption-preview-text')),
      );
      expect(text.top, greaterThanOrEqualTo(frame.top));
      expect(text.bottom, lessThanOrEqualTo(frame.bottom));
      final fraction = switch (preset) {
        CaptionPositionPreset.top => (text.top - frame.top) / frame.height,
        CaptionPositionPreset.center =>
          (text.center.dy - frame.top) / frame.height,
        _ => (text.bottom - frame.top) / frame.height,
      };
      expect(
        fraction,
        closeTo(CaptionPosition.fromPreset(preset).safePercent / 100, .01),
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('uses the captured scene, playback viewport and video fit', (
    tester,
  ) async {
    final frame = Uint8List.fromList(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 200,
            child: CaptionPreviewScene(
              preferences: const SettingsPreferences(),
              playbackFrame: frame,
              playbackViewport: const Size(960, 540),
              videoFit: BoxFit.cover,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('caption-preview-playback-frame')),
    );
    expect(image.fit, BoxFit.cover);
    expect(find.text('Sample scene'), findsNothing);
    expect(find.byKey(const ValueKey('caption-preview-text')), findsOneWidget);
    expect(
      tester.getSize(
        find.byKey(const ValueKey('caption-preview-playback-viewport')),
      ),
      const Size(960, 540),
    );
    expect(tester.takeException(), isNull);
  });
  for (final display in [const Size(1920, 1080), const Size(360, 800)]) {
    for (final scale in [.8, 1.2]) {
      testWidgets(
        'preview matches landscape viewport at $display and $scale zoom',
        (tester) async {
          tester.view.physicalSize = display;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) {
                  return InterfaceScaleViewport(
                    mediaQuery: MediaQuery.of(context),
                    scale: scale,
                    child: const Center(
                      child: SizedBox(
                        width: 300,
                        height: 180,
                        child: CaptionPreviewScene(
                          preferences: SettingsPreferences(
                            captionTextSize: 12,
                            captionOutlineColor: 0xFF2979FF,
                            captionOutlineWidth: 4,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          final scene = tester.getSize(
            find.byKey(const ValueKey('caption-preview-playback-viewport')),
          );
          expect(scene.width, closeTo(display.longestSide / scale, .01));
          expect(scene.height, closeTo(display.shortestSide / scale, .01));
          final text = tester.widget<Text>(
            find.byKey(const ValueKey('caption-preview-text')),
          );
          expect(text.style!.fontSize, 12);
          final outline = tester.widget<Text>(
            find.byKey(const ValueKey('caption-preview-outline')),
          );
          expect(outline.style!.foreground!.color.toARGB32(), 0xFF2979FF);
          expect(outline.style!.foreground!.strokeWidth, 4);
          final renderedScene = tester.getRect(
            find.byKey(const ValueKey('caption-preview-playback-viewport')),
          );
          expect(
            renderedScene.width / renderedScene.height,
            closeTo(scene.aspectRatio, .01),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('MPV reference sizing and outline Off are reflected in preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 640,
            height: 360,
            child: CaptionPreviewScene(
              preferences: SettingsPreferences(
                preferredPlayer: PreferredPlayer.mpv,
                captionOutlineWidth: 0,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('caption-preview-text')))
          .style!
          .fontSize,
      55,
    );
    expect(find.byKey(const ValueKey('caption-preview-outline')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
