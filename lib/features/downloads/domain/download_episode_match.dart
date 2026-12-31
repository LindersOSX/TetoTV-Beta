import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/domain/episode_identity_guard.dart';

/// Public catalog metadata only. Download credentials, paths and URLs must
/// never be saved in a match or used as tracker identities.
class DownloadEpisodeMatch {
  const DownloadEpisodeMatch(this.episode);
  const DownloadEpisodeMatch.unmatched() : episode = null;

  final EpisodeReference? episode;

  Map<String, Object?> toJson() => {
    'version': 1,
    if (episode case final item?) ...{
      'anilist': item.anilistMediaId,
      'mal': item.malMediaId,
      'title': item.title,
      'episode': item.episode,
      'count': item.episodeCount,
      'year': item.year,
      'status': item.status,
      'format': item.format,
      'adult': item.isAdult,
    },
  };

  static DownloadEpisodeMatch? fromJson(Object? value) {
    if (value is! Map || value['version'] != 1) return null;
    if (!value.containsKey('anilist')) {
      return const DownloadEpisodeMatch.unmatched();
    }
    final id = value['anilist'];
    final number = value['episode'];
    final count = value['count'];
    final title = value['title'];
    final mal = value['mal'];
    if (id is! int ||
        id <= 0 ||
        id > 100000000 ||
        number is! int ||
        number <= 0 ||
        number > 100000 ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 240 ||
        (mal != null && (mal is! int || mal <= 0)) ||
        (count != null &&
            (count is! int || count < number || count > 100000))) {
      return null;
    }
    return DownloadEpisodeMatch(
      EpisodeReference(
        anilistMediaId: id,
        malMediaId: mal as int?,
        title: title,
        episode: number,
        episodeCount: count as int?,
        year: value['year'] is int ? value['year'] as int : null,
        status: value['status'] is String ? value['status'] as String : null,
        format: value['format'] is String ? value['format'] as String : null,
        isAdult: value['adult'] == true,
      ),
    );
  }
}

EpisodeReference downloadCatalogEpisode(AnimeSummary anime, int number) =>
    EpisodeReference(
      anilistMediaId: anime.id,
      malMediaId: anime.idMal,
      title: anime.title,
      titleEnglish: anime.titleEnglish,
      titleRomaji: anime.titleRomaji,
      titleNative: anime.titleNative,
      alternativeTitles: anime.synonyms,
      episode: number,
      episodeCount: anime.episodes,
      year: anime.seasonYear ?? anime.startDate?.year,
      status: anime.status,
      format: anime.format,
      isAdult: anime.isAdult,
      coverImageUrl: anime.coverImageUrl,
    );

/// Recognizes release conventions without treating quality, years, ranges or
/// season numbers as episodes. Catalog matching remains unique and bounded.
class DownloadFilenameHint {
  const DownloadFilenameHint(
    this.title,
    this.episode,
    this.season,
    this.year, {
    String? displayTitle,
    this.episodeTitle,
  }) : displayTitle = displayTitle ?? title;

  /// Matching uses the normalized [title]. Display-only metadata may retain
  /// the filename's capitalization without turning a hint into a catalog ID.
  final String displayTitle;
  final String title;
  final int episode;
  final int? season;
  final int? year;
  final String? episodeTitle;

  /// Search both the numbered season and the base title. Search services may
  /// index a sequel under an English, Romaji or alternative title; selection
  /// still validates the aliases and season across the combined results.
  List<String> get searchQueries => [
    if (season != null && season! > 1) '$title season $season',
    title,
  ];

