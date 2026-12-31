import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/data/public_https_dio.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:anime_tv/features/streaming/domain/episode_identity_guard.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_language.dart';
import 'package:dio/dio.dart';

/// Reads any Stremio-compatible stream add-on that returns torrent info hashes.
///
/// No manifest is bundled or discovered automatically. The user must enter a
/// trusted HTTPS manifest URL explicitly. Debrid credentials are never sent to
/// the add-on; only the selected magnet is passed to the chosen debrid service.
class StremioTorrentReleaseSource implements ReleaseSource {
  StremioTorrentReleaseSource({
    required String manifestUrl,
    Dio? addonDio,
    Dio? kitsuDio,
    Dio? cinemetaDio,
    Future<void> Function(Uri uri)? targetValidator,
    CancelToken? cancelToken,
    bool strictIdentity = false,
  }) : _manifestUri = _validateManifestUrl(manifestUrl),
       // Keep transport-only options private without changing named callers.
       // ignore: prefer_initializing_formals
       _cancelToken = cancelToken,
       // ignore: prefer_initializing_formals
       _strictIdentity = strictIdentity,
       _targetValidator = targetValidator ?? validatePublicNetworkTarget,
       _addonDio =
           addonDio ??
           createPinnedPublicHttpsDio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 30),
               followRedirects: false,
               headers: const {
                 'Accept': 'application/json',
                 'User-Agent':
                     'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36',
               },
             ),
           ),
       _kitsuDio =
           kitsuDio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://kitsu.io/api/edge',
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 20),
               headers: const {
                 'Accept': 'application/vnd.api+json',
                 'User-Agent':
                     'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36',
               },
             ),
           ),
       _cinemetaDio =
           cinemetaDio ??
           createPinnedPublicHttpsDio(
             BaseOptions(
               baseUrl: 'https://v3-cinemeta.strem.io',
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 20),
               followRedirects: false,
               headers: const {
                 'Accept': 'application/json',
                 'User-Agent':
                     'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36',
               },
             ),
           );

  final Uri _manifestUri;
  final Dio _addonDio;
  final Dio _kitsuDio;
  final Dio _cinemetaDio;
  final CancelToken? _cancelToken;
  final bool _strictIdentity;
  final Future<void> Function(Uri uri) _targetValidator;
  final Map<int, String> _kitsuIds = {};
  final Map<(int, int, int?, String?), String> _imdbVideoIds = {};
  Future<_StremioStreamCapability>? _streamCapability;
  static const _maximumStreamResponseBytes = 2 * 1024 * 1024;

  @override
  String get id => 'stremio:${_manifestUri.host}${_manifestUri.path}';

  void close() {
    _addonDio.close(force: true);
    _kitsuDio.close(force: true);
    _cinemetaDio.close(force: true);
  }

  @override
  Future<List<ReleaseCandidate>> search(EpisodeReference episode) =>
      searchStreams(
        episode,
        // A route returning only explicit mismatches is not a successful
        // search; let the next supported identifier route try the episode.
        decode: (body, _, _) => parseStreams(body, sourceId: id)
            .where(
              (release) => !assessReleaseCandidateEpisodeIdentity(
                episode,
                release,
              ).isMismatch,
            )
            .toList(growable: false),
      );

  /// Shares bounded transport and identity mapping with HTTP add-ons without
  /// changing or routing their streams through the torrent/debrid model.
  Future<List<T>> searchStreams<T>(
    EpisodeReference episode, {
    required List<T> Function(
      Map<String, dynamic> body,
      String type,
      String videoId,
    )
    decode,
  }) async {
    final capability = await (_streamCapability ??= _loadStreamCapability());
    final movie = _strictIdentity && episode.format == 'MOVIE';
    Object? identifierError;
    var completedRequest = false;
    int? lastHttpStatus;
    Object? lastRequestError;

    final supportsKitsu =
        capability.mightAccept('anime', 'kitsu:') ||
        (!movie && capability.mightAccept('series', 'kitsu:'));
    final supportsImdb = capability.mightAccept(
      movie ? 'movie' : 'series',
      'tt',
    );
    // A valid stream add-on can legitimately support a different content type.
    // That is a no-match for this item, not evidence of a broken manifest.
    if (!capability.hasCompatibleRoute) {
      throw const StremioResponseException(StremioRequestStage.manifest);
    }
    if (!supportsKitsu && !supportsImdb) return const [];
    // Keep the normal Kitsu-first route lazy, but use a known IMDb crosswalk
    // before asking Kitsu to identify an unknown title.
    final preferImdb =
        catalogEpisodeSeriesId(episode, 'imdb') != null &&
        catalogEpisodeSeriesId(episode, 'kitsu') == null;
    Future<List<({String type, String videoId})>> kitsuRequests() async {
      final kitsuId = await _resolveKitsuId(episode);
      final videoId = 'kitsu:$kitsuId:${episode.episode}';
      return [
        if (capability.accepts('anime', videoId))
          (type: 'anime', videoId: videoId),
        if (!movie && capability.accepts('series', videoId))
          (type: 'series', videoId: videoId),
      ];
    }

    Future<List<({String type, String videoId})>> imdbRequests() async => [
      (
        type: movie ? 'movie' : 'series',
        videoId: movie
            ? await _resolveImdbMovieId(episode)
            : await _resolveImdbVideoId(episode),
      ),
    ];
    for (final requests in [
      if (supportsImdb && preferImdb) imdbRequests,
      if (supportsKitsu) kitsuRequests,
      if (supportsImdb && !preferImdb) imdbRequests,
    ]) {
      try {
        final routes = (await requests())
            .where((route) => capability.accepts(route.type, route.videoId))
            .toList(growable: false);
        if (routes.isEmpty) {
          // Explicit ID prefixes can exclude this title even though another
          // title in the same namespace is supported. Do not send that ID.
          completedRequest = true;
          continue;
        }
        final outcome = await _searchRoutes<T>(routes, decode);
        if (outcome.releases.isNotEmpty) return outcome.releases;
        completedRequest |= outcome.completedRequest;
        lastHttpStatus = outcome.lastHttpStatus ?? lastHttpStatus;
        lastRequestError = outcome.lastRequestError ?? lastRequestError;
      } catch (error) {
        identifierError ??= error;
      }
    }

    if (completedRequest) return const [];
    if (lastHttpStatus != null) {
      throw StremioAddonHttpException(lastHttpStatus);
    }
    if (lastRequestError != null) throw lastRequestError;
    if (identifierError != null) throw identifierError;
    throw const FormatException(
      'This Stremio add-on does not advertise a compatible anime stream ID.',
    );
  }

  Future<_StremioRouteOutcome<T>> _searchRoutes<T>(
    List<({String type, String videoId})> requests,
    List<T> Function(Map<String, dynamic>, String, String) decode,
  ) async {
    int? lastHttpStatus;
    Object? lastRequestError;
    var completedRequest = false;
    for (final request in requests) {
      final streamUri = _manifestUri
          .resolve(
            'stream/${request.type}/${Uri.encodeComponent(request.videoId)}.json',
          )
          .replace(
            query: _strictIdentity && _manifestUri.hasQuery
                ? _manifestUri.query
                : null,
          );
      try {
        final body = await _getAddonJson(streamUri, responseKind: 'stream');
        final releases = decode(body, request.type, request.videoId);
        completedRequest = true;
        if (releases.isNotEmpty) {
          return _StremioRouteOutcome<T>(
            releases: releases,
            completedRequest: true,
          );
        }
      } on StremioAddonHttpException catch (error) {
        lastHttpStatus = error.statusCode;
      } catch (error) {
        lastRequestError = error;
      }
    }
    return _StremioRouteOutcome<T>(
      completedRequest: completedRequest,
      lastHttpStatus: lastHttpStatus,
      lastRequestError: lastRequestError,
    );
  }

  Future<String> _resolveImdbVideoId(EpisodeReference episode) async {
    if (_strictIdentity &&
        RegExp(
          r'\b(?:part|cour)\s*\d+\b',
          caseSensitive: false,
        ).hasMatch([episode.title, ...episode.alternativeTitles].join(' '))) {
      throw StateError('This split season needs an exact episode mapping.');
    }
    final season = catalogSeasonNumber(episode);
    final knownImdbId = catalogEpisodeSeriesId(episode, 'imdb');
    final key = (episode.anilistMediaId, episode.episode, season, knownImdbId);
    final cached = _imdbVideoIds[key];
    if (cached != null) return cached;
    final imdbId = knownImdbId ?? await _findImdbSeriesId(episode);
    final metaBody = await _getCinemetaJson(
      '/meta/series/${Uri.encodeComponent(imdbId)}.json',
    );
    final meta = metaBody['meta'];
    final videos = meta is Map<String, dynamic> ? meta['videos'] : null;
    if (videos is! List<dynamic>) {
      throw StateError('IMDb metadata did not include episode information.');
    }
    final matching = videos
        .whereType<Map<String, dynamic>>()
        .where((video) {
          final number = _intValue(video['episode']);
          final videoSeason = _intValue(video['season']);
          if (number != episode.episode ||
              videoSeason == null ||
              (season == null ? videoSeason <= 0 : videoSeason != season)) {
            return false;
          }
          // Both parts of the returned record must agree. Do not construct a
          // new ID from contradictory metadata or cache a guessed season.
          return video['id'] == '$imdbId:$videoSeason:$number';
        })
        .where(
          (video) =>
              !_strictIdentity ||
              (knownImdbId != null && season != null) ||
              episode.year == null ||
              _episodeYearDistance(video, episode.year) == 0,
        )
        .toList(growable: false);
    if (matching.isEmpty) {
      throw StateError(
        'IMDb metadata did not include this season and episode.',
      );
    }
    matching.sort(
      (left, right) => _episodeYearDistance(
        left,
        episode.year,
      ).compareTo(_episodeYearDistance(right, episode.year)),
    );
    final bestDistance = _episodeYearDistance(matching.first, episode.year);
    final bestIds = matching
        .where(
          (video) => _episodeYearDistance(video, episode.year) == bestDistance,
        )
        .map((video) => video['id'] as String)
        .toSet();
    if (bestIds.length != 1) {
      throw StateError('Could not verify this season and episode.');
    }
    if (_imdbVideoIds.length >= 128) {
      _imdbVideoIds.remove(_imdbVideoIds.keys.first);
    }
    return _imdbVideoIds[key] = bestIds.single;
  }

  Future<String> _findImdbSeriesId(EpisodeReference episode) async {
    final queries = <String>[
      episode.title,
      ...episode.alternativeTitles,
    ].where((value) => value.trim().isNotEmpty).take(3);
    final targets = queries.map(_normalizeTitle).toSet();
    final bestIds = <String>{};
    var bestScore = -1;
    for (final query in queries) {
      final body = await _getCinemetaJson(
        '/catalog/series/top/search=${Uri.encodeComponent(query)}.json',
      );
      final metas = body['metas'];
      if (metas is! List<dynamic>) continue;
      for (final value in metas) {
        if (value is! Map<String, dynamic>) continue;
        final id = normalizedEpisodeSeriesId('imdb', value['id']);
        if (id == null) continue;
        final title = _normalizeTitle(value['name']?.toString() ?? '');
        var score = targets.contains(title) ? 1000 : 0;
        if (score == 0 &&
            targets.any(
              (target) => title.contains(target) || target.contains(title),
            )) {
          score = 700;
        }
        if (episode.year != null &&
            _releaseYears(value['releaseInfo']).contains(episode.year)) {
          score += 100;
        }
        if (score > bestScore) {
          bestIds.clear();
          bestScore = score;
        }
        if (score == bestScore) bestIds.add(id);
      }
      if (bestScore >= 1100) break;
    }
    if (bestIds.length != 1 || bestScore < (_strictIdentity ? 1000 : 700)) {
      throw StateError('Could not match this title to an IMDb series ID.');
    }

    return bestIds.single;
  }

  Future<String> _resolveImdbMovieId(EpisodeReference episode) async {
    final known = catalogEpisodeSeriesId(episode, 'imdb');
    if (known != null) return known;
    final targets = [
      episode.title,
      ...episode.alternativeTitles,
    ].where((title) => title.trim().isNotEmpty).take(3).toList();
    final names = targets.map(_normalizeTitle).toSet();
    final matches = <String>{};
    for (final title in targets) {
      final body = await _getCinemetaJson(
        '/catalog/movie/top/search=${Uri.encodeComponent(title)}.json',
      );
      for (final item in body['metas'] as List? ?? const []) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        if (RegExp(r'^tt\d+$').hasMatch(id) &&
            names.contains(_normalizeTitle('${item['name']}')) &&
            (episode.year == null ||
                _releaseYears(item['releaseInfo']).contains(episode.year))) {
          matches.add(id);
        }
      }
    }
    if (matches.length != 1) {
      throw StateError('Could not verify this movie identity.');
    }
    return matches.single;
  }

  Future<Map<String, dynamic>> _getCinemetaJson(String path) async {
    final uri = Uri.parse('https://v3-cinemeta.strem.io').resolve(path);
    final response = await _cinemetaDio.getUri<dynamic>(
      uri,
      cancelToken: _cancelToken,
      options: Options(
        followRedirects: false,
        responseType: ResponseType.stream,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 600,
      ),
    );
    final status = response.statusCode ?? 500;
    if (status >= 300) {
      throw StremioResponseException(
        StremioRequestStage.metadata,
        reason: 'http_$status',
      );
    }
    try {
      return await _boundedStreamResponse(response.data);
    } on FormatException {
      throw const StremioResponseException(StremioRequestStage.metadata);
    }
  }

  Future<_StremioStreamCapability> _loadStreamCapability() async {
    final body = await _getAddonJson(_manifestUri, responseKind: 'manifest');
    if (_strictIdentity &&
        body['behaviorHints'] is Map &&
        (body['behaviorHints'] as Map)['configurationRequired'] == true) {
      throw const StremioResponseException(StremioRequestStage.manifest);
    }
    return _StremioStreamCapability.fromManifest(body);
  }

  Future<void> validateManifest() async {
    final capability = await (_streamCapability ??= _loadStreamCapability());
    if (!capability.hasCompatibleRoute) {
      throw const StremioResponseException(StremioRequestStage.manifest);
    }
  }

  Future<Map<String, dynamic>> _getAddonJson(
    Uri uri, {
    required String responseKind,
  }) async {
    await _targetValidator(uri);
    final response = await _addonDio.getUri<dynamic>(
      uri,
      cancelToken: _cancelToken,
      options: Options(
        followRedirects: false,
        responseType: ResponseType.stream,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 600,
      ),
    );
    final status = response.statusCode ?? 500;
    if (status >= 300 && status < 400) {
      throw StremioResponseException(
        responseKind == 'manifest'
            ? StremioRequestStage.manifest
            : StremioRequestStage.stream,
      );
    }
    if (status >= 400) {
      throw StremioAddonHttpException(
        status,
        stage: responseKind == 'manifest'
            ? StremioRequestStage.manifest
            : StremioRequestStage.stream,
      );
    }
    final declaredLength = int.tryParse(
      response.headers.value('content-length') ?? '',
    );
    if (declaredLength != null &&
        declaredLength > _maximumStreamResponseBytes) {
      throw StremioResponseException(
        responseKind == 'manifest'
            ? StremioRequestStage.manifest
            : StremioRequestStage.stream,
        reason: 'response_limit',
      );
    }
    try {
      return await _boundedStreamResponse(response.data);
    } on FormatException {
      throw StremioResponseException(
        responseKind == 'manifest'
            ? StremioRequestStage.manifest
            : StremioRequestStage.stream,
      );
    }
  }

  Future<String> _resolveKitsuId(EpisodeReference episode) async {
    final known = catalogEpisodeSeriesId(episode, 'kitsu');
    if (known != null) return known;
    final cached = _kitsuIds[episode.anilistMediaId];
    if (cached != null) return cached;

    if (episode.malMediaId != null) {
      try {
        final response = await _kitsuDio.get<dynamic>(
          '/mappings',
          cancelToken: _cancelToken,
          queryParameters: {
            'filter[externalSite]': 'myanimelist/anime',
            'filter[externalId]': episode.malMediaId.toString(),
            'include': 'item',
          },
        );
        final body = response.data;
        if (body is Map<String, dynamic>) {
          final data = body['data'];
          if (data is List<dynamic> && data.length == 1) {
            final first = data.single;
            if (first is Map<String, dynamic>) {
              final item = first['relationships']?['item']?['data'];
              if (item is Map<String, dynamic>) {
                final id = normalizedEpisodeSeriesId('kitsu', item['id']);
                if (id != null &&
                    (item['type'] == 'anime' ||
                        (!_strictIdentity && item['type'] == null))) {
                  _kitsuIds[episode.anilistMediaId] = id;
                  return id;
                }
              }
            }
          }
        }
      } catch (_) {
        // Fall back to title search on failure
      }
    }

    final queries = <String>[
      episode.title,
      ...episode.alternativeTitles,
    ].where((value) => value.trim().isNotEmpty);
    final targets = queries.map(_normalizeTitle).toSet();
    Map<String, dynamic>? best;
    var bestScore = -1;

    for (final query in queries.take(3)) {
      final response = await _kitsuDio.get<dynamic>(
        '/anime',
        cancelToken: _cancelToken,
        queryParameters: {'filter[text]': query, 'page[limit]': 10},
      );
      final body = response.data;
      if (body is! Map<String, dynamic>) continue;
      final data = body['data'];
      if (data is! List<dynamic>) continue;
      final exactIds = <String>{};
      for (final value in data) {
        if (value is! Map<String, dynamic>) continue;
        if (_strictIdentity && episode.year != null) {
          final attributes = value['attributes'];
          final started = attributes is Map
              ? DateTime.tryParse('${attributes['startDate']}')
              : null;
          if (started == null || started.year != episode.year) continue;
        }
        final score = _titleScore(value, targets);
        if (_strictIdentity && score >= 1000) exactIds.add('${value['id']}');
        if (score > bestScore) {
          best = value;
          bestScore = score;
        }
      }
      if (_strictIdentity && exactIds.length > 1) {
        throw StateError('Ambiguous anime identity.');
      }
      if (bestScore >= 1000) break;
    }

    final kitsuId = normalizedEpisodeSeriesId('kitsu', best?['id']);
    if (kitsuId == null || bestScore < (_strictIdentity ? 1000 : 700)) {
      throw StateError('Could not match this title to a Kitsu anime ID.');
    }
    _kitsuIds[episode.anilistMediaId] = kitsuId;
    return kitsuId;
  }

  static List<ReleaseCandidate> parseStreams(
    Map<String, dynamic> body, {
    String sourceId = 'stremio',
  }) {
    final values = body['streams'];
    if (values is! List<dynamic>) return const [];
    final candidates = <ReleaseCandidate>[];

    for (final value in values) {
      if (value is! Map<String, dynamic>) continue;
      final infoHash = value['infoHash']?.toString().trim() ?? '';
      if (!RegExp(r'^[a-fA-F0-9]{40}$').hasMatch(infoHash)) continue;

      final name = value['name']?.toString() ?? 'Torrent source';
      final title = value['title']?.toString() ?? name;
      final hints = value['behaviorHints'];
      final filename = hints is Map<String, dynamic>
          ? hints['filename']?.toString()
          : null;
      final searchable = '$name\n$title\n${filename ?? ''}';
      final lower = searchable.toLowerCase();
      final quality = _firstMatch(
        RegExp(r'\b(2160p|4k|1440p|1080p|720p|480p)\b', caseSensitive: false),
        searchable,
      );
      final codecRaw = _firstMatch(
        RegExp(
          r'\b(AV0?1|AV[ ._-]1|HEVC|x265|H[ ._-]?265|x264|H[ ._-]?264|VP[ ._-]?9)\b',
          caseSensitive: false,
        ),
        searchable,
      );
      final seeders =
          int.tryParse(_firstMatch(RegExp(r'👤\s*(\d+)'), searchable) ?? '') ??
          0;
      final size = _sizeMatch(searchable);
      final provider = _firstMatch(RegExp(r'⚙️\s*([^\r\n]+)'), searchable);
      final audioLanguages = releaseAudioLanguagesFromLabel(searchable);
      final isDubbed =
          audioLanguages.any((language) => language != 'jpn') ||
          lower.contains('dubbed') ||
          RegExp(r'(^|[^a-z0-9])dub([^a-z0-9]|$)').hasMatch(lower) ||
          RegExp(r'\b(?:eng|english)\s+audio\b').hasMatch(lower) ||
          lower.contains('dual audio') ||
          lower.contains('dual-audio') ||
          lower.contains('multi audio') ||
          lower.contains('multi-audio');
      final hasSubtitles =
          !isDubbed ||
          lower.contains('multi subs') ||
          lower.contains('multi-subs') ||
          lower.contains('multiple subtitle') ||
          lower.contains('subbed');

      candidates.add(
        ReleaseCandidate(
          infoHash: infoHash.toLowerCase(),
          magnetUri: 'magnet:?xt=urn:btih:${infoHash.toLowerCase()}',
          releaseName: title,
          seeders: seeders,
          // [provider] describes the release/uploader named by the add-on,
          // while sourceId identifies the installed manifest that supplied
          // it. A torrent hash changes every episode and cannot preserve
          // same-source affinity across a series.
          sourceId: sourceId,
          isBatch:
              lower.contains('batch') ||
              RegExp(r'\b\d{1,3}\s*-\s*\d{1,3}\b').hasMatch(lower),
          preferredFileIndex: switch (value['fileIdx']) {
            final int index => index,
            final num index => index.toInt(),
            _ => null,
          },
          quality: quality?.toUpperCase() == '4K'
              ? '4K'
              : quality?.toLowerCase(),
          codec: _normalizeCodec(codecRaw),
          sizeLabel: size,
          provider: provider,
          isDubbed: isDubbed,
          audioLanguages: audioLanguages,
          hasSubtitles: hasSubtitles,
          isHdr: lower.contains('hdr') || lower.contains('dolby vision'),
          providerEpisodeIdentity: providerEpisodeIdentityFromWire(
            value['episodeIdentity'],
          ),
          episodeFileNameHint: boundedEpisodeFileNameHint(filename),
        ),
      );
    }

    return candidates;
  }

  static Uri _validateManifestUrl(String value) {
    final uri = safePublicHttpsUri(value.trim());
    if (uri == null || !uri.path.toLowerCase().endsWith('/manifest.json')) {
      throw ArgumentError.value(
        value,
        'manifestUrl',
        'Use an HTTPS Torrent source manifest URL ending in manifest.json.',
      );
    }
    return uri;
  }

  static Future<Map<String, dynamic>> _boundedStreamResponse(
    Object? value,
  ) async {
    Object? decoded = value;
    if (value is ResponseBody) {
      final bytes = BytesBuilder(copy: false);
      var length = 0;
      await for (final chunk in value.stream) {
        length += chunk.length;
        if (length > _maximumStreamResponseBytes) {
          throw const FormatException(
            'The Stremio add-on returned an oversized stream response.',
          );
        }
        bytes.add(chunk);
      }
      decoded = jsonDecode(
        utf8.decode(bytes.takeBytes(), allowMalformed: false),
      );
    } else if (value is String) {
      if (utf8.encode(value).length > _maximumStreamResponseBytes) {
        throw const FormatException(
          'The Stremio add-on returned an oversized stream response.',
        );
      }
      decoded = jsonDecode(value);
    }
    if (decoded is! Map) {
      throw const FormatException(
        'The Stremio add-on returned an invalid stream response.',
      );
    }
    return decoded.map((key, item) => MapEntry('$key', item));
  }

  static int _titleScore(Map<String, dynamic> item, Set<String> targets) {
    final attributes = item['attributes'];
    if (attributes is! Map<String, dynamic>) return 0;
    final titles = <String>[
      attributes['canonicalTitle']?.toString() ?? '',
      if (attributes['titles'] case final Map<String, dynamic> values)
        ...values.values.map((value) => value?.toString() ?? ''),
      if (attributes['abbreviatedTitles'] case final List<dynamic> values)
        ...values.map((value) => value?.toString() ?? ''),
    ].map(_normalizeTitle).where((value) => value.isNotEmpty);

    var score = 0;
    for (final title in titles) {
      for (final target in targets) {
        if (title == target) return 1000;
        if (title.contains(target) || target.contains(title)) {
          score = score < 700 ? 700 : score;
        }
      }
    }
    return score;
  }

  static Set<int> _releaseYears(Object? value) => RegExp(r'\b(?:19|20)\d{2}\b')
      .allMatches(value?.toString() ?? '')
      .map((match) {
        return int.parse(match.group(0)!);
      })
      .toSet();

  static int? _intValue(Object? value) => switch (value) {
    final int number => number,
    final num number => number.toInt(),
    _ => int.tryParse(value?.toString() ?? ''),
  };

  static int _episodeYearDistance(Map<String, dynamic> video, int? targetYear) {
    if (targetYear == null) return 0;
    final released = DateTime.tryParse(video['released']?.toString() ?? '');
    return released == null ? 999 : (released.year - targetYear).abs();
  }

  static String _normalizeTitle(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static String? _firstMatch(RegExp expression, String value) =>
      expression.firstMatch(value)?.group(1)?.trim();

  static String? _sizeMatch(String value) {
    final match = RegExp(
      r'💾\s*([0-9.]+)\s*(KB|MB|GB|TB)',
      caseSensitive: false,
    ).firstMatch(value);
    if (match == null) return null;
    return '${match.group(1)} ${match.group(2)!.toUpperCase()}';
  }

  static String? _normalizeCodec(String? value) {
    if (value == null) return null;
    final lower = value.toLowerCase();
    final compact = lower.replaceAll(RegExp(r'[ ._-]+'), '');
    if (compact == 'av1' || compact == 'av01') return 'AV1';
    if (compact == 'vp9') return 'VP9';
    if (lower == 'hevc' || lower.contains('265')) return 'HEVC';
    if (lower.contains('264')) return 'H.264';
    return value.toUpperCase();
  }
}

