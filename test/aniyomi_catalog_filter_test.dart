import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';

void main() {
  test(
    'inspected source capabilities drive the same browse badge and audio filter',
    () {
      final extension = _extension('en', name: 'Unreported generic provider');
      final hints = {extension.identityKey: SourceAudioSupport.both};
      expect(extension.audioSupport, SourceAudioSupport.notReported);
      expect(
        aniyomiCatalogAudioSupport(extension, hints),
        SourceAudioSupport.both,
      );
      for (final filter in [
        SourceAudioFilter.sub,
        SourceAudioFilter.dub,
        SourceAudioFilter.both,
      ]) {
        expect(
          filterAniyomiCatalog(
            [extension],
            mangaEnabled: false,
            audioFilter: filter,
            inspectedAudioSupport: hints,
          ),
          [extension],
        );
      }
      expect(
        filterAniyomiCatalog(
          [extension],
          mangaEnabled: false,
          audioFilter: SourceAudioFilter.dub,
        ),
        isEmpty,
      );
    },
  );
  test(
    'current manga API 1.6 is installable but unknown generations stay unavailable',
    () {
      for (final api in ['1.4', '1.5', '1.6']) {
        expect(
          aniyomiCatalogEntryAvailable(
            _extension('en', kind: AniyomiMediaKind.manga, api: api),
          ),
          isTrue,
        );
      }
      expect(
        aniyomiCatalogEntryAvailable(
          _extension('en', kind: AniyomiMediaKind.manga, api: '1.7'),
        ),
        isFalse,
      );
    },
  );
  test('combined filters are local and never alter installed approvals', () {
    final installed = _extension('en', name: 'Stream One', packageName: 'one');
    final adult = _extension('en', packageName: 'adult', isAdult: true);
    final torrent = _extension('en', packageName: 'torrent', isTorrent: true);
    final unsupported = _extension('es', packageName: 'new.api', api: '18');
    final catalog = [installed, adult, torrent, unsupported];
    final approvals = {installed.identityKey};
    expect(
      filterAniyomiCatalog(
        catalog,
        mangaEnabled: false,
        installedIds: approvals,
        filters: const AniyomiCatalogFilters(
          installState: AniyomiCatalogInstallFilter.installed,
        ),
      ),
      [installed],
    );
    expect(
      filterAniyomiCatalog(
        catalog,
        mangaEnabled: false,
        installedIds: approvals,
        filters: const AniyomiCatalogFilters(
          installState: AniyomiCatalogInstallFilter.notInstalled,
          hideAdult: true,
          hideUnavailable: true,
        ),
      ),
      isEmpty,
    );
    expect(
      filterAniyomiCatalog(
        catalog,
        mangaEnabled: false,
        filters: const AniyomiCatalogFilters(
          hideAdult: true,
          hideUnavailable: true,
        ),
        query: 'one stream',
        language: 'en',
      ),
      [installed],
    );
    expect(approvals, {installed.identityKey});
    expect(catalog.length, 4);
    expect(const AniyomiCatalogFilters().activeCount, 0);
    expect(
      const AniyomiCatalogFilters(
        installState: AniyomiCatalogInstallFilter.installed,
        hideAdult: true,
        hideUnavailable: true,
      ).activeCount,
      3,
    );
  });
  test('regional language groups do not alter catalog metadata', () {
    final brazilian = _extension('pt-BR');
    final portugal = _extension('pt_PT');
    final catalog = [brazilian, portugal, _extension('en')];
    expect(aniyomiCatalogLanguages(catalog, mangaEnabled: true), ['en', 'pt']);
    expect(filterAniyomiCatalog(catalog, mangaEnabled: true, language: 'PT'), [
      brazilian,
      portugal,
    ]);
    expect(brazilian.language, 'pt-BR');
    expect(portugal.language, 'pt_PT');
  });

  test(
    'multilingual sources expose explicit languages without inventing any',
    () {
      final multilingual = _extension(
        'all',
        sourceLanguages: ['en', 'es', 'all'],
      );
      final unspecified = _extension('all', sourceLanguages: ['all']);
      final catalog = [multilingual, unspecified, _extension('fr')];
      expect(aniyomiCatalogLanguages(catalog, mangaEnabled: true), [
        'all',
        'en',
        'es',
        'fr',
      ]);
      expect(
        filterAniyomiCatalog(catalog, mangaEnabled: true, language: 'en'),
        [multilingual],
      );
      expect(
        filterAniyomiCatalog(catalog, mangaEnabled: true, language: 'all'),
        [multilingual, unspecified],
      );
      expect(
        filterAniyomiCatalog(catalog, mangaEnabled: true, language: 'hi'),
        isEmpty,
      );
      expect(filterAniyomiCatalog(catalog, mangaEnabled: true), catalog);
    },
  );

  test('manga opt-out applies to options and filtered results', () {
    final manga = _extension('ja', kind: AniyomiMediaKind.manga);
    final anime = _extension('en');
    final catalog = [manga, anime];
    expect(aniyomiCatalogLanguages(catalog, mangaEnabled: false), ['en']);
    expect(filterAniyomiCatalog(catalog, mangaEnabled: false), [anime]);
    expect(
      filterAniyomiCatalog(catalog, mangaEnabled: false, language: 'ja'),
      isEmpty,
    );
    expect(aniyomiCatalogLanguages(catalog, mangaEnabled: true), ['en', 'ja']);
    expect(filterAniyomiCatalog(catalog, mangaEnabled: true), [manga, anime]);
  });

  test('search combines with language and keeps original ordering', () {
    final first = _extension('en', name: 'Example One');
    final second = _extension('es', name: 'Example Two');
    final third = _extension('en', name: 'Another');
    final catalog = List<AniyomiRepositoryExtension>.unmodifiable([
      first,
      second,
      third,
    ]);
    expect(
      filterAniyomiCatalog(
        catalog,
        mangaEnabled: true,
        language: 'en',
        query: '  eXample  ',
      ),
      [first],
    );
    expect(filterAniyomiCatalog(catalog, mangaEnabled: true), [
      first,
      second,
      third,
    ]);
  });

  test('source language tags can be searched inside multilingual APKs', () {
    final extension = _extension('all', sourceLanguages: ['pt-BR', 'en']);
    expect(
      filterAniyomiCatalog(
        [extension],
        mangaEnabled: true,
        language: 'pt',
        query: 'pt-BR',
      ),
      [extension],
    );
  });

  test('empty, unknown, future tags and case aliases remain usable', () {
    expect(aniyomiCatalogLanguageCode(''), 'unknown');
    expect(aniyomiCatalogLanguageCode('unknown'), 'unknown');
    expect(aniyomiCatalogLanguageCode('MULTI'), 'all');
    expect(aniyomiCatalogLanguageCode('  ZH_hant '), 'zh');
    final future = _extension('xx');
    expect(filterAniyomiCatalog([future], mangaEnabled: true, language: 'XX'), [
      future,
    ]);
  });
}

AniyomiRepositoryExtension _extension(
  String language, {
  String name = 'Fixture',
  AniyomiMediaKind kind = AniyomiMediaKind.anime,
  List<String> sourceLanguages = const [],
  String packageName = 'test.fixture.extension',
  bool isAdult = false,
  bool isTorrent = false,
  String api = '14',
}) => AniyomiRepositoryExtension(
  kind: kind,
  packageName: packageName,
  name: name,
  versionName: '1.0',
  versionCode: 1,
  extensionLib: api,
  apkUri: Uri.parse('https://catalog.example.test/fixture.apk'),
  iconUri: Uri.parse('https://catalog.example.test/icon.png'),
  language: language,
  isNsfw: isAdult,
  isTorrent: isTorrent,
  sources: [
    for (var i = 0; i < sourceLanguages.length; i++)
      AniyomiRepositorySource(
        kind: kind,
        id: '$i',
        name: 'Fixture source $i',
        language: sourceLanguages[i],
      ),
  ],
);
