import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_client.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'supplied legacy Keiyoushi URL resolves its current manga catalog',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.min.json',
        ),
        AniyomiMediaKind.manga,
        check: () {},
      );
      expect(document.repositoryUri.path, endsWith('/index.pb'));
      expect(document.kind, AniyomiMediaKind.manga);
      expect(document.format, AniyomiRepositoryFormat.protobufStore);
      expect(document.extensions.length, greaterThan(100));
      expect(
        document.extensions.where(aniyomiCatalogEntryAvailable),
        isNotEmpty,
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  test(
    'supplied Keiyoushi protobuf manga catalog loads',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb',
        ),
        AniyomiMediaKind.manga,
        check: () {},
      );
      expect(document.kind, AniyomiMediaKind.manga);
      expect(document.format, AniyomiRepositoryFormat.protobufStore);
      expect(document.extensions.length, greaterThan(100));
      final currentManga = document.extensions.where(
        (entry) =>
            entry.extensionLib == '1.6' && aniyomiCatalogEntryAvailable(entry),
      );
      expect(currentManga, isNotEmpty);
      expect(
        currentManga.map((entry) => entry.packageName),
        containsAll([
          'eu.kanade.tachiyomi.extension.en.atsumaru',
          'eu.kanade.tachiyomi.extension.en.bookwalker',
        ]),
      );
      expect(
        document.extensions.where(aniyomiCatalogEntryAvailable),
        isNotEmpty,
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  test(
    'supplied Yuzono catalog supports combined local filters',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json',
        ),
        AniyomiMediaKind.anime,
        check: () {},
      );
      expect(document.extensions.length, greaterThan(100));
      expect(document.kind, AniyomiMediaKind.anime);
      expect(
        aniyomiCatalogLanguages(
          document.extensions,
          mangaEnabled: false,
        ).length,
        greaterThan(5),
      );
      final result = filterAniyomiCatalog(
        document.extensions,
        mangaEnabled: false,
        language: 'en',
        query: 'ani',
        filters: const AniyomiCatalogFilters(
          hideAdult: true,
          hideUnavailable: true,
        ),
      );
      expect(result, isNotEmpty);
      expect(
        result.every(
          (entry) =>
              !entry.isNsfw &&
              aniyomiCatalogEntryAvailable(entry) &&
              aniyomiCatalogExtensionLanguages(entry).contains('en'),
        ),
        isTrue,
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  test(
    'supplied SalmanBappi catalog loads through the pinned HTTPS client',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/salmanbappi/extensions-repo/main/index.min.json',
        ),
        AniyomiMediaKind.anime,
        check: () {},
      );
      expect(document.kind, AniyomiMediaKind.anime);
      expect(document.format, AniyomiRepositoryFormat.legacyIndex);
      expect(document.extensions.length, greaterThan(20));
      final sources = document.extensions
          .expand((entry) => entry.sources)
          .map((source) => source.id)
          .toList();
      expect(sources, isNotEmpty);
      expect(sources.toSet().length, sources.length);
      expect(
        document.extensions.map((entry) => entry.apkUri.scheme),
        everyElement('https'),
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  test(
    'anime catalog cannot become manga through the menu selection',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json',
        ),
        AniyomiMediaKind.manga,
        check: () {},
      );
      expect(document.kind, AniyomiMediaKind.anime);
      expect(document.extensions.length, greaterThan(100));
      expect(
        document.extensions.map((extension) => extension.kind),
        everyElement(AniyomiMediaKind.anime),
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  test(
    'canonical manga JSON catalog loads with compatible entries visible',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json',
        ),
        AniyomiMediaKind.manga,
        check: () {},
      );
      expect(document.kind, AniyomiMediaKind.manga);
      expect(document.extensions.length, greaterThan(100));
      expect(
        document.extensions.where(aniyomiCatalogEntryAvailable),
        isNotEmpty,
      );
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
  // Explicit opt-in only. Fetches catalog metadata from the user's public URL;
  // never downloads, inspects, installs or executes third-party extension APKs.
  test(
    'supplied Secozzi GitHub link loads through the pinned HTTPS client',
    () async {
      final client = AniyomiRepositoryClient();
      addTearDown(client.dispose);
      final document = await client.catalog(
        Uri.parse(
          'https://github.com/Secozzi/aniyomi-extensions/raw/repo/index.pb',
        ),
        AniyomiMediaKind.anime,
        check: () {},
      );
      expect(document.format, AniyomiRepositoryFormat.protobufStore);
      expect(
        document.extensions.map((extension) => extension.name),
        containsAll(['Jellyfin', 'Stremio', 'Torbox']),
      );
      expect(
        document.extensions.map((extension) => extension.extensionLib),
        everyElement('17'),
      );
      expect(document.repositoryUri.host, 'raw.githubusercontent.com');
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_ANIYOMI_CATALOG'),
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
