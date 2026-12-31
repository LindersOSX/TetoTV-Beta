import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/player/presentation/windows_player_hud.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:anime_tv/features/player/presentation/desktop_player_tools.dart';
import 'package:anime_tv/features/player/presentation/tv_player_screen.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/episode_browser_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  home: DesktopInteractionScope(enabled: false, child: Scaffold(body: child)),
);

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  for (final size in [
    const Size(320, 240),
    const Size(640, 400),
    const Size(1280, 720),
  ]) {
    testWidgets(
      'Windows HUD and playback options fit $size with large text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final play = FocusNode();
        addTearDown(play.dispose);
        await tester.pumpWidget(
          ProviderScope(
            child: app(
              MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(1.5),
                ),
                child: TetoPlayerChrome(
                  engineKey: 'windows',
                  title: 'A long episode title for a small window',
                  streamLabel: 'Provider',
                  position: const Duration(minutes: 2),
                  duration: const Duration(minutes: 24),
                  isPlaying: true,
                  playFocusNode: play,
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
                  desktopControls: DesktopPlayerTools(
                    volume: const Stream.empty(),
                    initialVolume: 70,
                    onVolume: (_) {},
                    onMute: () {},
                    onInteraction: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('windows-player-hud')),
          findsOneWidget,
        );
        final hud = tester.getRect(
          find.byKey(const ValueKey('windows-player-hud')),
        );
        expect(hud.left, greaterThanOrEqualTo(0));
        expect(hud.bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          app(
            const PlayerPlaybackOptionsDialog(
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
              canOpenExternally: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TetoAnchoredPanel), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: windows,
    );
  }

  testWidgets(
    'original episode thumbnail cards have Windows context actions',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var plays = 0;
      await tester.pumpWidget(
        app(
          EpisodeBrowserDialog(
            anime: const AnimeSummary(
              id: 1,
              title: 'Test series',
              description: '',
              episodes: 6,
              score: null,
            ),
            selectedEpisode: 1,
            totalEpisodes: 6,
            embedded: true,
            onEpisodeSelected: (_) => plays++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('episode-browser-card-content-1')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(plays, 0);
      expect(find.text('Copy title'), findsOneWidget);
      expect(find.text('Copy description'), findsOneWidget);
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(plays, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: windows,
  );
  testWidgets(
    'TV-style Windows hover does not steal focus, scale or paint a TV ring',
    (tester) async {
      final a = FocusNode(), b = FocusNode();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await tester.pumpWidget(
        app(
          Row(
            children: [
              TvFocusable(
                focusNode: a,
                onPressed: () {},
                child: const SizedBox(width: 100, height: 80),
              ),
              TvFocusable(
                focusNode: b,
                onPressed: () {},
                child: const SizedBox(width: 100, height: 80),
              ),
            ],
          ),
        ),
      );
      a.requestFocus();
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(500, 200));
      await mouse.moveTo(const Offset(150, 40));
      await tester.pumpAndSettle();
      expect(a.hasFocus, isTrue);
      expect(b.hasFocus, isFalse);
      final containers = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .toList();
      final hover = containers[1].foregroundDecoration! as BoxDecoration;
      expect(hover.border!.top.color, Colors.transparent);
      expect(
        tester
            .widgetList<AnimatedScale>(find.byType(AnimatedScale))
            .every((widget) => widget.scale == 1),
        isTrue,
      );
      await mouse.removePointer();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focused = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where(
            (widget) =>
                (widget.foregroundDecoration! as BoxDecoration)
                    .border!
                    .top
                    .color !=
                Colors.transparent,
          );
      expect(focused, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
    variant: windows,
  );

  testWidgets('disabled Windows TV-style controls are skipped by Tab', (
    tester,
  ) async {
    final disabled = FocusNode(), enabled = FocusNode();
    addTearDown(disabled.dispose);
    addTearDown(enabled.dispose);
    await tester.pumpWidget(
      app(
        Row(
          children: [
            TvFocusable(
              enabled: false,
              focusNode: disabled,
              onPressed: () {},
              child: const Text('Disabled'),
            ),
            TvFocusable(
              focusNode: enabled,
              onPressed: () {},
              child: const Text('Enabled'),
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(disabled.hasFocus, isFalse);
    expect(enabled.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  }, variant: windows);

  for (final size in [
    const Size(320, 240),
    const Size(640, 400),
    const Size(1280, 720),
  ]) {
    testWidgets(
      'anchored menu stays inside resized window $size and Escape restores focus',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final node = FocusNode();
        addTearDown(node.dispose);
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => Align(
                alignment: Alignment.bottomLeft,
                child: TvFocusable(
                  focusNode: node,
                  onPressed: () => showTetoDialog<String>(
                    context: context,
                    builder: (_) => TetoCompactMenu<String>(
                      title: 'Audio',
                      icon: Icons.audiotrack,
                      selectedValue: 'English',
                      entries: [
                        for (var i = 0; i < 30; i++)
                          TetoCompactMenuEntry(value: '$i', label: 'Track $i'),
                      ],
                    ),
                  ),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final rect = tester.getRect(
          find.byKey(const ValueKey('windows-player-menu')),
        );
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(
          rect.left,
          lessThan(60),
          reason: 'opens near the initiating control, not always bottom-right',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('windows-player-menu')), findsNothing);
        expect(node.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: windows,
    );
  }

  testWidgets(
    'focused timeline supports precise steps, Shift steps, Home and End',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final seeks = <Duration>[];
      await tester.pumpWidget(
        app(
          WindowsPlayerTimeline(
            position: const Duration(seconds: 30),
            duration: const Duration(seconds: 60),
            enabled: true,
            focusNode: focus,
            onSeek: seeks.add,
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      expect(seeks, const [
        Duration(seconds: 31),
        Duration(seconds: 20),
        Duration.zero,
        Duration(seconds: 60),
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: windows,
  );

  testWidgets('open context menu keeps its action snapshot across refresh', (
    tester,
  ) async {
    var old = 0, replacement = 0;
    late StateSetter refresh;
    var changed = false;
    await tester.pumpWidget(
      app(
        StatefulBuilder(
          builder: (context, setState) {
            refresh = setState;
            return DesktopContextMenu(
              actions: [
                DesktopMenuAction(
                  'Open details',
                  Icons.info,
                  changed ? () => replacement++ : () => old++,
                  shortcut: 'Enter',
                ),
              ],
              child: const SizedBox(
                width: 180,
                height: 70,
                child: Text('Card'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Card'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    refresh(() => changed = true);
    await tester.pump();
    expect(find.text('Enter'), findsOneWidget);
    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(old, 1);
    expect(replacement, 0);
    expect(tester.takeException(), isNull);
  }, variant: windows);
}
