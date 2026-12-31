import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_options.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    for (final code in ['en', 'es', 'pt', 'fr', 'hi', 'de']) {
      testWidgets(
        'torrent and debrid guidance fits $size $code',
        (tester) async {
          final focus = FocusNode();
          addTearDown(focus.dispose);
          await _pump(tester, size, code, focus);
          final context = tester.element(find.byType(StreamSourceSetupPanel));
          expect(
            find.text(context.tr(StreamSourceSetupNotice.title)),
            findsOneWidget,
          );
          expect(
            find.text(context.tr(StreamSourceSetupOptions.torrentDescription)),
            findsOneWidget,
          );
          expect(
            find.text(context.tr(StreamSourceSetupOptions.directDescription)),
            findsOneWidget,
          );
          expect(
            find.text(context.tr('Web extensions and add-ons')),
            findsNothing,
          );
          expect(
            find.text(context.tr('Manage sources')).hitTestable(),
            findsOneWidget,
          );
          expect(find.byType(Dialog), findsNothing);
          final scrollable = find.descendant(
            of: find.byKey(const ValueKey('source-setup-inline-scroll')),
            matching: find.byType(Scrollable),
          );
          if (size.width == 960) {
            expect(
              tester
                  .state<ScrollableState>(scrollable)
                  .position
                  .maxScrollExtent,
              0,
            );
          }
          expect(tester.takeException(), isNull);
          if (code == 'en') {
            await captureSetupSourcesWidget(
              tester,
              find.byKey(const ValueKey('inline-capture')),
              'inline-source-setup-${size.width.toInt()}',
            );
          }
        },
      );
    }
  }
  testWidgets(
    'large text instructions scroll with a remote and return focus to the fixed action',
    (tester) async {
      final focus = FocusNode(debugLabel: 'manage-action');
      addTearDown(focus.dispose);
      await _pump(tester, const Size(320, 568), 'de', focus, scale: 1.5);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'source-setup.instructions',
      );
      for (var i = 0; i < 40 && !focus.hasFocus; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      expect(focus.hasFocus, isTrue);
      expect(find.byType(TextButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  String code,
  FocusNode focus, {
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('inline-capture'),
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: Locale(code),
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const SizedBox(
                    height: 55,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Episode title • Episode 1'),
                    ),
                  ),
                  Expanded(
                    child: StreamSourceSetupPanel(
                      icon: Icons.add_link_rounded,
                      title: StreamSourceSetupNotice.title,
                      message: StreamSourceSetupNotice.message,
                      action: Builder(
                        builder: (context) => TextButton.icon(
                          focusNode: focus,
                          onPressed: () {},
                          icon: const Icon(Icons.add_link),
                          label: Text(context.tr('Manage sources')),
                        ),
                      ),
                    ),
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
}
