import 'package:anime_tv/features/manga/domain/manga_page_bookmark.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/manga/application/manga_discord_presence.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_preferences_controller.dart';
import 'package:anime_tv/features/manga/data/manga_catalog_client.dart';
import 'package:anime_tv/features/manga/data/manga_local_storage.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_screen.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_page_surface.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_settings_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/setup_sources_capture.dart';

void main() {
  for (final mode in [MangaReadingMode.paged, MangaReadingMode.webtoon]) {
    testWidgets('expired links refresh once and preserve position in $mode', (
      tester,
    ) async {
      final client = _GoneMangaPageFetchClient();
      final hub = _SilentMangaHubController();
      var refreshes = 0;
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(
            8,
            initialPageIndex: 2,
            initialPageOffset: mode == MangaReadingMode.webtoon ? .25 : 0,
            refreshChapter: () async {
              refreshes++;
              client.fail = false;
              return _remoteRequest(8);
            },
          ),
          roots: _temporaryRoots(),
          pageFetchClient: client,
          mangaHubController: hub,
          preferencesController: _FixedMangaPreferencesController(
            MangaReaderPreferences(
              loaded: true,
              mode: mode,
              spreadMode: MangaSpreadMode.single,
              preloadPages: 0,
              keepScreenAwake: false,
              bookAnimationEnabled: false,
            ),
          ),
        ),
      );
      await _pumpReader(tester);
      await _pumpReader(tester);
      expect(refreshes, 1);
      expect(find.text('3 / 8'), findsOneWidget);
      expect(hub.savedPageIndexes.first, 2);
      if (mode == MangaReadingMode.webtoon) {
        expect(hub.savedOffsets.first, closeTo(.25, .001));
      }
      expect(find.byKey(const ValueKey('manga-page-remote-2')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'persistent expired links stop automatic recovery after one attempt',
    (tester) async {
      final client = _GoneMangaPageFetchClient();
      var refreshes = 0;
      late MangaReaderRequest Function() request;
      request = () => _remoteRequest(
        3,
        initialPageIndex: 1,
        refreshChapter: () async {
          refreshes++;
          return request();
        },
      );
      await tester.pumpWidget(
        _readerHarness(
          request: request(),
          roots: _temporaryRoots(),
          pageFetchClient: client,
        ),
      );
      for (var frame = 0; frame < 5; frame++) {
        await _pumpReader(tester);
      }
      expect(refreshes, 1);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(
        find.text(
          'This manga page link has expired or was removed by the source.',
        ),
        findsWidgets,
      );
      expect(
        find.text(
          'Check your connection and retry this page. Your reading position is unchanged.',
        ),
        findsNothing,
      );
      expect(find.text('Refresh source access'), findsWidgets);
      expect(tester.takeException(), isNull);
      // A deliberate retry remains available after automatic recovery stops.
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-reload')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-reload')));
      await _pumpReader(tester);
      await _pumpReader(tester);
      expect(refreshes, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'expired pages without a refresh resolver remain manually retryable',
    (tester) async {
      final client = _GoneMangaPageFetchClient();
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(1),
          roots: _temporaryRoots(),
          pageFetchClient: client,
        ),
      );
      await _pumpReader(tester);
      expect(find.text('Refresh source access'), findsNothing);
      expect(find.text('Retry page'), findsOneWidget);
      client.fail = false;
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-resume')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-resume')));
      await _pumpReader(tester);
      await tester.tap(find.text('Retry page'));
      await _pumpReader(tester);
      expect(find.byKey(const ValueKey('manga-page-remote-0')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('access refusals do not trigger automatic source refresh', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      _readerHarness(
        request: _remoteRequest(
          1,
          refreshChapter: () async {
            refreshes++;
            return _remoteRequest(1);
          },
        ),
        roots: _temporaryRoots(),
        pageFetchClient: _FailingMangaPageFetchClient(),
      ),
    );
    await _pumpReader(tester);
    expect(refreshes, 0);
    expect(
      find.text('The manga source refused this page request.'),
      findsOneWidget,
    );
    expect(find.text('Refresh source access'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [
    const Size(960, 540),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    testWidgets('expired page recovery controls fit $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      MangaReaderRequest request() =>
          _remoteRequest(1, refreshChapter: () async => request());
      await tester.pumpWidget(
        _readerHarness(
          request: request(),
          roots: _temporaryRoots(),
          pageFetchClient: _GoneMangaPageFetchClient(),
          isTelevision: size.width == 960,
          textScale: 1.3,
        ),
      );
      await _pumpReader(tester);
      await _pumpReader(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Retry page'), findsOneWidget);
      expect(find.text('Refresh source access'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-resume')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-resume')));
      await _pumpReader(tester);
      await tester.ensureVisible(find.text('Retry page'));
      expect(find.text('Retry page').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'source refresh preserves page and Webtoon fraction and is single flight',
    (tester) async {
      final hub = _SilentMangaHubController();
      final refreshed = Completer<MangaReaderRequest>();
      var calls = 0;
      final preferences = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          mode: MangaReadingMode.webtoon,
          preloadPages: 0,
          bookAnimationEnabled: false,
          keepScreenAwake: false,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(
            8,
            initialPageIndex: 2,
            initialPageOffset: .25,
            refreshChapter: () {
              calls++;
              return refreshed.future;
            },
          ),
          roots: _temporaryRoots(),
          preferencesController: preferences,
          mangaHubController: hub,
        ),
      );
      await _pumpReader(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-reload')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-reload')));
      await tester.pump();
      expect(calls, 1);
      refreshed.complete(_remoteRequest(8));
      await _pumpReader(tester);
      expect(find.text('3 / 8'), findsOneWidget);
      expect(hub.savedPageIndexes.first, 2);
      expect(hub.savedOffsets.first, closeTo(.25, .001));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(hub.savedPageIndexes.last, 2);
      expect(hub.savedOffsets.last, closeTo(.25, .001));
    },
  );

  for (final tv in [true, false]) {
    testWidgets('saved page returns directly to reader on tv=$tv', (
      tester,
    ) async {
      final hub = _SilentMangaHubController();
      final store = _ReaderBookmarkStore()
        ..marks = [
          MangaPageBookmark(
            chapterId: 'chapter-1',
            chapterTitle: 'Chapter 1',
            pageIndex: 4,
            pageCount: 6,
            pageOffset: .35,
          ),
        ];
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(6),
          roots: _temporaryRoots(),
          isTelevision: tv,
          bookmarkStore: store,
          mangaHubController: hub,
        ),
      );
      await _pumpReader(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-library')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-library')));
      await _pumpReader(tester);
      await tester.tap(find.text('Page bookmarks'));
      await _pumpReader(tester);
      await tester.tap(find.text('Page 5 of 6'));
      await _pumpReader(tester);
      expect(find.text('5 / 6'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(hub.savedPageIndexes.last, 4);
      expect(hub.savedOffsets.last, closeTo(.35, .001));
    });
  }

  testWidgets('failed source refresh keeps the chapter and page intact', (
    tester,
  ) async {
    await tester.pumpWidget(
      _readerHarness(
        request: _remoteRequest(
          5,
          initialPageIndex: 2,
          refreshChapter: () async => _remoteRequest(1),
        ),
        roots: _temporaryRoots(),
      ),
    );
    await _pumpReader(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('manga-reader-reload')),
    );
    await tester.tap(find.byKey(const ValueKey('manga-reader-reload')));
    await _pumpReader(tester);
    expect(find.text('3 / 5'), findsOneWidget);
    expect(
      find.text(
        'This chapter could not be opened. Your current page is unchanged. Check the source and try again.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'reader chapter picker and exact-page bookmark work without leaving reader',
    (tester) async {
      final store = _ReaderBookmarkStore();
      final selected = <String>[];
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(
            6,
            initialPageIndex: 2,
            chapters: [
              MangaReaderChapter(id: 'chapter-1', title: 'Chapter 1'),
              MangaReaderChapter(id: 'chapter-2', title: 'Chapter 2'),
            ],
            resolveChapter: (id) async {
              selected.add(id);
              return _remoteRequest(4, chapterId: id);
            },
          ),
          roots: _temporaryRoots(),
          bookmarkStore: store,
        ),
      );
      await _pumpReader(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-library')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-library')));
      await _pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('manga-bookmark-page')));
      await _pumpReader(tester);
      expect(store.marks.single.pageIndex, 2);
      expect(find.text('Remove page bookmark'), findsOneWidget);
      await tester.ensureVisible(find.text('Chapter 2'));
      await tester.tap(find.text('Chapter 2'));
      await _pumpReader(tester);
      expect(selected, ['chapter-2']);
      expect(find.byType(MangaReaderScreen), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadSetupCaptureFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final tv in [true, false]) {
    testWidgets('page thumbnails jump only on selection; television=$tv', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(
        tv ? const Size(1280, 720) : const Size(360, 740),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(30),
          roots: _temporaryRoots(),
          isTelevision: tv,
        ),
      );
      await _pumpReader(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('manga-reader-pages')),
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-pages')));
      await _pumpReader(tester);
      expect(
        find.byKey(const ValueKey('manga-page-thumbnail-strip')),
        findsOneWidget,
      );
      final target = tv ? 10 : 1;
      for (var index = 0; index < target; index++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await _pumpReader(tester);
      }
      expect(find.text('1 / 30'), findsOneWidget);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-page-picker-preview')),
        tv ? 'manga-page-thumbnails-tv' : 'manga-page-thumbnails-phone',
      );
      await tester.tap(find.byKey(ValueKey('manga-page-thumbnail-$target')));
      await _pumpReader(tester);
      expect(
        find.byKey(const ValueKey('manga-page-thumbnail-strip')),
        findsNothing,
      );
      expect(find.text('${target + 1} / 30'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('reader download-ahead requires a deliberate count selection', (
    tester,
  ) async {
    final counts = <int>[];
    await tester.pumpWidget(
      _readerHarness(
        request: _remoteRequest(
          3,
          downloadNextChapters: (count) async => counts.add(count),
        ),
        roots: _temporaryRoots(),
      ),
    );
    await _pumpReader(tester);
    expect(counts, isEmpty);
    await tester.ensureVisible(
      find.byKey(const ValueKey('manga-reader-download-ahead')),
    );
    await tester.tap(find.byKey(const ValueKey('manga-reader-download-ahead')));
    await _pumpReader(tester);
    expect(counts, isEmpty);
    await tester.tap(find.text('Next 2 unread chapters'));
    await _pumpReader(tester);
    expect(counts, [2]);
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(320, 568), Size(844, 390)]) {
    testWidgets('phone reader remains usable at $size with large text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(3),
          roots: _temporaryRoots(),
          isTelevision: false,
          textScale: 1.8,
        ),
      );
      await _pumpReader(tester);
      expect(
        find.byKey(const ValueKey('manga-reader-settings')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-reader-capture')),
        'manga-reader-phone-${size.width.toInt()}-large-text',
      );
    });
  }
  for (final hasNext in [false, true]) {
    testWidgets(
      'last page waits for deliberate forward action; next=$hasNext',
      (tester) async {
        var nextCalls = 0;
        await tester.pumpWidget(
          _readerHarness(
            request: _remoteRequest(
              2,
              resolveNextChapter: hasNext
                  ? () async {
                      nextCalls++;
                      return _remoteRequest(3);
                    }
                  : null,
            ),
            roots: _temporaryRoots(),
          ),
        );
        await _pumpReader(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await _pumpReader(tester);
        expect(
          find.byKey(const ValueKey('manga-chapter-end-dialog')),
          findsNothing,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await _pumpReader(tester);
        expect(
          find.byKey(const ValueKey('manga-chapter-end-dialog')),
          findsOneWidget,
        );
        expect(nextCalls, 0);
        if (hasNext) {
          await tester.tap(find.byKey(const ValueKey('manga-end-next')));
          await _pumpReader(tester);
          expect(nextCalls, 1);
          expect(
            find.byKey(const ValueKey('manga-chapter-end-dialog')),
            findsNothing,
          );
        } else {
          expect(find.byKey(const ValueKey('manga-end-next')), findsNothing);
          await tester.tap(find.byKey(const ValueKey('manga-end-keepReading')));
          await _pumpReader(tester);
          expect(
            FocusManager.instance.primaryFocus?.debugLabel,
            'manga.reader',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in const [Size(960, 540), Size(390, 844)]) {
    testWidgets('reader panels fit $size with a long series title', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _readerHarness(
          request: MangaReaderRequest(
            sourceId: 'remote-source',
            publicationId: 'polish-test',
            chapterId: 'chapter-1',
            seriesTitle: 'A manga with a long series title for the living room',
            chapterTitle: 'Chapter 1: The beginning of a new adventure',
            resolvePreviousChapter: () async => _remoteRequest(3),
            resolveNextChapter: () async => _remoteRequest(3),
            pages: _remoteRequest(3).pages,
          ),
          roots: _temporaryRoots(),
          isTelevision: size.width >= 720,
        ),
      );
      await _pumpReader(tester);
      for (final key in const [
        'manga-reader-previous-chapter',
        'manga-reader-next-chapter',
        'manga-reader-zoom',
        'manga-reader-reload',
        'manga-reader-settings',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        final bounds = Offset.zero & size;
        expect(bounds.contains(rect.topLeft), isTrue);
        expect(bounds.contains(rect.bottomRight), isTrue);
      }
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('manga-reader-capture')),
        'manga-reader-${size.width.toInt()}',
      );
    });
  }

  testWidgets('TV action strip stays reachable with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _readerHarness(
        request: MangaReaderRequest(
          sourceId: 'remote-source',
          publicationId: 'scaled-controls',
          chapterId: 'chapter-1',
          seriesTitle: 'Large-text living room reader',
          chapterTitle: 'Chapter 1',
          resolvePreviousChapter: () async => _remoteRequest(3),
          resolveNextChapter: () async => _remoteRequest(3),
          pages: _remoteRequest(3).pages,
        ),
        roots: _temporaryRoots(),
        textScale: 1.8,
      ),
    );
    await _pumpReader(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.settings',
    );
    final rect = tester.getRect(
      find.byKey(const ValueKey('manga-reader-settings')),
    );
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(960));
    expect(tester.takeException(), isNull);
    await captureSetupSourcesWidget(
      tester,
      find.byKey(const ValueKey('manga-reader-capture')),
      'manga-reader-large-text-tv',
    );
  });

  testWidgets(
    'remote zoom pans without page turns and Back resets before leaving',
    (tester) async {
      await tester.pumpWidget(
        _readerHarness(request: _remoteRequest(3), roots: _temporaryRoots()),
      );
      await _pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('manga-reader-zoom')));
      await tester.pump();
      final surface = find.byKey(
        const ValueKey('manga-surface-chapter-1-spread-0'),
      );
      expect(_readerSurfaceScale(tester, surface), 2);
      Matrix4 transform() => tester
          .widget<Transform>(
            find
                .descendant(of: surface, matching: find.byType(Transform))
                .first,
          )
          .transform;
      final x = transform().entry(0, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(transform().entry(0, 3), lessThan(x));
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
            .value,
        0,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(MangaReaderScreen), findsOneWidget);
      expect(_readerSurfaceScale(tester, surface), 1);
      expect(find.text('Exit zoom'), findsNothing);
    },
  );

  testWidgets('remote reload retries a failed page without changing position', (
    tester,
  ) async {
    final client = _RecoverableMangaPageFetchClient();
    await tester.pumpWidget(
      _readerHarness(
        request: _remoteRequest(2),
        roots: _temporaryRoots(),
        pageFetchClient: client,
      ),
    );
    await _pumpReader(tester);
    expect(find.byKey(const ValueKey('manga-page-retry')), findsOneWidget);
    client.fail = false;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.reload',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await _pumpReader(tester);
    expect(find.byKey(const ValueKey('manga-page-retry')), findsNothing);
    expect(find.byKey(const ValueKey('manga-page-remote-0')), findsOneWidget);
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
          .value,
      0,
    );
    expect(client.fetchCount, greaterThanOrEqualTo(2));
  });

  testWidgets(
    'chapter transition saves old chapter before restoring the next',
    (tester) async {
      final hub = _SilentMangaHubController();
      var called = false;
      final request = _remoteRequest(
        2,
        resolveNextChapter: () async {
          expect(hub.savedChapterIds.last, 'chapter-1');
          called = true;
          return _remoteRequest(3, chapterId: 'chapter-2', initialPageIndex: 1);
        },
      );
      await tester.pumpWidget(
        _readerHarness(
          request: request,
          roots: _temporaryRoots(),
          mangaHubController: hub,
        ),
      );
      await _pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('manga-reader-next-chapter')));
      await _pumpReader(tester);
      expect(called, true);
      expect(find.text('chapter-2'), findsOneWidget);
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
            .value,
        1,
      );
    },
  );

  testWidgets(
    'chapter error is safe and retry keeps the old page until success',
    (tester) async {
      var attempts = 0;
      final request = _remoteRequest(
        2,
        initialPageIndex: 1,
        resolveNextChapter: () async {
          if (++attempts == 1) {
            throw StateError('PRIVATE_TOKEN https://secret.example');
          }
          return _remoteRequest(2, chapterId: 'chapter-2');
        },
      );
      await tester.pumpWidget(
        _readerHarness(request: request, roots: _temporaryRoots()),
      );
      await _pumpReader(tester);
      expect(
        find.byKey(const ValueKey('manga-reader-end-next')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('manga-reader-next-chapter')));
      await _pumpReader(tester);
      expect(find.textContaining('PRIVATE_TOKEN'), findsNothing);
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
            .value,
        1,
      );
      await tester.tap(find.widgetWithText(SnackBarAction, 'Retry'));
      await _pumpReader(tester);
      expect(find.text('chapter-2'), findsOneWidget);
      expect(attempts, 2);
    },
  );

  testWidgets(
    'Back cancels a pending chapter transition and ignores its late result',
    (tester) async {
      final pending = Completer<MangaReaderRequest?>();
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(2, resolveNextChapter: () => pending.future),
          roots: _temporaryRoots(),
        ),
      );
      await _pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('manga-reader-next-chapter')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      pending.complete(_remoteRequest(2, chapterId: 'chapter-2'));
      await _pumpReader(tester);
      expect(find.text('chapter-2'), findsNothing);
      expect(find.byType(MangaReaderScreen), findsOneWidget);
    },
  );

  for (final nextOwner in <String?>['owner.other', null]) {
    testWidgets(
      'chapter transition refuses changed or missing owner $nextOwner',
      (tester) async {
        await tester.pumpWidget(
          _readerHarness(
            request: _remoteRequest(
              2,
              ownerKey: 'owner.original',
              resolveNextChapter: () async => _remoteRequest(
                2,
                chapterId: 'chapter-2',
                ownerKey: nextOwner,
              ),
            ),
            roots: _temporaryRoots(),
          ),
        );
        await _pumpReader(tester);
        await tester.tap(
          find.byKey(const ValueKey('manga-reader-next-chapter')),
        );
        await _pumpReader(tester);
        expect(find.text('chapter-2'), findsNothing);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.byType(MangaReaderScreen), findsOneWidget);
      },
    );
  }

  testWidgets(
    'core chapter transition refuses escalation into experimental Aniyomi',
    (tester) async {
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(
            2,
            resolveNextChapter: () async => _remoteRequest(
              2,
              sourceId: 'aniyomi.extension.fixture',
              chapterId: 'chapter-2',
            ),
          ),
          roots: _temporaryRoots(),
        ),
      );
      await _pumpReader(tester);
      await tester.tap(find.byKey(const ValueKey('manga-reader-next-chapter')));
      await _pumpReader(tester);

      expect(find.text('chapter-2'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(MangaReaderScreen), findsOneWidget);
    },
  );

  testWidgets('Webtoon restores and saves a fraction inside a tall page', (
    tester,
  ) async {
    final hub = _SilentMangaHubController();
    final prefs = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        mode: MangaReadingMode.webtoon,
        sidePadding: 0,
        webtoonGap: 0,
        preloadPages: 0,
        keepScreenAwake: false,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );
    await tester.pumpWidget(
      _readerHarness(
        request: _sizedRemoteRequest(
          [4000, 4000],
          initialPageIndex: 1,
          initialPageOffset: .25,
        ),
        roots: _temporaryRoots(),
        preferencesController: prefs,
        mangaHubController: hub,
        pageFetchClient: _PendingMangaPageFetchClient(),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(_webtoonView(tester).controller!.offset, closeTo(5006, .1));
    _webtoonView(tester).controller!.jumpTo(6006);
    await tester.pump(const Duration(milliseconds: 600));
    expect(hub.savedPageIndexes.last, 1);
    expect(hub.savedOffsets.last, closeTo(.5, .001));
    expect(hub.savedCompletion.last, false);
  });

  testWidgets('renders a remote page with its ephemeral request headers', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    final pageClient = _MemoryMangaPageFetchClient();
    final request = MangaReaderRequest(
      sourceId: 'remote-source',
      publicationId: 'remote-publication',
      chapterId: 'chapter-1',
      seriesTitle: 'Remote series',
      chapterTitle: 'Chapter 1',
      pages: [
        MangaReaderPage(
          id: 'remote-0',
          index: 0,
          resource: MangaRemotePageResource(
            uri: Uri.parse('https://reader.example.test/page-1.png'),
            headers: const {'Authorization': 'Bearer runtime-only'},
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      _readerHarness(
        request: request,
        roots: roots,
        pageFetchClient: pageClient,
      ),
    );
    await tester.pump();
    await tester.pump();
    await _allowImageWorkers(tester);

    expect(pageClient.lastResource, same(request.pages.single.resource));
    expect(
      pageClient.lastResource?.headers,
      containsPair('Authorization', 'Bearer runtime-only'),
    );
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('manga-page-remote-0')),
    );
    final provider = image.image as ResizeImage;
    expect(provider.imageProvider, isA<MemoryImage>());
    expect(provider.width, inInclusiveRange(1, 4096));
  });

  testWidgets('shows the safe manga page failure reason', (tester) async {
    final roots = _temporaryRoots();
    final request = MangaReaderRequest(
      sourceId: 'remote-source',
      publicationId: 'remote-publication',
      chapterId: 'chapter-1',
      seriesTitle: 'Remote series',
      chapterTitle: 'Chapter 1',
      pages: [
        MangaReaderPage(
          id: 'remote-0',
          index: 0,
          resource: MangaRemotePageResource(
            uri: Uri.parse('https://reader.example.test/page-1.png'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      _readerHarness(
        request: request,
        roots: roots,
        pageFetchClient: _FailingMangaPageFetchClient(),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.text('The manga source refused this page request.'),
      findsOneWidget,
    );
    expect(find.text('This page could not be loaded securely.'), findsNothing);
  });

  testWidgets('resolves a trusted local page through app-owned roots', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    final pageFile = File(
      '${roots.downloadedPages.path}${Platform.pathSeparator}chapter-1'
      '${Platform.pathSeparator}page-1.png',
    );
    pageFile.parent.createSync(recursive: true);
    pageFile.writeAsBytesSync(_transparentPng);
    final request = _localRequest(
      relativePaths: const ['chapter-1/page-1.png'],
    );

    await tester.pumpWidget(_readerHarness(request: request, roots: roots));
    await tester.pump();
    await _allowImageWorkers(tester);

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('manga-page-local-0')),
    );
    final provider = image.image as ResizeImage;
    final fileProvider = provider.imageProvider as FileImage;
    expect(fileProvider.file.absolute.path, pageFile.absolute.path);
    expect(provider.width, inInclusiveRange(1, 4096));
  });

  testWidgets('D-pad movement follows right-to-left page direction', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 3);
    final request = _localRequest(
      relativePaths: const [
        'chapter-1/page-1.png',
        'chapter-1/page-2.png',
        'chapter-1/page-3.png',
      ],
    );

    await tester.pumpWidget(_readerHarness(request: request, roots: roots));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('tap zones navigate RTL pages and center toggles the HUD', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 3);
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
          ],
        ),
        roots: roots,
      ),
    );
    await tester.pump();
    final size = tester.getSize(find.byType(MangaReaderScreen));

    await tester.tapAt(Offset(size.width * .1, size.height * .5));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tapAt(Offset(size.width * .9, size.height * .5));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tapAt(Offset(size.width * .5, size.height * .5));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('manga-reader-hud-opacity')),
          )
          .opacity,
      0,
    );
  });

  testWidgets('tap zones navigate continuous LTR reading in visual order', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 3);
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        mode: MangaReadingMode.vertical,
        direction: MangaReadingDirection.leftToRight,
        spreadMode: MangaSpreadMode.single,
        preloadPages: 0,
        keepScreenAwake: false,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
          ],
        ),
        roots: roots,
        preferencesController: preferences,
      ),
    );
    await tester.pump();
    final size = tester.getSize(find.byType(MangaReaderScreen));

    await tester.tapAt(Offset(size.width * .9, size.height * .5));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tapAt(Offset(size.width * .1, size.height * .5));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('Back returns to the manga screen instead of leaving the app', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 1);
    final request = _localRequest(
      relativePaths: const ['chapter-1/page-1.png'],
    );
    final router = GoRouter(
      initialLocation: MangaReaderScreen.routePath,
      routes: [
        GoRoute(
          path: '/manga',
          builder: (_, _) => const Scaffold(
            body: SizedBox(key: ValueKey('manga-library-screen')),
          ),
        ),
        GoRoute(
          path: MangaReaderScreen.routePath,
          builder: (_, _) => MangaReaderScreen(request: request),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      _readerScope(
        roots: roots,
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(
      LogicalKeyboardKey.goBack,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.pump();
    await tester.pump();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/manga');
    expect(find.byKey(const ValueKey('manga-library-screen')), findsOneWidget);
  });

  testWidgets('D-pad reaches reader chrome and returns to page navigation', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 2);
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const ['chapter-1/page-1.png', 'chapter-1/page-2.png'],
        ),
        roots: roots,
      ),
    );
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.progress',
    );
    await tester.pump(const Duration(milliseconds: 150));
    final progressRing = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('manga-reader-progress-focus')),
    );
    expect(
      (progressRing.decoration! as BoxDecoration).border!.top.color,
      AppColors.focusRing,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader.zoom');
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      (tester
                  .widget<AnimatedContainer>(
                    find.byKey(const ValueKey('manga-reader-progress-focus')),
                  )
                  .decoration!
              as BoxDecoration)
          .border!
          .top
          .color,
      Colors.transparent,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader.back');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.resume',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
  });

  testWidgets(
    'OK opens controls from a hidden HUD and page seeking steps by one',
    (tester) async {
      await tester.pumpWidget(
        _readerHarness(request: _remoteRequest(100), roots: _temporaryRoots()),
      );
      await _pumpReader(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.reader.progress',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
            .value,
        1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('manga-reader-progress')))
            .value,
        0,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('manga-reader-hud-opacity')),
            )
            .opacity,
        0,
      );
    },
  );

  testWidgets('single-page chapter skips the disabled progress control', (
    tester,
  ) async {
    await tester.pumpWidget(
      _readerHarness(request: _remoteRequest(1), roots: _temporaryRoots()),
    );
    await _pumpReader(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader.zoom');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.reload',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.chapters',
    );
  });

  for (final mode in [MangaReadingMode.vertical, MangaReadingMode.webtoon]) {
    testWidgets('$mode uses Up/Down to read and OK to open the toolbar', (
      tester,
    ) async {
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(6),
          roots: _temporaryRoots(),
          preferencesController: _FixedMangaPreferencesController(
            MangaReaderPreferences(
              loaded: true,
              mode: mode,
              spreadMode: MangaSpreadMode.single,
              keepScreenAwake: false,
              bookAnimationEnabled: false,
              preloadPages: 0,
            ),
          ),
        ),
      );
      await _pumpReader(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _pumpReader(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
      if (mode == MangaReadingMode.webtoon) {
        expect(_webtoonView(tester).controller!.offset, greaterThan(0));
      } else {
        expect(
          tester
              .widget<Slider>(
                find.byKey(const ValueKey('manga-reader-progress')),
              )
              .value,
          1,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await _pumpReader(tester);
      if (mode == MangaReadingMode.webtoon) {
        // Image decoding can re-anchor page 1 after its small top inset.
        expect(_webtoonView(tester).controller!.offset, lessThanOrEqualTo(8));
      } else {
        expect(
          tester
              .widget<Slider>(
                find.byKey(const ValueKey('manga-reader-progress')),
              )
              .value,
          0,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await _pumpReader(tester);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'manga.reader.progress',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pumpReader(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
    });
  }

  testWidgets('preserves the exact page when reading mode changes', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 5);
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        spreadMode: MangaSpreadMode.double,
        coverStartsAlone: false,
        preloadPages: 0,
        keepScreenAwake: false,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
            'chapter-1/page-4.png',
            'chapter-1/page-5.png',
          ],
        ),
        roots: roots,
        preferencesController: preferences,
      ),
    );
    await tester.pump();
    await tester.pump();

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('manga-reader-progress')),
    );
    slider.onChanged!(3);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('4 / 5'), findsOneWidget);

    preferences.replace(
      preferences.state.copyWith(mode: MangaReadingMode.vertical),
    );
    await tester.pump();
    await tester.pump();
    await _allowImageWorkers(tester);
    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('manga-page-local-3')), findsOneWidget);

    preferences.replace(
      preferences.state.copyWith(mode: MangaReadingMode.paged),
    );
    await tester.pump();
    await tester.pump();
    await _allowImageWorkers(tester);
    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('manga-page-local-3')), findsOneWidget);
  });

  for (final direction in MangaReadingDirection.values) {
    testWidgets(
      'final double-page spread saves completion and its exact $direction anchor',
      (tester) async {
        final roots = _temporaryRoots();
        _writeLocalPages(roots, 4);
        final preferences = _FixedMangaPreferencesController(
          MangaReaderPreferences(
            loaded: true,
            direction: direction,
            spreadMode: MangaSpreadMode.double,
            coverStartsAlone: false,
            preloadPages: 0,
            keepScreenAwake: false,
            showDiscordTitle: false,
            bookAnimationEnabled: false,
          ),
        );
        final hub = _SilentMangaHubController();
        await tester.pumpWidget(
          _readerHarness(
            request: _localRequest(
              relativePaths: const [
                'chapter-1/page-1.png',
                'chapter-1/page-2.png',
                'chapter-1/page-3.png',
                'chapter-1/page-4.png',
              ],
            ),
            roots: roots,
            preferencesController: preferences,
            mangaHubController: hub,
          ),
        );
        await tester.pump();
        await tester.pump();
        final slider = tester.widget<Slider>(
          find.byKey(const ValueKey('manga-reader-progress')),
        );
        slider.onChanged!(2);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3 / 4'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 550));

        expect(hub.savedPageIndexes, <int>[2]);
        expect(hub.savedCompletion, <bool>[true]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(hub.savedPageIndexes, <int>[2, 2]);
        expect(hub.savedCompletion, <bool>[true, true]);
      },
    );
  }

  testWidgets('leaving a final spread before debounce still saves completion', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 4);
    final hub = _SilentMangaHubController();
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
            'chapter-1/page-4.png',
          ],
        ),
        roots: roots,
        preferencesController: _FixedMangaPreferencesController(
          const MangaReaderPreferences(
            loaded: true,
            spreadMode: MangaSpreadMode.double,
            coverStartsAlone: false,
            preloadPages: 0,
            keepScreenAwake: false,
            showDiscordTitle: false,
            bookAnimationEnabled: false,
          ),
        ),
        mangaHubController: hub,
      ),
    );
    await tester.pump();
    await tester.pump();
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('manga-reader-progress')),
    );
    slider.onChanged!(2);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3 / 4'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(hub.savedPageIndexes, <int>[2]);
    expect(hub.savedCompletion, <bool>[true]);
  });

  testWidgets('camera cutouts do not disable automatic double-page spreads', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 4);
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        spreadMode: MangaSpreadMode.automatic,
        coverStartsAlone: false,
        preloadPages: 0,
        keepScreenAwake: false,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );
    const displayFeatures = <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(540, 0, 120, 36),
        type: DisplayFeatureType.cutout,
        state: DisplayFeatureState.unknown,
      ),
    ];
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
            'chapter-1/page-4.png',
          ],
        ),
        roots: roots,
        preferencesController: preferences,
        displayFeatures: displayFeatures,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('1 / 4'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('a zero-width fold uses both open foldable panes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(700, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 4);
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        spreadMode: MangaSpreadMode.automatic,
        coverStartsAlone: false,
        preloadPages: 0,
        keepScreenAwake: false,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );
    const displayFeatures = <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(350, 0, 0, 1000),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureFlat,
      ),
    ];
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(
          relativePaths: const [
            'chapter-1/page-1.png',
            'chapter-1/page-2.png',
            'chapter-1/page-3.png',
            'chapter-1/page-4.png',
          ],
        ),
        roots: roots,
        preferencesController: preferences,
        displayFeatures: displayFeatures,
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('page semantics remain while hidden HUD controls are excluded', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 1);
    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(relativePaths: const ['chapter-1/page-1.png']),
        roots: roots,
      ),
    );
    await tester.pump();
    await tester.pump();
    await _allowImageWorkers(tester);
    expect(
      tester
          .widget<Image>(find.byKey(const ValueKey('manga-page-local-0')))
          .semanticLabel,
      'Manga page 1',
    );
    final position = tester.widget<Semantics>(
      find.byKey(const ValueKey('manga-reader-position-semantics')),
    );
    expect(position.properties.label, 'Page 1 of 1');
    expect(position.properties.liveRegion, isTrue);
    expect(
      tester
          .widget<ExcludeSemantics>(
            find.byKey(const ValueKey('manga-reader-chrome-semantics')),
          )
          .excluding,
      isFalse,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester
          .widget<Image>(find.byKey(const ValueKey('manga-page-local-0')))
          .semanticLabel,
      'Manga page 1',
    );
    expect(
      tester
          .widget<ExcludeSemantics>(
            find.byKey(const ValueKey('manga-reader-chrome-semantics')),
          )
          .excluding,
      isTrue,
    );
  });

  testWidgets('reader applies and clears the Android keep-awake flag', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('dev.tetotv/android_tv');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setMangaKeepScreenAwake') calls.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 1);
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        spreadMode: MangaSpreadMode.single,
        preloadPages: 0,
        keepScreenAwake: true,
        showDiscordTitle: false,
        bookAnimationEnabled: false,
      ),
    );

    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(relativePaths: const ['chapter-1/page-1.png']),
        roots: roots,
        preferencesController: preferences,
      ),
    );
    await tester.pump();
    expect((calls.first.arguments as Map<Object?, Object?>)['enabled'], isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect((calls.last.arguments as Map<Object?, Object?>)['enabled'], isFalse);
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'Discord title sharing fails closed while persisted preferences load',
    (tester) async {
      final roots = _temporaryRoots();
      _writeLocalPages(roots, 1);
      final preferences = _DelayedMangaPreferencesController();
      final platform = _RecordingMangaDiscordPresencePlatform();

      await tester.pumpWidget(
        _readerHarness(
          request: _localRequest(relativePaths: const ['chapter-1/page-1.png']),
          roots: roots,
          preferencesController: preferences,
          mangaDiscordPlatform: platform,
          discordController: _ConnectedDiscordPresenceController(),
        ),
      );
      await tester.pump();

      expect(platform.titles, <String>['Reading manga']);
      expect(platform.chapterLabels, <String>['Private chapter']);

      preferences.completePersistedPrivacyLoad();
      await tester.pump();

      expect(platform.titles, <String>['Reading manga']);
      expect(platform.chapterLabels, <String>['Private chapter']);
    },
  );

  testWidgets('Discord title sharing resumes after an allowed setting loads', (
    tester,
  ) async {
    final roots = _temporaryRoots();
    _writeLocalPages(roots, 1);
    final preferences = _DelayedMangaPreferencesController();
    final platform = _RecordingMangaDiscordPresencePlatform();

    await tester.pumpWidget(
      _readerHarness(
        request: _localRequest(relativePaths: const ['chapter-1/page-1.png']),
        roots: roots,
        preferencesController: preferences,
        mangaDiscordPlatform: platform,
        discordController: _ConnectedDiscordPresenceController(),
      ),
    );
    await tester.pump();

    preferences.completePersistedPrivacyLoad(shareTitle: true);
    await tester.pump();

    expect(platform.titles, <String>['Reading manga', 'Local series']);
    expect(platform.chapterLabels, <String>['Private chapter', 'Chapter 1']);
  });

  testWidgets(
    'reader resolves an Aniyomi cover only after title sharing loads',
    (tester) async {
      final preferences = _DelayedMangaPreferencesController();
      final platform = _RecordingMangaDiscordPresencePlatform();
      var lookups = 0;
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(
            1,
            resolveDiscordArtwork: () async {
              lookups++;
              return 'https://covers.example.com/steins.jpg';
            },
          ),
          roots: _temporaryRoots(),
          preferencesController: preferences,
          mangaDiscordPlatform: platform,
          discordController: _ConnectedDiscordPresenceController(),
        ),
      );
      await tester.pump();
      expect(lookups, 0);
      expect(platform.artworkUrls, [null]);
      preferences.completePersistedPrivacyLoad(shareTitle: true);
      await _pumpReader(tester);
      expect(lookups, 1);
      expect(
        platform.artworkUrls.last,
        'https://covers.example.com/steins.jpg',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reader drops late artwork when title sharing is disabled', (
    tester,
  ) async {
    final preferences = _FixedMangaPreferencesController(
      const MangaReaderPreferences(loaded: true, showDiscordTitle: true),
    );
    final platform = _RecordingMangaDiscordPresencePlatform();
    final cover = Completer<String?>();
    await tester.pumpWidget(
      _readerHarness(
        request: _remoteRequest(1, resolveDiscordArtwork: () => cover.future),
        roots: _temporaryRoots(),
        preferencesController: preferences,
        mangaDiscordPlatform: platform,
        discordController: _ConnectedDiscordPresenceController(),
      ),
    );
    await tester.pump();
    await preferences.setShowDiscordTitle(false);
    await tester.pump();
    cover.complete('https://covers.example.com/steins.jpg');
    await _pumpReader(tester);
    expect(platform.artworkUrls.every((url) => url == null), isTrue);
    expect(platform.titles.last, 'Reading manga');
    expect(tester.takeException(), isNull);
  });

  testWidgets('reader settings opens and Back closes only the settings sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      _readerHarness(request: _remoteRequest(2), roots: _temporaryRoots()),
    );
    await _pumpReader(tester);
    await tester.tap(find.byKey(const ValueKey('manga-reader-settings')));
    await _pumpReader(tester);
    expect(find.byType(MangaReaderSettingsSheet), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _pumpReader(tester);
    expect(find.byType(MangaReaderSettingsSheet), findsNothing);
    expect(find.byType(MangaReaderScreen), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'manga.reader.settings',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _pumpReader(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'manga.reader');
  });

  testWidgets(
    'page counter can be hidden and disabled tap zones still open controls',
    (tester) async {
      final prefs = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          tapZonesEnabled: false,
          doubleTapZoom: false,
          spreadMode: MangaSpreadMode.single,
          keepScreenAwake: false,
          preloadPages: 0,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(3),
          roots: _temporaryRoots(),
          preferencesController: prefs,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(
        find.byKey(const ValueKey('manga-reader-page-counter')),
        findsOneWidget,
      );
      prefs.replace(prefs.state.copyWith(showPageNumber: false));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('manga-reader-page-counter')),
        findsNothing,
      );
      final size = tester.getSize(find.byType(MangaReaderScreen));
      await tester.tapAt(Offset(size.width * .1, size.height * .5));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('manga-reader-hud-opacity')),
            )
            .opacity,
        1,
      );
      expect(find.text('1 / 3'), findsOneWidget);
    },
  );

  testWidgets(
    'appearance changes filter images without re-fetching the page or filtering controls',
    (tester) async {
      final client = _MemoryMangaPageFetchClient();
      final prefs = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          spreadMode: MangaSpreadMode.single,
          keepScreenAwake: false,
          bookAnimationEnabled: false,
          preloadPages: 0,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(1),
          roots: _temporaryRoots(),
          preferencesController: prefs,
          pageFetchClient: client,
        ),
      );
      await _pumpReader(tester);
      await _allowImageWorkers(tester);
      final requestsBefore = client.fetchCount;
      prefs.replace(
        prefs.state.copyWith(
          sidePadding: 40,
          dimAmount: .4,
          warmth: .8,
          grayscale: true,
          background: MangaReaderBackground.sepia,
        ),
      );
      await _pumpReader(tester);
      expect(client.fetchCount, requestsBefore);
      expect(find.byType(MangaReaderImageFilter), findsWidgets);
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('manga-reader-settings')),
          matching: find.byType(ColorFiltered),
        ),
        findsNothing,
      );
      expect(find.text('1 / 1'), findsOneWidget);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Color(MangaReaderBackground.sepia.colorValue),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long strip uses real image dimensions, margins and gaps and keeps progress',
    (tester) async {
      final prefs = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          mode: MangaReadingMode.webtoon,
          sidePadding: 50,
          webtoonGap: 20,
          bookAnimationEnabled: false,
          keepScreenAwake: false,
          preloadPages: 0,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(3),
          roots: _temporaryRoots(),
          preferencesController: prefs,
        ),
      );
      await _pumpReader(tester);
      final screenWidth = tester.getSize(find.byType(MangaReaderScreen)).width;
      final pageSize = tester.getSize(
        find.byKey(const ValueKey('manga-webtoon-page-0')),
      );
      expect(pageSize.width, screenWidth - 100);
      // The sample PNG is square; an omitted provider ratio must not stretch it.
      expect(pageSize.height, pageSize.width);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _pumpReader(tester);
      expect(find.text('1 / 3'), findsOneWidget);
      var strip = tester.widget<ListView>(
        find.byKey(const ValueKey('manga-reader-webtoon')),
      );
      final viewportStep = strip.controller!.position.viewportDimension * .8;
      expect(strip.controller!.offset, closeTo(6 + viewportStep, .1));
      prefs.replace(prefs.state.copyWith(sidePadding: 20, webtoonGap: 40));
      await _pumpReader(tester);
      expect(find.text('1 / 3'), findsOneWidget);
      strip = tester.widget<ListView>(
        find.byKey(const ValueKey('manga-reader-webtoon')),
      );
      expect(
        strip.controller!.offset,
        closeTo(6 + viewportStep / pageSize.height * (screenWidth - 40), .1),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await _pumpReader(tester);
      expect(find.text('3 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disabled page animation changes page immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      _readerHarness(request: _remoteRequest(3), roots: _temporaryRoots()),
    );
    await _pumpReader(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('2 / 3'), findsOneWidget);
    final view = tester.widget<PageView>(
      find.byKey(const ValueKey('manga-reader-paged')),
    );
    expect(view.controller!.page, 1);
  });

  testWidgets(
    'animation toggle retains zoomed page and image fetch, then reset restores swipes',
    (tester) async {
      final client = _MemoryMangaPageFetchClient();
      final prefs = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          spreadMode: MangaSpreadMode.single,
          bookAnimationEnabled: true,
          keepScreenAwake: false,
          preloadPages: 0,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _remoteRequest(3),
          roots: _temporaryRoots(),
          preferencesController: prefs,
          pageFetchClient: client,
        ),
      );
      await _pumpReader(tester);
      final surface = find.byKey(
        const ValueKey('manga-surface-chapter-1-spread-0'),
      );
      final stateBefore = tester.state(surface);
      await _doubleTapReaderAt(tester, tester.getCenter(surface));
      expect(_readerSurfaceScale(tester, surface), 2.5);
      final requestsBefore = client.fetchCount;

      prefs.replace(prefs.state.copyWith(bookAnimationEnabled: false));
      await _pumpReader(tester);
      expect(tester.state(surface), same(stateBefore));
      expect(_readerSurfaceScale(tester, surface), 2.5);
      expect(client.fetchCount, requestsBefore);
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );

      await _doubleTapReaderAt(tester, tester.getCenter(surface));
      expect(_readerSurfaceScale(tester, surface), 1);
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isNot(isA<NeverScrollableScrollPhysics>()),
      );
      await tester.drag(surface, const Offset(600, 0));
      await _pumpReader(tester);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('each zoomed webtoon page retains its own scroll lock', (
    tester,
  ) async {
    final prefs = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        mode: MangaReadingMode.webtoon,
        webtoonGap: 0,
        bookAnimationEnabled: false,
        keepScreenAwake: false,
        preloadPages: 0,
      ),
    );
    await tester.pumpWidget(
      _readerHarness(
        request: _sizedRemoteRequest(List<int>.filled(5, 200)),
        roots: _temporaryRoots(),
        preferencesController: prefs,
        pageFetchClient: _PendingMangaPageFetchClient(),
      ),
    );
    await _pumpReader(tester);
    final first = find.byKey(
      const ValueKey('manga-surface-chapter-1-webtoon-0'),
    );
    final second = find.byKey(
      const ValueKey('manga-surface-chapter-1-webtoon-1'),
    );
    final firstTap = tester.getTopLeft(first) + const Offset(400, 150);
    final secondTap = tester.getCenter(second);
    final originalOffset = _webtoonView(tester).controller!.offset;

    await _doubleTapReaderAt(tester, firstTap);
    await _doubleTapReaderAt(tester, secondTap);
    expect(_readerSurfaceScale(tester, first), 2.5);
    expect(_readerSurfaceScale(tester, second), 2.5);
    await _doubleTapReaderAt(tester, secondTap);
    expect(_readerSurfaceScale(tester, second), 1);
    expect(_readerSurfaceScale(tester, first), 2.5);
    expect(_webtoonView(tester).physics, isA<NeverScrollableScrollPhysics>());

    await tester.dragFrom(secondTap, const Offset(0, -80));
    await tester.pump(const Duration(milliseconds: 350));
    expect(_webtoonView(tester).controller!.offset, originalOffset);

    await _doubleTapReaderAt(tester, firstTap);
    expect(_readerSurfaceScale(tester, first), 1);
    expect(
      _webtoonView(tester).physics,
      isNot(isA<NeverScrollableScrollPhysics>()),
    );
    await tester.dragFrom(secondTap, const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      _webtoonView(tester).controller!.offset,
      greaterThan(originalOffset),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('concurrent decoded heights preserve resumed page and fraction', (
    tester,
  ) async {
    final client = _PendingMangaPageFetchClient();
    final prefs = _FixedMangaPreferencesController(
      const MangaReaderPreferences(
        loaded: true,
        mode: MangaReadingMode.webtoon,
        webtoonGap: 0,
        bookAnimationEnabled: false,
        keepScreenAwake: false,
        preloadPages: 0,
      ),
    );
    await tester.pumpWidget(
      _readerHarness(
        request: _sizedRemoteRequest(
          List<int>.filled(6, 1200),
          initialPageIndex: 2,
        ),
        roots: _temporaryRoots(),
        preferencesController: prefs,
        pageFetchClient: client,
      ),
    );
    await _pumpReader(tester);
    expect(find.text('3 / 6'), findsOneWidget);
    expect(_webtoonView(tester).controller!.offset, closeTo(2406, .1));
    _webtoonView(tester).controller!.jumpTo(2506);
    await tester.pump();
    expect(client.pending.keys, containsAll(<int>[1, 2]));

    // Both page dimensions become known in the same frame. The preceding page
    // and active page each shrink from 1200px to the square PNG's 800px height.
    client.complete(1);
    client.complete(2);
    await _pumpReader(tester);
    expect(find.text('3 / 6'), findsOneWidget);
    expect(
      _webtoonView(tester).controller!.offset,
      closeTo(6 + 1200 + 800 + (100 / 1200) * 800, .1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'End reaches the last webtoon page with mixed lazy item heights',
    (tester) async {
      final prefs = _FixedMangaPreferencesController(
        const MangaReaderPreferences(
          loaded: true,
          mode: MangaReadingMode.webtoon,
          pageGap: 0,
          webtoonGap: 0,
          bookAnimationEnabled: false,
          keepScreenAwake: false,
          preloadPages: 0,
        ),
      );
      await tester.pumpWidget(
        _readerHarness(
          request: _sizedRemoteRequest(
            List<int>.generate(100, (index) => index < 9 ? 100 : 1000),
          ),
          roots: _temporaryRoots(),
          preferencesController: prefs,
          pageFetchClient: _PendingMangaPageFetchClient(),
        ),
      );
      await _pumpReader(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await _pumpReader(tester);
      expect(find.text('100 / 100'), findsOneWidget);
      expect(_webtoonView(tester).controller!.offset, closeTo(90900, .1));
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('manga-webtoon-page-99')))
            .dy,
        closeTo(0, .1),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _doubleTapReaderAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 350));
}

double _readerSurfaceScale(WidgetTester tester, Finder surface) => tester
    .widget<Transform>(
      find.descendant(of: surface, matching: find.byType(Transform)).first,
    )
    .transform
    .getMaxScaleOnAxis();

ListView _webtoonView(WidgetTester tester) =>
    tester.widget<ListView>(find.byKey(const ValueKey('manga-reader-webtoon')));

MangaReaderRequest _sizedRemoteRequest(
  List<int> heights, {
  int initialPageIndex = 0,
  double initialPageOffset = 0,
}) => MangaReaderRequest(
  sourceId: 'remote-source',
  publicationId: 'customization-test',
  chapterId: 'chapter-1',
  seriesTitle: 'Reader test series',
  chapterTitle: 'Chapter 1',
  initialPageIndex: initialPageIndex,
  initialPageOffset: initialPageOffset,
  pages: List.generate(
    heights.length,
    (index) => MangaReaderPage(
      id: 'remote-$index',
      index: index,
      pixelWidth: 800,
      pixelHeight: heights[index],
      resource: MangaRemotePageResource(
        uri: Uri.parse('https://reader.example.test/$index.png'),
      ),
    ),
  ),
);

MangaReaderRequest _remoteRequest(
  int count, {
  String sourceId = 'remote-source',
  String chapterId = 'chapter-1',
  int initialPageIndex = 0,
  double initialPageOffset = 0,
  Future<MangaReaderRequest> Function()? refreshChapter,
  List<MangaReaderChapter> chapters = const [],
  Future<MangaReaderRequest> Function(String)? resolveChapter,
  String? ownerKey,
  Future<MangaReaderRequest?> Function()? resolveNextChapter,
  Future<String?> Function()? resolveDiscordArtwork,
  Future<void> Function(int)? downloadNextChapters,
}) => MangaReaderRequest(
  sourceId: sourceId,
  publicationId: 'customization-test',
  chapterId: chapterId,
  seriesTitle: 'Reader test series',
  chapterTitle: chapterId == 'chapter-1' ? 'Chapter 1' : chapterId,
  initialPageIndex: initialPageIndex,
  initialPageOffset: initialPageOffset,
  refreshChapter: refreshChapter,
  chapters: chapters,
  resolveChapter: resolveChapter,
  ownerKey: ownerKey,
  resolveNextChapter: resolveNextChapter,
  resolveDiscordArtwork: resolveDiscordArtwork,
  downloadNextChapters: downloadNextChapters,
  pages: List.generate(
    count,
    (index) => MangaReaderPage(
      id: 'remote-$index',
      index: index,
      resource: MangaRemotePageResource(
        uri: Uri.parse('https://reader.example.test/$index.png'),
      ),
    ),
  ),
);

Future<void> _allowImageWorkers(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pump();
}

Future<void> _pumpReader(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await _allowImageWorkers(tester);
  await tester.pump(const Duration(milliseconds: 350));
  await _allowImageWorkers(tester);
  await tester.pump(const Duration(milliseconds: 350));
}

Widget _readerHarness({
  required MangaReaderRequest request,
  required MangaStorageRoots roots,
  MangaPageFetchClient? pageFetchClient,
  MangaReaderPreferencesController? preferencesController,
  MangaDiscordPresencePlatform? mangaDiscordPlatform,
  DiscordPresenceController? discordController,
  MangaHubController? mangaHubController,
  MangaStore? bookmarkStore,
  List<DisplayFeature> displayFeatures = const <DisplayFeature>[],
  bool isTelevision = true,
  double textScale = 1,
}) => _readerScope(
  roots: roots,
  pageFetchClient: pageFetchClient,
  preferencesController: preferencesController,
  mangaDiscordPlatform: mangaDiscordPlatform,
  discordController: discordController,
  mangaHubController: mangaHubController,
  bookmarkStore: bookmarkStore,
  isTelevision: isTelevision,
  child: MaterialApp(
    theme: AppTheme.dark,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          displayFeatures: displayFeatures,
          textScaler: TextScaler.linear(textScale),
        ),
        child: RepaintBoundary(
          key: const ValueKey('manga-reader-capture'),
          child: MangaReaderScreen(request: request),
        ),
      ),
    ),
  ),
);

