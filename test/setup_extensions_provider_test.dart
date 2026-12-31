import 'dart:convert';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_client.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final nativeRepository in [false, true]) {
    test(
      'failed Seanime storage does not invent a step or hide saved APK repositories: $nativeRepository',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          if (nativeRepository)
            aniyomiRepositoriesStorageKey: jsonEncode([
              {'url': 'https://example.com/index.json', 'kind': 'anime'},
            ]),
        });
        final container = _container(failStore: true);
        addTearDown(container.dispose);
        expect(
          await container.read(setupExtensionsAvailableProvider.future),
          nativeRepository,
        );
      },
    );
  }
  for (final kind in ['anime', 'manga']) {
    for (final enabled in [true, false]) {
      test(
        'saved $kind Aniyomi repository triggers setup only if enabled: $enabled',
        () async {
          FlutterSecureStorage.setMockInitialValues({
            aniyomiRepositoriesStorageKey: jsonEncode([
              {
                'url': 'https://example.com/index.json',
                'kind': kind,
                'enabled': enabled,
              },
            ]),
          });
          final container = _container();
          addTearDown(container.dispose);
          expect(
            await container.read(setupExtensionsAvailableProvider.future),
            enabled,
          );
        },
      );
    }
  }
  test(
    'cold Seanime preferences qualify before network catalog arrives',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final container = _container(
        repositories: [
          AddonRepository(
            url: 'https://example.com/catalog.json',
            updatedAt: DateTime(2026),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(setupExtensionsAvailableProvider.future),
        isTrue,
      );
    },
  );
  test('disabled Seanime repositories do not add an install step', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final container = _container(
      repositories: [
        AddonRepository(
          url: 'https://example.com/catalog.json',
          enabled: false,
          updatedAt: DateTime(2026),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(setupExtensionsAvailableProvider.future),
      isFalse,
    );
  });
  test('only torrent and HTTP manifests skip extension onboarding', () async {
    FlutterSecureStorage.setMockInitialValues({
      'user_torrent_source_manifests_v1':
          '["https://example.com/manifest.json"]',
      'http_stream_addons_v1': '["https://example.com/manifest.json"]',
    });
    final container = _container();
    addTearDown(container.dispose);
    expect(
      await container.read(setupExtensionsAvailableProvider.future),
      isFalse,
    );
  });
}

ProviderContainer _container({
  List<AddonRepository> repositories = const [],
  bool failStore = false,
}) {
  final store = _Store(repositories, failStore);
  return ProviderContainer(
    overrides: [
      addonStoreProvider.overrideWithValue(store),
      marketplaceControllerProvider.overrideWith((_) => _Marketplace(store)),
      aniyomiEnabledProvider.overrideWithValue(true),
      aniyomiControllerProvider.overrideWith((_) => _Aniyomi()),
    ],
  );
}

class _Store extends AddonStore {
  _Store(this.saved, this.fail) : super(TetoTvDatabase.instance);
  final List<AddonRepository> saved;
  final bool fail;
  @override
  Future<List<AddonRepository>> repositories() async {
    if (fail) throw StateError('Fixture database unavailable');
    return saved;
  }
}

class _Marketplace extends MarketplaceController {
  _Marketplace(AddonStore store) : super(store, MarketplaceClient(store)) {
    state = const MarketplaceState(loading: true);
  }
}

class _Aniyomi extends AniyomiController {
  _Aniyomi()
    : super(
        gateway: AniyomiGateway(supportedPlatform: false),
        client: AniyomiRepositoryClient(),
        storage: const FlutterSecureStorage(),
      );
}