  static DownloadFilenameHint? parse(String filename, {String? container}) {
    if (filename.length > 1000 || (container?.length ?? 0) > 1000) return null;
    if (RegExp(r'[\x00-\x1f]|://').hasMatch(filename) ||
        RegExp(r'[\x00-\x1f]|://').hasMatch(container ?? '')) {
      return null;
    }
    final rawStem = filename
        .split(RegExp(r'[/\\]'))
        .last
        .replaceFirst(
          RegExp(
            r'\.(?:mkv|mp4|m4v|avi|webm|mov|wmv|ts|m2ts|mpg|mpeg|flv)$',
            caseSensitive: false,
          ),
          '',
        );
    final stem = _stripReleaseTags(rawStem, preserveEpisode: true);
    if (RegExp(r'^\d{1,5}\s*[-~&+]\s*\d{1,5}').hasMatch(stem)) return null;
    final tokens = <({int start, int end, int number, int? season})>[];
    void collect(RegExp expression, int episodeGroup, [int? seasonGroup]) {
      for (final token in expression.allMatches(stem)) {
        tokens.add((
          start: token.start,
          end: token.end,
          number: int.parse(token.group(episodeGroup)!),
          season: seasonGroup == null
              ? null
              : int.tryParse(token.group(seasonGroup) ?? ''),
        ));
      }
    }

    collect(
      RegExp(
        r'(?:^|[^A-Za-z0-9])(?:s(\d{1,3})[ ._-]*)?(?:ep(?:isode)?|e)[ ._-]*0*(\d{1,5})(?:v\d+)?(?=$|[^0-9])',
        caseSensitive: false,
      ),
      2,
      1,
    );
    collect(
      RegExp(
        r'(?:^|[^A-Za-z0-9])(\d{1,3})x(\d{1,5})(?=$|[^0-9])',
        caseSensitive: false,
      ),
      2,
      1,
    );
    collect(RegExp(r'第\s*0*(\d{1,5})\s*話'), 1);
    if (tokens.isEmpty) {
      collect(
        RegExp(
          r'[ ._]*-[ ._]*0*(\d{1,5})(?:v\d+)?(?=$|[^A-Za-z0-9])',
          caseSensitive: false,
        ),
        1,
      );
    }
    if (tokens.length > 1) return null;
    int? number;
    int? season;
    var title = '';
    String? episodeTitle;
    if (tokens.isNotEmpty) {
      final token = tokens.single;
      // S01E01-E02, 01-12, 01+02 and joined E01E02 are multi-episode files.
      if (RegExp(
        r'^(?:[ _]*(?:-|~|–|&|\+)[ _]*(?:ep?|episode)?[ _]*\d|e\d)',
        caseSensitive: false,
      ).hasMatch(stem.substring(token.end))) {
        return null;
      }
      number = token.number;
      season = token.season;
      title = stem.substring(0, token.start);
      final suffix = stem
          .substring(token.end)
          .split(_downloadTechnicalSuffix)
          .first
          .replaceAll(RegExp(r'[._]+'), ' ')
          .replaceAll(RegExp(r'^[\s-]+|[\s-]+$'), '')
          .trim();
      if (suffix.length >= 2 &&
          suffix.length <= 180 &&
          RegExp(r'\p{L}', unicode: true).hasMatch(suffix)) {
        episodeTitle = suffix;
      }
    } else {
      final onlyNumber = RegExp(
        r'^0*(\d{1,5})(?:v\d+)?(?:\s+-\s+.+)?$',
        caseSensitive: false,
      ).firstMatch(stem);
      if (onlyNumber != null) {
        number = int.tryParse(onlyNumber.group(1)!);
      } else {
        // A zero-padded suffix or quality-tagged two/three-digit suffix is
        // common in anime files. Never consume arbitrary single title digits.
        final clean = stem.split(_downloadTechnicalSuffix).first.trim();
        final bare = RegExp(
          r'[ ._]+(\d{2,3})(?:v\d+)?$',
          caseSensitive: false,
        ).firstMatch(clean);
        if (bare != null &&
            (bare.group(1)!.startsWith('0') ||
                _downloadTechnicalSuffix.hasMatch(rawStem))) {
          number = int.tryParse(bare.group(1)!);
          title = clean.substring(0, bare.start);
        }
      }
    }
    if (number == null || number <= 0 || number > 100000) return null;
    // Some unmatched launches have only a filename, repeated as the release
    // label. It is not independent batch evidence ("07.mkv" is not a title).
    final pack = container?.trim() == filename.trim()
        ? null
        : _downloadTitle(container ?? '');
    final fileTitle = _downloadTitle(title);
    final info = title.trim().isEmpty ? pack : fileTitle;
    if (info == null) return null;
    if (season != null && info.season != null && season != info.season) {
      return null;
    }
    season ??= info.season;
    var year = info.year;
    // Container metadata can disambiguate a season even when the individual
    // video omits it, but only for the same title, not an unrelated pack.
    if (pack != null && _sameDownloadTitle(info.title, pack.title)) {
      if ((season != null && pack.season != null && season != pack.season) ||
          (year != null && pack.year != null && year != pack.year)) {
        return null;
      }
      season ??= pack.season;
      year ??= pack.year;
    }
    if (season == 0) return null;
    return DownloadFilenameHint(
      info.title,
      number,
      season,
      year,
      displayTitle: info.displayTitle,
      episodeTitle: episodeTitle,
    );
  }
}

