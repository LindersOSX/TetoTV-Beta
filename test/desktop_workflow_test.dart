import 'dart:async';
import 'dart:io';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_navigation.dart';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/core/desktop/desktop_workflow_scope.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/catalog/domain/anime_trailer.dart';
import 'package:anime_tv/features/catalog/presentation/windows_embedded_trailer.dart';
import 'package:anime_tv/features/player/presentation/desktop_mini_player_chrome.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget _app(Widget child) => ProviderScope(
  child: MaterialApp(
    theme: AppTheme.dark,
    home: DesktopInteractionScope(enabled: false, child: child),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  test(
    'Native workflow forwards child-view drops and keeps teardown scoped',
    () {
      final native = File(
        'windows/runner/teto_desktop_workflow.cpp',
      ).readAsStringSync();
      expect(native, contains('SetWindowSubclass(view_'));
      expect(native, contains('RemoveWindowSubclass(view_'));
      expect(native, contains('DragFinish(drop)'));
      expect(native, contains('count <= 20'));
      expect(native, contains('FILE_ATTRIBUTE_REPARSE_POINT'));
      expect(native, contains('TBPF_PAUSED'));
      expect(native, contains('PostMessageW(window_, WM_CLOSE'));
      expect(native, isNot(contains('TerminateProcess')));
      final package = File(
        'tool/release/build_windows_package.ps1',
      ).readAsStringSync();
      expect(package, contains('Invoke-TetoSignArtifact'));
      final signing = File(
        'tool/release/windows_signing.ps1',
      ).readAsStringSync();
      expect(signing, contains('/fd SHA256'));
      expect(signing, contains('verify /pa /all /tw'));
      expect(signing, contains("Status -ne 'Valid'"));
    },
  );

  testWidgets(
    'Android routing retains the original route list',
    (tester) async {
      final routes = <RouteBase>[
        GoRoute(path: '/', builder: (_, _) => const SizedBox()),
      ];
      expect(identical(routes, desktopStatefulRoutes(routes)), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'A dropped config opens review without changing settings or accounts',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'anilist_access_token': 'existing-account',
      });
      const storage = FlutterSecureStorage();
      final doc = SettingsBackupCodec.encodeLocal({
        'version': 1,
        'createdAt': 1720000000000,
        'settings': {
          'appearance_caption_text_size': '12',
          'anilist_access_token': 'incoming-account',
        },
        'series': [],
        'mangaPreferences': [],
        'sources': [],
        'repositories': [],
        'addons': [],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsBackupServiceProvider.overrideWithValue(
              SettingsBackupService(
                storage: storage,
                database: () =>
                    throw StateError('Review must not touch the database'),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: SettingsBackupScreen(initialDocument: doc),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('View config details'), findsOneWidget);
      expect(
        await storage.read(key: 'anilist_access_token'),
        'existing-account',
      );
      expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('Mouse Back dismisses dialogs before leaving their page', (
    tester,
  ) async {
    final router = GoRouter(
      routes: desktopStatefulRoutes([
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/search',
          builder: (_, _) => const Scaffold(body: Text('Search page')),
        ),
      ]),
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) =>
              DesktopNavigationScope(router: router, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go('/search');
    await tester.pumpAndSettle();
    unawaited(
      showDialog<void>(
        context: tester.element(find.text('Search page')),
        builder: (_) => const AlertDialog(content: Text('Modal options')),
      ),
    );
    await tester.pumpAndSettle();
    final click = await tester.startGesture(
      tester.getCenter(find.text('Modal options')),
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await click.up();
    await tester.pumpAndSettle();
    expect(find.text('Modal options'), findsNothing);
    expect(find.text('Search page'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets(
    'An immediate Back during mini-player entry restores normal mode',
    (tester) async {
      final pending = Completer<bool>();
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        WindowsDesktopBridge.channel,
        (call) async {
          final enabled = (call.arguments as Map)['enabled'] as bool;
          calls.add('${call.method}:$enabled');
          return enabled ? pending.future : false;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          WindowsDesktopBridge.channel,
          null,
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final mini = container.read(desktopMiniPlayerProvider.notifier);
      final entering = mini.set(true);
      await tester.pump();
      final leaving = mini.set(false);
      pending.complete(true);
      await entering;
      await leaving;
      expect(calls, ['setMiniPlayer:true', 'setMiniPlayer:false']);
      expect(container.read(desktopMiniPlayerProvider), isFalse);
    },
    variant: windows,
  );

  test(
    'History only accepts browse routes, never playback, pairing or external links',
    () {
      for (final path in [
        '/',
        '/search?q=Steins',
        '/downloads',
        '/anime/1',
        '/anime/1/credits',
      ]) {
        expect(
          DesktopNavigationHistory.accepts(Uri.parse(path)),
          isTrue,
          reason: path,
        );
      }
      for (final path in [
        'https://private.test/',
        '/player?token=secret',
        '/setup/pairing',
        '/settings/backup',
        '/desktop/file-player',
      ]) {
        expect(
          DesktopNavigationHistory.accepts(Uri.parse(path)),
          isFalse,
          reason: path,
        );
      }
    },
  );

  test('Drop policy rejects remote, device, relative and executable paths', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final path in [
      r'C:\Movies\episode.mkv',
      r'D:\subs\track.ASS',
      r'C:\Downloads\config.json',
    ]) {
      expect(isSupportedDesktopDropPath(path), isTrue, reason: path);
    }
    for (final path in [
      r'\\server\episode.mkv',
      r'\\?\C:\episode.mkv',
      r'C:\video.mkv:secret',
      'episode.mkv',
      'https://test/video.mkv',
      r'C:\plugin.exe',
    ]) {
      expect(isSupportedDesktopDropPath(path), isFalse, reason: path);
    }
  });

  test('Trailer document embeds only validated catalog provider IDs', () {
    final trailer = AnimeTrailer.tryCreate(
      provider: 'youtube',
      videoId: 'dQw4w9WgXcQ',
    )!;
    final html = desktopTrailerHtml(trailer);
    expect(
      html,
      contains('https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ'),
    );
    expect(html, contains('Content-Security-Policy'));
    expect(html, contains('form-action \'none\''));
    expect(html, isNot(contains('auth_token')));
    expect(
      AnimeTrailer.tryCreate(
        provider: 'youtube',
        videoId: '"><script>evil</script>',
      ),
      isNull,
    );
  });

  testWidgets('Desktop tabs retain typed search and Back/Forward history', (
    tester,
  ) async {
    final router = GoRouter(
      routes: desktopStatefulRoutes([
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/search',
          builder: (_, _) =>
              const Scaffold(body: TextField(key: ValueKey('search-state'))),
        ),
        GoRoute(
          path: '/my-list',
          builder: (_, _) => const Scaffold(body: Text('Library')),
        ),
      ]),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) =>
              DesktopNavigationScope(router: router, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go('/search');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('search-state')),
      'Steins;Gate',
    );
    router.go('/my-list');
    await tester.pumpAndSettle();
    final history = container.read(desktopNavigationProvider);
    expect(history.canBack, isTrue);
    history.back();
    await tester.pumpAndSettle();
    expect(find.text('Steins;Gate'), findsOneWidget);
    expect(history.canForward, isTrue);
    history.forward();
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsOneWidget);
    history.back();
    await tester.pumpAndSettle();
    router.go('/');
    await tester.pumpAndSettle();
    expect(history.canForward, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }, variant: windows);

  testWidgets(
    'Right-click menu does not activate or pause the primary action',
    (tester) async {
      var opens = 0, manages = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Center(
              child: DesktopContextMenu(
                actions: [
                  DesktopMenuAction(
                    'Open details',
                    Icons.info_outline,
                    () => opens++,
                  ),
                  DesktopMenuAction(
                    'Manage tracking',
                    Icons.bookmark_outline,
                    () => manages++,
                  ),
                ],
                child: TvFocusable(
                  onPressed: () => opens++,
                  onLongPress: () => manages++,
                  child: const Padding(
                    padding: EdgeInsets.all(30),
                    child: Text('Show card'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final click = await tester.startGesture(
        tester.getCenter(find.text('Show card')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await click.up();
      await tester.pumpAndSettle();
      expect(opens, 0);
      expect(manages, 0);
      await tester.tap(find.text('Manage tracking'));
      await tester.pumpAndSettle();
      expect(manages, 1);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets(
    'Mini-player fits a small window and guest controls stay locked',
    (tester) async {
      tester.view.physicalSize = const Size(480, 260);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var play = 0, seek = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: DesktopMiniPlayerChrome(
              title: 'A long episode title',
              playing: true,
              position: const Duration(seconds: 10),
              duration: const Duration(minutes: 24),
              onPlay: () => play++,
              onSeek: (_) => seek++,
              onMute: () {},
              onBack: () {},
              locked: true,
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Pause'));
      expect(play, 0);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      expect(seek, 0);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets(
    'Mini-player and fullscreen restore each other before changing mode',
    (tester) async {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        WindowsDesktopBridge.channel,
        (call) async {
          calls.add('${call.method}:${(call.arguments as Map)['enabled']}');
          return (call.arguments as Map)['enabled'];
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          WindowsDesktopBridge.channel,
          null,
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(desktopMiniPlayerProvider.notifier).set(true);
      await container.read(desktopFullscreenProvider.notifier).set(true);
      expect(container.read(desktopMiniPlayerProvider), isFalse);
      expect(container.read(desktopFullscreenProvider), isTrue);
      expect(calls, [
        'setMiniPlayer:true',
        'setMiniPlayer:false',
        'setFullscreen:true',
      ]);
      await container.read(desktopMiniPlayerProvider.notifier).set(true);
      expect(calls.sublist(3), ['setFullscreen:false', 'setMiniPlayer:true']);
    },
    variant: windows,
  );
}