class _StremioStreamCapability {
  const _StremioStreamCapability(this.resources);

  factory _StremioStreamCapability.fromManifest(Map<String, dynamic> body) {
    final manifestTypes = _stringSet(body['types']);
    final manifestPrefixes = _stringSet(body['idPrefixes']);
    final resources = body['resources'];
    if (resources is! List<dynamic>) {
      throw const StremioResponseException(StremioRequestStage.manifest);
    }
    final declarations = <({Set<String> types, Set<String> idPrefixes})>[];
    for (final resource in resources.take(64)) {
      if (resource is String && resource.toLowerCase() == 'stream') {
        declarations.add((types: manifestTypes, idPrefixes: manifestPrefixes));
      }
      if (resource is Map &&
          resource['name']?.toString().toLowerCase() == 'stream') {
        final resourceTypes = _stringSet(resource['types']);
        final resourcePrefixes = _stringSet(resource['idPrefixes']);
        // An object resource's omitted/empty idPrefixes means all IDs; only
        // string resources inherit the global restriction (Stremio protocol).
        declarations.add((
          types: resource.containsKey('types') ? resourceTypes : manifestTypes,
          idPrefixes: resourcePrefixes,
        ));
      }
    }
    if (declarations.isEmpty) {
      throw const StremioResponseException(StremioRequestStage.manifest);
    }
    return _StremioStreamCapability(List.unmodifiable(declarations));
  }

