import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_client.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/aniyomi_manga_backend.dart';
import 'package:anime_tv/features/manga/data/manga_acquisition_service.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_chapter_access_exception.dart';
import 'package:anime_tv/features/manga/data/manga_local_storage.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/data/marketplace_client.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  const channel = MethodChannel('test/aniyomi-manga-hub');
  late AniyomiGateway gateway;
  late MangaExtensionController controller;
  late MangaStore store;
  late Database database;
  late AniyomiMangaBackend backend;
  late List<String> operations;
  late List<String> searchSourceIds;
  late List<String> pageFailures;
  late List<Map> pageArguments;
  late Uint8List imageBytes;
  bool approved = true;
  Completer<Map<String, Object?>>? delayedSearch;
  setUp(() async {
    approved = true;
    delayedSearch = null;
    operations = [];
    searchSourceIds = [];
    pageFailures = [];
    pageArguments = [];
    imageBytes = Uint8List.fromList([1, 2, 3]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'fetchImage') {
            return {'ok': true, 'data': imageBytes};
          }
          if (call.method == 'discordArtwork') {
            return {
              'ok': true,
              'data': {'artworkUrl': 'https://covers.example.com/steins.jpg'},
            };
          }
          if (call.method != 'request') {
            return {'ok': true, 'data': <String, Object?>{}};
          }
          final args = call.arguments as Map;
          final operation = args['operation'] as String;
          operations.add(operation);
          if (operation == 'search') {
            searchSourceIds.add(args['sourceId'] as String);
          }
          if (operation == 'pages') {
            pageArguments.add(Map.from(args));
            if (pageFailures.isNotEmpty) {
              return {'ok': false, 'error': pageFailures.removeAt(0)};
            }
          }
          if (operation == 'search' && delayedSearch != null) {
            return delayedSearch!.future;
          }
          final data = switch (operation) {
            'search' => {
              'items': [
                {
                  'url': '/title/steins',
                  'title': 'Steins;Gate',
                  'imageCapability':
                      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
                },
              ],
              'hasNextPage': false,
            },
            'details' => {
              'item': {
                'url': '/canonical/steins',
                'title': 'Steins;Gate',
                'description': 'A time travel story.',
                'author': 'Fixture author',
                'artist': 'Fixture artist',
                'genre': 'Science fiction',
                'status': 2,
              },
            },
            'chapters' => {
              'chapters': [
                {'url': '/chapter/2', 'name': 'Chapter 2', 'number': 2},
                {'url': '/chapter/1', 'name': 'Chapter 1', 'number': 1},
              ],
            },
            'pages' => {
              'pages': [
                {
                  'index': 0,
                  'imageCapability':
                      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
                },
              ],
            },
            _ => <String, Object?>{},
          };
          if (operation == 'chapters') expect(args['url'], '/canonical/steins');
          return {'ok': true, 'data': data};
        });
    gateway = AniyomiGateway(channel: channel, supportedPlatform: true);
    await gateway.configure(true);
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: configureTetoTvDatabase,
        onCreate: (db, _) => createMangaTables(db),
      ),
    );
    store = MangaStore(databaseProvider: () async => database);
    controller = MangaExtensionController(
      addonStore: _NoopAddonStore(),
      mangaStore: store,
      identityStore: _IdentityStore(),
      ownerKey: () async => 'owner.test',
    );
    backend = AniyomiMangaBackend(
      gateway: gateway,
      isAvailable: () => approved,
      source: const AniyomiRuntimeSource(
        extensionId: 'aniyomi:manga:fixture.source',
        id: '123',
        name: 'Fixture manga',
        kind: AniyomiMediaKind.manga,
        language: 'en',
        apiVersion: '1.6',
        extensionVersion: '1.6.1',
      ),
    );
  });
  tearDown(() async {
    controller.dispose();
    gateway.dispose();
    await database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  AniyomiMangaBackend languageBackend(String id, String language) =>
      AniyomiMangaBackend(
        gateway: gateway,
        isAvailable: () => approved,
        source: AniyomiRuntimeSource(
          extensionId: 'aniyomi:manga:fixture.source',
          id: id,
          name: 'Fixture $id',
          kind: AniyomiMediaKind.manga,
          language: language,
          apiVersion: '1.6',
        ),
      );

  test(
    'all matching sources search together without contacting other languages',
    () async {
      controller.syncNativeSources([
        backend,
        languageBackend('124', 'en-GB'),
        languageBackend('125', 'fr'),
        languageBackend('126', 'ja'),
        languageBackend('127', 'all'),
        languageBackend('128', 'unknown'),
      ]);
      expect(controller.state.enabledSources, hasLength(6));
      expect(controller.state.searchSources, hasLength(2));
      expect(await controller.search('steins'), isTrue);
      expect(searchSourceIds, unorderedEquals(['123', '124']));
      expect(
        controller.state.results.map((item) => item.language),
        unorderedEquals(['en', 'en-GB']),
      );
      expect(controller.state.sourceStatuses, hasLength(2));
    },
  );

  for (final language in AppLanguage.values) {
    test('search uses the ${language.code} interface language', () async {
      controller.syncNativeSources([
        for (final candidate in AppLanguage.values)
          languageBackend('${candidate.index + 200}', candidate.code),
      ]);
      controller.setSearchLanguage(language);
      expect(await controller.search('steins'), isTrue);
      expect(searchSourceIds, ['${language.index + 200}']);
      expect(controller.state.results.single.language, language.code);
    });
  }

  test(
    'no matching source gives guidance rather than searching another language',
    () async {
      controller.syncNativeSources([backend]);
      controller.setSearchLanguage(AppLanguage.german);
      expect(await controller.search('steins'), isFalse);
      expect(searchSourceIds, isEmpty);
      expect(controller.state.error, contains('match your app language'));
      expect(controller.state.sourceStatuses, isEmpty);
      expect(controller.state.enabledSources, hasLength(1));
    },
  );

  test('a source selection cannot bypass the language filter', () {
    final french = languageBackend('124', 'fr');
    controller.syncNativeSources([backend, french]);
    controller.selectProvider(french.id);
    expect(controller.state.selectedProviderId, isNull);
    controller.selectProvider(backend.id);
    expect(controller.state.selectedProviderId, backend.id);
    controller.setSearchLanguage(AppLanguage.french);
    expect(controller.state.selectedProviderId, isNull);
    expect(controller.state.searchSources.single.id, french.id);
  });

  test(
    'language changes refresh the query and reject late old-language results',
    () async {
      controller.syncNativeSources([backend, languageBackend('124', 'fr')]);
      final oldResponse = Completer<Map<String, Object?>>();
      delayedSearch = oldResponse;
      final oldSearch = controller.search('steins');
      while (searchSourceIds.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      delayedSearch = null;
      controller.setSearchLanguage(AppLanguage.french);
      expect(await oldSearch, isFalse);
      for (
        var attempt = 0;
        attempt < 100 && controller.state.searching;
        attempt++
      ) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(controller.state.searching, isFalse);
      expect(controller.state.results.single.language, 'fr');
      expect(searchSourceIds, ['123', '124']);
      oldResponse.complete({
        'ok': true,
        'data': {
          'items': [
            {'url': '/stale', 'title': 'Old English result'},
          ],
          'hasNextPage': false,
        },
      });
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.results.single.language, 'fr');
      expect(controller.state.query, 'steins');
    },
  );

  test(
    'saved titles still load chapters after switching the search language',
    () async {
      controller.syncNativeSources([backend]);
      await controller.search('steins');
      final title = controller.state.results.single;
      controller.setSearchLanguage(AppLanguage.french);
      expect(await controller.chapters(title), hasLength(2));
      expect(controller.state.enabledSources.single.id, backend.id);
      expect(controller.state.searchSources, isEmpty);
    },
  );

  test('feature disable and re-enable retain the selected search language', () {
    controller.setFeatureAvailable(false);
    controller.setSearchLanguage(AppLanguage.portuguese);
    controller.setFeatureAvailable(true);
    controller.syncNativeSources([backend, languageBackend('124', 'pt-BR')]);
    expect(controller.state.searchLanguage, AppLanguage.portuguese);
    expect(controller.state.searchSources.single.language, 'pt-BR');
  });

  test(
    'main hub searches native sources, opens chapters, saves and downloads opaque pages',
    () async {
      controller.syncNativeSources([backend]);
      expect(controller.state.enabledSources.single.name, 'Fixture manga');
      expect(await controller.search('steins'), isTrue);
      expect(controller.state.error, isNull);
      final title = controller.state.results.single;
      expect(title.image, isNull);
      expect(title.imageResource, isA<MangaOpaquePageResource>());
      final chapters = await controller.chapters(title);
      expect(chapters.map((c) => c.chapter), ['1', '2']);
      final metadata = controller.metadataFor(title)!;
      expect(metadata.description, 'A time travel story.');
      expect(metadata.author, 'Fixture author');
      expect(metadata.artist, 'Fixture artist');
      expect(metadata.genre, 'Science fiction');
      expect(metadata.statusLabel, 'Completed');
      expect(operations, ['search', 'details', 'chapters']);
      final reader = await controller.buildReaderRequest(
        title,
        chapters.first,
        chapterList: chapters,
      );
      expect(reader.origin, MangaReaderOrigin.aniyomi);
      expect(reader.coverUri, isNull);
      expect(
        await reader.resolveDiscordArtwork!(),
        'https://covers.example.com/steins.jpg',
      );
      expect(reader.pages.single.resource, isA<MangaOpaquePageResource>());
      expect(
        await (reader.pages.single.resource as MangaOpaquePageResource)
            .loadImage(),
        [1, 2, 3],
      );
      expect((await reader.resolveNextChapter!())!.chapterNumber, 2);
      final download = await controller.buildDownloadRequest(
        title,
        chapters.first,
      );
      final page =
          (download.acquisition as MangaReadingOrderAcquisition).pages.single;
      expect(page.uri, isNull);
      expect(page.headers, isEmpty);
      expect(page.opaqueResource, isNotNull);
      final saved = (await store.libraryEntries('owner.test')).single;
      expect(saved.metadata['kind'], 'aniyomi-manga-extension');
      expect(saved.coverUri, isNull);
      expect(saved.metadata.toString(), isNot(contains('covers.example.com')));
      expect(saved.metadata.toString(), isNot(contains('/title/steins')));
      expect(
        saved.metadata.toString(),
        isNot(contains('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')),
      );
      final reopened = await controller.openLibraryEntry(saved);
      expect(reopened!.id, title.id);
      final rows = await store.extensionLibraryUpdatePage('owner.test');
      expect(rows.entries, hasLength(1));
      controller.syncInstalled(
        [],
      ); // An unrelated Seanime refresh must retain native selection.
      controller.selectProvider(backend.id);
      controller.syncInstalled([]);
      expect(controller.state.selectedProviderId, backend.id);
      expect(
        await controller.resolveDownload(
          MangaDownloadJob(
            id: download.jobId,
            sourceId: download.sourceId,
            entryId: download.publicationId,
            chapterId: download.chapterId,
            seriesTitle: download.seriesTitle,
            chapterLabel: download.chapterTitle,
            status: MangaDownloadJobStatus.failed,
            relativeDirectory: 'fixture',
            completedPages: 0,
            receivedBytes: 0,
            queuePosition: 0,
            retryCount: 0,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ),
        isA<MangaAcquisitionRequest>(),
      );
      approved = false;
      controller.syncNativeSources([]);
      expect(controller.state.enabledSources, isEmpty);
      expect(controller.state.selectedProviderId, isNull);
      await expectLater(controller.chapters(title), throwsStateError);
      await expectLater(
        (reader.pages.single.resource as MangaOpaquePageResource).loadImage(),
        throwsA(isA<AniyomiFailure>()),
      );
      expect(
        operations,
        containsAllInOrder(['search', 'details', 'chapters', 'pages']),
      );
    },
  );

  test(
    'expired private chapter context refreshes once with the exact chapter and 25 second page budget',
    () async {
      controller.syncNativeSources([backend]);
      await controller.search('steins');
      final title = controller.state.results.single;
      final chapters = await controller.chapters(title);
      pageFailures.add('manga_chapter_state_expired');
      await controller.buildReaderRequest(
        title,
        chapters.first,
        chapterList: chapters,
      );
      expect(
        operations,
        containsAllInOrder([
          'pages',
          'sources',
          'details',
          'chapters',
          'pages',
        ]),
      );
      expect(pageArguments, hasLength(2));
      expect(
        pageArguments.map((args) => args['url']),
        everyElement('/chapter/1'),
      );
      expect(
        pageArguments.map((args) => args['title']),
        everyElement('Chapter 1'),
      );
      expect(
        pageArguments.map((args) => args['timeoutMs']),
        everyElement(25000),
      );
    },
  );

  test(
    'browser verification and timeout failures stay actionable and do not become empty readers',
    () async {
      controller.syncNativeSources([backend]);
      await controller.search('steins');
      final title = controller.state.results.single;
      final chapter = (await controller.chapters(title)).first;
      for (final failure in [
        'manga_browser_verification_required',
        'manga_browser_timeout',
        'manga_browser_unavailable',
      ]) {
        pageFailures.add(failure);
        await expectLater(
          controller.buildReaderRequest(title, chapter),
          throwsA(isA<MangaChapterAccessException>()),
        );
      }
    },
  );

  test(
    'native manga chapter downloads real PNG bytes and reopens offline after source revocation',
    () async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const ui.Rect.fromLTWH(0, 0, 2, 2),
        ui.Paint()..color = const ui.Color(0xffee255b),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(2, 2);
      imageBytes = (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      image.dispose();
      picture.dispose();
      final root = await Directory.systemTemp.createTemp(
        'tetotv-native-manga-',
      );
      addTearDown(() => root.delete(recursive: true));
      final roots = MangaStorageRoots(
        downloadedPages: await Directory('${root.path}/pages').create(),
        extractedArchives: await Directory('${root.path}/archives').create(),
      );
      final service = MangaAcquisitionService.withDependencies(
        persistence: MangaStoreAcquisitionPersistence(store),
        storageRoots: roots,
        credentialHeaders: (_) async => throw StateError(
          'Opaque downloads must not ask for account credentials.',
        ),
        validateTarget: (_) async =>
            throw StateError('Opaque downloads must not expose URLs to Dart.'),
      );
      controller.syncNativeSources([backend]);
      await controller.search('steins');
      final title = controller.state.results.single;
      final chapter = (await controller.chapters(title)).first;
      final request = await controller.buildDownloadRequest(title, chapter);
      final completed = await service.start(request).completed;
      expect(
        completed.pages.single.resource,
        isA<MangaTrustedLocalPageResource>(),
      );
      approved = false;
      await gateway.configure(false, revokeApprovals: false);
      controller.syncNativeSources([]);
      final before = operations.length;
      final offline = (await service.openCompleted(request.jobId))!;
      expect(operations, hasLength(before));
      final file = roots.resolvePage(
        offline.pages.single.resource as MangaTrustedLocalPageResource,
      );
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 2);
      expect(frame.image.height, 2);
      frame.image.dispose();
      codec.dispose();
      final persisted = (await store.downloadPages(
        request.jobId,
      )).single.toString();
      expect(persisted, isNot(contains('imageCapability')));
    },
  );

  test(
    'hub provider listens to native inventory instead of only Seanime installs',
    () async {
      final native = _NativeInventory(gateway)..publish([backend.source]);
      final scope = ProviderContainer(
        overrides: [
          mangaOwnerKeyProvider.overrideWith((_) async => 'owner.test'),
          mangaFeatureAvailableProvider.overrideWithValue(true),
          aniyomiMangaEnabledProvider.overrideWithValue(true),
          aniyomiGatewayProvider.overrideWithValue(gateway),
          aniyomiControllerProvider.overrideWith((_) => native),
          addonStoreProvider.overrideWithValue(_NoopAddonStore()),
          mangaStoreProvider.overrideWithValue(store),
          mangaExtensionIdentityStoreProvider.overrideWithValue(
            _IdentityStore(),
          ),
          marketplaceControllerProvider.overrideWith(
            (_) => _EmptyMarketplace(),
          ),
          settingsPreferencesProvider.overrideWith(
            (_) => _LanguagePreferences(),
          ),
        ],
      );
      addTearDown(scope.dispose);
      expect(
        scope.read(mangaExtensionControllerProvider).enabledSources.single.name,
        'Fixture manga',
      );
      final hub = scope.read(mangaExtensionControllerProvider.notifier);
      expect(await hub.search('steins'), isTrue);
      native.publish([]);
      expect(
        scope.read(mangaExtensionControllerProvider).enabledSources,
        isEmpty,
      );
      expect(scope.read(mangaExtensionControllerProvider).results, isEmpty);
    },
  );

  test(
    'hub follows app-language preferences without losing source inventory',
    () {
      final french = languageBackend('124', 'fr');
      final native = _NativeInventory(gateway)
        ..publish([backend.source, french.source]);
      final preferences = _LanguagePreferences();
      final scope = ProviderContainer(
        overrides: [
          mangaOwnerKeyProvider.overrideWith((_) async => 'owner.test'),
          mangaFeatureAvailableProvider.overrideWithValue(true),
          aniyomiMangaEnabledProvider.overrideWithValue(true),
          aniyomiGatewayProvider.overrideWithValue(gateway),
          aniyomiControllerProvider.overrideWith((_) => native),
          addonStoreProvider.overrideWithValue(_NoopAddonStore()),
          mangaStoreProvider.overrideWithValue(store),
          mangaExtensionIdentityStoreProvider.overrideWithValue(
            _IdentityStore(),
          ),
          marketplaceControllerProvider.overrideWith(
            (_) => _EmptyMarketplace(),
          ),
          settingsPreferencesProvider.overrideWith((_) => preferences),
        ],
      );
      addTearDown(scope.dispose);
      expect(
        scope
            .read(mangaExtensionControllerProvider)
            .searchSources
            .single
            .language,
        'en',
      );
      preferences.choose(AppLanguage.french);
      expect(
        scope
            .read(mangaExtensionControllerProvider)
            .searchSources
            .single
            .language,
        'fr',
      );
      expect(
        scope.read(mangaExtensionControllerProvider).enabledSources,
        hasLength(2),
      );
      expect(searchSourceIds, isEmpty);
    },
  );

  test(
    'revoking a native source cancels an in-flight hub search without stale results',
    () async {
      controller.syncNativeSources([backend]);
      delayedSearch = Completer();
      final search = controller.search('steins');
      while (!operations.contains('search')) {
        await Future<void>.delayed(Duration.zero);
      }
      approved = false;
      controller.syncNativeSources([]);
      expect(await search, isFalse);
      delayedSearch!.complete({
        'ok': true,
        'data': {'items': [], 'hasNextPage': false},
      });
      expect(controller.state.results, isEmpty);
      expect(controller.state.searching, isFalse);
    },
  );

  test(
    'cold hub discovers native sources before declaring no installed extensions',
    () async {
      controller.dispose();
      controller = MangaExtensionController(
        addonStore: _NoopAddonStore(),
        mangaStore: store,
        identityStore: _IdentityStore(),
        ownerKey: () async => 'owner.test',
        ensureNativeSources: () async =>
            controller.syncNativeSources([backend]),
      );
      expect(await controller.search('steins'), isTrue);
      expect(controller.state.results.single.title, 'Steins;Gate');
    },
  );

  test(
    'a source selection during cold discovery cannot revive an older search',
    () async {
      final startup = Completer<void>();
      controller.dispose();
      controller = MangaExtensionController(
        addonStore: _NoopAddonStore(),
        mangaStore: store,
        identityStore: _IdentityStore(),
        ownerKey: () async => 'owner.test',
        ensureNativeSources: () async {
          await startup.future;
          controller.syncNativeSources([backend]);
        },
      );
      final pending = controller.search('old query');
      controller.selectProvider(null);
      startup.complete();
      expect(await pending, isFalse);
      expect(operations, isEmpty);
      expect(controller.state.searching, isFalse);
    },
  );
}

class _NoopAddonStore extends AddonStore {
  _NoopAddonStore() : super(TetoTvDatabase.instance);
  @override
  Future<Map<String, ProviderHealth>> providerHealth() async => {};
}

class _LanguagePreferences extends SettingsPreferencesController {
  _LanguagePreferences() : super(const FlutterSecureStorage());
  @override
  Future<void> load() async {}
  void choose(AppLanguage language) {
    state = state.copyWith(interfaceLanguage: language);
  }
}

class _NativeInventory extends AniyomiController {
  _NativeInventory(AniyomiGateway gateway)
    : super(
        gateway: gateway,
        client: AniyomiRepositoryClient(),
        storage: const FlutterSecureStorage(),
      );
  void publish(List<AniyomiRuntimeSource> sources) {
    state = state.copyWith(sources: sources);
  }

  @override
  Future<void> initialize() async {}
}

class _EmptyMarketplace extends MarketplaceController {
  _EmptyMarketplace()
    : super(_NoopAddonStore(), MarketplaceClient(_NoopAddonStore()));
  @override
  Future<void> load() async {}
}

class _IdentityStore implements MangaExtensionIdentityStore {
  final values = <String, String>{};
  String key(String owner, String source, String entry) =>
      '$owner/$source/$entry';
  @override
  Future<void> write({
    required String ownerKey,
    required String sourceId,
    required String entryId,
    required String mangaId,
  }) async => values[key(ownerKey, sourceId, entryId)] = mangaId;
  @override
  Future<String?> read({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async => values[key(ownerKey, sourceId, entryId)];
  @override
  Future<void> delete({
    required String ownerKey,
    required String sourceId,
    required String entryId,
  }) async {
    values.remove(key(ownerKey, sourceId, entryId));
  }
}
