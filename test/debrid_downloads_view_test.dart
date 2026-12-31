import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/presentation/debrid_downloads_view.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/presentation/cached_download_file_dialog.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'ready Debrid card hold opens exactly one file menu and can close normally',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        DebridService.torBox.tokenStorageKey: 'test-token',
      });
      addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
      final first = FocusNode();
      addTearDown(first.dispose);
      final history = _MenuHistory();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downloadLibraryEnabledProvider.overrideWithValue(true),
            secureStorageProvider.overrideWithValue(
              const FlutterSecureStorage(),
            ),
            debridAccountHistoryProvider.overrideWithValue(history),
            debridDownloadsProvider.overrideWith(
              (_) async => DebridDownloadsSnapshot(
                connected: 1,
                entries: [
                  DebridDownloadEntry(
                    const DebridAccountHistoryItem(
                      id: 'pack',
                      name: 'Account show',
                      service: DebridService.torBox,
                      ready: true,
                    ),
                    downloadIdentityDigest('test-token'),
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DebridDownloadsView(
                firstFocusNode: first,
                onLeftEdge: () {},
                onUpEdge: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      first.requestFocus();
      await tester.pump();
      for (var packet = 0; packet < 5; packet++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        if (packet < 4) await tester.pump(const Duration(milliseconds: 80));
        expect(history.loads, 0);
      }
      await tester.pump(const Duration(milliseconds: 200));
      // The underlying busy indicator intentionally runs until the menu
      // closes; wait for its entrance, not for every animation to settle.
      await tester.pump(const Duration(milliseconds: 500));
      expect(history.loads, 1);
      expect(find.byType(CachedDownloadFileDialog), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CachedDownloadFileDialog), findsNothing);
      expect(history.loads, 1);
      // A genuinely new press still works after dismissal.
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 500));
      expect(history.loads, 2);
      expect(find.byType(CachedDownloadFileDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'holding a Debrid card consumes repeated select packets as one activation',
    (tester) async {
      final first = FocusNode();
      addTearDown(first.dispose);
      var clicks = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'SystemSound.play') clicks++;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downloadLibraryEnabledProvider.overrideWithValue(true),
            debridDownloadsProvider.overrideWith(
              (_) async => const DebridDownloadsSnapshot(
                connected: 1,
                entries: [
                  // Not ready: exercise the real card's key handling without fetching files.
                  DebridDownloadEntry(
                    DebridAccountHistoryItem(
                      id: 'one',
                      name: 'Account video',
                      service: DebridService.torBox,
                      ready: false,
                    ),
                    'account',
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DebridDownloadsView(
                firstFocusNode: first,
                onLeftEdge: () {},
                onUpEdge: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      first.requestFocus();
      await tester.pump();
      clicks = 0;
      for (var packet = 0; packet < 5; packet++) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        if (packet < 4) await tester.pump(const Duration(milliseconds: 80));
        expect(clicks, 0);
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(clicks, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(clicks, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search keeps account warnings and does not refetch the library',
    (tester) async {
      final first = FocusNode();
      addTearDown(first.dispose);
      var query = '';
      var loads = 0;
      late StateSetter setQuery;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downloadLibraryEnabledProvider.overrideWithValue(true),
            debridDownloadsProvider.overrideWith((_) async {
              loads++;
              return const DebridDownloadsSnapshot(
                connected: 2,
                errors: ['Account temporarily unavailable'],
                entries: [
                  DebridDownloadEntry(
                    DebridAccountHistoryItem(
                      id: 'one',
                      name: 'Chainsaw.Man.1080P',
                      service: DebridService.torBox,
                      ready: false,
                    ),
                    'account',
                  ),
                  DebridDownloadEntry(
                    DebridAccountHistoryItem(
                      id: 'two',
                      name: 'DAN.DA.DAN.2160P',
                      service: DebridService.realDebrid,
                      ready: false,
                    ),
                    'other-account',
                  ),
                ],
              );
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, update) {
                  setQuery = update;
                  return DebridDownloadsView(
                    firstFocusNode: first,
                    onLeftEdge: () {},
                    onUpEdge: () {},
                    searchQuery: query,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      setQuery(() => query = 'torbox chainsaw');
      await tester.pumpAndSettle();
      expect(find.text('Chainsaw.Man.1080P'), findsOneWidget);
      expect(find.text('DAN.DA.DAN.2160P'), findsNothing);
      setQuery(() => query = 'no match');
      await tester.pumpAndSettle();
      expect(find.text('No downloads match your search.'), findsOneWidget);
      expect(find.text('Account temporarily unavailable'), findsOneWidget);
      expect(loads, 1);
      first.requestFocus();
      await tester.pump();
      expect(first.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'large Debrid libraries build only visible cards and remote edges remain reachable',
    (tester) async {
      final first = FocusNode(debugLabel: 'first-download');
      addTearDown(first.dispose);
      var left = 0;
      var up = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downloadLibraryEnabledProvider.overrideWithValue(true),
            debridDownloadsProvider.overrideWith(
              (ref) async => DebridDownloadsSnapshot(
                connected: 1,
                entries: List.generate(
                  1000,
                  (index) => DebridDownloadEntry(
                    DebridAccountHistoryItem(
                      id: '$index',
                      name: 'Account video $index',
                      service: DebridService.torBox,
                      ready: true,
                    ),
                    'account-digest',
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: DebridDownloadsView(
                  firstFocusNode: first,
                  onLeftEdge: () => left++,
                  onUpEdge: () => up++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TvFocusable).evaluate().length, lessThan(30));
      expect(find.text('Account video 999'), findsNothing);
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(up, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(left, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(first.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'feature gate blocks account history even when Debrid view is mounted directly',
    (tester) async {
      final first = FocusNode();
      addTearDown(first.dispose);
      var loads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downloadLibraryEnabledProvider.overrideWithValue(false),
            debridDownloadsProvider.overrideWith((ref) async {
              loads++;
              return const DebridDownloadsSnapshot();
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DebridDownloadsView(
                firstFocusNode: first,
                onLeftEdge: () {},
                onUpEdge: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(loads, 0);
      expect(find.byType(TvFocusable), findsNothing);
    },
  );
}

class _MenuHistory extends DebridAccountHistory {
  int loads = 0;
  @override
  Future<List<DebridAccountVideoFile>> videoFiles(
    DebridAccountHistoryItem item,
    String token,
  ) async {
    loads++;
    return [
      DebridAccountVideoFile(
        id: 'file',
        name: 'Episode 1.mkv',
        size: 100,
        open: () => throw StateError('This test must not open playback.'),
      ),
    ];
  }
}
