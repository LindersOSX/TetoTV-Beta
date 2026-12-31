import 'dart:convert';
import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/layout/interface_scaling.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe extends StatefulWidget {
  const _Probe({required this.onInit});
  final VoidCallback onInit;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  final text = TextEditingController(text: 'Keep this text');
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextField(autofocus: true, controller: text),
        const SizedBox(
          key: ValueKey('zoom-sized-target'),
          width: 80,
          height: 40,
        ),
      ],
    ),
  );
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets(
      'interface zoom keyboard policy and stable state on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var creations = 0;
        late BuildContext host;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => Consumer(
                builder: (context, ref, _) {
                  host = context;
                  return InterfaceScaleViewport(
                    mediaQuery: MediaQuery.of(context),
                    stableViewport: true,
                    scale: ref.watch(windowsUiScaleProvider),
                    child: DesktopWindowShortcuts(child: child!),
                  );
                },
              ),
              home: _Probe(onInit: () => creations++),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(host);
        Future<void> chord(
          LogicalKeyboardKey key, {
          bool shift = false,
          KeyEventDeviceType device = KeyEventDeviceType.keyboard,
        }) async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          if (shift) {
            await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          }
          if (device == KeyEventDeviceType.keyboard) {
            await tester.sendKeyEvent(key);
          } else {
            HardwareKeyboard.instance.handleKeyEvent(
              KeyDownEvent(
                physicalKey: PhysicalKeyboardKey.minus,
                logicalKey: key,
                timeStamp: Duration.zero,
                deviceType: device,
              ),
            );
            HardwareKeyboard.instance.handleKeyEvent(
              KeyUpEvent(
                physicalKey: PhysicalKeyboardKey.minus,
                logicalKey: key,
                timeStamp: Duration.zero,
                deviceType: device,
              ),
            );
          }
          if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
        }

        await chord(LogicalKeyboardKey.equal);
        expect(
          container.read(desktopPreferencesProvider).uiScale,
          platform == TargetPlatform.windows ? 1.1 : 1,
        );
        if (platform == TargetPlatform.windows) {
          expect(
            tester
                .getRect(find.byKey(const ValueKey('zoom-sized-target')))
                .width,
            closeTo(88, .01),
          );
          await chord(LogicalKeyboardKey.equal, shift: true);
          expect(container.read(desktopPreferencesProvider).uiScale, 1.25);
          await chord(LogicalKeyboardKey.numpadSubtract);
          expect(container.read(desktopPreferencesProvider).uiScale, 1.1);
          await chord(LogicalKeyboardKey.numpadAdd);
          expect(container.read(desktopPreferencesProvider).uiScale, 1.25);
          await chord(LogicalKeyboardKey.numpad0);
          expect(container.read(desktopPreferencesProvider).uiScale, 1);
          await chord(LogicalKeyboardKey.minus);
          expect(container.read(desktopPreferencesProvider).uiScale, .9);
          await chord(LogicalKeyboardKey.digit0);
          expect(container.read(desktopPreferencesProvider).uiScale, 1);
          await chord(
            LogicalKeyboardKey.minus,
            device: KeyEventDeviceType.gamepad,
          );
          expect(container.read(desktopPreferencesProvider).uiScale, 1);
          await Future.wait(
            List.generate(
              20,
              (_) => container
                  .read(desktopPreferencesProvider.notifier)
                  .changeUiScale(1),
            ),
          );
          expect(container.read(desktopPreferencesProvider).uiScale, 2);
          await Future.wait(
            List.generate(
              20,
              (_) => container
                  .read(desktopPreferencesProvider.notifier)
                  .changeUiScale(-1),
            ),
          );
          expect(container.read(desktopPreferencesProvider).uiScale, .75);
          await container
              .read(desktopPreferencesProvider.notifier)
              .changeUiScale(0);
          await tester.pumpAndSettle();
          final saved =
              jsonDecode(
                    (await const FlutterSecureStorage().read(
                      key: desktopPreferencesStorageKey,
                    ))!,
                  )
                  as Map;
          expect(saved['uiScale'], 1);
          expect(isPortableSettingsKey(desktopPreferencesStorageKey), isFalse);
        }
        expect(
          creations,
          1,
          reason: 'Zoom must not recreate an active route/player',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Keep this text',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
