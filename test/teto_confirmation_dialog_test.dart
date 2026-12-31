import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/settings/presentation/advanced_diagnostics_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(1280, 720),
  ]) {
    testWidgets('long confirmation keeps actions visible at $size', (
      tester,
    ) async {
      bool? result;
      final warning = List.filled(
        12,
        'Your public IP address is visible to peers and trackers. '
        'Selected data may upload while you watch or download.',
      ).join('\n\n');
      await _open(
        tester,
        size,
        (context) => TetoConfirmationDialog(
          title: 'Enable direct peer torrents?',
          message: warning,
          cancelLabel: 'Keep off',
          confirmLabel: 'Enable direct peers',
          confirmIcon: Icons.public_rounded,
          cancelFocusLabel: 'test.cancel',
          confirmFocusLabel: 'test.confirm',
        ),
        onResult: (value) => result = value,
      );
      expect(result, isNull);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test.cancel');
      expect(tester.takeException(), isNull);
      final cancel = find.text('Keep off');
      final confirm = find.text('Enable direct peers');
      for (final action in [cancel, confirm]) {
        final rect = tester.getRect(action);
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      for (final action in tester.widgetList<TetoPanelButton>(
        find.byType(TetoPanelButton),
      )) {
        expect(
          tester.getSize(find.byWidget(action)).height,
          greaterThanOrEqualTo(52),
        );
      }
      if (size.width == 360 || size.width == 1280) {
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('confirmation-capture')),
          'confirmation-warning-${size.width.round()}',
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'teto-dialog.warning',
      );
      final warningPane = find.byKey(const ValueKey('teto-dialog-warning'));
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: warningPane, matching: find.byType(Scrollable)),
          )
          .position;
      expect(scroll.maxScrollExtent, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(scroll.pixels, greaterThan(0));
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test.cancel');
      final stacked =
          tester.getRect(confirm).top > tester.getRect(cancel).top + 4;
      await tester.sendKeyEvent(
        stacked ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowRight,
      );
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'test.confirm');
      expect(result, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('advanced review and its consent footer fit $size', (
      tester,
    ) async {
      bool? result;
      final report = List.generate(
        160,
        (index) => 'Redacted event $index',
      ).join('\n');
      await _open(
        tester,
        size,
        (_) => AdvancedDiagnosticsReview(report: report),
        onResult: (value) => result = value,
      );
      expect(result, isNull);
      expect(tester.takeException(), isNull);
      expect(
        tester
            .getSize(
              find.byKey(const ValueKey('advanced-diagnostics-report-text')),
            )
            .height,
        greaterThanOrEqualTo(48),
      );
      expect(find.text('Send report'), findsOneWidget);
      expect(tester.getRect(find.text('Cancel')).bottom, lessThan(size.height));
      expect(
        tester.getRect(find.text('Send report')).bottom,
        lessThan(size.height),
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'teto-dialog.action.0',
      );
      if (size.width == 360 || size.width == 1280) {
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('confirmation-capture')),
          'confirmation-review-${size.width.round()}',
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  }

  testWidgets('Back cancels and restores the launching control', (
    tester,
  ) async {
    final launchFocus = FocusNode(debugLabel: 'test.launch');
    addTearDown(launchFocus.dispose);
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              focusNode: launchFocus,
              autofocus: true,
              onPressed: () async {
                result = await showTetoDialog<bool>(
                  context: context,
                  builder: (_) => const TetoConfirmationDialog(
                    title: 'Remove repository?',
                    message: 'Already installed providers remain installed.',
                    confirmLabel: 'Remove',
                  ),
                );
              },
              child: const Text('Open confirmation'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(TetoConfirmationDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(TetoConfirmationDialog), findsNothing);
    expect(launchFocus.hasPrimaryFocus, isTrue);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _open(
  WidgetTester tester,
  Size size,
  WidgetBuilder builder, {
  required ValueChanged<bool?> onResult,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('confirmation-capture'),
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(size.width == 320 ? 1.4 : 1),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async => onResult(
                await showTetoDialog<bool>(context: context, builder: builder),
              ),
              child: const Text('Open confirmation'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open confirmation'));
  await tester.pumpAndSettle();
}
