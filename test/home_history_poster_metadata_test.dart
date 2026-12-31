import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/poster_metadata_overlay.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/home/presentation/home_screen.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _metadata = AnimeSummary(
  id: 4242,
  idMal: 1,
  title: 'Catalog title',
  description: '',
  episodes: 12,
  score: 8.8,
  status: 'RELEASING',
  seasonYear: 2026,
  durationMinutes: 24,
  hasJapaneseVoiceCast: true,
);

void main() {
  for (final size in const [Size(960, 540), Size(390, 844)]) {
    for (final source in const ['trending', 'seasonal', 'details']) {
      testWidgets(
        'Watch history shares poster overlays from $source at $size',
        (tester) async {
          var lookups = 0;
          await _pumpHistory(
            tester,
            size: size,
            trending: source == 'trending' ? [_metadata] : [],
            seasonal: source == 'seasonal' ? [_metadata] : [],
            load: (_) async {
              lookups++;
              return _metadata;
            },
          );
          final card = _historyCard(4242);
          final artwork = find.descendant(
            of: card,
            matching: find.byKey(const ValueKey('home-artwork-4242')),
          );
          expect(card, findsOneWidget);
          final badge = find.descendant(
            of: card,
            matching: find.byType(PosterAiringStatusBadge),
          );
          final overlay = find.descendant(
            of: card,
            matching: find.byType(PosterMetadataOverlay),
          );
          expect(badge, findsOneWidget);
          expect(
            tester.widget<PosterAiringStatusBadge>(badge).status,
            'RELEASING',
          );
          expect(overlay, findsOneWidget);
          final metadata = tester.widget<PosterMetadataOverlay>(overlay);
          expect(metadata.score, 8.8);
          expect(metadata.releaseYear, 2026);
          expect(metadata.audioLabel, 'DUB/SUB');
          expect(
            find.descendant(of: card, matching: find.text('24m')),
            findsNothing,
          );
          expect(lookups, source == 'details' ? 1 : 0);
          final artRect = tester.getRect(artwork);
          for (final tag in [badge, overlay]) {
            final rect = tester.getRect(tag);
            expect(artRect.contains(rect.topLeft), isTrue);
            expect(
              artRect.contains(rect.bottomRight - const Offset(.1, .1)),
              isTrue,
            );
          }
          _expectSavedProgress(tester, card);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Watch history remains usable while metadata loads or fails', (
    tester,
  ) async {
    final pending = Completer<AnimeSummary>();
    await _pumpHistory(tester, load: (_) => pending.future);
    final card = find.byKey(const ValueKey('home-poster-card-4242'));
    final originalSize = tester.getSize(card);
    _expectSavedProgress(tester, card);
    expect(
      find.descendant(of: card, matching: find.text('SUB')),
      findsOneWidget,
    );
    pending.completeError(StateError('Catalog unavailable'));
    await tester.pumpAndSettle();
    expect(tester.getSize(card), originalSize);
    _expectSavedProgress(tester, card);
    expect(find.byType(PosterAiringStatusBadge), findsNothing);
    expect(
      find.descendant(of: card, matching: find.text('SUB')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Watch history metadata preference hides only the bottom overlay',
    (tester) async {
      await _pumpHistory(
        tester,
        showMetadata: false,
        load: (_) async => _metadata,
      );
      final card = find.byKey(const ValueKey('home-poster-card-4242'));
      expect(find.byType(PosterAiringStatusBadge), findsOneWidget);
      expect(find.byType(PosterMetadataOverlay), findsNothing);
      _expectSavedProgress(tester, card);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Watch history never uses metadata belonging to a different ID', (
    tester,
  ) async {
    await _pumpHistory(
      tester,
      load: (_) async => const AnimeSummary(
        id: 99,
        title: 'Unrelated show',
        description: '',
        episodes: 10,
        score: 9,
        status: 'FINISHED',
        seasonYear: 2007,
      ),
    );
    final card = find.byKey(const ValueKey('home-poster-card-4242'));
    expect(find.byType(PosterAiringStatusBadge), findsNothing);
    final overlay = find.descendant(
      of: card,
      matching: find.byType(PosterMetadataOverlay),
    );
    expect(overlay, findsOneWidget);
    final metadata = tester.widget<PosterMetadataOverlay>(overlay);
    expect(metadata.audioLabel, 'SUB');
    expect(metadata.score, isNull);
    expect(metadata.releaseYear, isNull);
    _expectSavedProgress(tester, card);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Unmatched local history does not request a synthetic catalog ID',
    (tester) async {
      var lookups = 0;
      await _pumpHistory(
        tester,
        mediaId: -5,
        load: (_) async {
          lookups++;
          return _metadata;
        },
      );
      expect(lookups, 0);
      final card = find.byKey(const ValueKey('home-poster-card--5'));
      expect(
        find.descendant(of: card, matching: find.text('SUB')),
        findsOneWidget,
      );
      _expectSavedProgress(tester, card);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Recently completed keeps SUB when no MAL ID is available', (
    tester,
  ) async {
    await _pumpHistory(
      tester,
      tracking: const TrackingHomeData(
        watching: [],
        planToWatch: [],
        completed: [
          HomeTrackedAnime(
            tracked: TrackedAnime(
              mediaId: 8800,
              title: 'Completed title',
              status: TrackingListStatus.completed,
              progress: 12,
              totalEpisodes: 12,
            ),
            provider: TrackingProvider.anilist,
            anilistId: 8800,
            coverImageUrl: null,
          ),
        ],
      ),
      load: (_) async => _metadata,
    );
    final card = find.byKey(const ValueKey('home-poster-card-8800'));
    await tester.scrollUntilVisible(
      card,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('SUB')),
      findsOneWidget,
    );
    final connect = find.byKey(
      const ValueKey('home-continue-card-Connect your tracker'),
    );
    expect(
      find.descendant(of: connect, matching: find.text('SUB')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

Finder _historyCard(int id) => find.ancestor(
  of: find.text('Saved title'),
  matching: find.byKey(ValueKey('home-poster-card-$id')),
);

void _expectSavedProgress(WidgetTester tester, Finder card) {
  expect(
    find.descendant(of: card, matching: find.text('Saved title')),
    findsOneWidget,
  );
  expect(
    find.descendant(of: card, matching: find.text('Episode 3 • 8:00')),
    findsOneWidget,
  );
  final progress = find.descendant(
    of: card,
    matching: find.byType(LinearProgressIndicator),
  );
  expect(progress, findsOneWidget);
  expect(
    tester.widget<LinearProgressIndicator>(progress).value,
    closeTo(1 / 3, .001),
  );
}

Future<void> _pumpHistory(
  WidgetTester tester, {
  Size size = const Size(960, 540),
  int mediaId = 4242,
  bool showMetadata = true,
  List<AnimeSummary> trending = const [],
  List<AnimeSummary> seasonal = const [],
  TrackingHomeData tracking = const TrackingHomeData(
    watching: [],
    planToWatch: [],
    completed: [],
  ),
  required Future<AnimeSummary> Function(int) load,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    initialSetupCompletedStorageKey: 'true',
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final television = size.width > size.height;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        animeDubCatalogProvider.overrideWith(
          (_) async => AnimeDubCatalog(dubbedIds: {1}),
        ),
        isTelevisionProvider.overrideWithValue(television),
        settingsPreferencesProvider.overrideWith(
          (_) => _HistorySettings(
            SettingsPreferences(
              interfaceMode: television
                  ? InterfaceMode.television
                  : InterfaceMode.phone,
              showHero: false,
              showPosterMetadata: showMetadata,
              loaded: true,
            ),
          ),
        ),
        trendingAnimeProvider.overrideWith((_) async => trending),
        seasonalAnimeProvider.overrideWith((_) async => seasonal),
        animeDetailsProvider.overrideWith((_, id) => load(id)),
        trackingHomeProvider.overrideWith((_) async => tracking),
        recentPlaybackProvider.overrideWith(
          (_) async => [
            PlaybackCheckpoint(
              anilistMediaId: mediaId,
              title: 'Saved title',
              episode: 3,
              position: const Duration(minutes: 8),
              duration: const Duration(minutes: 24),
              updatedAt: DateTime(2026, 10, 3),
              completed: true,
            ),
          ],
        ),
        dismissedContinueWatchingProvider.overrideWith(
          (_) async => const <int>{},
        ),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

class _HistorySettings extends SettingsPreferencesController {
  _HistorySettings(SettingsPreferences initial)
    : super(const FlutterSecureStorage()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}
