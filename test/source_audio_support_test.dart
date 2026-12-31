import 'dart:convert';

import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_parser.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('explicit provider descriptions fill missing capability fields', () {
    for (final description in [
      'Stream anime in English Sub & Dub from this provider.',
      'An online streaming provider for sub/dub anime in english',
      'Online streaming provider for subbed/dubbed animes in Italian',
      'A provider for animes dubbed/subbed in Italian',
      'German sub/dubs.',
      'An online stream provider for both softsub and dub.',
    ]) {
      expect(
        sourceAudioSupportFromDescription(description),
        SourceAudioSupport.both,
        reason: description,
      );
    }
    expect(
      sourceAudioSupportFromDescription(
        'Online streaming provider for spanish subbed anime.',
      ),
      SourceAudioSupport.sub,
    );
    expect(
      sourceAudioSupportFromDescription(
        'Online streaming provider for dubbed anime.',
      ),
      SourceAudioSupport.dub,
    );
    for (final description in [
      'English',
      'English captions',
      'Provider with subtitles: English, Spanish',
      'Dub support planned',
      'Sub & Dub coming soon',
      'No sub/dub support',
      'Does not support dubbed anime',
      'Provider at https://example.com/sub/dub',
      'Submarine catalog from Dubhe',
      'dubbed anime${' ' * 2048}',
    ]) {
      expect(
        sourceAudioSupportFromDescription(description),
        SourceAudioSupport.notReported,
        reason: description,
      );
    }
  });

  test(
    'catalog description claims survive storage and obey metadata priority',
    () {
      MarketplaceAddon parse(Map<String, Object?> extra) =>
          MarketplaceAddon.tryParse({
            'id': 'fixture.description',
            'name': 'A generic provider name',
            'manifestURI': 'https://example.com/manifest.json',
            'type': 'onlinestream-provider',
            'language': 'javascript',
            'lang': 'en',
            'description':
                'An online streaming provider for sub/dub anime in english',
            ...extra,
          }, repositoryUrl: 'https://example.com/catalog.json')!;
      final both = parse({});
      expect(both.audioSupport, SourceAudioSupport.both);
      final installed = parse({'description': 'Generic provider description.'});
      expect(
        installed.withCatalogAdvisoryFrom(both).audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        both.mergeManifest(installed).audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        MarketplaceAddon.tryParse(
          both.toJson(),
          repositoryUrl: both.repositoryUrl,
        )!.audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        filterAndSortMarketplaceCatalog([
          both,
        ], audioFilter: SourceAudioFilter.both),
        [both],
      );
      expect(
        parse({'audioSupport': 'dub'}).audioSupport,
        SourceAudioSupport.dub,
      );
      expect(
        parse({'description': 'English captions'}).audioSupport,
        SourceAudioSupport.notReported,
      );
    },
  );
  test('only explicit audio declarations and separated name markers count', () {
    for (final sample in [
      ('SUB', SourceAudioSupport.sub),
      ('Dubbed', SourceAudioSupport.dub),
      ('sub_and_dub', SourceAudioSupport.both),
      ('Both', SourceAudioSupport.both),
      ('English', SourceAudioSupport.notReported),
      ('English subtitles', SourceAudioSupport.notReported),
    ]) {
      expect(
        sourceAudioSupportFromMetadata({'audioSupport': sample.$1}),
        sample.$2,
      );
    }
    expect(
      sourceAudioSupportFromMetadata({
        'supportsSub': true,
        'supportsDub': true,
      }),
      SourceAudioSupport.both,
    );
    expect(
      sourceAudioSupportFromMetadata({
        'capabilities': {'supportsDub': true},
      }),
      SourceAudioSupport.dub,
    );
    expect(
      sourceAudioSupportFromMetadata({'supportsDub': false}),
      SourceAudioSupport.notReported,
    );
    expect(
      sourceAudioSupportFromMetadata({
        'lang': 'en',
        'locale': 'en',
        'description': 'SUB and DUB',
        'subtitles': ['en'],
      }),
      SourceAudioSupport.notReported,
    );
    for (final sample in [
      'Dubhe',
      'Submarine',
      'Provider without dub',
      'Not dubbed',
      'https://example.com/dub',
    ]) {
      expect(
        sourceAudioSupportFromName(sample),
        SourceAudioSupport.notReported,
      );
    }
    expect(
      sourceAudioSupportFromName('Provider (Sub)'),
      SourceAudioSupport.sub,
    );
    expect(
      sourceAudioSupportFromName('Provider [DUB]'),
      SourceAudioSupport.dub,
    );
    expect(
      sourceAudioSupportFromName('Provider Sub + Dub'),
      SourceAudioSupport.both,
    );
    expect(
      sourceAudioSupportFromName('Both Worlds'),
      SourceAudioSupport.notReported,
    );
  });

  test('metadata is bounded and unrelated large payloads are ignored', () {
    Object value = {'supportsDub': true};
    for (var i = 0; i < 20; i++) {
      value = {'audioSupport': value};
    }
    expect(
      sourceAudioSupportFromMetadata(value),
      SourceAudioSupport.notReported,
    );
    expect(
      sourceAudioSupportFromMetadata({
        'payload': 'supportsDub' * 100000,
        'supportsSub': true,
      }),
      SourceAudioSupport.sub,
    );
    expect(
      sourceAudioSupportFromMetadata({'audioSupport': 'dub' * 10000}),
      SourceAudioSupport.notReported,
    );
  });

  test('Sub and Dub include Both while unreported is never guessed', () {
    expect(SourceAudioFilter.sub.matches(SourceAudioSupport.both), isTrue);
    expect(SourceAudioFilter.dub.matches(SourceAudioSupport.both), isTrue);
    expect(SourceAudioFilter.both.matches(SourceAudioSupport.sub), isFalse);
    expect(SourceAudioFilter.both.matches(SourceAudioSupport.both), isTrue);
    for (final filter in [
      SourceAudioFilter.sub,
      SourceAudioFilter.dub,
      SourceAudioFilter.both,
    ]) {
      expect(filter.matches(SourceAudioSupport.notReported), isFalse);
    }
    expect(
      SourceAudioFilter.notReported.matches(SourceAudioSupport.notReported),
      isTrue,
    );
  });

  test(
    'Seanime catalog metadata survives storage and manifest/status merges',
    () {
      MarketplaceAddon parse(Map<String, Object?> extra) =>
          MarketplaceAddon.tryParse({
            'id': 'fixture.audio',
            'name': 'Audio provider',
            'manifestURI': 'https://example.com/provider.json',
            'type': 'onlinestream-provider',
            'language': 'javascript',
            'lang': 'en',
            ...extra,
          }, repositoryUrl: 'https://example.com/catalog.json')!;
      final addon = parse({'audioSupport': 'both'});
      expect(addon.audioSupport, SourceAudioSupport.both);
      expect(
        MarketplaceAddon.tryParse(
          addon.toJson(),
          repositoryUrl: addon.repositoryUrl,
        )!.audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        addon.mergeManifest(parse({})).audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        addon.withCatalogStatus(reportedWorking: true).audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        parse({}).withCatalogAdvisoryFrom(addon).audioSupport,
        SourceAudioSupport.both,
      );
      expect(
        addon.mergeManifest(parse({'audioSupport': 'dub'})).audioSupport,
        SourceAudioSupport.dub,
      );
      expect(parse({}).audioSupport, SourceAudioSupport.notReported);
      final manga = parse({'type': 'manga-provider', 'audioSupport': 'both'});
      expect(
        filterAndSortMarketplaceCatalog([
          addon,
          manga,
        ], audioFilter: SourceAudioFilter.sub),
        [addon],
      );
    },
  );

  test('Aniyomi declaration and source names inform the same filter', () {
    AniyomiRepositoryExtension extension(
      String name, {
      SourceAudioSupport support = SourceAudioSupport.notReported,
      List<AniyomiRepositorySource> sources = const [],
    }) => AniyomiRepositoryExtension(
      kind: AniyomiMediaKind.anime,
      packageName: 'test.fixture.${name.hashCode.abs()}',
      name: name,
      versionName: '1.0',
      versionCode: 1,
      extensionLib: '14',
      apkUri: Uri.parse('https://example.com/provider.apk'),
      iconUri: Uri.parse('https://example.com/icon.png'),
      language: 'en',
      isNsfw: false,
      isTorrent: false,
      sources: sources,
      reportedAudioSupport: support,
    );
    final both = extension(
      'Mixed source',
      sources: const [
        AniyomiRepositorySource(
          kind: AniyomiMediaKind.anime,
          id: '1',
          name: 'Provider Sub',
          language: 'en',
        ),
        AniyomiRepositorySource(
          kind: AniyomiMediaKind.anime,
          id: '2',
          name: 'Provider Dub',
          language: 'en',
        ),
      ],
    );
    final unknown = extension('Plain English provider');
    expect(both.audioSupport, SourceAudioSupport.both);
    expect(unknown.audioSupport, SourceAudioSupport.notReported);
    expect(
      extension('Provider (Sub)', support: SourceAudioSupport.dub).audioSupport,
      SourceAudioSupport.dub,
    );
    expect(
      filterAniyomiCatalog(
        [both, unknown],
        mangaEnabled: true,
        audioFilter: SourceAudioFilter.sub,
      ),
      [both],
    );
    expect(
      filterAniyomiCatalog(
        [both, unknown],
        mangaEnabled: true,
        audioFilter: SourceAudioFilter.notReported,
      ),
      [unknown],
    );
  });

  test(
    'Aniyomi legacy catalog audio metadata remains advisory, without execution',
    () {
      final document = parseAniyomiRepository(
        jsonEncode([
          {
            'name': 'Source',
            'pkg': 'test.fixture.audio',
            'version': '14.1',
            'code': 1,
            'apk': 'audio.apk',
            'lang': 'en',
            'nsfw': 0,
            'supportsDub': true,
            'supportsSub': true,
          },
        ]),
        repositoryUri: Uri.parse('https://example.com/repo/index.min.json'),
        kind: AniyomiMediaKind.anime,
      );
      expect(document.extensions.single.audioSupport, SourceAudioSupport.both);
      expect(document.extensions.single.sources, isEmpty);
    },
  );
}
