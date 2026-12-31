import 'package:anime_tv/app/router.dart';
import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/home/application/top_navigation_availability.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/presentation/marketplace_screen.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('executable source plugins and Manga are locked off at build time', () {
    expect(FeatureAvailability.manga, isFalse);
    expect(FeatureAvailability.seanime, isFalse);
    expect(FeatureAvailability.aniyomi, isFalse);
    expect(FeatureAvailability.extensionCatalogs, isFalse);
  });

  test(
    'saved preferences cannot activate the Manga reader',
    () async {
      const storage = FlutterSecureStorage();
      FlutterSecureStorage.setMockInitialValues({
        'streaming_web_enabled': 'true',
        mangaReaderEnabledStorageKey: 'true',
      });
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      final settings = controller.state;
      expect(settings.mangaReaderEnabled, isFalse);
      expect(settings.debridStreamsEnabled, isTrue);
      expect(settings.webStreamsPreferenceEnabled, isTrue);
      expect(settings.mangaReaderPreferenceEnabled, isTrue);
      expect(
        runtimeTopNavigationOrder(settings),
        isNot(contains(TopNavigationDestination.manga)),
      );
      final copied = settings.copyWith(reduceMotion: true);
      expect(copied.webStreamsPreferenceEnabled, isTrue);
      expect(copied.mangaReaderPreferenceEnabled, isTrue);
      await controller.setWebStreamsEnabled(false);
      await controller.setMangaReaderEnabled(false);
      await controller.setWebStreamsEnabled(true);
      await controller.setMangaReaderEnabled(true);
      expect(controller.state.mangaReaderEnabled, isFalse);
      await controller.setDirectTorrentStreamingEnabled(true);
      expect(controller.state.directTorrentStreamingEnabled, isTrue);
      expect(await storage.read(key: 'streaming_web_enabled'), 'true');
      expect(await storage.read(key: mangaReaderEnabledStorageKey), 'true');
    },
  );

  test(
    'archived providers never start source discovery or setup',
    () async {
      final store = _UntouchedAddonStore();
      final container = ProviderContainer(
        overrides: [
          addonStoreProvider.overrideWithValue(store),
          marketplaceControllerProvider.overrideWith(
            (_) => throw StateError('Marketplace must not load'),
          ),
          aniyomiControllerProvider.overrideWith(
            (_) => throw StateError('Native sources must not load'),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(aniyomiEnabledProvider), isFalse);
      expect(container.read(mangaFeatureAvailableProvider), isFalse);
      expect(
        await container.read(setupExtensionsAvailableProvider.future),
        isFalse,
      );
      final aggregator = container.read(webStreamAggregatorProvider);
      const episode = EpisodeReference(
        anilistMediaId: 1,
        title: 'Fixture',
        episode: 1,
      );
      final search = await aggregator.watchSearchIncrementally(episode).last;
      final retry = await aggregator.retryProvidersIncrementally(episode, [
        'old-provider',
      ]).last;
      expect(search.aggregation.streams, isEmpty);
      expect(search.isComplete, isTrue);
      expect(retry.aggregation.streams, isEmpty);
      expect(store.reads, 0);
    },
  );

  test(
    'web playback capabilities can be turned off without blocking torrent or downloaded leases',
    () {
      const uri = 'http://127.0.0.1:9876/fixture';
      expect(
        isAllowedTypedPlayerSource(
          uri,
          allowWebProxy: false,
          ownsProxyUri: (_) => true,
          ownsDirectTorrentUri: (_) => false,
          ownsDownloadedUri: (_) => false,
        ),
        isFalse,
      );
      expect(
        isAllowedTypedPlayerSource(
          uri,
          allowWebProxy: false,
          ownsDirectTorrentUri: (_) => true,
          ownsDownloadedUri: (_) => false,
        ),
        isTrue,
      );
      expect(
        isAllowedTypedPlayerSource(
          uri,
          allowWebProxy: false,
          ownsDirectTorrentUri: (_) => false,
          ownsDownloadedUri: (_) => true,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Manage sources keeps torrents and never loads paused providers',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        userTorrentSourceManifestsStorageKey:
            '["https://torrent.example/manifest.json"]',
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceControllerProvider.overrideWith(
              (_) => throw StateError('Seanime must not load'),
            ),
            aniyomiControllerProvider.overrideWith(
              (_) => throw StateError('Aniyomi must not load'),
            ),
          ],
          child: const MaterialApp(home: MarketplaceScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Torrent source manifests'), findsOneWidget);
      expect(find.text('Torrent manifest'), findsOneWidget);
      expect(find.textContaining('torrent.example'), findsOneWidget);
      expect(find.text('Browse'), findsNothing);
      expect(find.text('Seanime Repositories'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('paused HTTP web add-ons cannot probe the network', () async {
    const storage = FlutterSecureStorage();
    var checked = 0;
    final controller = HttpStreamAddonsController(
      storage,
      enabled: false,
      check: (_) async {
        checked++;
      },
      validateTarget: (_) async {
        checked++;
      },
    );
    addTearDown(controller.dispose);
    expect(await controller.availableAddons(), isEmpty);
    expect(
      await controller.addPaired('https://fixture.example/manifest.json'),
      isNotNull,
    );
    expect(checked, 0);
  });
}

class _UntouchedAddonStore extends AddonStore {
  _UntouchedAddonStore() : super(TetoTvDatabase.instance);
  int reads = 0;

  @override
  Future<List<InstalledStreamingAddon>> installedStreamingAddons() async {
    reads++;
    throw StateError('Paused sources must not access installed providers');
  }

  @override
  Future<Map<String, ProviderHealth>> providerHealth() async => const {};
}