  final List<({Set<String> types, Set<String> idPrefixes})> resources;

  bool mightAccept(String type, String namespace) => resources.any(
    (resource) =>
        resource.types.contains(type) &&
        (resource.idPrefixes.isEmpty ||
            resource.idPrefixes.any(
              (prefix) =>
                  namespace.startsWith(prefix) || prefix.startsWith(namespace),
            )),
  );

  bool accepts(String type, String videoId) => resources.any(
    (resource) =>
        resource.types.contains(type) &&
        (resource.idPrefixes.isEmpty ||
            resource.idPrefixes.any(videoId.startsWith)),
  );

  bool get hasCompatibleRoute =>
      mightAccept('anime', 'kitsu:') ||
      mightAccept('series', 'kitsu:') ||
      mightAccept('series', 'tt') ||
      mightAccept('movie', 'tt');

  static Set<String> _stringSet(Object? value) {
    if (value is! List<dynamic>) return const {};
    return value
        .whereType<String>()
        .take(64)
        .map((item) => item.trim().toLowerCase())
        .where((item) => item.isNotEmpty)
        .toSet();
  }
}

class StremioAddonHttpException extends FormatException {
  StremioAddonHttpException(
    this.statusCode, {
    this.stage = StremioRequestStage.stream,
  }) : super('The Stremio add-on request failed (HTTP $statusCode).');

  final int statusCode;
  final StremioRequestStage stage;
}

enum StremioRequestStage { manifest, metadata, stream }

/// Fixed technical evidence only; never copy a personal manifest or body.
class StremioResponseException extends FormatException {
  const StremioResponseException(this.stage, {this.reason = 'invalid_response'})
    : super('The stream add-on response could not be used.');
  final StremioRequestStage stage;
  final String reason;
}

class _StremioRouteOutcome<T> {
  const _StremioRouteOutcome({
    this.releases = const [],
    required this.completedRequest,
    this.lastHttpStatus,
    this.lastRequestError,
  });

  final List<T> releases;
  final bool completedRequest;
  final int? lastHttpStatus;
  final Object? lastRequestError;
}
