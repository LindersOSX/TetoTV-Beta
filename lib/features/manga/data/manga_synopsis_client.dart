import 'package:anime_tv/core/network/anilist_request_gate.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/data/manga_uri_policy.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final mangaSynopsisClientProvider = Provider<MangaSynopsisClient>((ref) {
  final client = MangaSynopsisClient();
  ref.onDispose(client.close);
  return client;
});

/// Public manga metadata only; never links trackers or changes progress.
/// Exact, unambiguous manga aliases are required, not a best-effort first hit.
class MangaSynopsisClient {
  MangaSynopsisClient({Dio? dio})
    : _dio = withAniListRequestGate(
        dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 8),
              ),
            ),
        gate: dio == null ? AniListRequestGate.shared : AniListRequestGate(),
      );

  final Dio _dio;
  final _cache = <String, _PublicMangaMetadata?>{};
  final _pending = <String, Future<_PublicMangaMetadata?>>{};
  final _slots = List<Future<void>>.generate(2, (_) => Future<void>.value());
  int _nextSlot = 0;
  bool _closed = false;

  Future<MangaExtensionMetadata?> lookup(MangaExtensionTitle title) async =>
      (await _resolve(title))?.description;

  /// Cover recovery uses the same exact alias/year checks as the synopsis.
  /// It never receives the source URL, ID, cookies or request headers.
  Future<Uri?> lookupArtwork(MangaExtensionTitle title) async =>
      (await _resolve(title))?.cover;

  /// Explicit repair picker only: the user, not fuzzy matching, selects a cover.
  Future<List<MangaCoverCandidate>> searchCovers(String text) async {
    final query = text.trim();
    if (_closed || query.length < 2 || query.length > 240) return const [];
    final response = await _dio.post<Object?>(
      'https://graphql.anilist.co',
      data: {
        'query': r'''
query ($search: String!) {
  Page(page: 1, perPage: 12) {
    media(search: $search, type: MANGA, format_not: NOVEL) {
      id type format title { english romaji native } startDate { year }
      coverImage { extraLarge large }
    }
  }
}
''',
        'variables': {'search': query},
      },
      options: Options(followRedirects: false),
    );
    final body = response.data;
    if (_closed || body is! Map || body['errors'] != null) return const [];
    final data = body['data'];
    final page = data is Map ? data['Page'] : null;
    final rows = page is Map ? page['media'] : null;
    if (rows is! List || rows.length > 12) return const [];
    final candidates = <MangaCoverCandidate>[];
    for (final row in rows) {
      if (row is! Map ||
          row['type'] != 'MANGA' ||
          row['format'] == 'NOVEL' ||
          row['id'] is! int) {
        continue;
      }
      final titles = row['title'];
      final names = titles is Map
          ? [
              titles['english'],
              titles['romaji'],
              titles['native'],
            ].whereType<String>()
          : const Iterable<String>.empty();
      final title = names
          .where((name) => name.trim().isNotEmpty && name.length <= 512)
          .firstOrNull;
      final images = row['coverImage'];
      final uri = images is Map
          ? _publicCover(images['extraLarge']) ?? _publicCover(images['large'])
          : null;
      final start = row['startDate'];
      if (title != null && uri != null) {
        candidates.add(
          MangaCoverCandidate(
            id: row['id'] as int,
            title: title,
            uri: uri,
            year: start is Map && start['year'] is int
                ? start['year'] as int
                : null,
          ),
        );
      }
    }
    return List.unmodifiable(candidates);
  }

  Future<_PublicMangaMetadata?> _resolve(MangaExtensionTitle title) async {
    if (_closed) return null;
    final query = title.title.trim();
    if (query.length < 2 || query.length > 240) return null;
    final literalAliases = {
      query,
      ...title.synonyms,
    }.take(33).map(_literal).where((v) => v.isNotEmpty).toSet();
    final aliases = literalAliases.map(_normalize).toSet();
    final key =
        '${(literalAliases.toList()..sort()).join('\n')}\n${title.year ?? ''}';
    if (_cache.containsKey(key)) return _cache[key];
    if (_pending.containsKey(key)) return _pending[key];
    if (_pending.length >= 64) return null;
    // Visible covers can arrive together. Queue them under a small concurrency
    // limit rather than dropping everything after the first few requests.
    final slot = _nextSlot++ % _slots.length;
    final future = _slots[slot].then(
      (_) =>
          _closed ? null : _lookup(query, aliases, literalAliases, title.year),
    );
    _slots[slot] = future.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pending[key] = future;
    try {
      final result = await future;
      if (_closed) return null;
      if (_cache.length >= 128) _cache.remove(_cache.keys.first);
      _cache[key] = result;
      return result;
    } finally {
      _pending.remove(key);
    }
  }

  Future<_PublicMangaMetadata?> _lookup(
    String query,
    Set<String> aliases,
    Set<String> literalAliases,
    int? year,
  ) async {
    final response = await _dio.post<Object?>(
      'https://graphql.anilist.co',
      data: {
        'query': r'''
query ($search: String!) {
  Page(page: 1, perPage: 20) {
    media(search: $search, type: MANGA) {
      id type format title { english romaji native } synonyms
      startDate { year } description(asHtml: false)
      coverImage { extraLarge large }
    }
  }
}
''',
        'variables': {'search': query},
      },
      options: Options(followRedirects: false),
    );
    final body = response.data;
    if (body is! Map || body['errors'] != null) return null;
    final data = body['data'];
    final page = data is Map ? data['Page'] : null;
    final media = page is Map ? page['media'] : null;
    if (media is! List || media.length > 20) return null;
    final matches = <int, _PublicMangaMetadata>{};
    var bestScore = 0;
    for (final row in media) {
      if (row is! Map ||
          row['type'] != 'MANGA' ||
          row['format'] == 'NOVEL' ||
          row['id'] is! int) {
        continue;
      }
      final titles = row['title'];
      final synonyms = row['synonyms'];
      final names = [
        if (titles is Map) ...titles.values,
        if (synonyms is List) ...synonyms.take(32),
      ].whereType<String>().where((v) => v.length <= 512).toList();
      // Keep punctuation when a literal alias exists. "Steins;Gate" and
      // "Steins Gate!" are different manga despite having the same folded key.
      final score = names.map(_literal).any(literalAliases.contains)
          ? 2
          : names.map(_normalize).any(aliases.contains)
          ? 1
          : 0;
      if (score == 0 || score < bestScore) continue;
      final start = row['startDate'];
      final candidateYear = start is Map ? start['year'] : null;
      if (year != null && candidateYear is int && year != candidateYear) {
        continue;
      }
      if (score > bestScore) {
        matches.clear();
        bestScore = score;
      }
      final description = row['description'];
      final descriptionText =
          description is String &&
              description.trim().isNotEmpty &&
              description.length <= 24000
          ? description
          : null;
      final cover = row['coverImage'];
      matches[row['id'] as int] = _PublicMangaMetadata(
        description: descriptionText == null
            ? null
            : MangaExtensionMetadata(
                description: descriptionText,
                descriptionSource: 'AniList',
              ),
        cover: cover is Map
            ? _publicCover(cover['extraLarge']) ?? _publicCover(cover['large'])
            : null,
      );
    }
    return matches.length == 1 ? matches.values.single : null;
  }

  static Uri? _publicCover(Object? value) {
    try {
      final uri = requireMangaPersistablePublicHttpsUri(
        value,
        field: 'Public manga cover',
      );
      // Only AniList's own public manga cover CDN, never a source capability.
      return uri.host == 's4.anilist.co' &&
              uri.port == 443 &&
              !uri.hasQuery &&
              uri.path.startsWith('/file/anilistcdn/media/manga/cover/')
          ? uri
          : null;
    } on FormatException {
      return null;
    }
  }

  static String _normalize(String value) => value.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );

  static String _literal(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  void close() {
    _closed = true;
    _cache.clear();
    _dio.close(force: true);
  }
}

class _PublicMangaMetadata {
  const _PublicMangaMetadata({this.description, this.cover});
  final MangaExtensionMetadata? description;
  final Uri? cover;
}

class MangaCoverCandidate {
  const MangaCoverCandidate({
    required this.id,
    required this.title,
    required this.uri,
    this.year,
  });
  final int id;
  final String title;
  final Uri uri;
  final int? year;
}
