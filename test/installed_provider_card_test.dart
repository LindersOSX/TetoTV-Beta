import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/presentation/installed_provider_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

const _longError =
    'The title search failed. The upstream service returned no matching titles. Retry later, or check the source settings and try a different provider. This complete explanation must remain readable without being truncated.';

InstalledStreamingAddon _addon(String id, {bool enabled = true}) =>
    InstalledStreamingAddon(
      manifest: MarketplaceAddon(
        id: id,
        name: 'AniDB',
        author: 'Pal',
        description: 'Source fixture',
        manifestUri: Uri.parse(
          'https://raw.githubusercontent.com/example/provider.json',
        ),
        repositoryUrl: 'https://example.com/repository.json',
        language: 'javascript',
        type: 'onlinestream-provider',
        locale: 'en',
        version: '1.0.1',
      ),
      payload: 'class Provider {}',
      enabled: enabled,
      installedAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

class _Nodes {
  final flip = FocusNode(debugLabel: 'card.flip');
  final test = FocusNode(debugLabel: 'card.test');
  final toggle = FocusNode(debugLabel: 'card.toggle');
  final reset = FocusNode(debugLabel: 'card.reset');
  final uninstall = FocusNode(debugLabel: 'card.uninstall');
  void dispose() {
    for (final node in [flip, test, toggle, reset, uninstall]) {
      node.dispose();
    }
  }
}

Future<_Nodes> _pump(
  WidgetTester tester, {
  ProviderHealth? health,
  bool enabled = true,
  bool busy = false,
  Locale locale = const Locale('en'),
  double scale = 1,
  Size size = const Size(960, 540),
  int count = 1,
  VoidCallback? onTest,
  VoidCallback? onToggle,
  VoidCallback? onUninstall,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final nodes = List.generate(count, (_) => _Nodes());
  addTearDown(() {
    for (final node in nodes) {
      node.dispose();
    }
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: locale,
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
      home: TvShortcuts(
        child: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('capture'),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SourceCardGrid(
                  children: [
                    for (var i = 0; i < count; i++)
                      InstalledProviderCard(
                        key: ValueKey('card-$i'),
                        addon: _addon('fixture-$i', enabled: enabled),
                        health: health,
                        message: health?.lastError,
                        busy: busy,
                        flipFocusNode: nodes[i].flip,
                        testFocusNode: nodes[i].test,
                        toggleFocusNode: nodes[i].toggle,
                        resetFocusNode: nodes[i].reset,
                        uninstallFocusNode: nodes[i].uninstall,
                        onTest: onTest ?? () {},
                        onToggle: onToggle ?? () {},
                        onReset: () {},
                        onUninstall: onUninstall ?? () {},
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await precacheImage(
      const ResizeImage(
        AssetImage('assets/branding/seanime_source.png'),
        width: 128,
      ),
      tester.element(find.byType(SourceBrandLogo).first),
    );
  });
  await tester.pump();
  return nodes.first;
}

ProviderHealth _health({bool failed = false}) => ProviderHealth(
  providerId: 'fixture',
  compatibilityTests: 1,
  compatibilityPasses: failed ? 0 : 1,
  consecutiveFailures: failed ? 1 : 0,
  lastTestedAt: DateTime(2026, 10, 7, 14, 23),
  lastTestStage: failed ? 'search' : 'stream_extraction',
  lastTestReason: failed ? 'upstream' : 'compatible',
  lastError: failed ? _longError : null,
);

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  testWidgets(
    'large-text stacked controls retain D-pad order and flip size without a health test',
    (tester) async {
      final nodes = await _pump(
        tester,
        locale: const Locale('de'),
        scale: 1.5,
        size: const Size(390, 844),
      );
      final front = tester.getSize(find.byKey(const ValueKey('card-0')));
      nodes.test.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(nodes.toggle.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(nodes.test.hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('source-flip-fixture-0')));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const ValueKey('card-0'))), front);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'three compact fronts show health instead of diagnostic clutter',
    (tester) async {
      await _pump(tester, health: _health(failed: true), count: 3);
      final first = tester.getRect(find.byKey(const ValueKey('card-0')));
      expect(first.height, lessThanOrEqualTo(200));
      for (var i = 1; i < 3; i++) {
        final rect = tester.getRect(find.byKey(ValueKey('card-$i')));
        expect(rect.top, first.top);
        expect(rect.width, first.width);
      }
      expect(find.text('5/100'), findsNWidgets(3));
      expect(find.text(_longError), findsNothing);
      expect(find.text('raw.githubusercontent.com'), findsNothing);
      expect(find.text('Reset'), findsNothing);
      expect(find.text('Uninstall'), findsNothing);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('source-health-fixture-0')),
            )
            .value,
        .05,
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('source-flip-fixture-0')))
            .height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('capture')),
        'compact-provider-health-front-960',
      );
    },
  );
  testWidgets(
    'flip reveals complete diagnostics without changing card footprint',
    (tester) async {
      final nodes = await _pump(tester, health: _health(failed: true));
      final front = tester.getSize(find.byKey(const ValueKey('card-0')));
      await tester.tap(find.byKey(const ValueKey('source-flip-fixture-0')));
      await tester.pumpAndSettle();
      expect(nodes.flip.hasFocus, isTrue);
      expect(tester.getSize(find.byKey(const ValueKey('card-0'))), front);
      expect(find.text(_longError), findsOneWidget);
      expect(find.text('Test'), findsNothing);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Uninstall'), findsOneWidget);
      expect(
        find.text('Search ✕ • Title — • Episode — • Server — • Stream —'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('capture')),
        'compact-provider-health-back-960',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Source health'), findsOneWidget);
      expect(nodes.flip.hasFocus, isTrue);
    },
  );
  testWidgets(
    'D-pad enters details, scrolls all error text and reaches reverse actions',
    (tester) async {
      final nodes = await _pump(tester, health: _health(failed: true));
      nodes.test.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(nodes.flip.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'Source card: diagnostics',
      );
      final scroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('source-diagnostics-fixture-0')),
          )
          .controller!;
      for (var i = 0; i < 20 && !nodes.reset.hasFocus; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 1));
      expect(nodes.reset.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'Source card: diagnostics',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('untested health is neutral and never claims a test score', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Not tested'), findsOneWidget);
    expect(find.text('0/100'), findsNothing);
    expect(
      tester
          .widget<Semantics>(
            find.byKey(const ValueKey('source-health-semantics-fixture-0')),
          )
          .properties
          .value,
      'Not tested',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'disabled and busy sources cannot run Test or destructive actions',
    (tester) async {
      var tests = 0;
      var uninstalls = 0;
      final nodes = await _pump(
        tester,
        enabled: false,
        busy: true,
        health: _health(),
        onTest: () => tests++,
        onUninstall: () => uninstalls++,
      );
      await tester.tap(find.text('Testing…'));
      await tester.pumpAndSettle();
      expect(tests, 0);
      await tester.tap(find.byKey(const ValueKey('source-flip-fixture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uninstall'));
      await tester.pumpAndSettle();
      expect(uninstalls, 0);
      expect(nodes.uninstall.hasFocus, isFalse);
      expect(find.text('DISABLED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final (size, scale) in [
    (const Size(960, 540), 1.0),
    (const Size(390, 844), 1.5),
  ]) {
    testWidgets(
      'localized enlarged source card fits $size at $scale on both faces',
      (tester) async {
        await _pump(
          tester,
          health: _health(failed: true),
          locale: const Locale('de'),
          size: size,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('source-flip-fixture-0')));
        await tester.pumpAndSettle();
        expect(find.text('Quellendetails'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('capture')),
          'compact-provider-back-${size.width.toInt()}-$scale-de',
        );
      },
    );
  }
}
