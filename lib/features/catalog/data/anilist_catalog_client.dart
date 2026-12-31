import 'dart:collection';
import 'dart:convert';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';
import 'package:anime_tv/core/network/service_health_interceptor.dart'
    show isAniListCatalogTransportFailure, serviceRequestOperationKey;

import 'package:anime_tv/core/network/anilist_request_gate.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/catalog/data/kitsu_catalog_fallback.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/domain/catalog_freshness_policy.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:anime_tv/features/catalog/domain/anime_trailer.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/catalog/domain/catalog_availability_exception.dart';
import 'package:anime_tv/features/catalog/domain/franchise_watch_order.dart';
import 'package:dio/dio.dart';

/// A catalog failure whose retryability is known without exposing the request
/// URL, GraphQL variables, account state, or response payload.
class AniListCatalogException implements RecoverableCatalogFailure {
  const AniListCatalogException(
    this.message, {
    required this.retryable,
    this.httpStatus,
    this.publicAccessDenied = false,
  });

  final String message;
  final bool retryable;
  final int? httpStatus;
  final bool publicAccessDenied;

  @override
  bool get isExpectedServiceFailure => retryable || publicAccessDenied;

  @override
  String toString() => message;
}

class AniListCatalogClient {
  static const _fallbackMaxStaleAge = Duration(hours: 24);
  static const _jikanMappingConcurrency = 4;
  static const _jikanSchedulePageLimit = 4;
  static const _jikanSchedulePageSize = 25;
  static const _episodeMetadataCacheLimit = 16;
  static const _episodeMetadataLimit = 5000;
  static const _episodeTitleLimit = 180;
  static const _episodeSynopsisLimit = 1200;

