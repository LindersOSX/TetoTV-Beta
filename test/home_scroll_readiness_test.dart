import 'dart:ui' show SemanticsAction;

import 'package:anime_tv/core/layout/scroll_readiness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('reported ClampingScrollPhysics crash is blocked before layout', (
    tester,
  ) async {
    final controller = ScrollController();
    final position = ScrollPositionWithSingleContext(
      physics: const ClampingScrollPhysics(),
      context: _ScrollContext(),
      keepScrollOffset: false,
    );
    controller.attach(position);
    expect(controller.hasClients, isTrue);
    expect(position.hasPixels, isTrue);
    expect(position.hasContentDimensions, isFalse);
    // This is the stack in both reports: attachment alone is not sufficient.
    expect(() => controller.jumpTo(0), throwsA(isA<TypeError>()));
    expect(scrollControllerIsReady(controller), isFalse);

    position.applyViewportDimension(600);
    expect(scrollControllerIsReady(controller), isFalse);
    position.applyContentDimensions(0, 1500);
    expect(scrollControllerIsReady(controller), isTrue);
    controller.jumpTo(0);
    expect(controller.offset, 0);
    await tester.pump();
    controller.detach(position);
    position.dispose();
    controller.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('reattaching Home never reads an ambiguous scroll position', (
    tester,
  ) async {
    final controller = ScrollController();
    final positions = List.generate(
      2,
      (_) => ScrollPositionWithSingleContext(
        physics: const ClampingScrollPhysics(),
        context: _ScrollContext(),
        keepScrollOffset: false,
      ),
    );
    for (final position in positions) {
      position.applyViewportDimension(600);
      position.applyContentDimensions(0, 1500);
      controller.attach(position);
    }
    expect(scrollControllerIsReady(controller), isFalse);
    controller.detach(positions.last);
    expect(scrollControllerIsReady(controller), isTrue);
    await tester.pump();
    controller.detach(positions.first);
    for (final position in positions) {
      position.dispose();
    }
    controller.dispose();
  });

  testWidgets(
    'Home must not jump an attached position before scroll extents exist',
    (tester) async {
      late ScrollController controller;
      bool? readyAtAttach;
      controller = ScrollController(
        onAttach: (_) {
          readyAtAttach = scrollControllerIsReady(controller);
          if (scrollControllerIsReady(controller)) controller.jumpTo(0);
        },
      );
      addTearDown(controller.dispose);
      expect(scrollControllerIsReady(controller), isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: controller,
            children: const [SizedBox(height: 2000)],
          ),
        ),
      );
      expect(readyAtAttach, isFalse);
      expect(scrollControllerIsReady(controller), isTrue);
      controller.jumpTo(150);
      await tester.pump();
      expect(controller.offset, 150);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(scrollControllerIsReady(controller), isFalse);
    },
  );
}

class _ScrollContext extends Fake implements ScrollContext {
  @override
  BuildContext? get notificationContext => null;
  @override
  AxisDirection get axisDirection => AxisDirection.down;
  @override
  double get devicePixelRatio => 1;
  @override
  void setIgnorePointer(bool value) {}
  @override
  void setCanDrag(bool value) {}
  @override
  void setSemanticsActions(Set<SemanticsAction> actions) {}
  @override
  void saveOffset(double offset) {}
}
