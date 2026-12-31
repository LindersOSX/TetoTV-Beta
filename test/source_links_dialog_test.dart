import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/marketplace/presentation/source_links_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('repository input stays blank when switching content kind', (
    tester,
  ) async {
    await _pump(tester, manga: true);
    final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
    expect(input.controller.text, isEmpty);
    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(input.controller.text, isEmpty);
    await tester.tap(find.text('Web Streams'));
    await tester.pumpAndSettle();
    expect(input.controller.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final builtIn in [true, false]) {
    testWidgets(
      'URL input exits to all actions with ${builtIn ? 'app' : 'device'} keyboard',
      (tester) async {
        SourceLinksInput? result;
        await _pump(
          tester,
          builtIn: builtIn,
          onResult: (value) => result = value,
        );
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'source-links.input',
        );
        final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
        input.controller.text = 'https://example.com/index.json';
        for (final (key, target) in [
          (LogicalKeyboardKey.arrowDown, 'source-links.paste'),
          (LogicalKeyboardKey.arrowRight, 'source-links.cancel'),
          (LogicalKeyboardKey.arrowRight, 'source-links.add'),
          (LogicalKeyboardKey.arrowUp, 'source-links.input'),
          (LogicalKeyboardKey.arrowDown, 'source-links.paste'),
          (LogicalKeyboardKey.arrowRight, 'source-links.cancel'),
        ]) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(FocusManager.instance.primaryFocus?.debugLabel, target);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(result, isNull);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('grouped Aniyomi input returns chosen Manga kind and URL', (
    tester,
  ) async {
    SourceLinksInput? result;
    await _pump(tester, manga: true, onResult: (value) => result = value);
    final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
    input.controller.text = 'https://example.com/manga.json';
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'source-links.web-streams',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'source-links.input',
    );
    await tester.tap(find.text('ADD ALL'));
    await tester.pumpAndSettle();
    expect(result?.kind, AniyomiMediaKind.manga);
    expect(result?.text, 'https://example.com/manga.json');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Paste Links works without opening the keyboard or adding sources',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? {'text': 'https://example.com/catalog.json'}
            : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TvTextInput>(find.byType(TvTextInput)).controller.text,
        'https://example.com/catalog.json',
      );
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pump(
  WidgetTester tester, {
  bool builtIn = true,
  bool manga = false,
  ValueChanged<SourceLinksInput?>? onResult,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'input_use_built_in_keyboard': '$builtIn',
  });
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark,
        home: TvShortcuts(
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final result = await showSourceLinksDialog(
                    context,
                    title: 'Aniyomi repository',
                    instructions: 'Enter a catalog URL.',
                    inputLabel: 'Repository URL',
                    keyboardTitle: 'Repository URL',
                    chooseAniyomiKind: true,
                    mangaEnabled: manga,
                  );
                  onResult?.call(result);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}
