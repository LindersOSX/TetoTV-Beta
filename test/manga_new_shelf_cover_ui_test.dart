import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/manga/application/manga_cover_preferences.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_reading_shelf_provider.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_tracking_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_cover_repair_dialog.dart';
import 'package:anime_tv/features/manga/presentation/manga_tracker_reading_shelf.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/setup_sources_capture.dart';

class _Metadata extends MangaSynopsisClient {
  @override
  Future<Uri?> lookupArtwork(MangaExtensionTitle title) async => null;
  @override
  Future<List<MangaCoverCandidate>> searchCovers(
    String text,
  ) async => List.generate(
    12,
    (index) => MangaCoverCandidate(
      id: index + 1,
      title: 'Cover edition $index',
      year: 2011,
      uri: Uri.parse(
        'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/$index.jpg',
      ),
    ),
  );
}

class _NoImages extends MangaPageFetchClient {
  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) async =>
      throw const MangaPageFetchException('Fixture placeholder');
}

class _Accounts extends TrackingAccountsController {
  _Accounts(Ref ref) : super(ref, ref.read(trackingTokenServiceProvider)) {
    state = const TrackingAccountsState(
      usernames: {TrackingProvider.anilist: 'Test reader'},
    );
  }
}

void main() {
  setUpAll(loadSetupCaptureFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final size in const [Size(1280, 720), Size(360, 740)]) {
    testWidgets(
      'cover repair has remote-reachable lazy rows and saves explicitly at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final container = ProviderContainer(
          overrides: [
            isTelevisionProvider.overrideWithValue(size.width > 720),
            mangaOwnerKeyProvider.overrideWith((_) async => 'owner-a'),
            mangaSynopsisClientProvider.overrideWithValue(_Metadata()),
            mangaPageFetchClientProvider.overrideWithValue(_NoImages()),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showTetoDialog<void>(
                      context: context,
                      builder: (_) => const RepaintBoundary(
                        key: ValueKey('manga-cover-repair-capture'),
                        child: MangaCoverRepairDialog(
                          title: 'Book',
                          language: 'en',
                        ),
                      ),
                    ),
                    child: const Text('Repair'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Repair'));
        await tester.pumpAndSettle();
        final first = tester
            .widget<TvFocusable>(
              find.byKey(const ValueKey('manga-cover-choice-0')),
            )
            .focusNode!;
        first.requestFocus();
        await tester.pumpAndSettle();
        for (var i = 0; i < 6; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'manga.cover.choice.${i + 1}',
            reason: 'Cover step $i',
          );
        }
        final choice = find.byKey(const ValueKey('manga-cover-choice-6'));
        expect(tester.widget<TvFocusable>(choice).focusNode!.hasFocus, isTrue);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('manga-cover-repair-capture')),
          'manga-cover-repair-${size.width.toInt()}',
        );
        final store = container.read(mangaCoverPreferenceStoreProvider);
        final identity = mangaCoverIdentity('Book', language: 'en');
        expect(await store.read('owner-a', identity), isNull);
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('manga-cover-repair-dialog')),
          findsNothing,
        );
        expect(
          (await store.read('owner-a', identity))?.path,
          endsWith('/6.jpg'),
        );
        await tester.tap(find.text('Repair'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use automatic cover'));
        await tester.pumpAndSettle();
        expect(await store.read('owner-a', identity), isNull);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Reading shelf shows tracker progress and preserves remote exits',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final key = GlobalKey<MangaTrackerReadingShelfState>();
      final item = MangaTrackerReadingItem(
        record: MangaTrackingSearchResult(
          provider: TrackingProvider.anilist,
          mediaId: 42,
          title: 'Tracked book',
        ),
        completedChapters: 7,
      );
      var up = 0, down = 0, left = 0;
      MangaTrackerReadingItem? selected;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isTelevisionProvider.overrideWithValue(true),
            mangaOwnerKeyProvider.overrideWith((_) async => 'owner-a'),
            trackingAccountsControllerProvider.overrideWith(_Accounts.new),
            mangaSynopsisClientProvider.overrideWithValue(_Metadata()),
            mangaReadingShelfProvider(
              100,
            ).overrideWith((_) async => MangaReadingShelfData(items: [item])),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: RepaintBoundary(
                key: const ValueKey('manga-reading-shelf-capture'),
                child: SingleChildScrollView(
                  child: MangaTrackerReadingShelf(
                    key: key,
                    onOpen: (value) => selected = value,
                    onUp: () => up++,
                    onDown: () => down++,
                    onLeft: () => left++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My List · Reading'), findsOneWidget);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-reading-shelf-capture')),
        'manga-tracker-reading-shelf-tv',
      );
      expect(find.text('AniList · Ch. 7'), findsOneWidget);
      expect(key.currentState!.requestFocus(), isTrue);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(up, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(left, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(down, 1);
      await tester.tap(find.text('Tracked book'));
      expect(selected, same(item));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
