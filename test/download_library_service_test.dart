import 'dart:async';
import 'dart:io';

import 'package:anime_tv/app/router.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/application/downloaded_episode_source_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/downloads/domain/downloaded_episode_asset.dart';
import 'package:anime_tv/features/downloads/presentation/download_library_playback.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/presentation/library_tv_player_screen.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

AnimeSummary _catalogSeason(int id) => AnimeSummary(
  id: id,
  title: 'Dandadan 2nd Season',
  description: '',
  episodes: 12,
  score: 8,
  seasonYear: 2025,
  format: 'TV',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    DownloadedPlaybackRegistry.instance.clearForTesting();
  });
  tearDown(() => DownloadedPlaybackRegistry.instance.clearForTesting());

  test(
    'automatic download matching checks the crosswalk rather than assigning episode 46 to part one',
    () async {
      final mappedIds = <int>[];
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(true),
          searchAnimeProvider.overrideWith(
            (_, query) async => [
              const AnimeSummary(
                id: 116674,
                title: 'BLEACH: Thousand-Year Blood War',
                description: '',
                episodes: 13,
                score: 8,
                format: 'TV',
              ),
              const AnimeSummary(
                id: 185874,
                idMal: 60636,
                title: 'BLEACH: Thousand-Year Blood War - The Calamity',
                description: '',
                episodes: 10,
                score: 9,
                format: 'TV',
              ),
            ],
          ),
          downloadEpisodeMetadataProvider.overrideWith((_, id) async {
            mappedIds.add(id);
            return id == 185874
                ? {
                    6: const CatalogEpisodeMetadata(
                      episode: 6,
                      title: 'The End',
                      tvdbShowId: 74796,
                      tvdbSeasonNumber: 17,
                      tvdbEpisodeNumber: 46,
                    ),
                  }
                : {
                    1: const CatalogEpisodeMetadata(
                      episode: 1,
                      tvdbShowId: 74796,
                      tvdbSeasonNumber: 17,
                      tvdbEpisodeNumber: 1,
                    ),
                  };
          }),
        ],
      );
      addTearDown(container.dispose);
      final match = await container.read(
        automaticDownloadMatchProvider((
          name: 'BLEACH.Thousand.Year.Blood.War.S01E46.THE.END.1080p.mkv',
          container: '',
        )).future,
      );
      expect(mappedIds.toSet(), {116674, 185874});
      expect(match?.episode?.anilistMediaId, 185874);
      expect(match?.episode?.episode, 6);
    },
  );

  test(
    'large ambiguous catalog families do not start unbounded mapping requests',
    () async {
      var mappingRequests = 0;
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(true),
          searchAnimeProvider.overrideWith(
            (_, query) async => [
              for (var id = 1; id <= 9; id++)
                AnimeSummary(
                  id: id,
                  title: 'Show - Part $id',
                  description: '',
                  episodes: 12,
                  score: 8,
                  format: 'TV',
                ),
            ],
          ),
          downloadEpisodeMetadataProvider.overrideWith((_, id) async {
            mappingRequests++;
            return {};
          }),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(
          automaticDownloadMatchProvider((
            name: 'Show.E46.mkv',
            container: '',
          )).future,
        ),
        isNull,
      );
      expect(mappingRequests, 0);
    },
  );

  test(
    'numbered-season and base searches are merged before matching',
    () async {
      final queries = <String>[];
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(true),
          searchAnimeProvider.overrideWith((_, query) async {
            queries.add(query);
            return query.endsWith('season 2') ? const [] : [_catalogSeason(2)];
          }),
        ],
      );
      addTearDown(container.dispose);
      final match = await container.read(
        automaticDownloadMatchProvider((
          name: 'Dandadan.S02E06.mkv',
          container: 'Dandadan Season 2',
        )).future,
      );
      expect(queries.toSet(), {'dandadan season 2', 'dandadan'});
      expect(match?.episode?.anilistMediaId, 2);
      expect(match?.episode?.episode, 6);
    },
  );

  test('combined search ambiguity does not select the first result', () async {
    final container = ProviderContainer(
      overrides: [
        downloadLibraryEnabledProvider.overrideWithValue(true),
        searchAnimeProvider.overrideWith(
          (_, query) async => [
            _catalogSeason(query.endsWith('season 2') ? 2 : 3),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);
    final match = await container.read(
      automaticDownloadMatchProvider((
        name: 'Dandadan.S02E06.mkv',
        container: '',
      )).future,
    );
    expect(match, isNull);
  });

  test(
    'one failed search does not discard a valid alternate title result',
    () async {
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(true),
          searchAnimeProvider.overrideWith((_, query) async {
            if (query.endsWith('season 2')) throw StateError('unavailable');
            return [_catalogSeason(2)];
          }),
        ],
      );
      addTearDown(container.dispose);
      final match = await container.read(
        automaticDownloadMatchProvider((
          name: 'Dandadan.S02E06.mkv',
          container: '',
        )).future,
      );
      expect(match?.episode?.anilistMediaId, 2);
    },
  );

  test(
    'disabled downloads do not construct history or read Debrid credentials',
    () async {
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(false),
          debridTokenServiceProvider.overrideWith((ref) {
            calls++;
            throw StateError('should not read');
          }),
          debridAccountHistoryProvider.overrideWith((ref) {
            calls++;
            throw StateError('should not read');
          }),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(debridDownloadsProvider.future);
      expect(result.entries, isEmpty);
      expect(calls, 0);
    },
  );

  test(
    'all connected services use full account history and one failure preserves the others',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        for (final service in DebridService.values)
          service.tokenStorageKey: '${service.slug}-secret',
      });
      final history = _History();
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(true),
          secureStorageProvider.overrideWithValue(storage),
          debridAccountHistoryProvider.overrideWithValue(history),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(debridDownloadsProvider, (_, _) {});
      addTearDown(subscription.close);
      final result = await container.read(debridDownloadsProvider.future);
      expect(history.calls.toSet(), DebridService.values.toSet());
      expect(result.entries.length, 3);
      expect(result.errors.single, contains('TorBox'));
      expect(result.errors.single, isNot(contains('private-token')));
      expect(result.entries.first.accountDigest, isNot(contains('secret')));
    },
  );

  test(
    'matches and explicit unmatches are isolated per profile and file',
    () async {
      const store = DownloadMatchStore(storage);
      const episode = EpisodeReference(
        anilistMediaId: 1,
        malMediaId: 2,
        title: 'Show',
        episode: 3,
        episodeCount: 12,
        status: 'FINISHED',
      );
      await store.save(
        'profile-a',
        'file-1',
        const DownloadEpisodeMatch(episode),
      );
      expect((await store.read('profile-a', 'file-1'))?.episode?.episode, 3);
      expect(await store.read('profile-b', 'file-1'), isNull);
      expect(await store.read('profile-a', 'file-2'), isNull);
      await store.save(
        'profile-a',
        'file-1',
        const DownloadEpisodeMatch.unmatched(),
      );
      expect(await store.read('profile-a', 'file-1'), isNotNull);
      expect((await store.read('profile-a', 'file-1'))?.episode, isNull);
    },
  );

  test(
    'saved account choices are scoped to the item and local profile',
    () async {
      const store = DownloadMatchStore(storage);
      const item = DebridAccountHistoryItem(
        id: 'pack',
        name: 'Show',
        service: DebridService.torBox,
        ready: true,
      );
      final first = DebridDownloadEntry(item, 'account-a');
      final otherAccount = DebridDownloadEntry(item, 'account-b');
      await store.save(
        'profile-a',
        'file-1',
        const DownloadEpisodeMatch.unmatched(),
        itemKey: first.itemKey,
      );
      expect(await store.hasItemChoices('profile-a', first.itemKey), isTrue);
      expect(await store.hasItemChoices('profile-b', first.itemKey), isFalse);
      expect(
        await store.hasItemChoices('profile-a', otherAccount.itemKey),
        isFalse,
      );
      expect((await store.read('profile-a', 'file-1'))?.episode, isNull);
    },
  );

  test(
    'cached catalog matching remains available when local Downloads is disabled',
    () async {
      var searches = 0;
      final container = ProviderContainer(
        overrides: [
          downloadLibraryEnabledProvider.overrideWithValue(false),
          searchAnimeProvider.overrideWith((_, query) async {
            searches++;
            return [_catalogSeason(2)];
          }),
        ],
      );
      addTearDown(container.dispose);
      const file = (name: 'Dandadan.S02E06.mkv', container: '');
      expect(
        await container.read(automaticDownloadMatchProvider(file).future),
        isNull,
      );
      expect(searches, 0);
      final match = await container.read(
        automaticCachedDownloadMatchProvider(file).future,
      );
      expect(match?.episode?.anilistMediaId, 2);
      expect(match?.episode?.episode, 6);
      expect(searches, greaterThan(0));
    },
  );

  test(
    'Real-Debrid namespace survives token rotation but changes on authorization changes',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        realDebridClientIdStorageKey: 'device-client',
        realDebridClientSecretStorageKey: 'device-secret',
      });
      final first = await downloadAccountDigest(
        storage,
        DebridService.realDebrid,
        'old-token',
      );
      final rotated = await downloadAccountDigest(
        storage,
        DebridService.realDebrid,
        'new-token',
      );
      expect(rotated, first);
      await storage.write(
        key: realDebridClientSecretStorageKey,
        value: 'another-device-secret',
      );
      expect(
        await downloadAccountDigest(
          storage,
          DebridService.realDebrid,
          'new-token',
        ),
        isNot(first),
      );
      expect(
        await downloadAccountDigest(
          storage,
          DebridService.torBox,
          'other-account',
        ),
        isNot(first),
      );
    },
  );

  test(
    'manual local remap passes typed route guards without changing the stored job',
    () {
      final asset = _asset();
      DownloadedPlaybackRegistry.instance.register(asset);
      const episode = EpisodeReference(
        anilistMediaId: 90,
        malMediaId: 100,
        title: 'Another show',
        episode: 7,
        episodeCount: 12,
      );
      final launch = downloadedEpisodePlaybackLaunch(
        asset: asset,
        episode: episode,
        useConfirmedEpisodeLabel: true,
      );
      expect(
        isValidTypedPlayerLaunch(
          source: launch.stream.uri.toString(),
          service: null,
          resolved: launch,
        ),
        isTrue,
      );
      expect(isAllowedTypedPlayerSource(launch.stream.uri.toString()), isTrue);
      expect(launch.episode.anilistMediaId, 90);
      expect(asset.job.anilistMediaId, 1);
      expect(asset.job.episode, 1);
    },
  );

  test(
    'unmatched local playback accepts only its verified asset and disables anime side effects',
    () {
      final asset = _asset();
      LibraryPlaybackRequest request(
        DownloadedEpisodeAsset? capability, {
        Uri? source,
      }) => LibraryPlaybackRequest(
        source: source ?? asset.playbackUri,
        title: 'Local file',
        releaseName: 'Local file',
        streamLabel: 'Local file',
        checkpointKey: 'local:file',
        timelineIdentity: 'local:file',
        sourceProviderId: 'offline-download',
        downloadedAsset: capability,
      );
      expect(() => request(asset), throwsArgumentError);
      DownloadedPlaybackRegistry.instance.register(asset);
      final isolated = request(asset);
      expect(isolated.isolation.animeTrackingEnabled, isFalse);
      expect(isolated.isolation.animeCheckpointEnabled, isFalse);
      expect(
        libraryPlaybackLaunchForRequest(isolated).stream.isDownloaded,
        isTrue,
      );
      expect(() => request(null), throwsArgumentError);
      expect(
        () => request(asset, source: Uri.file('C:/private/unrelated.mkv')),
        throwsArgumentError,
      );
    },
  );

  test('a late opener capability is closed after timeout', () async {
    final completer = Completer<StreamReady>();
    final lease = _Lease();
    await expectLater(
      openDownloadVideoWithTimeout(
        () => completer.future,
        timeout: const Duration(milliseconds: 1),
      ),
      throwsA(isA<TimeoutException>()),
    );
    completer.complete(
      StreamReady(
        uri: Uri.parse('https://example.test/video'),
        displayName: 'file',
        playbackLease: lease,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(lease.closed, isTrue);
  });
}

class _History extends DebridAccountHistory {
  final calls = <DebridService>[];
  @override
  Future<List<DebridAccountHistoryItem>> listAll(
    DebridService service,
    String token, {
    CancelToken? cancelToken,
  }) async {
    calls.add(service);
    if (service == DebridService.torBox) {
      throw StateError('https://private-token.test/secret');
    }
    return [
      DebridAccountHistoryItem(
        id: '1',
        name: 'Account video',
        service: service,
        ready: true,
      ),
    ];
  }
}

class _Lease implements PlaybackResourceLease {
  bool closed = false;
  @override
  Future<void> close() async {
    closed = true;
  }
}

DownloadedEpisodeAsset _asset() => DownloadedEpisodeAsset(
  job: DownloadJob(
    id: 'verified-job',
    anilistMediaId: 1,
    episode: 1,
    seriesTitle: 'Original show',
    sourceLabel: 'Original show - 01.mkv',
    transport: DownloadTransport.https,
    status: DownloadJobStatus.completed,
    relativePath: 'verified-job/media.mkv',
    queuePosition: 0,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  ),
  file: File('C:/app/offline_downloads/verified-job/media.mkv'),
);
