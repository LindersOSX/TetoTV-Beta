import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/application/anime_title_logo_provider.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/home/application/tracker_watching_shelf_provider.dart';
import 'package:anime_tv/features/home/presentation/home_screen.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/tracking/application/anime_tracking_editor_service.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_editor_dialog.dart';
import 'package:anime_tv/features/tracking/presentation/tracking_status_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'anime_tracking_editor_test.dart'
    show EditorTestRepository, EditorTestTokens;

const _title = 'Shared editor title';

void main() {
  for (final shelf in HomeShelf.values) {
    testWidgets(
      'remote hold on ${shelf.name} opens the shared My List editor',
      (tester) async {
        final repo = _RecordingRepository();
        await _pump(
          tester,
          shelf: shelf,
          repos: {TrackingProvider.anilist: repo},
        );
        final heldFocus = await _hold(tester, shelf);
        expect(find.byType(AnimeTrackingEditorDialog), findsOneWidget);
        expect(find.text('Watch status'), findsOneWidget);
        expect(find.text('Score'), findsOneWidget);
        expect(find.text('7 / 10'), findsOneWidget);
        expect(find.text('AniListUser'), findsOneWidget);
        expect(repo.readIds!.anilistId, 101);
        expect(repo.readIds!.malId, 202);
        expect(repo.writes, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(AnimeTrackingEditorDialog), findsNothing);
        expect(heldFocus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets(
      'Home score editing preserves progress and supports account switching at $size',
      (tester) async {
        final anilist = _RecordingRepository();
        final mal = _RecordingRepository(score: 9);
        await _pump(
          tester,
          shelf: HomeShelf.tracking,
          size: size,
          repos: {
            TrackingProvider.anilist: anilist,
            TrackingProvider.myAnimeList: mal,
          },
        );
        await _hold(
          tester,
          HomeShelf.tracking,
          touch: size.width < size.height,
        );
        final slider = find.byKey(const ValueKey('anime-score-slider-focus'));
        await tester.ensureVisible(slider);
        tester.widget<TvFocusable>(slider).focusNode!.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(find.text('8 / 10'), findsOneWidget);
        final save = find.byKey(const ValueKey('anime-tracker-save'));
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(anilist.writes, ['score:8.0']);
        expect(mal.writes, isEmpty);
        final accounts = find.byKey(
          const ValueKey('anime-tracker-account-selector'),
        );
        await tester.ensureVisible(accounts);
        await tester.tap(accounts);
        await tester.pumpAndSettle();
        final malAccount = find.byKey(
          const ValueKey('anime-tracker-myanimelist'),
        );
        await tester.ensureVisible(malAccount);
        await tester.tap(malAccount);
        await tester.pumpAndSettle();
        expect(find.text('9 / 10'), findsOneWidget);
        expect(find.text('MALUser'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  for (final provider in [
    TrackingProvider.myAnimeList,
    TrackingProvider.kitsu,
    TrackingProvider.simkl,
  ]) {
    testWidgets(
      '${provider.displayName}-only Home entries retain their native tracking ID',
      (tester) async {
        final repo = _RecordingRepository();
        await _pump(
          tester,
          shelf: HomeShelf.trackerWatching,
          nativeOnly: true,
          repos: {provider: repo},
        );
        await _hold(tester, HomeShelf.trackerWatching, nativeOnly: true);
        expect(find.byType(AnimeTrackingEditorDialog), findsOneWidget);
        expect(repo.readIds!.anilistId, isNull);
        expect(switch (provider) {
          TrackingProvider.myAnimeList => repo.readIds!.malId,
          TrackingProvider.kitsu => repo.readIds!.kitsuId,
          TrackingProvider.simkl => repo.readIds!.simklId,
          _ => null,
        }, _nativeId(provider));
        expect(find.text('7 / 10'), findsOneWidget);
        expect(repo.writes, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'local removal stays separate from tracker edits and remains cancellable',
    (tester) async {
      final repo = _RecordingRepository();
      await _pump(
        tester,
        shelf: HomeShelf.history,
        repos: {TrackingProvider.anilist: repo},
      );
      await _hold(tester, HomeShelf.history);
      final remove = find.byKey(
        const ValueKey('anime-tracker-button-Remove locally'),
      );
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.byType(AnimeTrackingEditorDialog), findsNothing);
      expect(find.text('Remove from this TV?'), findsOneWidget);
      expect(
        find.textContaining('Connected anime trackers will not be changed.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
      expect(
        find.byKey(const ValueKey('home-poster-card-101')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home bulk status action closes the editor before opening the shared picker',
    (tester) async {
      final repo = _RecordingRepository();
      await _pump(
        tester,
        shelf: HomeShelf.planned,
        repos: {TrackingProvider.anilist: repo},
      );
      final focus = await _hold(tester, HomeShelf.planned);
      final all = find.byKey(
        const ValueKey('anime-tracker-button-Status on all linked trackers'),
      );
      await tester.ensureVisible(all);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byType(AnimeTrackingEditorDialog), findsNothing);
      expect(find.byType(TrackingStatusOptions), findsOneWidget);
      expect(find.text('Planning'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      expect(repo.writes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('synthetic local history IDs never become tracker IDs', (
    tester,
  ) async {
    final repo = _RecordingRepository();
    await _pump(
      tester,
      shelf: HomeShelf.history,
      localId: -7,
      repos: {TrackingProvider.anilist: repo},
    );
    await _hold(tester, HomeShelf.history, localId: -7);
    final dialog = tester.widget<AnimeTrackingEditorDialog>(
      find.byType(AnimeTrackingEditorDialog),
    );
    expect(dialog.ids.isEmpty, isTrue);
    expect(
      find.byKey(const ValueKey('anime-tracker-button-Remove locally')),
      findsOneWidget,
    );
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

Future<FocusNode> _hold(
  WidgetTester tester,
  HomeShelf shelf, {
  bool touch = false,
  bool nativeOnly = false,
  int localId = 101,
}) async {
  final prefix = switch (shelf) {
    HomeShelf.tracking => 'home-continue-card',
    HomeShelf.trackerWatching => 'home-tracker-watching-card',
    _ => 'home-poster-card',
  };
  final id = nativeOnly && shelf == HomeShelf.trackerWatching
      ? _title
      : localId;
  final card = find.byKey(ValueKey('$prefix-$id'));
  expect(card, findsOneWidget);
  await tester.ensureVisible(card);
  final focusable = tester.widget(card) is TvFocusable
      ? card
      : shelf == HomeShelf.tracking || shelf == HomeShelf.trackerWatching
      ? find.ancestor(of: card, matching: find.byType(TvFocusable)).first
      : find.descendant(of: card, matching: find.byType(TvFocusable)).first;
  final focus = tester.widget<TvFocusable>(focusable).focusNode!;
  focus.requestFocus();
  await tester.pumpAndSettle();
  if (touch) {
    await tester.longPress(card);
  } else {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
  return focus;
}

int _nativeId(TrackingProvider provider) => switch (provider) {
  TrackingProvider.anilist => 101,
  TrackingProvider.myAnimeList => 202,
  TrackingProvider.kitsu => 303,
  TrackingProvider.simkl => 404,
};

Future<void> _pump(
  WidgetTester tester, {
  required HomeShelf shelf,
  required Map<TrackingProvider, _RecordingRepository> repos,
  Size size = const Size(960, 540),
  bool nativeOnly = false,
  int localId = 101,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    initialSetupCompletedStorageKey: 'true',
    'home_shelves_v3': shelf.name,
    homeResumeShelvesManualStorageKey: 'true',
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final tv = size.width > size.height;
  final provider = repos.keys.first;
  HomeTrackedAnime tracked(TrackingListStatus status) => HomeTrackedAnime(
    provider: provider,
    coverImageUrl: null,
    anilistId: nativeOnly ? null : 101,
    malId: nativeOnly
        ? (provider == TrackingProvider.myAnimeList ? 202 : null)
        : 202,
    tracked: TrackedAnime(
      mediaId: _nativeId(provider),
      title: _title,
      status: status,
      progress: 4,
      totalEpisodes: 12,
    ),
  );
  final anime = AnimeSummary(
    id: 101,
    idMal: 202,
    title: _title,
    description: '',
    episodes: 12,
    score: 8,
    nextAiringEpisode: 5,
    nextAiringAt: DateTime(2027),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isTelevisionProvider.overrideWithValue(tv),
        settingsPreferencesProvider.overrideWith((_) => _Settings(tv)),
        trackingAccountsControllerProvider.overrideWith(
          (ref) => _Accounts(ref),
        ),
        animeTrackingEditorServiceProvider.overrideWithValue(
          AnimeTrackingEditorService(
            tokens: EditorTestTokens(providers: repos.keys.toSet()),
            factory: (provider, _) => repos[provider]!,
          ),
        ),
        trackingListProvider.overrideWith(
          (_, _) async => const TrackingListResult(items: []),
        ),
        trackerWatchingShelfProvider.overrideWithValue(
          AsyncData([
            TrackerWatchingEntry([tracked(TrackingListStatus.watching)]),
          ]),
        ),
        trackerWatchingAniListIdProvider.overrideWith((_, _) async => null),
        trendingAnimeProvider.overrideWith(
          (_) async => [
            const AnimeSummary(
              id: 1,
              title: 'Hero',
              description: '',
              episodes: 1,
              score: 8,
            ),
            anime,
          ],
        ),
        seasonalAnimeProvider.overrideWith((_) async => [anime]),
        latestReleasesProvider.overrideWith(
          (_) async => LatestReleasePage(
            items: [
              LatestRelease(
                anime: anime,
                releasedAt: DateTime.utc(2026, 10, 20),
                kind: LatestReleaseKind.episodes,
                episode: 4,
              ),
            ],
            hasNextPage: false,
            asOf: DateTime.utc(2026, 10, 20),
          ),
        ),
        animeEpisodeMetadataProvider.overrideWith((_, _) async => {}),
        animeDubCatalogProvider.overrideWith(
          (_) async => AnimeDubCatalog(dubbedIds: {}),
        ),
        animeTitleLogoProvider.overrideWith((_, _) async => null),
        trackingHomeProvider.overrideWith(
          (_) async => TrackingHomeData(
            watching: [tracked(TrackingListStatus.watching)],
            planToWatch: [tracked(TrackingListStatus.planToWatch)],
            completed: [tracked(TrackingListStatus.completed)],
          ),
        ),
        recentPlaybackProvider.overrideWith(
          (_) async => [
            PlaybackCheckpoint(
              anilistMediaId: localId,
              malMediaId: localId > 0 ? 202 : null,
              episode: 3,
              title: _title,
              position: const Duration(minutes: 8),
              duration: const Duration(minutes: 24),
              updatedAt: DateTime(2026, 10, 9),
            ),
          ],
        ),
        dismissedContinueWatchingProvider.overrideWith((_) async => <int>{}),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

class _RecordingRepository extends EditorTestRepository {
  _RecordingRepository({super.score});
  TrackingMediaIds? readIds;
  @override
  Future<AnimeTrackingEditorState> readAnimeEditor(TrackingMediaIds ids) {
    readIds = ids;
    return super.readAnimeEditor(ids);
  }
}

class _Settings extends SettingsPreferencesController {
  _Settings(bool tv) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      showHero: false,
      loaded: true,
      languageChoiceCompleted: true,
      interfaceMode: tv ? InterfaceMode.television : InterfaceMode.phone,
    );
  }
  @override
  Future<void> load() async {}
}

class _Accounts extends TrackingAccountsController {
  _Accounts(Ref ref) : super(ref, EditorTestTokens(providers: {}));
  @override
  Future<void> load() async {}
}