Widget _readerScope({
  required MangaStorageRoots roots,
  required Widget child,
  MangaPageFetchClient? pageFetchClient,
  MangaReaderPreferencesController? preferencesController,
  MangaDiscordPresencePlatform? mangaDiscordPlatform,
  DiscordPresenceController? discordController,
  MangaHubController? mangaHubController,
  MangaStore? bookmarkStore,
  bool isTelevision = true,
}) => ProviderScope(
  overrides: [
    isTelevisionProvider.overrideWithValue(isTelevision),
    if (bookmarkStore != null)
      mangaStoreProvider.overrideWithValue(bookmarkStore),
    mangaReaderPreferencesProvider.overrideWith(
      (_) =>
          preferencesController ??
          _FixedMangaPreferencesController(
            const MangaReaderPreferences(
              loaded: true,
              spreadMode: MangaSpreadMode.single,
              preloadPages: 0,
              keepScreenAwake: false,
              showDiscordTitle: false,
              bookAnimationEnabled: false,
            ),
          ),
    ),
    mangaStorageRootsProvider.overrideWith((_) async => roots),
    mangaPageFetchClientProvider.overrideWithValue(
      pageFetchClient ?? _MemoryMangaPageFetchClient(),
    ),
    mangaHubControllerProvider.overrideWith(
      (_) => mangaHubController ?? _SilentMangaHubController(),
    ),
    discordPresencePlatformProvider.overrideWithValue(
      _SilentDiscordPresencePlatform(),
    ),
    if (discordController != null)
      discordPresenceControllerProvider.overrideWith((_) => discordController),
    mangaDiscordPresencePlatformProvider.overrideWithValue(
      mangaDiscordPlatform ?? _SilentMangaDiscordPresencePlatform(),
    ),
  ],
  child: child,
);

