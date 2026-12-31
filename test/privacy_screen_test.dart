import 'package:anime_tv/features/settings/presentation/privacy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('privacy disclosure fits a phone and supports D-pad scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Large bundled documents decode in an isolate outside the fake test clock.
    final bundledPolicy = (await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: PrivacyScreen()));
      return rootBundle.loadString('docs/PRIVACY.md');
    }))!;
    await tester.pumpAndSettle();

    final effectiveDate = RegExp(
      r'^Effective date: .+$',
      multiLine: true,
    ).firstMatch(bundledPolicy.replaceAll('\r\n', '\n'))?.group(0);
    expect(effectiveDate, isNotNull);
    expect(bundledPolicy, contains('64 coalesced events'));
    expect(bundledPolicy, contains('It disappears when the process ends.'));
    expect(
      bundledPolicy,
      contains('Offline downloads, background operation, and external players'),
    );
    expect(bundledPolicy, contains('dataSync'));
    expect(
      bundledPolicy.replaceAll('\r\n', '\n'),
      contains('private-server\nheaders'),
    );
    expect(bundledPolicy, contains("Discord's minimum age of at least 13"));
    expect(
      bundledPolicy,
      matches(
        RegExp(
          r"does not ask for or\s+retain the user's birth date",
          multiLine: true,
        ),
      ),
    );
    expect(bundledPolicy, contains('versioned `confirmed: true` marker'));
    expect(
      bundledPolicy,
      contains('starts enabled only on genuinely new installs'),
    );
    expect(
      bundledPolicy,
      matches(
        RegExp(
          r'a\s+missing legacy preference and any unreadable preference',
          multiLine: true,
        ),
      ),
    );

    expect(find.text('Privacy & data'), findsOneWidget);
    expect(find.textContaining('TetoTV privacy disclosure'), findsOneWidget);
    expect(find.textContaining(effectiveDate!), findsOneWidget);
    expect(find.textContaining('does not sell personal data'), findsOneWidget);
    expect(
      find.textContaining(
        'Offline downloads, background operation, and external players',
      ),
      findsOneWidget,
    );
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'privacy.back');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
