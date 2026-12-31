import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));

  for (final language in AppLanguage.values) {
    test('source setup copy is translated into ${language.code}', () {
      final ui = TetoLocalizations(language);
      for (final text in [
        StreamSourceSetupNotice.title,
        StreamSourceSetupNotice.message,
        StreamSourceSetupNotice.pluginInstructions,
        'Only add sources you trust and are authorized to use.',
        'Each Watch Party device needs its own sources.',
        'Your torrent manifest is configured. Connect a debrid account or enable Direct torrent in Streaming sources to play its releases.',
        'Your configured web sources did not return a playable stream for this episode. Check them in Manage sources or try again.',
      ]) {
        expect(ui.text(text), isNotEmpty);
        if (language.code != 'en') expect(ui.text(text), isNot(text));
      }
    });

    for (final width in [320.0, 960.0]) {
      testWidgets('source guidance wraps in ${language.code} at $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 540));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            locale: language.locale,
            supportedLocales: TetoLocalizations.supportedLocales,
            localizationsDelegates: const [
              TetoLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: MediaQuery.withClampedTextScaling(
                  minScaleFactor: 1.4,
                  maxScaleFactor: 1.4,
                  child: const StreamSourceSetupNotice(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            TetoLocalizations(language).text(StreamSourceSetupNotice.message),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
