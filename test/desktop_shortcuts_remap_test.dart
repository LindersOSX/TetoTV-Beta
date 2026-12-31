import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_page_header.dart';
import 'package:anime_tv/features/player/presentation/desktop_playback_shortcuts.dart';
import 'package:anime_tv/features/settings/presentation/keyboard_shortcuts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets(
    'shortcuts use the shared Settings header and reset confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const KeyboardShortcutsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TetoPageHeader), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(KeyboardShortcutsScreen)),
      );
      const action = DesktopShortcutAction.mute;
      const override = ShortcutChord(LogicalKeyboardKey.keyU);
      await container
          .read(desktopShortcutsProvider.notifier)
          .rebind(action, override);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reset all'));
      await tester.pumpAndSettle();
      final dialog = find.byType(TetoConfirmationDialog);
      Finder actionLabel(String text) =>
          find.descendant(of: dialog, matching: find.text(text));
      await tester.tap(actionLabel('Cancel'));
      await tester.pumpAndSettle();
      expect(container.read(desktopShortcutsProvider)[action], override);

      await tester.tap(find.text('Reset all'));
      await tester.pumpAndSettle();
      await tester.tap(actionLabel('Reset all'));
      await tester.pumpAndSettle();
      expect(
        container.read(desktopShortcutsProvider)[action],
        action.defaultChord,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'custom Back navigates safely and zoom remapping removes its old key',
    (tester) async {
      final navigation = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navigation,
            theme: AppTheme.dark,
            builder: (_, child) =>
                DesktopWindowShortcuts(child: TvShortcuts(child: child!)),
            home: const Scaffold(body: Text('Home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      navigation.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: TextButton(
              autofocus: true,
              onPressed: () {},
              child: const Text('Details'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.text('Details')),
      );
      final shortcuts = container.read(desktopShortcutsProvider.notifier);
      await shortcuts.rebind(
        DesktopShortcutAction.back,
        const ShortcutChord(LogicalKeyboardKey.keyB, alt: true),
      );
      await shortcuts.rebind(
        DesktopShortcutAction.zoomIn,
        const ShortcutChord(LogicalKeyboardKey.keyZ, alt: true),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(container.read(desktopPreferencesProvider).uiScale, 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(container.read(desktopPreferencesProvider).uiScale, 1.1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'playback uses live remaps and exempts editing and capture',
    (tester) async {
      var plays = 0, mutes = 0, audio = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            builder: (_, child) => DesktopWindowShortcuts(
              child: DesktopInteractionScope(enabled: true, child: child!),
            ),
            home: DesktopPlaybackShortcuts(
              onToggle: () => plays++,
              onMute: () => mutes++,
              onAudio: () => audio++,
              child: Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      autofocus: true,
                      onPressed: () {},
                      child: const Text('HUD'),
                    ),
                    TextField(focusNode: focus),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DesktopPlaybackShortcuts)),
      );
      final controller = container.read(desktopShortcutsProvider.notifier);
      await controller.rebind(
        DesktopShortcutAction.playPause,
        const ShortcutChord(LogicalKeyboardKey.keyK),
      );
      await controller.rebind(
        DesktopShortcutAction.mute,
        const ShortcutChord(LogicalKeyboardKey.keyU),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(plays, 0);
      expect(mutes, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(plays, 1);
      expect(mutes, 1);
      expect(audio, 1);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      expect(plays, 1);
      focus.unfocus();
      await tester.pump();
      container.read(desktopShortcutCaptureProvider.notifier).state = true;
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      expect(plays, 1);
      container.read(desktopShortcutCaptureProvider.notifier).state = false;
      await controller.rebind(DesktopShortcutAction.playPause, null);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      expect(plays, 1);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'fullscreen and search stop using old keys after remapping',
    (tester) async {
      var nativeCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WindowsDesktopBridge.channel, (call) async {
            if (call.method == 'setFullscreen') {
              nativeCalls++;
              return true;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(WindowsDesktopBridge.channel, null),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: Focus(autofocus: true, child: Text('Home')),
            ),
          ),
          GoRoute(
            path: '/search',
            builder: (_, _) => const Scaffold(body: Text('TV search')),
          ),
          GoRoute(
            path: '/settings/accounts',
            builder: (_, _) => const Text('Settings'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.dark,
            routerConfig: router,
            builder: (_, child) => DesktopWindowShortcuts(child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.text('Home')),
      );
      final controller = container.read(desktopShortcutsProvider.notifier);
      await controller.rebind(
        DesktopShortcutAction.fullscreen,
        const ShortcutChord(LogicalKeyboardKey.f10),
      );
      await controller.rebind(
        DesktopShortcutAction.search,
        const ShortcutChord(LogicalKeyboardKey.keyG, control: true),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      expect(nativeCalls, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      expect(nativeCalls, 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/search');
      expect(find.text('TV search'), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop-frame')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
