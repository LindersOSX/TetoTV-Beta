import 'dart:async';

import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/player/presentation/player_caption_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);
  test(
    'available caption tracks exclude auto and retain an active sidecar',
    () {
      final external = SubtitleTrack.uri(
        'https://example.invalid/subtitle.srt',
      );
      final tracks = availablePlayerCaptionTracks([
        SubtitleTrack.auto(),
        SubtitleTrack.no(),
        const SubtitleTrack('1', 'English', 'en'),
      ], external);
      expect(tracks.map((track) => track.id), ['no', '1', external.id]);
      expect(availablePlayerCaptionTracks([], SubtitleTrack.auto()).length, 1);
    },
  );

  test('untrusted track lists are bounded', () {
    final tracks = availablePlayerCaptionTracks([
      for (var i = 0; i < 500; i++) SubtitleTrack('$i', 'Caption $i', 'en'),
    ], SubtitleTrack.no());
    expect(tracks.length, 129);
  });

  test(
    'active tracks beyond the bound survive and duplicate IDs are removed',
    () {
      final active = const SubtitleTrack('999', 'Active caption', 'en');
      final tracks = availablePlayerCaptionTracks([
        const SubtitleTrack('1', 'English', 'en'),
        const SubtitleTrack('1', 'Duplicate', 'en'),
        for (var i = 2; i < 1000; i++) SubtitleTrack('$i', 'Caption $i', 'en'),
      ], active);
      expect(tracks.where((track) => track.id == '1'), hasLength(1));
      expect(tracks.last, active);
      expect(tracks.length, lessThanOrEqualTo(130));
    },
  );

  for (final size in [
    const Size(1280, 720),
    const Size(390, 844),
    const Size(320, 640),
    const Size(844, 390),
  ]) {
    testWidgets(
      'CC opens immediately and Studio is remote reachable at $size',
      (tester) async {
        final h = await _pumpPicker(tester, size);
        await tester.tap(find.text('Open CC'));
        await tester.pumpAndSettle();
        expect(find.text('Closed captions'), findsOneWidget);
        expect(
          find.textContaining('No selectable caption tracks yet.'),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(find.text('Caption Studio'), findsOneWidget);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('caption-picker-capture')),
          'player-cc-${size.width.round()}',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(h.result, PlayerCaptionMenuAction.studio);
        expect(find.byKey(const ValueKey('player-track-picker')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('CC fits a small phone with larger accessibility text', (
    tester,
  ) async {
    await _pumpPicker(tester, const Size(320, 640), textScale: 1.5);
    await tester.tap(find.text('Open CC'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Caption Studio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'late tracks update the already open CC menu and select correctly',
    (tester) async {
      final h = await _pumpPicker(tester, const Size(1280, 720));
      await tester.tap(find.text('Open CC'));
      await tester.pumpAndSettle();
      h.tracks.add([const SubtitleTrack('7', 'English CC', 'en')]);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No selectable caption tracks yet.'),
        findsNothing,
      );
      expect(find.text('English CC'), findsOneWidget);
      await tester.tap(find.text('English CC'));
      await tester.pumpAndSettle();
      expect(h.result, '7');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Off remains selectable with live subtitle discovery', (
    tester,
  ) async {
    final h = await _pumpPicker(tester, const Size(1280, 720));
    h.current = const SubtitleTrack('7', 'English CC', 'en');
    await tester.tap(find.text('Open CC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(h.result, 'no');
    expect(tester.takeException(), isNull);
  });

  testWidgets('CC shows the episode fallback until the saved role arrives', (
    tester,
  ) async {
    final h = await _pumpPicker(
      tester,
      const Size(390, 844),
      savedSeriesTrack: (
        language: 'eng',
        role: CaptionTrackPreference.signsAndSongs,
      ),
    );
    h.current = const SubtitleTrack('7', 'English Full', 'en');
    await tester.tap(find.text('Open CC'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Using English Full for this episode only.'),
      findsOneWidget,
    );
    expect(find.textContaining('Signs & Songs'), findsOneWidget);
    h.tracks.add([
      h.current,
      const SubtitleTrack('8', 'English Signs & Songs', 'en'),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('for this episode only'), findsNothing);
    expect(find.text('English Signs & Songs'), findsOneWidget);
  });

  testWidgets('CC exposes a dedicated global-defaults action for series', (
    tester,
  ) async {
    final h = await _pumpPicker(
      tester,
      const Size(1280, 720),
      savedSeriesTrack: (
        language: 'eng',
        role: CaptionTrackPreference.signsAndSongs,
      ),
      canUseGlobalDefaults: true,
    );
    await tester.tap(find.text('Open CC'));
    await tester.pumpAndSettle();
    final global = find.text('Use global caption defaults');
    await tester.ensureVisible(global);
    await tester.pumpAndSettle();
    await tester.tap(global);
    await tester.pumpAndSettle();
    expect(h.result, PlayerCaptionMenuAction.useGlobalDefaults);
  });
}

class _PickerHarness {
  final tracks = StreamController<List<SubtitleTrack>>.broadcast();
  SubtitleTrack current = SubtitleTrack.no();
  Object? result;
}

Future<_PickerHarness> _pumpPicker(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
  SeriesCaptionTrackIntent? savedSeriesTrack,
  bool canUseGlobalDefaults = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final h = _PickerHarness();
  addTearDown(h.tracks.close);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('caption-picker-capture'),
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                h.result = await showPlayerCaptionPicker(
                  context: context,
                  initialTracks: [],
                  tracks: h.tracks.stream,
                  currentTrack: () => h.current,
                  preferenceScope: savedSeriesTrack == null
                      ? null
                      : CaptionPreferenceScope.series,
                  savedSeriesTrack: savedSeriesTrack,
                  canUseGlobalDefaults: canUseGlobalDefaults,
                );
              },
              child: const Text('Open CC'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return h;
}
