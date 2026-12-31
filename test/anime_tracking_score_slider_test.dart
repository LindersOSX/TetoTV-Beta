import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_score_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final scale in [
    for (final format in [
      'POINT_100',
      'POINT_10_DECIMAL',
      'POINT_10',
      'POINT_5',
      'POINT_3',
    ])
      AnimeScoreScale.anilist(format),
    AnimeScoreScale.kitsu,
  ]) {
    testWidgets('progress slider preserves native steps: ${scale.label}', (
      tester,
    ) async {
      final changes = <double>[];
      final draft = await _pump(tester, scale, changes);
      _focus(tester).requestFocus();
      await tester.pumpAndSettle();
      expect(draft.value, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(draft.value, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(draft.value, scale.minimum);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(draft.value, scale.adjacent(scale.minimum, 1));
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(slider.max);
      await tester.pump();
      expect(draft.value, scale.maximum);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(draft.value, scale.maximum);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(draft.value, scale.adjacent(scale.maximum, -1));
      for (final value in changes) {
        scale.validate(value);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pointer dragging works without entering remote edit mode', (
    tester,
  ) async {
    final changes = <double>[];
    final draft = await _pump(tester, AnimeScoreScale.kitsu, changes);
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(draft.value, isNotNull);
    AnimeScoreScale.kitsu.validate(draft.value);
    expect(find.text('Select to adjust'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'read-only slider blocks pointer, remote and accessibility changes',
    (tester) async {
      final changes = <double>[];
      final draft = await _pump(
        tester,
        AnimeScoreScale.ten,
        changes,
        enabled: false,
      );
      _focus(tester).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.tap(find.byType(Slider));
      await tester.pumpAndSettle();
      expect(draft.value, isNull);
      expect(changes, isEmpty);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      final semantics = tester.widget<Semantics>(
        find
            .ancestor(
              of: find.byType(TvFocusable),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(semantics.properties.onIncrease, isNull);
      expect(semantics.properties.onDecrease, isNull);
    },
  );

  testWidgets('Up/Down leave adjustment mode without modifying the draft', (
    tester,
  ) async {
    final changes = <double>[];
    final draft = await _pump(tester, AnimeScoreScale.ten, changes);
    _focus(tester).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(draft.value, isNull);
    expect(find.text('Select to adjust'), findsOneWidget);
    expect(changes, isEmpty);
  });
}

FocusNode _focus(WidgetTester tester) => tester
    .widget<TvFocusable>(find.byKey(const ValueKey('anime-score-slider-focus')))
    .focusNode!;

Future<ValueNotifier<double?>> _pump(
  WidgetTester tester,
  AnimeScoreScale scale,
  List<double> changes, {
  bool enabled = true,
}) async {
  final draft = ValueNotifier<double?>(null);
  addTearDown(draft.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 500,
            child: ValueListenableBuilder<double?>(
              valueListenable: draft,
              builder: (_, value, _) => AnimeTrackingScoreSlider(
                scale: scale,
                value: value,
                enabled: enabled,
                onChanged: (next) {
                  changes.add(next);
                  draft.value = next;
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return draft;
}
