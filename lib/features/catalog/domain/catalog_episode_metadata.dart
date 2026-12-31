/// Optional, episode-specific presentation metadata supplied by the catalog.
///
/// Every field except [episode] is nullable because many titles have only
/// partial episode data. Callers must keep their generic episode fallbacks.
class CatalogEpisodeMetadata {
  const CatalogEpisodeMetadata({
    required this.episode,
    this.title,
    this.thumbnailUrl,
    this.synopsis,
    this.durationMinutes,
    this.tvdbShowId,
    this.tvdbSeasonNumber,
    this.tvdbEpisodeNumber,
    this.absoluteEpisodeNumber,
  });

  final int episode;
  final String? title;
  final String? thumbnailUrl;
  final String? synopsis;
  final int? durationMinutes;

  /// Identity-checked public crosswalks, not numbers inferred from sequel
  /// titles or summed episode counts. TVDB's season may span multiple cours.
  final int? tvdbShowId;
  final int? tvdbSeasonNumber;
  final int? tvdbEpisodeNumber;
  final int? absoluteEpisodeNumber;
}
