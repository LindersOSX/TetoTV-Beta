import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_availability_exception.dart';
import 'package:anime_tv/features/downloads/application/offline_catalog_providers.dart';
import 'package:anime_tv/features/downloads/application/offline_catalog_snapshot_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _savedAnime = AnimeSummary(
  id: 41,
  title: 'Saved anime',
  description: 'Saved description',
  episodes: 12,
  score: 7,
);

void main() {
  test('details outage still uses the saved offline snapshot', () async {
    final saved = _SavedSnapshotService(
      OfflineCatalogSnapshot(
        anime: _savedAnime,
        updatedAt: DateTime.utc(2026, 10, 1),
        hasPinnedCover: false,
        hasPinnedBanner: false,
      ),
    );
    final container = ProviderContainer(
      overrides: [
        catalogClientProvider.overrideWithValue(_UnavailableClient()),
        offlineCatalogSnapshotServiceProvider.overrideWithValue(saved),
      ],
    );
    addTearDown(container.dispose);
    expect(
      await container.read(animeDetailsProvider(41).future),
      same(_savedAnime),
    );
    expect(saved.requestedId, 41);
  });

  test(
    'without saved details the typed outage remains available for Retry',
    () async {
      final container = ProviderContainer(
        overrides: [
          catalogClientProvider.overrideWithValue(_UnavailableClient()),
          offlineCatalogSnapshotServiceProvider.overrideWithValue(
            _SavedSnapshotService(null),
          ),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(animeDetailsProvider(41).future),
        throwsA(isA<AnimeDetailsUnavailableException>()),
      );
      container.invalidate(animeDetailsProvider(41));
      await expectLater(
        container.read(animeDetailsProvider(41).future),
        throwsA(isA<AnimeDetailsUnavailableException>()),
      );
    },
  );
}

class _UnavailableClient extends AniListCatalogClient {
  @override
  Future<AnimeSummary> details(int id) async =>
      throw const AnimeDetailsUnavailableException();
}

class _SavedSnapshotService implements OfflineCatalogSnapshotService {
  _SavedSnapshotService(this.snapshot);
  final OfflineCatalogSnapshot? snapshot;
  int? requestedId;

  @override
  Future<OfflineCatalogSnapshot?> load(int anilistMediaId) async {
    requestedId = anilistMediaId;
    return snapshot;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
