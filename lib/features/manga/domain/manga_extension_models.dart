import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';

/// Descriptive text from a source; never contains locators or artwork grants.
class MangaExtensionMetadata {
  const MangaExtensionMetadata({
    this.description,
    this.author,
    this.artist,
    this.genre,
    this.statusLabel,
    this.descriptionSource,
  });
  final String? description;
  final String? author;
  final String? artist;
  final String? genre;
  final String? statusLabel;
  final String? descriptionSource;
}

/// One title returned by an isolated manga extension.
class MangaExtensionTitle {
  MangaExtensionTitle({
    required this.providerId,
    required this.providerName,
    required this.id,
    required this.title,
    this.language = 'unknown',
    this.year,
    this.image,
    this.imageResource,
    this.resolveDiscordArtwork,
    this.metadata,
    Iterable<String> synonyms = const <String>[],
    Map<String, String> imageHeaders = const <String, String>{},
  }) : synonyms = List<String>.unmodifiable(synonyms),
       imageHeaders = Map<String, String>.unmodifiable(imageHeaders);

  final String providerId;
  final String providerName;
  final String language;
  final String id;
  final String title;
  final List<String> synonyms;
  final int? year;
  final MangaExtensionMetadata? metadata;
  final Uri? image;
  final MangaOpaquePageResource? imageResource;

  /// Optional native capability, resolved only after Discord title sharing is on.
  final Future<String?> Function()? resolveDiscordArtwork;

  /// Ephemeral artwork capability supplied by the extension. Never persisted.
  final Map<String, String> imageHeaders;
}

/// One chapter returned by an isolated manga extension.
class MangaExtensionChapter {
  const MangaExtensionChapter({
    required this.id,
    required this.title,
    required this.chapter,
    required this.index,
    this.url,
    this.scanlator,
    this.language,
    this.rating,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String chapter;
  final int index;
  final Uri? url;
  final String? scanlator;
  final String? language;
  final double? rating;
  final DateTime? updatedAt;

  double? get chapterNumber {
    final parsed = double.tryParse(chapter.trim());
    return parsed != null && parsed.isFinite && parsed > 0 && parsed <= 100000
        ? parsed
        : null;
  }
}

/// One image page returned by an isolated manga extension.
class MangaExtensionPage {
  MangaExtensionPage({
    this.uri,
    this.resource,
    required this.index,
    Map<String, String> headers = const <String, String>{},
  }) : headers = Map<String, String>.unmodifiable(headers) {
    if ((uri == null) == (resource == null) ||
        (resource != null && headers.isNotEmpty) ||
        index < 0 ||
        index >= 1000) {
      throw ArgumentError(
        'A manga page needs exactly one bounded image capability.',
      );
    }
  }

  final Uri? uri;
  final MangaOpaquePageResource? resource;
  MangaFetchablePageResource get pageResource =>
      resource ?? MangaRemotePageResource(uri: uri!, headers: headers);
  final int index;

  /// Ephemeral request capability. It is retained only by a reader/download
  /// request and is never written to the manga database or diagnostics.
  final Map<String, String> headers;
}