  AniListCatalogClient({
    Dio? dio,
    AniListRequestGate? requestGate,
    Dio? kitsuDio,
    Dio? jikanDio,
    Dio? aniZipDio,
    Dio? episodeMetadataDio,
    DateTime Function()? now,
  }) : _dio = withAniListRequestGate(
         dio ??
             Dio(
               BaseOptions(
                 baseUrl: 'https://graphql.anilist.co',
                 connectTimeout: const Duration(seconds: 10),
                 sendTimeout: const Duration(seconds: 10),
                 receiveTimeout: const Duration(seconds: 15),
                 headers: const {'Accept': 'application/json'},
               ),
             ),
         gate:
             requestGate ??
             (dio == null ? AniListRequestGate.shared : AniListRequestGate()),
       ),
       _now = now ?? DateTime.now,
       _kitsu = KitsuCatalogFallback(dio: kitsuDio),
       _jikanDio =
           jikanDio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://api.jikan.moe/v4/',
               connectTimeout: const Duration(seconds: 6),
               sendTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 8),
               headers: const {'Accept': 'application/json'},
             ),
           ),
       _aniZipDio =
           aniZipDio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://hayase.ani.zip/v1/',
               connectTimeout: const Duration(seconds: 6),
               sendTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 8),
               headers: const {'Accept': 'application/json'},
             ),
           ),
       _episodeMetadataDio =
           episodeMetadataDio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://api.ani.zip/',
               connectTimeout: const Duration(seconds: 6),
               sendTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 8),
               headers: const {'Accept': 'application/json'},
             ),
           );

  final Dio _dio;
  final KitsuCatalogFallback _kitsu;
  final Dio _jikanDio;
  final Dio _aniZipDio;
  final Dio _episodeMetadataDio;
  final DateTime Function() _now;
  final Map<int, DateTime> _episodeMetadataLoadedAt = {};
  final Map<int, String> _knownStudioNames = <int, String>{};
  final Map<int, String> _knownStaffNames = <int, String>{};
  final Map<int, int> _knownAniListIdByMalId = <int, int>{};
  final Map<int, int> _knownMalIdByAniListId = <int, int>{};
  final LinkedHashMap<int, Map<int, CatalogEpisodeMetadata>>
  _episodeMetadataCache =
      LinkedHashMap<int, Map<int, CatalogEpisodeMetadata>>();
  final Map<int, Future<Map<int, CatalogEpisodeMetadata>>>
  _episodeMetadataInFlight = <int, Future<Map<int, CatalogEpisodeMetadata>>>{};

  /// Loads optional episode titles, artwork, summaries, and runtimes from the
  /// same AniZip integration already used for canonical AniList/MAL mapping.
  ///
  /// The result is bounded, identity checked, cached with a small LRU, and
  /// intentionally partial. Missing metadata never blocks the episode UI.
  Future<Map<int, CatalogEpisodeMetadata>> episodeMetadata(
    int aniListId,
  ) async {
    if (aniListId <= 0) return const <int, CatalogEpisodeMetadata>{};
    final cached = _episodeMetadataCache.remove(aniListId);
    final loadedAt = _episodeMetadataLoadedAt[aniListId];
    if (cached != null &&
        loadedAt != null &&
        !_now().isBefore(loadedAt) &&
        _now().difference(loadedAt) < catalogRefreshInterval) {
      _episodeMetadataCache[aniListId] = cached;
      return cached;
    }
    final pending = _episodeMetadataInFlight[aniListId];
    if (pending != null) return pending;

    final request = _fetchEpisodeMetadataSafely(aniListId);
    _episodeMetadataInFlight[aniListId] = request;
    try {
      final refreshed = await request;
      final result = refreshed.isEmpty && cached?.isNotEmpty == true
          ? cached!
          : refreshed;
      _episodeMetadataCache[aniListId] = result;
      _episodeMetadataLoadedAt[aniListId] = _now();
      while (_episodeMetadataCache.length > _episodeMetadataCacheLimit) {
        final oldest = _episodeMetadataCache.keys.first;
        _episodeMetadataCache.remove(oldest);
        _episodeMetadataLoadedAt.remove(oldest);
      }
      return result;
    } finally {
      if (identical(_episodeMetadataInFlight[aniListId], request)) {
        _episodeMetadataInFlight.remove(aniListId);
      }
    }
  }

  Future<Map<int, CatalogEpisodeMetadata>> _fetchEpisodeMetadataSafely(
    int aniListId,
  ) async {
    try {
      return await _fetchEpisodeMetadata(aniListId);
    } catch (_) {
      return const <int, CatalogEpisodeMetadata>{};
    }
  }

  Future<Map<int, CatalogEpisodeMetadata>> _fetchEpisodeMetadata(
    int aniListId,
  ) async {
    final response = await _episodeMetadataDio.get<Map<String, dynamic>>(
      'mappings',
      queryParameters: <String, dynamic>{'anilist_id': aniListId},
      options: Options(
        followRedirects: false,
        maxRedirects: 0,
        receiveDataWhenStatusError: false,
      ),
    );
    final body = response.data;
    if (body == null) return const <int, CatalogEpisodeMetadata>{};

    final mappings = body['mappings'];
    if (mappings is! Map || _integer(mappings['anilist_id']) != aniListId) {
      return const <int, CatalogEpisodeMetadata>{};
    }
    final episodes = body['episodes'];
    if (episodes is! Map || episodes.length > _episodeMetadataLimit) {
      return const <int, CatalogEpisodeMetadata>{};
    }

    final result = <int, CatalogEpisodeMetadata>{};
    for (final entry in episodes.entries) {
      final key = entry.key?.toString() ?? '';
      if (!RegExp(r'^\d{1,5}$').hasMatch(key)) continue;
      final episode = int.tryParse(key);
      final raw = entry.value;
      if (episode == null ||
          episode <= 0 ||
          episode > _episodeMetadataLimit ||
          raw is! Map) {
        continue;
      }
      final declaredEpisode = raw['episode']?.toString();
      if (declaredEpisode != null &&
          declaredEpisode.isNotEmpty &&
          int.tryParse(declaredEpisode) != episode) {
        continue;
      }
      final titles = raw['title'];
      final title = titles is Map
          ? _boundedEpisodeText(
              titles['en'] ?? titles['x-jat'] ?? titles['ja'],
              _episodeTitleLimit,
            )
          : null;
      final synopsis = _boundedEpisodeText(
        raw['summary'] ?? raw['overview'],
        _episodeSynopsisLimit,
      );
      final duration = _integer(raw['runtime'] ?? raw['length']);
      result[episode] = CatalogEpisodeMetadata(
        episode: episode,
        title: title,
        thumbnailUrl: _safeEpisodeArtworkUrl(raw['image']),
        synopsis: synopsis,
        durationMinutes: duration != null && duration > 0 && duration <= 360
            ? duration
            : null,
        tvdbShowId: _positiveEpisodeMappingNumber(
          raw['tvdbShowId'],
          maximum: 100000000,
        ),
        tvdbSeasonNumber: _positiveEpisodeMappingNumber(
          raw['seasonNumber'],
          maximum: 1000,
        ),
        tvdbEpisodeNumber: _positiveEpisodeMappingNumber(raw['episodeNumber']),
        absoluteEpisodeNumber: _positiveEpisodeMappingNumber(
          raw['absoluteEpisodeNumber'],
        ),
      );
    }
    return Map<int, CatalogEpisodeMetadata>.unmodifiable(result);
  }

  int? _positiveEpisodeMappingNumber(Object? value, {int maximum = 100000}) {
    final number = value is int
        ? value
        : value is String
        ? int.tryParse(value)
        : null;
    return number != null && number > 0 && number <= maximum ? number : null;
  }

  String? _boundedEpisodeText(Object? value, int maximumLength) {
    final raw = value?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    final plain = raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.isEmpty) return null;
    return plain.length <= maximumLength
        ? plain
        : '${plain.substring(0, maximumLength - 1).trimRight()}…';
  }

  String? _safeEpisodeArtworkUrl(Object? value) {
    final raw = value?.toString().trim();
    final uri = raw == null ? null : Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return null;
    }
    return uri.toString();
  }

  Future<List<AnimeSummary>> trending({int page = 1}) async {
    const query = r'''
      query TrendingAnime($page: Int!) {
        Page(page: $page, perPage: 20) {
          media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
            id
            idMal
            title { userPreferred english romaji native }
            description(asHtml: false)
            episodes
            averageScore
            genres
            coverImage { extraLarge }
            countryOfOrigin
            originalVoiceCast: characters(perPage: 3, sort: ROLE) {
              edges { voiceActors(language: JAPANESE) { id } }
            }
            bannerImage
            format
            status
            season
            seasonYear
            duration
            synonyms
            isAdult
            startDate { year month day }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';

    try {
      return await _mediaPage(query, {'page': page});
    } catch (error) {
      if (!_isRetryableAniListFailure(error)) rethrow;
      return _fallbackCatalogList(
        operation: 'trending',
        preferJikan: true,
        kitsuRequest: () => _kitsu.trending(page: page),
        jikanRequest: () => _jikanCatalogFallback(
          path: 'top/anime',
          queryParameters: {
            'page': page,
            'limit': 20,
            'filter': 'airing',
            'sfw': true,
          },
          diagnosticMode: 'jikan-trending',
          surface: CatalogCollectionSurface.trending,
        ),
      );
    }
  }

  Future<List<AnimeSummary>> seasonal({DateTime? now, int page = 1}) async {
    final date = now ?? DateTime.now();
    final season = switch (date.month) {
      <= 3 => 'WINTER',
      <= 6 => 'SPRING',
      <= 9 => 'SUMMER',
      _ => 'FALL',
    };
    const query = r'''
      query SeasonalAnime(
        $page: Int!,
        $season: MediaSeason!,
        $year: Int!
      ) {
        Page(page: $page, perPage: 20) {
          media(
            type: ANIME,
            season: $season,
            seasonYear: $year,
            sort: POPULARITY_DESC,
            isAdult: false
          ) {
            id
            idMal
            title { userPreferred english romaji native }
            description(asHtml: false)
            episodes
            averageScore
            genres
            coverImage { extraLarge }
            countryOfOrigin
            originalVoiceCast: characters(perPage: 3, sort: ROLE) {
              edges { voiceActors(language: JAPANESE) { id } }
            }
            bannerImage
            format
            status
            season
            seasonYear
            duration
            synonyms
            isAdult
            startDate { year month day }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';
    try {
      return await _mediaPage(query, {
        'page': page,
        'season': season,
        'year': date.year,
      });
    } catch (error) {
      if (!_isRetryableAniListFailure(error)) rethrow;
      return _fallbackCatalogList(
        operation: 'seasonal',
        preferJikan: true,
        kitsuRequest: () => _kitsu.seasonal(date, page: page),
        jikanRequest: () => _jikanCatalogFallback(
          path: 'seasons/${date.year}/${season.toLowerCase()}',
          queryParameters: {'page': page, 'limit': 20, 'sfw': true},
          diagnosticMode: 'jikan-seasonal',
          surface: CatalogCollectionSurface.seasonal,
        ),
      );
    }
  }

  Future<List<AnimeSummary>> search(String term, {int page = 1}) async {
    const query = r'''
      query SearchAnime($page: Int!, $search: String!) {
        Page(page: $page, perPage: 20) {
          media(
            type: ANIME,
            search: $search,
            sort: SEARCH_MATCH,
            isAdult: false
          ) {
            id
            idMal
            title { userPreferred english romaji native }
            description(asHtml: false)
            episodes
            averageScore
            genres
            coverImage { extraLarge }
            countryOfOrigin
            originalVoiceCast: characters(perPage: 3, sort: ROLE) {
              edges { voiceActors(language: JAPANESE) { id } }
            }
            bannerImage
            format
            status
            season
            seasonYear
            duration
            synonyms
            isAdult
            startDate { year month day }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';
    try {
      return await _mediaPage(query, {'page': page, 'search': term});
    } catch (error) {
      if (!_isRetryableAniListFailure(error)) rethrow;
      return _fallbackCatalogList(
        operation: 'search',
        kitsuRequest: () => _kitsu.search(term, page: page),
        jikanRequest: () => _jikanCatalogFallback(
          path: 'anime',
          queryParameters: {'q': term, 'page': page, 'limit': 20, 'sfw': true},
          diagnosticMode: 'jikan-search',
          surface: CatalogCollectionSurface.search,
          allowKitsuIdentityBridge: false,
        ),
      );
    }
  }

  Future<AnimeSummary> details(int id) async {
    const query = r'''
      query AnimeDetails($id: Int!) {
        Media(id: $id, type: ANIME) {
          id
          idMal
          title { userPreferred english romaji native }
          description(asHtml: false)
          episodes
          averageScore
          genres
          coverImage { extraLarge }
          countryOfOrigin
          originalVoiceCast: characters(perPage: 3, sort: ROLE) {
            edges { voiceActors(language: JAPANESE) { id } }
          }
          bannerImage
          trailer { id site thumbnail }
          format
          status
          season
          seasonYear
          duration
          synonyms
          isAdult
          startDate { year month day }
          nextAiringEpisode { episode airingAt }
          studios(isMain: true) { nodes { id name } }
          staff(perPage: 10, sort: RELEVANCE) {
            nodes { id name { full } image { large } }
          }
          characters(perPage: 12, sort: ROLE) {
            edges {
              role
              node { id name { full } image { large } }
              voiceActors(language: ENGLISH, sort: RELEVANCE) {
                id name { full } image { large }
              }
            }
          }
          relations {
            edges {
              relationType
              node {
                id
                idMal
                type
                title { userPreferred english romaji native }
                description(asHtml: false)
                episodes
                averageScore
                genres
                coverImage { extraLarge }
                countryOfOrigin
                originalVoiceCast: characters(perPage: 3, sort: ROLE) {
                  edges { voiceActors(language: JAPANESE) { id } }
                }
                bannerImage
                format
                status
                season
                seasonYear
                duration
                synonyms
                isAdult
                startDate { year month day }
                nextAiringEpisode { episode airingAt }
              }
            }
          }
        }
      }
    ''';
    try {
      final data = await _graphQl(query, {'id': id}, hasBackup: true);
      final media = data['Media'] as Map<String, dynamic>?;
      if (media == null) {
        throw const AniListCatalogException(
          'Anime not found.',
          retryable: false,
        );
      }
      final anime = _mapAnime(media);
      _rememberCatalogIdentities([anime]);
      return anime;
    } catch (error) {
      if (!_isRetryableAniListFailure(error)) rethrow;
      try {
        final fallback = await _kitsu.detailsForAniListId(id);
        _rememberCatalogIdentities([fallback]);
        await _recordCatalogFallback(
          'kitsu-details',
          source: CatalogMetadataSource.kitsu,
        );
        return fallback;
      } catch (kitsuError) {
        try {
          return await _jikanDetailsFallback(id);
        } catch (jikanError) {
          await _recordCatalogAvailabilityFailure(
            surface: 'details',
            backup: CatalogMetadataSource.kitsu,
            secondBackup: CatalogMetadataSource.jikan,
            outcomes: {
              'primary_outcome': _safeCatalogFailureKind(error),
              'backup_outcome': _safeCatalogFailureKind(kitsuError),
              'second_backup_outcome': _safeCatalogFailureKind(jikanError),
            },
          );
          throw const AnimeDetailsUnavailableException();
        }
      }
    }
  }

  Future<List<AnimeSummary>> discover(
    CatalogFilters filters, {
    int page = 1,
  }) async {
    const query = r'''
      query DiscoverAnime(
        $page: Int!, $search: String, $genre: String, $tag: String,
        $format: MediaFormat,
        $status: MediaStatus, $season: MediaSeason, $year: Int,
        $minimumScore: Int, $isAdult: Boolean, $sort: [MediaSort!]
      ) {
        Page(page: $page, perPage: 30) {
          media(
            type: ANIME, search: $search, isAdult: $isAdult,
            genre: $genre, tag: $tag, format: $format,
            status: $status, season: $season, seasonYear: $year,
            averageScore_greater: $minimumScore, sort: $sort
          ) {
            id idMal title { userPreferred english romaji native }
            description(asHtml: false) episodes averageScore genres
            coverImage { extraLarge } bannerImage format status season
            countryOfOrigin
            originalVoiceCast: characters(perPage: 3, sort: ROLE) {
              edges { voiceActors(language: JAPANESE) { id } }
            }
            seasonYear duration synonyms isAdult startDate { year month day }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';
    final variables = <String, dynamic>{
      // AniList's isAdult=true means "adult titles only". The Discover
      // setting is inclusive, so omit the predicate when enabled and retain
      // the explicit safe-only predicate when it is disabled.
      if (!filters.includeAdult) 'isAdult': false,
      'sort': [filters.sort],
    };
    void addIfPresent(String key, Object? value) {
      if (value != null) variables[key] = value;
    }

    final search = filters.search?.trim();
    addIfPresent('search', search == null || search.isEmpty ? null : search);
    addIfPresent('genre', filters.genre);
    addIfPresent('tag', filters.tag);
    addIfPresent('format', filters.format);
    addIfPresent('status', filters.status);
    addIfPresent('season', filters.season);
    addIfPresent('year', filters.year);
    addIfPresent('minimumScore', filters.minimumScore);
    try {
      return await _discoverPages(query, variables, logicalPage: page);
    } catch (error) {
      // AniList occasionally rejects an otherwise valid filter request with
      // "Illegal operation and value combination" when a sort is combined
      // with other media arguments. Retry the same filters without a server
      // sort instead of leaving Discover unusable. The small returned page is
      // then sorted locally to retain the user's requested ordering.
      if (!_isIllegalDiscoverCombination(error)) {
        if (!_isRetryableAniListFailure(error)) rethrow;
        return _discoverFallback(filters, page: page);
      }
      final retryVariables = Map<String, dynamic>.from(variables)
        ..remove('sort');
      try {
        final results = await _discoverPages(
          query,
          retryVariables,
          logicalPage: page,
        );
        return _sortDiscoverResults(results, filters.sort);
      } catch (retryError) {
        if (!_isRetryableAniListFailure(retryError)) rethrow;
        return _discoverFallback(filters, page: page);
      }
    }
  }

  Future<List<AnimeSummary>> _discoverPages(
    String query,
    Map<String, dynamic> variables, {
    required int logicalPage,
  }) async {
    // Two 30-item pages produce ten rows on the standard TV grid. Keep both
    // requests in one Future so a filter refresh can never render a partial
    // page or combine results belonging to different filter selections.
    final firstApiPage = logicalPage * 2 - 1;
    final pages = await Future.wait([
      for (final page in [firstApiPage, firstApiPage + 1])
        _mediaPage(query, {...variables, 'page': page}),
    ]);
    final uniqueById = <int, AnimeSummary>{};
    for (final page in pages) {
      for (final anime in page) {
        // A boundary duplicate keeps its page-one position and payload.
        uniqueById.putIfAbsent(anime.id, () => anime);
      }
    }
    return uniqueById.values.toList(growable: false);
  }

  Future<List<AiringScheduleEntry>> airingSchedule({
    required DateTime from,
    required DateTime to,
  }) async {
    const query = r'''
      query AiringCalendar($page: Int!, $from: Int!, $to: Int!) {
        Page(page: $page, perPage: 50) {
          pageInfo { hasNextPage }
          airingSchedules(
            airingAt_greater: $from, airingAt_lesser: $to, sort: TIME
          ) {
            episode airingAt
            media {
              id idMal title { userPreferred english romaji native }
              description(asHtml: false) episodes averageScore genres
              coverImage { extraLarge } bannerImage format status season
              countryOfOrigin
              originalVoiceCast: characters(perPage: 3, sort: ROLE) {
                edges { voiceActors(language: JAPANESE) { id } }
              }
              seasonYear duration synonyms isAdult startDate { year month day }
              nextAiringEpisode { episode airingAt }
            }
          }
        }
      }
    ''';
    final entries = <AiringScheduleEntry>[];
    var pageNumber = 1;
    var hasNextPage = true;
    // A week normally spans several AniList pages. Fetching only page one
    // made the followed-only calendar appear empty whenever a user's show was
    // outside the first 50 global airings.
    try {
      while (hasNextPage && pageNumber <= 20) {
        final data = await _graphQl(query, {
          'page': pageNumber,
          'from': from.millisecondsSinceEpoch ~/ 1000,
          'to': to.millisecondsSinceEpoch ~/ 1000,
        }, hasBackup: true);
        final page = data['Page'] as Map<String, dynamic>?;
        final schedules =
            page?['airingSchedules'] as List<dynamic>? ?? const [];
        for (final item in schedules.whereType<Map<String, dynamic>>()) {
          final media = item['media'];
          final episode = item['episode'];
          final airingAt = item['airingAt'];
          if (media is! Map<String, dynamic> ||
              episode is! int ||
              airingAt is! int) {
            continue;
          }
          final anime = _mapAnime(media);
          if (anime.isAdult) continue;
          entries.add(
            AiringScheduleEntry(
              anime: anime,
              episode: episode,
              airingAt: DateTime.fromMillisecondsSinceEpoch(airingAt * 1000),
            ),
          );
        }
        final pageInfo = page?['pageInfo'] as Map<String, dynamic>?;
        hasNextPage = pageInfo?['hasNextPage'] == true;
        pageNumber++;
      }
      return entries;
    } catch (error) {
      if (!_isRetryableAniListFailure(error)) rethrow;
      return _jikanAiringFallback(from: from, to: to);
    }
  }

  /// Public, newest-first episode airings plus dated movie/special premieres.
  /// No source execution, stream probe or tracker token enters this query.
  Future<LatestReleasePage> latestReleases({
    int page = 1,
    DateTime? asOf,
    LatestReleaseKind kind = LatestReleaseKind.all,
    Set<int>? mediaIds,
  }) async {
    if (page < 1 || page > 20) throw ArgumentError.value(page, 'page');
    final snapshot = (asOf ?? _now()).toUtc();
    if (mediaIds != null && mediaIds.isEmpty) {
      return LatestReleasePage(
        items: const [],
        hasNextPage: false,
        asOf: snapshot,
      );
    }
    if (mediaIds != null &&
        (mediaIds.length > 10000 || mediaIds.any((id) => id <= 0))) {
      throw const FormatException('Invalid release list identities.');
    }
    const query = r'''
      query LatestReleases($page: Int!, $from: Int!, $to: Int!,
        $dateFrom: FuzzyDateInt!, $dateTo: FuzzyDateInt!, $ids: [Int],
        $formats: [MediaFormat], $airings: Boolean!, $premieres: Boolean!) {
        episodes: Page(page: $page, perPage: 50) @include(if: $airings) {
          pageInfo { hasNextPage }
          airingSchedules(airingAt_greater: $from, airingAt_lesser: $to,
            mediaId_in: $ids, sort: TIME_DESC) {
            episode airingAt media { ...ReleaseAnime }
          }
        }
        premieres: Page(page: $page, perPage: 50) @include(if: $premieres) {
          pageInfo { hasNextPage }
          media(type: ANIME, isAdult: false, id_in: $ids,
            format_in: $formats, status_not: NOT_YET_RELEASED,
            startDate_greater: $dateFrom, startDate_lesser: $dateTo,
            sort: START_DATE_DESC) { ...ReleaseAnime }
        }
      }
      fragment ReleaseAnime on Media {
        id idMal title { userPreferred english romaji native }
        description(asHtml: false) episodes averageScore genres
        coverImage { extraLarge } bannerImage format status season seasonYear
        countryOfOrigin duration synonyms isAdult startDate { year month day }
        nextAiringEpisode { episode airingAt }
      }
    ''';
    int dateInt(DateTime value) =>
        value.year * 10000 + value.month * 100 + value.day;
    final oldest = snapshot.subtract(latestReleaseWindow);
    final ids = mediaIds == null ? null : (mediaIds.toList()..sort());
    final data = await _graphQl(query, {
      'page': page,
      'from': oldest.millisecondsSinceEpoch ~/ 1000 - 1,
      'to': snapshot.millisecondsSinceEpoch ~/ 1000 + 1,
      'dateFrom': dateInt(oldest.subtract(const Duration(days: 1))),
      'dateTo': dateInt(snapshot.add(const Duration(days: 1))),
      // AniList's list-filter resolvers fail on explicit null. Omit the
      // variable for All shows so GraphQL treats the filter as absent.
      'ids': ?ids,
      'formats': switch (kind) {
        LatestReleaseKind.movies => ['MOVIE'],
        LatestReleaseKind.specials => ['SPECIAL', 'OVA'],
        _ => ['MOVIE', 'SPECIAL', 'OVA'],
      },
      'airings': kind != LatestReleaseKind.movies,
      'premieres': kind != LatestReleaseKind.episodes,
    }, useStaleOnError: false);
    final episodes = data['episodes'] as Map<String, dynamic>?;
    final premieres = data['premieres'] as Map<String, dynamic>?;
    final entries = <LatestRelease>[];
    for (final item in (episodes?['airingSchedules'] as List? ?? const [])) {
      if (item is! Map ||
          item['media'] is! Map<String, dynamic> ||
          item['episode'] is! int ||
          item['airingAt'] is! int) {
        continue;
      }
      final seconds = item['airingAt'] as int;
      if (seconds <= 0 || seconds > 9999999999) continue;
      final anime = _mapAnime(item['media'] as Map<String, dynamic>);
      if (mediaIds != null && !mediaIds.contains(anime.id)) continue;
      entries.add(
        LatestRelease(
          anime: anime,
          releasedAt: DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          ),
          episode: item['episode'] as int,
          kind: LatestRelease.kindFor(anime),
        ),
      );
    }
    for (final item in (premieres?['media'] as List? ?? const [])) {
      if (item is! Map<String, dynamic>) continue;
      final date = item['startDate'];
      if (date is! Map ||
          date['year'] is! int ||
          date['month'] is! int ||
          date['day'] is! int) {
        continue;
      }
      final year = date['year'] as int,
          month = date['month'] as int,
          day = date['day'] as int;
      if (year < 1900 ||
          year > 2200 ||
          month < 1 ||
          month > 12 ||
          day < 1 ||
          day > 31) {
        continue;
      }
      final releaseDate = DateTime.utc(year, month, day);
      if (releaseDate.month != month || releaseDate.day != day) continue;
      final anime = _mapAnime(item);
      if (mediaIds != null && !mediaIds.contains(anime.id)) continue;
      entries.add(
        LatestRelease(
          anime: anime,
          releasedAt: releaseDate,
          dateOnly: true,
          kind: LatestRelease.kindFor(anime),
        ),
      );
    }
    _rememberCatalogIdentities(entries.map((entry) => entry.anime));
    return LatestReleasePage(
      items: mergeLatestReleases(entries, asOf: snapshot, kind: kind),
      hasNextPage:
          (episodes?['pageInfo'] as Map?)?['hasNextPage'] == true ||
          (premieres?['pageInfo'] as Map?)?['hasNextPage'] == true,
      asOf: snapshot,
    );
  }

  /// Resolve MAL-only tracker entries in bounded batches, not fuzzy titles or
  /// Home's capped Watching shelf. Used only after choosing the My List filter.
  Future<Set<int>> releaseIdsForMalIds(Set<int> malIds) async {
    if (malIds.length > 10000 || malIds.any((id) => id <= 0)) {
      throw const FormatException('Invalid release list identities.');
    }
    final result = <int>{};
    final missing = <int>[];
    for (final id in malIds) {
      final known = _knownAniListIdByMalId[id];
      if (known == null) {
        missing.add(id);
      } else {
        result.add(known);
      }
    }
    missing.sort();
    const query = r'''
      query LatestReleaseListIds($ids: [Int]!) {
        Page(page: 1, perPage: 50) {
          media(type: ANIME, idMal_in: $ids, isAdult: false) { id idMal }
        }
      }
    ''';
    for (var offset = 0; offset < missing.length; offset += 50) {
      final batch = missing.skip(offset).take(50).toList(growable: false);
      final data = await _graphQl(query, {'ids': batch});
      final page = data['Page'] as Map?;
      for (final item in page?['media'] as List? ?? const []) {
        if (item is! Map || item['id'] is! int || item['idMal'] is! int) {
          continue;
        }
        final id = item['id'] as int, malId = item['idMal'] as int;
        if (id <= 0 || !batch.contains(malId)) continue;
        _knownAniListIdByMalId[malId] = id;
        _knownMalIdByAniListId[id] = malId;
        result.add(id);
      }
    }
    return Set.unmodifiable(result);
  }

  // Keep collection cards shallow: AniList's nested voiceActors resolver fails
  // inside Studio/Staff media connections. Full cast still loads in details.
  static const _creditAnimeFragment = r'''
    fragment CreditAnime on Media {
      id idMal type title { userPreferred english romaji native }
      description(asHtml: false) episodes averageScore genres
      coverImage { extraLarge } bannerImage format status season
      countryOfOrigin
      seasonYear duration synonyms isAdult startDate { year month day }
      nextAiringEpisode { episode airingAt }
    }
  ''';

  Future<List<AnimeSummary>> studioAnime(int studioId) async =>
      (await studioAnimePage(studioId)).items;

  Future<CatalogCreditsPage> studioAnimePage(
    int studioId, {
    int page = 1,
  }) async {
    if (studioId <= 0 || page <= 0) throw ArgumentError('Invalid studio page.');
    const query =
        r'''
      query StudioAnime($id: Int!, $page: Int!) {
        Studio(id: $id) {
          media(page: $page, perPage: 25, sort: POPULARITY_DESC, isMain: true) {
            pageInfo { hasNextPage }
            nodes { ...CreditAnime }
          }
        }
      }
    ''' +
        _creditAnimeFragment;
    try {
      final data = await _graphQl(query, {
        'id': studioId,
        'page': page,
      }, hasBackup: page == 1);
      final studio = data['Studio'] as Map<String, dynamic>?;
      final media = studio?['media'] as Map<String, dynamic>?;
      return _creditPage([media]);
    } catch (error) {
      if (page != 1 || !_isRetryableAniListFailure(error)) rethrow;
      return CatalogCreditsPage(
        items: await _jikanStudioFallback(studioId, primaryError: error),
      );
    }
  }

  Future<List<AnimeSummary>> staffAnime(int staffId) async =>
      (await staffAnimePage(staffId)).items;

  Future<CatalogCreditsPage> staffAnimePage(int staffId, {int page = 1}) async {
    if (staffId <= 0 || page <= 0) throw ArgumentError('Invalid staff page.');
    const query =
        r'''
      query StaffAnime($id: Int!, $page: Int!) {
        Staff(id: $id) {
          staffMedia(page: $page, perPage: 25, type: ANIME, sort: POPULARITY_DESC) {
            pageInfo { hasNextPage }
            nodes { ...CreditAnime }
          }
          characterMedia(page: $page, perPage: 25, sort: POPULARITY_DESC) {
            pageInfo { hasNextPage }
            nodes { ...CreditAnime }
          }
        }
      }
    ''' +
        _creditAnimeFragment;
    try {
      final data = await _graphQl(query, {
        'id': staffId,
        'page': page,
      }, hasBackup: page == 1);
      final staff = data['Staff'] as Map<String, dynamic>?;
      return _creditPage([
        staff?['characterMedia'] as Map<String, dynamic>?,
        staff?['staffMedia'] as Map<String, dynamic>?,
      ]);
    } catch (error) {
      if (page != 1 || !_isRetryableAniListFailure(error)) rethrow;
      return CatalogCreditsPage(
        items: await _jikanStaffFallback(staffId, primaryError: error),
      );
    }
  }

  CatalogCreditsPage _creditPage(List<Map<String, dynamic>?> connections) {
    final unique = <int, AnimeSummary>{};
    for (final media in connections) {
      for (final node
          in (media?['nodes'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()) {
        // characterMedia has no type filter. Never route a manga ID to anime.
        if (node['type'] != null && node['type'] != 'ANIME') continue;
        final anime = _mapAnime(node);
        if (!anime.isAdult) unique.putIfAbsent(anime.id, () => anime);
      }
    }
    final items = List<AnimeSummary>.unmodifiable(unique.values);
    _rememberCatalogIdentities(items);
    return CatalogCreditsPage(
      items: items,
      hasNextPage: connections.any(
        (media) => (media?['pageInfo'] as Map?)?['hasNextPage'] == true,
      ),
    );
  }

  Future<CatalogCharacterDetails> characterDetails(int characterId) async {
    if (characterId <= 0) throw ArgumentError('Invalid character.');
    const query = r'''
      query CharacterDetails($id: Int!) {
        Character(id: $id) {
          id name { full native } image { large }
          description(asHtml: false) age gender bloodType
          dateOfBirth { month day }
        }
      }
    ''';
    final data = await _graphQl(query, {'id': characterId});
    final character = data['Character'];
    if (character is! Map<String, dynamic> || character['id'] != characterId) {
      throw const AniListCatalogException(
        'Character information is not available.',
        retryable: false,
      );
    }
    final name = character['name'] as Map?;
    final birth = character['dateOfBirth'] as Map?;
    String? optionalText(Object? value) {
      final text = value?.toString().trim();
      return text == null || text.isEmpty ? null : text;
    }

    final month = _integer(birth?['month']);
    final day = _integer(birth?['day']);
    final validBirthday =
        month != null &&
        month >= 1 &&
        month <= 12 &&
        day != null &&
        day >= 1 &&
        day <= 31 &&
        DateTime(2000, month, day).month == month;
    return CatalogCharacterDetails(
      id: characterId,
      name: optionalText(name?['full']) ?? 'Unknown',
      nativeName: optionalText(name?['native']),
      imageUrl: optionalText((character['image'] as Map?)?['large']),
      description: character['description'] as String? ?? '',
      age: optionalText(character['age']),
      gender: optionalText(character['gender']),
      bloodType: optionalText(character['bloodType']),
      birthMonth: validBirthday ? month : null,
      birthDay: validBirthday ? day : null,
    );
  }

  Future<List<AnimeSummary>> _fallbackCatalogList({
    required String operation,
    required Future<List<AnimeSummary>> Function() kitsuRequest,
    required Future<List<AnimeSummary>> Function() jikanRequest,
    bool preferJikan = false,
  }) async {
    if (preferJikan) {
      try {
        return _uniqueCatalogResults(await jikanRequest());
      } catch (error) {
        if (!_isExpectedBackupFailure(error)) rethrow;
        // The independent Kitsu backup gets the next bounded attempt.
      }
      try {
        final results = _uniqueCatalogResults(await kitsuRequest());
        _rememberCatalogIdentities(results);
        await _recordCatalogFallback(
          'kitsu-$operation',
          source: CatalogMetadataSource.kitsu,
        );
        return results;
      } catch (error) {
        if (!_isExpectedBackupFailure(error)) rethrow;
        return _collectionUnavailable(operation, error);
      }
    }
    try {
      final results = _uniqueCatalogResults(await kitsuRequest());
      _rememberCatalogIdentities(results);
      await _recordCatalogFallback(
        'kitsu-$operation',
        source: CatalogMetadataSource.kitsu,
      );
      return results;
    } catch (error) {
      if (!_isExpectedBackupFailure(error)) rethrow;
      // The independent Jikan backup gets the next bounded attempt.
    }

    try {
      final results = _uniqueCatalogResults(await jikanRequest());
      _rememberCatalogIdentities(results);
      return results;
    } catch (error) {
      if (!_isExpectedBackupFailure(error)) rethrow;
      return _collectionUnavailable(operation, error);
    }
  }

  Future<List<AnimeSummary>> _discoverFallback(
    CatalogFilters filters, {
    required int page,
  }) => _fallbackCatalogList(
    operation: 'discover',
    preferJikan: true,
    kitsuRequest: () => _kitsu.discover(filters, page: page),
    jikanRequest: () => _jikanDiscoverFallback(filters, page: page),
  );

  Future<AnimeSummary> _jikanDetailsFallback(int aniListId) async {
    final malId = await _resolveMalIdForAniList(aniListId);
    if (malId == null) {
      throw StateError('The second backup could not map this anime.');
    }
    final body = await _jikanGet('anime/$malId/full');
    final resources = _jikanResources(body['data']);
    if (resources.isEmpty) {
      throw StateError('The second backup returned incomplete anime data.');
    }
    final anime = await _mapJikanResource(
      resources.first,
      knownAniListId: aniListId,
    );
    if (anime == null) {
      throw StateError('The second backup returned an unsafe anime mapping.');
    }
    _rememberCatalogIdentities([anime]);
    await _recordCatalogFallback(
      'jikan-details',
      source: CatalogMetadataSource.jikan,
    );
    return anime;
  }

  List<AnimeSummary> _uniqueCatalogResults(Iterable<AnimeSummary> values) {
    final unique = <int, AnimeSummary>{};
    for (final anime in values) {
      if (anime.id <= 0 || anime.isAdult) continue;
      unique.putIfAbsent(anime.id, () => anime);
    }
    return List.unmodifiable(unique.values);
  }

  Future<List<AnimeSummary>> _jikanCatalogFallback({
    required String path,
    required Map<String, dynamic> queryParameters,
    required String diagnosticMode,
    required CatalogCollectionSurface surface,
    bool allowKitsuIdentityBridge = true,
  }) async {
    try {
      final body = await _jikanGet(path, queryParameters: queryParameters);
      final results = await _mapJikanResources(
        _jikanResources(body['data']),
        allowKitsuIdentityBridge: allowKitsuIdentityBridge,
      );
      _rememberCatalogIdentities(results);
      await _recordCatalogFallback(
        diagnosticMode,
        source: CatalogMetadataSource.jikan,
      );
      return results;
    } on DioException catch (error) {
      if (!_isExpectedBackupTransportFailure(error)) rethrow;
      throw CatalogCollectionUnavailableException(surface);
    }
  }

  Future<List<AnimeSummary>> _jikanDiscoverFallback(
    CatalogFilters filters, {
    required int page,
  }) async {
    try {
      // Jikan does not distinguish AniList's TV_SHORT format from TV. Do not
      // silently fill a TV Short collection with full-length television shows.
      if (filters.format == 'TV_SHORT') {
        await _recordCatalogFallback('jikan-discover-tv-short-unsupported');
        return const [];
      }

      final query = <String, dynamic>{
        'page': page,
        'limit': 25,
        // The toggle is inclusive, not adult-only. Jikan can therefore
        // provide its safe subset during an AniList outage instead of leaving
        // Discover blank; AniList remains authoritative for adult metadata.
        'sfw': true,
      };
      final search = filters.search?.trim();
      final tag = filters.tag?.trim();
      if (search != null && search.isNotEmpty) {
        query['q'] = search;
      }
      final type = _jikanType(filters.format);
      if (type != null) query['type'] = type;
      final status = _jikanStatusFilter(filters.status);
      if (status != null) query['status'] = status;
      if (filters.minimumScore case final score?) {
        query['min_score'] = score / 10;
      }
      final dateRange = _jikanDateRange(filters.season, filters.year);
      if (dateRange case (final start, final end)) {
        query['start_date'] = _isoDate(start);
        query['end_date'] = _isoDate(end);
      }
      final genreIds = <int>{};
      if (filters.genre case final genre?) {
        final genreId = await _jikanGenreId(genre);
        if (genreId == null) {
          await _recordCatalogFallback('jikan-discover-genre-unsupported');
          return const [];
        }
        genreIds.add(genreId);
      }
      if (tag != null && tag.isNotEmpty) {
        // AniList tags do not have a general Jikan equivalent. Only an exact
        // Jikan genre-name match is safe enough to preserve the filter.
        final tagGenreId = await _jikanGenreId(tag);
        if (tagGenreId == null) {
          await _recordCatalogFallback('jikan-discover-tag-unsupported');
          return const [];
        }
        genreIds.add(tagGenreId);
      }
      if (genreIds.isNotEmpty) {
        query['genres'] = genreIds.length == 1
            ? genreIds.single
            : genreIds.join(',');
      }
      final sort = _jikanSort(filters.sort);
      query['order_by'] = sort.$1;
      query['sort'] = sort.$2;

      final body = await _jikanGet('anime', queryParameters: query);
      var results = await _mapJikanResources(_jikanResources(body['data']));
      results = _filterDiscoverFallback(results, filters);
      results = _sortDiscoverResults(results, filters.sort);
      _rememberCatalogIdentities(results);
      await _recordCatalogFallback('jikan-discover');
      return results;
    } on DioException catch (error) {
      if (!_isExpectedBackupTransportFailure(error)) rethrow;
      throw const CatalogCollectionUnavailableException(
        CatalogCollectionSurface.discover,
      );
    }
  }

  Future<List<AiringScheduleEntry>> _jikanAiringFallback({
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final resources = <int, Map<String, dynamic>>{};
      // Jikan's weekly schedule is paginated. Follow its explicit pagination
      // marker through a small hard bound so a followed show is not limited to
      // the first response page and an unhealthy provider cannot cause an
      // unbounded crawl.
      for (
        var pageNumber = 1;
        pageNumber <= _jikanSchedulePageLimit;
        pageNumber++
      ) {
        final body = await _jikanGet(
          'schedules',
          queryParameters: {
            'page': pageNumber,
            'limit': _jikanSchedulePageSize,
            'sfw': true,
            'kids': false,
            'unapproved': false,
          },
        );
        for (final item in _jikanResources(body['data'])) {
          final malId = _integer(item['mal_id']);
          if (malId != null) resources.putIfAbsent(malId, () => item);
        }
        final pagination = body['pagination'] as Map<String, dynamic>?;
        if (pagination?['has_next_page'] != true) break;
      }

      final entries = <AiringScheduleEntry>[];
      final scheduledItems = <Map<String, dynamic>>[];
      final scheduledTimes = <DateTime>[];
      for (final item in resources.values) {
        final airingAt = _jikanAiringAt(item, from: from, to: to);
        if (airingAt == null) continue;
        scheduledItems.add(item);
        scheduledTimes.add(airingAt);
      }
      final mappedItems = await _mapJikanResourceBatch(scheduledItems);
      for (var index = 0; index < scheduledItems.length; index++) {
        final item = scheduledItems[index];
        final anime = mappedItems[index];
        if (anime == null) continue;
        final episode = _knownJikanEpisode(item, anime);
        if (episode == null) continue;
        entries.add(
          AiringScheduleEntry(
            anime: anime,
            episode: episode,
            airingAt: scheduledTimes[index],
          ),
        );
      }
      entries.sort((left, right) => left.airingAt.compareTo(right.airingAt));
      _rememberCatalogIdentities(entries.map((entry) => entry.anime));
      await _recordCatalogFallback('jikan-airing');
      return List.unmodifiable(entries);
    } catch (_) {
      await _recordCatalogAvailabilityFailure(
        surface: 'airing-calendar',
        backup: CatalogMetadataSource.jikan,
      );
      throw const AiringCalendarUnavailableException();
    }
  }

  Future<List<AnimeSummary>> _jikanStudioFallback(
    int studioId, {
    required Object primaryError,
  }) async {
    final name = _knownStudioNames[studioId];
    if (name == null || name.isEmpty) {
      // AniList and MAL/Jikan do not share studio IDs. Without a previously
      // mapped name, returning unrelated studio titles would be worse than an
      // honest empty collection. This branch is only reachable through a
      // stale/deep link because cold backup details expose no studio links.
      await _recordCatalogFallback('jikan-studio-safe-empty');
      return const [];
    }
    try {
      final lookup = await _jikanGet(
        'producers',
        queryParameters: {'q': name, 'limit': 10},
      );
      final producer = _bestJikanNamedMatch(
        _jikanResources(lookup['data']),
        name,
        nameKeys: const ['title'],
      );
      final producerId = _integer(producer?['mal_id']);
      if (producerId == null) return const [];
      final body = await _jikanGet(
        'anime',
        queryParameters: {
          'producers': producerId,
          'order_by': 'popularity',
          'sort': 'asc',
          'limit': 25,
          'sfw': true,
        },
      );
      final results = await _mapJikanResources(_jikanResources(body['data']));
      _rememberCatalogIdentities(results);
      await _recordCatalogFallback('jikan-studio');
      return results;
    } on DioException catch (error) {
      if (!_isExpectedBackupTransportFailure(error)) rethrow;
      await _recordCatalogAvailabilityFailure(
        surface: 'studio',
        backup: CatalogMetadataSource.jikan,
        outcomes: {
          'primary_outcome': _safeCatalogFailureKind(primaryError),
          'backup_outcome': _safeCatalogFailureKind(error),
        },
      );
      throw const CatalogCollectionUnavailableException(
        CatalogCollectionSurface.studio,
      );
    }
  }

  Future<List<AnimeSummary>> _jikanStaffFallback(
    int staffId, {
    required Object primaryError,
  }) async {
    final name = _knownStaffNames[staffId];
    if (name == null || name.isEmpty) {
      await _recordCatalogFallback('jikan-staff-safe-empty');
      return const [];
    }
    try {
      final lookup = await _jikanGet(
        'people',
        queryParameters: {'q': name, 'limit': 10},
      );
      final person = _bestJikanNamedMatch(
        _jikanResources(lookup['data']),
        name,
        nameKeys: const ['name'],
      );
      final personId = _integer(person?['mal_id']);
      if (personId == null) return const [];
      final body = await _jikanGet('people/$personId/full');
      final data = body['data'];
      final resources = <int, Map<String, dynamic>>{};
      if (data is Map<String, dynamic>) {
        for (final group in ['anime', 'voices']) {
          for (final item in _jikanResources(data[group])) {
            final anime = item['anime'];
            if (anime is! Map<String, dynamic>) continue;
            final malId = _integer(anime['mal_id']);
            if (malId != null) resources.putIfAbsent(malId, () => anime);
          }
        }
      }
      final results = await _mapJikanResources(resources.values.toList());
      _rememberCatalogIdentities(results);
      await _recordCatalogFallback('jikan-staff');
      return results;
    } on DioException catch (error) {
      if (!_isExpectedBackupTransportFailure(error)) rethrow;
      await _recordCatalogAvailabilityFailure(
        surface: 'staff',
        backup: CatalogMetadataSource.jikan,
        outcomes: {
          'primary_outcome': _safeCatalogFailureKind(primaryError),
          'backup_outcome': _safeCatalogFailureKind(error),
        },
      );
      throw const CatalogCollectionUnavailableException(
        CatalogCollectionSurface.staff,
      );
    }
  }

  Future<Map<String, dynamic>> _jikanGet(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final query = queryParameters ?? const <String, dynamic>{};
    final cacheKey =
        'jikan-catalog:${Uri(path: path, queryParameters: query.map((key, value) => MapEntry(key, '$value')))}';
    try {
      final cached = await TetoTvDatabase.instance.cachedJson(
        cacheKey,
        maxStaleAge: catalogRefreshInterval,
      );
      if (cached != null) return cached;
    } catch (_) {
      // Unit tests and unsupported platforms may not provide sqflite.
    }
    try {
      final response = await _jikanDio.get<Map<String, dynamic>>(
        path,
        queryParameters: query,
      );
      final body = response.data ?? const <String, dynamic>{};
      try {
        await TetoTvDatabase.instance.cacheJson(
          cacheKey,
          body,
          maxAge: catalogRefreshInterval,
        );
      } catch (_) {
        // Read-only fallback caching is best effort.
      }
      return body;
    } catch (_) {
      try {
        final stale = await TetoTvDatabase.instance.cachedJson(
          cacheKey,
          allowExpired: true,
          maxStaleAge: _fallbackMaxStaleAge,
        );
        if (stale != null) return stale;
      } catch (_) {
        // Preserve the backup provider failure below.
      }
      rethrow;
    }
  }

  Future<List<AnimeSummary>> _mapJikanResources(
    List<Map<String, dynamic>> resources, {
    bool allowKitsuIdentityBridge = true,
  }) async {
    final unique = <int, AnimeSummary>{};
    final mapped = await _mapJikanResourceBatch(
      resources,
      allowKitsuIdentityBridge: allowKitsuIdentityBridge,
    );
    for (final anime in mapped) {
      if (anime != null) unique.putIfAbsent(anime.id, () => anime);
    }
    return List.unmodifiable(unique.values);
  }

  Future<List<AnimeSummary?>> _mapJikanResourceBatch(
    List<Map<String, dynamic>> resources, {
    bool allowKitsuIdentityBridge = true,
  }) async {
    final mapped = <AnimeSummary?>[];
    for (
      var start = 0;
      start < resources.length;
      start += _jikanMappingConcurrency
    ) {
      final proposedEnd = start + _jikanMappingConcurrency;
      final end = proposedEnd < resources.length
          ? proposedEnd
          : resources.length;
      mapped.addAll(
        await Future.wait(
          resources
              .sublist(start, end)
              .map(
                (resource) => _mapJikanResource(
                  resource,
                  allowKitsuIdentityBridge: allowKitsuIdentityBridge,
                ),
              ),
        ),
      );
    }
    return List.unmodifiable(mapped);
  }

  Future<AnimeSummary?> _mapJikanResource(
    Map<String, dynamic> resource, {
    int? knownAniListId,
    bool allowKitsuIdentityBridge = true,
  }) async {
    final malId = _integer(resource['mal_id']);
    final title = _firstTitle([
      resource['title_english']?.toString(),
      resource['title']?.toString(),
      resource['title_japanese']?.toString(),
    ]);
    if (malId == null || malId <= 0 || title == 'Untitled') return null;
    if (_isJikanAdult(resource)) return null;
    final aniListId =
        knownAniListId ??
        await _resolveAniListIdForMal(
          malId,
          title: title,
          allowKitsuIdentityBridge: allowKitsuIdentityBridge,
        );
    if (aniListId == null || aniListId <= 0) return null;
    final identity = AnimeSummary(
      id: aniListId,
      idMal: malId,
      title: title,
      titleEnglish: resource['title_english']?.toString().trim(),
      titleRomaji: resource['title']?.toString().trim(),
      titleNative: resource['title_japanese']?.toString().trim(),
      description: '',
      episodes: null,
      score: null,
      metadataSource: CatalogMetadataSource.jikan,
    );
    return _mergeJikanAnime(identity, resource);
  }

  /// Resolves only an explicit catalog ID mapping, never a title guess.
  Future<int?> anilistIdForMal(int malId) => malId <= 0
      ? Future.value(null)
      : _resolveAniListIdForMal(
          malId,
          title: '',
          allowKitsuIdentityBridge: false,
        );

  Future<int?> _resolveAniListIdForMal(
    int malId, {
    required String title,
    bool allowKitsuIdentityBridge = true,
  }) async {
    final known = _knownAniListIdByMalId[malId];
    if (known != null) return known;

    if (allowKitsuIdentityBridge) {
      try {
        final mapped = await _kitsu.search(title);
        // A title-only match can select a remake, sequel, or unrelated title.
        // Accept only Kitsu's explicit mapping to this exact MAL identifier.
        final match = mapped.where((item) => item.idMal == malId).firstOrNull;
        if (match != null) {
          _rememberCatalogIdentities([match]);
          return match.id;
        }
      } catch (_) {
        // The independent crosswalk below remains available.
      }
    }
    // AniZip is an ID crosswalk, not a metadata source. It keeps Jikan's
    // metadata path independent from Kitsu during a cold AniList outage.
    final network = await _aniZipIdentity(malId: malId);
    return network?.$1;
  }

  Future<int?> _resolveMalIdForAniList(int aniListId) async {
    final known = _knownMalIdByAniListId[aniListId];
    if (known != null) return known;
    final network = await _aniZipIdentity(aniListId: aniListId);
    return network?.$2;
  }

  Future<(int, int)?> _aniZipIdentity({int? malId, int? aniListId}) async {
    if ((malId == null) == (aniListId == null)) return null;
    try {
      final response = await _aniZipDio.get<Map<String, dynamic>>(
        'mappings',
        queryParameters: malId != null
            ? {'mal_id': malId}
            : {'anilist_id': aniListId},
      );
      final body = response.data ?? const <String, dynamic>{};
      final mappedAniListId = _integer(body['anilist_id']);
      final mappedMalId = _integer(body['mal_id']);
      if (mappedAniListId == null ||
          mappedAniListId <= 0 ||
          mappedMalId == null ||
          mappedMalId <= 0 ||
          (malId != null && mappedMalId != malId) ||
          (aniListId != null && mappedAniListId != aniListId)) {
        return null;
      }
      _rememberCatalogIdentity(mappedAniListId, mappedMalId);
      return (mappedAniListId, mappedMalId);
    } catch (_) {
      return null;
    }
  }

  void _rememberCatalogIdentities(Iterable<AnimeSummary> values) {
    for (final anime in values) {
      final malId = anime.idMal;
      if (anime.id > 0 && malId != null && malId > 0) {
        _knownAniListIdByMalId[malId] = anime.id;
        _knownMalIdByAniListId[anime.id] = malId;
      }
    }
  }

  void _rememberCatalogIdentity(int aniListId, int malId) {
    _knownAniListIdByMalId[malId] = aniListId;
    _knownMalIdByAniListId[aniListId] = malId;
  }

  AnimeSummary _mergeJikanAnime(
    AnimeSummary mapped,
    Map<String, dynamic> resource,
  ) {
    final images = resource['images'];
    final jpg = images is Map<String, dynamic>
        ? images['jpg'] as Map<String, dynamic>?
        : null;
    final genres = <String>{
      ...mapped.genres,
      for (final key in ['genres', 'themes', 'demographics'])
        ..._jikanResources(resource[key])
            .map((item) => item['name']?.toString().trim())
            .whereType<String>()
            .where((value) => value.isNotEmpty),
    };
    final aired = resource['aired'] as Map<String, dynamic>?;
    final start = DateTime.tryParse(aired?['from']?.toString() ?? '');
    final startDate = start == null
        ? null
        : DateTime(start.year, start.month, start.day);
    final englishTitle = resource['title_english']?.toString().trim();
    final synopsis = _plainText(resource['synopsis']?.toString() ?? '');
    final jikanCover = jpg?['large_image_url']?.toString().trim();
    final trailer = resource['trailer'] as Map<String, dynamic>?;
    final trailerImages = trailer?['images'] as Map<String, dynamic>?;
    return AnimeSummary(
      id: mapped.id,
      idMal: mapped.idMal,
      title: mapped.title,
      titleEnglish: englishTitle == null || englishTitle.isEmpty
          ? mapped.titleEnglish
          : englishTitle,
      titleRomaji: mapped.titleRomaji,
      titleNative:
          resource['title_japanese']?.toString().trim().isNotEmpty == true
          ? resource['title_japanese']!.toString().trim()
          : mapped.titleNative,
      description: synopsis.isEmpty ? mapped.description : synopsis,
      episodes: _integer(resource['episodes']) ?? mapped.episodes,
      score: (resource['score'] as num?)?.toDouble() ?? mapped.score,
      coverImageUrl: jikanCover == null || jikanCover.isEmpty
          ? mapped.coverImageUrl
          : jikanCover,
      bannerImageUrl: mapped.bannerImageUrl,
      trailer:
          AnimeTrailer.tryCreate(
            provider: 'youtube',
            videoId: trailer?['youtube_id'],
            thumbnailUrl:
                trailerImages?['maximum_image_url'] ??
                trailerImages?['large_image_url'] ??
                trailerImages?['image_url'],
          ) ??
          mapped.trailer,
      genres: List.unmodifiable(genres),
      synonyms: mapped.synonyms,
      format: _jikanFormat(resource['type']?.toString()) ?? mapped.format,
      status: _jikanStatus(resource['status']?.toString()) ?? mapped.status,
      season: resource['season']?.toString().toUpperCase() ?? mapped.season,
      seasonYear:
          _integer(resource['year']) ?? start?.year ?? mapped.seasonYear,
      startDate: startDate ?? mapped.startDate,
      durationMinutes:
          _jikanDurationMinutes(resource['duration']?.toString()) ??
          mapped.durationMinutes,
      nextAiringEpisode: mapped.nextAiringEpisode,
      nextAiringAt: mapped.nextAiringAt,
      isAdult: mapped.isAdult,
      relatedAnime: mapped.relatedAnime,
      studios: mapped.studios,
      staff: mapped.staff,
      characters: mapped.characters,
      hasJapaneseVoiceCast: mapped.hasJapaneseVoiceCast,
      countryOfOrigin: mapped.countryOfOrigin,
      metadataSource: CatalogMetadataSource.jikan,
    );
  }

  List<Map<String, dynamic>> _jikanResources(dynamic value) {
    if (value is Map<String, dynamic>) return [value];
    if (value is! List) return const [];
    return value.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  Future<int?> _jikanGenreId(String genre) async {
    final body = await _jikanGet('genres/anime');
    final normalized = _normalizeCatalogName(genre);
    for (final item in _jikanResources(body['data'])) {
      if (_normalizeCatalogName(item['name']?.toString() ?? '') == normalized) {
        return _integer(item['mal_id']);
      }
    }
    return null;
  }

  Map<String, dynamic>? _bestJikanNamedMatch(
    List<Map<String, dynamic>> values,
    String expected, {
    required List<String> nameKeys,
  }) {
    final normalized = _normalizeCatalogName(expected);
    if (normalized.isEmpty) return null;
    final matches = values
        .where(
          (item) => nameKeys.any(
            (key) =>
                _normalizeCatalogName(item[key]?.toString() ?? '') ==
                normalized,
          ),
        )
        .take(2)
        .toList(growable: false);
    return matches.length == 1 ? matches.single : null;
  }

  DateTime? _jikanAiringAt(
    Map<String, dynamic> item, {
    required DateTime from,
    required DateTime to,
  }) {
    final broadcast = item['broadcast'] as Map<String, dynamic>?;
    final weekday = _jikanWeekday(broadcast?['day']?.toString());
    final time = broadcast?['time']?.toString().split(':');
    if (weekday == null || time == null || time.length < 2) return null;
    final hour = int.tryParse(time[0]);
    final minute = int.tryParse(time[1]);
    if (hour == null || minute == null) return null;
    final offset = _jikanTimezoneOffset(broadcast?['timezone']?.toString());
    var localDay = DateTime.utc(
      from.toUtc().year,
      from.toUtc().month,
      from.toUtc().day,
    ).subtract(const Duration(days: 1));
    final lastDay = to.toUtc().add(const Duration(days: 1));
    while (localDay.isBefore(lastDay)) {
      if (localDay.weekday == weekday) {
        final utc = DateTime.utc(
          localDay.year,
          localDay.month,
          localDay.day,
          hour,
          minute,
        ).subtract(offset);
        if (!utc.isBefore(from.toUtc()) && utc.isBefore(to.toUtc())) {
          return utc;
        }
      }
      localDay = localDay.add(const Duration(days: 1));
    }
    return null;
  }

  int? _knownJikanEpisode(Map<String, dynamic> item, AnimeSummary anime) {
    final mappedEpisode = anime.nextAiringEpisode;
    if (mappedEpisode != null && mappedEpisode > 0) return mappedEpisode;
    // A single-episode title has an unambiguous episode number. For series,
    // deriving an episode from weeks since the start date fails across delays,
    // double broadcasts, recaps, and hiatuses, so omit it rather than claim a
    // guessed episode is authoritative.
    final total = _integer(item['episodes']);
    return total == 1 ? 1 : null;
  }

  bool _isJikanAdult(Map<String, dynamic> item) {
    final rating = _normalizeCatalogName(item['rating']?.toString() ?? '');
    if (rating.startsWith('rx ') ||
        rating == 'rx' ||
        rating.contains('hentai') ||
        rating.contains('explicit sex')) {
      return true;
    }
    const blocked = {'hentai', 'erotica', 'explicit sex'};
    for (final key in ['genres', 'themes', 'demographics']) {
      for (final value in _jikanResources(item[key])) {
        final name = _normalizeCatalogName(value['name']?.toString() ?? '');
        if (blocked.contains(name)) return true;
      }
    }
    return false;
  }

  int? _integer(dynamic value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');

  String _normalizeCatalogName(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  String? _jikanType(String? format) => switch (format) {
    'TV' || 'TV_SHORT' => 'tv',
    'MOVIE' => 'movie',
    'SPECIAL' => 'special',
    'OVA' => 'ova',
    'ONA' => 'ona',
    'MUSIC' => 'music',
    _ => null,
  };

  String? _jikanStatusFilter(String? status) => switch (status) {
    'RELEASING' => 'airing',
    'FINISHED' || 'CANCELLED' => 'complete',
    'NOT_YET_RELEASED' || 'HIATUS' => 'upcoming',
    _ => null,
  };

  (DateTime, DateTime)? _jikanDateRange(String? season, int? year) {
    if (year == null) return null;
    return switch (season) {
      'WINTER' => (DateTime.utc(year), DateTime.utc(year, 3, 31)),
      'SPRING' => (DateTime.utc(year, 4), DateTime.utc(year, 6, 30)),
      'SUMMER' => (DateTime.utc(year, 7), DateTime.utc(year, 9, 30)),
      'FALL' => (DateTime.utc(year, 10), DateTime.utc(year, 12, 31)),
      _ => (DateTime.utc(year), DateTime.utc(year, 12, 31)),
    };
  }

  (String, String) _jikanSort(String sort) => switch (sort) {
    'SCORE_DESC' => ('score', 'desc'),
    'START_DATE_DESC' => ('start_date', 'desc'),
    'TITLE_ENGLISH' => ('title', 'asc'),
    'FAVOURITES_DESC' => ('favorites', 'desc'),
    // Jikan popularity is a rank where 1 is the most popular title.
    _ => ('popularity', 'asc'),
  };

  List<AnimeSummary> _filterDiscoverFallback(
    List<AnimeSummary> values,
    CatalogFilters filters,
  ) {
    final genre = filters.genre?.trim().toLowerCase();
    final tag = filters.tag?.trim().toLowerCase();
    return values
        .where((anime) {
          if (!filters.includeAdult && anime.isAdult) return false;
          if (genre != null &&
              genre.isNotEmpty &&
              !anime.genres.any((item) => item.toLowerCase() == genre)) {
            return false;
          }
          if (tag != null &&
              tag.isNotEmpty &&
              !anime.genres.any((item) => item.toLowerCase() == tag)) {
            return false;
          }
          if (filters.format != null && anime.format != filters.format) {
            return false;
          }
          if (filters.status != null && anime.status != filters.status) {
            return false;
          }
          if (filters.season != null && anime.season != filters.season) {
            return false;
          }
          if (filters.year != null && anime.seasonYear != filters.year) {
            return false;
          }
          if (filters.minimumScore case final minimum?) {
            if (anime.score == null || anime.score! * 10 < minimum) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }

  String? _jikanFormat(String? value) => switch (value?.toLowerCase()) {
    'tv' => 'TV',
    'movie' => 'MOVIE',
    'special' || 'tv special' => 'SPECIAL',
    'ova' => 'OVA',
    'ona' => 'ONA',
    'music' => 'MUSIC',
    _ => null,
  };

  String? _jikanStatus(String? value) {
    final normalized = value?.toLowerCase() ?? '';
    if (normalized.contains('currently airing')) return 'RELEASING';
    if (normalized.contains('finished airing')) return 'FINISHED';
    if (normalized.contains('not yet aired')) return 'NOT_YET_RELEASED';
    return null;
  }

  int? _jikanDurationMinutes(String? value) {
    final match = RegExp(
      r'(\d+)\s*min',
      caseSensitive: false,
    ).firstMatch(value ?? '');
    return int.tryParse(match?.group(1) ?? '');
  }

  String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  int? _jikanWeekday(String? value) =>
      switch (value?.toLowerCase().replaceAll('s', '')) {
        'monday' => DateTime.monday,
        'tuesday' => DateTime.tuesday,
        'wednesday' => DateTime.wednesday,
        'thursday' => DateTime.thursday,
        'friday' => DateTime.friday,
        'saturday' => DateTime.saturday,
        'sunday' => DateTime.sunday,
        _ => null,
      };

  Duration _jikanTimezoneOffset(String? value) {
    final normalized = value?.trim().toLowerCase() ?? '';
    if (normalized == 'utc' || normalized == 'etc/utc') return Duration.zero;
    if (normalized == 'asia/tokyo' || normalized == 'jst') {
      return const Duration(hours: 9);
    }
    final match = RegExp(
      r'(?:gmt|utc)([+-])(\d{1,2})(?::?(\d{2}))?',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (match != null) {
      final sign = match.group(1) == '-' ? -1 : 1;
      final hours = int.tryParse(match.group(2) ?? '') ?? 0;
      final minutes = int.tryParse(match.group(3) ?? '') ?? 0;
      return Duration(minutes: sign * (hours * 60 + minutes));
    }
    // Jikan schedules are Japanese broadcast schedules; use JST when an old
    // response omits the otherwise standard `Asia/Tokyo` timezone field.
    return const Duration(hours: 9);
  }

  Future<List<AnimeSummary>> franchise(int mediaId) async {
    final order = await franchiseWatchOrder(mediaId);
    return List.unmodifiable(order.map((entry) => entry.anime));
  }

  Future<List<FranchiseWatchOrderEntry>> franchiseWatchOrder(
    int mediaId,
  ) async {
    final root = await details(mediaId);
    final expanded = <int, AnimeSummary>{root.id: root};
    final pending = <int>{};

    void queueContinuations(AnimeSummary anime) {
      for (final relation in anime.relatedAnime) {
        final type = relation.relationType.trim().toUpperCase().replaceAll(
          '_',
          ' ',
        );
        if (const {'SEQUEL', 'PREQUEL', 'PARENT'}.contains(type) &&
            !expanded.containsKey(relation.anime.id)) {
          pending.add(relation.anime.id);
        }
      }
    }

    queueContinuations(root);
    // Follow the primary continuation graph far enough to cover long-running
    // franchises while keeping one Related Series visit bounded and fast.
    const maximumDetailedTitles = 24;
    while (pending.isNotEmpty && expanded.length < maximumDetailedTitles) {
      final remainingCapacity = maximumDetailedTitles - expanded.length;
      final batchIds = pending.take(remainingCapacity.clamp(1, 8)).toList();
      pending.removeAll(batchIds);
      final batch = await Future.wait(batchIds.map(details));
      for (final anime in batch) {
        expanded[anime.id] = anime;
      }
      // A reciprocal edge can point at another title from the same batch.
      // Mark the whole batch complete before queuing its next continuation so
      // that title is not fetched a second time on the following pass.
      pending.removeAll(expanded.keys);
      for (final anime in batch) {
        queueContinuations(anime);
      }
      pending.removeAll(expanded.keys);
    }

    return buildRecommendedFranchiseWatchOrder(
      rootId: root.id,
      anime: expanded.values,
    );
  }

  Future<List<AnimeSummary>> _mediaPage(
    String query,
    Map<String, dynamic> variables, {
    bool useStaleOnError = true,
  }) async {
    final data = await _graphQl(
      query,
      variables,
      useStaleOnError: useStaleOnError,
      hasBackup: true,
    );
    final pageData = data['Page'] as Map<String, dynamic>?;
    final media = pageData?['media'] as List<dynamic>? ?? const [];
    final results = media
        .whereType<Map<String, dynamic>>()
        .map(_mapAnime)
        .toList(growable: false);
    _rememberCatalogIdentities(results);
    return results;
  }

  Future<Map<String, dynamic>> _graphQl(
    String query,
    Map<String, dynamic> variables, {
    bool useStaleOnError = true,
    bool hasBackup = false,
  }) async {
    final cacheKey =
        'anilist:${jsonEncode({'query': query, 'variables': variables})}';
    try {
      final cached = await TetoTvDatabase.instance.cachedJson(
        cacheKey,
        maxStaleAge: catalogRefreshInterval,
      );
      if (cached != null &&
          catalogResponseCacheAge(cached, _now()) > Duration.zero) {
        return cached;
      }
    } catch (_) {
      // Unit tests and unsupported platforms may not provide sqflite.
    }
    Map<String, dynamic> body;
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '',
        data: {'query': query, 'variables': variables},
        options: Options(
          extra: {
            serviceRequestOperationKey: variables.containsKey('id')
                ? 'catalog_lookup'
                : variables.containsKey('search')
                ? 'catalog_search'
                : 'catalog_list',
          },
        ),
      );
      body = response.data ?? const {};
    } on DioException catch (error, stackTrace) {
      final failure = _aniListFailureFromDio(error);
      final deferred = isAniListCatalogTransportFailure(error);
      await _recordAniListRequestFailure(failure, reportIncident: !deferred);
      if (useStaleOnError && failure.retryable) {
        final stale = await _staleGraphQlData(cacheKey, 'saved-network');
        if (stale != null) return stale;
      }
      // Calls with a backup report only at _recordCatalogAvailabilityFailure.
      if (deferred && !hasBackup) {
        publishDiagnosticIncident(
          DiagnosticIncident(
            component: 'service-request',
            severity: 'warning',
            message: 'AniList request failed (${error.type.name})',
          ),
        );
      }
      Error.throwWithStackTrace(failure, stackTrace);
    }
    if (body['errors'] case final List<dynamic> errors when errors.isNotEmpty) {
      final failure = _aniListFailureFromGraphQl(errors);
      await _recordAniListRequestFailure(failure);
      if (useStaleOnError && failure.retryable) {
        final stale = await _staleGraphQlData(cacheKey, 'saved-graphql');
        if (stale != null) return stale;
      }
      throw failure;
    }
    final data = body['data'] as Map<String, dynamic>? ?? const {};
    try {
      await TetoTvDatabase.instance.cacheJson(
        cacheKey,
        data,
        maxAge: catalogResponseCacheAge(data, _now()),
      );
    } catch (_) {
      // Catalog caching is a best-effort performance optimization.
    }
    return data;
  }

  AniListCatalogException _aniListFailureFromDio(DioException error) {
    final status = error.response?.statusCode;
    final responseMessage = _graphQlErrorMessage(error.response?.data);
    final message = responseMessage ?? _safeAniListFailureMessage(status);
    final retryableTransport = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError => true,
      _ => false,
    };
    final retryableMessage =
        responseMessage != null && _isRetryableAniListMessage(responseMessage);
    final clientFailure =
        status != null &&
        status >= 400 &&
        status <= 499 &&
        !_isRetryableStatus(status);
    return AniListCatalogException(
      message,
      httpStatus: status,
      // This client makes public catalog requests, never authenticated tracker
      // writes. A bare HTTP denial is an operational availability failure;
      // structured GraphQL/query errors must still remain reportable.
      publicAccessDenied:
          (status == 401 || status == 403) &&
          _graphQlErrorMessage(error.response?.data) == null,
      retryable:
          retryableMessage ||
          _isRetryableStatus(status) ||
          (retryableTransport && !clientFailure),
    );
  }

  AniListCatalogException _aniListFailureFromGraphQl(List<dynamic> errors) {
    final first = errors.first;
    final error = first is Map ? first : const <String, dynamic>{};
    final message = error['message']?.toString().trim();
    final status = _integer(error['status']);
    final safeMessage = message == null || message.isEmpty
        ? 'AniList request failed.'
        : message;
    final retryableMessage = _isRetryableAniListMessage(safeMessage);
    final clientFailure =
        status != null &&
        status >= 400 &&
        status <= 499 &&
        !_isRetryableStatus(status);
    return AniListCatalogException(
      safeMessage,
      httpStatus: status,
      retryable:
          retryableMessage || (_isRetryableStatus(status) && !clientFailure),
    );
  }

  bool _isRetryableStatus(int? status) =>
      status == 408 ||
      status == 425 ||
      status == 429 ||
      (status != null && status >= 500 && status <= 599);

  bool _isRetryableAniListMessage(String message) {
    final normalized = message.toLowerCase();
    return normalized.contains('temporarily disabled') ||
        normalized.contains('temporarily unavailable') ||
        normalized.contains('service unavailable') ||
        normalized.contains('internal server error') ||
        normalized.contains('rate limit') ||
        normalized.contains('timed out') ||
        normalized.contains('timeout');
  }

  String _safeAniListFailureMessage(int? status) => switch (status) {
    401 || 403 => 'AniList rejected this request.',
    404 => 'Anime not found.',
    400 || 422 => 'AniList could not process this request.',
    _ => 'AniList is temporarily unavailable.',
  };

  Future<Map<String, dynamic>?> _staleGraphQlData(
    String cacheKey,
    String mode,
  ) async {
    try {
      final stale = await TetoTvDatabase.instance.cachedJson(
        cacheKey,
        allowExpired: true,
        maxStaleAge: _fallbackMaxStaleAge,
      );
      if (stale == null) return null;
      await _recordCatalogFallback(mode);
      return stale;
    } catch (_) {
      // Preserve the original AniList failure when local cache access fails.
      return null;
    }
  }

  Future<void> _recordCatalogFallback(
    String mode, {
    CatalogMetadataSource? source,
  }) async {
    // Never store the GraphQL query, variables, search term, media ID, URL,
    // response payload or account state. A fixed mode is enough to prove that
    // read-only fallback resilience was used in a shared diagnostic report.
    try {
      await TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'catalog-fallback',
        message: 'Read-only catalog fallback used',
        details: {
          'mode': mode,
          'service': (source ?? _fallbackSourceForMode(mode)).name,
        },
      );
    } catch (_) {
      // A diagnostic write can never invalidate a successful catalog fallback.
    }
  }

  Future<void> _recordCatalogAvailabilityFailure({
    required String surface,
    required CatalogMetadataSource backup,
    CatalogMetadataSource? secondBackup,
    Map<String, String> outcomes = const {},
  }) async {
    // Keep the outage visible in an exported diagnostic report without
    // retaining the provider exception, request URL, query, media ID, account
    // state, or response payload that caused it.
    final message = secondBackup == null
        ? 'Primary catalog and read-only backup unavailable'
        : 'Primary catalog and both read-only backups unavailable';
    final details = {
      'surface': surface,
      'primary': CatalogMetadataSource.aniList.name,
      'backup': backup.name,
      if (secondBackup != null) 'second_backup': secondBackup.name,
      ...outcomes,
      'retryable': true,
    };
    publishDiagnosticIncident(
      DiagnosticIncident(
        component: 'catalog-availability',
        severity: 'warning',
        message: message,
        context: details,
      ),
    );
    try {
      await TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'catalog-availability',
        severity: 'warning',
        message: message,
        details: details,
        reportIncident: false,
      );
    } catch (_) {
      // Diagnostics must never replace the safe user-facing outage error.
    }
  }

  Future<void> _recordAniListRequestFailure(
    AniListCatalogException failure, {
    bool reportIncident = true,
  }) async {
    try {
      await TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'catalog-availability',
        severity: 'warning',
        message: 'Public catalog request failed',
        reportIncident: reportIncident,
        details: {
          'service': 'aniList',
          'outcome': _safeCatalogFailureKind(failure),
          if (failure.httpStatus != null) 'http_status': failure.httpStatus,
          'retryable': failure.retryable,
        },
      );
    } catch (_) {
      // Optional diagnostics must not replace the original catalog failure.
    }
  }

  bool _isExpectedBackupTransportFailure(DioException error) =>
      switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionError ||
        DioExceptionType.cancel => true,
        DioExceptionType.badResponse =>
          const {401, 403, 404}.contains(error.response?.statusCode) ||
              _isRetryableStatus(error.response?.statusCode),
        _ => false,
      };

  bool _isExpectedBackupFailure(Object error) =>
      (error is RecoverableCatalogFailure && error.isExpectedServiceFailure) ||
      (error is DioException && _isExpectedBackupTransportFailure(error));

  Future<List<AnimeSummary>> _collectionUnavailable(
    String operation,
    Object error,
  ) async {
    await _recordCatalogAvailabilityFailure(
      surface: operation,
      backup: CatalogMetadataSource.jikan,
      secondBackup: CatalogMetadataSource.kitsu,
      outcomes: {'backup_outcome': _safeCatalogFailureKind(error)},
    );
    throw CatalogCollectionUnavailableException(
      CatalogCollectionSurface.values.byName(operation),
    );
  }

  String _safeCatalogFailureKind(Object error) {
    if (error is DioException) {
      return switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => 'timeout',
        DioExceptionType.connectionError => 'connection',
        DioExceptionType.cancel => 'cancelled',
        DioExceptionType.badResponse when error.response?.statusCode == 429 =>
          'rate_limited',
        DioExceptionType.badResponse
            when (error.response?.statusCode ?? 0) >= 500 =>
          'service_unavailable',
        DioExceptionType.badResponse => 'http_error',
        _ => 'unavailable',
      };
    }
    if (error is AniListCatalogException) {
      final message = error.message.toLowerCase();
      if (message.contains('rate limit') || message.contains('rate-limit')) {
        return 'rate_limited';
      }
      if (message.contains('timeout') || message.contains('timed out')) {
        return 'timeout';
      }
      return error.retryable ? 'service_unavailable' : 'request_rejected';
    }
    // A backup may be unreachable or unable to identity-map this title. Do not
    // infer a network cause from its free-form message or retain that message.
    return 'unavailable';
  }

  CatalogMetadataSource _fallbackSourceForMode(String mode) {
    if (mode.startsWith('kitsu-')) return CatalogMetadataSource.kitsu;
    if (mode.startsWith('jikan-')) return CatalogMetadataSource.jikan;
    return CatalogMetadataSource.aniList;
  }

  AnimeSummary _mapAnime(Map<String, dynamic> item) {
    final title = item['title'] as Map<String, dynamic>?;
    final cover = item['coverImage'] as Map<String, dynamic>?;
    final score = item['averageScore'] as num?;
    final airing = item['nextAiringEpisode'] as Map<String, dynamic>?;
    final trailer = item['trailer'] as Map<String, dynamic>?;
    final titleEnglish = title?['english'] as String?;
    final titleRomaji = title?['romaji'] as String?;
    final titleNative = title?['native'] as String?;
    final userPreferred = title?['userPreferred'] as String?;
    final studios = _mapStudios(item['studios']);
    final staff = _mapStaff(item['staff']);
    final characters = _mapCharacters(item['characters']);
    for (final studio in studios) {
      _knownStudioNames[studio.id] = studio.name;
    }
    for (final person in staff) {
      _knownStaffNames[person.id] = person.name;
    }
    for (final character in characters) {
      final voice = character.voiceActor;
      if (voice != null) _knownStaffNames[voice.id] = voice.name;
    }
    return AnimeSummary(
      id: item['id'] as int,
      idMal: item['idMal'] as int?,
      title: _firstTitle([
        titleEnglish,
        titleRomaji,
        titleNative,
        userPreferred,
      ]),
      titleEnglish: titleEnglish,
      titleRomaji: titleRomaji,
      titleNative: titleNative,
      description: _plainText(item['description'] as String? ?? ''),
      episodes: item['episodes'] as int?,
      score: score == null ? null : score.toDouble() / 10,
      coverImageUrl: cover?['extraLarge'] as String?,
      bannerImageUrl: item['bannerImage'] as String?,
      trailer: AnimeTrailer.tryCreate(
        provider: trailer?['site'],
        videoId: trailer?['id'],
        thumbnailUrl: trailer?['thumbnail'],
      ),
      genres: (item['genres'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      synonyms: (item['synonyms'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      format: item['format'] as String?,
      status: item['status'] as String?,
      season: item['season'] as String?,
      seasonYear: item['seasonYear'] as int?,
      startDate: _mapAniListDate(item['startDate']),
      durationMinutes: item['duration'] as int?,
      nextAiringEpisode: airing?['episode'] as int?,
      nextAiringAt: _unixSeconds(airing?['airingAt']),
      isAdult: item['isAdult'] == true,
      relatedAnime: _mapRelations(item['relations']),
      studios: studios,
      staff: staff,
      characters: characters,
      hasJapaneseVoiceCast: _hasJapaneseVoiceCast(item['originalVoiceCast']),
      countryOfOrigin: item['countryOfOrigin'] as String?,
    );
  }

  bool _hasJapaneseVoiceCast(dynamic data) {
    if (data is! Map || data['edges'] is! List) return false;
    return (data['edges'] as List).whereType<Map>().any((edge) {
      final cast = edge['voiceActors'];
      return cast is List &&
          cast.whereType<Map>().any((actor) {
            final id = actor['id'];
            return id is int && id > 0;
          });
    });
  }

  List<AnimeStudio> _mapStudios(dynamic data) {
    if (data is! Map<String, dynamic>) return const [];
    return (data['nodes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) =>
              AnimeStudio(id: item['id'] as int, name: item['name'] as String),
        )
        .toList(growable: false);
  }

  DateTime? _mapAniListDate(dynamic value) {
    if (value is! Map) return null;
    final year = _integer(value['year']);
    final month = _integer(value['month']);
    final day = _integer(value['day']);
    if (year == null ||
        year < 1 ||
        month == null ||
        month < 1 ||
        month > 12 ||
        day == null ||
        day < 1 ||
        day > 31) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    return parsed.year == year && parsed.month == month && parsed.day == day
        ? parsed
        : null;
  }

  DateTime? _unixSeconds(dynamic value) {
    final seconds = _integer(value);
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      seconds * Duration.millisecondsPerSecond,
      isUtc: true,
    );
  }

  AnimePerson _mapPerson(Map<String, dynamic> item) {
    final name = item['name'] as Map<String, dynamic>?;
    final image = item['image'] as Map<String, dynamic>?;
    return AnimePerson(
      id: item['id'] as int,
      name: name?['full'] as String? ?? 'Unknown',
      imageUrl: image?['large'] as String?,
    );
  }

  List<AnimePerson> _mapStaff(dynamic data) {
    if (data is! Map<String, dynamic>) return const [];
    return (data['nodes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_mapPerson)
        .toList(growable: false);
  }

  List<AnimeCharacter> _mapCharacters(dynamic data) {
    if (data is! Map<String, dynamic>) return const [];
    return (data['edges'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((edge) {
          final node = edge['node'] as Map<String, dynamic>;
          final name = node['name'] as Map<String, dynamic>?;
          final image = node['image'] as Map<String, dynamic>?;
          final voices = (edge['voiceActors'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>();
          return AnimeCharacter(
            id: node['id'] as int,
            name: name?['full'] as String? ?? 'Unknown',
            imageUrl: image?['large'] as String?,
            role: edge['role'] as String?,
            voiceActor: voices.isEmpty ? null : _mapPerson(voices.first),
          );
        })
        .toList(growable: false);
  }

  List<RelatedAnime> _mapRelations(dynamic data) {
    if (data is! Map<String, dynamic>) return const [];
    final edges = data['edges'];
    if (edges is! List) return const [];
    final related = edges
        .whereType<Map<String, dynamic>>()
        .map((edge) {
          final node = edge['node'];
          if (node is! Map<String, dynamic> || node['type'] != 'ANIME') {
            return null;
          }
          return RelatedAnime(
            anime: _mapAnime(node),
            relationType:
                edge['relationType']?.toString().replaceAll('_', ' ') ??
                'RELATED',
          );
        })
        .whereType<RelatedAnime>()
        .toList();
    related.sort((a, b) {
      final relation = _relationPriority(
        a.relationType,
      ).compareTo(_relationPriority(b.relationType));
      if (relation != 0) return relation;
      final year = (a.anime.seasonYear ?? 9999).compareTo(
        b.anime.seasonYear ?? 9999,
      );
      if (year != 0) return year;
      return a.anime.title.toLowerCase().compareTo(b.anime.title.toLowerCase());
    });
    return List.unmodifiable(related);
  }

  int _relationPriority(String relationType) => switch (relationType) {
    'SEQUEL' => 0,
    'PREQUEL' => 1,
    'PARENT' => 2,
    'SIDE STORY' => 3,
    'SPIN OFF' => 4,
    'SOURCE' || 'ADAPTATION' => 5,
    'ALTERNATIVE' => 6,
    'SUMMARY' => 7,
    'CHARACTER' => 8,
    _ => 9,
  };

  String _firstTitle(List<String?> values) {
    for (final value in values) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return 'Untitled';
  }

  String? _graphQlErrorMessage(dynamic body) {
    if (body is! Map) return null;
    final errors = body['errors'];
    if (errors is! List || errors.isEmpty) return null;
    final first = errors.first;
    if (first is! Map) return null;
    final message = first['message']?.toString().trim();
    return message == null || message.isEmpty ? null : message;
  }

  String _plainText(String value) {
    return value
        .replaceAll(RegExp('<br\\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp('<[^>]+>'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .trim();
  }
}

bool _isRetryableAniListFailure(Object error) =>
    error is AniListCatalogException && error.retryable;

bool _isIllegalDiscoverCombination(Object error) {
  final message = switch (error) {
    AniListCatalogException(:final message) => message.toLowerCase(),
    StateError(:final message) => message.toString().toLowerCase(),
    _ => '',
  };
  return message.contains('illegal operation') &&
      message.contains('value combination');
}

List<AnimeSummary> _sortDiscoverResults(
  List<AnimeSummary> values,
  String sort,
) {
  final results = List<AnimeSummary>.of(values);
  int compareNullableNum(num? left, num? right, {required bool descending}) {
    if (left == null && right == null) return 0;
    if (left == null) return 1;
    if (right == null) return -1;
    return descending ? right.compareTo(left) : left.compareTo(right);
  }

  switch (sort) {
    case 'SCORE_DESC':
      results.sort(
        (a, b) => compareNullableNum(a.score, b.score, descending: true),
      );
      break;
    case 'START_DATE_DESC':
      results.sort(
        (a, b) =>
            compareNullableNum(a.seasonYear, b.seasonYear, descending: true),
      );
      break;
    case 'TITLE_ENGLISH':
      results.sort(
        (a, b) => (a.titleEnglish ?? a.title).toLowerCase().compareTo(
          (b.titleEnglish ?? b.title).toLowerCase(),
        ),
      );
      break;
    default:
      // Popularity, trending, and favourites do not exist on AnimeSummary.
      // Preserve AniList's fallback order for those choices.
      break;
  }
  return results;
}
