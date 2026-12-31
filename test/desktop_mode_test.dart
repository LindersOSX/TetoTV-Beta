import 'dart:convert';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_preferences_panel.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('mode policy', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
    test(
      'Windows keeps the TV interface regardless of native viewport category',
      () async {
        final container = ProviderContainer(
          overrides: [
            startupDeviceCategoryProvider.overrideWith(
              (_) => AndroidDeviceCategory.television,
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(desktopPreferencesProvider.notifier).load();
        expect(
          container.read(adaptiveUiTargetProvider),
          AdaptiveUiTarget.television,
        );
        expect(container.read(isTelevisionProvider), isTrue);
      },
    );
    test(
      'Legacy desktop preferences cannot re-enable the retired UI',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await container
            .read(desktopPreferencesProvider.notifier)
            .update(tvMode: true);
        expect(
          container.read(adaptiveUiTargetProvider),
          AdaptiveUiTarget.television,
        );
        final next = DesktopPreferencesController(const FlutterSecureStorage());
        addTearDown(next.dispose);
        await next.load();
        expect(next.state.tvMode, isTrue);
        await container
            .read(desktopPreferencesProvider.notifier)
            .update(tvMode: false);
        expect(
          container.read(adaptiveUiTargetProvider),
          AdaptiveUiTarget.television,
        );
        expect(isPortableSettingsKey(desktopPreferencesStorageKey), isFalse);
      },
    );
    test(
      'rapid preference changes retain both fields in serialized storage',
      () async {
        final controller = DesktopPreferencesController(
          const FlutterSecureStorage(),
        );
        addTearDown(controller.dispose);
        await controller.load();
        await Future.wait([
          controller.update(sidebarCollapsed: true),
          controller.update(posterSize: 180),
        ]);
        final saved =
            jsonDecode(
                  (await const FlutterSecureStorage().read(
                    key: desktopPreferencesStorageKey,
                  ))!,
                )
                as Map;
        expect(saved['sidebarCollapsed'], isTrue);
        expect(saved['posterSize'], 180);
      },
    );
    test('malformed saved preferences safely use TV defaults', () async {
      FlutterSecureStorage.setMockInitialValues({
        desktopPreferencesStorageKey: '{broken',
      });
      final controller = DesktopPreferencesController(
        const FlutterSecureStorage(),
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state.loaded, isTrue);
      expect(controller.state.tvMode, isTrue);
    });
    test(
      'invalid poster size is bounded and Android remains device classified',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          desktopPreferencesStorageKey: '{"tvMode":true,"posterSize":999999}',
        });
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final container = ProviderContainer(
          overrides: [
            startupDeviceCategoryProvider.overrideWith(
              (_) => AndroidDeviceCategory.mobile,
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(desktopPreferencesProvider.notifier).load();
        expect(container.read(desktopPreferencesProvider).posterSize, 150);
        expect(
          container.read(adaptiveUiTargetProvider),
          AdaptiveUiTarget.mobile,
        );
      },
    );
  });
  testWidgets(
    'desktop pointer hover does not steal text-input focus',
    (tester) async {
      final textFocus = FocusNode();
      final actionFocus = FocusNode();
      addTearDown(textFocus.dispose);
      addTearDown(actionFocus.dispose);
      var secondary = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: DesktopInteractionScope(
            enabled: true,
            child: Scaffold(
              body: Column(
                children: [
                  TextField(focusNode: textFocus),
                  TvFocusable(
                    key: const ValueKey('hover-target'),
                    focusNode: actionFocus,
                    onPressed: () {},
                    onLongPress: () => secondary++,
                    child: const SizedBox(width: 200, height: 50),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      textFocus.requestFocus();
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(700, 400));
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('hover-target'))),
      );
      await tester.pump();
      expect(textFocus.hasFocus, isTrue);
      await tester.tap(
        find.byKey(const ValueKey('hover-target')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      expect(secondary, 1);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Windows panel only exposes PC features, not a desktop layout toggle',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: DesktopPreferencesPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('windows-tv-mode-toggle')),
        findsNothing,
      );
      expect(find.text('Poster size'), findsNothing);
      expect(
        find.byKey(const ValueKey('windows-close-to-tray')),
        findsOneWidget,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DesktopPreferencesPanel)),
      );
      expect(container.read(desktopPreferencesProvider).tvMode, isTrue);
      expect(
        find.text(
          'Saved on this PC only. TetoTV keeps its TV-style interface.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
