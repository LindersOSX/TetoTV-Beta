import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/settings_config_downloader.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

String fixture({
  bool withRepositories = false,
  int extensionCount = 0,
  bool withPrivacyChanges = false,
}) => SettingsBackupCodec.encodeLocal({
  'version': extensionCount == 0 ? 1 : 2,
  'createdAt': 1720000000000,
  'settings': {
    'appearance_caption_text_size': '12',
    'anilist_access_token': 'incoming account',
    'discord_rich_presence_access_token': 'incoming discord',
    if (withPrivacyChanges) ...{
      'privacy_anonymous_crash_reporting': 'true',
      'streaming_direct_torrent_enabled': 'true',
    },
    if (withRepositories)
      'aniyomi_experimental_repositories_v1': jsonEncode([
        {
          'url': 'https://anime-repos.example/index.min.json',
          'kind': 'anime',
          'enabled': true,
        },
        {
          'url': 'https://manga-repos.example/repository.json',
          'kind': 'manga',
          'enabled': false,
        },
      ]),
    if (withRepositories)
      'user_torrent_source_manifest_urls': jsonEncode([
        'https://torrent.example/manifest.json?key=private-query-key',
      ]),
  },
  'series': [],
  'mangaPreferences': [],
  'sources': [
    if (withRepositories)
      {
        'id': 'books',
        'url': 'https://books.example/catalog/feed',
        'name': 'Books',
        'kind': 'opds1',
        'enabled': 1,
        'updated_at': 1,
      },
  ],
  'repositories': [
    if (withRepositories)
      {
        'url': 'https://web-repos.example/marketplace.json',
        'enabled': 1,
        'is_default': 0,
        'updated_at': 1,
      },
  ],
  'addons': [
    if (withRepositories)
      {
        'id': 'web-addon',
        'repository_url': 'https://web-repos.example/marketplace.json',
        'enabled': 1,
      },
  ],
  if (extensionCount > 0)
    'extensionBundle': {
      'native': [],
      'marketplace': [
        for (var i = 0; i < extensionCount; i++)
          PortableExtensionBundle.marketplaceEntry({
            'id': 'fixture.extension.$i',
            'repository_url': 'https://web-repos.example/marketplace.json',
            'manifest_json': jsonEncode({
              'id': 'fixture.extension.$i',
              'name': 'Fixture extension $i',
              'manifestURI': 'https://web-repos.example/manifest-$i.json',
              'language': 'javascript',
              'type': 'anime',
              'version': '1.0.0',
            }),
            'payload': 'function provider() { return "test-only-$i"; }',
            'enabled': 1,
            'installed_at': 1,
            'updated_at': 2,
          }),
      ],
    },
});

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  const storage = FlutterSecureStorage();
  void expectReviewFits(
    WidgetTester tester,
    Size size, {
    AppLanguage language = AppLanguage.english,
  }) {
    final ui = TetoLocalizations(language);
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('local-tools-scroll')),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    expect(
      scroll.maxScrollExtent,
      0,
      reason: 'The review must not need scrolling.',
    );
    expect(scroll.pixels, 0);
    for (final id in [
      'config-review-preferences',
      'config-review-details',
      'config-review-import',
      'config-review-cancel',
    ]) {
      final rect = tester.getRect(find.byKey(ValueKey(id)));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(size.height));
    }
    expect(find.text(ui.text('View config details')), findsOneWidget);
    expect(find.text('Download links used'), findsNothing);
    expect(find.text('Included extensions'), findsNothing);
    expect(find.text('Repositories & sources'), findsNothing);
    expect(find.text('What transfers & privacy'), findsNothing);
  }

  Future<void> showDetails(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  Future<void> closeDetails(WidgetTester tester, String focusLabel) async {
    final close = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Close'),
    );
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, focusLabel);
  }

  Future<void> open(
    WidgetTester tester,
    Size size,
    SettingsConfigRequest request, {
    SettingsBackupService? service,
    AppLanguage language = AppLanguage.english,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      'anilist_access_token': 'existing account',
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsBackupServiceProvider.overrideWithValue(
            service ?? _RecordingBackupService(),
          ),
          settingsConfigDownloaderFactoryProvider.overrideWithValue(
            () => SettingsConfigDownloader(request: request),
          ),
        ],
        child: RepaintBoundary(
          key: const ValueKey('config-review-capture'),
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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(size.width == 320 ? 1.4 : 1),
              ),
              child: child!,
            ),
            home: const SettingsBackupScreen(importOnly: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.text(
      TetoLocalizations(language).text('Import with Downloader code'),
    );
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(360, 740), const Size(1280, 720)]) {
    testWidgets(
      'config review keeps repository and source URLs in a popup at $size',
      (tester) async {
        await open(
          tester,
          size,
          (_) async => SettingsConfigResponse(200, {
            'content-type': 'application/json',
          }, Stream.value(utf8.encode(fixture(withRepositories: true)))),
        );
        tester
                .widget<TvTextInput>(
                  find.byKey(const ValueKey('backup-config-code')),
                )
                .controller
                .text =
            '5082676';
        await tester.ensureVisible(find.text('Download & review config'));
        await tester.tap(find.text('Download & review config'));
        await tester.pumpAndSettle();
        expectReviewFits(tester, size);
        expect(
          find.byKey(const ValueKey('backup-repository-review')),
          findsNothing,
        );
        expect(find.textContaining('5 sources'), findsOneWidget);
        await showDetails(tester, 'View config details');
        expect(find.text('Download links used'), findsOneWidget);
        expect(find.text('Repositories & sources'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('backup-repository-review')),
          findsOneWidget,
        );
        final repoLinks = find.byWidgetPredicate(
          (w) =>
              w is SelectableText &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'backup-repository-link-',
              ),
        );
        final urls = tester
            .widgetList<SelectableText>(repoLinks)
            .map((w) => w.data)
            .toList();
        expect(
          urls,
          unorderedEquals([
            'https://anime-repos.example/index.min.json',
            'https://manga-repos.example/repository.json',
            'https://web-repos.example/marketplace.json',
            'https://torrent.example/manifest.json?…',
            'https://books.example/catalog/feed',
          ]),
        );
        expect(urls.join(), isNot(contains('private-query-key')));
        expect(find.text('incoming account'), findsNothing);
        expect(find.text('incoming discord'), findsNothing);
        await closeDetails(tester, 'backup.config-details');
        expect(
          find.byKey(const ValueKey('backup-repository-review')),
          findsNothing,
        );
        final action = find.text('Import settings');
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Apply config and keep accounts?'), findsNothing);
        expect(
          find.text('Import ready. Restarting in 5 seconds…'),
          findsOneWidget,
        );
        expect(
          await storage.read(key: 'anilist_access_token'),
          'existing account',
        );
        expect(
          await storage.read(key: SettingsBackupService.pendingKey),
          isNull,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      'Downloader code previews a login-free config and keeps accounts at $size',
      (tester) async {
        var requests = 0;
        await open(tester, size, (_) async {
          requests++;
          return SettingsConfigResponse(200, {
            'content-type': 'application/json',
          }, Stream.value(utf8.encode(fixture())));
        });
        expect(tester.takeException(), isNull);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'backup.config-code',
        );
        final field = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('backup-config-code')),
        );
        expect(field.numericOnly, isTrue);
        field.controller.text = '5082676';
        // Explicit remote path remains usable even when the controls are below
        // the fold on a small phone.
        field.onExitDown!();
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.action');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'backup.config-code',
        );
        field.onExitUp!();
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.back');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'backup.config-code',
        );
        final download = find.text('Download & review config');
        await tester.ensureVisible(download);
        await tester.tap(download);
        await tester.pumpAndSettle();
        expect(requests, 1);
        expectReviewFits(tester, size);
        expect(
          find.byKey(const ValueKey('config-download-link-0')),
          findsNothing,
        );
        await showDetails(tester, 'View config details');
        expect(
          tester
              .widget<SelectableText>(
                find.byKey(const ValueKey('config-download-link-0')),
              )
              .data,
          '1. https://aftv.news/5082676',
        );
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('config-review-capture')),
          'config-download-links-${size.width.round()}',
        );
        await closeDetails(tester, 'backup.config-details');
        expect(find.textContaining('1 setting •'), findsOneWidget);
        expect(
          find.text('Keeps your accounts and existing sources.'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('backup-password')), findsNothing);
        expect(
          await storage.read(key: 'anilist_access_token'),
          'existing account',
        );
        expect(
          await storage.read(key: SettingsBackupService.pendingKey),
          isNull,
        );
        final import = find.text('Import settings');
        await tester.ensureVisible(import);
        await tester.tap(import);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Apply config and keep accounts?'), findsNothing);
        expect(
          find.text('Import ready. Restarting in 5 seconds…'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'review shows the hosting and download links, without temporary access secrets',
    (tester) async {
      await open(tester, const Size(360, 740), (uri) async {
        if (uri.host == 'aftv.news') {
          return const SettingsConfigResponse(302, {
            'location': 'https://config.example/shared/preset.json',
          }, Stream.empty());
        }
        if (uri.path.startsWith('/shared/')) {
          return const SettingsConfigResponse(302, {
            'location':
                'https://files.example/config.json?signature=private-access-parameter',
          }, Stream.empty());
        }
        return SettingsConfigResponse(200, {
          'content-type': 'application/json',
        }, Stream.value(utf8.encode(fixture())));
      });
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('backup-config-code')),
              )
              .controller
              .text =
          '5082676';
      await tester.ensureVisible(find.text('Download & review config'));
      await tester.tap(find.text('Download & review config'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
      await showDetails(tester, 'View config details');
      final labels = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((w) => w.data ?? '')
          .join('\n');
      expect(labels, contains('https://aftv.news/5082676'));
      expect(labels, contains('https://config.example/shared/preset.json'));
      expect(labels, contains('https://files.example/config.json?…'));
      expect(labels, isNot(contains('private-access-parameter')));
      await closeDetails(tester, 'backup.config-details');
      expect(find.byType(SelectableText), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(960, 540),
    const Size(1280, 720),
  ]) {
    testWidgets(
      'long extension review stays inside a usable popup at $size',
      (tester) async {
        await open(
          tester,
          size,
          (_) async => SettingsConfigResponse(200, {
            'content-type': 'application/json',
          }, Stream.value(utf8.encode(fixture(extensionCount: 40)))),
        );
        tester
                .widget<TvTextInput>(
                  find.byKey(const ValueKey('backup-config-code')),
                )
                .controller
                .text =
            '5082676';
        await tester.ensureVisible(find.text('Download & review config'));
        await tester.tap(find.text('Download & review config'));
        await tester.pumpAndSettle();
        expectReviewFits(tester, size);
        expect(
          find.byKey(const ValueKey('backup-included-extension-0')),
          findsNothing,
        );
        expect(find.text('40 included extensions'), findsOneWidget);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('config-review-capture')),
          'config-review-compact-${size.width.round()}',
        );
        await showDetails(tester, 'View config details');
        expect(find.text('Download links used'), findsOneWidget);
        expect(find.text('Included extensions'), findsOneWidget);
        expect(find.text('Repositories & sources'), findsOneWidget);
        expect(find.text('fixture.extension.0'), findsOneWidget);
        expect(find.text('fixture.extension.39'), findsOneWidget);
        expect(
          find.textContaining(
            size.width == 1280 ? 'APK signatures' : 'executable code',
          ),
          findsOneWidget,
        );
        expect(
          tester.getRect(find.text('Close')).bottom,
          lessThan(size.height),
        );
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('config-review-capture')),
          'config-extensions-${size.width.round()}',
        );

        // The footer stays visible, while a remote can enter and scroll the
        // read-only body without losing the way back to Close.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'teto-dialog.warning',
        );
        final scroll = tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('teto-dialog-warning')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        expect(scroll.maxScrollExtent, greaterThan(0));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(scroll.pixels, greaterThan(0));
        scroll.jumpTo(scroll.maxScrollExtent);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'backup.config-details',
        );
        expect(find.text('fixture.extension.0'), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'backup.config-details',
        );
        expect(
          await storage.read(key: 'anilist_access_token'),
          'existing account',
        );
        expect(
          await storage.read(key: SettingsBackupService.pendingKey),
          isNull,
        );
        await tester.ensureVisible(find.text('Import settings'));
        await tester.tap(find.text('Import settings'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Apply config and keep accounts?'), findsNothing);
        expect(
          find.text('Import ready. Restarting in 5 seconds…'),
          findsOneWidget,
        );
        expect(
          await storage.read(key: SettingsBackupService.pendingKey),
          isNull,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(
        size.width == 1280 ? TargetPlatform.windows : TargetPlatform.android,
      ),
    );
  }

  testWidgets(
    'compact review imports directly with preference choice and extension approval',
    (tester) async {
      final service = _RecordingBackupService();
      const size = Size(960, 540);
      await open(
        tester,
        size,
        (_) async => SettingsConfigResponse(
          200,
          {'content-type': 'application/json'},
          Stream.value(
            utf8.encode(
              fixture(
                withRepositories: true,
                extensionCount: 16,
                withPrivacyChanges: true,
              ),
            ),
          ),
        ),
        service: service,
      );
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('backup-config-code')),
              )
              .controller
              .text =
          '5082676';
      await tester.ensureVisible(find.text('Download & review config'));
      await tester.tap(find.text('Download & review config'));
      await tester.pumpAndSettle();
      expectReviewFits(tester, size);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.action');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'backup.config-details',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'backup.preset-preferences',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.back');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Settings: Keep mine'), findsOneWidget);
      expectReviewFits(tester, size);
      expect(find.textContaining('anonymous crash reporting'), findsNothing);
      expect(find.textContaining('Public peers can see'), findsNothing);
      await showDetails(tester, 'View config details');
      expect(find.text('Download links used'), findsOneWidget);
      expect(find.text('Included extensions'), findsOneWidget);
      expect(find.text('Repositories & sources'), findsOneWidget);
      expect(
        find.textContaining('Your existing preferences stay unchanged.'),
        findsOneWidget,
      );
      expect(find.textContaining('anonymous crash reporting'), findsOneWidget);
      expect(find.textContaining('Public peers can see'), findsOneWidget);
      await closeDetails(tester, 'backup.config-details');
      await tester.tap(find.text('Import settings'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Apply config and keep accounts?'), findsNothing);
      expect(service.staged?.keepsExistingPreferences, isTrue);
      expect(service.staged?.preservesExistingAccounts, isTrue);
      expect(service.approvedExtensions, isTrue);
      expect(
        find.byKey(const ValueKey('settings-import-countdown')),
        findsOneWidget,
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('config-review-capture')),
        'config-import-countdown-1280',
      );
      expect(
        await storage.read(key: 'anilist_access_token'),
        'existing account',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final language in AppLanguage.values) {
    for (final size in [const Size(390, 844), const Size(960, 540)]) {
      testWidgets('localized compact review fits ${language.code} at $size', (
        tester,
      ) async {
        final ui = TetoLocalizations(language);
        await open(
          tester,
          size,
          (_) async => SettingsConfigResponse(
            200,
            {'content-type': 'application/json'},
            Stream.value(
              utf8.encode(fixture(withRepositories: true, extensionCount: 16)),
            ),
          ),
          language: language,
        );
        tester
                .widget<TvTextInput>(
                  find.byKey(const ValueKey('backup-config-code')),
                )
                .controller
                .text =
            '5082676';
        final download = find.text(ui.text('Download & review config'));
        await tester.ensureVisible(download);
        await tester.tap(download);
        await tester.pumpAndSettle();
        expectReviewFits(tester, size, language: language);
        expect(find.text(ui.text('Review config')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'cancelling a slow download ignores its late completion and keeps the screen usable',
    (tester) async {
      final pending = Completer<SettingsConfigResponse>();
      await open(tester, const Size(1280, 720), (_) => pending.future);
      tester
              .widget<TvTextInput>(
                find.byKey(const ValueKey('backup-config-code')),
              )
              .controller
              .text =
          '123';
      await tester.ensureVisible(find.text('Download & review config'));
      await tester.tap(find.text('Download & review config'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Cancel download'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'backup.cancel-download',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'backup.back');
      await tester.tap(find.byKey(const ValueKey('local-tools-back')));
      await tester.pumpAndSettle();
      expect(find.text('Download cancelled.'), findsOneWidget);
      pending.complete(
        SettingsConfigResponse(200, {}, Stream.value(utf8.encode(fixture()))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-config-code')), findsOneWidget);
      expect(find.text('Import settings'), findsNothing);
      expect(await storage.read(key: SettingsBackupService.pendingKey), isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('blocked file errors are readable and do not change accounts', (
    tester,
  ) async {
    await open(
      tester,
      const Size(360, 740),
      (_) async => SettingsConfigResponse(403, {}, const Stream.empty()),
    );
    tester
            .widget<TvTextInput>(
              find.byKey(const ValueKey('backup-config-code')),
            )
            .controller
            .text =
        '123';
    await tester.ensureVisible(find.text('Download & review config'));
    await tester.tap(find.text('Download & review config'));
    await tester.pumpAndSettle();
    expect(find.textContaining('access is blocked'), findsOneWidget);
    expect(find.text('Download & review config'), findsOneWidget);
    expect(await storage.read(key: 'anilist_access_token'), 'existing account');
    expect(tester.takeException(), isNull);
  });
}

class _RecordingBackupService extends SettingsBackupService {
  _RecordingBackupService()
    : super(
        storage: const FlutterSecureStorage(),
        database: () => throw StateError(
          'Read-only UI fixture must not open the database.',
        ),
      );
  SettingsBackupPreview? staged;
  bool approvedExtensions = false;
  @override
  Future<void> stage(
    SettingsBackupPreview preview, {
    DiscordMinimumAgeConfirmation? discordConfirmation,
    bool approveExtensions = false,
  }) async {
    staged = preview;
    approvedExtensions = approveExtensions;
  }
}