MangaReaderRequest _localRequest({required List<String> relativePaths}) =>
    MangaReaderRequest(
      sourceId: 'local-source',
      publicationId: 'local-publication',
      chapterId: 'chapter-1',
      seriesTitle: 'Local series',
      chapterTitle: 'Chapter 1',
      pages: [
        for (var index = 0; index < relativePaths.length; index += 1)
          MangaReaderPage(
            id: 'local-$index',
            index: index,
            resource: MangaTrustedLocalPageResource(
              area: MangaLocalStorageArea.downloadedPages,
              relativePath: relativePaths[index],
            ),
          ),
      ],
    );

MangaStorageRoots _temporaryRoots() {
  final root = Directory.systemTemp.createTempSync('tetotv-reader-test-');
  addTearDown(() async {
    imageCache
      ..clear()
      ..clearLiveImages();
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        if (await root.exists()) await root.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
  });
  final downloaded = Directory(
    '${root.path}${Platform.pathSeparator}downloaded',
  );
  final extracted = Directory('${root.path}${Platform.pathSeparator}extracted');
  downloaded.createSync(recursive: true);
  extracted.createSync(recursive: true);
  return MangaStorageRoots(
    downloadedPages: downloaded,
    extractedArchives: extracted,
  );
}

void _writeLocalPages(MangaStorageRoots roots, int count) {
  for (var index = 0; index < count; index += 1) {
    final file = File(
      '${roots.downloadedPages.path}${Platform.pathSeparator}chapter-1'
      '${Platform.pathSeparator}page-${index + 1}.png',
    );
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(_transparentPng);
  }
}

