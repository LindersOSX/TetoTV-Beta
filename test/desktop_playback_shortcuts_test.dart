import 'package:anime_tv/features/player/presentation/desktop_playback_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Space toggles once per press, never activates a focused HUD button',
    (tester) async {
      var toggles = 0, activations = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopPlaybackShortcuts(
            onToggle: () => toggles++,
            child: Scaffold(
              body: TextButton(
                autofocus: true,
                onPressed: () => activations++,
                child: const Text('Next episode'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(toggles, 1);
      expect(activations, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 2);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Space respects typing, dialogs and disabled recovery states',
    (tester) async {
      var toggles = 0;
      final text = TextEditingController();
      addTearDown(text.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopPlaybackShortcuts(
            onToggle: () => toggles++,
            child: Scaffold(body: TextField(controller: text, autofocus: true)),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 0);
      FocusManager.instance.primaryFocus?.unfocus();
      final ctx = tester.element(find.byType(Scaffold));
      showDialog<void>(
        context: ctx,
        builder: (_) => const AlertDialog(content: Text('Options')),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 0);
      Navigator.of(ctx).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopPlaybackShortcuts(
            enabled: false,
            onToggle: () => toggles++,
            child: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 0);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
