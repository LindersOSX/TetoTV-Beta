import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:anime_tv/features/settings/presentation/device_setup_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'device_setup_controller_test.dart' show windowsProfile;

void main() {
  test('all Windows calibration copy is translated in five languages', () {
    for (final language in AppLanguage.values.where(
      (value) => value != AppLanguage.english,
    )) {
      final localizations = TetoLocalizations(language);
      for (final text in const [
        'Windows PC',
        'Windows could not check decoder support',
        'Windows could not check the current display',
        'Windows could not check the default audio output',
        'Use MPV with automatic hardware decoding; support varies by stream and active GPU.',
        'Could not save recommendation. Please try again.',
      ]) {
        expect(
          localizations.text(text),
          isNot(text),
          reason: '${language.name}: $text',
        );
      }
    }
  });

  for (final available in [true, false]) {
    testWidgets(
      'Windows calibration has correct labels and save availability=$available',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = _SetupFixture(windowsProfile(probed: available));
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const DeviceSetupScreen()),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [deviceSetupProvider.overrideWith((_) => controller)],
            child: MaterialApp.router(
              theme: AppTheme.dark,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Windows PC'), findsOneWidget);
        expect(find.textContaining('Android'), findsNothing);
        expect(find.textContaining('1080p H.264 releases'), findsNothing);
        final save = find.ancestor(
          of: find.text('Save recommendation'),
          matching: find.byType(TvFocusable),
        );
        expect(tester.widget<TvFocusable>(save).enabled, available);
        await tester.tap(find.text('Save recommendation'), warnIfMissed: available);
        await tester.pumpAndSettle();
        expect(controller.saved, available ? 1 : 0);
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('failed save stays on screen with a retry notice', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = _SetupFixture(windowsProfile(), failSave: true);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const DeviceSetupScreen()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deviceSetupProvider.overrideWith((_) => controller)],
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save recommendation'));
    await tester.pump();
    expect(
      find.text('Could not save recommendation. Please try again.'),
      findsOneWidget,
    );
    expect(find.byType(DeviceSetupScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
  });
}

class _SetupFixture extends DeviceSetupController {
  _SetupFixture(this.profile, {this.failSave = false})
    : super(const FlutterSecureStorage());
  final TvDeviceProfile profile;
  final bool failSave;
  int saved = 0;
  @override
  Future<void> scan() async {
    state = DeviceSetupState(report: buildDeviceCalibrationReport(profile));
  }

  @override
  Future<void> markCompleted() async {
    if (!state.report!.canSave) return;
    if (failSave) throw StateError('save failed');
    saved++;
    state = state.copyWith(previouslyCompleted: true);
  }
}