final _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
  '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _FixedMangaPreferencesController
    extends MangaReaderPreferencesController {
  _FixedMangaPreferencesController(MangaReaderPreferences preferences)
    : super(const FlutterSecureStorage()) {
    state = preferences;
  }

  void replace(MangaReaderPreferences preferences) => state = preferences;

  @override
  Future<void> load() async {}
}

class _DelayedMangaPreferencesController
    extends MangaReaderPreferencesController {
  _DelayedMangaPreferencesController() : super(const FlutterSecureStorage()) {
    state = const MangaReaderPreferences(
      loaded: false,
      showDiscordTitle: true,
      keepScreenAwake: false,
      preloadPages: 0,
      spreadMode: MangaSpreadMode.single,
      bookAnimationEnabled: false,
    );
  }

  void completePersistedPrivacyLoad({bool shareTitle = false}) {
    state = state.copyWith(loaded: true, showDiscordTitle: shareTitle);
  }

  @override
  Future<void> load() async {}
}

class _MemoryMangaPageFetchClient extends MangaPageFetchClient {
  MangaRemotePageResource? lastResource;
  int fetchCount = 0;

  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) async {
    fetchCount++;
    if (resource is MangaRemotePageResource) lastResource = resource;
    return _transparentPng;
  }
}

class _FailingMangaPageFetchClient extends MangaPageFetchClient {
  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) =>
      Future<Uint8List>.error(
        const MangaPageFetchException(
          'The manga source refused this page request.',
          reasonCode: 'http_forbidden',
          statusCode: HttpStatus.forbidden,
        ),
      );
}

