import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/tv/windows_gamepad_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final family in ['xbox', 'playstation', 'switch']) {
    test('$family Select/Back use the correct face-button labels', () {
      final events = <(GamepadAction, GamepadKeyPhase)>[];
      final input = GamepadInputController((a, p) => events.add((a, p)));
      void update(int mask, [int ms = 0]) => input.update(
        [GamepadSample(id: 1, family: family, buttons: mask)],
        foreground: true,
        now: Duration(milliseconds: ms),
      );
      update(0);
      update(1 << (family == 'switch' ? 1 : 0));
      expect(events, [
        (GamepadAction.select, GamepadKeyPhase.down),
        (GamepadAction.select, GamepadKeyPhase.up),
      ]);
      update(1 << (family == 'switch' ? 1 : 0), 1000);
      expect(events.length, 2, reason: 'held Select never clicks through');
      update(0);
      update(1 << (family == 'switch' ? 0 : 1));
      expect(events.skip(2), [
        (GamepadAction.back, GamepadKeyPhase.down),
        (GamepadAction.back, GamepadKeyPhase.up),
      ]);
    });
  }

  test('new controller and focus return require neutral input', () {
    final events = <(GamepadAction, GamepadKeyPhase)>[];
    final input = GamepadInputController((a, p) => events.add((a, p)));
    const held = GamepadSample(id: 1, family: 'xbox', buttons: 1);
    const neutral = GamepadSample(id: 1, family: 'xbox');
    input.update([held], foreground: true, now: Duration.zero);
    expect(events, isEmpty);
    input.update([neutral], foreground: true, now: Duration.zero);
    input.update([held], foreground: true, now: Duration.zero);
    expect(events.length, 2);
    input.update([held], foreground: false, now: Duration.zero);
    input.update([held], foreground: true, now: Duration.zero);
    expect(events.length, 2);
    input.update([neutral], foreground: true, now: Duration.zero);
    input.update([held], foreground: true, now: Duration.zero);
    expect(events.length, 4);
  });

  test('stick dead zone, repeat timing and unplug release are bounded', () {
    final events = <(GamepadAction, GamepadKeyPhase)>[];
    final input = GamepadInputController((a, p) => events.add((a, p)));
    void stick(int x, int ms) => input.update(
      [GamepadSample(id: 1, family: 'playstation', x: x)],
      foreground: true,
      now: Duration(milliseconds: ms),
    );
    stick(0, 0);
    stick(10000, 0);
    expect(events, isEmpty);
    stick(16000, 0);
    stick(15000, 399);
    expect(events, [(GamepadAction.right, GamepadKeyPhase.down)]);
    stick(15000, 400);
    stick(15000, 519);
    expect(events.length, 2);
    stick(15000, 520);
    expect(events.last, (GamepadAction.right, GamepadKeyPhase.repeat));
    input.update([], foreground: true, now: const Duration(milliseconds: 550));
    expect(events.last, (GamepadAction.right, GamepadKeyPhase.up));
    expect(events.length, 4);
    input.reset();
    expect(events.length, 4);
  });

  test('multiple controllers cannot duplicate Select or oppose directions', () {
    final events = <(GamepadAction, GamepadKeyPhase)>[];
    final input = GamepadInputController((a, p) => events.add((a, p)));
    input.update(
      [
        const GamepadSample(id: 1, family: 'xbox'),
        const GamepadSample(id: 2, family: 'playstation'),
      ],
      foreground: true,
      now: Duration.zero,
    );
    input.update(
      [
        const GamepadSample(id: 1, family: 'xbox', buttons: 1 | (1 << 13)),
        const GamepadSample(
          id: 2,
          family: 'playstation',
          buttons: 1 | (1 << 14),
        ),
      ],
      foreground: true,
      now: Duration.zero,
    );
    expect(events, [
      (GamepadAction.select, GamepadKeyPhase.down),
      (GamepadAction.select, GamepadKeyPhase.up),
    ]);
  });

  test('shoulders, captions, menu and stick click reach player shortcuts', () {
    final events = <GamepadAction>[];
    final input = GamepadInputController((a, p) {
      if (p == GamepadKeyPhase.down) events.add(a);
    });
    input.update(
      [const GamepadSample(id: 1, family: 'switch')],
      foreground: true,
      now: Duration.zero,
    );
    input.update(
      [
        const GamepadSample(
          id: 1,
          family: 'switch',
          buttons: (1 << 2) | (1 << 6) | (1 << 8) | (1 << 9) | (1 << 10),
        ),
      ],
      foreground: true,
      now: Duration.zero,
    );
    expect(events.toSet(), {
      GamepadAction.captions,
      GamepadAction.menu,
      GamepadAction.playPause,
      GamepadAction.rewind,
      GamepadAction.forward,
    });
  });

  test('untrusted native samples are bounded and validated', () {
    const valid = {'id': 1, 'family': 'xbox', 'buttons': 0, 'x': 0, 'y': 0};
    expect(GamepadSample.parse(valid), isNotNull);
    for (final invalid in [
      null,
      {...valid, 'id': -1},
      {...valid, 'x': 32768},
      {...valid, 'buttons': 0xffff},
      {...valid, 'family': 'untrusted'},
    ]) {
      expect(GamepadSample.parse(invalid), isNull);
    }
  });

  testWidgets(
    'native gamepad polling moves focus and selects once',
    (tester) async {
      var mask = 0;
      var selected = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (
        call,
      ) async {
        if (call.method != 'pollGamepads') return null;
        return {
          'available': true,
          'foreground': true,
          'controllers': [
            {'id': 1, 'family': 'xbox', 'buttons': mask, 'x': 0, 'y': 0},
          ],
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          WindowsDesktopBridge.channel,
          null,
        ),
      );
      final first = FocusNode();
      final second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => TvShortcuts(child: child!),
          home: Scaffold(
            body: Row(
              children: [
                ElevatedButton(
                  autofocus: true,
                  focusNode: first,
                  onPressed: () {},
                  child: const Text('First'),
                ),
                ElevatedButton(
                  focusNode: second,
                  onPressed: () => selected++,
                  child: const Text('Second'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      mask = 1 << 14;
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      expect(second.hasFocus, isTrue);
      mask = 1;
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      expect(selected, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(selected, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        HardwareKeyboard.instance.physicalKeysPressed.where(
          (key) =>
              key.usbHidUsage >= 0xff000001 && key.usbHidUsage <= 0xff00000b,
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
