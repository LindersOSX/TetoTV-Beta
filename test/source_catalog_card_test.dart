import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  for (final (size, scale, locale) in [
    (const Size(960, 540), 1.0, const Locale('en')),
    (const Size(1280, 720), 1.0, const Locale('en')),
    (const Size(390, 844), 1.0, const Locale('de')),
    (const Size(390, 844), 1.5, const Locale('de')),
  ]) {
    testWidgets('source cards keep bottom actions readable at $size scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          locale: locale,
          supportedLocales: TetoLocalizations.supportedLocales,
          localizationsDelegates: const [
            TetoLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: RepaintBoundary(
              key: const ValueKey('cards-capture'),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Builder(
                    builder: (context) => Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final brand in ['Seanime', 'Aniyomi', 'Seanime 2'])
                          SizedBox(
                            width:
                                (size.width -
                                    32 -
                                    12 *
                                        (SourceCatalogCard.columnsFor(
                                              size.width - 32,
                                            ) -
                                            1)) /
                                SourceCatalogCard.columnsFor(size.width - 32),
                            child: SourceCatalogCard(
                              uniformHeight: true,
                              key: ValueKey('card-$brand'),
                              title: brand == 'Aniyomi'
                                  ? 'Short title'
                                  : '$brand example with a very long source title that wraps and then truncates',
                              subtitle: 'Author • EN • v1.0.1',
                              host: 'raw.githubusercontent.com',
                              technology: brand.startsWith('Seanime')
                                  ? 'Seanime'
                                  : brand,
                              audioSupport: brand == 'Aniyomi'
                                  ? SourceAudioSupport.notReported
                                  : brand == 'Seanime'
                                  ? SourceAudioSupport.both
                                  : SourceAudioSupport.dub,
                              action: FilledButton.icon(
                                key: ValueKey('install-$brand'),
                                onPressed: () {},
                                icon: const Icon(Icons.download),
                                label: Text(context.tr('Install'), maxLines: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final context = tester.element(find.byType(SourceBrandLogo).first);
        await Future.wait([
          precacheImage(
            const ResizeImage(
              AssetImage('assets/branding/seanime_source.png'),
              width: 128,
            ),
            context,
          ),
          precacheImage(
            const ResizeImage(
              AssetImage('assets/branding/aniyomi_source.png'),
              width: 128,
            ),
            context,
          ),
        ]);
      });
      await tester.pump();
      for (final brand in ['Seanime', 'Aniyomi']) {
        final card = tester.getRect(find.byKey(ValueKey('card-$brand')));
        final action = tester.getRect(find.byKey(ValueKey('install-$brand')));
        final title = tester.getRect(
          find.text(
            brand == 'Aniyomi'
                ? 'Short title'
                : '$brand example with a very long source title that wraps and then truncates',
          ),
        );
        expect(action.top, greaterThan(title.bottom));
        expect(card.bottom - action.bottom, lessThan(25));
        expect(card.right - action.right, lessThan(25));
        expect(action.height, greaterThanOrEqualTo(48));
      }
      expect(find.byType(SourceBrandLogo), findsNWidgets(3));
      final cardHeights = [
        for (final brand in ['Seanime', 'Aniyomi', 'Seanime 2'])
          tester.getSize(find.byKey(ValueKey('card-$brand'))).height,
      ];
      expect(cardHeights.toSet(), hasLength(1));
      if (size.width >= 840) {
        final actionBottoms = [
          for (final brand in ['Seanime', 'Aniyomi', 'Seanime 2'])
            tester.getRect(find.byKey(ValueKey('install-$brand'))).bottom,
        ];
        expect(actionBottoms.toSet(), hasLength(1));
      }
      expect(find.text('AVAILABLE'), findsNothing);
      expect(find.text('ANIME STREAM • WEB STREAMS'), findsNothing);
      if (size.width >= 840) {
        final first = tester.getRect(
          find.byKey(const ValueKey('card-Seanime')),
        );
        final third = tester.getRect(
          find.byKey(const ValueKey('card-Seanime 2')),
        );
        expect(third.top, first.top);
        expect(third.right, lessThanOrEqualTo(size.width - 15));
        expect(SourceCatalogCard.columnsFor(size.width - 32), 3);
      } else {
        expect(SourceCatalogCard.columnsFor(size.width - 32), 1);
      }
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('cards-capture')),
        'compact-cards-${size.width.toInt()}-$scale-${locale.languageCode}',
      );
    });
  }
}
