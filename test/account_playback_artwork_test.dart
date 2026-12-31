import 'dart:async';
import 'dart:io';

import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/application/account_playback_artwork_provider.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _file = (
  name:
      'BLEACH.Thousand.Year.Blood.War.S01E47.THE.END.2.1080p.DSNP.WEB-DL.DUAL.AAC2.0.H.264-VARYG.mkv',
  container: 'BLEACH Thousand Year Blood War',
);
const _cover =
    'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/test.jpg';
const _partCover = 'https://cdn.myanimelist.net/images/anime/test.jpg';
const _base = AnimeSummary(
  id: 100,
  title: 'BLEACH: Thousand-Year Blood War',
  description: '',
  episodes: 13,
  score: 8,
  coverImageUrl: _cover,
);

void main() {
  for (final sample in [
    (
      filename: 'Example.Adventure.S01E47.Final.1080p.WEB-DL.mkv',
      title: 'Example Adventure',
    ),
    (
      filename: '[Group] Example Adventure - 47 [1080p].mkv',
      title: 'Example Adventure',
    ),
    (
      filename: 'Example.Adventure.S02E47.1080p.WEB-DL.mkv',
      title: 'Example Adventure Season 2',
    ),
  ]) {
    test('generic continuing-count artwork: ${sample.filename}', () async {
      final container = ProviderContainer(
        overrides: [
          automaticCachedDownloadMatchProvider.overrideWith(
            (ref, file) async => null,
          ),
          searchAnimeProvider.overrideWith(
            (ref, query) async => [
              AnimeSummary(
                id: 321,
                title: sample.title,
                description: '',
                episodes: 12,
                score: 8,
                coverImageUrl: _cover,
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(
          accountPlaybackArtworkProvider((
            name: sample.filename,
            container: sample.title,
          )).future,
        ),
        _cover,
      );
    });
  }

  test(
    'provided BLEACH E47 file finds a poster without claiming an episode match',
    () async {
      final queries = <String>[];
      final container = ProviderContainer(
        overrides: [
          automaticCachedDownloadMatchProvider.overrideWith(
            (ref, file) async => null,
          ),
          searchAnimeProvider.overrideWith((ref, query) async {
            queries.add(query);
            return [_base];
          }),
        ],
      );
      addTearDown(container.dispose);
      final artwork = await container.read(
        accountPlaybackArtworkProvider(_file).future,
      );
      expect(artwork, _cover);
      expect(queries, ['bleach thousand year blood war']);
      expect(queries.join(), isNot(contains('VARYG')));
      expect(
        uniqueDownloadEpisodeMatch(DownloadFilenameHint.parse(_file.name)!, [
          _base,
        ]),
        isNull,
      );
      final request = _request();
      expect(request.watchPartyIdentity, isNull);
      expect(request.isolation.animeTrackingEnabled, isFalse);
      expect(request.isolation.animeCheckpointEnabled, isFalse);
      expect(request.isolation.nextEpisodeEnabled, isFalse);
    },
  );

  test(
    'identity-checked split part artwork wins over the base series',
    () async {
      var searched = false;
      final container = ProviderContainer(
        overrides: [
          automaticCachedDownloadMatchProvider.overrideWith(
            (ref, file) async => const DownloadEpisodeMatch(
              EpisodeReference(
                anilistMediaId: 200,
                title: 'BLEACH: Thousand-Year Blood War - The Calamity',
                episode: 7,
                coverImageUrl: _partCover,
              ),
            ),
          ),
          searchAnimeProvider.overrideWith((ref, query) async {
            searched = true;
            return [_base];
          }),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(accountPlaybackArtworkProvider(_file).future),
        _partCover,
      );
      expect(searched, isFalse);
    },
  );

  test('ambiguous exact titles do not pick the first poster', () async {
    final container = ProviderContainer(
      overrides: [
        automaticCachedDownloadMatchProvider.overrideWith(
          (ref, file) async => null,
        ),
        searchAnimeProvider.overrideWith(
          (ref, query) async => [
            _base,
            const AnimeSummary(
              id: 101,
              title: 'BLEACH: Thousand-Year Blood War',
              description: '',
              episodes: 13,
              score: 8,
              coverImageUrl: _partCover,
            ),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(accountPlaybackArtworkProvider(_file).future),
      isNull,
    );
  });

  test('optional lookup failure is fail-open', () async {
    final container = ProviderContainer(
      overrides: [
        automaticCachedDownloadMatchProvider.overrideWith(
          (ref, file) async => null,
        ),
        searchAnimeProvider.overrideWith(
          (ref, query) async => throw StateError('offline'),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(accountPlaybackArtworkProvider(_file).future),
      isNull,
    );
  });

  test(
    'a pending lookup does not require awaiting before player construction',
    () async {
      final lookup = Completer<DownloadEpisodeMatch?>();
      final container = ProviderContainer(
        overrides: [
          automaticCachedDownloadMatchProvider.overrideWith(
            (ref, file) => lookup.future,
          ),
          searchAnimeProvider.overrideWith((ref, query) async => [_base]),
        ],
      );
      final subscription = container.listen(
        accountPlaybackArtworkProvider(_file),
        (_, _) {},
      );
      expect(subscription.read().isLoading, isTrue);
      lookup.complete(null);
      expect(
        await container.read(accountPlaybackArtworkProvider(_file).future),
        _cover,
      );
      subscription.close();
      container.dispose();
      final source = File(
        'lib/features/player/presentation/tv_player_screen.dart',
      ).readAsStringSync();
      final listener = source.substring(
        source.indexOf('void _listenForPresenceArtwork()'),
        source.indexOf('Future<void> _loadPausedHudMetadata()'),
      );
      expect(listener, contains('ref.listenManual('));
      expect(listener, isNot(contains('await ')));
      expect(listener, contains('!mounted ||'));
      expect(listener, contains('_playerReleasedForHandoff'));
    },
  );

  test(
    'private libraries and unsafe filenames never trigger public lookup',
    () {
      for (final provider in [
        'library-plex',
        'library-jellyfin',
        'library-device',
        'offline-download',
      ]) {
        expect(
          canLookUpAccountPlaybackArtwork(_request(provider: provider)),
          isFalse,
        );
      }
      for (final name in [
        'https://private.example/video.mkv?token=secret',
        'Unknown.mkv',
        'Show.S01E01-E02.mkv',
      ]) {
        expect(canLookUpAccountPlaybackArtwork(_request(title: name)), isFalse);
      }
      expect(canLookUpAccountPlaybackArtwork(_request()), isTrue);
    },
  );

  test('only credential-free catalog CDN images may be published', () {
    for (final value in [
      'http://s4.anilist.co/test.jpg',
      'https://user:secret@s4.anilist.co/test.jpg',
      'https://s4.anilist.co/test.jpg?token=secret',
      'https://s4.anilist.co/test.jpg#secret',
      'https://192.168.1.4/poster.jpg',
      'https://plex.example/poster.jpg',
      'https://s4.anilist.co.evil.example/test.jpg',
      'https://s4.anilist.co:8443/test.jpg',
    ]) {
      expect(safeAccountPlaybackArtwork(value), isNull, reason: value);
    }
    expect(safeAccountPlaybackArtwork(_cover), _cover);
    expect(safeAccountPlaybackArtwork(_partCover), _partCover);
  });
}

LibraryPlaybackRequest _request({
  String provider = 'account-realdebrid',
  String? title,
}) => LibraryPlaybackRequest(
  source: Uri.parse('https://private.example/video'),
  title: title ?? _file.name,
  releaseName: _file.container,
  streamLabel: 'private',
  checkpointKey: 'private',
  timelineIdentity: 'private',
  sourceProviderId: provider,
);
