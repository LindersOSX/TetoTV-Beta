import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/player/presentation/desktop_playback_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'desktop fields are editable as soon as keyboard focus arrives',
    (tester) async {
      final text = TextEditingController();
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: TvTextInput(
                controller: text,
                focusNode: focus,
                labelText: 'Source URL',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      focus.requestFocus();
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.readOnly, isFalse);
      expect(field.enableInteractiveSelection, isTrue);
      await tester.enterText(
        find.byType(TextField),
        'https://example.org/manifest.json',
      );
      expect(text.text, 'https://example.org/manifest.json');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'desktop player shortcuts preserve gamepad navigation and ignore dialogs',
    (tester) async {
      var seek = 0, volume = 0.0, fullscreen = 0, mute = 0;
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopInteractionScope(
            enabled: true,
            child: DesktopPlaybackShortcuts(
              onToggle: () {},
              onSeek: (value) => seek += value,
              onVolume: (value) => volume += value,
              onFullscreen: () => fullscreen++,
              onMute: () => mute++,
              child: Builder(
                builder: (context) {
                  page = context;
                  return const Scaffold(body: SizedBox());
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(fullscreen, 1);
      expect(mute, 1);
      expect(seek, 1);
      expect(volume, 5);
      const physical = PhysicalKeyboardKey(0xff000001);
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: physical,
          logicalKey: LogicalKeyboardKey.arrowRight,
          timeStamp: Duration.zero,
          deviceType: KeyEventDeviceType.gamepad,
        ),
      );
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyUpEvent(
          physicalKey: physical,
          logicalKey: LogicalKeyboardKey.arrowRight,
          timeStamp: Duration(milliseconds: 1),
          deviceType: KeyEventDeviceType.gamepad,
        ),
      );
      expect(seek, 1);
      showDialog<void>(
        context: page,
        builder: (_) => const AlertDialog(content: Text('Audio menu')),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      expect(fullscreen, 1);
      Navigator.of(page).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'F11 is separate from TV mode and Escape dismisses dialog before fullscreen',
    (tester) async {
      var nativeFullscreen = false;
      var changes = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WindowsDesktopBridge.channel, (call) async {
            if (call.method == 'setFullscreen') {
              nativeFullscreen = (call.arguments as Map)['enabled'] as bool;
              changes++;
              return nativeFullscreen;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(WindowsDesktopBridge.channel, null),
      );
      late BuildContext page;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: DesktopWindowShortcuts(
              child: Builder(
                builder: (context) {
                  page = context;
                  return Scaffold(
                    body: TextButton(
                      autofocus: true,
                      onPressed: () {},
                      child: const Text('Player'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      await tester.pump();
      expect(nativeFullscreen, isTrue);
      expect(changes, 1);
      final container = ProviderScope.containerOf(page);
      expect(container.read(desktopPreferencesProvider).tvMode, isTrue);
      showDialog<void>(
        context: page,
        builder: (_) => AlertDialog(
          content: TextButton(
            autofocus: true,
            onPressed: () {},
            child: const Text('Menu choice'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(nativeFullscreen, isTrue);
      expect(changes, 1);
      if (find.text('Menu choice').evaluate().isNotEmpty) {
        Navigator.of(page).pop();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Player'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(nativeFullscreen, isFalse);
      expect(changes, 2);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
