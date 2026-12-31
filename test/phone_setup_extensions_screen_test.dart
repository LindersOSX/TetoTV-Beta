import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() => loadSetupCaptureFonts(force: true));
  setUp(
    () => FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
      phoneSetupExtensionsPendingStorageKey: 'true',
      'anilist_access_token': 'existing-account',
    }),
  );

  testWidgets('Start and Back wait for the selected install batch', (
    tester,
  ) async {
    final fixture = await _pump(tester, size: const Size(960, 540));
    fixture.marketplace.pendingInstall = Completer<void>();
    await tester.tap(
      find.byKey(const ValueKey('setup-select-web-fixture.anime')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-finish')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Install selected'),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-finish')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-extensions-back')));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('TETOTV HOME'), findsNothing);
    expect(fixture.marketplace.installs, ['fixture.anime']);
    fixture.marketplace.pendingInstall!.complete();
    await tester.pumpAndSettle();
    expect(find.text('TETOTV HOME'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets('phone handoff uses the real install catalog and fits $size', (
      tester,
    ) async {
      final fixture = await _pump(tester, size: size);
      expect(find.text('Install extensions'), findsOneWidget);
      expect(find.text('Anime source'), findsOneWidget);
      expect(find.text('Manage sources'), findsNothing);
      expect(find.text('Add manually'), findsNothing);
      expect(fixture.marketplace.installs, isEmpty);
      final finish = find.byKey(const ValueKey('setup-extensions-finish'));
      final rect = tester.getRect(finish);
      expect(rect.bottom, lessThanOrEqualTo(size.height));
      expect(rect.right, lessThanOrEqualTo(size.width));
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('extensions-capture')),
        'phone-handoff-extensions-${size.width.toInt()}',
      );

      final card = find.ancestor(
        of: find.text('Anime source'),
        matching: find.byType(SourceCatalogCard),
      );
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Install & continue (1)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('setup-extension-selection-bar')),
        findsNothing,
      );
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(find.text('Install selected extensions?'), findsOneWidget);
      expect(fixture.marketplace.installs, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Install selected'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fixture.marketplace.installs, ['fixture.anime']);
      // The one footer action installs and finishes without a second click.
      expect(find.text('TETOTV HOME'), findsOneWidget);
      expect(
        fixture.container.read(setupProgressProvider).extensionInstallPending,
        isFalse,
      );
      expect(
        await fixture.storage.read(key: phoneSetupExtensionsPendingStorageKey),
        isNull,
      );
      expect(
        await fixture.storage.read(key: 'anilist_access_token'),
        'existing-account',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Back returns to confirmation without discarding the pending step',
    (tester) async {
      final fixture = await _pump(tester);
      await tester.tap(find.byKey(const ValueKey('setup-extensions-back')));
      await tester.pumpAndSettle();
      expect(find.text('PHONE SETUP CONFIRMATION'), findsOneWidget);
      expect(
        await fixture.storage.read(key: phoneSetupExtensionsPendingStorageKey),
        'true',
      );
      fixture.router.push(SetupExtensionsScreen.routePath);
      await tester.pumpAndSettle();
      expect(find.text('Install extensions'), findsOneWidget);
      expect(fixture.marketplace.installs, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'no remaining repositories skips installation and clears checkpoint',
    (tester) async {
      final fixture = await _pump(tester, eligible: () async => false);
      expect(find.text('TETOTV HOME'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('phone-setup-extensions-screen')),
        findsNothing,
      );
      expect(
        await fixture.storage.read(key: phoneSetupExtensionsPendingStorageKey),
        isNull,
      );
      expect(fixture.marketplace.installs, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'eligibility failure is retryable without skipping the install step',
    (tester) async {
      var unavailable = true;
      final fixture = await _pump(
        tester,
        eligible: () async {
          if (unavailable) throw StateError('Storage temporarily unavailable');
          return true;
        },
      );
      expect(find.text('Could not load sources'), findsOneWidget);
      expect(find.text('TETOTV HOME'), findsNothing);
      expect(
        await fixture.storage.read(key: phoneSetupExtensionsPendingStorageKey),
        'true',
      );
      unavailable = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Anime source'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed finish stays on installation and lets users retry', (
    tester,
  ) async {
    final storage = _StorageProbe();
    final fixture = await _pump(tester, storage: storage);
    storage.failCompletion = true;
    await tester.tap(find.byKey(const ValueKey('setup-extensions-finish')));
    await tester.pumpAndSettle();
    expect(find.text('TETOTV HOME'), findsNothing);
    expect(find.text('Setup could not be saved. Try again.'), findsOneWidget);
    expect(
      await fixture.storage.read(key: phoneSetupExtensionsPendingStorageKey),
      'true',
    );
    expect(
      fixture.container.read(setupProgressProvider).extensionInstallPending,
      isTrue,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    storage.failCompletion = false;
    await tester.tap(find.byKey(const ValueKey('setup-extensions-finish')));
    await tester.pumpAndSettle();
    expect(find.text('TETOTV HOME'), findsOneWidget);
    expect(fixture.marketplace.installs, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['en', 'es', 'pt', 'fr', 'hi', 'de']) {
    testWidgets(
      'compact handoff has visible actions with $language large text',
      (tester) async {
        await _pump(
          tester,
          size: const Size(360, 640),
          locale: Locale(language),
          textScale: 1.5,
        );
        final finish = tester.getRect(
          find.byKey(const ValueKey('setup-extensions-finish')),
        );
        expect(finish.right, lessThanOrEqualTo(360));
        expect(finish.bottom, lessThanOrEqualTo(640));
        expect(finish.top, greaterThan(0));
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<_Fixture> _pump(
  WidgetTester tester, {
  Size size = const Size(960, 540),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Future<bool> Function()? eligible,
  FlutterSecureStorage storage = const FlutterSecureStorage(),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final marketplace = _MarketplaceFixture();
  final container = ProviderContainer(
    overrides: [
      secureStorageProvider.overrideWithValue(storage),
      marketplaceControllerProvider.overrideWith((ref) => marketplace),
      aniyomiEnabledProvider.overrideWithValue(false),
      setupExtensionsAvailableProvider.overrideWith(
        (ref) async => await (eligible?.call() ?? Future.value(true)),
      ),
    ],
  );
  final router = GoRouter(
    initialLocation: '/summary',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, state) => const Scaffold(body: Text('TETOTV HOME')),
      ),
      GoRoute(
        path: '/summary',
        builder: (_, state) =>
            const Scaffold(body: Text('PHONE SETUP CONFIRMATION')),
      ),
      GoRoute(
        path: SetupExtensionsScreen.routePath,
        builder: (_, state) => const SetupExtensionsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.dark,
        locale: locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: RepaintBoundary(
            key: const ValueKey('extensions-capture'),
            child: TvShortcuts(child: child!),
          ),
        ),
      ),
    ),
  );
  router.push(SetupExtensionsScreen.routePath);
  await tester.pumpAndSettle();
  return _Fixture(container, router, marketplace, storage);
}

class _Fixture {
  _Fixture(this.container, this.router, this.marketplace, this.storage);
  final ProviderContainer container;
  final GoRouter router;
  final _MarketplaceFixture marketplace;
  final FlutterSecureStorage storage;
}

class _MarketplaceFixture extends MarketplaceController {
  _MarketplaceFixture()
    : super(
        AddonStore(TetoTvDatabase.instance),
        MarketplaceClient(AddonStore(TetoTvDatabase.instance)),
      ) {
    state = MarketplaceState(
      loading: false,
      repositories: [
        AddonRepository(
          url: 'https://repo.example/catalog.json',
          updatedAt: DateTime.utc(2026),
        ),
      ],
      catalog: [
        MarketplaceAddon(
          id: 'fixture.anime',
          name: 'Anime source',
          description: 'A source from your repository.',
          author: 'TetoTV test fixture',
          manifestUri: Uri.parse('https://repo.example/provider.json'),
          repositoryUrl: 'https://repo.example/catalog.json',
          language: 'javascript',
          type: 'onlinestream-provider',
          locale: 'en',
        ),
      ],
    );
  }
  final installs = <String>[];
  Completer<void>? pendingInstall;
  @override
  Future<void> load() async {}
  @override
  Future<void> install(MarketplaceAddon addon) async {
    installs.add(addon.id);
    await pendingInstall?.future;
  }
}

class _StorageProbe extends FlutterSecureStorage {
  bool failCompletion = false;
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failCompletion && key == initialSetupCompletedStorageKey) {
      throw StateError('Storage unavailable');
    }
    await super.write(key: key, value: value);
  }
}
