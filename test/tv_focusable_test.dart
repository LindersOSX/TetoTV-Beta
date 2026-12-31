import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/interaction_sound_scope.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a control attached to an already-focused input keeps its ring', (
    tester,
  ) async {
    final focus = FocusNode();
    final useButton = ValueNotifier(false);
    addTearDown(focus.dispose);
    addTearDown(useButton.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: useButton,
              builder: (_, button, _) => button
                  ? TvFocusable(
                      focusNode: focus,
                      onPressed: () {},
                      child: const SizedBox(width: 240, height: 52),
                    )
                  : TextField(
                      focusNode: focus,
                      autofocus: true,
                      readOnly: true,
                    ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(focus.hasPrimaryFocus, isTrue);
    useButton.value = true;
    await tester.pumpAndSettle();
    expect(focus.hasPrimaryFocus, isTrue);
    final outline =
        tester
                .widget<AnimatedContainer>(
                  find.descendant(
                    of: find.byType(TvFocusable),
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .foregroundDecoration!
            as BoxDecoration;
    expect(outline.border!.top.color, AppColors.focusRing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus ring uses bright Teto red with dark contrast keylines', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () {},
            child: const ColoredBox(
              color: Color(0xFFE52B50),
              child: SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final animated = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final decoration = animated.decoration! as BoxDecoration;
    final foreground = animated.foregroundDecoration! as BoxDecoration;
    expect(foreground.border!.top.color, AppColors.focusRing);
    expect(foreground.border!.top.strokeAlign, BorderSide.strokeAlignInside);
    expect(foreground.color, Colors.transparent);
    expect(decoration.boxShadow, hasLength(2));
    expect(decoration.boxShadow!.last.color, AppColors.focusGlow);
    expect(
      decoration.boxShadow!.map((shadow) => shadow.color),
      isNot(contains(Colors.white)),
    );
  });

  testWidgets('pressing a TV control keeps its interior unchanged', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () {},
            child: const SizedBox(width: 120, height: 60),
          ),
        ),
      ),
    );
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(TvFocusable)),
    );
    await tester.pump();
    final foreground =
        tester
                .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                .foregroundDecoration!
            as BoxDecoration;
    expect(foreground.color, Colors.transparent);
    expect(foreground.border!.top.color, AppColors.focusRing);
    await gesture.up();
  });

  testWidgets('artwork focus stays outside without obscuring image edges', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            showFocusContrastKeyline: false,
            focusRingOutside: true,
            onPressed: () {},
            child: const SizedBox(width: 52, height: 52),
          ),
        ),
      ),
    );
    await tester.pump();

    final animated = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final decoration = animated.decoration! as BoxDecoration;
    final foreground = animated.foregroundDecoration! as BoxDecoration;
    expect(decoration.boxShadow, hasLength(1));
    expect(decoration.boxShadow!.single.color, AppColors.focusGlow);
    expect(foreground.border!.top.color, AppColors.focusRing);
    expect(foreground.border!.top.strokeAlign, BorderSide.strokeAlignOutside);
    expect(foreground.border!.dimensions, EdgeInsets.zero);
    expect(tester.getSize(find.byType(TvFocusable)), const Size(52, 52));
    expect(
      tester.getRect(find.byType(TvFocusable)).width,
      greaterThanOrEqualTo(52),
    );
    final darkKeylines = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(TvFocusable),
            matching: find.byType(DecoratedBox),
          ),
        )
        .where((box) {
          final boxDecoration = box.decoration;
          return boxDecoration is BoxDecoration &&
              boxDecoration.border?.top.color == AppColors.focusInnerKeyline;
        });
    expect(darkKeylines, isEmpty);
  });

  testWidgets(
    'disabled TV control stays focusable without actions or click feedback',
    (tester) async {
      final platformCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add(call);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvFocusable(
              autofocus: true,
              enabled: false,
              onPressed: () => calls++,
              child: const SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      );
      await tester.pump();
      platformCalls.clear();

      final semantics = tester.widget<Semantics>(
        find
            .descendant(
              of: find.byType(TvFocusable),
              matching: find.byType(Semantics),
            )
            .first,
      );
      final gesture = tester.widget<GestureDetector>(
        find.descendant(
          of: find.byType(TvFocusable),
          matching: find.byType(GestureDetector),
        ),
      );
      expect(semantics.properties.enabled, isFalse);
      expect(gesture.onTap, isNull);
      expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(calls, 0);
      expect(
        platformCalls.where((call) => call.method == 'SystemSound.play'),
        isEmpty,
      );
    },
  );

  testWidgets('mouse hover receives the same Teto-red focus treatment', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TvFocusable(
              onPressed: () {},
              child: const SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    tester
        .widget<FocusableActionDetector>(find.byType(FocusableActionDetector))
        .onShowHoverHighlight!(true);
    await tester.pumpAndSettle();

    final animated = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final foreground = animated.foregroundDecoration! as BoxDecoration;
    expect(foreground.border!.top.color, AppColors.focusRing);
  });

  testWidgets('touch press keeps activation and uses an outer red ring', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TvFocusable(
              onPressed: () => calls++,
              child: const SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      ),
    );

    final touch = await tester.startGesture(
      tester.getCenter(find.byType(TvFocusable)),
    );
    await tester.pump();
    final pressed = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final foreground = pressed.foregroundDecoration! as BoxDecoration;
    expect(foreground.border!.top.color, AppColors.focusRing);
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      .985,
    );
    expect(foreground.color, Colors.transparent);

    await touch.up();
    await tester.pump();
    expect(calls, 1);
  });

  testWidgets('remote focus clears a stationary pointer hover highlight', (
    tester,
  ) async {
    final header = FocusNode(debugLabel: 'section.header');
    final control = FocusNode(debugLabel: 'section.control');
    addTearDown(header.dispose);
    addTearDown(control.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Scaffold(
            body: Column(
              children: [
                TvFocusable(
                  key: const ValueKey('header'),
                  focusNode: header,
                  onPressed: () {},
                  child: const SizedBox(width: 200, height: 60),
                ),
                TvFocusable(
                  key: const ValueKey('control'),
                  focusNode: control,
                  onPressed: () {},
                  child: const SizedBox(width: 200, height: 60),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final headerDetector = tester.widget<FocusableActionDetector>(
      find.descendant(
        of: find.byKey(const ValueKey('header')),
        matching: find.byType(FocusableActionDetector),
      ),
    );
    Color ring(String key) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: find.byKey(ValueKey(key)),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .foregroundDecoration!
                as BoxDecoration)
            .border!
            .top
            .color;

    headerDetector.onShowHoverHighlight!(true);
    await tester.pumpAndSettle();
    expect(header.hasPrimaryFocus, isTrue);
    expect(ring('header'), AppColors.focusRing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(control.hasPrimaryFocus, isTrue);
    expect(ring('header'), Colors.transparent);
    expect(ring('control'), AppColors.focusRing);
    // Moving the pointer back still selects the header normally.
    headerDetector.onShowHoverHighlight!(false);
    headerDetector.onShowHoverHighlight!(true);
    await tester.pumpAndSettle();
    expect(header.hasPrimaryFocus, isTrue);
    expect(ring('control'), Colors.transparent);
  });

  testWidgets('remote press is distinct from focused idle state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () {},
            onLongPress: () {},
            child: const SizedBox(width: 100, height: 60),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      greaterThan(1),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      .985,
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      greaterThan(1),
    );
  });

  testWidgets(
    'press-only remote controls show feedback without delaying action',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: TvFocusable(
              autofocus: true,
              onPressed: () => calls++,
              child: const SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        .985,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        greaterThan(1),
      );
      expect(calls, 1);
    },
  );

  test('shared Material controls use neutral cards and accent focus', () {
    final style = AppTheme.dark.outlinedButtonTheme.style!;
    final fill = TetoBoxStyle.fill(AppThemePalette.defaults);
    expect(style.backgroundColor!.resolve({}), fill);
    expect(style.backgroundColor!.resolve({WidgetState.hovered}), fill);
    expect(
      style.side!.resolve({WidgetState.focused})!.color,
      AppThemePalette.defaults.accentBright,
    );
  });

  testWidgets('TV activation plays the platform click sound', (tester) async {
    final platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () {},
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();

    expect(
      platformCalls,
      contains(
        isA<MethodCall>()
            .having((call) => call.method, 'method', 'SystemSound.play')
            .having((call) => call.arguments, 'sound', 'SystemSoundType.click'),
      ),
    );
  });

  testWidgets('D-pad hold invokes the secondary TV action only', (
    tester,
  ) async {
    var primaryCalls = 0;
    var secondaryCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () => primaryCalls++,
            onLongPress: () => secondaryCalls++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    expect(primaryCalls, 0);
    expect(secondaryCalls, 0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));

    expect(primaryCalls, 0);
    expect(secondaryCalls, 1);
  });

  testWidgets('short D-pad select keeps the primary TV action', (tester) async {
    var primaryCalls = 0;
    var secondaryCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () => primaryCalls++,
            onLongPress: () => secondaryCalls++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 179));
    expect(primaryCalls, 0);
    expect(secondaryCalls, 0);
    await tester.pump(const Duration(milliseconds: 1));

    expect(primaryCalls, 1);
    expect(secondaryCalls, 0);
  });

  testWidgets('held Select still activates a press-only control once', (
    tester,
  ) async {
    var primaryCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () => primaryCalls++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();

    expect(primaryCalls, 1);
  });

  testWidgets('gamepad A hold invokes the secondary TV action', (tester) async {
    var primaryCalls = 0;
    var secondaryCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () => primaryCalls++,
            onLongPress: () => secondaryCalls++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.gameButtonA);
    await tester.pump(const Duration(milliseconds: 200));

    expect(primaryCalls, 0);
    expect(secondaryCalls, 1);
  });

  testWidgets('duplicate Chromecast key-down packets preserve a long press', (
    tester,
  ) async {
    var primaryCalls = 0;
    var secondaryCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvFocusable(
            autofocus: true,
            onPressed: () => primaryCalls++,
            onLongPress: () => secondaryCalls++,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.select,
      physicalKey: PhysicalKeyboardKey.select,
    );
    await tester.pump(const Duration(milliseconds: 350));
    HardwareKeyboard.instance.handleKeyEvent(
      const KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.select,
        logicalKey: LogicalKeyboardKey.select,
        timeStamp: Duration(milliseconds: 350),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.select,
      physicalKey: PhysicalKeyboardKey.select,
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(primaryCalls, 0);
    expect(secondaryCalls, 1);
  });

  testWidgets(
    'rapid Chromecast down-up pairs become one long press on final release',
    (tester) async {
      var primaryCalls = 0;
      var secondaryCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TvFocusable(
              autofocus: true,
              onPressed: () => primaryCalls++,
              onLongPress: () => secondaryCalls++,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      );
      await tester.pump();

      for (var packet = 0; packet < 5; packet++) {
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.select,
          physicalKey: PhysicalKeyboardKey.select,
        );
        await tester.pump(const Duration(milliseconds: 80));
        await tester.sendKeyUpEvent(
          LogicalKeyboardKey.select,
          physicalKey: PhysicalKeyboardKey.select,
        );
        expect(primaryCalls, 0);
        expect(secondaryCalls, 0);
        if (packet < 4) {
          await tester.pump(const Duration(milliseconds: 80));
          expect(primaryCalls, 0);
          expect(secondaryCalls, 0);
        }
      }

      await tester.pump(const Duration(milliseconds: 179));
      expect(primaryCalls, 0);
      expect(secondaryCalls, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(primaryCalls, 0);
      expect(secondaryCalls, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(primaryCalls, 0);
      expect(secondaryCalls, 1);
    },
  );

  testWidgets('held Select cannot activate a dialog action before release', (
    tester,
  ) async {
    var confirmed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TvFocusable(
              autofocus: true,
              onPressed: () {},
              onLongPress: () {
                showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Manage show'),
                    actions: [
                      TextButton(
                        autofocus: true,
                        onPressed: () {
                          confirmed = true;
                          Navigator.of(context).pop();
                        },
                        child: const Text('Confirm'),
                      ),
                    ],
                  ),
                );
              },
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Manage show'), findsNothing);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.text('Manage show'), findsOneWidget);
    expect(confirmed, isFalse);
  });

  testWidgets('D-pad scrolls a virtualized list when focus reaches its edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TvShortcuts(
          child: Scaffold(
            body: SizedBox(
              height: 180,
              child: ListView.builder(
                itemExtent: 90,
                itemCount: 30,
                itemBuilder: (context, index) => TvFocusable(
                  autofocus: index == 0,
                  onPressed: () {},
                  child: Text('Item $index'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var index = 0; index < 8; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'focusing an already visible control does not recenter the list',
    (tester) async {
      final first = FocusNode(debugLabel: 'visible.first');
      final second = FocusNode(debugLabel: 'visible.second');
      final controller = ScrollController();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: ListView(
                controller: controller,
                children: [
                  TvFocusable(
                    focusNode: first,
                    autofocus: true,
                    onPressed: () {},
                    child: const SizedBox(height: 50),
                  ),
                  const SizedBox(height: 155),
                  TvFocusable(
                    focusNode: second,
                    onPressed: () {},
                    child: const SizedBox(height: 50),
                  ),
                  const SizedBox(height: 300),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, 0);

      second.requestFocus();
      await tester.pumpAndSettle();

      expect(controller.offset, 0);
      expect(FocusManager.instance.primaryFocus, second);
    },
  );

  testWidgets('click sound toggle suppresses activation audio', (tester) async {
    final platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: InteractionSoundScope(
          navigationEnabled: true,
          clickEnabled: false,
          child: Scaffold(
            body: TvFocusable(
              autofocus: true,
              onPressed: () {},
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    platformCalls.clear();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();

    expect(
      platformCalls.where((call) => call.method == 'SystemSound.play'),
      isEmpty,
    );
  });

  testWidgets('navigation sound follows directional focus toggle', (
    tester,
  ) async {
    final platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    Widget app({required bool navigationEnabled}) => MaterialApp(
      home: InteractionSoundScope(
        navigationEnabled: navigationEnabled,
        clickEnabled: false,
        child: TvShortcuts(
          child: Scaffold(
            body: Row(
              children: [
                TvFocusable(
                  autofocus: true,
                  onPressed: () {},
                  child: const SizedBox(width: 100, height: 100),
                ),
                TvFocusable(
                  onPressed: () {},
                  child: const SizedBox(width: 100, height: 100),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(app(navigationEnabled: true));
    await tester.pumpAndSettle();
    platformCalls.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      platformCalls.where((call) => call.method == 'SystemSound.play'),
      isNotEmpty,
    );

    await tester.pumpWidget(app(navigationEnabled: false));
    await tester.pumpAndSettle();
    platformCalls.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      platformCalls.where((call) => call.method == 'SystemSound.play'),
      isEmpty,
    );
  });
}
