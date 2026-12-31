import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const captureSetupSources = bool.fromEnvironment('CAPTURE_SETUP_SOURCES');

Future<void> loadSetupCaptureFonts({bool force = false}) async {
  if (!captureSetupSources && !force) return;
  await (FontLoader(
    'Roboto',
  )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
  // Flutter tests otherwise draw monospace report text using the Ahem blocks.
  await (FontLoader(
    'monospace',
  )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

Future<void> captureSetupSourcesWidget(
  WidgetTester tester,
  Finder boundary,
  String name,
) async {
  if (!captureSetupSources) return;
  final render = tester.renderObject<RenderRepaintBoundary>(boundary);
  await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/setup-sources-visuals');
    await directory.create(recursive: true);
    await File(
      '${directory.path}/$name.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}
