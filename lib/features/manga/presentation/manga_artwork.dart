import 'dart:typed_data';

import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_cover_preferences.dart';
import 'package:anime_tv/features/manga/data/manga_catalog_client.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/data/manga_uri_policy.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:flutter/foundation.dart' show mapEquals, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Secure artwork loader for covers declared by user-added manga sources.
///
/// Unlike the app's general-purpose artwork widget, this always uses
/// [MangaPageFetchClient]. That client validates and pins every public-HTTPS
/// hop, bounds and verifies the response bytes, and strips credentials when a
/// redirect changes origin.
class MangaArtwork extends ConsumerStatefulWidget {
  const MangaArtwork({
    required this.uri,
    this.resource,
    this.sourceId,
    this.sourceUri,
    this.headers = const <String, String>{},
    this.fit = BoxFit.cover,
    this.icon = Icons.menu_book_rounded,
    this.cacheWidth,
    this.fallbackTitle,
    this.fallbackLanguage = 'unknown',
    this.fallbackSynonyms = const [],
    this.fallbackYear,
    super.key,
  }) : assert(uri == null || resource == null);

  final Uri? uri;
  final MangaFetchablePageResource? resource;
  final String? sourceId;
  final Uri? sourceUri;

  /// Ephemeral request headers supplied by a sandboxed manga extension.
  /// These are used only for this image request and are never persisted.
  final Map<String, String> headers;
  final BoxFit fit;
  final IconData icon;
  final int? cacheWidth;

  /// Public descriptive identity only. Source artwork always takes precedence.
  final String? fallbackTitle;
  final String fallbackLanguage;
  final List<String> fallbackSynonyms;
  final int? fallbackYear;

  @override
  ConsumerState<MangaArtwork> createState() => _MangaArtworkState();
}

class _MangaArtworkState extends ConsumerState<MangaArtwork> {
  late final MangaPageFetchClient _pageClient;
  late final MangaSourceCredentialStore _credentials;
  late final MangaSynopsisClient _metadata;
  Future<Uint8List>? _bytes;
  int _requestRevision = 0;
  Uri? _chosenCover;
  ProviderSubscription<AsyncValue<Uri?>>? _coverSubscription;

