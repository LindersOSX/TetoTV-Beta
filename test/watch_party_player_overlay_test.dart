import 'dart:io';

import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final engine in ['mpv', 'media3']) {
    testWidgets('$engine party summary moves above an unchanged bottom HUD', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_app(engine, focus, party: false));
      await tester.pumpAndSettle();
      final panel = find.byKey(ValueKey('$engine-bottom-player-chrome'));
      final panelRect = tester.getRect(panel);
      const labels = [
        'Previous Episode',
        'Back 10s',
        'Pause',
        'Forward 30s',
        'Next Episode',
        'Playback Speed',
        'Audio',
        'CC',
        'Picture',
        'Sources',
        'Watch Party',
        'Options',
      ];
      final rects = {
        for (final label in labels)
          label: tester.getRect(find.byKey(ValueKey('player-control-$label'))),
      };
      await tester.pumpWidget(_app(engine, focus));
      await tester.pumpAndSettle();
      expect(tester.getRect(panel), panelRect);
      for (final label in labels) {
        expect(
          tester.getRect(find.byKey(ValueKey('player-control-$label'))),
          rects[label],
          reason: label,
        );
      }
      final overlay = find.byKey(ValueKey('$engine-watch-party-overlay'));
      expect(
        tester.getRect(find.byKey(ValueKey('$engine-source-badge'))).right,
        closeTo(rects['Options']!.right, .01),
        reason: 'both engines align the source badge with the final HUD button',
      );
      final overlayRect = tester.getRect(overlay);
      expect(overlayRect.right, 1872);
      expect(overlayRect.top, 28);
      expect(overlayRect.bottom, lessThan(panelRect.top));
      expect(find.descendant(of: panel, matching: overlay), findsNothing);
      expect(
        find.descendant(of: panel, matching: find.text('TorBox stream')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.text(engine.toUpperCase())),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.text('2 watching')),
        findsNothing,
      );
      expect(find.text('2 watching'), findsOneWidget);
      expect(find.bySemanticsLabel('2 people watching'), findsOneWidget);
      expect(
        find.ancestor(of: overlay, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      expect(
        find.descendant(of: overlay, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [
    const Size(960, 540),
    const Size(430, 932),
    const Size(660, 360),
  ]) {
    testWidgets('party summary fits $size with safe area and larger text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(_app('media3', focus, scale: 1.8, safe: true));
      await tester.pumpAndSettle();
      final rect = tester.getRect(
        find.byKey(const ValueKey('media3-watch-party-overlay')),
      );
      expect(rect.left, greaterThanOrEqualTo(12));
      expect(rect.right, lessThanOrEqualTo(size.width - 20));
      expect(rect.top, greaterThanOrEqualTo(24));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('party summary hides with HUD and is absent outside a party', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app('mpv', focus));
    expect(
      find.byKey(const ValueKey('mpv-watch-party-overlay')),
      findsOneWidget,
    );
    await tester.pumpWidget(_app('mpv', focus, visible: false));
    await tester.pumpAndSettle();
    final chromeOpacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('mpv-watch-party-overlay')),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
    expect(chromeOpacity.opacity, 0);
    await tester.pumpWidget(_app('mpv', focus, party: false));
    expect(find.byKey(const ValueKey('mpv-watch-party-overlay')), findsNothing);
  });

  test('confirmed host exit signals browsing before native release', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    final exitStart = source.indexOf('if (exit == true)');
    final exit = source.substring(
      exitStart,
      source.indexOf('} else', exitStart),
    );
    expect(
      exit.indexOf('hostStartedBrowsing(_watchPartyPlayback)'),
      lessThan(exit.indexOf('_prepareForEngineHandoff(position)')),
    );
    expect(exit, isNot(contains('await _publishHost')));
    expect(source.contains('partyStatus: watchPartyPlayerStatus('), isTrue);
    expect(source.contains('watchingCount: _watchPartyWatchingCount'), isTrue);
  });
}

Widget _app(
  String engine,
  FocusNode focus, {
  bool party = true,
  bool visible = true,
  bool safe = false,
  double scale = 1,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        padding: safe
            ? const EdgeInsets.only(top: 24, right: 20)
            : EdgeInsets.zero,
      ),
      child: Scaffold(
        body: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 100),
          child: IgnorePointer(
            ignoring: !visible,
            child: TetoPlayerChrome(
              engineKey: engine,
              title: 'DAN DA DAN • Episode 10',
              streamLabel: 'TorBox stream',
              partyStatus: party ? 'PARTY 23456789 • HOST' : null,
              watchingCount: party ? 2 : null,
              position: const Duration(minutes: 11),
              duration: const Duration(minutes: 24),
              isPlaying: true,
              playFocusNode: focus,
              seekBackSeconds: 10,
              seekForwardSeconds: 30,
              onSeek: (_) {},
              onRewind: () {},
              onPlayPause: () {},
              onForward: () {},
              onPreviousEpisode: () {},
              onNextEpisode: () {},
              onAudio: () {},
              onSubtitles: () {},
              onPicture: () {},
              onPlaybackSpeed: () {},
              onSources: () {},
              onWatchTogether: () {},
              onOptions: () {},
              onDismiss: () {},
            ),
          ),
        ),
      ),
    ),
  ),
);
