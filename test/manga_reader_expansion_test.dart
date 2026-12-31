import 'dart:ui' as ui;
import 'support/setup_sources_capture.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/manga/application/manga_preferences_controller.dart';
import 'package:anime_tv/features/manga/application/manga_reader_rotation.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_image_safety.dart';
import 'package:anime_tv/features/manga/domain/manga_page_bookmark.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_border_trim.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_library_sheet.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MangaReaderRequest request({
  String owner = 'profile',
  String source = 'source',
  String chapter = 'chapter',
  int count = 10,
  String? pageId,
  bool withChapters = false,
  Future<MangaReaderRequest> Function()? refresh,
}) => MangaReaderRequest(
  sourceId: source,
  publicationId: 'publication',
  chapterId: chapter,
  ownerKey: owner,
  seriesTitle: 'Manga',
  chapterTitle: 'Chapter 1',
  refreshChapter: refresh,
  chapters: withChapters
      ? [
          for (var i = 1; i <= 30; i++)
            MangaReaderChapter(id: 'chapter-$i', title: 'Chapter $i'),
        ]
      : [],
  resolveChapter: withChapters
      ? (id) async => request(chapter: id, withChapters: true)
      : null,
  pages: List.generate(
    count,
    (i) => MangaReaderPage(
      id: pageId ?? 'page-$i',
      index: i,
      resource: MangaRemotePageResource(
        uri: Uri.parse('https://example.com/$i.png'),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  setUpAll(loadSetupCaptureFonts);
  test('recovery keeps exact position and all runtime capabilities', () {
    final old = request();
    final fresh = request(refresh: () async => request());
    final resumed = fresh.recoveringPosition(old, 6, .372);
    expect(resumed.initialPageIndex, 6);
    expect(resumed.initialPageOffset, .372);
    expect(resumed.refreshChapter, same(fresh.refreshChapter));
    expect(
      () => request(owner: 'other').recoveringPosition(old, 6, .3),
      throwsStateError,
    );
    expect(
      () => request(source: 'other').recoveringPosition(old, 6, .3),
      throwsStateError,
    );
    expect(
      () => request(chapter: 'other').recoveringPosition(old, 6, .3),
      throwsStateError,
    );
    expect(
      () => request(count: 4).recoveringPosition(old, 6, .3),
      throwsStateError,
    );
    expect(
      () => request(
        count: 1,
        pageId: 'changed',
      ).recoveringPosition(request(count: 1), 0, 0),
      throwsStateError,
    );
  });

  test(
    'bookmark validation rejects invalid positions, duplicates and capabilities',
    () {
      expect(
        () => MangaPageBookmark(
          chapterId: 'c',
          chapterTitle: 'C',
          pageIndex: 10,
          pageCount: 10,
          pageOffset: 0,
        ),
        throwsFormatException,
      );
      expect(
        () => MangaPageBookmark(
          chapterId: 'c',
          chapterTitle: 'C',
          pageIndex: 0,
          pageCount: 10,
          pageOffset: double.nan,
        ),
        throwsFormatException,
      );
      final b = MangaPageBookmark(
        chapterId: 'c',
        chapterTitle: 'C',
        pageIndex: 2,
        pageCount: 10,
        pageOffset: .25,
      );
      expect(
        () => validateMangaPageBookmarks({
          'sourceId': 's',
          'entryId': 'e',
          'bookmarks': [b.toJson(), b.toJson()],
        }),
        throwsFormatException,
      );
      expect(
        () => validateMangaPageBookmarks({
          'sourceId': 's',
          'entryId': 'e',
          'bookmarks': [],
          'token': 'unwanted',
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'page anchors are profile-scoped, survive reopening and never alter progress',
    () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => createMangaTables(db),
        ),
      );
      addTearDown(db.close);
      final store = MangaStore(databaseProvider: () async => db);
      final b = MangaPageBookmark(
        chapterId: 'c',
        chapterTitle: 'Chapter 1',
        pageIndex: 4,
        pageCount: 15,
        pageOffset: .42,
      );
      Future<void> toggle() => store.togglePageBookmark(
        ownerKey: 'profile',
        sourceId: 'source',
        entryId: 'publication',
        bookmark: b,
      );
      await toggle();
      final reopened = MangaStore(databaseProvider: () async => db);
      final saved = await reopened.pageBookmarks(
        ownerKey: 'profile',
        sourceId: 'source',
        entryId: 'publication',
      );
      expect(saved.single.pageIndex, 4);
      expect(saved.single.pageOffset, .42);
      expect(
        await store.pageBookmarks(
          ownerKey: 'other',
          sourceId: 'source',
          entryId: 'publication',
        ),
        isEmpty,
      );
      expect(
        await store.progress(
          ownerKey: 'profile',
          sourceId: 'source',
          entryId: 'publication',
        ),
        isNull,
      );
      final beforeRemoval = await store.pageBookmarkRecords('profile');
      await toggle();
      expect(
        await store.pageBookmarks(
          ownerKey: 'profile',
          sourceId: 'source',
          entryId: 'publication',
        ),
        isEmpty,
      );
      // An older transferred record cannot resurrect a deliberately removed bookmark.
      await store.restorePageBookmarkRecord(
        'profile',
        beforeRemoval.single['data'] as Map<String, dynamic>,
        beforeRemoval.single['updatedAt'] as int,
      );
      expect(
        await store.pageBookmarks(
          ownerKey: 'profile',
          sourceId: 'source',
          entryId: 'publication',
        ),
        isEmpty,
      );
    },
  );

  test(
    'trimming removes only reliable edge borders and leaves safety margins',
    () {
      Uint8List pixels({bool blank = false, bool colored = false}) {
        final data = Uint8List(100 * 100 * 4);
        for (var y = 0; y < 100; y++) {
          for (var x = 0; x < 100; x++) {
            final inside = !blank && x >= 10 && x < 90 && y >= 10 && y < 90;
            final p = (y * 100 + x) * 4;
            data[p] = inside ? 50 : 255;
            data[p + 1] = inside
                ? 50
                : colored
                ? 120
                : 255;
            data[p + 2] = inside
                ? 50
                : colored
                ? 120
                : 255;
            data[p + 3] = 255;
          }
        }
        return data;
      }

      expect(
        detectMangaBorders(pixels(), 100, 100),
        const Rect.fromLTRB(.08, .08, .92, .92),
      );
      expect(
        detectMangaBorders(pixels(blank: true), 100, 100),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
      expect(
        detectMangaBorders(pixels(colored: true), 100, 100),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
      expect(
        detectMangaBorders(Uint8List(1), 999, 999),
        const Rect.fromLTWH(0, 0, 1, 1),
      );
      final withEdgeText = pixels();
      withEdgeText[(50 * 100 + 1) * 4] = 0;
      expect(detectMangaBorders(withEdgeText, 100, 100).left, 0);
    },
  );

  test(
    'rotation lease honors phone-only policy, releases, and cannot reset newer reader',
    () async {
      final events = <List<dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'SystemChrome.setPreferredOrientations') {
              events.add(call.arguments as List<dynamic>);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final first = MangaReaderRotationLease();
      first.apply(MangaReaderRotation.portrait, phone: false);
      await first.settled;
      expect(events, isEmpty);
      first.apply(MangaReaderRotation.portrait, phone: true);
      await first.settled;
      expect(events.last, [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.portraitDown',
      ]);
      first.dispose();
      final second = MangaReaderRotationLease();
      second.apply(MangaReaderRotation.landscape, phone: true);
      await second.settled;
      expect(events.last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      second.apply(MangaReaderRotation.automatic, phone: true);
      await second.settled;
      expect(events.last, isEmpty);
      second.dispose();
      await second.settled;
      expect(events.last, isEmpty);
    },
  );

  testWidgets(
    'border renderer crops decoded artwork and immediately restores original when off',
    (tester) async {
      late ui.Image image;
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 100, 100),
          Paint()..color = Colors.white,
        );
        canvas.drawRect(
          const Rect.fromLTWH(10, 10, 80, 80),
          Paint()..color = Colors.black,
        );
        final picture = recorder.endRecording();
        image = await picture.toImage(100, 100);
        picture.dispose();
      });
      addTearDown(image.dispose);
      MangaImageInfo? dimensions;
      Widget scene(bool enabled) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 300,
            child: MangaBorderTrim(
              enabled: enabled,
              info: const MangaImageInfo(
                type: MangaArchiveImageType.png,
                width: 100,
                height: 100,
              ),
              fit: BoxFit.contain,
              onImageInfo: (info) => dimensions = info,
              child: Semantics(
                image: true,
                label: 'Page 1',
                child: RawImage(image: image, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(scene(true));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump();
      expect(dimensions?.width, 84);
      expect(dimensions?.height, 84);
      await tester.pumpWidget(scene(false));
      await tester.pump();
      expect(dimensions?.width, 100);
      expect(dimensions?.height, 100);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(800, 360),
    const Size(960, 540),
    const Size(1920, 1080),
  ]) {
    testWidgets(
      'chapter/bookmark panel stays bounded with large text at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Builder(
              builder: (context) => RepaintBoundary(
                key: const ValueKey('manga-library-capture'),
                child: Scaffold(
                  body: Center(
                    child: MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(textScaler: TextScaler.linear(1.4)),
                      child: MangaReaderLibrarySheet(
                        request: request(withChapters: true),
                        pageIndex: 4,
                        bookmarks: [],
                        onToggleBookmark: () async => [],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('manga-library-close')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('manga-library-capture')),
          'manga-reader-chapters-${size.width.toInt()}',
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
