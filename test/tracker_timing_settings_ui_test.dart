import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/presentation/accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('new tracker timing defaults to 75% and keeps a later choice', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AccountsScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    final picker = find.byKey(
      const ValueKey('settings-tracking-update-threshold'),
    );
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: picker, matching: find.text('After 75%')),
      findsOneWidget,
    );
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('When playback starts'),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountsScreen)),
    );
    await container.read(settingsPreferencesProvider.notifier).load();
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: picker, matching: find.text('When playback starts')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'existing tracker timing picker preserves 90% and saves a percentage choice',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'tracking_episode_update_threshold': 'nearlyFinished',
      });
      addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: AccountsScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      final picker = find.byKey(
        const ValueKey('settings-tracking-update-threshold'),
      );
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: picker, matching: find.text('After 90%')),
        findsOneWidget,
      );
      await tester.tap(picker);
      await tester.pumpAndSettle();
      for (final label in [
        'When playback starts',
        'After 50%',
        'After 75%',
        'After 90%',
        'At episode end',
      ]) {
        expect(
          find.descendant(of: find.byType(Dialog), matching: find.text(label)),
          findsOneWidget,
        );
      }
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('After 75%'),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AccountsScreen)),
      );
      expect(
        container.read(settingsPreferencesProvider).trackerUpdateThreshold,
        TrackerUpdateThreshold.threeQuarters,
      );
      await container.read(settingsPreferencesProvider.notifier).load();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: picker, matching: find.text('After 75%')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