class _GoneMangaPageFetchClient extends _MemoryMangaPageFetchClient {
  bool fail = true;
  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) async {
    if (fail) {
      fetchCount++;
      throw const MangaPageFetchException(
        'This manga page link has expired or was removed by the source.',
        reasonCode: 'http_gone',
        statusCode: HttpStatus.gone,
      );
    }
    return super.fetch(resource);
  }
}

class _RecoverableMangaPageFetchClient extends _MemoryMangaPageFetchClient {
  bool fail = true;
  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) async {
    if (fail) {
      fetchCount++;
      throw const MangaPageFetchException(
        'The manga source refused this page request.',
        reasonCode: 'http_forbidden',
        statusCode: 403,
      );
    }
    return super.fetch(resource);
  }
}

class _PendingMangaPageFetchClient extends MangaPageFetchClient {
  final Map<int, Completer<Uint8List>> pending = {};

  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) {
    final remote = resource as MangaRemotePageResource;
    final index = int.parse(remote.uri.pathSegments.last.split('.').first);
    return pending.putIfAbsent(index, Completer<Uint8List>.new).future;
  }

  void complete(int index) => pending[index]!.complete(_transparentPng);
}

class _SilentMangaHubController extends MangaHubController {
  factory _SilentMangaHubController() {
    final credentials = MangaSourceCredentialStore(
      const FlutterSecureStorage(),
    );
    return _SilentMangaHubController._(credentials);
  }