/// Candidate expansion is bounded and title-based. A related subtitle is only
/// considered with a public episode crosswalk below, never by sequel counts.
bool isDownloadNumberingCandidate(
  DownloadFilenameHint hint,
  AnimeSummary anime,
) {
  if (anime.id <= 0 ||
      anime.isAdult ||
      !const {'TV', 'TV_SHORT', 'ONA'}.contains(anime.format?.toUpperCase())) {
    return false;
  }
  final base = _seasonTitleKey(hint.title);
  return <String?>[
    anime.title,
    anime.titleEnglish,
    anime.titleRomaji,
    anime.titleNative,
    ...anime.synonyms,
  ].whereType<String>().any((alias) {
    final key = _seasonTitleKey(alias);
    if (_sameDownloadTitle(key, base)) return true;
    // Explicit part/season aliases or a named catalog subtitle. Mere fuzzy
    // prefix similarity ("Show" vs "Showcase") is never sufficient.
    if (key.startsWith('$base ') &&
        RegExp(
          r'^(?:part|cour|season) \d{1,3}(?:$| )',
        ).hasMatch(key.substring(base.length).trim())) {
      return true;
    }
    return RegExp(r'\s[-–—:]\s|:')
        .allMatches(alias)
        .any(
          (separator) => _sameDownloadTitle(
            _seasonTitleKey(alias.substring(0, separator.start)),
            base,
          ),
        );
  });
}

/// Matches a continuing season/absolute count only against identity-checked
/// catalog rows. Missing, conflicting or overlapping crosswalks stay manual.
EpisodeReference? uniqueMappedDownloadEpisodeMatch(
  DownloadFilenameHint hint,
  Iterable<({AnimeSummary anime, Map<int, CatalogEpisodeMetadata> metadata})>
  candidates,
) {
  final matches = <String, EpisodeReference>{};
  for (final candidate in candidates) {
    final anime = candidate.anime;
    if (!isDownloadNumberingCandidate(hint, anime)) continue;
    if (hint.year != null &&
        (anime.seasonYear ?? anime.startDate?.year) != hint.year) {
      continue;
    }
    for (final entry in candidate.metadata.entries) {
      final row = entry.value;
      if (entry.key != row.episode ||
          row.episode <= 0 ||
          row.episode > 100000 ||
          (anime.episodes != null && row.episode > anime.episodes!) ||
          row.tvdbShowId == null ||
          row.tvdbShowId! <= 0 ||
          row.tvdbSeasonNumber == null ||
          row.tvdbSeasonNumber! <= 0) {
        continue;
      }
      final sameSeason =
          hint.season == null || hint.season == row.tvdbSeasonNumber;
      // Some services call a separately named arc S01 while TVDB keeps it in
      // the original show's later season. A catalog-family alias plus an
      // explicit continuing episode mapping is required for this convention.
      final arcSeason =
          hint.season == 1 &&
          row.tvdbEpisodeNumber != null &&
          row.tvdbEpisodeNumber! > row.episode;
      final seasonMatch =
          (sameSeason || arcSeason) && row.tvdbEpisodeNumber == hint.episode;
      final absoluteMatch =
          sameSeason && row.absoluteEpisodeNumber == hint.episode;
      if (!seasonMatch && !absoluteMatch) continue;
      if (hint.episodeTitle != null &&
          row.title != null &&
          !_sameDownloadTitle(hint.episodeTitle!, row.title!)) {
        continue;
      }
      matches['${anime.id}:${row.episode}'] = downloadCatalogEpisode(
        anime,
        row.episode,
      );
    }
  }
  return matches.length == 1 ? matches.values.single : null;
}

