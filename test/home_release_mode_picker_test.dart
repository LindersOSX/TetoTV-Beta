import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/home/presentation/home_release_mode_picker.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every release mode and its explanation are translated', () {
    for (final language in AppLanguage.values.where(
      (item) => item != AppLanguage.english,
    )) {
      final l10n = TetoLocalizations(language);
      for (final mode in HomeReleaseMode.values) {
        expect(l10n.text(mode.label), isNotEmpty);
        expect(l10n.text(mode.description), isNot(mode.description));
      }
      expect(
        l10n.text('Latest releases on Home'),
        isNot('Latest releases on Home'),
      );
    }
  });
  for (final size in [
    const Size(360, 740),
    const Size(844, 390),
    const Size(960, 540),
    const Size(1920, 1080),
  ]) {
    testWidgets('release picker wraps and applies at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var mode = HomeReleaseMode.all;
      final focus = FocusNode(debugLabel: 'fixture.mode');
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: HomeReleaseModeButton(
                  focusNode: focus,
                  mode: mode,
                  onChanged: (next) => setState(() => mode = next),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(HomeReleaseModeButton));
      await tester.pumpAndSettle();
      expect(find.text('Latest releases on Home'), findsOneWidget);
      expect(find.textContaining('AniList and MAL'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final option = find.byKey(
        const ValueKey('home-release-mode-suggestions'),
      );
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(mode, HomeReleaseMode.suggestions);
      expect(focus.hasFocus, isTrue);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('selected mode is focused and Escape cancels without changes', (
    tester,
  ) async {
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Center(
            child: HomeReleaseModeButton(
              mode: HomeReleaseMode.myLists,
              onChanged: (_) => changes++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(HomeReleaseModeButton));
    await tester.pumpAndSettle();
    final selected = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('home-release-mode-myLists')),
    );
    expect(selected.autofocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(changes, 0);
    expect(find.byType(Dialog), findsNothing);
  });
}