  _SilentMangaHubController._(MangaSourceCredentialStore credentials)
    : super(
        client: MangaCatalogClient(credentials: credentials),
        credentials: credentials,
        store: MangaStore(
          databaseProvider: () => throw UnsupportedError('No test database.'),
          credentials: credentials,
        ),
        ownerKey: () async => 'test-owner',
      );

  final List<int> savedPageIndexes = <int>[];
  final List<bool> savedCompletion = <bool>[];
  final List<double> savedOffsets = <double>[];
  final List<String> savedChapterIds = <String>[];

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> saveProgress(
    MangaReaderRequest request, {
    required int pageIndex,
    double pageOffset = 0,
    bool completed = false,
  }) async {
    savedPageIndexes.add(pageIndex);
    savedCompletion.add(completed);
    savedOffsets.add(pageOffset);
    savedChapterIds.add(request.chapterId);
    return true;
  }
}

class _SilentDiscordPresencePlatform implements DiscordPresencePlatform {
  @override
  Stream<DiscordBridgeEvent> get events => Stream<DiscordBridgeEvent>.empty();

  @override
  Future<Map<Object?, Object?>> sdkInfo() async => const {
    'available': false,
    'status': 'disconnected',
  };

  @override
  Future<DiscordTokenBundle> authenticate() => throw UnimplementedError();

