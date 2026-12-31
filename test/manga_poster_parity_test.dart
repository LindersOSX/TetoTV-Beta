import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/layout/poster_card_geometry.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_shelf.dart';
import 'package:anime_tv/features/manga/presentation/manga_poster_caption.dart';
import 'package:anime_tv/features/manga/presentation/manga_poster_geometry.dart';
import 'package:anime_tv/features/manga/presentation/manga_poster_grid.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final size in const [Size(1280, 1000), Size(390, 844), Size(844, 390)]) {
    for (final subtitles in [true, false]) {
      testWidgets(
        'Browse and Library use Home metrics at $size; subtitles=$subtitles',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tv = size.width == 1280;
          final prefs = SettingsPreferences(
            loaded: true,
            showCardSubtitles: subtitles,
            thumbnailScale: 1.1,
            homeLayoutCompactness: .3,
          );
          final scroll = ScrollController();
          final first = FocusNode();
          addTearDown(scroll.dispose);
          addTearDown(first.dispose);
          final entry = MangaLibraryEntry(
            ownerKey: 'fixture',
            sourceId: 'fixture',
            entryId: '1',
            title: 'A long manga title that wraps to two lines',
            metadata: {},
            updatedAt: DateTime.utc(2026),
          );
          late double expectedWidth;
          late double expectedHeight;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isTelevisionProvider.overrideWithValue(tv),
                settingsPreferencesProvider.overrideWith(
                  (_) => _Settings(prefs),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.dark,
                home: Scaffold(
                  body: LayoutBuilder(
                    builder: (context, constraints) {
                      final geometry = mangaPosterGeometry(
                        context,
                        prefs,
                        constraints.maxWidth,
                        isTelevision: tv,
                      );
                      final home = homePosterCardGeometry(
                        screenWidth: size.width,
                        availableWidth: constraints.maxWidth,
                        compactWindow: size.width < 600,
                        matchSearchDefault: tv || size.width > size.height,
                        compactness: .3,
                      );
                      expectedWidth = home.width * prefs.thumbnailScale;
                      expectedHeight = home.height * prefs.thumbnailScale;
                      expect(geometry.width, closeTo(expectedWidth, .01));
                      expect(
                        geometry.artworkHeight + geometry.captionHeight,
                        closeTo(expectedHeight, .01),
                      );
                      return CustomScrollView(
                        controller: scroll,
                        slivers: [
                          SliverToBoxAdapter(
                            child: MangaLibraryShelf(
                              id: 'fixture',
                              title: 'My library',
                              entries: [entry],
                              progress: {},
                              preferences: prefs,
                              onOpen: (_) {},
                              onManage: (_) {},
                              onUp: () {},
                              onDown: () {},
                              onLeftEdge: () {},
                            ),
                          ),
                          MangaPosterGrid(
                            itemIds: const ['1', '2'],
                            firstFocusNode: first,
                            scrollController: scroll,
                            onExitUp: () {},
                            onExitLeft: () {},
                            itemBuilder: (_, index, node) => TvFocusable(
                              key: ValueKey('poster-$index'),
                              focusNode: node,
                              onPressed: () {},
                              child: Column(
                                children: [
                                  const Expanded(
                                    child: ColoredBox(color: Colors.black),
                                  ),
                                  MangaPosterCaption(
                                    title: entry.title,
                                    subtitle: 'Fixture source • EN',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final gridCard = tester.getSize(
            find.byKey(const ValueKey('poster-0')),
          );
          final shelfCard = tester.getSize(
            find.byKey(const ValueKey('manga-fixture-fixture-1')),
          );
          expect(gridCard.width, closeTo(expectedWidth, .01));
          expect(gridCard.height, closeTo(expectedHeight, .01));
          expect(shelfCard, gridCard);
          final title = tester.widget<Text>(find.text(entry.title).first);
          expect(title.style?.fontSize, 11);
          expect(title.maxLines, 2);
          expect(
            find.text('Fixture source • EN'),
            subtitles ? findsWidgets : findsNothing,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _Settings extends SettingsPreferencesController {
  _Settings(SettingsPreferences preferences)
    : super(const FlutterSecureStorage()) {
    state = preferences;
  }
  @override
  Future<void> load() async {}
}
