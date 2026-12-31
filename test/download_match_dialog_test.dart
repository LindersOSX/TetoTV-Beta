import 'dart:async';

import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/downloads/presentation/download_match_dialog.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final builtInKeyboard in [true, false]) {
    testWidgets(
      'keyboard submission leaves search ready for remote results with built-in=$builtInKeyboard',
      (tester) async {
        await _pump(tester, builtInKeyboard: builtInKeyboard);
        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('download-manual-match')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('download-match-search')));
        await tester.pumpAndSettle();
        if (builtInKeyboard) {
          await tester.tap(
            find.byKey(const ValueKey('tv-keyboard-key-submit')),
          );
        } else {
          await tester.testTextInput.receiveAction(TextInputAction.done);
        }
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.find',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.result-10',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.back',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'empty manual search keeps focus on Search with built-in=$builtInKeyboard',
      (tester) async {
        await _pump(
          tester,
          builtInKeyboard: builtInKeyboard,
          searchResults: [],
        );
        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('download-manual-match')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.find',
        );
        expect(
          find.text('No shows found. Try a different title.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'remote scroll reveals manual results with built-in keyboard=$builtInKeyboard',
      (tester) async {
        tester.view.physicalSize = const Size(960, 540);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _pump(
          tester,
          builtInKeyboard: builtInKeyboard,
          searchResults: [
            for (var index = 0; index < 30; index++)
              AnimeSummary(
                id: 100 + index,
                title: 'Show $index',
                description: '',
                episodes: 12,
                score: 8,
                seasonYear: 2024,
              ),
          ],
        );
        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('download-manual-match')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        for (var index = 0; index < 25; index++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.result-125',
        );
        final resultRect = tester.getRect(
          find.byKey(const ValueKey('download-match-result-125')),
        );
        expect(resultRect.bottom, lessThanOrEqualTo(540));
        expect(
          tester.getRect(find.byType(TetoBackButton).last).top,
          greaterThan(0),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'download-match.result-124',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Show 25'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('download-match-episode')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [
    const Size(1280, 720),
    const Size(360, 640),
    const Size(720, 360),
  ]) {
    testWidgets('matching popup fits $size and does not blur the background', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(tester, defaultEpisode: _episode);
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('Show • Episode 3'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.play-matched',
      );
      expect(
        find.byKey(const ValueKey('teto-modal-backdrop-blur')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DownloadMatchDialog), findsNothing);
    });
  }

  testWidgets(
    'Unmatch persists and does not silently restore the original local identity',
    (tester) async {
      const store = DownloadMatchStore(FlutterSecureStorage());
      DownloadEpisodeMatch? returned;
      await _pump(
        tester,
        defaultEpisode: _episode,
        onResult: (result) => returned = result,
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download-unmatch')));
      await tester.pumpAndSettle();
      expect(find.text('No episode match'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.manual',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('No episode match'), findsOneWidget);
      expect(find.byKey(const ValueKey('download-play-matched')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('download-play-unmatched')));
      await tester.pumpAndSettle();
      expect(returned, isNotNull);
      expect(returned?.episode, isNull);
      expect((await store.read('test-profile', 'test-file'))?.episode, isNull);
    },
  );

  testWidgets(
    'manual match searches public catalog, validates episode and persists IDs',
    (tester) async {
      const store = DownloadMatchStore(FlutterSecureStorage());
      await _pump(tester);
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download-manual-match')));
      await tester.pumpAndSettle();
      tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.text =
          'Show';
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show • 2024'));
      await tester.pumpAndSettle();
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('download-match-episode')),
      );
      input.controller.text = '99';
      await tester.tap(find.text('Save match'));
      await tester.pumpAndSettle();
      expect(find.text('Choose an episode from 1 to 12.'), findsOneWidget);
      input.controller.text = '4';
      await tester.tap(find.text('Save match'));
      await tester.pumpAndSettle();
      expect(find.text('Show • Episode 4'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.play-matched',
      );
      final saved = (await store.read('test-profile', 'test-file'))?.episode;
      expect(saved?.anilistMediaId, 10);
      expect(saved?.malMediaId, 20);
      expect(saved?.episode, 4);
      expect(saved?.episodeCount, 12);
    },
  );

  testWidgets(
    'manual matching starts with the recognized title and episode, not Episode 1',
    (tester) async {
      await _pump(
        tester,
        filename: 'BLEACH.Thousand.Year.Blood.War.S01E45.DEFEND.YOU.1080p.mkv',
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download-manual-match')));
      await tester.pumpAndSettle();
      final search = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('download-match-search')),
      );
      expect(search.controller.text, 'bleach thousand year blood war');
      expect(find.text('Show • 2024'), findsOneWidget);
      await tester.tap(find.text('Show • 2024'));
      await tester.pumpAndSettle();
      final number = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('download-match-episode')),
      );
      expect(number.controller.text, '45');
      await tester.tap(find.text('Save match'));
      await tester.pumpAndSettle();
      expect(find.text('Choose an episode from 1 to 12.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completed automatic match highlights Play matched episode instead of Change match',
    (tester) async {
      final pending = Completer<DownloadEpisodeMatch?>();
      await _pump(tester, automatic: pending.future);
      await tester.tap(find.text('OPEN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      pending.complete(const DownloadEpisodeMatch(_episode));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.play-matched',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cached matching works without local Downloads and remembers explicit unmatch',
    (tester) async {
      const store = DownloadMatchStore(FlutterSecureStorage());
      await _pump(
        tester,
        requireDownloadsEnabled: false,
        downloadsEnabled: false,
        automatic: Future.value(const DownloadEpisodeMatch(_episode)),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.play-matched',
      );
      await tester.tap(find.byKey(const ValueKey('download-unmatch')));
      await tester.pumpAndSettle();
      expect(await store.hasItemChoices('test-profile', 'test-item'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('No episode match'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.manual',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'slow automatic match does not block skip or overwrite a manual choice',
    (tester) async {
      final pending = Completer<DownloadEpisodeMatch?>();
      DownloadEpisodeMatch? returned;
      await _pump(
        tester,
        automatic: pending.future,
        onResult: (result) => returned = result,
      );
      await tester.tap(find.text('OPEN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byKey(const ValueKey('download-play-unmatched')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('download-play-unmatched')));
      await tester.pumpAndSettle();
      pending.complete(const DownloadEpisodeMatch(_episode));
      await tester.pumpAndSettle();
      expect(returned, isNotNull);
      expect(returned?.episode, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

const _episode = EpisodeReference(
  anilistMediaId: 10,
  malMediaId: 20,
  title: 'Show',
  episode: 3,
  episodeCount: 12,
);

Future<void> _pump(
  WidgetTester tester, {
  String filename = 'Show - 03.mkv',
  EpisodeReference? defaultEpisode,
  Future<DownloadEpisodeMatch?>? automatic,
  List<AnimeSummary>? searchResults,
  bool builtInKeyboard = true,
  bool downloadsEnabled = true,
  bool requireDownloadsEnabled = true,
  ValueChanged<DownloadEpisodeMatch?>? onResult,
}) async {
  await const FlutterSecureStorage().write(
    key: 'input_use_built_in_keyboard',
    value: '$builtInKeyboard',
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        downloadLibraryEnabledProvider.overrideWithValue(downloadsEnabled),
        downloadMatchStoreProvider.overrideWithValue(
          const DownloadMatchStore(FlutterSecureStorage()),
        ),
        automaticDownloadMatchProvider.overrideWith(
          (ref, file) async => automatic == null ? null : await automatic,
        ),
        automaticCachedDownloadMatchProvider.overrideWith(
          (ref, file) async => automatic == null ? null : await automatic,
        ),
        searchAnimeProvider.overrideWith(
          (ref, query) async =>
              searchResults ??
              [
                const AnimeSummary(
                  id: 10,
                  idMal: 20,
                  title: 'Show',
                  description: '',
                  episodes: 12,
                  score: 8,
                  seasonYear: 2024,
                  status: 'FINISHED',
                ),
              ],
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  final result = await showTetoDialog<DownloadEpisodeMatch>(
                    context: context,
                    blurBackground: false,
                    builder: (_) => DownloadMatchDialog(
                      name: filename,
                      containerName: 'Show',
                      profile: 'test-profile',
                      fileKey: 'test-file',
                      itemKey: 'test-item',
                      requireDownloadsEnabled: requireDownloadsEnabled,
                      defaultEpisode: defaultEpisode,
                    ),
                  );
                  onResult?.call(result);
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
