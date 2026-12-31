import 'dart:io';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_blur_scope.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/tracking/application/anime_tracking_editor_service.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_editor_dialog.dart';
import 'package:anime_tv/features/tracking/presentation/tracking_service_icon.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'anime_tracking_editor_test.dart'
    show EditorTestRepository, EditorTestTokens;

void main() {
  const capture = bool.fromEnvironment('TETOTV_EDITOR_VISUAL_QA');
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cache = Directory('build/qa/tracker-editor-artwork-cache').absolute;
    await cache.create(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => cache.path,
        );
    if (capture) {
      await (FontLoader('TetoEditorQA')
            ..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf')))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
  });
  testWidgets('rate-limited editor explains the cooldown and blocks Reload', (
    tester,
  ) async {
    final repo = _RateLimitedEditorRepository();
    await _openEditor(tester, {TrackingProvider.anilist: repo});
    expect(
      find.textContaining('temporarily limiting requests'),
      findsOneWidget,
    );
    expect(find.textContaining('Your account is still linked'), findsOneWidget);
    expect(find.textContaining('Could not reach'), findsNothing);
    final reload = find.byKey(const ValueKey('anime-tracker-button-Reload'));
    expect(tester.widget<TvFocusable>(reload).enabled, isFalse);
    expect(repo.reads, 1);
    await tester.tap(reload, warnIfMissed: false);
    await tester.pump();
    expect(repo.reads, 1);
    await tester.pump(const Duration(seconds: 7));
    expect(tester.widget<TvFocusable>(reload).enabled, isTrue);
    repo.limited = false;
    await tester.tap(reload);
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.text('Watch status'), findsOneWidget);
    expect(repo.writes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing a rate-limited editor cancels its retry timer', (
    tester,
  ) async {
    final repo = _RateLimitedEditorRepository();
    await _openEditor(tester, {TrackingProvider.anilist: repo});
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(repo.reads, 1);
    expect(tester.takeException(), isNull);
  });
  for (final size in [
    const Size(1920, 1080),
    const Size(1280, 720),
    const Size(960, 540),
    const Size(400, 700),
  ]) {
    testWidgets('score/status share a responsive themed editor at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repos = <TrackingProvider, EditorTestRepository>{
        TrackingProvider.anilist: EditorTestRepository(score: 7),
        TrackingProvider.myAnimeList: EditorTestRepository(score: 9),
      };
      await _openEditor(tester, repos, capture: capture);
      expect(find.text('Watch status'), findsOneWidget);
      expect(find.text('Score'), findsOneWidget);
      expect(find.text('Tracker'), findsNothing);
      for (final number in ['1.', '2.', '3.']) {
        expect(find.text(number), findsNothing);
      }
      expect(find.text('7 / 10'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      final panel = tester.widget<Container>(
        find.byKey(const ValueKey('anime-tracker-editor-surface')),
      );
      final housing = panel.decoration! as BoxDecoration;
      expect(housing.color!.a, closeTo(.95, .001));
      expect(housing.gradient, isNull);
      expect(housing.borderRadius, BorderRadius.circular(TetoBoxStyle.radius));
      expect(repos.values.expand((repo) => repo.writes), isEmpty);
      final account = find.byKey(
        const ValueKey('anime-tracker-account-selector'),
      );
      expect(find.text('AniListUser'), findsOneWidget);
      expect(account, findsOneWidget);
      final identity = find.byKey(
        const ValueKey('anime-tracker-account-identity'),
      );
      for (final type in [TvFocusable, FocusableActionDetector, InkWell]) {
        expect(
          find.descendant(of: identity, matching: find.byType(type)),
          findsNothing,
        );
      }
      expect(
        tester
            .widget<NetworkArtwork>(
              find.descendant(
                of: identity,
                matching: find.byType(NetworkArtwork),
              ),
            )
            .url,
        'https://example.com/anilist-avatar.png',
      );
      expect(find.byType(TrackingServiceIcon), findsNothing);
      final slider = find.byKey(const ValueKey('anime-score-slider-focus'));
      expect(tester.widget<TvFocusable>(slider).focusNode!.hasFocus, isTrue);
      final scoreCard = find.byKey(
        const ValueKey('anime-tracker-score-surface'),
      );
      expect(
        tester.getRect(identity).bottom,
        lessThan(tester.getRect(scoreCard).top),
      );
      expect(
        tester.getRect(scoreCard).top,
        lessThan(tester.getRect(find.text('Watch status')).top),
      );
      if (size.width >= 960) {
        expect(
          tester.getRect(identity).left,
          greaterThan(
            tester
                .getRect(
                  find.text(
                    capture ? 'My Hero Academia Season 3' : 'Test anime',
                  ),
                )
                .right,
          ),
        );
      }
      expect(
        tester.getRect(find.text('AniListUser')).top,
        greaterThanOrEqualTo(tester.getRect(find.text('AniList')).bottom),
      );
      expect(
        find.descendant(
          of: scoreCard,
          matching: find.byKey(const ValueKey('anime-score-slider-focus')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: scoreCard, matching: find.text('7 / 10')),
        findsOneWidget,
      );
      if (capture) {
        await expectLater(
          find.byKey(const ValueKey('tracker-editor-qa')),
          matchesGoldenFile(
            '../build/qa/tracker-editor-watching-focus-${size.width.toInt()}.png',
          ),
        );
      }
      await _adjustScore(tester);
      expect(find.text('8 / 10'), findsOneWidget);
      final save = find.byKey(const ValueKey('anime-tracker-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repos[TrackingProvider.anilist]!.writes, ['score:8.0']);
      final mal = find.byKey(const ValueKey('anime-tracker-myanimelist'));
      await tester.ensureVisible(account);
      await tester.tap(account);
      await tester.pumpAndSettle();
      await tester.ensureVisible(mal);
      await tester.tap(mal);
      await tester.pumpAndSettle();
      expect(find.text('9 / 10'), findsOneWidget);
      expect(find.text('MALUser'), findsOneWidget);
      expect(tester.widget<TvFocusable>(save).enabled, isFalse);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AnimeTrackingEditorDialog), findsNothing);
    });
  }

  testWidgets('remote traversal never changes scores until Select', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = EditorTestRepository();
    await _openEditor(tester, {TrackingProvider.anilist: repo});
    final increase = find.byKey(const ValueKey('anime-score-slider-focus'));
    await tester.ensureVisible(increase);
    final focusNode = tester.widget<TvFocusable>(increase).focusNode!;
    focusNode.requestFocus();
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('7 / 10'), findsOneWidget);
    focusNode.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('7 / 10'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('8 / 10'), findsOneWidget);
    expect(repo.writes, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AnimeTrackingEditorDialog), findsOneWidget);
    expect(find.text('Select to adjust'), findsOneWidget);
    final save = find.byKey(const ValueKey('anime-tracker-save'));
    tester
        .widget<FocusableActionDetector>(
          find.descendant(
            of: save,
            matching: find.byType(FocusableActionDetector),
          ),
        )
        .focusNode!
        .requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(repo.writes, ['score:8.0']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Clear only removes rating; uncertain save requires Reload', (
    tester,
  ) async {
    final repo = EditorTestRepository()..failScoreAfterWrite = true;
    await _openEditor(tester, {TrackingProvider.anilist: repo});
    final clear = find.byKey(const ValueKey('anime-score-clear'));
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pump();
    expect(find.text('Not rated'), findsOneWidget);
    final save = find.byKey(const ValueKey('anime-tracker-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.writes, ['score:null']);
    expect(repo.status, TrackingListStatus.watching);
    expect(tester.widget<TvFocusable>(save).enabled, isFalse);
    expect(
      find.textContaining('Some changes may already be saved.'),
      findsOneWidget,
    );
    repo.failScoreAfterWrite = false;
    await tester.ensureVisible(find.text('Reload'));
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.text('Not rated'), findsOneWidget);
    expect(repo.writes, ['score:null']);
    expect(find.text('Watching'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'account dropdown supports every tracker and Back restores focus',
    (tester) async {
      await _openEditor(
        tester,
        {
          for (final provider in TrackingProvider.values)
            provider: EditorTestRepository(),
        },
        tokens: EditorTestTokens(providers: TrackingProvider.values.toSet()),
      );
      final selector = find.byKey(
        const ValueKey('anime-tracker-account-selector'),
      );
      for (final provider in TrackingProvider.values) {
        await tester.ensureVisible(selector);
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(ValueKey('anime-tracker-${provider.slug}')),
        );
        await tester.tap(
          find.byKey(ValueKey('anime-tracker-${provider.slug}')),
        );
        await tester.pumpAndSettle();
        expect(find.text('${provider.displayName}User'), findsOneWidget);
        expect(
          tester.widget<NetworkArtwork>(find.byType(NetworkArtwork)).url,
          'https://example.com/${provider.slug}-avatar.png',
        );
        expect(find.byType(TrackingServiceIcon), findsNothing);
      }
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('anime-tracker-account-options')),
        findsNothing,
      );
      expect(find.byType(AnimeTrackingEditorDialog), findsOneWidget);
      expect(
        tester
            .widget<FocusableActionDetector>(
              find.descendant(
                of: selector,
                matching: find.byType(FocusableActionDetector),
              ),
            )
            .focusNode!
            .hasFocus,
        isTrue,
      );
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('anime-tracker-account-options')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tracking editor never inserts a disabled blur filter either', (
    tester,
  ) async {
    await _openEditor(tester, {
      TrackingProvider.anilist: EditorTestRepository(),
    }, blurEnabled: false);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets(
    'short TV shows rating/status choices and a static aligned identity',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _openEditor(tester, {
        TrackingProvider.anilist: EditorTestRepository(),
      }, includeAllStatuses: true);
      final body = tester.getRect(find.byType(SingleChildScrollView));
      expect(
        tester
            .getRect(find.byKey(const ValueKey('anime-tracker-status-onHold')))
            .bottom,
        lessThanOrEqualTo(body.bottom),
      );
      // Wider fonts/localized footer actions may wrap. The reading note can
      // scroll, but the score and all status choices stay visible on short TVs.
      await tester.ensureVisible(
        find.text('Score changes keep your watched episode progress.'),
      );
      await tester.pumpAndSettle();
      final avatar = find.byKey(const ValueKey('anime-tracker-avatar-anilist'));
      expect(
        tester.getRect(avatar).left,
        lessThan(tester.getRect(find.text('AniList')).left),
      );
      expect(
        tester.getRect(avatar).center.dy,
        closeTo(
          tester
              .getRect(
                find.byKey(const ValueKey('anime-tracker-account-identity')),
              )
              .center
              .dy,
          .01,
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'custom theme and outside focus leave control interiors unchanged',
    (tester) async {
      final palette = AppThemePalette.fromSeeds(
        background: Colors.black,
        surface: const Color(0xff131c22),
        accent: const Color(0xff33ccee),
        primaryText: Colors.white,
        mutedText: const Color(0xffb0c0c8),
      );
      await _openEditor(tester, {
        TrackingProvider.anilist: EditorTestRepository(),
      }, themeOverride: AppTheme.darkFor(palette));
      final slider = find.byKey(const ValueKey('anime-score-slider-focus'));
      BoxDecoration surface(Finder control) =>
          tester
                  .widget<Container>(
                    find.descendant(
                      of: control,
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is Container &&
                            widget.decoration is BoxDecoration &&
                            (widget.decoration! as BoxDecoration).color != null,
                      ),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      final before = surface(slider);
      expect(before.color, TetoBoxStyle.fill(palette));
      await _adjustScore(tester);
      expect(surface(slider), before);
      final save = find.byKey(const ValueKey('anime-tracker-save'));
      expect(surface(save).color, palette.accent);
      final saveBefore = surface(save);
      tester
          .widget<FocusableActionDetector>(
            find.descendant(
              of: save,
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      expect(surface(save), saveBefore);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(960, 540), const Size(400, 700)]) {
    testWidgets('large-text tracking controls remain reachable at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = EditorTestRepository();
      await _openEditor(
        tester,
        {TrackingProvider.anilist: repo},
        textScale: 1.4,
        includeAllStatuses: true,
      );
      for (final status in TrackingListStatus.values) {
        final button = find.byKey(
          ValueKey('anime-tracker-status-${status.name}'),
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
      }
      final save = find.byKey(const ValueKey('anime-tracker-save'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(repo.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'status icons and footer Close remain remote accessible without a header close',
    (tester) async {
      final repo = EditorTestRepository();
      await _openEditor(tester, {TrackingProvider.anilist: repo});
      for (final entry in {
        TrackingListStatus.watching: Icons.play_circle_outline_rounded,
        TrackingListStatus.planToWatch: Icons.schedule_rounded,
        TrackingListStatus.completed: Icons.check_circle_outline_rounded,
        TrackingListStatus.dropped: Icons.block_rounded,
        TrackingListStatus.onHold: Icons.pause_circle_outline_rounded,
      }.entries) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('anime-tracker-status-${entry.key.name}')),
            matching: find.byIcon(entry.value),
          ),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('anime-tracker-header-close')),
        findsNothing,
      );
      final close = find.byKey(const ValueKey('anime-tracker-button-Close'));
      await tester.ensureVisible(close);
      tester
          .widget<FocusableActionDetector>(
            find.descendant(
              of: close,
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.byType(AnimeTrackingEditorDialog), findsNothing);
      expect(repo.writes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(1920, 1080),
    const Size(1280, 720),
    const Size(960, 540),
    const Size(400, 700),
  ]) {
    for (final adjusting in [false, true]) {
      testWidgets(
        'Down from the score focuses Watching without choosing it at $size (adjusting: $adjusting)',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final repo = EditorTestRepository(
            status: TrackingListStatus.completed,
          );
          await _openEditor(tester, {TrackingProvider.anilist: repo});
          final score = find.byKey(const ValueKey('anime-score-slider-focus'));
          tester.widget<TvFocusable>(score).focusNode!.requestFocus();
          await tester.pumpAndSettle();
          if (adjusting) {
            await tester.sendKeyEvent(LogicalKeyboardKey.select);
            await tester.pumpAndSettle();
            expect(find.text('Left / right to adjust'), findsOneWidget);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          final watching = find.byKey(
            const ValueKey('anime-tracker-status-watching'),
          );
          final completed = find.byKey(
            const ValueKey('anime-tracker-status-completed'),
          );
          FocusNode node(Finder control) => tester
              .widget<FocusableActionDetector>(
                find.descendant(
                  of: control,
                  matching: find.byType(FocusableActionDetector),
                ),
              )
              .focusNode!;
          expect(node(watching).hasFocus, isTrue);
          expect(node(completed).hasFocus, isFalse);
          expect(watching.hitTestable(), findsOneWidget);
          expect(find.text('Select to adjust'), findsOneWidget);
          expect(
            tester
                .widget<TvFocusable>(
                  find.byKey(const ValueKey('anime-tracker-save')),
                )
                .enabled,
            isFalse,
          );
          expect(repo.status, TrackingListStatus.completed);
          expect(repo.score, 7);
          expect(repo.writes, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

Future<void> _adjustScore(WidgetTester tester) async {
  final slider = find.byKey(const ValueKey('anime-score-slider-focus'));
  await tester.ensureVisible(slider);
  tester.widget<TvFocusable>(slider).focusNode!.requestFocus();
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.select);
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
  await tester.sendKeyEvent(LogicalKeyboardKey.select);
  await tester.pumpAndSettle();
}

class _RateLimitedEditorRepository extends EditorTestRepository {
  var reads = 0;
  var limited = true;

  @override
  Future<AnimeTrackingEditorState> readAnimeEditor(TrackingMediaIds ids) async {
    reads++;
    if (limited) {
      final request = RequestOptions(path: 'https://graphql.anilist.co');
      throw DioException(
        requestOptions: request,
        response: Response<void>(
          requestOptions: request,
          statusCode: 429,
          headers: Headers.fromMap({
            'retry-after': ['7'],
          }),
        ),
        type: DioExceptionType.badResponse,
      );
    }
    return super.readAnimeEditor(ids);
  }
}

Future<void> _openEditor(
  WidgetTester tester,
  Map<TrackingProvider, EditorTestRepository> repos, {
  bool capture = false,
  bool blurEnabled = true,
  bool includeAllStatuses = false,
  ThemeData? themeOverride,
  EditorTestTokens? tokens,
  double textScale = 1,
}) async {
  final service = AnimeTrackingEditorService(
    tokens: tokens ?? EditorTestTokens(),
    factory: (provider, _) => repos[provider] ?? EditorTestRepository(),
    loadProfile: (provider, _) async => TrackingAccountProfile(
      provider: provider,
      username: '${provider.displayName}User',
      avatarUrl: 'https://example.com/${provider.slug}-avatar.png',
    ),
  );
  final theme = themeOverride ?? AppTheme.dark;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        animeTrackingEditorServiceProvider.overrideWithValue(service),
      ],
      child: RepaintBoundary(
        key: const ValueKey('tracker-editor-qa'),
        child: TetoBlurScope(
          enabled: blurEnabled,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            theme: capture
                ? theme.copyWith(
                    textTheme: theme.textTheme.apply(
                      fontFamily: 'TetoEditorQA',
                    ),
                  )
                : theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  child: const Text('Open'),
                  onPressed: () => showAnimeTrackingEditor(
                    context: context,
                    title: capture ? 'My Hero Academia Season 3' : 'Test anime',
                    scoreFirst: true,
                    onAllStatuses: capture || includeAllStatuses ? () {} : null,
                    ids: const TrackingMediaIds(anilistId: 101, malId: 202),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}
