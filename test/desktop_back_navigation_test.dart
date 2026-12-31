import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.backspace]) {
    testWidgets('${key.keyLabel} goes back from a focused player control', (
      tester,
    ) async {
      final navigator = await _openPlayer(tester);
      expect(navigator.canPop(), isTrue);

      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();

      expect(find.text('Show details'), findsOneWidget);
      expect(find.text('Player'), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('${key.keyLabel} respects the player safe-exit PopScope', (
      tester,
    ) async {
      var exitRequests = 0;
      await _openPlayer(tester, onExitRequested: () => exitRequests++);

      await tester.sendKeyDownEvent(key);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();

      expect(exitRequests, 1);
      expect(find.text('Player'), findsOneWidget);
      expect(find.text('Show details'), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('${key.keyLabel} closes a modal before leaving playback', (
      tester,
    ) async {
      var exitRequests = 0;
      await _openPlayer(tester, onExitRequested: () => exitRequests++);
      final playerContext = tester.element(find.text('Player'));
      final modal = showPlayerExitConfirmation(playerContext);
      await tester.pumpAndSettle();
      expect(find.text('Continue watching'), findsOneWidget);

      await tester.sendKeyDownEvent(key);
      await tester.pumpAndSettle();
      // The key-up now lands on playback, not on the dismissed dialog.
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();

      expect(await modal, isNot(true));
      expect(exitRequests, 0);
      expect(find.text('Continue watching'), findsNothing);
      expect(find.text('Player'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets(
      '${key.keyLabel} reaches the player when its HUD is hidden',
      (tester) async {
        var exitRequests = 0;
        await _openPlayer(
          tester,
          onExitRequested: () => exitRequests++,
          surfaceFocused: true,
        );

        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();

        expect(exitRequests, 1);
        expect(tester.takeException(), isNull);
      },
      variant: windows,
    );
  }

  testWidgets(
    'Backspace edits a focused text field without leaving its route',
    (tester) async {
      final text = TextEditingController(text: 'Teto');
      addTearDown(text.dispose);
      final navigator = await _openPlayer(tester, text: text);
      await tester.tap(find.byType(TextField));
      text.selection = const TextSelection.collapsed(offset: 4);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();

      expect(text.text, 'Tet');
      expect(navigator.canPop(), isTrue);
      expect(find.text('Player'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('Escape works while a text field has focus', (tester) async {
    final text = TextEditingController(text: 'Teto');
    addTearDown(text.dispose);
    await _openPlayer(tester, text: text);
    await tester.tap(find.byType(TextField));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('Show details'), findsOneWidget);
    expect(text.text, 'Teto');
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('modified Backspace does not unexpectedly leave playback', (
    tester,
  ) async {
    var exitRequests = 0;
    await _openPlayer(tester, onExitRequested: () => exitRequests++);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(exitRequests, 0);
    expect(find.text('Player'), findsOneWidget);
  }, variant: windows);

  testWidgets('desktop back keys do not close the application root', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const _FocusablePage(label: 'Show details')));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();

    expect(find.text('Show details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets(
    'Android keyboard and remote Back behavior is unchanged',
    (tester) async {
      var exitRequests = 0;
      await _openPlayer(tester, onExitRequested: () => exitRequests++);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(exitRequests, 0);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(exitRequests, 1);
      expect(find.text('Player'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

Widget _app(Widget home) => MaterialApp(
  builder: (_, child) => TvShortcuts(child: child!),
  home: home,
);

Future<NavigatorState> _openPlayer(
  WidgetTester tester, {
  VoidCallback? onExitRequested,
  bool surfaceFocused = false,
  TextEditingController? text,
}) async {
  await tester.pumpWidget(_app(const _FocusablePage(label: 'Show details')));
  await tester.pumpAndSettle();
  final navigator = Navigator.of(tester.element(find.text('Show details')));
  navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => PopScope<void>(
        canPop: onExitRequested == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) onExitRequested?.call();
        },
        child: _FocusablePage(
          label: 'Player',
          surfaceFocused: surfaceFocused,
          text: text,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return navigator;
}

class _FocusablePage extends StatelessWidget {
  const _FocusablePage({
    required this.label,
    this.surfaceFocused = false,
    this.text,
  });

  final String label;
  final bool surfaceFocused;
  final TextEditingController? text;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Focus(
      autofocus: surfaceFocused,
      child: Column(
        children: [
          Text(label),
          if (!surfaceFocused)
            ElevatedButton(
              autofocus: true,
              onPressed: () {},
              child: const Text('Pause'),
            ),
          if (text != null) TextField(controller: text),
        ],
      ),
    ),
  );
}
