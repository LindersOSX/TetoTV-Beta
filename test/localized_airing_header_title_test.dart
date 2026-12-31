import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/catalog/presentation/localized_episode_airing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reference = DateTime(2026, 10, 3, 15);
  for (final language in AppLanguage.values) {
    for (final premiere in [false, true]) {
      testWidgets(
        '${language.code} ${premiere ? 'premiere' : 'episode'} header keeps plural countdowns and date',
        (tester) async {
          for (final days in [0, 1, 6]) {
            final target = DateTime(2026, 10, 3 + days);
            await _pumpLabel(
              tester,
              language: language,
              premiere: premiere,
              date: target,
              now: reference,
            );
            final label = tester
                .widget<Text>(find.byKey(const ValueKey('airing-title')))
                .data!;
            if (language == AppLanguage.english) {
              final prefix = premiere
                  ? 'Series premieres'
                  : 'Next episode airing';
              expect(
                label,
                days == 0
                    ? '$prefix today'
                    : '$prefix in $days ${days == 1 ? 'day' : 'days'}',
              );
            } else {
              expect(label, isNot(startsWith('Next episode airing')));
              expect(label, isNot(startsWith('Series premieres')));
            }
            if (days > 0) expect(label, contains('$days'));
            expect(label, isNot(contains('{count}')));
            expect(
              tester
                  .widget<Text>(find.byKey(const ValueKey('airing-date')))
                  .data,
              TetoLocalizations(language).date(target),
            );
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }

  testWidgets('unknown or past dates do not create a countdown', (
    tester,
  ) async {
    for (final premiere in [false, true]) {
      for (final date in [null, DateTime(2026, 10, 2)]) {
        await _pumpLabel(
          tester,
          language: AppLanguage.english,
          premiere: premiere,
          date: date,
          now: reference,
        );
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('airing-title'))).data,
          premiere ? 'Series premiere' : 'Next episode airing',
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}

Future<void> _pumpLabel(
  WidgetTester tester, {
  required AppLanguage language,
  required bool premiere,
  required DateTime? date,
  required DateTime now,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: language.locale,
      supportedLocales: TetoLocalizations.supportedLocales,
      localizationsDelegates: const [
        TetoLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(
            children: [
              Text(
                localizedAiringHeaderTitle(
                  context,
                  seriesPremiere: premiere,
                  airingAt: date,
                  now: now,
                ),
                key: const ValueKey('airing-title'),
              ),
              Text(
                date == null
                    ? context.tr('Date to be announced')
                    : TetoLocalizations.of(context).date(date),
                key: const ValueKey('airing-date'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
