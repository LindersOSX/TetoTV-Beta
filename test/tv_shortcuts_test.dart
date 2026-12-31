import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'new clipped focus candidates can finish layout before the next D-pad move',
    (tester) async {
      final showSecond = ValueNotifier(false);
      final first = FocusNode(debugLabel: 'clip.first');
      final second = FocusNode(debugLabel: 'clip.second');
      addTearDown(showSecond.dispose);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: TvShortcuts(
            child: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: showSecond,
                builder: (_, show, _) => Column(
                  children: [
                    Focus(
                      focusNode: first,
                      autofocus: true,
                      child: const SizedBox(width: 100, height: 50),
                    ),
                    if (show)
                      ClipOval(
                        child: Semantics(
                          button: true,
                          child: Focus(
                            focusNode: second,
                            child: const SizedBox(width: 100, height: 50),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      showSecond.value = true;
      await tester.pump(Duration.zero, EnginePhase.build);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      expect(tester.takeException(), isNull);
      // The partial test frame intentionally stopped before layout; schedule
      // its completion rather than relying on a scroll animation to do so.
      tester.binding.scheduleFrame();
      await tester.pumpAndSettle();
      expect(
        (second.context!.findRenderObject()! as RenderBox).hasSize,
        isTrue,
      );
      expect(second.rect.top, greaterThanOrEqualTo(first.rect.bottom));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, second);
      expect(tester.takeException(), isNull);
    },
  );
  for (final debugAssertion in [false, true]) {
    testWidgets(
      'D-pad safely defers ${debugAssertion ? 'debug' : 'release'} unlaid RenderBox without scrolling',
      (tester) async {
        final first = _UnlaidBoxFocusNode(debugAssertion: debugAssertion);
        final second = FocusNode(debugLabel: 'layout.second');
        final scroll = ScrollController();
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        addTearDown(scroll.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: TvShortcuts(
              child: Scaffold(
                body: SizedBox(
                  height: 180,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      children: [
                        Focus(
                          focusNode: first,
                          autofocus: true,
                          child: const SizedBox(width: 100, height: 50),
                        ),
                        const SizedBox(height: 500),
                        Focus(
                          focusNode: second,
                          child: const SizedBox(width: 100, height: 50),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(scroll.offset, 0);
        expect(FocusManager.instance.primaryFocus, first);
        first.layoutReady = true;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, second);
        expect(scroll.offset, greaterThan(0));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('unrelated traversal StateErrors are not hidden', (tester) async {
    final node = _UnexpectedStateFocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Focus(
            focusNode: node,
            autofocus: true,
            child: const SizedBox(width: 100, height: 50),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(
      tester.takeException(),
      isA<StateError>().having(
        (e) => e.message,
        'message',
        'Unexpected traversal failure',
      ),
    );
  });
  testWidgets('D-pad ignores a traversal race reported by a stale focus node', (
    tester,
  ) async {
    final node = _TraversalRaceFocusNode();
    addTearDown(node.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Focus(
            focusNode: node,
            autofocus: true,
            child: const SizedBox(width: 80, height: 40),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(FocusManager.instance.primaryFocus, node);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    expect(node.directionalAttempts, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finishing a D-pad scroll ignores a replaced focus tree', (
    tester,
  ) async {
    final node = FocusNode(debugLabel: 'replaced.focus');
    addTearDown(node.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Scaffold(
            body: SizedBox(
              height: 120,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Focus(
                      focusNode: node,
                      autofocus: true,
                      child: const SizedBox(width: 80, height: 40),
                    ),
                    const SizedBox(height: 600),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, node);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    // Reuse the node in a tree without TvShortcuts while the scroll animation
    // is still completing. The delayed retry must not call directional
    // traversal against the removed FocusTraversalGroup.
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Focus(focusNode: node, child: const SizedBox()),
      ),
    );
    node.requestFocus();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('D-pad preserves spatial columns in an irregular layout', (
    tester,
  ) async {
    final nodes = <int, FocusNode>{
      for (final id in [1, 2, 3, 5, 6, 7, 8, 9])
        id: FocusNode(debugLabel: 'spatial.$id'),
    };
    addTearDown(() {
      for (final node in nodes.values) {
        node.dispose();
      }
    });

    Widget control(int id, double left, double top) => Positioned(
      left: left,
      top: top,
      child: SizedBox(
        width: 70,
        height: 44,
        child: TvFocusable(
          focusNode: nodes[id],
          autofocus: id == 1,
          onPressed: () {},
          child: ColoredBox(
            color: Colors.black,
            child: Center(child: Text('$id')),
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Scaffold(
            body: Stack(
              children: [
                control(1, 10, 10),
                control(2, 100, 10),
                control(3, 190, 10),
                control(5, 360, 90),
                control(6, 360, 155),
                control(7, 10, 250),
                control(8, 100, 250),
                control(9, 190, 250),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.2');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.3');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.2');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.7');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.8');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.7');

    nodes[3]!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.9');

    nodes[5]!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.6');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'spatial.5');
  });
}

class _TraversalRaceFocusNode extends FocusNode {
  var directionalAttempts = 0;

  @override
  bool focusInDirection(TraversalDirection direction) {
    directionalAttempts += 1;
    throw FlutterError('FocusTraversalGroup was removed during traversal.');
  }
}

class _UnlaidBoxFocusNode extends FocusNode {
  _UnlaidBoxFocusNode({required this.debugAssertion});
  final bool debugAssertion;
  bool layoutReady = false;
  @override
  bool focusInDirection(TraversalDirection direction) {
    if (!layoutReady) {
      const message =
          'RenderBox was not laid out: RenderSemanticsAnnotations#fixture';
      if (debugAssertion) throw AssertionError(message);
      throw StateError(message);
    }
    return super.focusInDirection(direction);
  }
}

class _UnexpectedStateFocusNode extends FocusNode {
  @override
  bool focusInDirection(TraversalDirection direction) =>
      throw StateError('Unexpected traversal failure');
}
