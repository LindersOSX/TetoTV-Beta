import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';

/// Shared Manga hub contract. Each runtime retains its own execution boundary.
abstract interface class MangaExtensionBackend {
  String get id;
  String get name;
  String get language;
  String get revision;
  String get technology;
  MangaReaderOrigin get origin;
  Future<List<MangaExtensionTitle>> search(
    String query, {
    WebProviderCancellation? cancellation,
  });
  Future<List<MangaExtensionChapter>> chapters(
    MangaExtensionTitle title, {
    WebProviderCancellation? cancellation,
  });
  Future<List<MangaExtensionPage>> pages(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    WebProviderCancellation? cancellation,
  });
}

/// Optional metadata from the same details lookup used to resolve chapters.
abstract interface class MangaMetadataBackend {
  MangaExtensionMetadata? metadataFor(MangaExtensionTitle title);
}

class SeanimeMangaBackend implements MangaExtensionBackend {
  const SeanimeMangaBackend(this.addon);
  final InstalledStreamingAddon addon;
  @override
  String get id => addon.manifest.id;
  @override
  String get name => addon.manifest.name;
  @override
  String get language => addon.manifest.locale;
  @override
  String get revision => addon.manifest.version ?? '';
  @override
  String get technology => 'Seanime';
  @override
  MangaReaderOrigin get origin => MangaReaderOrigin.core;
  @override
  Future<List<MangaExtensionTitle>> search(
    String query, {
    WebProviderCancellation? cancellation,
  }) => SeanimeJavascriptMangaProvider(
    addon,
  ).search(query, cancellation: cancellation);
  @override
  Future<List<MangaExtensionChapter>> chapters(
    MangaExtensionTitle title, {
    WebProviderCancellation? cancellation,
  }) => SeanimeJavascriptMangaProvider(
    addon,
  ).findChapters(title.id, cancellation: cancellation);
  @override
  Future<List<MangaExtensionPage>> pages(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    WebProviderCancellation? cancellation,
  }) => SeanimeJavascriptMangaProvider(
    addon,
  ).findChapterPages(chapter.id, cancellation: cancellation);
}
