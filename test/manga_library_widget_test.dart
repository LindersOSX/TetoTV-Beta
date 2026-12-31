import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_view.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/setup_sources_capture.dart';

const _owner = 'owner.library.test';
final _date = DateTime.utc(2026, 9, 5);

MangaLibraryEntry _entry(
  String id, {
  String? title,
  String category = '',
  MangaLibraryStatus status = MangaLibraryStatus.planToRead,
  int updates = 0,
  int added = 0,
}) => MangaLibraryEntry(
  ownerKey: _owner,
  sourceId: 'source.test',
  entryId: id,
  title: title ?? id,
  metadata: const {'kind': 'seanime-manga-extension'},
  updatedAt: _date.add(Duration(minutes: added)),
  category: category,
  status: status,
  newChapterCount: updates,
);

final _entries = [
  _entry(
    'alpha',
    title: 'Alpha manga',
    category: 'Favorites',
    status: MangaLibraryStatus.reading,
    updates: 2,
    added: 1,
  ),
  _entry(
    'beta',
    title: 'Beta manga',
    category: 'Favorites',
    status: MangaLibraryStatus.completed,
    added: 3,
  ),
  _entry(
    'gamma',
    title: 'Gamma manga',
    category: 'Weekend',
    updates: 5,
    added: 2,
  ),
];

MangaReadingProgress _progress(String id, {int minute = 0}) =>
    MangaReadingProgress(
      ownerKey: _owner,
      sourceId: 'source.test',
      entryId: id,
      chapterId: 'chapter.5',
      chapterNumber: 5,
      pageIndex: 6,
      pageOffset: .4,
      pageCount: 12,
      completed: false,
      updatedAt: _date.add(Duration(minutes: minute)),
    );

MangaDownloadJob _download(String id, MangaDownloadJobStatus status) =>
    MangaDownloadJob(
      id: 'download.$id',
      sourceId: 'source.test',
      entryId: id,
      chapterId: 'chapter.5',
      seriesTitle: id,
      chapterLabel: 'Chapter 5',
      status: status,
      relativeDirectory: 'manga/download.$id',
      completedPages: 12,
      receivedBytes: 100,
      pageCount: 12,
      queuePosition: 0,
      retryCount: 0,
      createdAt: _date,
      updatedAt: _date,
    );