  @override
  Future<void> cancelAuthentication() async {}

  @override
  Future<DiscordTokenBundle> refreshToken(String refreshToken) =>
      throw UnimplementedError();

  @override
  Future<void> connect(DiscordTokenBundle token) async {}

  @override
  Future<bool> revoke(String token) async => true;

  @override
  Future<void> disconnect() async {}
}

class _ConnectedDiscordPresenceController extends DiscordPresenceController {
  _ConnectedDiscordPresenceController()
    : super(const FlutterSecureStorage(), _PendingDiscordPresencePlatform()) {
    state = const DiscordPresenceState(
      loaded: true,
      available: true,
      linked: true,
      enabled: true,
      connectionStatus: 'ready',
    );
  }
}

class _PendingDiscordPresencePlatform extends _SilentDiscordPresencePlatform {
  @override
  Future<Map<Object?, Object?>> sdkInfo() =>
      Completer<Map<Object?, Object?>>().future;
}

class _SilentMangaDiscordPresencePlatform
    implements MangaDiscordPresencePlatform {
  @override
  Future<void> updateReading({
    required String title,
    required String chapterLabel,
    required int page,
    required int pageCount,
    String? artworkUrl,
  }) async {}

  @override
  Future<void> clear() async {}
}

class _RecordingMangaDiscordPresencePlatform
    implements MangaDiscordPresencePlatform {
  final titles = <String>[];
  final chapterLabels = <String>[];
  final artworkUrls = <String?>[];

  @override
  Future<void> updateReading({
    required String title,
    required String chapterLabel,
    required int page,
    required int pageCount,
    String? artworkUrl,
  }) async {
    titles.add(title);
    chapterLabels.add(chapterLabel);
    artworkUrls.add(artworkUrl);
  }

  @override
  Future<void> clear() async {}
}

class _ReaderBookmarkStore extends MangaStore {
  _ReaderBookmarkStore()
    : super(databaseProvider: () => throw UnsupportedError('Not used'));
  List<MangaPageBookmark> marks = [];
  @override
  Future<List<MangaPageBookmark>> pageBookmarks({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async => marks;
  @override
  Future<void> togglePageBookmark({
    required String ownerKey,
    required String sourceId,
    required String entryId,
    required MangaPageBookmark bookmark,
  }) async {
    marks = marks.any((m) => m.key == bookmark.key) ? [] : [bookmark];
  }
}
