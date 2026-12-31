import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_chapter_sheet.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/setup_sources_capture.dart';

final _title = MangaExtensionTitle(
  providerId: 'provider',
  providerName: 'Source',
  id: 'title',
  title: 'Example manga',
  language: 'en',
);
MangaExtensionChapter _chapter(int number) => MangaExtensionChapter(
  id: 'c$number',
  title: 'Chapter $number',
  chapter: '$number',
  index: number,
);
MangaReadingProgress _progress(
  int number, {
  bool completed = false,
  bool bookmarked = false,
  int? pageCount,
  int updated = 1,
}) => MangaReadingProgress(
  ownerKey: 'owner.test',
  sourceId: 'source',
  entryId: 'entry',
  chapterId: mangaExtensionChapterId(_title.providerId, _title.id, 'c$number'),
  chapterNumber: number.toDouble(),
  pageIndex: pageCount == null ? 0 : 2,
  pageOffset: 0,
  pageCount: pageCount,
  completed: completed,
  bookmarked: bookmarked,
  updatedAt: DateTime.utc(2026, 9, 5, 0, updated),
);

void main() {
  setUpAll(loadSetupCaptureFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('chapter header Down maps to its matching filter column', (
    tester,
  ) async {
    await _pump(tester, fullScreen: true);
    await _tap(tester, 'manga-chapter-options');
    for (final pair in [
      ('manga-chapter-library', 'manga-chapter-sort'),
      ('manga-chapter-continue', 'manga-chapter-unread-filter'),
      ('manga-chapter-options', 'manga-chapter-bookmarks-filter'),
    ]) {
      final top = _action(tester, pair.$1).focusNode!;
      top.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        _action(tester, pair.$2).focusNode!.hasFocus,
        isTrue,
        reason: '${pair.$1} -> ${pair.$2}',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(top.hasFocus, isTrue);
    }
  });

  testWidgets('fills a missing source synopsis without delaying chapters', (
    tester,
  ) async {
    final result = Completer<MangaExtensionMetadata?>();
    final client = _SynopsisFixture(() => result.future);
    await _pump(tester, fullScreen: true, synopsis: client, settle: false);
    expect(find.text('Loading description…'), findsOneWidget);
    expect(find.text('Chapter 1'), findsWidgets);
    result.complete(
      const MangaExtensionMetadata(
        description: 'Science &amp; time.<br>A second line.',
        descriptionSource: 'AniList',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Science & time.\nA second line.'), findsOneWidget);
    expect(find.text('Synopsis from AniList'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('source synopsis wins and fallback errors do not hide chapters', (
    tester,
  ) async {
    var calls = 0;
    final client = _SynopsisFixture(() async {
      calls++;
      throw StateError('private failure');
    });
    await _pump(
      tester,
      fullScreen: true,
      synopsis: client,
      metadata: const MangaExtensionMetadata(description: 'Source synopsis.'),
    );
    expect(calls, 0);
    expect(find.text('Source synopsis.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, fullScreen: true, synopsis: client);
    expect(calls, 1);
    expect(
      find.text('No description available for this manga.'),
      findsOneWidget,
    );
    expect(find.text('Chapter 1'), findsWidgets);
    expect(find.textContaining('private failure'), findsNothing);
  });

  for (final size in const [Size(1280, 720), Size(320, 568)]) {
    testWidgets(
      'full manga details show metadata and offline badges at $size',
      (tester) async {
        await _pump(
          tester,
          size: size,
          fullScreen: true,
          metadata: const MangaExtensionMetadata(
            description: '<p>A time travel story.</p>',
            author: 'Fixture author',
            artist: 'Fixture artist',
            genre: 'Science fiction',
            statusLabel: 'Ongoing',
          ),
          downloads: [
            MangaDownloadJob(
              id: 'download.c2',
              sourceId: mangaExtensionSourceId(_title.providerId),
              entryId: mangaExtensionEntryId(_title.providerId, _title.id),
              chapterId: mangaExtensionChapterId(
                _title.providerId,
                _title.id,
                'c2',
              ),
              seriesTitle: _title.title,
              chapterLabel: 'Chapter 2',
              status: MangaDownloadJobStatus.completed,
              relativeDirectory: 'manga/c2',
              completedPages: 12,
              receivedBytes: 100,
              pageCount: 12,
              queuePosition: 0,
              retryCount: 0,
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          ],
        );
        expect(find.text('Fixture author'), findsOneWidget);
        expect(find.text('Fixture artist'), findsOneWidget);
        expect(find.text('Science fiction'), findsOneWidget);
        expect(find.text('A time travel story.'), findsOneWidget);
        expect(find.textContaining('Ongoing'), findsOneWidget);
        expect(find.text('Back'), findsOneWidget);
        expect(tester.getSize(find.byType(MangaChapterSheet)), size);
        if (size.width >= 720) {
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'manga.chapters.continue',
          );
        }
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('manga-chapters-capture')),
          'manga-full-details-${size.width.toInt()}',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('manga-chapter-row-c2')),
          200,
          scrollable: find.descendant(
            of: find.byKey(const ValueKey('manga-chapter-scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('manga-chapter-row-c2')),
            matching: find.text('Downloaded'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('manga-chapter-row-c1')),
            matching: find.text('Downloaded'),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'details description is remote reachable and chapter focus survives reading',
    (tester) async {
      await _pump(
        tester,
        size: const Size(960, 540),
        fullScreen: true,
        metadata: MangaExtensionMetadata(
          description: List.filled(30, 'A long time travel story.').join(' '),
        ),
        onRead: (_, _) async {
          await Navigator.of(
            tester.element(find.byType(MangaChapterSheet)),
          ).push<void>(
            MaterialPageRoute(
              builder: (context) => Scaffold(
                body: TextButton(
                  autofocus: true,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Finish reading'),
                ),
              ),
            ),
          );
        },
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.synopsis',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.continue',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final chapter = _action(tester, 'manga-chapter-read-c2').focusNode!;
      expect(chapter.hasFocus, isTrue);
      await _tap(tester, 'manga-chapter-read-c2');
      expect(find.text('Finish reading'), findsOneWidget);
      await tester.tap(find.text('Finish reading'));
      await tester.pumpAndSettle();
      expect(chapter.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV chapters keep the action column and stop at list boundaries',
    (tester) async {
      await _pump(
        tester,
        size: const Size(1280, 720),
        chapters: [for (var i = 1; i <= 40; i++) _chapter(i)],
      );
      _action(tester, 'manga-chapter-continue').focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.c1.0',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.c1.1',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.c2.1',
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-chapters-capture')),
        'manga-chapters-compact-tv',
      );
      for (var i = 0; i < 42; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.c40.1',
      );
      final scroll = tester
          .widget<CustomScrollView>(
            find.byKey(const ValueKey('manga-chapter-scroll')),
          )
          .controller!;
      expect(scroll.offset, greaterThan(500));
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.continue',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.chapters.close',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('TV chapter options and actions fit enlarged text', (
    tester,
  ) async {
    await _pump(tester, size: const Size(960, 540), textScale: 1.6);
    await _tap(tester, 'manga-chapter-options');
    expect(find.byKey(const ValueKey('manga-chapter-sort')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tap(tester, 'manga-chapter-options');
    _action(tester, 'manga-chapter-continue').focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.chapters.c1.0',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.chapters.c1.1',
    );
    expect(tester.takeException(), isNull);
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-chapters-capture')),
      'manga-chapters-large-text-tv',
    );
  });

  testWidgets('chapter panel fits narrow touch screens with scaled text', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 568), textScale: 1.4);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('manga-chapter-read-c1')),
      180,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('manga-chapter-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('manga-chapter-read-c1')), findsOneWidget);
  });

  testWidgets(
    'sort and filters preserve full reading order for chapter callbacks',
    (tester) async {
      final controller = _FakeController()
        ..rows = [_progress(2, completed: true)];
      List<MangaExtensionChapter>? received;
      MangaExtensionChapter? selected;
      await _pump(
        tester,
        controller: controller,
        chapters: [_chapter(3), _chapter(1), _chapter(2)],
        onRead: (chapter, ordered) {
          selected = chapter;
          received = ordered;
        },
      );
      await _tap(tester, 'manga-chapter-sort');
      await _tap(tester, 'manga-chapter-unread-filter');
      expect(find.byKey(const ValueKey('manga-chapter-row-c2')), findsNothing);
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('manga-chapter-row-c3')))
            .dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('manga-chapter-row-c1')))
              .dy,
        ),
      );
      await _tap(tester, 'manga-chapter-read-c3');
      expect(selected?.id, 'c3');
      expect(received!.map((chapter) => chapter.id), ['c1', 'c2', 'c3']);
      expect(() => received!.clear(), throwsUnsupportedError);
    },
  );

  testWidgets(
    'Continue selects latest unfinished reading, not a newer bookmark',
    (tester) async {
      final controller = _FakeController()
        ..rows = [
          _progress(1, pageCount: 10, updated: 2),
          _progress(2, pageCount: 10, updated: 4),
          _progress(3, bookmarked: true, updated: 6),
        ];
      String? selected;
      await _pump(
        tester,
        controller: controller,
        onRead: (chapter, _) => selected = chapter.id,
      );
      await _tap(tester, 'manga-chapter-continue');
      expect(selected, 'c2');
    },
  );

  testWidgets(
    'Continue advances from a completed last-read chapter to next unread',
    (tester) async {
      final last = _progress(1, completed: true);
      final controller = _FakeController()
        ..rows = [last]
        ..last = last;
      String? selected;
      await _pump(
        tester,
        controller: controller,
        onRead: (chapter, _) => selected = chapter.id,
      );
      await _tap(tester, 'manga-chapter-continue');
      expect(selected, 'c2');
    },
  );

  testWidgets('read and bookmark controls persist and update filters', (
    tester,
  ) async {
    final controller = _FakeController();
    await _pump(tester, controller: controller);
    await _tap(tester, 'manga-chapter-status-c1');
    expect(controller.readWrites, [('c1', true)]);
    await _tap(tester, 'manga-chapter-bookmark-c1');
    expect(controller.bookmarkWrites, [('c1', true)]);
    await _tap(tester, 'manga-chapter-bookmarks-filter');
    expect(find.byKey(const ValueKey('manga-chapter-row-c1')), findsOneWidget);
    expect(find.byKey(const ValueKey('manga-chapter-row-c2')), findsNothing);
    expect(find.text('Bookmarked'), findsOneWidget);
    await _tap(tester, 'manga-chapter-status-c1');
    expect(controller.readWrites.last, ('c1', false));
  });

  testWidgets('failed chapter loads show safe Retry and can recover', (
    tester,
  ) async {
    var loads = 0;
    await _pump(
      tester,
      load: () async {
        if (++loads == 1) {
          throw StateError('secret=https://private.invalid/token');
        }
        return [_chapter(1)];
      },
    );
    expect(find.textContaining('private.invalid'), findsNothing);
    await _tap(tester, 'manga-chapter-load-retry');
    expect(loads, 2);
    expect(find.byKey(const ValueKey('manga-chapter-row-c1')), findsOneWidget);
  });

  testWidgets(
    'unknown history disables progress filters and batch until retry',
    (tester) async {
      final controller = _FakeController()..historyFails = true;
      final batches = <List<MangaExtensionChapter>>[];
      await _pump(tester, controller: controller, onDownloadMany: batches.add);
      await _tap(tester, 'manga-chapter-options');
      expect(_action(tester, 'manga-chapter-download-5').enabled, isFalse);
      expect(_action(tester, 'manga-chapter-unread-filter').enabled, isFalse);
      expect(
        find.byKey(const ValueKey('manga-chapter-continue')),
        findsNothing,
      );
      controller.historyFails = false;
      await _tap(tester, 'manga-chapter-history-retry');
      expect(_action(tester, 'manga-chapter-download-5').enabled, isTrue);
      await _tap(tester, 'manga-chapter-download-5');
      expect(batches.single.length, 3);
    },
  );

  testWidgets(
    'library request is serialized and failure is safely recoverable',
    (tester) async {
      final first = Completer<bool>();
      var writes = 0;
      await _pump(
        tester,
        onLibrary: () => ++writes == 1 ? first.future : Future.value(true),
      );
      await tester.tap(find.byKey(const ValueKey('manga-chapter-library')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('manga-chapter-library')));
      expect(writes, 1);
      first.completeError(StateError('private-token'));
      await tester.pumpAndSettle();
      expect(
        find.text('Your library could not be updated. Try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('private-token'), findsNothing);
      await _tap(tester, 'manga-chapter-library');
      expect(find.text('Remove from library'), findsOneWidget);
    },
  );

  testWidgets(
    'explicit next 5 or 10 downloads exclude read chapters and ignore display filters',
    (tester) async {
      final controller = _FakeController()
        ..rows = [_progress(2, completed: true), _progress(4, completed: true)];
      final batches = <List<MangaExtensionChapter>>[];
      await _pump(
        tester,
        controller: controller,
        chapters: List.generate(15, (i) => _chapter(i + 1)),
        onDownloadMany: batches.add,
      );
      await _tap(tester, 'manga-chapter-sort');
      await _tap(tester, 'manga-chapter-bookmarks-filter');
      await _tap(tester, 'manga-chapter-download-5');
      expect(batches[0].map((chapter) => chapter.id), [
        'c1',
        'c3',
        'c5',
        'c6',
        'c7',
      ]);
      await _tap(tester, 'manga-chapter-download-10');
      expect(batches[1].length, 10);
      expect(
        batches[1].any((chapter) => chapter.id == 'c2' || chapter.id == 'c4'),
        isFalse,
      );
    },
  );

  testWidgets(
    'TV arrows reach actions, select reads, and Back closes only chapter dialog',
    (tester) async {
      String? selected;
      await _pump(
        tester,
        dialog: true,
        onRead: (chapter, _) => selected = chapter.id,
      );
      final focus = tester
          .widget<FocusableActionDetector>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('manga-chapter-continue')),
                  matching: find.byType(FocusableActionDetector),
                )
                .first,
          )
          .focusNode!;
      focus.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selected, 'c1');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MangaChapterSheet), findsNothing);
      expect(find.text('Underlying manga library'), findsOneWidget);
    },
  );

  testWidgets('all-read chapters disable Continue and unread downloads', (
    tester,
  ) async {
    final controller = _FakeController()
      ..rows = [for (var n = 1; n <= 3; n++) _progress(n, completed: true)];
    await _pump(tester, controller: controller);
    expect(find.text('All chapters read'), findsOneWidget);
    expect(find.byKey(const ValueKey('manga-chapter-continue')), findsNothing);
    await _tap(tester, 'manga-chapter-options');
    expect(_action(tester, 'manga-chapter-download-5').enabled, isFalse);
    await _tap(tester, 'manga-chapter-unread-filter');
    expect(find.text('No chapters match these filters.'), findsOneWidget);
  });

  testWidgets(
    'profile changes prevent old-sheet callbacks from mutating the new profile',
    (tester) async {
      var reads = 0;
      var libraries = 0;
      await _pump(
        tester,
        onRead: (_, _) {
          reads++;
        },
        onLibrary: () async {
          libraries++;
          return true;
        },
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MangaChapterSheet)),
      );
      container.invalidate(mangaExtensionControllerProvider);
      container.read(mangaExtensionControllerProvider.notifier);
      await _tap(tester, 'manga-chapter-continue');
      await _tap(tester, 'manga-chapter-library');
      expect(reads, 0);
      expect(libraries, 0);
      expect(
        find.text('Profile changed. Close and reopen this manga.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'read and chapter status errors preserve existing state without raw details',
    (tester) async {
      final controller = _FakeController()..statusFails = true;
      await _pump(
        tester,
        controller: controller,
        onRead: (_, _) async => throw StateError('secret-source-url'),
      );
      await _tap(tester, 'manga-chapter-continue');
      expect(
        find.text(
          'This chapter could not be opened. Check the source and try again.',
        ),
        findsOneWidget,
      );
      await _tap(tester, 'manga-chapter-status-c1');
      expect(
        find.text('Chapter status could not be saved. Try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret-source-url'), findsNothing);
      expect(controller.rows, isEmpty);
    },
  );
}

Future<void> _pump(
  WidgetTester tester, {
  _FakeController? controller,
  List<MangaExtensionChapter>? chapters,
  Future<List<MangaExtensionChapter>> Function()? load,
  FutureOr<void> Function(MangaExtensionChapter, List<MangaExtensionChapter>)?
  onRead,
  FutureOr<void> Function(List<MangaExtensionChapter>)? onDownloadMany,
  Future<bool> Function()? onLibrary,
  Size size = const Size(1280, 1000),
  double textScale = 1,
  bool dialog = false,
  bool fullScreen = false,
  MangaExtensionMetadata? metadata,
  MangaSynopsisClient? synopsis,
  bool settle = true,
  List<MangaDownloadJob> downloads = const [],
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final sheet = MangaChapterSheet(
    title: _title,
    fullScreen: fullScreen,
    metadata: () => metadata,
    downloads: downloads,
    initiallyInLibrary: false,
    loadChapters:
        load ?? () async => chapters ?? [_chapter(1), _chapter(2), _chapter(3)],
    onRead: onRead ?? (_, _) {},
    onDownload: (_) {},
    onDownloadMany: onDownloadMany ?? (_) {},
    onLibrary: onLibrary ?? () async => true,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mangaSynopsisClientProvider.overrideWithValue(
          synopsis ?? _SynopsisFixture(() async => null),
        ),
        isTelevisionProvider.overrideWithValue(size.width >= 720),
        mangaExtensionControllerProvider.overrideWith(
          (_) => controller ?? _FakeController(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: RepaintBoundary(
          key: const ValueKey('manga-chapters-capture'),
          child: Scaffold(
            body: dialog
                ? Builder(
                    builder: (context) => Column(
                      children: [
                        const Text('Underlying manga library'),
                        TextButton(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => sheet,
                          ),
                          child: const Text('Open chapters'),
                        ),
                      ],
                    ),
                  )
                : sheet,
          ),
        ),
      ),
    ),
  );
  if (dialog) {
    await tester.tap(find.text('Open chapters'));
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty &&
      (key == 'manga-chapter-sort' ||
          key.endsWith('-filter') ||
          key == 'manga-chapter-download-5' ||
          key == 'manga-chapter-download-10')) {
    await _tap(tester, 'manga-chapter-options');
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

TvFocusable _action(WidgetTester tester, String key) =>
    tester.widget<TvFocusable>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TvFocusable),
      ),
    );

class _SynopsisFixture extends MangaSynopsisClient {
  _SynopsisFixture(this.result);
  final Future<MangaExtensionMetadata?> Function() result;
  @override
  Future<MangaExtensionMetadata?> lookup(MangaExtensionTitle title) => result();
}

class _FakeController extends MangaExtensionController {
  _FakeController()
    : super(
        addonStore: AddonStore(TetoTvDatabase.instance),
        mangaStore: MangaStore(),
        identityStore: ProtectedMangaExtensionIdentityStore(
          const FlutterSecureStorage(),
        ),
        ownerKey: () async => 'owner.test',
      );
  List<MangaReadingProgress> rows = [];
  MangaReadingProgress? last;
  bool historyFails = false;
  bool statusFails = false;
  final readWrites = <(String, bool)>[];
  final bookmarkWrites = <(String, bool)>[];

  @override
  Future<List<MangaReadingProgress>> chapterHistory(
    MangaExtensionTitle title,
  ) async {
    if (historyFails) throw StateError('secret-source-url');
    return rows;
  }

  @override
  Future<MangaReadingProgress?> lastRead(MangaExtensionTitle title) async =>
      last;
  @override
  Future<void> markRead(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    required bool completed,
  }) async {
    if (statusFails) throw StateError('secret-source-url');
    readWrites.add((chapter.id, completed));
    _update(chapter, completed: completed);
  }

  @override
  Future<void> bookmark(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    required bool bookmarked,
  }) async {
    if (statusFails) throw StateError('secret-source-url');
    bookmarkWrites.add((chapter.id, bookmarked));
    _update(chapter, bookmarked: bookmarked);
  }

  void _update(
    MangaExtensionChapter chapter, {
    bool? completed,
    bool? bookmarked,
  }) {
    final key = mangaExtensionChapterId(title.providerId, title.id, chapter.id);
    final old = rows.where((row) => row.chapterId == key).firstOrNull;
    rows = [
      ...rows.where((row) => row.chapterId != key),
      _progress(
        chapter.chapterNumber!.toInt(),
        completed: completed ?? old?.completed ?? false,
        bookmarked: bookmarked ?? old?.bookmarked ?? false,
      ),
    ];
  }

  MangaExtensionTitle get title => _title;
}