EpisodeReference? uniqueDownloadEpisodeMatch(
  DownloadFilenameHint hint,
  Iterable<AnimeSummary> candidates,
) {
  final matches = <int, EpisodeReference>{};
  for (final anime in candidates) {
    if (anime.id <= 0 ||
        (anime.episodes != null && hint.episode > anime.episodes!)) {
      continue;
    }
    if (hint.year != null &&
        (anime.seasonYear ?? anime.startDate?.year) != hint.year) {
      continue;
    }
    final aliases = [
      anime.title,
      anime.titleEnglish,
      anime.titleRomaji,
      anime.titleNative,
      ...anime.synonyms,
    ].whereType<String>().map(_seasonTitleKey).toSet();
    final base = _seasonTitleKey(hint.title);
    final expected = hint.season != null && hint.season! > 1
        ? '$base season ${hint.season}'
        : base;
    if (!aliases.any(
      (alias) =>
          _sameDownloadTitle(alias, expected) ||
          ((hint.season == null || hint.season == 1) &&
              _sameDownloadTitle(alias, '$base season 1')),
    )) {
      continue;
    }
    final catalogSeason = catalogSeasonNumber(
      downloadCatalogEpisode(anime, hint.episode),
    );
    final aliasSeasons = <int>{
      ?catalogSeason,
      for (final alias in aliases)
        for (final marker in RegExp(r'\bseason (\d{1,3})\b').allMatches(alias))
          int.parse(marker.group(1)!),
    };
    if (aliasSeasons.length > 1) continue;
    if (hint.season != null &&
        aliasSeasons.isNotEmpty &&
        hint.season != aliasSeasons.single) {
      continue;
    }
    // A numbered sequel cannot be guessed from an unnumbered base title.
    if (hint.season == null &&
        !RegExp(r'\b(?:season|part|cour) (?:[2-9]|\d{2,3})\b').hasMatch(base) &&
        aliases.any(
          (alias) => RegExp(
            r'\b(?:season|part|cour) (?:[2-9]|\d{2,3})\b',
          ).hasMatch(alias),
        )) {
      continue;
    }
    matches[anime.id] = downloadCatalogEpisode(anime, hint.episode);
  }
  return matches.length == 1 ? matches.values.single : null;
}

String _titleKey(String title) => title
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll('×', ' x ')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

// Ignore separator differences, not missing words or fuzzy edit distance.
// E.g. "DAN DA DAN" == "Dandadan", but never "Dandadan Special".
bool _sameDownloadTitle(String a, String b) =>
    _titleKey(a).replaceAll(' ', '') == _titleKey(b).replaceAll(' ', '');

String _seasonTitleKey(String value) {
  var key = _titleKey(value);
  key = key.replaceAllMapped(
    RegExp(r'\b(season|part|cour)\s*(ii|iii|iv|v|vi|vii|viii|ix|x)\b'),
    (match) => '${match.group(1)} ${_romanInstallments[match.group(2)]}',
  );
  key = key.replaceAllMapped(
    RegExp(r'\b(\d{1,3})(?:st|nd|rd|th) season\b'),
    (match) => 'season ${int.parse(match.group(1)!)}',
  );
  key = key.replaceAllMapped(
    RegExp(
      r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth) season\b',
    ),
    (match) => 'season ${_seasonWords[match.group(1)]}',
  );
  return key.replaceAllMapped(
    RegExp(r'\bs0*(\d{1,3})\b|\bseason\s*0*(\d{1,3})\b'),
    (match) => 'season ${int.parse(match.group(1) ?? match.group(2)!)}',
  );
}