  void _subscribeCover() {
    _coverSubscription?.close();
    _chosenCover = null;
    final title = widget.fallbackTitle;
    if (title == null) return;
    _coverSubscription = ref.listenManual(
      mangaCoverOverrideProvider(
        mangaCoverIdentity(
          title,
          language: widget.fallbackLanguage,
          year: widget.fallbackYear,
        ),
      ),
      (_, value) {
        final uri = value.asData?.value;
        if (!mounted || uri == _chosenCover) return;
        setState(() {
          _chosenCover = uri;
          _updateRequest();
        });
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _coverSubscription?.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _pageClient = ref.read(mangaPageFetchClientProvider);
    _credentials = ref.read(mangaSourceCredentialStoreProvider);
    _metadata = ref.read(mangaSynopsisClientProvider);
    _updateRequest();
    _subscribeCover();
  }

  @override
  void didUpdateWidget(covariant MangaArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri ||
        oldWidget.resource != widget.resource ||
        oldWidget.sourceId != widget.sourceId ||
        oldWidget.sourceUri != widget.sourceUri ||
        oldWidget.fallbackTitle != widget.fallbackTitle ||
        oldWidget.fallbackYear != widget.fallbackYear ||
        oldWidget.fallbackLanguage != widget.fallbackLanguage ||
        !listEquals(oldWidget.fallbackSynonyms, widget.fallbackSynonyms) ||
        !mapEquals(oldWidget.headers, widget.headers)) {
      if (oldWidget.fallbackTitle != widget.fallbackTitle ||
          oldWidget.fallbackYear != widget.fallbackYear ||
          oldWidget.fallbackLanguage != widget.fallbackLanguage) {
        _subscribeCover();
      }
      _updateRequest();
    }
  }

  void _updateRequest() {
    final revision = ++_requestRevision;
    if (_chosenCover != null) {
      _bytes = _pageClient.fetch(
        MangaRemotePageResource(
          uri: _chosenCover!,
          allowPlatformArtworkTranscode: true,
        ),
      );
      return;
    }
    final resource = widget.resource;
    final uri = widget.uri;
    final primary = resource != null
        ? _pageClient.fetch(resource)
        : uri == null
        ? null
        : _load(uri);
    final title = widget.fallbackTitle;
    _bytes = title == null
        ? primary
        : _loadWithRecovery(
            primary,
            MangaExtensionTitle(
              providerId: 'public-metadata',
              providerName: 'Public metadata',
              id: '',
              title: title,
              synonyms: widget.fallbackSynonyms,
              year: widget.fallbackYear,
            ),
            revision,
          );
  }

  Future<Uint8List> _loadWithRecovery(
    Future<Uint8List>? primary,
    MangaExtensionTitle title,
    int revision,
  ) async {
    if (primary != null) {
      try {
        final bytes = await primary;
        if (bytes.isNotEmpty) return bytes;
      } catch (_) {
        // A denied/unsupported cover must not hide an otherwise usable title.
      }
    }
    if (!mounted || revision != _requestRevision) return Uint8List(0);
    final cover = await _metadata.lookupArtwork(title);
    if (!mounted || revision != _requestRevision) return Uint8List(0);
    if (cover == null) {
      throw const MangaPageFetchException('No matching cover.');
    }
    // Deliberately do not forward source credentials, headers or source IDs.
    return _pageClient.fetch(
      MangaRemotePageResource(uri: cover, allowPlatformArtworkTranscode: true),
    );
  }

  Future<Uint8List> _load(Uri candidate) async {
    final uri = requireMangaPublicHttpsUri(
      candidate.toString(),
      field: 'Manga artwork URL',
    );
    var headers = widget.headers;
    final sourceId = widget.sourceId;
    final sourceCandidate = widget.sourceUri;
    if (sourceId != null && sourceCandidate != null) {
      final sourceUri = requireMangaPublicHttpsUri(
        sourceCandidate.toString(),
        field: 'Manga source URL',
      );
      if (_sameOrigin(sourceUri, uri)) {
        headers = <String, String>{
          ...await _credentials.requestHeaders(sourceId),
          ...headers,
        };
      }
    }
    return _pageClient.fetch(
      MangaRemotePageResource(
        uri: uri,
        headers: headers,
        allowPlatformArtworkTranscode: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return SizedBox.expand(child: _MangaArtworkFallback(icon: widget.icon));
    }
    return SizedBox.expand(
      child: FutureBuilder<Uint8List>(
        future: bytes,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _MangaArtworkSkeleton();
          }
          final data = snapshot.data;
          if (snapshot.hasError || data == null || data.isEmpty) {
            return _MangaArtworkFallback(icon: widget.icon);
          }
          return Image.memory(
            data,
            width: double.infinity,
            height: double.infinity,
            fit: widget.fit,
            cacheWidth: widget.cacheWidth ?? 800,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded) return child;
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 120),
                child: frame == null
                    ? const _MangaArtworkSkeleton(
                        key: ValueKey('manga-artwork-decoding'),
                      )
                    : child,
              );
            },
            errorBuilder: (_, _, _) => _MangaArtworkFallback(icon: widget.icon),
          );
        },
      ),
    );
  }
}

class _MangaArtworkSkeleton extends StatelessWidget {
  const _MangaArtworkSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.expand(
    key: ValueKey('manga-artwork-loading'),
    child: ArtworkSkeleton(semanticLabel: 'Loading manga artwork'),
  );
}

class _MangaArtworkFallback extends StatelessWidget {
  const _MangaArtworkFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => ArtworkFallback(icon: icon);
}

bool _sameOrigin(Uri first, Uri second) =>
    first.scheme.toLowerCase() == second.scheme.toLowerCase() &&
    first.host.toLowerCase() == second.host.toLowerCase() &&
    first.port == second.port;
