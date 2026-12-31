import 'dart:convert';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:dio/dio.dart';

typedef DubCacheReader = Future<Map<String, dynamic>?> Function(bool stale);
typedef DubCacheWriter = Future<void> Function(Map<String, dynamic> payload);

/// Two shared, public, account-free metadata files for the whole catalog.
/// Never contacts a stream source or sends a title, media ID, or credential.
class AnimeDubCatalogClient {
  AnimeDubCatalogClient({
    Dio? dio,
    DubCacheReader? readCache,
    DubCacheWriter? writeCache,
    DateTime Function()? clock,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl:
                   'https://raw.githubusercontent.com/Joelis57/MyDubList/main/',
               connectTimeout: const Duration(seconds: 6),
               receiveTimeout: const Duration(seconds: 8),
               headers: const {'Accept': 'application/json'},
             ),
           ),
       _readCache = readCache ?? _readDiskCache,
       _writeCache = writeCache ?? _writeDiskCache,
       _clock = clock ?? DateTime.now;

  static const cacheKey = 'mydublist:english:normal:v1';
  static const cacheAge = Duration(hours: 24);
  static const maxStaleAge = Duration(days: 7);
  static const _maxEntries = 20000;
  static const _maxBytes = 512000;
  final Dio _dio;
  final DubCacheReader _readCache;
  final DubCacheWriter _writeCache;
  final DateTime Function() _clock;
  Future<AnimeDubCatalog?>? _inFlight;
  AnimeDubCatalog? _memory;
  DateTime? _loadedAt;
  DateTime? _failedAt;

  Future<AnimeDubCatalog?> load() {
    final now = _clock();
    if (_loadedAt != null && now.difference(_loadedAt!) < cacheAge) {
      return Future.value(_memory);
    }
    if (_failedAt != null &&
        now.difference(_failedAt!) < const Duration(minutes: 30)) {
      return Future.value(
        _loadedAt != null && now.difference(_loadedAt!) < maxStaleAge
            ? _memory
            : null,
      );
    }
    return _inFlight ??= _load()
        .then((value) {
          if (value == null) {
            _failedAt = _clock();
          } else {
            _memory = value;
          }
          return value;
        })
        .whenComplete(() {
          _inFlight = null;
        });
  }

  void dispose() => _dio.close(force: true);

  Future<AnimeDubCatalog?> _load() async {
    final fresh = await _cached(false);
    if (fresh != null) return fresh;
    try {
      final files = await Future.wait([
        _fetch('dubs/confidence/normal/dubbed_english.json'),
        _fetch('dubs/counts/dubbed_english.json'),
      ]);
      final payload = <String, dynamic>{
        'normal': files[0],
        'counts': files[1],
        'fetchedAt': _clock().millisecondsSinceEpoch,
      };
      final result = decode(payload);
      if (result == null) throw const FormatException('Invalid dub metadata');
      _loadedAt = _clock();
      _failedAt = null;
      try {
        await _writeCache(payload);
      } catch (_) {
        // A disk failure never prevents optional tags from rendering.
      }
      return result;
    } catch (_) {
      _failedAt = _clock();
      return _cached(true);
    }
  }

  Future<AnimeDubCatalog?> _cached(bool stale) async {
    try {
      final payload = await _readCache(stale);
      final timestamp = payload?['fetchedAt'];
      if (timestamp is! int || timestamp <= 0) return null;
      final fetchedAt = DateTime.fromMillisecondsSinceEpoch(timestamp);
      final age = _clock().difference(fetchedAt);
      if (age.isNegative || age >= (stale ? maxStaleAge : cacheAge)) {
        return null;
      }
      final result = decode(payload);
      if (result != null) _loadedAt = fetchedAt;
      return result;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _fetch(String path) async {
    final response = await _dio.get<String>(
      path,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: false,
        maxRedirects: 0,
        receiveDataWhenStatusError: false,
      ),
    );
    final text = response.data;
    if (text == null || text.length > _maxBytes) {
      throw const FormatException('Oversized dub metadata');
    }
    final json = jsonDecode(text);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Invalid dub metadata');
    }
    return json;
  }

  static AnimeDubCatalog? decode(Map<String, dynamic>? payload) {
    final normal = payload?['normal'];
    final counts = payload?['counts'];
    if (normal is! Map || counts is! Map || normal['language'] != 'English') {
      return null;
    }
    final ids = normal['dubbed'];
    if (ids is! List ||
        ids.isEmpty ||
        ids.length > _maxEntries ||
        counts.length > _maxEntries) {
      return null;
    }
    final dubbed = <int>{};
    for (final id in ids) {
      if (id is! int || id <= 0 || id > 10000000) return null;
      dubbed.add(id);
    }
    final uncertain = <int>{};
    var knownCounts = 0;
    for (final entry in counts.entries) {
      final key = entry.key;
      if (key is! String || !RegExp(r'^\d{1,8}$').hasMatch(key)) continue;
      final id = int.tryParse(key);
      final count = entry.value;
      if (id == null ||
          id <= 0 ||
          id > 10000000 ||
          count is! int ||
          count <= 0) {
        return null;
      }
      if (!dubbed.contains(id)) uncertain.add(id);
      knownCounts++;
    }
    if (knownCounts == 0) return null;
    final partial = counts['partial'];
    if (partial != null) {
      if (partial is! List || partial.length > _maxEntries) return null;
      for (final id in partial) {
        if (id is! int || id <= 0 || id > 10000000) return null;
        dubbed.remove(id);
        uncertain.add(id);
      }
    }
    return AnimeDubCatalog(dubbedIds: dubbed, uncertainIds: uncertain);
  }

  static Future<Map<String, dynamic>?> _readDiskCache(bool stale) =>
      TetoTvDatabase.instance.cachedJson(
        cacheKey,
        allowExpired: stale,
        maxStaleAge: stale ? maxStaleAge : null,
      );

  static Future<void> _writeDiskCache(Map<String, dynamic> payload) =>
      TetoTvDatabase.instance.cacheJson(cacheKey, payload, maxAge: cacheAge);
}
