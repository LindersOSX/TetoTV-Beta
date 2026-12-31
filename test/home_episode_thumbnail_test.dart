import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/home/presentation/home_screen.dart';
import 'package:anime_tv/features/home/application/tracker_watching_shelf_provider.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _poster = 'https://example.com/anime.jpg';
const _episode = 'https://example.com/episode-3.jpg';

void main() {
  testWidgets('MAL-only Watching entries map exact IDs for episode artwork', (
    tester,
  ) async {
    await _pump(
      tester,
      remoteWatching: [
        TrackerWatchingEntry([
          const HomeTrackedAnime(
            provider: TrackingProvider.myAnimeList,
            anilistId: null,
            malId: 42,
            coverImageUrl: _poster,
            tracked: TrackedAnime(
              mediaId: 42,
              title: 'MAL title',
              status: TrackingListStatus.watching,
              progress: 5,
              totalEpisodes: 12,
            ),
          ),
        ]),
      ],
      load: (id) async {
        expect(id, 4242);
        return const {
          6: CatalogEpisodeMetadata(
            episode: 6,
            thumbnailUrl: 'https://example.com/episode-6.jpg',
          ),
        };
      },
    );
    final card = find.byKey(
      const ValueKey('home-tracker-watching-card-MAL title'),
    );
    expect(
      tester
          .widget<NetworkArtwork>(
            find.descendant(of: card, matching: find.byType(NetworkArtwork)),
          )
          .url,
      'https://example.com/episode-6.jpg',
    );
    expect(tester.takeException(), isNull);
  });
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets(
      'My List shelf uses remote EP 6 instead of local EP 3 at $size',
      (tester) async {
        await _pump(
          tester,
          size: size,
          remoteWatching: [
            TrackerWatchingEntry([
              const HomeTrackedAnime(
                provider: TrackingProvider.myAnimeList,
                anilistId: 4242,
                coverImageUrl: _poster,
                tracked: TrackedAnime(
                  mediaId: 42,
                  title: 'Remote title',
                  status: TrackingListStatus.watching,
                  progress: 5,
                  totalEpisodes: 12,
                ),
              ),
            ]),
          ],
          load: (_) async => const {
            3: CatalogEpisodeMetadata(episode: 3, thumbnailUrl: _episode),
            6: CatalogEpisodeMetadata(
              episode: 6,
              thumbnailUrl: 'https://example.com/episode-6.jpg',
            ),
          },
        );
        final card = find.byKey(
          const ValueKey('home-tracker-watching-card-4242'),
        );
        expect(
          find.descendant(of: card, matching: find.text('EP 6')),
          findsOneWidget,
        );
        final artwork = tester.widget<NetworkArtwork>(
          find.descendant(of: card, matching: find.byType(NetworkArtwork)),
        );
        expect(artwork.url, 'https://example.com/episode-6.jpg');
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.descendant(
                  of: card,
                  matching: find.byType(LinearProgressIndicator),
                ),
              )
              .value,
          closeTo(5 / 12, .001),
        );
        expect(
          find.byKey(const ValueKey('home-continue-card-4242')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        if (size.width > size.height) {
          await tester.ensureVisible(card);
          final remoteFocus = tester
              .widget<TvFocusable>(
                find
                    .ancestor(of: card, matching: find.byType(TvFocusable))
                    .first,
              )
              .focusNode!;
          remoteFocus.requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.pumpAndSettle();
          expect(remoteFocus.hasFocus, isFalse);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(remoteFocus.hasFocus, isTrue);
        }
      },
    );
  }
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets('Continue Watching uses the saved episode image at $size', (
      tester,
    ) async {
      final pending = Completer<Map<int, CatalogEpisodeMetadata>>();
      var lookups = 0;
      await _pump(
        tester,
        size: size,
        load: (id) {
          lookups++;
          expect(id, 4242);
          return pending.future;
        },
      );
      final card = find.byKey(const ValueKey('home-continue-card-4242'));
      final image = find.descendant(
        of: card,
        matching: find.byType(NetworkArtwork),
      );
      final before = tester.getSize(card);
      expect(tester.widget<NetworkArtwork>(image).url, _poster);
      pending.complete(const {
        2: CatalogEpisodeMetadata(
          episode: 2,
          thumbnailUrl: 'https://example.com/wrong-episode.jpg',
        ),
        3: CatalogEpisodeMetadata(episode: 3, thumbnailUrl: _episode),
      });
      await tester.pumpAndSettle();
      final artwork = tester.widget<NetworkArtwork>(image);
      expect(artwork.url, _episode);
      expect(artwork.fallbackUrl, _poster);
      expect(tester.getSize(card), before);
      expect(
        find.descendant(of: card, matching: find.text('EP 3')),
        findsOneWidget,
      );
      final progress = find.descendant(
        of: card,
        matching: find.byType(LinearProgressIndicator),
      );
      expect(
        tester.widget<LinearProgressIndicator>(progress).value,
        closeTo(1 / 3, .001),
      );
      // Portrait Watch History deliberately retains its anime poster.
      final historyImage = find.descendant(
        of: find.byKey(const ValueKey('home-poster-card-4242')),
        matching: find.byType(NetworkArtwork),
      );
      expect(tester.widget<NetworkArtwork>(historyImage).url, _poster);
      expect(lookups, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final failure in [false, true]) {
    testWidgets(
      'episode metadata ${failure ? 'failure' : 'absence'} keeps the anime fallback',
      (tester) async {
        await _pump(
          tester,
          load: (_) async {
            if (failure) throw StateError('Episode metadata unavailable');
            return const {
              2: CatalogEpisodeMetadata(episode: 2, thumbnailUrl: _episode),
            };
          },
        );
        final image = find.descendant(
          of: find.byKey(const ValueKey('home-continue-card-4242')),
          matching: find.byType(NetworkArtwork),
        );
        expect(tester.widget<NetworkArtwork>(image).url, _poster);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'unmatched local history never requests a fabricated metadata ID',
    (tester) async {
      var lookups = 0;
      await _pump(
        tester,
        mediaId: -5,
        load: (_) async {
          lookups++;
          return {};
        },
      );
      expect(lookups, 0);
      final image = find.descendant(
        of: find.byKey(const ValueKey('home-continue-card--5')),
        matching: find.byType(NetworkArtwork),
      );
      expect(tester.widget<NetworkArtwork>(image).url, _poster);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tracker-only cards use the recorded episode without parsing translated text',
    (tester) async {
      await _pump(
        tester,
        saved: false,
        load: (_) async => const {
          3: CatalogEpisodeMetadata(episode: 3, thumbnailUrl: _episode),
        },
      );
      final image = find.descendant(
        of: find.byKey(const ValueKey('home-continue-card-4242')),
        matching: find.byType(NetworkArtwork),
      );
      expect(tester.widget<NetworkArtwork>(image).url, _episode);
      expect(find.text('EP 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(960, 540),
  int mediaId = 4242,
  bool saved = true,
  List<TrackerWatchingEntry> remoteWatching = const [],
  required Future<Map<int, CatalogEpisodeMetadata>> Function(int) load,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    initialSetupCompletedStorageKey: 'true',
    homeResumeShelvesManualStorageKey: 'true',
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final tv = size.width > size.height;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        trackerWatchingAniListIdProvider.overrideWith((_, malId) async {
          expect(malId, 42);
          return 4242;
        }),
        trackerWatchingShelfProvider.overrideWithValue(
          AsyncData(remoteWatching),
        ),
        isTelevisionProvider.overrideWithValue(tv),
        settingsPreferencesProvider.overrideWith((_) => _Settings(tv)),
        trendingAnimeProvider.overrideWith((_) async => []),
        seasonalAnimeProvider.overrideWith((_) async => []),
        animeDetailsProvider.overrideWith(
          (_, id) async => AnimeSummary(
            id: id,
            title: 'Saved title',
            description: '',
            episodes: 12,
            score: 8,
          ),
        ),
        animeDubCatalogProvider.overrideWith(
          (_) async => AnimeDubCatalog(dubbedIds: {}),
        ),
        animeEpisodeMetadataProvider.overrideWith((_, id) => load(id)),
        trackingHomeProvider.overrideWith(
          (_) async => TrackingHomeData(
            watching: saved
                ? []
                : [
                    HomeTrackedAnime(
                      provider: TrackingProvider.anilist,
                      anilistId: mediaId,
                      coverImageUrl: _poster,
                      tracked: const TrackedAnime(
                        mediaId: 4242,
                        title: 'Tracked title',
                        status: TrackingListStatus.watching,
                        progress: 3,
                        totalEpisodes: 12,
                      ),
                    ),
                  ],
            planToWatch: [],
            completed: [],
          ),
        ),
        recentPlaybackProvider.overrideWith(
          (_) async => saved
              ? [
                  PlaybackCheckpoint(
                    anilistMediaId: mediaId,
                    episode: 3,
                    title: 'Saved title',
                    coverImageUrl: _poster,
                    position: const Duration(minutes: 8),
                    duration: const Duration(minutes: 24),
                    updatedAt: DateTime(2026, 10, 6),
                  ),
                ]
              : [],
        ),
        dismissedContinueWatchingProvider.overrideWith((_) async => <int>{}),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

class _Settings extends SettingsPreferencesController {
  _Settings(bool tv) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      showHero: false,
      loaded: true,
      interfaceMode: tv ? InterfaceMode.television : InterfaceMode.phone,
    );
  }
  @override
  Future<void> load() async {}
}