const _seasonWords = {
  'first': 1,
  'second': 2,
  'third': 3,
  'fourth': 4,
  'fifth': 5,
  'sixth': 6,
  'seventh': 7,
  'eighth': 8,
  'ninth': 9,
  'tenth': 10,
};

const _romanInstallments = {
  'ii': 2,
  'iii': 3,
  'iv': 4,
  'v': 5,
  'vi': 6,
  'vii': 7,
  'viii': 8,
  'ix': 9,
  'x': 10,
};

final _downloadTechnicalSuffix = RegExp(
  r'(?:^|[ ._(\[\]-])(?:2160p|1080p|720p|480p|4k|WEB[ ._-]*DL|WEBRip|Blu[ ._-]*Ray|BDRip|BD|x264|x265|h[ ._]*26[45]|HEVC|AVC|HDR10?|DV|DUAL[ ._-]*AUDIO|AAC|FLAC|DTS)(?=$|[^A-Za-z0-9])',
  caseSensitive: false,
);

String _stripReleaseTags(
  String value, {
  bool preserveEpisode = false,
}) => value.replaceAllMapped(RegExp(r'\[([^\]\r\n]{1,100})\]'), (match) {
  final content = match.group(1)!;
  if (RegExp(
    r'^(?:s\d{1,3}|season[ ._]*(?:\d{1,3}|ii|iii|iv|v|vi|vii|viii|ix|x)|\d{1,3}(?:st|nd|rd|th)[ ._]+season)$',
    caseSensitive: false,
  ).hasMatch(content)) {
    return ' $content ';
  }
  if (RegExp(r'^(?:19\d{2}|20\d{2})$').hasMatch(content)) {
    return ' ($content) ';
  }
  if (preserveEpisode &&
      RegExp(
        r'^(?:(?:s\d{1,3}[ ._-]*)?(?:e|ep|episode)[ ._-]*\d{1,5}|\d{1,3}x\d{1,5}|第\s*\d{1,5}\s*話)',
        caseSensitive: false,
      ).hasMatch(content)) {
    return ' $content ';
  }
  return ' ';
}).trim();

({String title, String displayTitle, int? season, int? year})? _downloadTitle(
  String raw,
) {
  var display = _stripReleaseTags(raw)
      .split(_downloadTechnicalSuffix)
      .first
      .replaceAll(RegExp(r'[._]+'), ' ')
      .replaceAll(RegExp(r'\(\s*\d{1,3}\s*[-~]\s*\d{1,3}\s*\)'), ' ');
  final yearExpression = RegExp(r'(?:^|[\s(])(19\d{2}|20\d{2})(?=$|[\s)])');
  final years = yearExpression
      .allMatches(display)
      .map((match) => int.parse(match.group(1)!))
      .toSet();
  if (years.length > 1) return null;
  display = display.replaceAll(yearExpression, ' ');
  final key = _seasonTitleKey(display);
  final seasonExpression = RegExp(r'\bseason (\d{1,3})\b');
  final seasons = seasonExpression
      .allMatches(key)
      .map((match) => int.parse(match.group(1)!))
      .toSet();
  if (seasons.length > 1) return null;
  // Remove the original markers while preserving display capitalization.
  display = display
      .replaceAll(
        RegExp(
          r'\b(?:s\d{1,3}|season[ ]*(?:\d{1,3}|ii|iii|iv|v|vi|vii|viii|ix|x)|\d{1,3}(?:st|nd|rd|th)[ ]+season|(?:first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth)[ ]+season)\b',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'[()]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s-]+|[\s-]+$'), '')
      .trim();
  final title = _titleKey(display);
  if (title.length < 2 || title.length > 240) return null;
  return (
    title: title,
    displayTitle: display,
    season: seasons.firstOrNull,
    year: years.firstOrNull,
  );
}
