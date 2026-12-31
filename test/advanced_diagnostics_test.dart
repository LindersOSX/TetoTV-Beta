import 'dart:convert';

import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/settings/application/advanced_diagnostics_context.dart';
import 'package:anime_tv/features/settings/presentation/advanced_diagnostics_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await loadSetupCaptureFonts();
  });
  test(
    'advanced report retains detailed state but never bypasses redaction',
    () {
      final report = ExplicitDiagnosticsReport.fromSnapshot(
        version: const AppVersionInfo(name: '1.0.82', code: 410062),
        profile: const TvDeviceProfile(
          manufacturer: 'Amazon',
          model: 'TV',
          sdk: 35,
          abis: ['arm64-v8a'],
          displayModes: [],
          hdrTypes: [],
          codecs: [],
          audioOutputs: [],
        ),
        isTelevision: true,
        diagnostics: {},
        advancedContext: {
          'settings': {
            'thumbnailScale': 1.2,
            'password': 'never-share-password',
            'accessToken': 'never-share-token',
            'cookie': 'session=never-share-cookie',
            'encryptionKey': 'never-share-key',
          },
          'sourceUrl': 'https://private.example/media?token=never-share-url',
          'readerPreferences': {'mode': 'webtoon', 'pageGap': 12},
          'mangaStorage': {'storedPageCount': 140},
        },
      );
      final json = jsonDecode(report.report) as Map;
      expect(json['reportMode'], 'advanced');
      expect((json['advanced'] as Map)['readerPreferences'], {
        'mode': 'webtoon',
        'pageGap': 12,
      });
      expect(report.report, contains('storedPageCount'));
      for (final secret in [
        'never-share-password',
        'never-share-token',
        'never-share-cookie',
        'never-share-key',
        'private.example',
      ]) {
        expect(report.report, isNot(contains(secret)));
      }
      expect(
        report.report.length,
        lessThanOrEqualTo(maximumExplicitDiagnosticsCharacters),
      );
      expect(report.toWireJson()['schema_version'], 1);
    },
  );
  test(
    'manga storage snapshot is aggregate-only across local profiles',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await createMangaTables(db);
      await db.insert('manga_library_entries', {
        'owner_key': 'private-owner',
        'source_id': 'secret-source',
        'entry_id': 'private-entry',
        'title': 'Private reading title',
        'metadata_json': '{"token":"secret-token"}',
        'cover_url': 'https://private.example/cover',
        'updated_at': 1,
      });
      final snapshot = await loadAdvancedMangaDiagnostics(db);
      expect(snapshot['libraryEntryCount'], 1);
      expect(snapshot['storedPageCount'], 0);
      expect(snapshot['libraryStatusCounts'], [
        {'status': 'planToRead', 'count': 1},
      ]);
      final text = jsonEncode(snapshot);
      for (final private in [
        'private-owner',
        'secret-source',
        'private-entry',
        'Private reading title',
        'secret-token',
        'private.example',
      ]) {
        expect(text, isNot(contains(private)));
      }
    },
  );
  testWidgets(
    'collecting runtime state does not initialize dormant manga services',
    (tester) async {
      var created = 0;
      final container = ProviderContainer(
        overrides: [
          mangaHubControllerProvider.overrideWith((_) {
            created++;
            throw StateError('must not start');
          }),
        ],
      );
      addTearDown(container.dispose);
      Map<String, Object?>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              result = captureAdvancedDiagnosticsContext(container, context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(created, 0);
      expect(result!['mangaHubStateAvailable'], false);
      expect((result!['runtime'] as Map)['logicalWidth'], greaterThan(0));
      expect((result!['coverage'] as Map)['credentialsIncluded'], false);
    },
  );
  for (final size in const [Size(1280, 720), Size(390, 844), Size(844, 390)]) {
    testWidgets(
      'advanced review fits $size and pages the exact outgoing text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final report = '${'first line\n' * 400}LAST-PAGE';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => RepaintBoundary(
              key: const ValueKey('advanced-review-capture'),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => AdvancedDiagnosticsReview(report: report),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Page 1 of 2'), findsOneWidget);
        await tester.tap(find.byTooltip('Read report'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'diagnostics.review.text',
        );
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('advanced-review-capture')),
          'advanced-diagnostics-${size.width.toInt()}',
        );
        await tester.tap(find.byTooltip('Next page'));
        await tester.pumpAndSettle();
        expect(find.text('Page 2 of 2'), findsOneWidget);
        expect(find.textContaining('LAST-PAGE'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AdvancedDiagnosticsReview), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
