import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/poster_metadata_overlay.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/catalog/presentation/poster_audio_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'TetoDevanagari',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final language in AppLanguage.values) {
    for (final width in [100.0, 140.0]) {
      testWidgets(
        'audio tags share the score/year strip at $width in ${language.name}',
        (tester) async {
          final scope = tester.ensureSemantics();
          final catalog = AnimeDubCatalog(dubbedIds: {1}, uncertainIds: {3});
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                animeDubCatalogProvider.overrideWith((_) async => catalog),
              ],
              child: MaterialApp(
                theme: AppTheme.dark,
                locale: language.locale,
                supportedLocales: TetoLocalizations.supportedLocales,
                localizationsDelegates: const [
                  TetoLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: width,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          PosterAnimeMetadataOverlay(
                            score: 7,
                            releaseYear: 2017,
                            status: 'FINISHED',
                            malId: 1,
                            countryOfOrigin: 'JP',
                          ),
                          SizedBox(height: 10),
                          PosterAnimeMetadataOverlay(
                            score: 7,
                            releaseYear: 2017,
                            status: 'RELEASING',
                            malId: 2,
                            countryOfOrigin: 'JP',
                          ),
                          SizedBox(height: 10),
                          PosterAnimeMetadataOverlay(
                            score: 7,
                            releaseYear: 2017,
                            status: 'FINISHED',
                            malId: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('DUB/SUB'), findsNWidgets(2));
          expect(find.text('SUB'), findsOneWidget);
          expect(find.text('DUB'), findsNothing);
          final rows = find.byType(PosterAnimeMetadataOverlay);
          for (final row in rows.evaluate()) {
            final of = find.byWidget(row.widget);
            final score = find.descendant(of: of, matching: find.text('★7.0'));
            final year = find.descendant(of: of, matching: find.text('2017'));
            final audio = find.descendant(
              of: of,
              matching: find.textContaining(RegExp(r'^(SUB|DUB|DUB/SUB)$')),
            );
            expect(
              tester.getRect(score).right,
              lessThanOrEqualTo(tester.getRect(year).left),
            );
            expect(
              tester.getRect(year).right,
              lessThanOrEqualTo(tester.getRect(audio).left),
            );
            expect(
              tester.getRect(audio).center.dy,
              closeTo(tester.getRect(year).center.dy, .1),
            );
            expect(
              tester.getRect(year).center.dy,
              closeTo(tester.getRect(score).center.dy, .1),
            );
            expect(tester.getSize(of).width, width);
          }
          expect(find.byType(TvFocusable), findsNothing);
          expect(tester.takeException(), isNull);
          scope.dispose();
        },
      );
    }
  }

  testWidgets(
    'every enabled poster keeps SUB when dub metadata is unconfirmed',
    (tester) async {
      var lookups = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDubCatalogProvider.overrideWith((_) async {
              lookups++;
              return AnimeDubCatalog(dubbedIds: {1}, uncertainIds: {3});
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: const [
                  PosterAnimeMetadataOverlay(
                    status: 'NOT_YET_RELEASED',
                    malId: 1,
                    hasJapaneseVoiceCast: true,
                  ),
                  PosterAnimeMetadataOverlay(
                    status: 'FINISHED',
                    malId: -1,
                    hasJapaneseVoiceCast: true,
                  ),
                  PosterAnimeMetadataOverlay(
                    status: 'FINISHED',
                    malId: 1,
                    showAudio: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(lookups, 1);
      expect(find.byType(PosterMetadataOverlay), findsNWidgets(2));
      expect(find.text('SUB'), findsOneWidget);
      expect(find.text('DUB/SUB'), findsOneWidget);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDubCatalogProvider.overrideWith(
              (_) async => AnimeDubCatalog(dubbedIds: {1}, uncertainIds: {3}),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  PosterAnimeMetadataOverlay(
                    status: 'FINISHED',
                    malId: 3,
                    hasJapaneseVoiceCast: true,
                  ),
                  PosterAnimeMetadataOverlay(status: 'FINISHED', malId: 4),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SUB'), findsNWidgets(2));
      expect(find.text('DUB'), findsNothing);
      expect(find.text('DUB/SUB'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'metadata loading and failure never change poster size or navigation',
    (tester) async {
      final pending = Completer<AnimeDubCatalog?>();
      final boundary = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDubCatalogProvider.overrideWith((_) => pending.future),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: RepaintBoundary(
                key: boundary,
                child: CatalogGrid(
                  showEpisodeCounts: true,
                  items: const [
                    AnimeSummary(
                      id: 10,
                      idMal: 1,
                      title: 'Both versions',
                      description: '',
                      episodes: 12,
                      score: 8,
                      seasonYear: 2017,
                      durationMinutes: 25,
                      status: 'FINISHED',
                      hasJapaneseVoiceCast: true,
                    ),
                    AnimeSummary(
                      id: 20,
                      idMal: 2,
                      title: 'Original version',
                      description: '',
                      episodes: 24,
                      score: 7,
                      status: 'RELEASING',
                      hasJapaneseVoiceCast: true,
                    ),
                    AnimeSummary(
                      id: 30,
                      idMal: 1,
                      title: 'English dub listed',
                      description: '',
                      episodes: 12,
                      score: 8,
                      status: 'FINISHED',
                    ),
                  ],
                  titlePreference: TitleLanguagePreference.english,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final cards = find.byType(TvFocusable);
      final sizes = [
        for (final card in cards.evaluate())
          tester.getSize(find.byWidget(card.widget)),
      ];
      final focused = FocusManager.instance.primaryFocus;
      pending.complete(AnimeDubCatalog(dubbedIds: {1}));
      await tester.pumpAndSettle();
      expect([
        for (final card in cards.evaluate())
          tester.getSize(find.byWidget(card.widget)),
      ], sizes);
      expect(FocusManager.instance.primaryFocus, focused);
      expect(find.text('DUB/SUB'), findsNWidgets(2));
      expect(find.text('12 episodes • 25m'), findsOneWidget);
      expect(find.text('24 episodes'), findsOneWidget);
      expect(find.text('25m'), findsNothing);
      final audio = find.text('DUB/SUB').first;
      final strip = find.ancestor(
        of: audio,
        matching: find.byType(PosterMetadataOverlay),
      );
      expect(strip, findsOneWidget);
      expect(
        tester.getRect(strip).contains(tester.getRect(audio).center),
        isTrue,
      );
      final poster = find
          .ancestor(of: audio, matching: find.byType(Stack))
          .first;
      final status = find.descendant(
        of: poster,
        matching: find.byType(PosterAiringStatusBadge),
      );
      expect(
        tester.getRect(audio).top,
        greaterThan(tester.getRect(status).bottom),
      );
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('CAPTURE_POSTER_AUDIO')) {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await render.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final directory = Directory('build/thumbnail-polish-visuals');
          await directory.create(recursive: true);
          await File(
            '${directory.path}/catalog-badges.png',
          ).writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
}
