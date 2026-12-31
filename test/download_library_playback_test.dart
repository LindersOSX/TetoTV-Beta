import 'dart:async';

import 'package:anime_tv/app/router.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/downloads/presentation/download_library_playback.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({
      DebridService.torBox.tokenStorageKey: 'test-token',
    }),
  );

  testWidgets(
    'cached entry can hold a file and play its confirmed match with local Downloads disabled',
    (tester) async {
      final history = _History();
      PlaybackLaunch? launch;
      final router = _router(
        history,
        requireDownloadsEnabled: false,
        onLaunch: (value) => launch = value,
      );
      addTearDown(router.dispose);
      await _pump(tester, history, router, downloadsEnabled: false);
      await tester.tap(find.text('OPEN DOWNLOAD'));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const ValueKey('cached-file:chosen')));
      await tester.pumpAndSettle();
      expect(history.opened, isEmpty);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'download-match.play-matched',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('PLAYER TARGET'), findsOneWidget);
      expect(history.opened, ['chosen']);
      expect(launch?.episode.episode, 7);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selected account file opens with its confirmed public episode and correct route service',
    (tester) async {
      final history = _History();
      PlaybackLaunch? launch;
      Uri? playerRoute;
      final router = _router(
        history,
        onLaunch: (value) => launch = value,
        onRoute: (value) => playerRoute = value,
      );
      addTearDown(router.dispose);
      await _pump(tester, history, router);
      await tester.tap(find.text('OPEN DOWNLOAD'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cached-file:chosen')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download-play-matched')));
      await tester.pumpAndSettle();
      expect(find.text('PLAYER TARGET'), findsOneWidget);
      expect(history.fileLoads, 2);
      expect(history.opened, ['chosen']);
      expect(launch?.episode.anilistMediaId, 90);
      expect(launch?.episode.malMediaId, 100);
      expect(launch?.episode.episode, 7);
      expect(launch?.episode.episodeCount, 12);
      expect(launch?.stream.uri.toString(), 'https://example.test/chosen');
      expect(
        isValidTypedPlayerLaunch(
          source: launch!.stream.uri.toString(),
          service: DebridService.torBox,
          resolved: launch,
        ),
        isTrue,
      );
      expect(playerRoute?.queryParameters['debrid'], 'torbox');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('removed file never falls back to the first file in a pack', (
    tester,
  ) async {
    final history = _History(removeOnReload: true);
    final router = _router(history);
    addTearDown(router.dispose);
    await _pump(tester, history, router);
    await tester.tap(find.text('OPEN DOWNLOAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cached-file:chosen')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download-play-matched')));
    await tester.pumpAndSettle();
    expect(history.opened, isEmpty);
    expect(find.text('PLAYER TARGET'), findsNothing);
    expect(
      find.textContaining('This Debrid download could not be opened'),
      findsOneWidget,
    );
  });

  testWidgets('account changed during selection prevents any file opening', (
    tester,
  ) async {
    final history = _History();
    final router = _router(history);
    addTearDown(router.dispose);
    await _pump(tester, history, router);
    await tester.tap(find.text('OPEN DOWNLOAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cached-file:chosen')));
    await tester.pumpAndSettle();
    await const FlutterSecureStorage().write(
      key: DebridService.torBox.tokenStorageKey,
      value: 'another-account',
    );
    await tester.tap(find.byKey(const ValueKey('download-play-matched')));
    await tester.pumpAndSettle();
    expect(history.opened, isEmpty);
    expect(find.text('PLAYER TARGET'), findsNothing);
  });
}

const _match = DownloadEpisodeMatch(
  EpisodeReference(
    anilistMediaId: 90,
    malMediaId: 100,
    title: 'Confirmed show',
    episode: 7,
    episodeCount: 12,
    status: 'FINISHED',
  ),
);

GoRouter _router(
  _History history, {
  ValueChanged<PlaybackLaunch>? onLaunch,
  ValueChanged<Uri>? onRoute,
  bool requireDownloadsEnabled = true,
}) => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Consumer(
        builder: (context, ref, _) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(
                openDebridDownload(
                  context,
                  ref,
                  DebridDownloadEntry(
                    const DebridAccountHistoryItem(
                      id: 'pack',
                      name: 'Unrecognized pack',
                      service: DebridService.torBox,
                      ready: true,
                    ),
                    downloadIdentityDigest('test-token'),
                  ),
                  requireDownloadsEnabled: requireDownloadsEnabled,
                ),
              ),
              child: const Text('OPEN DOWNLOAD'),
            ),
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/player',
      builder: (_, state) {
        onLaunch?.call(state.extra as PlaybackLaunch);
        onRoute?.call(state.uri);
        return const Scaffold(body: Text('PLAYER TARGET'));
      },
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  _History history,
  GoRouter router, {
  bool downloadsEnabled = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        downloadLibraryEnabledProvider.overrideWithValue(downloadsEnabled),
        secureStorageProvider.overrideWithValue(const FlutterSecureStorage()),
        debridAccountHistoryProvider.overrideWithValue(history),
        automaticDownloadMatchProvider.overrideWith(
          (ref, file) async => _match,
        ),
        automaticCachedDownloadMatchProvider.overrideWith(
          (ref, file) async => _match,
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

class _History extends DebridAccountHistory {
  _History({this.removeOnReload = false});
  final bool removeOnReload;
  int fileLoads = 0;
  final opened = <String>[];
  @override
  Future<List<DebridAccountVideoFile>> videoFiles(
    DebridAccountHistoryItem item,
    String token,
  ) async {
    fileLoads++;
    return [
      for (final id in [
        'wrong',
        if (!removeOnReload || fileLoads == 1) 'chosen',
      ])
        DebridAccountVideoFile(
          id: id,
          name: 'Unknown $id.mkv',
          size: 100,
          open: () async {
            opened.add(id);
            return StreamReady(
              uri: Uri.parse('https://example.test/$id'),
              displayName: 'Unknown file',
              debridService: item.service,
            );
          },
        ),
    ];
  }
}
