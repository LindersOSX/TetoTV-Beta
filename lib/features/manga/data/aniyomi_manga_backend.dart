import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/manga/data/manga_extension_backend.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_chapter_access_exception.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:crypto/crypto.dart';

/// Uses the existing isolated native worker, including opaque image grants.
/// No APK code, image URL, cookie, or image token crosses into hub persistence.
class AniyomiMangaBackend
    implements MangaExtensionBackend, MangaMetadataBackend {
  AniyomiMangaBackend({
    required this.source,
    required this.gateway,
    required this.isAvailable,
  }) : _access = gateway.generation;
  final AniyomiRuntimeSource source;
  final AniyomiGateway gateway;
  final bool Function() isAvailable;
  final int _access;
  final _metadata = <String, MangaExtensionMetadata>{};

  @override
  MangaExtensionMetadata? metadataFor(MangaExtensionTitle title) {
    _check();
    return _metadata[title.id];
  }

  @override
  String get id => 'aniyomi-manga.${sha256.convert(utf8.encode(source.key))}';
  @override
  String get name => source.name;
  @override
  String get language => source.language;
  @override
  String get revision =>
      '${source.extensionVersionCode}:${source.extensionVersion}:$_access';
  @override
  String get technology => 'Aniyomi';
  @override
  MangaReaderOrigin get origin => MangaReaderOrigin.aniyomi;

  void _check([WebProviderCancellation? cancellation]) {
    cancellation?.throwIfCancelled();
    gateway.check(_access);
    if (!isAvailable()) throw const AniyomiFailure('developer_access_revoked');
  }

  Future<Map<String, dynamic>> _request(
    String operation,
    Map<String, dynamic> arguments,
    WebProviderCancellation? cancellation,
  ) async {
    _check(cancellation);
    final handle = gateway.startRequest({
      ...source.arguments(operation),
      ...arguments,
      if (operation == 'pages') 'timeoutMs': 25000,
    });
    final remove = cancellation?.addListener(() => unawaited(handle.cancel()));
    try {
      final result = await handle.result;
      _check(cancellation);
      return result;
    } catch (_) {
      _check(cancellation);
      rethrow;
    } finally {
      remove?.call();
    }
  }

  MangaOpaquePageResource _image(
    AniyomiImageCapability capability, {
    bool cover = false,
  }) => MangaOpaquePageResource(
    cacheIdentity: capability,
    allowPlatformArtworkTranscode: cover,
    loadImage: () async {
      _check();
      final bytes = await capability.load();
      _check();
      return bytes;
    },
  );

  @override
  Future<List<MangaExtensionTitle>> search(
    String query, {
    WebProviderCancellation? cancellation,
  }) async {
    final result = await _request('search', {
      'query': query,
      'page': 1,
    }, cancellation);
    return [
      for (final item in aniyomiMaps(result['items']))
        MangaExtensionTitle(
          providerId: id,
          providerName: name,
          language: language,
          id: _text(item['url']),
          title: _text(item['title'], maximum: 512),
          resolveDiscordArtwork:
              item['imageCapability'] is AniyomiImageCapability
              ? (item['imageCapability'] as AniyomiImageCapability)
                    .discordArtwork
              : null,
          imageResource: item['imageCapability'] is AniyomiImageCapability
              ? _image(
                  item['imageCapability'] as AniyomiImageCapability,
                  cover: true,
                )
              : null,
        ),
    ];
  }

  @override
  Future<List<MangaExtensionChapter>> chapters(
    MangaExtensionTitle title, {
    WebProviderCancellation? cancellation,
  }) async {
    final detail = await _request('details', {
      'url': title.id,
      'title': title.title,
    }, cancellation);
    final item = detail['item'];
    if (item is! Map) throw const AniyomiFailure('invalid_result');
    // Native policy bounds these optional strings. Cache only display text,
    // never the result DTO, locators or capabilities, and only for this session.
    if (_metadata.length >= 24) _metadata.remove(_metadata.keys.first);
    _metadata[title.id] = MangaExtensionMetadata(
      description: item['description'] as String?,
      author: item['author'] as String?,
      artist: item['artist'] as String?,
      genre: item['genre'] as String?,
      statusLabel: switch (item['status']) {
        1 => 'Ongoing',
        2 => 'Completed',
        3 => 'Licensed',
        4 => 'Publishing finished',
        5 => 'Cancelled',
        6 => 'On hiatus',
        _ => null,
      },
    );
    final result = await _request('chapters', {
      'url': _text(item['url']),
      'title': _text(item['title'], maximum: 512),
    }, cancellation);
    final rows = aniyomiMaps(result['chapters']);
    return [
      for (var index = 0; index < rows.length; index++)
        MangaExtensionChapter(
          id: _text(rows[index]['url']),
          title: _text(rows[index]['name'], maximum: 512),
          chapter: '${rows[index]['number'] ?? ''}',
          index: index,
          scanlator: rows[index]['scanlator'] as String?,
          language: language,
        ),
    ];
  }

  @override
  Future<List<MangaExtensionPage>> pages(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    WebProviderCancellation? cancellation,
  }) async {
    Future<Map<String, dynamic>> resolve() => _request('pages', {
      'url': chapter.id,
      'mangaUrl': title.id,
      'title': chapter.title,
    }, cancellation);
    Map<String, dynamic> result;
    try {
      try {
        result = await resolve();
      } on AniyomiFailure catch (error) {
        if (error.code != 'manga_chapter_state_expired') rethrow;
        // Private API-1.6 chapter context is short-lived. Rehydrate once, without
        // persisting provider memo or selecting a different chapter on the user's behalf.
        await _request('sources', {}, cancellation);
        final refreshed = await chapters(title, cancellation: cancellation);
        if (!refreshed.any((item) => item.id == chapter.id)) rethrow;
        result = await resolve();
      }
    } on AniyomiFailure catch (error) {
      switch (error.code) {
        case 'manga_browser_verification_required':
          throw MangaChapterAccessException.verification();
        case 'manga_browser_unavailable':
          throw MangaChapterAccessException.browser();
        case 'manga_browser_timeout':
        case 'request_deadline_exceeded':
          throw MangaChapterAccessException.timeout();
        case 'manga_browser_no_pages':
        case 'manga_browser_load_failed':
        case 'manga_browser_navigation_blocked':
        case 'manga_chapter_state_expired':
          throw MangaChapterAccessException.pages();
        default:
          rethrow;
      }
    }
    final rows = aniyomiMaps(result['pages']);
    if (rows.isEmpty || rows.length > 1000) {
      throw const AniyomiFailure('invalid_result');
    }
    return [
      for (var index = 0; index < rows.length; index++)
        MangaExtensionPage(
          index: index,
          resource: _image(
            rows[index]['imageCapability'] as AniyomiImageCapability,
          ),
        ),
    ];
  }

  String _text(Object? value, {int maximum = 4096}) {
    if (value is! String ||
        value.trim().isEmpty ||
        value.length > maximum ||
        value.contains(RegExp(r'[\u0000-\u001f\u007f]'))) {
      throw const AniyomiFailure('invalid_result');
    }
    return value.trim();
  }
}
