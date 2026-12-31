import 'package:anime_tv/features/catalog/domain/anime_summary.dart';

enum LatestReleaseKind { all, episodes, movies, specials }

extension LatestReleaseKindLabel on LatestReleaseKind {
  String get label => switch (this) {
    LatestReleaseKind.all => 'All releases',
    LatestReleaseKind.episodes => 'Episodes',
    LatestReleaseKind.movies => 'Movies',
    LatestReleaseKind.specials => 'Specials',
  };
}

typedef LatestReleaseFilter = ({LatestReleaseKind kind, bool myList});
const defaultLatestReleaseFilter = (kind: LatestReleaseKind.all, myList: false);
const latestReleaseWindow = Duration(days: 30);

/// Catalog evidence, never a claim that an installed source has a stream.
/// A date-only premiere is deliberately distinct from an exact episode airtime.
class LatestRelease {
  const LatestRelease({
    required this.anime,
    required this.releasedAt,
    required this.kind,
    this.episode,
    this.dateOnly = false,
  });

  final AnimeSummary anime;
  final DateTime releasedAt;
  final LatestReleaseKind kind;
  final int? episode;
  final bool dateOnly;

  static LatestReleaseKind kindFor(AnimeSummary anime) =>
      switch (anime.format) {
        'MOVIE' => LatestReleaseKind.movies,
        'SPECIAL' || 'TV_SPECIAL' || 'OVA' => LatestReleaseKind.specials,
        _ => LatestReleaseKind.episodes,
      };

  /// Explicit selection checks sources for this release, not the user's resume
  /// episode. The existing resolver owns availability, consent and playback.
  String get sourceRoute {
    final alternatives = <String?>{
      anime.titleEnglish,
      anime.titleRomaji,
      anime.titleNative,
      ...anime.synonyms,
    }.whereType<String>().where((title) => title != anime.title).toSet();
    return Uri(
      path: '/resolve',
      queryParameters: {
        'anilistId': '${anime.id}',
        if (anime.idMal != null) 'malId': '${anime.idMal}',
        'title': anime.title,
        'episode': '${episode ?? 1}',
        if (anime.seasonYear != null) 'year': '${anime.seasonYear}',
        if (anime.coverImageUrl != null) 'cover': anime.coverImageUrl!,
        if (alternatives.isNotEmpty) 'synonyms': alternatives.join('|'),
        if (anime.titleEnglish != null) 'titleEnglish': anime.titleEnglish!,
        if (anime.titleRomaji != null) 'titleRomaji': anime.titleRomaji!,
        if (anime.titleNative != null) 'titleNative': anime.titleNative!,
        if (anime.status != null) 'status': anime.status!,
        if (anime.format != null) 'format': anime.format!,
        if (anime.episodes != null) 'episodeCount': '${anime.episodes}',
      },
    ).toString();
  }
}

class LatestReleasePage {
  const LatestReleasePage({
    required this.items,
    required this.hasNextPage,
    required this.asOf,
  });
  final List<LatestRelease> items;
  final bool hasNextPage;
  final DateTime asOf;
}

/// One card per title, carrying its newest known episode. Exact airtimes take
/// precedence over a date-only premiere for the same episode; premieres cannot
/// replace an already scheduled episode with an invented midnight timestamp.
List<LatestRelease> mergeLatestReleases(
  Iterable<LatestRelease> entries, {
  required DateTime asOf,
  LatestReleaseKind kind = LatestReleaseKind.all,
}) {
  final oldest = asOf.subtract(latestReleaseWindow);
  final byTitle = <int, LatestRelease>{};
  for (final entry in entries) {
    if (entry.anime.id <= 0 ||
        entry.anime.isAdult ||
        entry.anime.status == 'NOT_YET_RELEASED' ||
        entry.releasedAt.isAfter(asOf) ||
        entry.releasedAt.isBefore(oldest) ||
        (entry.episode != null &&
            (entry.episode! < 1 || entry.episode! > 100000)) ||
        (kind != LatestReleaseKind.all && entry.kind != kind)) {
      continue;
    }
    final previous = byTitle[entry.anime.id];
    if (previous == null ||
        (previous.dateOnly && !entry.dateOnly) ||
        (previous.dateOnly == entry.dateOnly &&
            entry.releasedAt.isAfter(previous.releasedAt))) {
      byTitle[entry.anime.id] = entry;
    }
  }
  final result = byTitle.values.toList();
  result.sort((left, right) {
    final byDate = right.releasedAt.compareTo(left.releasedAt);
    return byDate != 0 ? byDate : left.anime.id.compareTo(right.anime.id);
  });
  return List.unmodifiable(result);
}