void main() {
  setUpAll(() async {
    await loadSetupCaptureFonts();
    if (!captureSetupSources) {
      await (FontLoader(
        'Roboto',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    }
  });
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({
      'input_use_built_in_keyboard': 'false',
    }),
  );

  testWidgets(
    'manga shelves use saved reading, update and completed-download data',
    (tester) async {
      final events = <String>[];
      await _pump(
        tester,
        store: _HistoryStore()
          ..rows = [
            _progress('alpha'),
            _progress('gamma', minute: 10),
            _progress('beta', minute: 20),
          ],
        downloads: [
          _download('alpha', MangaDownloadJobStatus.completed),
          _download('gamma', MangaDownloadJobStatus.failed),
        ],
        onContinue: (entry) => events.add('resume:${entry.entryId}'),
        onOpen: (entry) => events.add('chapters:${entry.entryId}'),
        onOpenDownload: (job) => events.add('offline:${job.id}'),
      );
      List<String> ids(String shelf) => tester
          .widget<MangaLibraryShelf>(_shelf(shelf))
          .entries
          .map((entry) => entry.entryId)
          .toList();
      expect(ids('continue'), ['gamma', 'alpha']);
      expect(ids('library'), ['alpha', 'beta', 'gamma']);
      expect(ids('updates'), ['alpha', 'gamma']);
      expect(ids('downloaded'), ['alpha']);
      expect(find.text('Continue watching'), findsNothing);
      final resume = find.byKey(
        const ValueKey('manga-continue-source.test-gamma'),
      );
      await _tap(tester, resume);
      await _tap(tester, _row('gamma'));
      await _tap(
        tester,
        find.byKey(const ValueKey('manga-downloaded-source.test-alpha')),
      );
      expect(events, [
        'resume:gamma',
        'chapters:gamma',
        'offline:download.alpha',
      ]);
      final resumeShelf = tester.widget<MangaLibraryShelf>(_shelf('continue'));
      expect(resumeShelf.progress['source.test\ngamma']!.pageIndex, 6);
      expect(resumeShelf.progress['source.test\ngamma']!.pageOffset, .4);
      final bar = tester
          .widgetList<LinearProgressIndicator>(
            find.descendant(
              of: _shelf('continue'),
              matching: find.byType(LinearProgressIndicator),
            ),
          )
          .first;
      expect(bar.value, closeTo(7 / 12, .00001));
      await _toggleFilter(tester, 'New chapters');
      expect(ids('library'), ['alpha', 'gamma']);
      await _toggleFilter(tester, 'Downloaded');
      expect(ids('library'), ['alpha']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final configuration in [
    (size: const Size(1280, 720), scale: 1.0, tv: true),
    (size: const Size(390, 844), scale: 1.0, tv: false),
    (size: const Size(320, 568), scale: 1.5, tv: false),
  ]) {
    testWidgets(
      'Continue reading matches library portrait cards at ${configuration.size.width.toInt()}px and ${configuration.scale}x text',
      (tester) async {
        final events = <String>[];
        await _pump(
          tester,
          size: configuration.size,
          scale: configuration.scale,
          television: configuration.tv,
          entries: [
            _entry(
              'alpha',
              title: 'Steins;Gate - Hiyoku Renri no Sweets Honey',
            ),
          ],
          store: _HistoryStore()..rows = [_progress('alpha')],
          onContinue: (entry) => events.add('resume:${entry.entryId}'),
        );
        final resume = find.byKey(
          const ValueKey('manga-continue-source.test-alpha'),
        );
        await _reveal(tester, resume);
        final cardSize = tester.getSize(resume);
        expect(cardSize, tester.getSize(_row('alpha')));
        final cover = find.descendant(
          of: resume,
          matching: find.byType(MangaArtwork),
        );
        final coverSize = tester.getSize(cover);
        expect(
          coverSize,
          tester.getSize(
            find.descendant(
              of: _row('alpha'),
              matching: find.byType(MangaArtwork),
            ),
          ),
        );
        // Home now owns the portrait geometry; caption space stays fixed even
        // when an optional subtitle or enlarged system text is present.
        expect(coverSize.height, greaterThan(coverSize.width));
        expect(
          cardSize.height - coverSize.height,
          closeTo(60 * configuration.scale, .001),
        );
        expect(
          find.descendant(of: resume, matching: find.byType(CircleAvatar)),
          findsNothing,
        );
        final caption = find.descendant(
          of: resume,
          matching: find.text('Ch. 5 · p. 7'),
        );
        expect(caption, findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(caption).didExceedMaxLines,
          isFalse,
        );
        final bar = tester.widget<LinearProgressIndicator>(
          find.descendant(
            of: resume,
            matching: find.byType(LinearProgressIndicator),
          ),
        );
        expect(bar.value, closeTo(7 / 12, .00001));
        if (configuration.tv) {
          tester
              .state<MangaLibraryShelfState>(_shelf('continue'))
              .requestFocus();
          await tester.pumpAndSettle();
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'manga.library.shelf.continue.item.0',
          );
          final focusedCard = tester.widget<AnimatedContainer>(
            find.descendant(
              of: resume,
              matching: find.byType(AnimatedContainer),
            ),
          );
          expect(
            (focusedCard.foregroundDecoration! as BoxDecoration)
                .border!
                .top
                .color,
            AppColors.focusRing,
          );
        }
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('manga-library-capture')),
          'manga-continue-portrait-${configuration.size.width.toInt()}',
        );
        await _tap(tester, resume);
        expect(events, ['resume:alpha']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'TV manga shelves remember columns, reveal lazy cards and restore options focus',
    (tester) async {
      final entries = List.generate(
        24,
        (index) => _entry(
          'manga${index.toString().padLeft(2, '0')}',
          status: MangaLibraryStatus.reading,
          updates: 1,
        ),
      );
      await _pump(
        tester,
        size: const Size(1280, 720),
        entries: entries,
        store: _HistoryStore()
          ..rows = entries.map((entry) => _progress(entry.entryId)).toList(),
        downloads: entries
            .map(
              (entry) =>
                  _download(entry.entryId, MangaDownloadJobStatus.completed),
            )
            .toList(),
      );
      tester.state<MangaLibraryShelfState>(_shelf('continue')).requestFocus();
      await tester.pumpAndSettle();
      Future<void> moveRight(int count) async {
        for (var i = 0; i < count; i++) {
          await _press(tester, LogicalKeyboardKey.arrowRight);
        }
      }

      void focused(String id, int index) {
        final node = FocusManager.instance.primaryFocus!;
        expect(node.debugLabel, 'manga.library.shelf.$id.item.$index');
        final rect = tester.getRect(find.byWidget(node.context!.widget));
        expect(rect.left, greaterThanOrEqualTo(-1));
        expect(rect.right, lessThanOrEqualTo(1281));
        expect(rect.top, greaterThanOrEqualTo(-1));
        expect(rect.bottom, lessThanOrEqualTo(721));
      }

      await moveRight(20);
      focused('continue', 20);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await moveRight(14);
      focused('library', 14);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await moveRight(9);
      focused('updates', 9);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await moveRight(7);
      focused('downloaded', 7);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      focused('downloaded', 7);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      focused('updates', 9);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      focused('library', 14);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-library-capture')),
        'manga-home-shelves-tv',
      );
      await _press(tester, LogicalKeyboardKey.arrowUp);
      focused('continue', 20);
      await _press(tester, LogicalKeyboardKey.contextMenu);
      expect(
        find.byKey(const ValueKey('manga-library-choice-dialog')),
        findsOneWidget,
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-library-capture')),
        'manga-home-card-options-tv',
      );
      await _press(tester, LogicalKeyboardKey.escape);
      focused('continue', 20);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        'manga.library.filters',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone manga home has horizontal shelves and touch card options',
    (tester) async {
      await _pump(
        tester,
        television: false,
        size: const Size(390, 844),
        store: _HistoryStore()..rows = [_progress('alpha'), _progress('gamma')],
      );
      await _reveal(
        tester,
        find.byKey(const ValueKey('manga-continue-source.test-alpha')),
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-library-capture')),
        'manga-home-shelves-phone',
      );
      await tester.drag(
        find.byKey(const ValueKey('manga-library-shelf-continue')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find
            .byKey(const ValueKey('manga-continue-source.test-gamma'))
            .hitTestable(),
        findsOneWidget,
      );
      await _openOptions(tester, 'alpha');
      expect(find.text('Organize'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'removing the active category never strands the selector menu focus',
    (tester) async {
      await _pump(tester);
      await _choose(tester, 'Category', 'Favorites');
      await _pump(tester, entries: [_entry('delta', category: 'New category')]);
      expect(find.text('No manga matches these filters'), findsOneWidget);
      await _openFilters(tester);
      await _tap(tester, _choice('Category'));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.0',
      );
      await _press(tester, LogicalKeyboardKey.select);
      expect(_row('delta'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.category',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('every library filter paints the shared TV focus ring', (
    tester,
  ) async {
    await _pump(tester, size: const Size(960, 540));
    await _openFilters(tester);
    final nodes = tester
        .widgetList<FocusableActionDetector>(
          find.descendant(
            of: find.byKey(const ValueKey('manga-library-filters-dialog')),
            matching: find.byType(FocusableActionDetector),
          ),
        )
        .map((widget) => widget.focusNode)
        .whereType<FocusNode>()
        .where(
          (node) => const {
            'manga.library.sort',
            'manga.library.category',
            'manga.library.status',
            'manga.library.updates',
            'manga.library.downloaded',
            'manga.library.filters.clear',
            'manga.library.filters.done',
          }.contains(node.debugLabel),
        )
        .toList();
    expect(nodes, hasLength(7));
    for (final node in nodes) {
      node.requestFocus();
      await tester.pumpAndSettle();
      final control = node.context!
          .findAncestorWidgetOfExactType<TvFocusable>();
      expect(
        control,
        isNotNull,
        reason: '${node.debugLabel} needs a visible TV ring.',
      );
      final animated = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byWidget(control!),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(
        (animated.foregroundDecoration! as BoxDecoration).border!.top.color,
        AppColors.focusRing,
      );
      expect(
        (animated.decoration! as BoxDecoration).boxShadow!.last.color,
        AppColors.focusGlow,
      );
    }
  });

  for (final configuration in [
    (size: const Size(320, 568), scale: 1.3, tv: false),
    (size: const Size(390, 844), scale: 1.5, tv: false),
    (size: const Size(1280, 720), scale: 1.4, tv: true),
  ]) {
    testWidgets(
      'library fits ${configuration.size.width.toInt()}px with enlarged text and a long category',
      (tester) async {
        final longCategory = List.filled(8, 'Favorites ').join().trim();
        await _pump(
          tester,
          size: configuration.size,
          scale: configuration.scale,
          television: configuration.tv,
          entries: [
            _entry(
              'alpha',
              title:
                  'A long manga title that must remain readable without displacing the chapter actions',
              category: longCategory,
              updates: 27,
            ),
          ],
          store: _HistoryStore()..rows = [_progress('alpha')],
        );
        expect(tester.takeException(), isNull);
        await _choose(tester, 'Category', longCategory);
        expect(tester.takeException(), isNull);
        await _openOptions(tester, 'alpha');
        final chapters = find.text('Chapters');
        expect(
          tester.getRect(chapters).overlaps(Offset.zero & configuration.size),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'phone search uses the device keyboard and filters case-insensitively',
    (tester) async {
      await _pump(tester, size: const Size(390, 844), television: false);
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(field, '  bETA  ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_row('beta'), findsOneWidget);
      expect(_row('alpha'), findsNothing);
      expect(_row('gamma'), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'category and status selections combine without changing source entries',
    (tester) async {
      await _pump(tester);
      await _choose(tester, 'Category', 'Favorites');
      await _choose(tester, 'Status', 'Completed');
      expect(_row('beta'), findsOneWidget);
      expect(_row('alpha'), findsNothing);
      expect(_row('gamma'), findsNothing);
      await _choose(tester, 'Status', 'All statuses');
      expect(_row('alpha'), findsOneWidget);
      expect(_entries.map((entry) => entry.entryId), [
        'alpha',
        'beta',
        'gamma',
      ]);
    },
  );

  testWidgets(
    'download and update filters combine and only completed downloads qualify',
    (tester) async {
      await _pump(
        tester,
        downloads: [
          _download('alpha', MangaDownloadJobStatus.completed),
          _download('beta', MangaDownloadJobStatus.completed),
          _download('gamma', MangaDownloadJobStatus.downloading),
        ],
      );
      await _toggleFilter(tester, 'Downloaded');
      expect(_row('alpha'), findsOneWidget);
      expect(_row('beta'), findsOneWidget);
      expect(_row('gamma'), findsNothing);
      await _toggleFilter(tester, 'New chapters');
      expect(_row('alpha'), findsOneWidget);
      expect(_row('beta'), findsNothing);
      await _toggleFilter(tester, 'Downloaded');
      expect(_row('gamma'), findsOneWidget);
    },
  );

  testWidgets(
    'library sort menu uses title, profile history, added date, and update count',
    (tester) async {
      final store = _HistoryStore()
        ..rows = [
          _progress('gamma', minute: 10),
          _progress('alpha', minute: 5),
        ];
      await _pump(tester, store: store);
      expect(_visibleRowIds(tester).first, 'alpha');
      await _choose(tester, 'Sort', 'Recently read');
      expect(_visibleRowIds(tester).first, 'gamma');
      await _choose(tester, 'Sort', 'Recently added');
      expect(_visibleRowIds(tester).first, 'beta');
      await _choose(tester, 'Sort', 'New chapters');
      expect(_visibleRowIds(tester).first, 'gamma');
      await _choose(tester, 'Sort', 'Title');
      expect(_visibleRowIds(tester).first, 'alpha');
      expect(store.requestedOwners, everyElement(_owner));
    },
  );

  testWidgets(
    'history loading and errors never offer an active Start reading fallback',
    (tester) async {
      final pending = Completer<List<MangaReadingProgress>>();
      final store = _HistoryStore()..next = () => pending.future;
      await _pump(tester, store: store, settle: false);
      await tester.pump();
      await tester.pump();
      expect(_shelf('continue'), findsNothing);
      await _openOptions(tester, 'alpha');
      expect(find.text('Continue reading'), findsNothing);
      await _press(tester, LogicalKeyboardKey.escape);
      pending.completeError(StateError('private-account-id'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Reading history could not be loaded. Retry before continuing.',
        ),
        findsOneWidget,
      );
      expect(_shelf('continue'), findsNothing);
      await _openOptions(tester, 'alpha');
      expect(find.text('Continue reading'), findsNothing);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.textContaining('private-account-id'), findsNothing);
      store.next = null;
      store.rows = [_progress('alpha')];
      await _tap(tester, _action('Retry history'));
      expect(_shelf('continue'), findsOneWidget);
      expect(find.text('Ch. 5 · p. 7'), findsOneWidget);
    },
  );

  testWidgets(
    'chapter-update check is single-flight and retryable after a safe failure',
    (tester) async {
      var checks = 0;
      final pending = Completer<String>();
      await _pump(
        tester,
        onCheck: () =>
            ++checks == 1 ? pending.future : Future.value('Checked 3 titles'),
      );
      await _tool(tester, 'Check chapter updates', settle: false);
      await _tap(tester, _action('Manga settings'));
      expect(find.text('Check chapter updates'), findsNothing);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(checks, 1);
      pending.completeError(StateError('https://private.invalid/access-token'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chapter updates could not be checked. Try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('private.invalid'), findsNothing);
      await _tool(tester, 'Check chapter updates');
      expect(checks, 2);
      expect(find.text('Checked 3 titles'), findsOneWidget);
    },
  );

  testWidgets(
    'backup is single-flight, catches safe errors, and refreshes history after retry',
    (tester) async {
      var backups = 0;
      final pending = Completer<void>();
      final store = _HistoryStore();
      await _pump(
        tester,
        store: store,
        onBackup: () async {
          if (++backups == 1) return pending.future;
          store.rows = [_progress('alpha')];
        },
      );
      await _tool(tester, 'Backup & restore', settle: false);
      await _tap(tester, _action('Manga settings'));
      expect(find.text('Backup & restore'), findsNothing);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(backups, 1);
      pending.completeError(StateError('private-backup-password'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('private-backup-password'), findsNothing);
      expect(find.textContaining('Try again.'), findsOneWidget);
      await _tool(tester, 'Backup & restore');
      expect(backups, 2);
      expect(_shelf('continue'), findsOneWidget);
      expect(store.requestedOwners.length, greaterThanOrEqualTo(2));
    },
  );

  testWidgets(
    'pending check or backup completion after disposal causes no late UI work',
    (tester) async {
      final check = Completer<String>();
      final backup = Completer<void>();
      await _pump(
        tester,
        onCheck: () => check.future,
        onBackup: () => backup.future,
      );
      await _tool(tester, 'Check chapter updates', settle: false);
      await _tool(tester, 'Backup & restore', settle: false);
      await tester.pumpWidget(const SizedBox.shrink());
      check.complete('Late result');
      backup.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('library row callbacks retain the selected entry identity', (
    tester,
  ) async {
    final events = <String>[];
    await _pump(
      tester,
      entries: [_entries.first],
      store: _HistoryStore()..rows = [_progress('alpha')],
      onContinue: (entry) => events.add('continue:${entry.entryId}'),
      onOpen: (entry) => events.add('chapters:${entry.entryId}'),
      onRemove: (entry) => events.add('remove:${entry.entryId}'),
      onMigrate: (entry) => events.add('migrate:${entry.entryId}'),
    );
    for (final label in [
      'Continue reading',
      'Chapters',
      'Change source',
      'Remove',
    ]) {
      await _openOptions(tester, 'alpha');
      final dialog = find.byKey(const ValueKey('manga-library-choice-dialog'));
      final option = find.descendant(of: dialog, matching: find.text(label));
      await tester.scrollUntilVisible(
        option,
        150,
        scrollable: find.descendant(
          of: dialog,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(option);
      await tester.pumpAndSettle();
    }
    expect(events, [
      'continue:alpha',
      'chapters:alpha',
      'migrate:alpha',
      'remove:alpha',
    ]);
  });

  testWidgets(
    'TV remote reaches library actions and keeps focus visible while scrolling',
    (tester) async {
      var opened = false;
      final searchFocus = FocusNode(debugLabel: 'library test search');
      await _pump(
        tester,
        television: true,
        size: const Size(1280, 720),
        scale: 1.3,
        firstFocus: searchFocus,
        entries: List.generate(
          12,
          (i) => _entry('entry${i.toString().padLeft(2, '0')}'),
        ),
        onOpen: (_) => opened = true,
      );
      searchFocus.requestFocus();
      await tester.pumpAndSettle();
      var reachedRow = false;
      final traversal = <String>[];
      for (var i = 0; i < 25; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        final primary = FocusManager.instance.primaryFocus;
        final action = primary?.context
            ?.findAncestorWidgetOfExactType<MangaLibraryAction>();
        traversal.add('${primary?.debugLabel}: ${action?.label}');
        if (primary?.debugLabel?.startsWith('manga.library.shelf.') == true) {
          reachedRow = true;
          break;
        }
      }
      expect(
        reachedRow,
        isTrue,
        reason:
            'D-pad Down must leave Search and reach the library rows. $traversal',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(opened, isTrue);
      final positionBefore = tester
          .state<ScrollableState>(
            find.descendant(
              of: _shelf('library'),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
      }
      final primaryContext = FocusManager.instance.primaryFocus!.context!;
      final rect = tester.getRect(find.byWidget(primaryContext.widget));
      expect(rect.overlaps(const Rect.fromLTWH(0, 0, 1280, 720)), isTrue);
      expect(
        tester
            .state<ScrollableState>(
              find.descendant(
                of: _shelf('library'),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .pixels,
        greaterThan(positionBefore),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'remote compact toolbar opens filters and returns to the shelves',
    (tester) async {
      final focus = FocusNode(debugLabel: 'filter test search');
      var exited = false;
      await _pump(tester, firstFocus: focus, onExitUp: () => exited = true);
      focus.requestFocus();
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.filters',
      );
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.tools',
      );
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      await _press(tester, LogicalKeyboardKey.select);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.sort',
      );
      await _press(tester, LogicalKeyboardKey.select);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(
        find.descendant(
          of: _choice('Sort'),
          matching: find.text('Recently read'),
        ),
        findsOneWidget,
      );
      await _press(tester, LogicalKeyboardKey.escape);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.filters',
      );
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.shelf.library.item.0',
      );
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.filters',
      );
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(focus.hasFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(exited, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('remote can reach history Retry and filtered-empty Browse', (
    tester,
  ) async {
    final store = _HistoryStore()
      ..next = () async => throw StateError('private');
    final focus = FocusNode(debugLabel: 'retry test search');
    await _pump(tester, firstFocus: focus, store: store, entries: []);
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.library.retry',
    );
    store.next = null;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Retry history'), findsNothing);
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.library.browse',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.library.filters',
    );
  });

  testWidgets(
    'TV search opens the visible remote keyboard and Back returns to the library',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'input_use_built_in_keyboard': 'true',
      });
      final focus = FocusNode(debugLabel: 'library keyboard search');
      await _pump(
        tester,
        firstFocus: focus,
        television: true,
        size: const Size(1280, 720),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.byType(TvKeyboardDialog), findsOneWidget);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('tv-keyboard-panel')))
            .overlaps(const Rect.fromLTWH(0, 0, 1280, 720)),
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TvKeyboardDialog), findsNothing);
      expect(find.byType(MangaLibraryView), findsOneWidget);
      expect(focus.hasFocus, isTrue);
    },
  );

  testWidgets(
    'empty and filtered-empty libraries retain a working Browse action',
    (tester) async {
      var browsed = 0;
      await _pump(tester, entries: [], onBrowse: () => browsed++);
      expect(find.text('Your manga library is empty'), findsOneWidget);
      await _tap(tester, _action('Browse manga'));
      expect(browsed, 1);
    },
  );

  testWidgets('enabled filters stay distinct from the current remote focus', (
    tester,
  ) async {
    await _pump(tester, entries: []);
    await _openFilters(tester);
    await _tap(tester, _action('New chapters'));
    expect(_actionWidget(tester, 'New chapters').selected, isTrue);
    final updates = tester.widget<TvFocusable>(
      find.descendant(
        of: _action('New chapters'),
        matching: find.byType(TvFocusable),
      ),
    );
    updates.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.library.downloaded',
    );
    final animated = tester.widget<AnimatedContainer>(
      find.descendant(
        of: _action('New chapters'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(
      (animated.foregroundDecoration! as BoxDecoration).border!.top.color,
      Colors.transparent,
    );
    expect((animated.decoration! as BoxDecoration).boxShadow, isEmpty);
    expect(_actionWidget(tester, 'New chapters').selected, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(_actionWidget(tester, 'Downloaded').selected, isTrue);
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-library-capture')),
      'manga-library-active-filter-focus',
    );
  });

  testWidgets(
    'category menu restores an offscreen selection and Back keeps it',
    (tester) async {
      await _pump(
        tester,
        entries: [
          for (var i = 0; i < 45; i++)
            _entry(
              'entry$i',
              category: 'Category ${i.toString().padLeft(2, '0')}',
            ),
        ],
      );
      await _choose(tester, 'Category', 'Category 44');
      await _openFilters(tester);
      await _tap(tester, _choice('Category'));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.45',
      );
      expect(find.text('Category 44').hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.45',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.44',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('manga-library-choice-dialog')),
        findsNothing,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.category',
      );
      expect(
        find.descendant(
          of: _choice('Category'),
          matching: find.text('Category 44'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final label in ['Sort', 'Category', 'Status']) {
    testWidgets('$label menu uses visible TV focus and restores its trigger', (
      tester,
    ) async {
      await _pump(tester, size: const Size(960, 540));
      await _openFilters(tester);
      await _tap(tester, _choice(label));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.0',
      );
      final control = FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<TvFocusable>()!;
      final animated = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byWidget(control),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(
        (animated.foregroundDecoration! as BoxDecoration).border!.top.color,
        AppColors.focusRing,
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-library-capture')),
        'manga-library-${label.toLowerCase()}-menu',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.choice.close',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.library.${label.toLowerCase()}',
      );
      expect(tester.takeException(), isNull);
    });
  }
}

Finder _shelf(String id) => find.byWidgetPredicate(
  (widget) => widget is MangaLibraryShelf && widget.id == id,
);
Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(ValueKey('manga-library-source.test-$id'));
Future<void> _openOptions(WidgetTester tester, String id) async {
  await _reveal(tester, _row(id));
  await tester.longPress(_row(id));
  await tester.pumpAndSettle();
}

Finder _action(String label) => find.byWidgetPredicate(
  (widget) => widget is MangaLibraryAction && widget.label == label,
);
MangaLibraryAction _actionWidget(WidgetTester tester, String label) =>
    tester.widget<MangaLibraryAction>(_action(label).first);

List<String> _visibleRowIds(WidgetTester tester) => tester
    .widget<MangaLibraryShelf>(_shelf('library'))
    .entries
    .map((entry) => entry.entryId)
    .toList();

Finder _choice(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == label,
  ),
  matching: find.byType(TvFocusable),
);

Future<void> _choose(WidgetTester tester, String label, String value) async {
  await _openFilters(tester);
  final dropdown = _choice(label);
  await _tap(tester, dropdown);
  final dialog = find.byKey(const ValueKey('manga-library-choice-dialog'));
  final option = find.descendant(of: dialog, matching: find.text(value));
  await tester.scrollUntilVisible(
    option,
    180,
    scrollable: find.descendant(of: dialog, matching: find.byType(Scrollable)),
  );
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pumpAndSettle();
  await _tap(tester, _action('Done'));
}

Future<void> _openFilters(WidgetTester tester) async {
  if (find
      .byKey(const ValueKey('manga-library-filters-dialog'))
      .evaluate()
      .isEmpty) {
    await _tap(tester, _action('Filter & sort'));
  }
}

Future<void> _toggleFilter(WidgetTester tester, String label) async {
  await _openFilters(tester);
  await _tap(tester, _action(label));
  await _tap(tester, _action('Done'));
}

Future<void> _tool(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  await _tap(tester, _action('Manga settings'));
  await _tap(
    tester,
    find.descendant(
      of: find.byKey(const ValueKey('manga-library-choice-dialog')),
      matching: find.text(label),
    ),
    settle: settle,
  );
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('manga-library-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('manga-library-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  await _reveal(tester, target);
  await tester.tap(target);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  double scale = 1,
  bool television = true,
  List<MangaLibraryEntry>? entries,
  List<MangaDownloadJob> downloads = const [],
  _HistoryStore? store,
  FocusNode? firstFocus,
  bool settle = true,
  VoidCallback? onBrowse,
  VoidCallback? onExitUp,
  ValueChanged<MangaLibraryEntry>? onOpen,
  ValueChanged<MangaLibraryEntry>? onContinue,
  ValueChanged<MangaLibraryEntry>? onRemove,
  ValueChanged<MangaLibraryEntry>? onMigrate,
  ValueChanged<MangaDownloadJob>? onOpenDownload,
  Future<String> Function()? onCheck,
  Future<void> Function()? onBackup,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final focus = firstFocus ?? FocusNode(debugLabel: 'library first');
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mangaOwnerKeyProvider.overrideWith((_) async => _owner),
        mangaStoreProvider.overrideWithValue(store ?? _HistoryStore()),
        isTelevisionProvider.overrideWithValue(television),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => RepaintBoundary(
          key: const ValueKey('manga-library-capture'),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: TvShortcuts(child: child!),
          ),
        ),
        home: Scaffold(
          body: MangaLibraryView(
            state: MangaHubState(
              library: entries ?? _entries,
              downloads: downloads,
            ),
            firstFocusNode: focus,
            onBrowse: onBrowse ?? () {},
            onExitUp: onExitUp,
            onOpen: onOpen ?? (_) {},
            onContinue: onContinue ?? (_) {},
            onRemove: onRemove ?? (_) {},
            onMigrate: onMigrate,
            onOpenDownload: onOpenDownload,
            onBackup: onBackup ?? () async {},
            onCheckUpdates: onCheck ?? () async => 'Checked',
          ),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

class _HistoryStore extends MangaStore {
  _HistoryStore()
    : super(
        databaseProvider: () async =>
            throw StateError('Widget tests must not use the real database.'),
      );
  List<MangaReadingProgress> rows = [];
  Future<List<MangaReadingProgress>> Function()? next;
  final requestedOwners = <String>[];

  @override
  Future<List<MangaReadingProgress>> latestProgressForOwner(
    String ownerKey,
  ) async {
    requestedOwners.add(ownerKey);
    return next == null ? rows : next!();
  }
}
