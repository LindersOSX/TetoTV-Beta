import 'package:anime_tv/core/widgets/copyable_qr_interaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const encodedUrl = 'https://example.com/pair?code=ABC123';
  String? clipboardText;

  setUp(() {
    clipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('two pointer taps copy the exact QR URL with confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(_testApp());

    await tester.tap(find.byType(CopyableQrInteraction));
    await tester.pump(const Duration(milliseconds: 100));
    expect(clipboardText, isNull);
    await tester.tap(find.byType(CopyableQrInteraction));
    await tester.pump();

    expect(clipboardText, encodedUrl);
    expect(find.text('Pairing link copied.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Pairing QR code. Double select to copy link.'),
      findsOneWidget,
    );
    expect(find.text('Double-click or press OK twice to copy'), findsOneWidget);
    expect(find.byIcon(Icons.content_copy_rounded), findsOneWidget);
  });

  testWidgets('two remote Select presses copy the QR URL', (tester) async {
    final qrFocus = FocusNode(debugLabel: 'test.qr');
    addTearDown(qrFocus.dispose);
    await tester.pumpWidget(_testApp(focusNode: qrFocus));
    qrFocus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 100));
    expect(clipboardText, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();

    expect(clipboardText, encodedUrl);
    expect(find.text('Pairing link copied.'), findsOneWidget);
  });

  testWidgets(
    'expired click window and changed QR each require two fresh taps',
    (tester) async {
      await tester.pumpWidget(_testApp());
      await tester.tap(find.byType(CopyableQrInteraction));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(CopyableQrInteraction));
      await tester.pump();
      expect(clipboardText, isNull);
      await tester.pumpWidget(_testApp(data: 'https://example.com/new-code'));
      await tester.tap(find.byType(CopyableQrInteraction));
      await tester.pump();
      expect(clipboardText, isNull);
      await tester.tap(find.byType(CopyableQrInteraction));
      await tester.pump();
      expect(clipboardText, 'https://example.com/new-code');
    },
  );

  testWidgets('remote hold does not count as double selection', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(_testApp(focusNode: focus));
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(clipboardText, isNull);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(seconds: 1));
  });

  test('every rendered QR in the app has the shared clipboard interaction', () {
    var count = 0;
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final visitor = _QrVisitor((node) {
        count++;
        var parent = node.parent;
        while (parent != null &&
            !((parent is InstanceCreationExpression &&
                    parent.constructorName.type.name.lexeme ==
                        'CopyableQrInteraction') ||
                (parent is MethodInvocation &&
                    parent.methodName.name == 'CopyableQrInteraction'))) {
          parent = parent.parent;
        }
        expect(parent, isNotNull, reason: 'Uncopyable QR in ${file.path}');
      });
      parseString(content: file.readAsStringSync()).unit.accept(visitor);
    }
    expect(count, greaterThanOrEqualTo(6));
  });
}

class _QrVisitor extends RecursiveAstVisitor<void> {
  _QrVisitor(this.found);
  final void Function(AstNode) found;
  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'QrImageView') found(node);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'QrImageView') found(node);
    super.visitInstanceCreationExpression(node);
  }
}

Widget _testApp({
  FocusNode? focusNode,
  String data = 'https://example.com/pair?code=ABC123',
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: CopyableQrInteraction(
        data: data,
        semanticsLabel: 'Pairing QR code',
        confirmationMessage: 'Pairing link copied.',
        focusNode: focusNode,
        child: const SizedBox(width: 180, height: 180),
      ),
    ),
  ),
);
