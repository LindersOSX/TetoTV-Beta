import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/application/account_playback_artwork_provider.dart';
import 'package:anime_tv/features/player/application/playback_presence_artwork_provider.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_metadata.dart';
import 'package:anime_tv/features/player/domain/playback_presence_presentation.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _filename =
    'BLEACH.Thousand.Year.Blood.War.S01E47.THE.END.2.1080p.DSNP.WEB-DL.mkv';
const _baseTitle = 'BLEACH: Thousand-Year Blood War';
const _partTitle = 'BLEACH: Thousand-Year Blood War - The Calamity';
const _romajiTitle = 'BLEACH: Sennen Kessen-hen - Kashin-tan';
const _cover =
    'https://s4.anilist.co/file/anilistcdn/media/anime/cover/part.jpg';
const _base = AnimeSummary(
  id: 80,
  title: _baseTitle,
  description: '',
  episodes: 13,
  score: 8,
  format: 'TV',
  coverImageUrl: 'https://s4.anilist.co/base.jpg',
);
const _part = AnimeSummary(
  id: 90,
  title: _partTitle,
  titleEnglish: _partTitle,
  titleRomaji: _romajiTitle,
  description: '',
  episodes: 12,
  score: 8,
  format: 'TV',
  coverImageUrl: _cover,
);
const _unrelatedCatalog = EpisodeReference(
  anilistMediaId: 500,
  title: 'Unrelated show behind the Cached tab',
  episode: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a repeated number-only filename is not batch metadata', () {
    expect(DownloadFilenameHint.parse('07.mkv', container: '07.mkv'), isNull);
    expect(DownloadFilenameHint.parse('07.mkv', container: '86')?.title, '86');
    final metadata = _metadata(
      _request(title: '07.mkv', container: '07.mkv'),
      null,
    );
    expect(metadata.shareDiscordPresence, isFalse);
    expect(metadata.episode, 0);
  });

  for (final service in DebridService.values) {
    for (final downloadsEnabled in [true, false]) {
      test(
        '${service.displayName} cached split part matches Downloads with Downloads $downloadsEnabled',
        () async {
          final ids = <int>[];
          final container = ProviderContainer(
            overrides: [
              downloadLibraryEnabledProvider.overrideWithValue(
                downloadsEnabled,
              ),
              searchAnimeProvider.overrideWith(
                (ref, query) async => [_base, _part],
              ),
              downloadEpisodeMetadataProvider.overrideWith((ref, id) async {
                ids.add(id);
                return id == _part.id
                    ? {
                        7: const CatalogEpisodeMetadata(
                          episode: 7,
                          title: 'THE END 2',
                          tvdbShowId: 74796,
                          tvdbSeasonNumber: 17,
                          tvdbEpisodeNumber: 47,
                        ),
                      }
                    : {};
              }),
              animeDetailsProvider.overrideWith((ref, id) async {
                expect(id, _part.id);
                return _part;
              }),
            ],
          );
          addTearDown(container.dispose);
          final request = _request(service: service);
          final cached = await container.read(
            playbackPresencePresentationProvider((
              catalogMediaId: _unrelatedCatalog.anilistMediaId,
              libraryRequest: request,
            )).future,
          );
          expect(ids.toSet(), {_base.id, _part.id});
          expect(cached?.artworkUrl, _cover);
          expect(
            cached?.episode,
            7,
            reason: 'absolute file 47 maps to part episode 7',
          );

          // The Downloads dialog uses the same matcher. Persisting its choice
          // removes covers and localized variants, which exact-ID hydration
          // must restore without another title/season search.
          final matched = await container.read(
            automaticCachedDownloadMatchProvider((
              name: _filename,
              container: _baseTitle,
            )).future,
          );
          final saved = DownloadEpisodeMatch.fromJson(
            matched!.toJson(),
          )!.episode!;
          expect(saved.coverImageUrl, isNull);
          final downloaded = await container.read(
            playbackPresencePresentationProvider((
              catalogMediaId: saved.anilistMediaId,
              libraryRequest: null,
            )).future,
          );
          for (final preference in TitleLanguagePreference.values) {
            final cachedMetadata = playbackPresenceMetadata(
              catalogEpisode: _unrelatedCatalog,
              libraryRequest: request,
              titlePreference: preference,
              presentation: cached,
            );
            final downloadedMetadata = playbackPresenceMetadata(
              catalogEpisode: saved,
              titlePreference: preference,
              presentation: downloaded,
            );
            expect(cachedMetadata.title, downloadedMetadata.title);
            expect(
              cachedMetadata.title,
              preference == TitleLanguagePreference.english
                  ? _partTitle
                  : _romajiTitle,
            );
            expect(cachedMetadata.episode, downloadedMetadata.episode);
            expect(cachedMetadata.episode, 7);
            expect(cachedMetadata.shareDiscordPresence, isTrue);
            expect(cached?.artworkUrl, downloaded?.artworkUrl);
          }
          expect(request.watchPartyIdentity, isNull);
          expect(request.isolation.animeTrackingEnabled, isFalse);
          expect(request.isolation.animeCheckpointEnabled, isFalse);
          expect(request.isolation.nextEpisodeEnabled, isFalse);
        },
      );
    }
  }

  test(
    'split-part presentation is generic, not a BLEACH title special case',
    () async {
      const sequel = AnimeSummary(
        id: 300,
        title: 'Example Journey - New Horizon',
        description: '',
        episodes: 12,
        score: 8,
        format: 'TV',
        coverImageUrl: _cover,
      );
      final container = ProviderContainer(
        overrides: [
          searchAnimeProvider.overrideWith((ref, query) async => [sequel]),
          downloadEpisodeMetadataProvider.overrideWith(
            (ref, id) async => {
              6: const CatalogEpisodeMetadata(
                episode: 6,
                tvdbShowId: 123,
                tvdbSeasonNumber: 1,
                tvdbEpisodeNumber: 30,
              ),
            },
          ),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(
        accountPlaybackPresentationProvider((
          name: 'Example.Journey.S01E30.1080p.mkv',
          container: 'Example Journey',
        )).future,
      );
      expect(result?.title, sequel.title);
      expect(result?.episode, 6);
      expect(result?.artworkUrl, _cover);
    },
  );

  for (final catalogResult in ['recovered', 'offline', 'wrong-id']) {
    test(
      'confirmed part with missing artwork remains correct: $catalogResult',
      () async {
        final queried = <int>[];
        final container = ProviderContainer(
          overrides: [
            automaticCachedDownloadMatchProvider.overrideWith(
              (ref, file) async => const DownloadEpisodeMatch(
                EpisodeReference(
                  anilistMediaId: 90,
                  title: _partTitle,
                  episode: 7,
                ),
              ),
            ),
            searchAnimeProvider.overrideWith((ref, query) async {
              fail('Never replace a confirmed part with a base-series search.');
            }),
            animeDetailsProvider.overrideWith((ref, id) async {
              queried.add(id);
              if (catalogResult == 'offline') {
                throw StateError('catalog offline');
              }
              return catalogResult == 'wrong-id' ? _base : _part;
            }),
          ],
        );
        addTearDown(container.dispose);
        final request = _request();
        final result = await container.read(
          playbackPresencePresentationProvider((
            catalogMediaId: 500,
            libraryRequest: request,
          )).future,
        );
        final metadata = _metadata(request, result);
        expect(metadata.title, _partTitle);
        expect(metadata.episode, 7);
        expect(
          result?.artworkUrl,
          catalogResult == 'recovered' ? _cover : isNull,
        );
        expect(queried, [90]);
      },
    );
  }

  test(
    'title-only recovery never turns a poster probe into Episode 1',
    () async {
      final container = ProviderContainer(
        overrides: [
          automaticCachedDownloadMatchProvider.overrideWith(
            (ref, file) async => null,
          ),
          searchAnimeProvider.overrideWith((ref, query) async => [_base]),
        ],
      );
      addTearDown(container.dispose);
      final request = _request();
      final result = await container.read(
        playbackPresencePresentationProvider((
          catalogMediaId: 500,
          libraryRequest: request,
        )).future,
      );
      expect(result?.title, _baseTitle);
      expect(result?.episode, isNull);
      expect(_metadata(request, result).episode, 47);
    },
  );

  test(
    'number-only batch files use the same container-aware title and artwork',
    () async {
      final request = _request(title: '07.mkv', container: _partTitle);
      expect(canLookUpAccountPlaybackArtwork(request), isTrue);
      final container = ProviderContainer(
        overrides: [
          searchAnimeProvider.overrideWith((ref, query) async => [_part]),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(
        playbackPresencePresentationProvider((
          catalogMediaId: 500,
          libraryRequest: request,
        )).future,
      );
      expect(_metadata(request, result).title, _partTitle);
      expect(_metadata(request, result).episode, 7);
      expect(result?.artworkUrl, _cover);
    },
  );

  test(
    'explicit public account identity is hydrated by ID even without a filename hint',
    () async {
      final container = ProviderContainer(
        overrides: [
          animeDetailsProvider.overrideWith((ref, id) async {
            expect(id, 90);
            return _part;
          }),
          accountPlaybackPresentationProvider.overrideWith((ref, file) async {
            fail('A confirmed public identity must not be rematched.');
          }),
        ],
      );
      addTearDown(container.dispose);
      final request = _request(
        title: 'Selected video',
        identity: LibraryWatchPartyIdentity(
          anilistMediaId: 90,
          title: _partTitle,
          episode: 7,
        ),
      );
      final result = await container.read(
        playbackPresencePresentationProvider((
          catalogMediaId: 500,
          libraryRequest: request,
        )).future,
      );
      expect(_metadata(request, result).title, _partTitle);
      expect(_metadata(request, result).episode, 7);
      expect(result?.artworkUrl, _cover);
    },
  );

  test('private libraries cannot consume recovered public presentation', () {
    final result = presencePresentationFromAnime(_part, episode: 7);
    for (final provider in [
      'library-plex',
      'library-jellyfin',
      'library-device',
      'offline-download',
    ]) {
      final request = LibraryPlaybackRequest(
        source: Uri.parse('https://private.invalid/video'),
        title: 'Private title',
        releaseName: _baseTitle,
        streamLabel: 'Private',
        checkpointKey: 'private',
        timelineIdentity: 'private',
        sourceProviderId: provider,
      );
      final metadata = _metadata(request, result);
      expect(metadata.title, 'Private title');
      expect(metadata.episode, 0);
      expect(metadata.shareDiscordPresence, isFalse);
    }
  });

  test('unsafe or ambiguous account labels cannot use recovered metadata', () {
    final result = presencePresentationFromAnime(_part, episode: 7);
    for (final title in [
      'https://private.invalid/video?secret=test',
      'Show.S01E01-E02.mkv',
      'Show\u007f.S01E47.mkv',
    ]) {
      final request = _request(title: title);
      final metadata = _metadata(request, result);
      expect(metadata.title, 'Private media');
      expect(metadata.episode, 0);
      expect(metadata.shareDiscordPresence, isFalse);
    }
    const unsafe = PlaybackPresencePresentation(
      title: _partTitle,
      titleEnglish: 'https://private.invalid/token',
      titleRomaji: 'Invalid\nTitle',
    );
    expect(_metadata(_request(), unsafe).title, _partTitle);
  });

  test(
    'recovered part title, episode and cover reach the real Android presence payload',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('dev.tetotv/android_tv');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      final presentation = presencePresentationFromAnime(_part, episode: 7);
      final metadata = _metadata(_request(), presentation);
      await AndroidTvBridge.instance.updateMediaSession(
        title: metadata.title,
        episode: metadata.episode,
        shareDiscordPresence: metadata.shareDiscordPresence,
        artworkUrl: presentation.artworkUrl,
        position: const Duration(seconds: 43),
        duration: const Duration(minutes: 24),
        playing: false,
      );
      final payload = calls.single.arguments as Map<Object?, Object?>;
      expect(payload['title'], _partTitle);
      expect(payload['episode'], 7);
      expect(payload['subtitle'], 'Episode 7');
      expect(payload['artworkUrl'], _cover);
      expect(payload['playing'], isFalse);
      expect(payload['positionMs'], 43000);
      expect(payload['shareDiscordPresence'], isTrue);
      expect(payload.values.join(' '), isNot(contains(_filename)));
      expect(payload, isNot(contains('source')));
    },
  );
}

LibraryPlaybackRequest _request({
  DebridService service = DebridService.realDebrid,
  String title = _filename,
  String container = _baseTitle,
  LibraryWatchPartyIdentity? identity,
}) => LibraryPlaybackRequest(
  source: Uri.parse('https://private.invalid/video'),
  title: title,
  releaseName: container,
  streamLabel: 'Private',
  checkpointKey: 'private',
  timelineIdentity: 'private',
  sourceProviderId: 'account-${service.slug}',
  watchPartyIdentity: identity,
);

PlaybackPresenceMetadata _metadata(
  LibraryPlaybackRequest request,
  PlaybackPresencePresentation? presentation,
) => playbackPresenceMetadata(
  catalogEpisode: _unrelatedCatalog,
  libraryRequest: request,
  titlePreference: TitleLanguagePreference.english,
  presentation: presentation,
);
