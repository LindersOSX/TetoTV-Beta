import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/settings/presentation/keyboard_shortcuts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final size in [const Size(640, 480), const Size(1280, 800)]) {
    testWidgets(
      'record keys, show conflicts, disable and reset at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var nativeCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(WindowsDesktopBridge.channel, (
              call,
            ) async {
              if (call.method == 'setFullscreen') {
                nativeCalls++;
                return true;
              }
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(WindowsDesktopBridge.channel, null),
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (_, child) =>
                  DesktopWindowShortcuts(child: TvShortcuts(child: child!)),
              home: const KeyboardShortcutsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KeyboardShortcutsScreen)),
        );
        await tester.enterText(
          find.byKey(const ValueKey('keyboard-shortcut-search')),
          'Mute',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shortcut-edit-mute')));
        await tester.pumpAndSettle();
        expect(container.read(desktopShortcutCaptureProvider), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('shortcut-capture-error')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('shortcut-capture-save')),
              )
              .onPressed,
          isNull,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump();
        expect(
          nativeCalls,
          0,
          reason: 'Recording fullscreen must not toggle it',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('shortcut-capture-error')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('shortcut-capture-save')));
        await tester.pumpAndSettle();
        expect(
          container
              .read(desktopShortcutsProvider)[DesktopShortcutAction.mute]
              ?.key,
          LogicalKeyboardKey.keyU,
        );
        expect(container.read(desktopShortcutCaptureProvider), isFalse);
        await tester.tap(find.byKey(const ValueKey('shortcut-edit-mute')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(container.read(desktopShortcutCaptureProvider), isFalse);
        expect(
          container
              .read(desktopShortcutsProvider)[DesktopShortcutAction.mute]
              ?.key,
          LogicalKeyboardKey.keyU,
        );
        await tester.tap(find.byKey(const ValueKey('shortcut-edit-mute')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Disable'));
        await tester.pumpAndSettle();
        expect(
          container.read(desktopShortcutsProvider)[DesktopShortcutAction.mute],
          isNull,
        );
        await tester.tap(find.byKey(const ValueKey('shortcut-reset-mute')));
        await tester.pumpAndSettle();
        expect(
          container.read(desktopShortcutsProvider)[DesktopShortcutAction.mute],
          DesktopShortcutAction.mute.defaultChord,
        );
        await container
            .read(desktopShortcutsProvider.notifier)
            .rebind(DesktopShortcutAction.mute, null);
        await tester.pump();
        await tester.tap(find.text('Reset all'));
        await tester.pumpAndSettle();
        expect(
          container.read(desktopShortcutsProvider)[DesktopShortcutAction.mute],
          isNull,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Reset all'));
        await tester.pumpAndSettle();
        expect(
          container.read(desktopShortcutsProvider)[DesktopShortcutAction.mute],
          DesktopShortcutAction.mute.defaultChord,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
