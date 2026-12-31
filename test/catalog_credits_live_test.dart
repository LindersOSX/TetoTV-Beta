import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Opt-in public metadata checks. Use the real app client and its exact queries
  // rather than smaller diagnostic queries which can miss resolver failures.
  // No account login, tracking writes, or media downloads are involved.
  test(
    'White Fox and Steins Gate staff return actual anime through the app client',
    () async {
      final client = AniListCatalogClient();
      void expectCredits(CatalogCreditsPage page, {bool steinsGate = true}) {
        expect(page.items, isNotEmpty);
        expect(page.items.every((anime) => !anime.isAdult), isTrue);
        expect(
          page.items.every(
            (anime) => anime.metadataSource == CatalogMetadataSource.aniList,
          ),
          isTrue,
          reason: 'This check must exercise AniList, not a backup catalog.',
        );
        if (steinsGate) {
          expect(page.items.map((anime) => anime.id), contains(9253));
        }
      }

      final studio = await client.studioAnimePage(314); // WHITE FOX
      expectCredits(studio);
      expect(studio.hasNextPage, isTrue);
      final studioNext = await client.studioAnimePage(314, page: 2);
      expectCredits(studioNext, steinsGate: false);
      expect(
        studioNext.items
            .map((anime) => anime.id)
            .toSet()
            .intersection(studio.items.map((anime) => anime.id).toSet()),
        isEmpty,
      );

      expectCredits(await client.staffAnimePage(104572)); // Takuya Satou
      expectCredits(await client.staffAnimePage(101369)); // Hiroshi Hamasaki
      expectCredits(await client.staffAnimePage(96602)); // J. Michael Tatum
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_CATALOG_CREDITS'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
