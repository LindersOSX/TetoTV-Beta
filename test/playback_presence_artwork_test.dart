import 'dart:io';

import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/application/account_playback_artwork_provider.dart';
import 'package:anime_tv/features/player/application/playback_presence_artwork_provider.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _cover =
    'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/part.jpg';
const _part = AnimeSummary(
  id: 90,
  title: 'BLEACH: Thousand-Year Blood War - The Calamity',
  description: '',
  episodes: 12,
  score: 8,
  coverImageUrl: _cover,
);

void main() {
  test(
    'saved Debrid match recovers its exact split-part artwork by ID',
    () async {
      final saved = DownloadEpisodeMatch.fromJson(
        const DownloadEpisodeMatch(
          EpisodeReference(
            anilistMediaId: 90,
            malMediaId: 100,
            title: 'BLEACH: Thousand-Year Blood War - The Calamity',
            episode: 7,
            episodeCount: 12,
            coverImageUrl: _cover,
          ),
        ).toJson(),
      )!.episode!;
      // This is the persisted path which filename-only recovery missed.
      expect(saved.coverImageUrl, isNull);
      final ids = <int>[];
      final container = ProviderContainer(
        overrides: [
          animeDetailsProvider.overrideWith((ref, id) async {
            ids.add(id);
            return _part;
          }),
          searchAnimeProvider.overrideWith((ref, query) async {
            fail('A confirmed catalog match must not be rematched by title.');
          }),
          accountPlaybackPresentationProvider.overrideWith((ref, file) async {
            fail('Saved matches use catalog IDs, not private filename lookup.');
          }),
        ],
      );
      addTearDown(container.dispose);

      expect(
        await container.read(
          playbackPresenceArtworkProvider((
            catalogMediaId: saved.anilistMediaId,
            libraryRequest: null,
          )).future,
        ),
        _cover,
      );
      expect(ids, [90]);
      expect(saved.episode, 7);
      expect(saved.malMediaId, 100);
      expect(saved.coverImageUrl, isNull);
    },
  );

  test('catalog identity mismatch cannot publish another show cover', () async {
    final container = ProviderContainer(
      overrides: [animeDetailsProvider.overrideWith((ref, id) async => _part)],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(
        playbackPresenceArtworkProvider((
          catalogMediaId: 91,
          libraryRequest: null,
        )).future,
      ),
      isNull,
    );
  });

  test('optional catalog failure keeps playback available', () async {
    final container = ProviderContainer(
      overrides: [
        animeDetailsProvider.overrideWith((ref, id) async {
          throw StateError('catalog offline');
        }),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(
        playbackPresenceArtworkProvider((
          catalogMediaId: 90,
          libraryRequest: null,
        )).future,
      ),
      isNull,
    );
  });

  test('unknown IDs do not trigger public catalog requests', () async {
    final queriedIds = <int>[];
    final container = ProviderContainer(
      overrides: [
        animeDetailsProvider.overrideWith((ref, id) async {
          queriedIds.add(id);
          return _part;
        }),
      ],
    );
    addTearDown(container.dispose);
    for (final id in [null, 0, -1, 100000001]) {
      expect(
        await container.read(
          playbackPresenceArtworkProvider((
            catalogMediaId: id,
            libraryRequest: null,
          )).future,
        ),
        isNull,
      );
    }
    expect(queriedIds, isEmpty);
  });

  test(
    'private libraries cannot use an attached ID to bypass isolation',
    () async {
      final queriedIds = <int>[];
      final queriedFiles = <String>[];
      final container = ProviderContainer(
        overrides: [
          animeDetailsProvider.overrideWith((ref, id) async {
            queriedIds.add(id);
            return _part;
          }),
          accountPlaybackPresentationProvider.overrideWith((ref, file) async {
            queriedFiles.add(file.name);
            return presencePresentationFromAnime(_part);
          }),
        ],
      );
      addTearDown(container.dispose);
      for (final provider in [
        'library-plex',
        'library-jellyfin',
        'library-device',
        'offline-download',
      ]) {
        expect(
          await container.read(
            playbackPresenceArtworkProvider((
              catalogMediaId: 90,
              libraryRequest: _request(provider),
            )).future,
          ),
          isNull,
        );
      }
      expect(queriedIds, isEmpty);
      expect(queriedFiles, isEmpty);
    },
  );

  test(
    'unmatched account files retain the existing filename recovery',
    () async {
      final files = <({String name, String container})>[];
      final container = ProviderContainer(
        overrides: [
          animeDetailsProvider.overrideWith((ref, id) async {
            fail('Unmatched files must not borrow a route catalog ID.');
          }),
          accountPlaybackPresentationProvider.overrideWith((ref, file) async {
            files.add(file);
            return presencePresentationFromAnime(_part);
          }),
        ],
      );
      addTearDown(container.dispose);
      final request = _request('account-realdebrid');
      expect(
        await container.read(
          playbackPresenceArtworkProvider((
            catalogMediaId: 91,
            libraryRequest: request,
          )).future,
        ),
        _cover,
      );
      expect(files, [(name: request.title, container: request.releaseName)]);
    },
  );

  test('empty route artwork does not hide recovered artwork', () {
    expect(nonEmptyPlaybackArtwork(null), isNull);
    expect(nonEmptyPlaybackArtwork(''), isNull);
    expect(nonEmptyPlaybackArtwork(' \t '), isNull);
    expect(nonEmptyPlaybackArtwork(' $_cover '), _cover);
  });

  test('both player engines use non-blocking, lifecycle-safe recovery', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    final listener = source.substring(
      source.indexOf('void _listenForPresenceArtwork()'),
      source.indexOf('Future<void> _loadPausedHudMetadata()'),
    );
    expect(listener, contains('playbackPresencePresentationProvider(('));
    expect(listener, isNot(contains('if (_mediaSessionArtworkUrl != null)')));
    expect(listener, contains('widget.anilistMediaId ??'));
    expect(listener, contains('libraryRequest: request'));
    expect(listener, contains('ref.listenManual('));
    expect(listener, isNot(contains('await ')));
    expect(listener, contains('!mounted ||'));
    expect(listener, contains('_engineHandoffInProgress'));
    expect(listener, contains('_playerReleasedForHandoff'));
    expect(listener, contains('generation != _presencePresentationGeneration'));
    expect(listener, contains('_presencePresentationSubscription?.close()'));
    expect(listener, contains('unawaited(_updateMediaSession(force: true))'));
    expect(source, contains('presentation: _resolvedPresencePresentation'));
  });
}

LibraryPlaybackRequest _request(String provider) => LibraryPlaybackRequest(
  source: Uri.parse('https://private.example/video'),
  title: 'Example.Adventure.S01E47.1080p.mkv',
  releaseName: 'Example Adventure',
  streamLabel: 'private',
  checkpointKey: 'private',
  timelineIdentity: 'private',
  sourceProviderId: provider,
);
