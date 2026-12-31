import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/data/manga_image_safety.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Steins Gate recovery selects the actual manga and fetches a safe cover',
    () async {
      final metadata = MangaSynopsisClient();
      final images = MangaPageFetchClient();
      addTearDown(metadata.close);
      addTearDown(images.close);
      final cover = await metadata.lookupArtwork(
        MangaExtensionTitle(
          providerId: 'public-metadata',
          providerName: 'Public metadata',
          id: '',
          title: 'Steins;Gate',
        ),
      );
      expect(cover, isNotNull);
      expect(cover!.path, contains('47517-'));
      final bytes = await images.fetch(MangaRemotePageResource(uri: cover));
      final info = inspectMangaImage(bytes);
      expect(info.width, greaterThan(100));
      expect(info.height, greaterThan(info.width));
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_MANGA_COVERS'),
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
