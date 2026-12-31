import 'dart:io';
import 'dart:ui' as ui;

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/marketplace/presentation/http_stream_addons_panel.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final pair in [
      ('Roboto', 'assets/fonts/NotoSans-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      ('TetoDevanagari', 'assets/fonts/NotoSansDevanagari.ttf'),
    ]) {
      await (FontLoader(pair.$1)..addFont(rootBundle.load(pair.$2))).load();
    }
  });
  for (final size in [
    const Size(1280, 720),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets(
      'HTTP source panel fits $size and never displays the private link',
      (tester) async {
        await _pump(tester, size: size);
        expect(find.text('HTTP stream add-ons'), findsOneWidget);
        expect(find.text('Add with phone'), findsOneWidget);
        expect(
          find.text('https://addon.example/…/manifest.json'),
          findsOneWidget,
        );
        expect(find.textContaining('private-secret-token'), findsNothing);
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('CAPTURE_HTTP_ADDON_UI')) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('http-panel-capture')),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.5);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final dir = Directory('build/http-addon-visuals');
            await dir.create(recursive: true);
            await File(
              '${dir.path}/panel-${size.width.toInt()}x${size.height.toInt()}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final language in [
    AppLanguage.german,
    AppLanguage.spanish,
    AppLanguage.hindi,
  ]) {
    testWidgets('large-text HTTP panel stays in bounds: ${language.code}', (
      tester,
    ) async {
      await _pump(
        tester,
        size: const Size(390, 844),
        language: language,
        scale: 1.4,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets(
    'disable retains the add-on and remove restores focus to Connect',
    (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Disable'));
      await tester.pumpAndSettle();
      expect(find.text('Disabled'), findsOneWidget);
      expect(
        find.text('https://addon.example/…/manifest.json'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('https://addon.example/…/manifest.json'), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'Sources: Connect HTTP add-on',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Connect uses the existing branded source-link dialog', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('connect-http-addon')));
    await tester.pumpAndSettle();
    expect(find.text('Connect HTTP stream add-on'), findsOneWidget);
    expect(
      find.textContaining('Your existing sources will not change.'),
      findsOneWidget,
    );
    expect(find.text('Connect add-on'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  AppLanguage language = AppLanguage.english,
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final nodes = <String, FocusNode>{};
  addTearDown(() {
    for (final node in nodes.values) {
      node.dispose();
    }
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [httpStreamAddonsProvider.overrideWith((_) => _Controller())],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: language.locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(
              key: const ValueKey('http-panel-capture'),
              child: Scaffold(
                body: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: HttpStreamAddonsPanel(
                      focusFor: (key, label) => nodes.putIfAbsent(
                        key,
                        () => FocusNode(debugLabel: label),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Controller extends HttpStreamAddonsController {
  _Controller() : super(const FlutterSecureStorage()) {
    state = const HttpStreamAddonsState(
      loaded: true,
      addons: [
        HttpStreamAddon(
          manifestUrl:
              'https://addon.example/private-secret-token/manifest.json',
        ),
      ],
    );
  }
  @override
  Future<void> load() async {}
}
