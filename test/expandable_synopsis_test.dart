import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/catalog/presentation/expandable_synopsis.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const capture = bool.fromEnvironment('TETOTV_SYNOPSIS_VISUAL_QA');
  setUpAll(() async {
    if (!capture) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'TetoSynopsisQA',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final size in const [Size(960, 540), Size(360, 640), Size(720, 360)]) {
    testWidgets(
      'reader is one bounded app panel without background blur at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final text = List.filled(
          100,
          'Read the full story at your own pace.',
        ).join(' ');
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: capture
                ? AppTheme.dark.copyWith(
                    textTheme: AppTheme.dark.textTheme.apply(
                      fontFamily: 'TetoSynopsisQA',
                    ),
                  )
                : AppTheme.dark,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  height: 160,
                  child: ExpandableSynopsis(text: text, maxLines: 3),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('synopsis-expand')));
        await tester.pumpAndSettle();
        final panel = find.byKey(const ValueKey('synopsis-reader-panel'));
        expect(panel, findsOneWidget);
        expect(
          find.byKey(const ValueKey('teto-modal-backdrop-blur')),
          findsNothing,
        );
        final reader = find.byKey(const ValueKey('synopsis-reader-scroll'));
        final rect = tester.getRect(reader);
        expect(rect.top, greaterThan(0));
        expect(rect.bottom, lessThan(size.height));
        // The header Back button retains the standard app focus decoration;
        // the reading area itself has no nested box or focus frame.
        expect(
          find.ancestor(of: reader, matching: find.byType(DecoratedBox)),
          findsNothing,
        );
        if (capture) {
          await expectLater(
            find.byType(Dialog),
            matchesGoldenFile(
              '../build/qa/synopsis-reader-${size.width.toInt()}x${size.height.toInt()}.png',
            ),
          );
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(
          tester.widget<SingleChildScrollView>(reader).controller!.offset,
          greaterThan(0),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(panel, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('paragraph gaps are compact without losing words or boundaries', () {
    expect(
      compactSynopsisParagraphs(
        '  Was it coincidence?\r\n\r\n  \r\n\u00a0\r\n Ichigo gained powers. \n\n\nNext paragraph.  ',
      ),
      'Was it coincidence?\nIchigo gained powers.\nNext paragraph.',
    );
  });

  Widget page(String text) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 350,
          height: 180,
          child: ExpandableSynopsis(text: text, maxLines: 3),
        ),
      ),
    ),
  );

  testWidgets('short descriptions have no expand arrow', (tester) async {
    await tester.pumpWidget(page('A short synopsis.'));
    expect(find.byKey(const ValueKey('synopsis-expand')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blank catalog paragraphs do not waste the preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      page('First paragraph.\n\n\n\n\nSecond paragraph.'),
    );
    expect(find.text('First paragraph.\nSecond paragraph.'), findsOneWidget);
    expect(find.byKey(const ValueKey('synopsis-expand')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual reader keeps all compacted paragraphs', (tester) async {
    final paragraphs = List.generate(
      30,
      (i) => 'Paragraph $i: the full story.',
    );
    final text = paragraphs.join('\n\n\n\n');
    final compact = paragraphs.join('\n');
    await tester.pumpWidget(page(text));
    await tester.tap(find.byKey(const ValueKey('synopsis-expand')));
    await tester.pumpAndSettle();
    final reader = find.byKey(const ValueKey('synopsis-reader-scroll'));
    expect(
      find.descendant(of: reader, matching: find.text(compact)),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(
      tester.widget<SingleChildScrollView>(reader).controller!.offset,
      greaterThan(0),
    );
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.7]) {
    testWidgets(
      'height-driven synopsis shows more complete lines at scale $scale',
      (tester) async {
        final text = List.filled(
          100,
          'A longer story to read at your own pace.',
        ).join(' ');
        Widget adaptivePage(double height) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                key: const ValueKey('synopsis-space'),
                width: 350,
                height: height,
                child: ExpandableSynopsis(
                  text: text,
                  style: const TextStyle(fontSize: 16, height: 1.48),
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(adaptivePage(180));
        final shorterLines = tester.widget<Text>(find.text(text)).maxLines!;
        await tester.pumpWidget(adaptivePage(320));
        final preview = tester.widget<Text>(find.text(text));
        expect(preview.maxLines, greaterThan(shorterLines));
        final space = tester.getRect(
          find.byKey(const ValueKey('synopsis-space')),
        );
        final arrow = find.byKey(const ValueKey('synopsis-expand'));
        expect(tester.getRect(arrow).bottom, closeTo(space.bottom, .01));
        expect(find.byType(SingleChildScrollView), findsNothing);
        await tester.tap(arrow);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('synopsis-reader-scroll')),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        final reader = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('synopsis-reader-scroll')),
        );
        expect(reader.controller!.offset, greaterThan(0));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('synopsis-reader-scroll')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('height-driven short synopsis needs no expand arrow', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 350,
            height: 180,
            child: ExpandableSynopsis(text: 'A short synopsis.'),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('synopsis-expand')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final singleLineAncestor in [false, true]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'fitting multi-line synopsis wraps at scale $scale with single-line ancestor $singleLineAncestor',
        (tester) async {
          const text =
              'After 18 years, we have the newest Dragon Ball story. '
              'The heroes face a new adventure together.';
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: DefaultTextStyle(
                  style: const TextStyle(fontSize: 16, height: 1.48),
                  maxLines: singleLineAncestor ? 1 : null,
                  softWrap: !singleLineAncestor,
                  overflow: TextOverflow.ellipsis,
                  child: const SizedBox(
                    width: 350,
                    height: 320,
                    child: ExpandableSynopsis(text: text),
                  ),
                ),
              ),
            ),
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.softWrap, isTrue);
          expect(paragraph.didExceedMaxLines, isFalse);
          final painter = TextPainter(
            text: paragraph.text,
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(scale),
          )..layout(maxWidth: 350);
          expect(painter.computeLineMetrics().length, greaterThan(1));
          expect(paragraph.size.height, closeTo(painter.height, .01));
          painter.dispose();
          expect(find.byKey(const ValueKey('synopsis-expand')), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('long descriptions stay still and open a manual reader', (
    tester,
  ) async {
    final text = List.filled(
      100,
      'A longer story to read at your own pace.',
    ).join(' ');
    await tester.pumpWidget(page(text));
    final arrow = find.byKey(const ValueKey('synopsis-expand'));
    expect(arrow, findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNothing);
    await tester.pump(const Duration(seconds: 15));
    expect(find.byType(SingleChildScrollView), findsNothing);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    final reader = find.byKey(const ValueKey('synopsis-reader-scroll'));
    final scroll = tester.widget<SingleChildScrollView>(reader).controller!;
    expect(scroll.offset, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
    for (var i = 0; i < 100; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    expect(scroll.offset, scroll.position.maxScrollExtent);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(scroll.offset, lessThan(scroll.position.maxScrollExtent));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(reader, findsNothing);
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
