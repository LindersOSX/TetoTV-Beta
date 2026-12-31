import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/teto_status_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final custom = AppThemePalette.fromSeeds(
    background: const Color(0xFF102030),
    surface: const Color(0xFF203040),
    accent: const Color(0xFF284864),
    primaryText: const Color(0xFFF3F8FC),
    mutedText: const Color(0xFFABC0D0),
  );

  test('status foregrounds remain legible on their tinted surfaces', () {
    for (final palette in [AppThemePalette.defaults, custom]) {
      for (final tone in TetoStatusTone.values) {
        final background = tone.surface(palette);
        expect(
          contrastRatio(tone.text(palette), background),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(tone.foreground(palette), background),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
    expect(
      TetoStatusTone.warning.surface(custom),
      isNot(TetoStatusTone.warning.surface(AppThemePalette.defaults)),
    );
  });

  testWidgets('long status and recovery controls fit a narrow viewport', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkFor(custom),
        home: Scaffold(
          body: TetoStatusBanner(
            tone: TetoStatusTone.warning,
            title: 'Saved locally',
            message:
                'These changes have not synced with your tracking service.',
            actions: [
              TetoRetryButton(
                label: 'Retry sync',
                onPressed: () => retried = true,
                compact: true,
              ),
              TetoRetryButton(
                label: 'Refresh',
                onPressed: () {},
                compact: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(TetoStatusTone.warning.icon), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Retry sync'));
    expect(retried, isTrue);
  });
}
