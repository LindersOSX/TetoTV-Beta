import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/features/catalog/application/anime_title_logo_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/catalog_availability_exception.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/features/catalog/presentation/episode_browser_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/domain/anime_title_logo.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/anime_trailer.dart';
import 'package:anime_tv/features/catalog/presentation/anime_details_screen.dart';
import 'package:anime_tv/features/catalog/presentation/anime_title_logo_view.dart';
import 'package:anime_tv/features/catalog/presentation/expandable_synopsis.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/application/episode_discovery_prefetch_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/anime_tracking_editor_service.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'anime_tracking_editor_test.dart'
    show EditorTestTokens, EditorTestRepository;

void main() {
  const capture = bool.fromEnvironment('TETOTV_DETAILS_VISUAL_QA');
  setUpAll(() async {
    if (!capture) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'TetoDetailsQA',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final size in const [Size(960, 540), Size(390, 844)]) {
    for (final sources in const [
      (
        banner: 'https://images.example/banner.jpg',
        poster: 'https://images.example/poster.jpg',
      ),
      (banner: null, poster: 'https://images.example/poster.jpg'),
      (banner: '   ', poster: 'https://images.example/poster.jpg'),
      (banner: 'https://images.example/banner.jpg', poster: null),
      (banner: null, poster: null),
    ]) {
      testWidgets(
        'Episode backgrounds prefer banner and retain poster fallback $sources at $size',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final anime = AnimeSummary(
            id: 991,
            title: 'Background fixture',
            description: '',
            episodes: 12,
            score: null,
            bannerImageUrl: sources.banner,
            coverImageUrl: sources.poster,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                animeDetailsProvider.overrideWith((_, _) async => anime),
                trackingHomeProvider.overrideWith(
                  (_) async => const TrackingHomeData(
                    watching: [],
                    planToWatch: [],
                    completed: [],
                  ),
                ),
                settingsPreferencesProvider.overrideWith(
                  (_) => _LoadedSettingsController(),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.dark,
                home: const AnimeDetailsScreen(animeId: 991),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final background = tester.widget<NetworkArtwork>(
            find.byKey(const ValueKey('anime-details-background-artwork')),
          );
          expect(background.url, sources.banner);
          expect(background.fallbackUrl, sources.poster);
          expect(background.fit, BoxFit.cover);
          expect(background.cacheWidth, 1200);
          final poster = find.descendant(
            of: find.byKey(const ValueKey('anime-details-poster')),
            matching: find.byType(NetworkArtwork),
          );
          expect(tester.widget<NetworkArtwork>(poster).url, sources.poster);
          await _openDetailsBrowser(tester);
          final browserBackground = tester.widget<NetworkArtwork>(
            find.byKey(const ValueKey('episode-browser-background-artwork')),
          );
          expect(browserBackground.url, sources.banner);
          expect(browserBackground.fallbackUrl, sources.poster);
          expect(browserBackground.fit, BoxFit.cover);
          expect(browserBackground.cacheWidth, 480);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('episode-browser-backdrop')),
              matching: find.byType(ImageFiltered),
            ),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final size in const [Size(960, 540), Size(1920, 1080)]) {
    for (final scenario in const [
      (status: 'RELEASING', date: 'future', title: 'Next episode airing'),
      (
        status: 'RELEASING',
        date: 'soon',
        title: 'Next episode airing in 6 days',
      ),
      (status: 'RELEASING', date: 'missing', title: 'Next episode airing'),
      (status: 'RELEASING', date: 'stale', title: 'Next episode airing'),
      (status: 'NOT_YET_RELEASED', date: 'future', title: 'Series premiere'),
      (
        status: 'NOT_YET_RELEASED',
        date: 'soon',
        title: 'Series premieres in 6 days',
      ),
      (status: 'NOT_YET_RELEASED', date: 'missing', title: 'Series premiere'),
      (status: 'FINISHED', date: 'future', title: ''),
    ]) {
      testWidgets(
        'Compact airing header ${scenario.status}, ${scenario.date} at $size',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final reference = DateTime.now();
          final date = switch (scenario.date) {
            'future' => DateTime(2099, 9, 8),
            'soon' => DateTime(
              reference.year,
              reference.month,
              reference.day + 6,
            ),
            'stale' => DateTime(2000, 9, 8),
            _ => null,
          };
          final anime = AnimeSummary(
            id: 980,
            title: 'Compact airing layout',
            description: 'Airing information stays inside the action panel.',
            episodes: 12,
            score: 8,
            status: scenario.status,
            startDate: scenario.status == 'NOT_YET_RELEASED' ? date : null,
            nextAiringEpisode: 3,
            nextAiringAt: date,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                animeDetailsProvider.overrideWith((_, _) async => anime),
                trackingHomeProvider.overrideWith(
                  (_) async => const TrackingHomeData(
                    watching: [],
                    planToWatch: [],
                    completed: [],
                  ),
                ),
                settingsPreferencesProvider.overrideWith(
                  (_) => _LoadedSettingsController(),
                ),
              ],
              child: MaterialApp(
                theme: capture
                    ? AppTheme.dark.copyWith(
                        textTheme: AppTheme.dark.textTheme.apply(
                          fontFamily: 'TetoDetailsQA',
                        ),
                      )
                    : AppTheme.dark,
                home: const AnimeDetailsScreen(animeId: 980),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final header = find.byKey(const ValueKey('episode-airing-header'));
          if (scenario.status == 'FINISHED') {
            expect(header, findsNothing);
          } else {
            expect(header, findsOneWidget);
            final titleFinder = scenario.date == 'future'
                ? find.textContaining(
                    RegExp(
                      scenario.status == 'NOT_YET_RELEASED'
                          ? r'^Series premieres in \d+ days$'
                          : r'^Next episode airing in \d+ days$',
                    ),
                  )
                : find.text(scenario.title);
            expect(titleFinder, findsOneWidget);
            final dateFinder = find.text(
              scenario.date == 'soon'
                  ? const TetoLocalizations(AppLanguage.english).date(date!)
                  : scenario.date == 'future'
                  ? 'September 8, 2099'
                  : 'Date to be announced',
            );
            expect(dateFinder, findsOneWidget);
            expect(
              tester.getBottomLeft(titleFinder).dy,
              lessThan(tester.getTopLeft(dateFinder).dy),
            );
            final panel = tester.getRect(
              find.byKey(const ValueKey('episode-actions-panel')),
            );
            final headerRect = tester.getRect(header);
            expect(headerRect.top, greaterThan(panel.top));
            expect(
              headerRect.bottom,
              lessThan(
                tester
                    .getTopLeft(
                      find.byKey(
                        const ValueKey('anime-details-watch-progress'),
                      ),
                    )
                    .dy,
              ),
            );
            expect(
              find.descendant(
                of: header,
                matching: find.byType(FocusableActionDetector),
              ),
              findsNothing,
            );
          }
          expect(
            find.byKey(const ValueKey('episode-unavailable-notice')),
            findsNothing,
          );
          expect(find.textContaining('Status: Releasing'), findsNothing);
          expect(find.textContaining('next episode in'), findsNothing);
          expect(tester.takeException(), isNull);
          if (capture &&
              scenario.status == 'RELEASING' &&
              scenario.date == 'soon') {
            await expectLater(
              find.byType(Scaffold).first,
              matchesGoldenFile(
                '../build/qa/details-airing-countdown-${size.width.toInt()}.png',
              ),
            );
          }
        },
      );
    }
  }
  for (final size in const [
    Size(960, 540),
    Size(1280, 720),
    Size(1920, 1080),
  ]) {
    testWidgets(
      'More Info overlay aligns and keeps all options reachable at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ..._moreMenuOverrides(_moreMenuAnime()),
              isTelevisionProvider.overrideWithValue(true),
            ],
            child: MaterialApp(
              theme: capture
                  ? AppTheme.dark.copyWith(
                      textTheme: AppTheme.dark.textTheme.apply(
                        fontFamily: 'TetoDetailsQA',
                      ),
                    )
                  : AppTheme.dark,
              home: const AnimeDetailsScreen(animeId: 57),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final panel = tester.getRect(
          find.byKey(const ValueKey('episode-actions-panel')),
        );
        expect(find.text('More Info'), findsOneWidget);
        await _openInformationMenu(tester);
        final menu = find.byKey(const ValueKey('anime-details-more-menu'));
        expect(tester.getRect(menu), panel);
        final back = find.byKey(const ValueKey('anime-details-menu-more'));
        expect(
          find.descendant(of: back, matching: find.text('Back')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: back,
            matching: find.byIcon(Icons.arrow_back_rounded),
          ),
          findsOneWidget,
        );
        // The underlying main-menu label and icon are intentionally unchanged.
        expect(find.text('More Info'), findsOneWidget);
        expect(find.text('Adjust score'), findsNothing);
        expect(find.text('Watch status'), findsNothing);
        expect(find.text('Tracking status'), findsNothing);
        expect(
          find.byKey(const ValueKey('anime-details-tracking-status')),
          findsNothing,
        );
        if (capture) {
          await expectLater(
            menu,
            matchesGoldenFile(
              '../build/qa/details-my-list-only-${size.width.toInt()}.png',
            ),
          );
        }
        for (final id in ['cast-crew', 'related-series', 'download-season']) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(_detailsActionFocusNode(tester, id).hasFocus, isTrue);
          final surface = tester.getRect(
            find.byKey(ValueKey('anime-details-$id-surface')),
          );
          expect(surface.top, greaterThanOrEqualTo(panel.top));
          expect(surface.bottom, lessThanOrEqualTo(panel.bottom));
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(
          _detailsActionFocusNode(tester, 'download-season').hasFocus,
          isTrue,
        );
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pumpAndSettle();
        }
        expect(_detailsActionFocusNode(tester, 'menu-more').hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(menu, findsNothing);
        expect(find.text('More Info'), findsOneWidget);
        expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final size in const [
    Size(960, 540),
    Size(1280, 720),
    Size(1920, 1080),
  ]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('synopsis removes one preview line at $size with scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final text = List.filled(
          80,
          'Summer is here, and the heroes are in for their toughest training yet. '
          'A group of seasoned pros pushes their powers to new heights as the '
          'students face one overwhelming challenge after another.',
        ).join(' ');
        final anime = AnimeSummary(
          id: 57,
          title: 'My Hero Academia Season 3',
          description: text,
          episodes: 25,
          score: 7.9,
          genres: const ['Action', 'Adventure', 'Comedy'],
          format: 'TV',
          status: 'FINISHED',
          durationMinutes: 24,
          seasonYear: 2018,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ..._moreMenuOverrides(anime),
              isTelevisionProvider.overrideWithValue(true),
            ],
            child: MaterialApp(
              theme: capture
                  ? AppTheme.dark.copyWith(
                      textTheme: AppTheme.dark.textTheme.apply(
                        fontFamily: 'TetoDetailsQA',
                      ),
                    )
                  : AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const AnimeDetailsScreen(animeId: 57),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final poster = tester.getRect(
          find.byKey(const ValueKey('anime-details-poster')),
        );
        final info = tester.getRect(
          find.byKey(const ValueKey('anime-details-info')),
        );
        final description = find.byKey(
          const ValueKey('anime-details-description'),
        );
        final descriptionRect = tester.getRect(description);
        expect(info.top, closeTo(poster.top, .01));
        final fontSize = size.width >= 1500 ? 18.0 : 13.0;
        final extraLineHeight = fontSize * scale * 1.48;
        final addedHeight = info.bottom - poster.bottom;
        // Subtract one line after the previous three-line budget was clamped,
        // including small TV canvases where the old budget reached the edge.
        final bottomInset = tester
            .element(description)
            .responsiveScreenPadding
            .bottom;
        final previousHeight = (poster.height + extraLineHeight * 3).clamp(
          0.0,
          size.height - poster.top - bottomInset,
        );
        expect(info.height, closeTo(previousHeight - extraLineHeight, .01));
        expect(addedHeight, lessThanOrEqualTo(extraLineHeight * 2 + .01));
        expect(info.bottom, lessThanOrEqualTo(size.height));
        expect(descriptionRect.bottom, closeTo(info.bottom, .01));
        final arrow = find.byKey(const ValueKey('synopsis-expand'));
        expect(arrow, findsOneWidget);
        expect(tester.getRect(arrow).bottom, closeTo(info.bottom, .01));
        expect(
          tester
              .widget<ExpandableSynopsis>(find.byType(ExpandableSynopsis))
              .maxLines,
          isNull,
        );
        final preview = tester.widget<Text>(find.text(text));
        expect(preview.maxLines, greaterThan(0));
        // Compare to the previous poster-height budget without relying on
        // font-specific wrapping. Normal-sized TV text gets two extra lines.
        final painter = TextPainter(
          text: TextSpan(text: text, style: preview.style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout(maxWidth: descriptionRect.width);
        final oldBudget = descriptionRect.height - addedHeight - 44;
        final oldLines = painter
            .computeLineMetrics()
            .where((line) => line.baseline + line.descent <= oldBudget + .01)
            .length;
        painter.dispose();
        if (scale == 1) {
          expect(
            preview.maxLines,
            inInclusiveRange(oldLines + 2, oldLines + 3),
          );
        } else {
          expect(preview.maxLines, greaterThan(oldLines));
        }
        if (scale == 1) {
          final oldLimit = size.width >= 1500
              ? 8
              : (size.width >= 1080 ? 7 : 5);
          // Tiny canvases and long fallback titles may leave less room than
          // the old cap. Keep all text and the reader arrow on screen.
          if (size.width >= 1080) {
            expect(preview.maxLines, greaterThan(oldLimit));
          }
          if (capture) {
            await expectLater(
              find.byType(Scaffold).first,
              matchesGoldenFile(
                '../build/qa/details-full-height-synopsis-${size.width.toInt()}.png',
              ),
            );
          }
        }
        await tester.tap(arrow);
        await tester.pumpAndSettle();
        final reader = find.byKey(const ValueKey('synopsis-reader-scroll'));
        expect(reader, findsOneWidget);
        final scroll = tester.widget<SingleChildScrollView>(reader).controller!;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(scroll.offset, greaterThan(0));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(reader, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('My List stays available without an empty More Info menu', (
    tester,
  ) async {
    const anime = AnimeSummary(
      id: 57,
      title: 'No extra actions',
      description: 'A short story.',
      episodes: 12,
      score: null,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(
              const SettingsPreferences(
                loaded: true,
                offlineDownloadsEnabled: false,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 57)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('More Info'), findsNothing);
    expect(find.byKey(const ValueKey('anime-details-more')), findsNothing);
    expect(find.text('Tracking status'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  for (final size in const [
    Size(960, 540),
    Size(1280, 720),
    Size(1920, 1080),
  ]) {
    testWidgets('four-digit resume label stays complete on $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const anime = AnimeSummary(
        id: 609,
        title: 'Long Running Series',
        description: 'A saved episode with a long number.',
        episodes: 1500,
        score: null,
        status: 'RELEASING',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            latestPlaybackProvider(anime.id).overrideWith(
              (_) async => PlaybackCheckpoint(
                anilistMediaId: anime.id,
                episode: 1234,
                title: anime.title,
                position: const Duration(minutes: 10),
                duration: const Duration(minutes: 20),
                updatedAt: DateTime.utc(2026, 9, 30),
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 609)),
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text('Resume Eps 1234');
      expect(label, findsOneWidget);
      expect(tester.widget<Text>(label).semanticsLabel, 'Resume Episode 1234');
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: label, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      final buttonRect = tester.getRect(
        find.byKey(const ValueKey('episode-action-resume')),
      );
      final labelRect = tester.getRect(label);
      expect(labelRect.left, greaterThanOrEqualTo(buttonRect.left));
      expect(labelRect.right, lessThanOrEqualTo(buttonRect.right));
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(960, 540), Size(1920, 1080), Size(390, 844)]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'details synopsis wraps or offers its reader at $size with scale $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const text =
              'After 18 years, we have the newest Dragon Ball story. '
              'The heroes set off on an unexpected adventure beyond their familiar world.';
          const anime = AnimeSummary(
            id: 599,
            title: 'Dragon Ball Super',
            description: text,
            episodes: 131,
            score: 7.3,
            status: 'FINISHED',
            format: 'TV',
            genres: ['Action', 'Adventure', 'Comedy'],
            seasonYear: 2015,
            durationMinutes: 24,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ..._moreMenuOverrides(anime),
                isTelevisionProvider.overrideWithValue(size.width >= 960),
              ],
              child: MaterialApp(
                theme: capture
                    ? AppTheme.dark.copyWith(
                        textTheme: AppTheme.dark.textTheme.apply(
                          fontFamily: 'TetoDetailsQA',
                        ),
                      )
                    : AppTheme.dark,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const AnimeDetailsScreen(animeId: 599),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.softWrap, isTrue);
          final painter = TextPainter(
            text: paragraph.text,
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(scale),
          )..layout(maxWidth: paragraph.size.width);
          expect(painter.computeLineMetrics().length, greaterThan(1));
          final arrow = find.byKey(const ValueKey('synopsis-expand'));
          if (scale == 1 || arrow.evaluate().isEmpty) {
            expect(paragraph.didExceedMaxLines, isFalse);
            expect(paragraph.size.height, closeTo(painter.height, .01));
            expect(arrow, findsNothing);
          } else {
            // Larger accessibility text can legitimately need the full reader.
            // It must not silently truncate to a single line without that action.
            expect(arrow, findsOneWidget);
            await tester.tap(arrow);
            await tester.pumpAndSettle();
            final reader = find.byKey(const ValueKey('synopsis-reader-scroll'));
            final fullText = tester.renderObject<RenderParagraph>(
              find.descendant(of: reader, matching: find.byType(RichText)),
            );
            expect(fullText.text.toPlainText(), text);
            expect(fullText.didExceedMaxLines, isFalse);
            expect(fullText.size.height, greaterThan(paragraph.size.height));
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(reader, findsNothing);
          }
          painter.dispose();
          expect(find.text('Watched 0 of 131'), findsOneWidget);
          if (capture && scale == 1) {
            await expectLater(
              find.byType(Scaffold).first,
              matchesGoldenFile(
                '../build/qa/details-wrapped-synopsis-${size.width.toInt()}.png',
              ),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final scenario in [
    (
      total: 13,
      linked: 5,
      local: 13,
      completed: false,
      expected: 5,
      status: 'FINISHED',
    ),
    (
      total: 13,
      linked: 5,
      local: 7,
      completed: true,
      expected: 7,
      status: 'FINISHED',
    ),
    (
      total: 13,
      linked: 20,
      local: 1,
      completed: false,
      expected: 13,
      status: 'FINISHED',
    ),
    (
      total: null,
      linked: 0,
      local: 4,
      completed: true,
      expected: 4,
      status: 'FINISHED',
    ),
    (
      total: 13,
      linked: 5,
      local: 7,
      completed: true,
      expected: 7,
      status: 'RELEASING',
    ),
    (
      total: null,
      linked: 0,
      local: 4,
      completed: true,
      expected: 4,
      status: 'RELEASING',
    ),
    (
      total: 0,
      linked: 0,
      local: 1,
      completed: false,
      expected: 0,
      status: 'RELEASING',
    ),
    (
      total: 1,
      linked: 0,
      local: 1,
      completed: false,
      expected: 0,
      status: 'FINISHED',
    ),
  ]) {
    testWidgets(
      'personal watched progress is independent of airing status $scenario',
      (tester) async {
        tester.view.physicalSize = const Size(960, 540);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final anime = AnimeSummary(
          id: 599,
          title: 'Watch Progress',
          description:
              'Progress from linked trackers or completed local playback.',
          episodes: scenario.total,
          score: null,
          status: scenario.status,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isTelevisionProvider.overrideWithValue(true),
              animeDetailsProvider.overrideWith((_, _) async => anime),
              trackingHomeProvider.overrideWith(
                (_) async => const TrackingHomeData(
                  watching: [],
                  planToWatch: [],
                  completed: [],
                ),
              ),
              linkedTrackingProgressProvider.overrideWith(
                (_, _) async => scenario.linked,
              ),
              latestPlaybackProvider(anime.id).overrideWith(
                (_) async => PlaybackCheckpoint(
                  anilistMediaId: anime.id,
                  episode: scenario.local,
                  title: anime.title,
                  position: const Duration(minutes: 10),
                  duration: const Duration(minutes: 20),
                  completed: scenario.completed,
                  updatedAt: DateTime.utc(2026, 9, 29),
                ),
              ),
              settingsPreferencesProvider.overrideWith(
                (_) => _LoadedSettingsController(),
              ),
            ],
            child: const MaterialApp(home: AnimeDetailsScreen(animeId: 599)),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            scenario.status == 'FINISHED' ? 'Finished airing' : 'Airing',
          ),
          scenario.status == 'FINISHED' ? findsOneWidget : findsWidgets,
        );
        final bar = find.byKey(
          const ValueKey('anime-details-watched-progress-bar'),
        );
        if (scenario.total == null || scenario.total! <= 0) {
          expect(
            find.text('Watched ${scenario.expected} of ?'),
            findsOneWidget,
          );
          expect(bar, findsNothing);
        } else {
          expect(
            find.text('Watched ${scenario.expected} of ${scenario.total}'),
            findsOneWidget,
          );
          expect(
            tester.widget<LinearProgressIndicator>(bar).value,
            scenario.expected / scenario.total!,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'My List resume ignores local checkpoints and starts the next tracker episode',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const anime = AnimeSummary(
        id: 599,
        title: 'Tracker Resume',
        description: '',
        episodes: 13,
        score: 8,
        status: 'FINISHED',
      );
      Map<String, String>? launch;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const AnimeDetailsScreen(animeId: 599, trackerProgress: 5),
          ),
          GoRoute(
            path: '/resolve',
            builder: (_, state) {
              launch = state.uri.queryParameters;
              return const Scaffold(body: Text('Resolver'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            linkedTrackingProgressProvider.overrideWith((_, _) async => 9),
            latestPlaybackProvider(anime.id).overrideWith(
              (_) async => PlaybackCheckpoint(
                anilistMediaId: anime.id,
                episode: 10,
                title: anime.title,
                position: const Duration(minutes: 8),
                duration: const Duration(minutes: 24),
                updatedAt: DateTime.utc(2026, 10, 9),
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resume Eps 6'), findsOneWidget);
      expect(find.text('Watched 5 of 13'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('episode-resume-progress')),
        findsNothing,
      );
      await tester.tap(find.text('Resume Eps 6'));
      await tester.pumpAndSettle();
      expect(launch?['episode'], '6');
      expect(launch?['restart'], '1');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('resumable episode uses one primary action and a progress line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const anime = AnimeSummary(
      id: 599,
      title: 'Resume Layout',
      description: 'A series with a saved episode.',
      episodes: 13,
      score: 8,
      status: 'FINISHED',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isTelevisionProvider.overrideWithValue(true),
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          latestPlaybackProvider(anime.id).overrideWith(
            (_) async => PlaybackCheckpoint(
              anilistMediaId: anime.id,
              episode: 13,
              title: anime.title,
              position: const Duration(minutes: 10),
              duration: const Duration(minutes: 20),
              updatedAt: DateTime.utc(2026, 9, 28),
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 599)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Resume Eps 13'), findsOneWidget);
    final resumeText = tester.widget<Text>(find.text('Resume Eps 13'));
    expect(resumeText.semanticsLabel, 'Resume Episode 13');
    expect(resumeText.overflow, TextOverflow.visible);
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.text('Resume Eps 13'),
              matching: find.byType(RichText),
            ),
          )
          .didExceedMaxLines,
      isFalse,
    );
    expect(find.text('Episode 13 of 13'), findsNothing);
    expect(find.text('Play from beginning'), findsOneWidget);
    expect(find.text('Play selected'), findsNothing);
    expect(find.text('Status: Finished'), findsNothing);
    expect(
      find.byKey(const ValueKey('anime-details-finished-status')),
      findsOneWidget,
    );
    expect(find.text('Finished airing'), findsOneWidget);
    expect(find.text('Watched 0 of 13'), findsOneWidget);
    expect(find.text('Browse all episodes'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byKey(const ValueKey('episode-resume-progress')),
          )
          .value,
      .5,
    );
    expect(tester.takeException(), isNull);
  });

  for (final releaseStatus in <String?>[
    'FINISHED',
    'finished_airing',
    'Finished Airing',
    'RELEASING',
    'NOT_YET_RELEASED',
    null,
  ]) {
    testWidgets(
      'finished badge follows catalog status $releaseStatus without watch progress',
      (tester) async {
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final anime = AnimeSummary(
          id: 599,
          title: 'Release Status',
          description: 'An unwatched series.',
          episodes: 13,
          score: 8,
          status: releaseStatus,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isTelevisionProvider.overrideWithValue(true),
              animeDetailsProvider.overrideWith((_, _) async => anime),
              trackingHomeProvider.overrideWith(
                (_) async => const TrackingHomeData(
                  watching: [],
                  planToWatch: [],
                  completed: [],
                ),
              ),
              latestPlaybackProvider(anime.id).overrideWith((_) async => null),
              settingsPreferencesProvider.overrideWith(
                (_) => _LoadedSettingsController(),
              ),
            ],
            child: const MaterialApp(home: AnimeDetailsScreen(animeId: 599)),
          ),
        );
        await tester.pumpAndSettle();
        final finished =
            releaseStatus?.toUpperCase().startsWith('FINISHED') ?? false;
        final badge = find.byKey(
          const ValueKey('anime-details-finished-status'),
        );
        expect(badge, finished ? findsOneWidget : findsNothing);
        if (finished) {
          expect(find.text('Finished airing'), findsOneWidget);
          expect(find.text('Watched 0 of 13'), findsOneWidget);
          expect(find.text('Start watching'), findsOneWidget);
          expect(
            find.descendant(
              of: badge,
              matching: find.byType(FocusableActionDetector),
            ),
            findsNothing,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final status in const [
    (raw: 'FINISHED', key: 'finished', label: 'Finished airing'),
    (raw: 'RELEASING', key: 'airing', label: 'Airing'),
    (raw: 'NOT_YET_RELEASED', key: 'unreleased', label: 'Unreleased'),
  ]) {
    for (final layout in const [
      (size: Size(1280, 720), scale: 1.0),
      (size: Size(1920, 1080), scale: 1.0),
      (size: Size(1920, 1080), scale: 1.35),
      (size: Size(390, 844), scale: 1.4),
    ]) {
      testWidgets(
        '${status.label} shares the facts baseline and sizing on $layout',
        (tester) async {
          tester.view.physicalSize = layout.size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final anime = AnimeSummary(
            id: 599,
            title: 'Aligned Media Facts',
            description: 'All release states align with the other media facts.',
            episodes: 12,
            score: 8.3,
            seasonYear: 2024,
            durationMinutes: 24,
            status: status.raw,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isTelevisionProvider.overrideWithValue(
                  layout.size.width >= 960,
                ),
                animeDetailsProvider.overrideWith((_, _) async => anime),
                trackingHomeProvider.overrideWith(
                  (_) async => const TrackingHomeData(
                    watching: [],
                    planToWatch: [],
                    completed: [],
                  ),
                ),
                latestPlaybackProvider(
                  anime.id,
                ).overrideWith((_) async => null),
                settingsPreferencesProvider.overrideWith(
                  (_) => _LoadedSettingsController(),
                ),
              ],
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(layout.scale)),
                  child: child!,
                ),
                home: const AnimeDetailsScreen(animeId: 599),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final statusFact = find.byKey(
            ValueKey('anime-details-${status.key}-status'),
          );
          expect(statusFact, findsOneWidget);
          final facts = find
              .ancestor(of: statusFact, matching: find.byType(Wrap))
              .first;
          final wrap = tester.widget<Wrap>(facts);
          expect(wrap.children, hasLength(4));
          expect(wrap.crossAxisAlignment, WrapCrossAlignment.center);
          final labels = <Finder>[
            for (final label in ['2024', '24m', '8.3 / 10', status.label])
              find.descendant(of: facts, matching: find.text(label)),
          ];
          final style = tester.widget<Text>(labels.first).style;
          expect(style?.height, 1.25);
          for (final label in labels) {
            expect(label, findsOneWidget);
            expect(tester.widget<Text>(label).style, style);
            final item = find
                .ancestor(of: label, matching: find.byType(Row))
                .first;
            final icon = find.descendant(of: item, matching: find.byType(Icon));
            expect(
              tester.getCenter(icon).dy,
              closeTo(tester.getCenter(label).dy, .01),
            );
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(paragraph.didExceedMaxLines, isFalse);
          }
          // Each wrapped line has one text baseline, not an offset status.
          for (var index = 1; index < labels.length; index++) {
            final previous = labels[index - 1];
            final current = labels[index];
            if ((tester.getCenter(previous).dy - tester.getCenter(current).dy)
                    .abs() <
                1) {
              double baseline(Finder label) {
                final paragraph = tester.renderObject<RenderParagraph>(label);
                final painter = TextPainter(
                  text: paragraph.text,
                  textDirection: paragraph.textDirection,
                  textScaler: paragraph.textScaler,
                  strutStyle: paragraph.strutStyle,
                  textHeightBehavior: paragraph.textHeightBehavior,
                )..layout(maxWidth: paragraph.size.width);
                final value =
                    tester.getTopLeft(label).dy +
                    painter.computeLineMetrics().first.baseline;
                painter.dispose();
                return value;
              }

              expect(baseline(current), closeTo(baseline(previous), .01));
            }
          }
          if (layout.size.width == 1920 && layout.scale == 1) {
            expect(
              tester.getCenter(labels.last).dy,
              closeTo(tester.getCenter(labels.first).dy, .01),
            );
          }
          expect(find.textContaining('Status:'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final layout in const [
    (size: Size(960, 540), scale: 1.0),
    (size: Size(1920, 1080), scale: 1.0),
    (size: Size(360, 800), scale: 1.0),
    (size: Size(400, 700), scale: 2.0),
  ]) {
    testWidgets(
      'More Info is a readable actionable progress-header control on $layout',
      (tester) async {
        tester.view.physicalSize = layout.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        try {
          final anime = _moreMenuAnime();
          final palette = AppThemePalette.fromSeeds(
            background: const Color(0xFF071B2C),
            surface: const Color(0xFF12364A),
            accent: const Color(0xFF3CC8A8),
            primaryText: const Color(0xFFF4F9FF),
            mutedText: const Color(0xFF9BC0D1),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ..._moreMenuOverrides(anime),
                isTelevisionProvider.overrideWithValue(
                  layout.size.width >= 960,
                ),
                latestPlaybackProvider(
                  anime.id,
                ).overrideWith((_) async => null),
              ],
              child: MaterialApp(
                theme: AppTheme.darkFor(palette),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(layout.scale)),
                  child: child!,
                ),
                home: AnimeDetailsScreen(animeId: anime.id),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final control = find.byKey(const ValueKey('anime-details-more'));
          final progress = find.byKey(
            const ValueKey('anime-details-watch-progress'),
          );
          expect(find.text('More'), findsNothing);
          expect(find.text('More Info'), findsOneWidget);
          expect(
            find.descendant(of: progress, matching: control),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: control,
              matching: find.byIcon(Icons.info_rounded),
            ),
            findsOneWidget,
          );
          expect(tester.getSemantics(control).label, 'More Info');
          expect(tester.getSemantics(control).flagsCollection.isButton, isTrue);
          final buttonRect = tester.getRect(control);
          final headerRect = tester.getRect(progress);
          expect(buttonRect.left, greaterThanOrEqualTo(headerRect.left));
          expect(buttonRect.top, greaterThanOrEqualTo(headerRect.top));
          expect(buttonRect.right, lessThanOrEqualTo(headerRect.right));
          expect(buttonRect.bottom, lessThanOrEqualTo(headerRect.bottom));
          expect(buttonRect.right, closeTo(headerRect.right, .01));
          final label = find.text('More Info');
          expect(
            tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
            isFalse,
          );
          if (layout.size.width == 1920 && layout.scale == 1) {
            expect(
              tester.getCenter(label).dy,
              closeTo(tester.getCenter(find.text('Watched 0 of 12')).dy, .01),
            );
            final primary = tester
                .widget<FocusableActionDetector>(
                  find
                      .descendant(
                        of: find.byKey(const ValueKey('episode-action-resume')),
                        matching: find.byType(FocusableActionDetector),
                      )
                      .first,
                )
                .focusNode!;
            primary.requestFocus();
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
            await tester.pumpAndSettle();
            expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pumpAndSettle();
            expect(primary.hasFocus, isTrue);
          }
          await _openInformationMenu(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }

  for (final size in const [Size(960, 540), Size(1920, 1080), Size(360, 800)]) {
    testWidgets('finished status and More menu fit $size with a custom theme', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final palette = AppThemePalette.fromSeeds(
        background: const Color(0xFF071B2C),
        surface: const Color(0xFF12364A),
        accent: const Color(0xFF3CC8A8),
        primaryText: const Color(0xFFF4F9FF),
        mutedText: const Color(0xFF9BC0D1),
      );
      final anime = AnimeSummary(
        id: 599,
        title: 'Serial Experiments Lain',
        description:
            'A series with a saved episode and finished release status. '
            'This description is long enough to exercise the compact television layout.',
        episodes: 13,
        score: 8,
        status: 'FINISHED',
        format: 'TV',
        seasonYear: 1998,
        durationMinutes: 23,
        genres: const ['Drama', 'Mystery', 'Psychological'],
        staff: const [AnimePerson(id: 1, name: 'Director')],
        trailer: AnimeTrailer.tryCreate(
          provider: 'youtube',
          videoId: 'abcDEF_12-3',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(size.width >= 960),
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            latestPlaybackProvider(anime.id).overrideWith(
              (_) async => PlaybackCheckpoint(
                anilistMediaId: anime.id,
                episode: 13,
                title: anime.title,
                position: const Duration(minutes: 10),
                duration: const Duration(minutes: 20),
                updatedAt: DateTime.utc(2026, 9, 28),
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkFor(palette),
            home: const AnimeDetailsScreen(animeId: 599),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final badge = find.byKey(const ValueKey('anime-details-finished-status'));
      expect(badge, findsOneWidget);
      final badgeIcon = tester.widget<Icon>(
        find.descendant(of: badge, matching: find.byType(Icon)),
      );
      expect(badgeIcon.color, palette.accentBright);
      _expectInformationActionsHidden();
      await _openInformationMenu(tester);
      final tray = find.byKey(const ValueKey('anime-details-more-menu'));
      final informationPanel = tester.widget<Container>(tray);
      final episodePanel = tester.widget<Container>(
        find.byKey(const ValueKey('episode-actions-panel')),
      );
      expect(
        (informationPanel.decoration! as BoxDecoration).borderRadius,
        (episodePanel.decoration! as BoxDecoration).borderRadius,
      );
      final gradient =
          (informationPanel.decoration! as BoxDecoration).gradient!
              as LinearGradient;
      expect(gradient.colors, [palette.surface, palette.background]);
      final trayRect = tester.getRect(tray);
      expect(trayRect.left, greaterThanOrEqualTo(0));
      expect(trayRect.right, lessThanOrEqualTo(size.width));
      if (size.width >= 960) {
        expect(
          trayRect,
          tester.getRect(find.byKey(const ValueKey('episode-actions-panel'))),
        );
      }
      final actionRects = <Rect>[
        for (final key in const [
          ValueKey('anime-details-watch-trailer-surface'),
          ValueKey('anime-details-cast-crew-surface'),
          ValueKey('anime-details-download-season-surface'),
        ])
          tester.getRect(find.byKey(key)),
      ];
      for (final action in actionRects) {
        expect(trayRect.contains(action.center), isTrue);
      }
      _expectVerticalInformationActions(
        actionRects,
        gap: size.width >= 1500 ? 14 : (size.height >= 620 ? 8 : 6),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('details shows an in-app trailer action when metadata has one', (
    tester,
  ) async {
    final anime = AnimeSummary(
      id: 51,
      title: 'Trailer Show',
      description: '',
      episodes: 12,
      score: 8,
      trailer: AnimeTrailer.tryCreate(
        provider: 'youtube',
        videoId: 'abcDEF_12-3',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 51)),
      ),
    );
    await tester.pumpAndSettle();

    _expectInformationActionsHidden();
    await _openInformationMenu(tester);
    expect(
      find.byKey(const ValueKey('anime-details-watch-trailer')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('anime-details-download-season')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('anime-details-more-menu')),
        matching: find.byKey(const ValueKey('anime-details-download-season')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('episode-actions-panel')),
        matching: find.byKey(const ValueKey('anime-details-download-season')),
      ),
      findsNothing,
    );
    expect(find.text('Watch trailer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled offline downloads remove the season action', (
    tester,
  ) async {
    const anime = AnimeSummary(
      id: 52,
      title: 'No Downloads Show',
      description: '',
      episodes: 12,
      score: 8,
      staff: [AnimePerson(id: 1, name: 'Example Staff')],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(
              const SettingsPreferences(
                loaded: true,
                offlineDownloadsEnabled: false,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 52)),
      ),
    );
    await tester.pumpAndSettle();

    _expectInformationActionsHidden();
    await _openInformationMenu(tester);
    expect(
      find.byKey(const ValueKey('anime-details-download-season')),
      findsNothing,
    );
    expect(find.text('Download season'), findsNothing);
    expect(find.text('Cast & crew'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More actions return to More after their destination closes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final anime = _moreMenuAnime();
    final router = GoRouter(
      initialLocation: '/anime/57',
      routes: [
        GoRoute(
          path: '/anime/:id',
          builder: (_, _) => const AnimeDetailsScreen(animeId: 57),
          routes: [
            for (final destination in ['credits', 'franchise'])
              GoRoute(
                path: destination,
                builder: (_, _) => Scaffold(body: Text(destination)),
              ),
          ],
        ),
        GoRoute(
          path: '/trailer',
          builder: (_, _) => const Scaffold(body: Text('trailer')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _moreMenuOverrides(anime),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    for (final action in [
      ('watch-trailer', 'trailer'),
      ('cast-crew', 'credits'),
      ('related-series', 'franchise'),
    ]) {
      await _openInformationMenu(tester);
      _detailsActionFocusNode(tester, action.$1).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text(action.$2),
        findsOneWidget,
        reason: 'route=${router.routeInformationProvider.value.uri}',
      );
      expect(
        find.byKey(const ValueKey('anime-details-more-menu')),
        findsNothing,
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(
        _detailsActionFocusNode(tester, 'more').hasFocus,
        isTrue,
        reason: 'after closing ${action.$1}',
      );
    }
    await _openInformationMenu(tester);
    await tester.tap(
      find.byKey(const ValueKey('anime-details-download-season')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('season-download-dialog')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('anime-details-more-menu')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More dismissals never leave the details page or leak focus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _moreMenuOverrides(_moreMenuAnime()),
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 57)),
      ),
    );
    await tester.pumpAndSettle();
    for (final key in [
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.goBack,
    ]) {
      await _openInformationMenu(tester);
      final physicalKey = key == LogicalKeyboardKey.goBack
          ? PhysicalKeyboardKey.escape
          : null;
      await tester.sendKeyDownEvent(key, physicalKey: physicalKey);
      await tester.sendKeyRepeatEvent(key, physicalKey: physicalKey);
      await tester.sendKeyUpEvent(key, physicalKey: physicalKey);
      await tester.pumpAndSettle();
      expect(find.byType(AnimeDetailsScreen), findsOneWidget);
      _expectInformationActionsHidden();
      expect(
        _detailsActionFocusNode(tester, 'more').hasFocus,
        isTrue,
        reason:
            'after dismissal by $key; focus=${FocusManager.instance.primaryFocus}',
      );
    }
    await _openInformationMenu(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    _expectInformationActionsHidden();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    await _openInformationMenu(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('held horizontal closing keys cannot move restored More focus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _moreMenuOverrides(_moreMenuAnime()),
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 57)),
      ),
    );
    await tester.pumpAndSettle();
    for (final key in [
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ]) {
      await _openInformationMenu(tester);
      await tester.sendKeyDownEvent(key);
      await tester.pumpAndSettle();
      expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
      await tester.sendKeyRepeatEvent(key);
      await tester.pumpAndSettle();
      expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
      await tester.sendKeyUpEvent(key);
      expect(
        find.byKey(const ValueKey('anime-details-more-menu')),
        findsNothing,
      );
    }
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(400, 360), const Size(400, 700)]) {
    testWidgets('large-text More menu stays within safe bounds at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._moreMenuOverrides(_moreMenuAnime()),
            isTelevisionProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2.5),
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
              ),
              child: child!,
            ),
            home: const AnimeDetailsScreen(animeId: 57),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openInformationMenu(tester);
      final menu = find.byKey(const ValueKey('anime-details-more-menu'));
      expect(tester.widget<Container>(menu).clipBehavior, Clip.antiAlias);
      final rect = tester.getRect(menu);
      expect(rect.left, greaterThanOrEqualTo(34));
      expect(rect.right, lessThanOrEqualTo(size.width - 34));
      expect(rect.top, greaterThanOrEqualTo(40));
      expect(rect.bottom, lessThanOrEqualTo(size.height - 36));
      for (final label in [
        'Watch trailer',
        'Cast & crew',
        'Related series',
        'Download season',
      ]) {
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(label))
              .didExceedMaxLines,
          isFalse,
          reason: label,
        );
      }
      for (var index = 0; index < 3; index++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      expect(
        _detailsActionFocusNode(tester, 'download-season').hasFocus,
        isTrue,
      );
      final lastRect = tester.getRect(
        find.byKey(const ValueKey('anime-details-download-season-surface')),
      );
      expect(lastRect.top, greaterThanOrEqualTo(rect.top));
      expect(lastRect.bottom, lessThanOrEqualTo(rect.bottom));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TV details uses a bounded language-matched clear logo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const anime = AnimeSummary(
      id: 53,
      title: 'Fallback Title',
      titleEnglish: 'English Details Title Season 4',
      titleRomaji: 'Romaji Details Title 4',
      description: 'Details logo layout test.',
      episodes: 12,
      score: 8,
    );
    final logoRequests = <TitleLanguagePreference>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(
              const SettingsPreferences(
                loaded: true,
                showTitleStyle: ShowTitleStyle.englishLogo,
              ),
            ),
          ),
          titleLanguagePreferenceProvider.overrideWith(
            (_) =>
                _StaticTitleLanguageController(TitleLanguagePreference.english),
          ),
          animeTitleLogoProvider.overrideWith((_, request) async {
            logoRequests.add(request.titleLanguage);
            return AnimeTitleLogo(
              url: Uri.parse(
                'https://assets.fanart.tv/fanart/tv/details-english.png',
              ),
              source: AnimeTitleLogoSource.fanartTvHd,
              languageCode: 'en',
            );
          }),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 53)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));

    expect(logoRequests, contains(TitleLanguagePreference.english));
    final info = find.byKey(const ValueKey('anime-details-info'));
    final logo = find.descendant(
      of: info,
      matching: find.byType(CachedNetworkImage),
    );
    expect(logo, findsOneWidget);
    expect(
      tester.widget<CachedNetworkImage>(logo).imageUrl,
      'https://assets.fanart.tv/fanart/tv/details-english.png',
    );
    final logoRect = tester.getRect(logo);
    final infoRect = tester.getRect(info);
    final titleLogo = tester.widget<AnimeTitleLogoView>(
      find.descendant(of: info, matching: find.byType(AnimeTitleLogoView)),
    );
    expect(titleLogo.logoContextLabel, 'SEASON 4');
    expect(titleLogo.logoContextMaxLines, 1);
    expect(logoRect.height, lessThanOrEqualTo(88));
    expect(infoRect.contains(logoRect.topLeft), isTrue);
    expect(
      infoRect.contains(logoRect.bottomRight - const Offset(.1, .1)),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Romaji preference controls the details text fallback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const anime = AnimeSummary(
      id: 54,
      title: 'Fallback Title',
      titleEnglish: 'English Details Title',
      titleRomaji: 'Romaji Details Title',
      description: 'Details text fallback test.',
      episodes: 12,
      score: 8,
    );
    final logoRequests = <TitleLanguagePreference>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
          titleLanguagePreferenceProvider.overrideWith(
            (_) =>
                _StaticTitleLanguageController(TitleLanguagePreference.romaji),
          ),
          animeTitleLogoProvider.overrideWith((_, request) async {
            logoRequests.add(request.titleLanguage);
            return null;
          }),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 54)),
      ),
    );
    await tester.pumpAndSettle();

    expect(logoRequests, contains(TitleLanguagePreference.romaji));
    expect(logoRequests, isNot(contains(TitleLanguagePreference.english)));
    expect(find.text('Romaji Details Title'), findsOneWidget);
    expect(find.text('English Details Title'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('completed local episodes immediately advance details progress', () {
    expect(
      effectiveCompletedEpisodeProgress(
        trackedProgress: 3,
        localEpisode: 5,
        localCompleted: true,
      ),
      5,
    );
    expect(
      effectiveCompletedEpisodeProgress(
        trackedProgress: 7,
        localEpisode: 5,
        localCompleted: true,
      ),
      7,
    );
    expect(
      effectiveCompletedEpisodeProgress(trackedProgress: 3, localEpisode: 5),
      3,
    );
  });

  for (final size in const [Size(960, 540), Size(390, 844)]) {
    testWidgets('details outage stays navigable and Retry reloads at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async {
              attempts++;
              throw const AnimeDetailsUnavailableException();
            }),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 1)),
        ),
      );
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(
        find.text(AnimeDetailsUnavailableException.message),
        findsOneWidget,
      );
      expect(find.textContaining('Bad state:'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      if (size.width > 600) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(find.text('Retry'));
      }
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(
        find.text(AnimeDetailsUnavailableException.message),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('details error state starts on Back', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith(
            (_, _) async => throw StateError('offline'),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    final detector = find.descendant(
      of: find.byType(TvFocusable).first,
      matching: find.byType(FocusableActionDetector),
    );
    expect(
      tester.widget<FocusableActionDetector>(detector).focusNode?.hasFocus,
      isTrue,
    );
    expect(find.text('Could not load anime'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening details immediately warms the selected episode', (
    tester,
  ) async {
    const anime = AnimeSummary(
      id: 44,
      idMal: 440,
      title: 'Prefetched Show',
      description: '',
      episodes: 12,
      score: 8,
      seasonYear: 2026,
    );
    EpisodeReference? warmed;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
          episodeDiscoveryPrefetcherProvider.overrideWithValue((
            episode, {
            required preferences,
          }) {
            warmed = episode;
            return EpisodeDiscoveryPrefetchHandle.completed();
          }),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 44)),
      ),
    );
    await tester.pumpAndSettle();

    expect(warmed?.anilistMediaId, 44);
    expect(warmed?.episode, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'details waits for disabled source preferences before prefetching',
    (tester) async {
      const anime = AnimeSummary(
        id: 46,
        title: 'Private source choices',
        description: '',
        episodes: 12,
        score: 8,
      );
      final loadGate = Completer<void>();
      final settings = _DelayedSettingsController(loadGate);
      var prefetchCalls = 0;
      var debridStarts = 0;
      var webStarts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith((_) => settings),
            episodeDiscoveryPrefetcherProvider.overrideWithValue((
              episode, {
              required preferences,
            }) {
              prefetchCalls++;
              if (preferences.debridStreamsEnabled) debridStarts++;
              if (preferences.webStreamsEnabled) webStarts++;
              return EpisodeDiscoveryPrefetchHandle.completed();
            }),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 46)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(prefetchCalls, 0);
      expect(debridStarts, 0);
      expect(webStarts, 0);

      loadGate.complete();
      await tester.pumpAndSettle();

      expect(prefetchCalls, 1);
      expect(debridStarts, 0);
      expect(webStarts, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rapid D-pad episode changes only prefetch the final selection', (
    tester,
  ) async {
    const anime = AnimeSummary(
      id: 45,
      idMal: 450,
      title: 'Debounced Show',
      description: '',
      episodes: 12,
      score: 8,
      seasonYear: 2026,
    );
    final warmedEpisodes = <int>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
          episodeDiscoveryPrefetcherProvider.overrideWithValue((
            episode, {
            required preferences,
          }) {
            warmedEpisodes.add(episode.episode);
            return EpisodeDiscoveryPrefetchHandle.completed();
          }),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 45)),
      ),
    );
    await tester.pumpAndSettle();
    expect(warmedEpisodes, contains(1));
    warmedEpisodes.clear();

    for (var i = 2; i <= 4; i++) {
      await _selectDetailsEpisode(tester, i);
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byKey(const ValueKey('episode-manual-selector')), findsNothing);
    expect(warmedEpisodes, isEmpty);
    await tester.pump(const Duration(milliseconds: 249));
    expect(warmedEpisodes, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(warmedEpisodes, [4]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'returning to a cancelled episode restarts only that latest prefetch',
    (tester) async {
      const anime = AnimeSummary(
        id: 48,
        title: 'Traversal race',
        description: '',
        episodes: 12,
        score: 8,
      );
      final startedEpisodes = <int>[];
      final cancelledEpisodes = <int>[];
      final firstCancellationCanFinish = Completer<void>();
      var activeHandles = 0;
      var maximumActiveHandles = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(
                const SettingsPreferences(
                  debridStreamsEnabled: false,
                  webStreamsEnabled: true,
                  loaded: true,
                ),
              ),
            ),
            episodeDiscoveryPrefetcherProvider.overrideWithValue((
              episode, {
              required preferences,
            }) {
              startedEpisodes.add(episode.episode);
              activeHandles++;
              if (activeHandles > maximumActiveHandles) {
                maximumActiveHandles = activeHandles;
              }
              final handleNumber = startedEpisodes.length;
              final completion = Completer<void>();
              var cancelled = false;
              return EpisodeDiscoveryPrefetchHandle(
                done: completion.future,
                cancel: () async {
                  if (cancelled) return;
                  cancelled = true;
                  cancelledEpisodes.add(episode.episode);
                  if (handleNumber == 1) {
                    await firstCancellationCanFinish.future;
                  }
                  activeHandles--;
                  completion.complete();
                },
              );
            }),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 48)),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(startedEpisodes, [1]);
      expect(activeHandles, 1);
      await _selectDetailsEpisode(tester, 2);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const ValueKey('episode-manual-selector')),
        findsNothing,
      );
      expect(cancelledEpisodes, [1]);
      expect(activeHandles, 1);
      await _selectDetailsEpisode(tester, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 299));
      expect(
        find.byKey(const ValueKey('episode-manual-selector')),
        findsNothing,
      );
      expect(startedEpisodes, [1]);

      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(startedEpisodes, [1]);
      expect(activeHandles, 1);

      firstCancellationCanFinish.complete();
      await tester.pump();
      await tester.pump();
      expect(startedEpisodes, [1, 1]);
      expect(activeHandles, 1);
      expect(maximumActiveHandles, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(activeHandles, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('changing episode and leaving details cancel active prefetch', (
    tester,
  ) async {
    const anime = AnimeSummary(
      id: 47,
      title: 'Cancelable discovery',
      description: '',
      episodes: 12,
      score: 8,
    );
    final cancelledEpisodes = <int>[];
    final startedEpisodes = <int>[];
    final completions = <int, Completer<void>>{};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(
              const SettingsPreferences(
                debridStreamsEnabled: false,
                webStreamsEnabled: true,
                loaded: true,
              ),
            ),
          ),
          episodeDiscoveryPrefetcherProvider.overrideWithValue((
            episode, {
            required preferences,
          }) {
            startedEpisodes.add(episode.episode);
            final completion = completions.putIfAbsent(
              episode.episode,
              Completer<void>.new,
            );
            return EpisodeDiscoveryPrefetchHandle(
              done: completion.future,
              cancel: () async {
                cancelledEpisodes.add(episode.episode);
                if (!completion.isCompleted) completion.complete();
              },
            );
          }),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 47)),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(startedEpisodes, [1]);
    await _selectDetailsEpisode(tester, 2);
    await tester.pump();
    expect(cancelledEpisodes, [1]);
    await tester.pump(const Duration(milliseconds: 300));
    expect(startedEpisodes, [1, 2]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(cancelledEpisodes, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('episode action layout fits a smaller 16:9 TV canvas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anime = AnimeSummary(
      id: 1,
      title: 'The Example Hero and the Long Adventure Title',
      description:
          'A detailed synopsis that explains the story, its characters, and '
          'the challenges they face across a long television season.',
      episodes: 24,
      score: 8.4,
      genres: ['Action', 'Adventure', 'Fantasy'],
      format: 'TV',
      status: 'RELEASING',
      durationMinutes: 24,
      staff: const [AnimePerson(id: 10, name: 'Example Director')],
      trailer: AnimeTrailer.tryCreate(
        provider: 'youtube',
        videoId: 'abcDEF_12-3',
      ),
      relatedAnime: const [
        RelatedAnime(
          relationType: 'SEQUEL',
          anime: AnimeSummary(
            id: 2,
            title: 'The Example Hero Season 2',
            description: '',
            episodes: 12,
            score: 8.1,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeTrackingEditorServiceProvider.overrideWithValue(
            AnimeTrackingEditorService(
              tokens: EditorTestTokens(),
              factory: (_, _) => EditorTestRepository(),
            ),
          ),
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          trackingListProvider(
            TrackingListStatus.planToWatch,
          ).overrideWith((_) async => const TrackingListResult(items: [])),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Play from beginning'), findsNothing);
    expect(find.text('Start watching'), findsOneWidget);
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('Episode 1 of 24'), findsNothing);
    _expectInformationActionsHidden();
    expect(find.text('More'), findsNothing);
    expect(find.text('More Info'), findsOneWidget);
    expect(find.text('RELATED'), findsNothing);
    expect(find.text('The Example Hero Season 2'), findsNothing);
    expect(find.text('Episodes'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AspectRatio && (widget.aspectRatio - 2 / 3).abs() < .001,
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('episode-step-previous')),
        matching: find.byType(FocusableActionDetector),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('episode-step-next')),
        matching: find.byType(FocusableActionDetector),
      ),
      findsNothing,
    );
    final compactTvPoster = tester.getRect(
      find.byKey(const ValueKey('anime-details-poster')),
    );
    final compactTvInfo = tester.getRect(
      find.byKey(const ValueKey('anime-details-info')),
    );
    final compactTvActions = tester.getRect(
      find.byKey(const ValueKey('episode-actions-panel')),
    );
    expect(compactTvPoster.height / 540, closeTo(.66, .01));
    expect(compactTvPoster.right, lessThan(compactTvInfo.left));
    expect(compactTvInfo.right, lessThan(compactTvActions.left));
    final moreRect = tester.getRect(
      find.byKey(const ValueKey('anime-details-more-surface')),
    );
    expect(moreRect.width, lessThan(compactTvActions.width));
    expect(moreRect.height, lessThanOrEqualTo(34));
    expect(compactTvActions.contains(moreRect.topLeft), isTrue);
    expect(compactTvActions.contains(moreRect.bottomRight), isTrue);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('anime-details-info')),
        matching: find.byKey(const ValueKey('anime-details-more')),
      ),
      findsNothing,
    );
    await _openInformationMenu(tester);
    _expectCompactInformationMenu(tester);
    final trailerFocus = _detailsActionFocusNode(tester, 'watch-trailer');
    expect(trailerFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_detailsActionFocusNode(tester, 'menu-more').hasFocus, isTrue);
    expect(
      find.byKey(const ValueKey('anime-details-more-menu')),
      findsOneWidget,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(_detailsActionFocusNode(tester, 'menu-more').hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(trailerFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    _expectInformationActionsHidden();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    await _openInformationMenu(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_detailsActionFocusNode(tester, 'cast-crew').hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    _expectInformationActionsHidden();
    await _openInformationMenu(tester);
    expect(find.text('Adjust score'), findsNothing);
    expect(find.text('Watch status'), findsNothing);
    expect(find.text('Tracking status'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('anime-details-menu-more')));
    await tester.pumpAndSettle();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    await tester.tap(find.text('My List'));
    await tester.pumpAndSettle();
    expect(find.text('Score'), findsOneWidget);
    expect(find.text('7 / 10'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      tester.getTopLeft(find.text('Score')).dy,
      lessThan(tester.getTopLeft(find.text('Watch status')).dy),
    );
    expect(find.text('Planning'), findsOneWidget);
    expect(find.text('Watching'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Score'), findsOneWidget);
    await tester.ensureVisible(find.text('Close'));
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final hasRelatedSeries in [false, true]) {
    testWidgets('More menu stays compact on a roomy TV '
        '(related: $hasRelatedSeries)', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final anime = AnimeSummary(
        id: 54,
        title: 'Roomy TV Details',
        description: 'An action tray with a matching control height.',
        episodes: 12,
        score: 8,
        staff: const [AnimePerson(id: 1, name: 'Director')],
        trailer: AnimeTrailer.tryCreate(
          provider: 'youtube',
          videoId: 'abcDEF_12-3',
        ),
        relatedAnime: hasRelatedSeries
            ? const [
                RelatedAnime(
                  relationType: 'SEQUEL',
                  anime: AnimeSummary(
                    id: 55,
                    title: 'Roomy TV Sequel',
                    description: '',
                    episodes: 12,
                    score: 8,
                  ),
                ),
              ]
            : const [],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 54)),
        ),
      );
      await tester.pumpAndSettle();

      final referenceHeight = tester
          .getSize(find.byKey(const ValueKey('episode-action-manage-list')))
          .height;
      expect(referenceHeight, 49);
      _expectInformationActionsHidden();
      await _openInformationMenu(tester);
      final actionRects = <Rect>[
        for (final key in [
          const ValueKey('anime-details-watch-trailer-surface'),
          const ValueKey('anime-details-cast-crew-surface'),
          if (hasRelatedSeries)
            const ValueKey('anime-details-related-series-surface'),
          const ValueKey('anime-details-download-season-surface'),
        ])
          tester.getRect(find.byKey(key)),
      ];
      for (final action in actionRects) {
        expect(action.height, closeTo(referenceHeight, .01));
      }
      _expectVerticalInformationActions(actionRects, gap: 8);
      _expectCompactInformationMenu(tester, hasRelatedSeries: hasRelatedSeries);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('episode action layout scales up on a full HD TV canvas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anime = AnimeSummary(
      id: 1,
      title: 'Black Torch',
      coverImageUrl: 'https://example.com/cover.jpg',
      bannerImageUrl: 'https://example.com/banner.jpg',
      description:
          'A detailed synopsis that remains readable beside the poster and '
          'playback controls on a full resolution television layout.',
      episodes: 24,
      score: 7.8,
      genres: ['Action', 'Adventure', 'Fantasy'],
      format: 'TV',
      status: 'RELEASING',
      durationMinutes: 24,
      seasonYear: 2026,
      staff: [AnimePerson(id: 10, name: 'Example Director')],
      trailer: AnimeTrailer.tryCreate(
        provider: 'youtube',
        videoId: 'abcDEF_12-3',
      ),
      relatedAnime: [
        RelatedAnime(
          relationType: 'SEQUEL',
          anime: AnimeSummary(
            id: 2,
            title: 'Black Torch Season 2',
            description: '',
            episodes: 12,
            score: 8,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    final blurredBackdrop = find.descendant(
      of: find.byType(ImageFiltered),
      matching: find.byType(NetworkArtwork),
    );
    expect(blurredBackdrop, findsOneWidget);
    expect(
      tester.widget<NetworkArtwork>(blurredBackdrop).url,
      anime.bannerImageUrl,
    );
    expect(
      tester.widget<NetworkArtwork>(blurredBackdrop).fallbackUrl,
      anime.coverImageUrl,
    );

    expect(find.text('Episode 1 of 24'), findsNothing);
    expect(find.text('Start watching'), findsOneWidget);
    expect(find.text('Play from beginning'), findsNothing);
    expect(find.text('Play selected'), findsNothing);
    expect(find.text('Browse all episodes'), findsOneWidget);
    _expectInformationActionsHidden();
    expect(find.text('2026'), findsWidgets);
    expect(find.text('24m'), findsWidgets);
    expect(find.text('7.8 / 10'), findsOneWidget);
    await _openInformationMenu(tester);
    _expectCompactInformationMenu(tester);
    final trailerFocus = _detailsActionFocusNode(tester, 'watch-trailer');
    expect(trailerFocus.hasFocus, isTrue);
    for (final id in ['cast-crew', 'related-series', 'download-season']) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_detailsActionFocusNode(tester, id).hasFocus, isTrue);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_detailsActionFocusNode(tester, 'download-season').hasFocus, isTrue);
    final informationTray = tester.widget<Container>(
      find.byKey(const ValueKey('anime-details-more-menu')),
    );
    final episodePanel = tester.widget<Container>(
      find.byKey(const ValueKey('episode-actions-panel')),
    );
    expect(informationTray.padding, episodePanel.padding);
    final housing = informationTray.decoration! as BoxDecoration;
    expect(housing.borderRadius, BorderRadius.circular(TetoBoxStyle.radius));
    expect(housing.border, isNotNull);
    final housingGradient = housing.gradient! as LinearGradient;
    expect(housingGradient.begin, Alignment.topCenter);
    expect(housingGradient.end, Alignment.bottomCenter);
    expect(housingGradient.colors.every((color) => color.a == 1), isTrue);
    final trailerSurface = tester.widget<Container>(
      find.byKey(const ValueKey('anime-details-watch-trailer-surface')),
    );
    expect(
      trailerSurface.decoration,
      TetoBoxStyle.translucentControlDecoration(
        tester
            .element(find.byKey(const ValueKey('anime-details-more-menu')))
            .appPalette,
      ),
    );
    final stableTrailerDecoration = trailerSurface.decoration;
    trailerFocus.requestFocus();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Container>(
            find.byKey(const ValueKey('anime-details-watch-trailer-surface')),
          )
          .decoration,
      stableTrailerDecoration,
      reason: 'focus only adds the outer glow, not a new interior fill',
    );
    final focusGlow = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: find.byKey(const ValueKey('anime-details-watch-trailer')),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final glowDecoration = focusGlow.decoration! as BoxDecoration;
    expect(glowDecoration.color, isNull);
    expect(glowDecoration.gradient, isNull);
    expect(glowDecoration.boxShadow, isNotEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
    final posterRect = tester.getRect(
      find.byKey(const ValueKey('anime-details-poster')),
    );
    final infoRect = tester.getRect(
      find.byKey(const ValueKey('anime-details-info')),
    );
    final actionsRect = tester.getRect(
      find.byKey(const ValueKey('episode-actions-panel')),
    );
    expect(actionsRect.top, greaterThan(0));
    expect(actionsRect.bottom, lessThan(1080));
    expect(actionsRect.center.dy, closeTo(540, 50));
    expect(posterRect.height / 1080, closeTo(.66, .01));
    expect(posterRect.right, lessThan(infoRect.left));
    expect(infoRect.right, lessThan(actionsRect.left));
    expect(actionsRect.right, lessThanOrEqualTo(1920));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'episode number picker validates range and selects a valid episode',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const anime = AnimeSummary(
        id: 13,
        title: 'Long Running Anime',
        description: 'A show where direct episode entry is useful.',
        episodes: 12,
        score: 8,
        status: 'RELEASING',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 13)),
        ),
      );
      await tester.pumpAndSettle();

      await _openDetailsBrowser(tester);
      await tester.tap(find.byKey(const ValueKey('episode-manual-selector')));
      await tester.pumpAndSettle();
      expect(find.byType(TvKeyboardDialog), findsOneWidget);
      expect(find.text('Choose episode (1–12)'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Clear'));
      await tester.tap(find.text('9'));
      await tester.tap(find.text('9'));
      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(find.byType(TvKeyboardDialog), findsOneWidget);
      expect(find.text('Enter an episode from 1 to 12.'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Clear'));
      await tester.tap(find.text('4'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.byType(TvKeyboardDialog), findsNothing);
      expect(find.text('Episode 4 of 12'), findsOneWidget);

      expect(
        find.byKey(const ValueKey('episode-step-previous')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('episode-step-next')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('episode-browser-card-4')));
      await tester.pumpAndSettle();
      expect(find.text('Play selected'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('episode-manual-selector')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Down reaches Browse Episodes and selection restores selector focus',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const anime = AnimeSummary(
        id: 130,
        title: 'Remote Episode Browser',
        description: '',
        episodes: 12,
        score: 8,
        status: 'RELEASING',
        durationMinutes: 24,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 130)),
        ),
      );
      await tester.pumpAndSettle();

      final browse = tester.widget<TvFocusable>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('episode-browser-prompt')),
              matching: find.byType(TvFocusable),
            )
            .first,
      );
      browse.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('episode-browser-page')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('episode-browser-card-4')));
      await tester.pumpAndSettle();
      expect(find.text('Play selected'), findsOneWidget);
      expect(browse.focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(browse.focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Back closes the episode browser and restores middle focus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const anime = AnimeSummary(
      id: 131,
      title: 'Episode Browser Back',
      description: '',
      episodes: 12,
      score: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isTelevisionProvider.overrideWithValue(true),
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 131)),
      ),
    );
    await tester.pumpAndSettle();

    final selector = tester.widget<FocusableActionDetector>(
      find
          .descendant(
            of: find
                .ancestor(
                  of: find.byKey(const ValueKey('episode-browser-prompt')),
                  matching: find.byType(TvFocusable),
                )
                .first,
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    );
    selector.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final browserTransition = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey('episode-browser-transition')),
    );
    expect(browserTransition.duration, const Duration(milliseconds: 220));
    expect(
      find.byKey(const ValueKey('episode-browser-overlay')),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsNothing);
    final background = find.byKey(const ValueKey('episode-browser-backdrop'));
    expect(
      find.descendant(of: background, matching: find.byType(ImageFiltered)),
      findsNothing,
    );
    expect(
      tester
          .widget<NetworkArtwork>(
            find.descendant(
              of: background,
              matching: find.byType(NetworkArtwork),
            ),
          )
          .cacheWidth,
      480,
    );
    await tester.pump(const Duration(milliseconds: 110));
    final openingFade = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('episode-browser-overlay')),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(openingFade.opacity.value, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('episode-browser-page')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('episode-browser-overlay')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('episode-browser-page')), findsNothing);
    expect(
      find.byKey(const ValueKey('episode-browser-artwork-blur')),
      findsNothing,
    );
    expect(selector.focusNode!.hasFocus, isTrue);
    expect(find.text('Episode 1 of 12'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'episode number picker is semantics-actionable and Back restores focus',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();

      const anime = AnimeSummary(
        id: 15,
        title: 'Accessible Episode Picker',
        description: 'A show with direct episode selection.',
        episodes: 12,
        score: 8,
        status: 'RELEASING',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 15)),
        ),
      );
      await tester.pumpAndSettle();

      await _openDetailsBrowser(tester);
      final selector = find.semantics.byLabel(
        'Episode 1 of 12. Choose episode number',
      );
      expect(selector, findsOneWidget);
      final selectorFocus = tester.widget<FocusableActionDetector>(
        find
            .descendant(
              of: find.byKey(const ValueKey('episode-manual-selector')),
              matching: find.byType(FocusableActionDetector),
            )
            .first,
      );
      selectorFocus.focusNode!.requestFocus();
      await tester.pump();
      tester.semantics.tap(selector);
      await tester.pumpAndSettle();

      expect(find.byType(TvKeyboardDialog), findsOneWidget);
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.goBack,
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await tester.pump();
      expect(find.byType(TvKeyboardDialog), findsOneWidget);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.goBack,
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await tester.pumpAndSettle();

      expect(find.byType(TvKeyboardDialog), findsNothing);
      expect(selectorFocus.focusNode?.hasFocus, isTrue);
      expect(find.byType(AnimeDetailsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('manual episode selection preserves the compact airing header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anime = AnimeSummary(
      id: 14,
      title: 'Scheduled Anime',
      description: 'A currently airing series.',
      episodes: 24,
      score: 8,
      status: 'RELEASING',
      nextAiringEpisode: 13,
      nextAiringAt: DateTime.utc(2099, 9, 8, 12),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LoadedSettingsController(),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 14)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data?.startsWith('Status: Releasing · next episode in ') ??
                false) &&
            (widget.data?.endsWith('September 8, 2099') ?? false),
      ),
      findsNothing,
    );
    await _openDetailsBrowser(tester);
    await tester.tap(find.byKey(const ValueKey('episode-manual-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.tap(find.byKey(const ValueKey('tv-keyboard-key-number-1')));
    await tester.tap(find.byKey(const ValueKey('tv-keyboard-key-number-3')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('episode-browser-card-13')));
    await tester.pumpAndSettle();

    expect(find.text('Episode 13 of 24'), findsNothing);
    expect(
      find.textContaining(RegExp(r'^Next episode airing in \d+ days$')),
      findsOneWidget,
    );
    expect(find.text('September 8, 2099'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('episode-unavailable-notice')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('episode-action-selected')), findsNothing);
    await _selectDetailsEpisode(tester, 14);
    expect(find.text('Episode 14 airing'), findsOneWidget);
    expect(find.text('Date to be announced'), findsOneWidget);
    expect(find.text('September 8, 2099'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selecting a scheduled unaired episode shows its date and skips prefetch',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final anime = AnimeSummary(
        id: 12,
        title: 'Weekly Anime',
        description: 'A currently airing series.',
        episodes: 24,
        score: 8,
        status: 'RELEASING',
        nextAiringEpisode: 2,
        nextAiringAt: DateTime.utc(2099, 9, 8, 12),
      );
      final prefetchedEpisodes = <int>[];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeDetailsProvider.overrideWith((_, _) async => anime),
            trackingHomeProvider.overrideWith(
              (_) async => const TrackingHomeData(
                watching: [],
                planToWatch: [],
                completed: [],
              ),
            ),
            settingsPreferencesProvider.overrideWith(
              (_) => _LoadedSettingsController(),
            ),
            episodeDiscoveryPrefetcherProvider.overrideWithValue((
              episode, {
              required preferences,
            }) {
              prefetchedEpisodes.add(episode.episode);
              return EpisodeDiscoveryPrefetchHandle.completed();
            }),
          ],
          child: const MaterialApp(home: AnimeDetailsScreen(animeId: 12)),
        ),
      );
      await tester.pumpAndSettle();
      expect(prefetchedEpisodes, [1]);

      await _selectDetailsEpisode(tester, 2);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Episode 2 of 24'), findsNothing);
      expect(
        find.textContaining(RegExp(r'^Next episode airing in \d+ days$')),
        findsOneWidget,
      );
      expect(find.text('September 8, 2099'), findsOneWidget);
      expect(find.text('Episode 2 has not aired yet.'), findsNothing);
      expect(prefetchedEpisodes, [1]);
      expect(
        find.byKey(const ValueKey('episode-action-selected')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('future shows display a polished unreleased premiere state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anime = AnimeSummary(
      id: 11,
      title: 'Future Anime',
      description: 'This series has not premiered yet.',
      episodes: 12,
      score: null,
      status: 'NOT_YET_RELEASED',
      seasonYear: 2100,
      startDate: DateTime(2100, 4, 6),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeDetailsProvider.overrideWith((_, _) async => anime),
          trackingHomeProvider.overrideWith(
            (_) async => const TrackingHomeData(
              watching: [],
              planToWatch: [],
              completed: [],
            ),
          ),
        ],
        child: const MaterialApp(home: AnimeDetailsScreen(animeId: 11)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unreleased'), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('anime-details-unreleased-status')),
        matching: find.text('Unreleased'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(RegExp(r'^Series premieres in \d+ days$')),
      findsOneWidget,
    );
    expect(find.text('April 6, 2100'), findsOneWidget);
    expect(find.text('This series has not aired yet.'), findsNothing);
    expect(find.text('Start watching'), findsNothing);
    for (final key in const [
      'episode-action-resume',
      'episode-action-restart',
      'episode-action-selected',
      'episode-step-previous',
      'episode-step-next',
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(FocusableActionDetector),
        ),
        findsNothing,
        reason: '$key must not become a D-pad focus stop before release',
      );
    }
    final backControl = tester.widget<FocusableActionDetector>(
      find
          .descendant(
            of: find.byType(TetoBackButton),
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    );
    expect(backControl.focusNode?.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(700, 600), Size(720, 600), Size(800, 600)]) {
    testWidgets(
      'episode actions remain responsive and focusable at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final anime = AnimeSummary(
          id: 21,
          title: 'Responsive Mid Width Anime With a Long Title',
          description:
              'A longer synopsis verifies that the information column remains '
              'readable without crowding the playback actions at tablet and '
              'small television widths.',
          episodes: 24,
          score: 8.7,
          genres: ['Action', 'Adventure', 'Fantasy'],
          format: 'TV',
          status: 'RELEASING',
          durationMinutes: 24,
          seasonYear: 2026,
          staff: [AnimePerson(id: 1, name: 'Director')],
          relatedAnime: [
            RelatedAnime(
              relationType: 'SEQUEL',
              anime: AnimeSummary(
                id: 22,
                title: 'Responsive Sequel',
                description: '',
                episodes: 12,
                score: 8,
              ),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isTelevisionProvider.overrideWithValue(false),
              animeDetailsProvider.overrideWith((_, _) async => anime),
              trackingHomeProvider.overrideWith(
                (_) async => const TrackingHomeData(
                  watching: [],
                  planToWatch: [],
                  completed: [],
                ),
              ),
            ],
            child: const MaterialApp(home: AnimeDetailsScreen(animeId: 21)),
          ),
        );
        await tester.pumpAndSettle();

        final posterRect = tester.getRect(
          find.byKey(const ValueKey('anime-details-poster')),
        );
        expect(posterRect.left, greaterThanOrEqualTo(0));
        expect(posterRect.top, greaterThanOrEqualTo(0));
        expect(posterRect.right, lessThanOrEqualTo(size.width));
        expect(posterRect.bottom, lessThanOrEqualTo(size.height));

        if (size.width < 800) {
          final backControl = tester.widget<FocusableActionDetector>(
            find
                .descendant(
                  of: find.byType(TetoBackButton),
                  matching: find.byType(FocusableActionDetector),
                )
                .first,
          );
          expect(backControl.focusNode?.hasFocus, isTrue);
          await tester.ensureVisible(
            find.byKey(const ValueKey('episode-actions-panel')),
          );
          await tester.pump();
        } else {
          final resumeControl = tester.widget<FocusableActionDetector>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('episode-action-resume')),
                  matching: find.byType(FocusableActionDetector),
                )
                .first,
          );
          expect(resumeControl.focusNode?.hasFocus, isTrue);
        }
        final actionsRect = tester.getRect(
          find.byKey(const ValueKey('episode-actions-panel')),
        );
        expect(actionsRect.left, greaterThanOrEqualTo(0));
        expect(actionsRect.top, greaterThanOrEqualTo(0));
        expect(actionsRect.right, lessThanOrEqualTo(size.width));
        expect(actionsRect.bottom, lessThanOrEqualTo(size.height));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(768, 832),
    Size(1536, 2048),
    Size(800, 360),
    Size(844, 390),
  ]) {
    testWidgets(
      'episode action layout fits mobile ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final anime = AnimeSummary(
          id: 1,
          title: 'A Long Example Anime Title for a Small Mobile Screen',
          description:
              'A synopsis that remains readable while the compact page scrolls '
              'instead of forcing the television columns into a phone viewport.',
          episodes: 12,
          score: 8.2,
          genres: ['Action', 'Adventure', 'Fantasy'],
          format: 'TV',
          status: 'RELEASING',
          durationMinutes: 24,
          seasonYear: 2026,
          staff: [AnimePerson(id: 10, name: 'Example Director')],
          trailer: AnimeTrailer.tryCreate(
            provider: 'youtube',
            videoId: 'abcDEF_12-3',
          ),
          relatedAnime: [
            RelatedAnime(
              relationType: 'SEQUEL',
              anime: AnimeSummary(
                id: 2,
                title: 'Example Season Two',
                description: '',
                episodes: 12,
                score: 8,
              ),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isTelevisionProvider.overrideWithValue(false),
              animeDetailsProvider.overrideWith((_, _) async => anime),
              trackingHomeProvider.overrideWith(
                (_) async => const TrackingHomeData(
                  watching: [],
                  planToWatch: [],
                  completed: [],
                ),
              ),
            ],
            child: const MaterialApp(home: AnimeDetailsScreen(animeId: 1)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Start watching'), findsOneWidget);
        expect(find.text('Play from beginning'), findsNothing);
        expect(find.text('Play selected'), findsNothing);
        _expectInformationActionsHidden();
        expect(find.text('Episode 1 of 12'), findsNothing);
        final posterSize = tester.getSize(
          find.byKey(const ValueKey('anime-details-poster')),
        );
        expect(posterSize.width, inInclusiveRange(112, 320));
        if (size.width >= 1200) {
          expect(posterSize.width, greaterThanOrEqualTo(300));
        }
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('episode-actions-panel')))
              .dy,
          greaterThan(
            tester
                .getBottomLeft(
                  find.byKey(const ValueKey('anime-details-poster')),
                )
                .dy,
          ),
        );
        await _openInformationMenu(tester);
        _expectCompactInformationMenu(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_detailsActionFocusNode(tester, 'more').hasFocus, isTrue);
        final browserPrompt = find.byKey(
          const ValueKey('episode-browser-prompt'),
        );
        expect(browserPrompt, findsOneWidget);
        if (size == const Size(390, 844)) {
          await tester.ensureVisible(browserPrompt);
          await tester.pumpAndSettle();
          await tester.fling(browserPrompt, const Offset(0, -80), 800);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('episode-browser-page')),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}

void _expectInformationActionsHidden() {
  for (final id in [
    'watch-trailer',
    'cast-crew',
    'related-series',
    'download-season',
  ]) {
    expect(find.byKey(ValueKey('anime-details-$id')), findsNothing);
  }
  expect(
    find.byKey(const ValueKey('anime-details-information-actions')),
    findsNothing,
  );
}

AnimeSummary _moreMenuAnime() => AnimeSummary(
  id: 57,
  title: 'Menu test',
  description: '',
  episodes: 12,
  score: null,
  staff: const [AnimePerson(id: 1, name: 'Director')],
  trailer: AnimeTrailer.tryCreate(provider: 'youtube', videoId: 'abcDEF_12-3'),
  relatedAnime: const [
    RelatedAnime(
      relationType: 'SEQUEL',
      anime: AnimeSummary(
        id: 58,
        title: 'Sequel',
        description: '',
        episodes: 12,
        score: null,
      ),
    ),
  ],
);

List<Override> _moreMenuOverrides(AnimeSummary anime) => [
  animeDetailsProvider.overrideWith((_, _) async => anime),
  trackingHomeProvider.overrideWith(
    (_) async =>
        const TrackingHomeData(watching: [], planToWatch: [], completed: []),
  ),
  settingsPreferencesProvider.overrideWith((_) => _LoadedSettingsController()),
];

FocusNode _detailsActionFocusNode(WidgetTester tester, String id) => tester
    .widget<FocusableActionDetector>(
      find
          .descendant(
            of: find.byKey(ValueKey('anime-details-$id')),
            matching: find.byType(FocusableActionDetector),
          )
          .first,
    )
    .focusNode!;

Future<void> _openInformationMenu(WidgetTester tester) async {
  final more = find.byKey(const ValueKey('anime-details-more'));
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  _detailsActionFocusNode(tester, 'more').requestFocus();
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('anime-details-more-menu')), findsOneWidget);
  expect(
    find.byKey(const ValueKey('teto-modal-backdrop-blur')),
    findsNothing,
    reason: 'More Info must not blur the live page, even with blur enabled',
  );
}

void _expectCompactInformationMenu(
  WidgetTester tester, {
  bool hasRelatedSeries = true,
}) {
  final menu = find.byKey(const ValueKey('anime-details-more-menu'));
  final menuRect = tester.getRect(menu);
  final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
  final large = viewport.width >= 1500;
  final panelRect = tester.getRect(
    find.byKey(const ValueKey('episode-actions-panel')),
  );
  expect(
    menuRect.width,
    closeTo(panelRect.width.clamp(0, viewport.width - 32), .01),
  );
  if (viewport.width >= 960) {
    expect(menuRect, panelRect, reason: 'More Info replaces the whole panel');
    expect(
      tester.getRect(find.byKey(const ValueKey('anime-details-menu-more'))),
      tester.getRect(find.byKey(const ValueKey('anime-details-more'))),
      reason: 'the overlay Back control keeps the original header bounds',
    );
  }
  final referenceHeight = tester
      .getSize(find.byKey(const ValueKey('episode-action-manage-list')))
      .height;
  final mainSurface = tester.widget<Container>(
    find.descendant(
      of: find.byKey(const ValueKey('episode-action-manage-list')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).gradient != null,
      ),
    ),
  );
  expect(menuRect.left, greaterThanOrEqualTo(16));
  expect(menuRect.right, lessThanOrEqualTo(viewport.width - 16));
  expect(menuRect.top, greaterThanOrEqualTo(16));
  expect(menuRect.bottom, lessThanOrEqualTo(viewport.height - 16));
  final rects = <Rect>[];
  for (final action in [
    ('Watch trailer', 'watch-trailer'),
    ('Cast & crew', 'cast-crew'),
    if (hasRelatedSeries) ('Related series', 'related-series'),
    ('Download season', 'download-season'),
  ]) {
    final box = tester.getRect(
      find.byKey(ValueKey('anime-details-${action.$2}-surface')),
    );
    rects.add(box);
    expect(box.height, closeTo(referenceHeight, .01));
    final menuSurface = tester.widget<Container>(
      find.byKey(ValueKey('anime-details-${action.$2}-surface')),
    );
    expect(menuSurface.decoration, mainSurface.decoration);
    expect(menuSurface.padding, mainSurface.padding);
    final backing = tester.widget<DecoratedBox>(
      find.byKey(ValueKey('anime-details-${action.$2}-backing')),
    );
    expect(
      (backing.decoration as BoxDecoration).color!.a,
      1,
      reason: 'Focus stays outside; its glow must not tint row interiors',
    );
    expect(
      box.width,
      closeTo(
        tester
            .getSize(find.byKey(const ValueKey('episode-action-manage-list')))
            .width,
        .01,
      ),
    );
    expect(menuRect.contains(box.topLeft), isTrue);
    expect(menuRect.contains(box.bottomRight), isTrue);
    final label = find.text(action.$1);
    expect(tester.widget<Text>(label).style?.fontSize, large ? 18 : 14);
    expect(
      tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
      isFalse,
    );
  }
  _expectVerticalInformationActions(
    rects,
    gap: large ? 14 : (viewport.height >= 620 ? 8 : 6),
  );
  // The fixed overlay keeps normal control heights. Short panels can scroll
  // the final option without growing past the original playback housing.
}

void _expectVerticalInformationActions(
  List<Rect> actions, {
  required double gap,
}) {
  for (final action in actions) {
    expect(action.width, greaterThan(0));
    expect(action.height, closeTo(actions.first.height, .01));
  }
  for (var index = 1; index < actions.length; index++) {
    expect(actions[index].left, actions.first.left);
    expect(actions[index].width, actions.first.width);
    expect(actions[index].top - actions[index - 1].bottom, closeTo(gap, .01));
  }
}

class _DelayedSettingsController extends SettingsPreferencesController {
  _DelayedSettingsController(this.gate) : super(const FlutterSecureStorage());

  final Completer<void> gate;

  @override
  Future<void> load() async {
    await gate.future;
    state = const SettingsPreferences(
      debridStreamsEnabled: false,
      webStreamsEnabled: false,
      loaded: true,
    );
  }
}

class _LoadedSettingsController extends SettingsPreferencesController {
  _LoadedSettingsController([
    SettingsPreferences preferences = const SettingsPreferences(loaded: true),
  ]) : super(const FlutterSecureStorage()) {
    state = preferences;
  }

  @override
  Future<void> load() async {}
}

class _StaticTitleLanguageController extends TitleLanguagePreferenceController {
  _StaticTitleLanguageController(TitleLanguagePreference initial)
    : super(const FlutterSecureStorage()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

Future<void> _openDetailsBrowser(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('episode-browser-prompt')),
  );
  await tester.tap(find.byKey(const ValueKey('episode-browser-prompt')));
  await tester.pumpAndSettle();
}

Future<void> _selectDetailsEpisode(WidgetTester tester, int episode) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('episode-browser-prompt')),
  );
  await tester.tap(find.byKey(const ValueKey('episode-browser-prompt')));
  await tester.pump();
  tester
      .widget<EpisodeBrowserDialog>(find.byType(EpisodeBrowserDialog))
      .onEpisodeSelected!(episode);
  await tester.pump();
}
