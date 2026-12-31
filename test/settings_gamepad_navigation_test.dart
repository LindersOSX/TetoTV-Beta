import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _areas = ['appearance', 'playback', 'services', 'accounts', 'system'];

void _expectArea(WidgetTester tester, String area) {
  for (final candidate in _areas) {
    final areaWidget = tester.widget(
      find.byKey(ValueKey('settings-area-$candidate')),
    );
    if (areaWidget is TextButton) {
      // Windows uses a compact selected surface, not TV gradients.
      expect(
        areaWidget.style?.backgroundColor?.resolve({}) != null,
        candidate == area,
        reason: 'Only $area should be the selected Windows Settings page',
      );
      continue;
    }
    final surfaces = tester.widgetList<AnimatedContainer>(
      find.descendant(
        of: find.byKey(ValueKey('settings-area-$candidate')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(
      surfaces.any(
        (surface) =>
            surface.decoration is BoxDecoration &&
            (surface.decoration! as BoxDecoration).gradient != null,
      ),
      candidate == area,
      reason: 'Only $area should be the selected Settings page',
    );
  }
}

Future<void> _openSettings(WidgetTester tester) async {
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [isTelevisionProvider.overrideWithValue(true)],
      child: MaterialApp(
        builder: (_, child) => TvShortcuts(child: child!),
        home: const AccountsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final family in ['xbox', 'playstation', 'switch']) {
    testWidgets(
      '$family bumpers switch all Settings pages once and stop at the ends on Windows',
      (tester) async {
        var mask = 0;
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
              {'id': 1, 'family': family, 'buttons': mask, 'x': 0, 'y': 0},
            ],
          };
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(
            WindowsDesktopBridge.channel,
            null,
          ),
        );
        await _openSettings(tester);
        await tester.pump(const Duration(milliseconds: 40));

        Future<void> press(int bit, String area) async {
          mask = 1 << bit;
          await tester.pump(const Duration(milliseconds: 40));
          await tester.pumpAndSettle();
          _expectArea(tester, area);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'accounts.area.$area',
          );
          // Holding a bumper must not select another page.
          await tester.pump(const Duration(seconds: 1));
          _expectArea(tester, area);
          mask = 0;
          await tester.pump(const Duration(milliseconds: 40));
          await tester.pump();
        }

        _expectArea(tester, 'appearance');
        await press(9, 'appearance');
        for (final area in _areas.skip(1)) {
          // This must also work inside a Settings section, not just on a tab.
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          await press(10, area);
        }
        await press(10, 'system');
        for (final area in _areas.reversed.skip(1)) {
          await press(9, area);
        }

        // The fixed search header is outside the content's directional Focus.
        final search = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('settings-search-field')),
        );
        search.focusNode!.requestFocus();
        await tester.pump();
        await press(10, 'playback');

        // Dialogs and pushed screens must not change Settings underneath.
        final settingsContext = tester.element(find.byType(AccountsScreen));
        final dialog = showDialog<void>(
          context: settingsContext,
          builder: (_) => AlertDialog(
            title: const Text('Test dialog'),
            actions: [TextButton(onPressed: () {}, child: const Text('Keep'))],
          ),
        );
        await tester.pumpAndSettle();
        mask = 1 << 10;
        await tester.pump(const Duration(milliseconds: 40));
        await tester.pumpAndSettle();
        _expectArea(tester, 'playback');
        expect(find.text('Test dialog'), findsOneWidget);
        mask = 0;
        await tester.pump(const Duration(milliseconds: 40));
        Navigator.of(settingsContext).pop();
        await tester.pumpAndSettle();
        await dialog;

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'native shoulder keys switch pages but keyboard media keys do not',
    (tester) async {
      await _openSettings(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaFastForward);
      await tester.pumpAndSettle();
      _expectArea(tester, 'appearance');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonRight1);
      await tester.pumpAndSettle();
      _expectArea(tester, 'playback');
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.gameButtonRight1);
      await tester.pumpAndSettle();
      _expectArea(tester, 'playback');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonRight1);
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonLeft1);
      await tester.pumpAndSettle();
      _expectArea(tester, 'appearance');
      expect(
        tester
            .widget<TvFocusable>(
              find.byKey(const ValueKey('settings-area-appearance')),
            )
            .focusNode!
            .hasFocus,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
