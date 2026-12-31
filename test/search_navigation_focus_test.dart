import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/anime_audio_availability_provider.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/presentation/search_screen.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final builtIn in [false, true]) {
    testWidgets(
      'Search keeps its highlight after rotation and input rebuilds, built-in=$builtIn',
      (tester) async {
        await _pump(tester, builtIn: builtIn, size: const Size(360, 740));
        await _selectSearch(tester);
        tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.text =
            'kept query';
        tester.view.physicalSize = const Size(960, 540);
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: builtIn);
        final controller =
            ProviderScope.containerOf(
                  tester.element(find.byType(TvTextInput)),
                  listen: false,
                ).read(settingsPreferencesProvider.notifier)
                as _Settings;
        controller.changeKeyboard(!builtIn);
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: !builtIn);
        expect(
          tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.text,
          'kept query',
        );
        expect(find.byType(TvKeyboardDialog), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'mouse Search click leaves the bar highlighted, built-in=$builtIn',
      (tester) async {
        await _pump(tester, builtIn: builtIn);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final button = find.byKey(const ValueKey('main-nav-search'));
        await mouse.moveTo(tester.getCenter(button));
        await tester.pumpAndSettle();
        await mouse.down(tester.getCenter(button));
        await mouse.up();
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: builtIn);
        expect(find.byType(TvKeyboardDialog), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    for (final size in [
      const Size(1280, 720),
      const Size(360, 740),
      const Size(960, 540),
    ]) {
      testWidgets(
        'Search selection highlights input at $size, built-in=$builtIn',
        (tester) async {
          final router = await _pump(tester, builtIn: builtIn, size: size);
          for (var attempt = 0; attempt < 3; attempt++) {
            await _selectSearch(tester, remote: attempt.isOdd);
            expect(find.byType(SearchScreen), findsOneWidget);
            _expectInputHighlight(tester, builtIn: builtIn);
            expect(
              find
                  .byType(EditableText)
                  .evaluate()
                  .any(
                    (element) => (element.widget as EditableText).showCursor,
                  ),
              isFalse,
            );
            expect(find.byType(TvKeyboardDialog), findsNothing);
            // Selecting the active destination also returns from another control.
            tester
                .widget<TvFocusable>(
                  find.ancestor(
                    of: find.byIcon(Icons.mic_rounded),
                    matching: find.byType(TvFocusable),
                  ),
                )
                .focusNode!
                .requestFocus();
            await tester.pump();
            await _selectSearch(tester, remote: attempt.isEven);
            _expectInputHighlight(tester, builtIn: builtIn);
            router.go('/');
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }

    testWidgets(
      'lost route focus recovers to Search without a keyboard, built-in=$builtIn',
      (tester) async {
        final router = await _pump(tester, builtIn: builtIn);
        await _selectSearch(tester);
        final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
        // Focus can fall back to a page scope while route/input subtrees change.
        input.focusNode!.unfocus(disposition: UnfocusDisposition.scope);
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: builtIn);
        expect(find.byType(TvKeyboardDialog), findsNothing);

        router.push('/other');
        await tester.pumpAndSettle();
        expect(find.text('Other page'), findsOneWidget);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'other-action');
        // An offstage Search must not reclaim focus, even if another page loses it.
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        expect(input.focusNode!.hasFocus, isFalse);
        router.pop();
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: builtIn);

        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(TvTextInput)),
            builder: (_) => const AlertDialog(title: Text('Search dialog')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Search dialog'), findsOneWidget);
        expect(input.focusNode!.hasFocus, isFalse);
        router.pop();
        await tester.pumpAndSettle();
        _expectInputHighlight(tester, builtIn: builtIn);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('selecting Search cancels a pending result-focus handoff', (
    tester,
  ) async {
    final client = _DeferredSearchClient();
    await _pump(tester, builtIn: false, client: client);
    await _selectSearch(tester);
    final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
    input.controller.text = 'steins';
    input.onSubmitted!('steins');
    await tester.pump();
    await _selectSearch(tester, remote: true);
    _expectInputHighlight(tester, builtIn: false);
    client.result.complete(const [
      AnimeSummary(
        id: 1,
        title: 'Steins;Gate',
        description: '',
        episodes: 24,
        score: null,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Steins;Gate'), findsOneWidget);
    _expectInputHighlight(tester, builtIn: false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a completed background search cannot take focus from another page',
    (tester) async {
      final client = _DeferredSearchClient();
      final router = await _pump(tester, builtIn: false, client: client);
      await _selectSearch(tester);
      final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
      input.onSubmitted!('steins');
      await tester.pump();
      router.push('/other');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      client.result.complete(const [
        AnimeSummary(
          id: 1,
          title: 'Steins;Gate',
          description: '',
          episodes: 24,
          score: null,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'other-action');
      expect(input.focusNode!.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  required bool builtIn,
  Size size = const Size(1280, 720),
  AniListCatalogClient? client,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final otherFocus = FocusNode(debugLabel: 'other-action');
  addTearDown(otherFocus.dispose);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _EntryPage()),
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(
        path: '/other',
        builder: (_, _) => Scaffold(
          body: TextButton(
            focusNode: otherFocus,
            autofocus: true,
            onPressed: () {},
            child: const Text('Other page'),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isTelevisionProvider.overrideWithValue(size.width == 1280),
        settingsPreferencesProvider.overrideWith((_) => _Settings(builtIn)),
        animeDubCatalogProvider.overrideWith((_) async => null),
        if (client != null) catalogClientProvider.overrideWithValue(client),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark,
        routerConfig: router,
        builder: (_, child) => TvShortcuts(child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _selectSearch(WidgetTester tester, {bool remote = false}) async {
  final button = find.byKey(const ValueKey('main-nav-search'));
  await tester.ensureVisible(button);
  if (remote) {
    tester
        .widget<FocusableActionDetector>(
          find
              .descendant(
                of: button,
                matching: find.byType(FocusableActionDetector),
              )
              .first,
        )
        .focusNode!
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  } else {
    await tester.tap(button);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 100));
}

void _expectInputHighlight(WidgetTester tester, {required bool builtIn}) {
  final input = find.byType(TvTextInput);
  expect(tester.widget<TvTextInput>(input).focusNode!.hasPrimaryFocus, isTrue);
  if (builtIn) {
    final outlines = tester.widgetList<AnimatedContainer>(
      find.descendant(of: input, matching: find.byType(AnimatedContainer)),
    );
    expect(
      outlines.any((widget) {
        final border = (widget.foregroundDecoration as BoxDecoration?)?.border;
        return border is Border &&
            border.top.color == AppThemePalette.defaults.focusRing;
      }),
      isTrue,
    );
  } else {
    expect(
      tester
          .widget<InputDecorator>(
            find.descendant(of: input, matching: find.byType(InputDecorator)),
          )
          .isFocused,
      isTrue,
    );
  }
}

class _EntryPage extends StatefulWidget {
  const _EntryPage();
  @override
  State<_EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<_EntryPage> {
  final _content = FocusNode(debugLabel: 'entry-content');
  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TetoTopLevelShell(
    preferences: const SettingsPreferences(loaded: true),
    activeDestination: TopNavigationDestination.home,
    firstContentFocusNode: _content,
    builder: (_, _) => Center(
      child: TextButton(
        autofocus: true,
        focusNode: _content,
        onPressed: () {},
        child: const Text('Entry page'),
      ),
    ),
  );
}

class _Settings extends SettingsPreferencesController {
  _Settings(bool builtIn) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(loaded: true, useBuiltInKeyboard: builtIn);
  }
  void changeKeyboard(bool builtIn) {
    state = state.copyWith(useBuiltInKeyboard: builtIn);
  }

  @override
  Future<void> load() async {}
}

class _DeferredSearchClient extends AniListCatalogClient {
  _DeferredSearchClient()
    : super(dio: Dio(BaseOptions(baseUrl: 'https://example.invalid')));
  final result = Completer<List<AnimeSummary>>();
  @override
  Future<List<AnimeSummary>> search(String term, {int page = 1}) =>
      result.future;
}
