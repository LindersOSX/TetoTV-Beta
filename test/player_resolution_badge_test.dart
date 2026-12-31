import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/player/presentation/desktop_mini_player_chrome.dart';
import 'package:anime_tv/features/player/presentation/player_resolution_badge.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);
  for (final (width, height, label) in [
    (3840, 2160, '4K'),
    (4096, 2160, '4K'),
    (2560, 1440, '1440p'),
    (1920, 1080, '1080p'),
    (1280, 720, '720p'),
    (854, 480, '480p'),
    (640, 360, '360p'),
    (7680, 4320, '8K'),
    (1080, 1920, '1080p'),
    (1920, 800, '800p'),
    (2560, 1600, '1600p'),
  ]) {
    test(
      'decoder pixels $width × $height display $label without up-tiering',
      () {
        final resolution = PlayerVideoResolution.fromDimensions(width, height)!;
        expect(resolution.label, label);
        expect(resolution.width, width);
        expect(resolution.height, height);
      },
    );
  }
  for (final (width, height) in [
    (null, null),
    (1920, null),
    (null, 1080),
    (0, 1080),
    (1920, 0),
    (-1, 1080),
  ]) {
    test('unknown/invalid $width × $height does not invent a resolution', () {
      expect(PlayerVideoResolution.fromDimensions(width, height), isNull);
    });
  }

  test('both engines use live decoder parameters, not filename quality', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    expect(source, contains('stream: player.stream.videoParams,'));
    expect(source, contains('key: ObjectKey(player),'));
    expect(source, contains('initialData: player.state.videoParams,'));
    expect(source, contains('videoSnapshot.data?.w'));
    expect(source, contains('videoSnapshot.data?.h'));
  });

  testWidgets(
    'live dimensions update and reset without an extra focus target',
    (tester) async {
      final controller = StreamController<VideoParams>();
      addTearDown(controller.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: StreamBuilder<VideoParams>(
                stream: controller.stream,
                builder: (context, snapshot) {
                  final resolution = PlayerVideoResolution.fromDimensions(
                    snapshot.data?.w,
                    snapshot.data?.h,
                  );
                  return resolution == null
                      ? const SizedBox.shrink()
                      : PlayerResolutionBadge(resolution: resolution);
                },
              ),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('player-resolution-pill')),
        findsNothing,
      );
      for (final (height, label) in [
        (1080, '1080p'),
        (720, '720p'),
        (2160, '4K'),
      ]) {
        controller.add(VideoParams(w: height * 16 ~/ 9, h: height));
        await tester.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
      }
      final tooltip = tester.widget<Tooltip>(
        find.descendant(
          of: find.byType(PlayerResolutionBadge),
          matching: find.byType(Tooltip),
        ),
      );
      expect(tooltip.message, 'Current video resolution: 4K (3840 × 2160)');
      expect(
        find.descendant(
          of: find.byType(PlayerResolutionBadge),
          matching: find.byType(Focus),
        ),
        findsNothing,
      );
      controller.add(const VideoParams());
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-resolution-pill')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    for (final (size, scale) in [
      (const Size(1280, 720), 1.0),
      (const Size(960, 540), 1.0),
      (const Size(640, 360), 1.0),
      (const Size(390, 844), 1.0),
      (const Size(960, 540), 2.0),
      (const Size(390, 844), 2.0),
    ]) {
      testWidgets(
        'resolution pill fits $platform $size text $scale with party status',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final focus = FocusNode();
          addTearDown(focus.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark,
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: RepaintBoundary(
                    key: const ValueKey('resolution-preview'),
                    child: _chrome(focus, party: true),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('player-resolution-pill')),
            findsOneWidget,
          );
          expect(find.text('1080p'), findsOneWidget);
          final pillRect = tester.getRect(
            find.byKey(const ValueKey('player-resolution-pill')),
          );
          expect(pillRect.top, lessThan(size.height * .3));
          final group = find.byKey(
            const ValueKey('resolution-test-watch-party-overlay'),
          );
          expect(
            find.descendant(of: group, matching: find.text('1080p')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: group, matching: find.text('3 watching')),
            findsOneWidget,
          );
          expect(pillRect.left, greaterThanOrEqualTo(0));
          expect(pillRect.right, lessThanOrEqualTo(size.width));
          expect(tester.takeException(), isNull);
          if (size == const Size(1280, 720) && scale == 1) {
            await captureSetupSourcesWidget(
              tester,
              find.byKey(const ValueKey('resolution-preview')),
              'resolution-${platform.name}',
            );
          }
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  }

  testWidgets(
    'resolution is absent before metadata even when the release claims 4K',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(body: _chrome(focus, unknown: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-resolution-pill')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Windows mini player keeps its resolution pill compact',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(480, 270));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: RepaintBoundary(
                key: const ValueKey('mini-resolution-preview'),
                child: DesktopMiniPlayerChrome(
                  title: 'My Dress-Up Darling • Episode 5',
                  playing: true,
                  locked: false,
                  position: const Duration(minutes: 4),
                  duration: const Duration(minutes: 24),
                  onPlay: () {},
                  onSeek: (_) {},
                  onMute: () {},
                  onBack: () {},
                  videoResolution: PlayerVideoResolution.fromDimensions(
                    3840,
                    2160,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('4K'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('mini-resolution-preview')),
        'resolution-windows-mini',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final language in AppLanguage.values) {
    test('resolution description translates in ${language.code}', () {
      const source =
          'Current video resolution: {resolution} ({width} × {height})';
      final translated = TetoLocalizations(
        language,
      ).text(source, {'resolution': '4K', 'width': 3840, 'height': 2160});
      expect(translated, contains('4K'));
      expect(translated, contains('3840 × 2160'));
      expect(translated, isNot(contains('{')));
      if (language.code != 'en') {
        expect(translated, isNot(startsWith('Current video resolution:')));
      }
    });
  }
}

Widget _chrome(FocusNode focus, {bool party = false, bool unknown = false}) =>
    TetoPlayerChrome(
      engineKey: 'resolution-test',
      title: 'My Dress-Up Darling • Episode 5',
      streamLabel: unknown ? 'Release claims 4K' : 'Real-Debrid',
      videoResolution: unknown
          ? null
          : PlayerVideoResolution.fromDimensions(1920, 1080),
      partyStatus: party ? 'Watch Party • Connected' : null,
      watchingCount: party ? 3 : null,
      position: const Duration(minutes: 4),
      duration: const Duration(minutes: 24),
      isPlaying: true,
      playFocusNode: focus,
      seekBackSeconds: 10,
      seekForwardSeconds: 10,
      onSeek: (_) {},
      onRewind: () {},
      onPlayPause: () {},
      onForward: () {},
      onAudio: () {},
      onSubtitles: () {},
      onPicture: () {},
      onOptions: () {},
      onDismiss: () {},
      onPlaybackSpeed: () {},
      onWatchTogether: () {},
    );
