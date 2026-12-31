import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_cover_preferences.dart';
import 'package:anime_tv/features/manga/data/manga_catalog_client.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  tearDown(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets(
    'remembered cover overrides a working source without forwarding its headers',
    (tester) async {
      final client = _RecordingPageClient((_) async => _onePixelPng);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mangaPageFetchClientProvider.overrideWithValue(client),
            mangaSynopsisClientProvider.overrideWithValue(
              _CoverMetadataClient(),
            ),
            mangaCoverOverrideProvider(
              mangaCoverIdentity('Chosen Manga', language: 'en'),
            ).overrideWith((_) async => _publicCover),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(
              body: SizedBox(
                width: 160,
                height: 220,
                child: MangaArtwork(
                  uri: null,
                  fallbackTitle: 'Chosen Manga',
                  fallbackLanguage: 'en',
                  headers: {'Authorization': 'private'},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(client.resources.last.uri, _publicCover);
      expect(client.resources.last.headers, isEmpty);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows a skeleton, then securely fetched bytes with sizing', (
    tester,
  ) async {
    final completer = Completer<Uint8List>();
    final client = _RecordingPageClient((_) => completer.future);

    await _pumpArtwork(
      tester,
      client: client,
      child: MangaArtwork(
        uri: Uri.parse('https://catalog.example/cover.png'),
        fit: BoxFit.contain,
        cacheWidth: 321,
      ),
    );

    expect(find.byKey(const ValueKey('manga-artwork-loading')), findsOneWidget);
    expect(client.resources, hasLength(1));
    expect(
      client.resources.single.allowPlatformArtworkTranscode,
      isTrue,
      reason:
          'Only cover artwork opts into the bounded Android codec fallback.',
    );
    completer.complete(_onePixelPng);
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
    expect(image.image, isA<ResizeImage>());
    expect((image.image as ResizeImage).width, 321);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads an opaque cover resource without a URL or headers', (
    tester,
  ) async {
    var nativeLoads = 0;
    final client = _OpaquePageClient();
    final identity = Object();

    await _pumpArtwork(
      tester,
      client: client,
      child: MangaArtwork(
        uri: null,
        resource: MangaOpaquePageResource(
          cacheIdentity: identity,
          allowPlatformArtworkTranscode: true,
          loadImage: () async {
            nativeLoads++;
            return _onePixelPng;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(client.resource, isA<MangaOpaquePageResource>());
    expect(
      (client.resource! as MangaOpaquePageResource).cacheIdentity,
      same(identity),
    );
    expect(client.resource!.allowPlatformArtworkTranscode, isTrue);
    expect(nativeLoads, 1);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads protected credentials only for the exact source origin', (
    tester,
  ) async {
    const sourceId = 'source.example';
    final credentials = MangaSourceCredentialStore(
      const FlutterSecureStorage(),
    );
    await credentials.write(
      sourceId,
      MangaSourceCredential.bearer('top-secret-token'),
    );
    final client = _RecordingPageClient(
      (_) async => throw const MangaPageFetchException('Expected test stop.'),
    );

    await _pumpArtwork(
      tester,
      client: client,
      credentials: credentials,
      child: MangaArtwork(
        uri: Uri.parse('https://catalog.example/covers/one.jpg'),
        sourceId: sourceId,
        sourceUri: Uri.parse('https://catalog.example/opds'),
      ),
    );
    await tester.pumpAndSettle();

    expect(client.resources, hasLength(1));
    expect(
      client.resources.single.headers,
      containsPair('authorization', 'Bearer top-secret-token'),
    );
    expect(
      client.resources.single.toString(),
      isNot(contains('top-secret-token')),
    );
  });

  testWidgets('does not forward source credentials to another cover origin', (
    tester,
  ) async {
    const sourceId = 'source.example';
    final credentials = MangaSourceCredentialStore(
      const FlutterSecureStorage(),
    );
    await credentials.write(
      sourceId,
      MangaSourceCredential.bearer('must-not-leak'),
    );
    final client = _RecordingPageClient(
      (_) async => throw const MangaPageFetchException('Expected test stop.'),
    );

    await _pumpArtwork(
      tester,
      client: client,
      credentials: credentials,
      child: MangaArtwork(
        uri: Uri.parse('https://images.example/cover.jpg'),
        sourceId: sourceId,
        sourceUri: Uri.parse('https://catalog.example/opds'),
      ),
    );
    await tester.pumpAndSettle();

    expect(client.resources.single.headers, isEmpty);
  });

  testWidgets('forwards extension headers and reloads when they change', (
    tester,
  ) async {
    final client = _RecordingPageClient((_) async => _onePixelPng);
    final uri = Uri.parse('https://images.example/cover.jpg');

    await _pumpArtwork(
      tester,
      client: client,
      child: MangaArtwork(
        uri: uri,
        headers: const <String, String>{
          'Referer': 'https://reader.example/title/one',
        },
      ),
    );
    await tester.pumpAndSettle();
    await _pumpArtwork(
      tester,
      client: client,
      child: MangaArtwork(
        uri: uri,
        headers: const <String, String>{
          'Referer': 'https://reader.example/title/two',
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(client.resources, hasLength(2));
    expect(
      client.resources.first.headers['Referer'],
      'https://reader.example/title/one',
    );
    expect(
      client.resources.last.headers['Referer'],
      'https://reader.example/title/two',
    );
  });

  testWidgets('rejects non-HTTPS artwork before invoking the fetch client', (
    tester,
  ) async {
    final client = _RecordingPageClient((_) async => _onePixelPng);

    await _pumpArtwork(
      tester,
      client: client,
      child: MangaArtwork(
        uri: Uri.parse('http://catalog.example/cover.jpg'),
        icon: Icons.broken_image_outlined,
      ),
    );
    await tester.pumpAndSettle();

    expect(client.resources, isEmpty);
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing artwork keeps the stable fallback without networking', (
    tester,
  ) async {
    final client = _RecordingPageClient((_) async => _onePixelPng);

    await _pumpArtwork(
      tester,
      client: client,
      child: const MangaArtwork(uri: null),
    );

    expect(client.resources, isEmpty);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
  });

  for (final reason in ['http_forbidden', 'unsupported_image', 'missing']) {
    testWidgets('recovers $reason covers with exact public manga artwork', (
      tester,
    ) async {
      final metadata = _CoverMetadataClient();
      final client = _RecordingPageClient((resource) async {
        if (resource.uri.host == 'source.example') {
          throw MangaPageFetchException(
            'Source cover failed',
            reasonCode: reason,
          );
        }
        return _onePixelPng;
      });
      await _pumpArtwork(
        tester,
        client: client,
        metadata: metadata,
        child: MangaArtwork(
          uri: reason == 'missing'
              ? null
              : Uri.parse('https://source.example/cover'),
          headers: const {
            'Authorization': 'must-not-leak',
            'Referer': 'https://source.example/',
          },
          fallbackTitle: 'Steins;Gate',
          fallbackSynonyms: const ['Steins Gate'],
          fallbackYear: 2009,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(metadata.lookups.single.title, 'Steins;Gate');
      expect(metadata.lookups.single.id, isEmpty);
      expect(metadata.lookups.single.year, 2009);
      expect(metadata.lookups.single.synonyms, ['Steins Gate']);
      expect(client.resources.last.uri, _publicCover);
      expect(client.resources.last.headers, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a working source cover never calls public recovery', (
    tester,
  ) async {
    final metadata = _CoverMetadataClient();
    await _pumpArtwork(
      tester,
      client: _RecordingPageClient((_) async => _onePixelPng),
      metadata: metadata,
      child: MangaArtwork(
        uri: Uri.parse('https://source.example/cover'),
        fallbackTitle: 'Steins;Gate',
      ),
    );
    await tester.pumpAndSettle();
    expect(metadata.lookups, isEmpty);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('no exact cover match keeps the placeholder without throwing', (
    tester,
  ) async {
    final metadata = _CoverMetadataClient()..cover = null;
    final client = _RecordingPageClient((_) async => _onePixelPng);
    await _pumpArtwork(
      tester,
      client: client,
      metadata: metadata,
      child: const MangaArtwork(uri: null, fallbackTitle: 'Unknown manga'),
    );
    await tester.pumpAndSettle();
    expect(client.resources, isEmpty);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an in-flight credential read can finish after widget disposal', (
    tester,
  ) async {
    final credentials = _DelayedCredentials();
    final client = _RecordingPageClient((_) async => _onePixelPng);

    await _pumpArtwork(
      tester,
      client: client,
      credentials: credentials,
      child: MangaArtwork(
        uri: Uri.parse('https://catalog.example/cover.png'),
        sourceId: 'source.example',
        sourceUri: Uri.parse('https://catalog.example/opds'),
      ),
    );
    expect(credentials.requested, isTrue);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    credentials.complete(const <String, String>{});
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed disposed cover cannot start metadata recovery', (
    tester,
  ) async {
    final pending = Completer<Uint8List>();
    final metadata = _CoverMetadataClient();
    final client = _RecordingPageClient((_) => pending.future);
    await _pumpArtwork(
      tester,
      client: client,
      metadata: metadata,
      child: MangaArtwork(
        uri: Uri.parse('https://source.example/cover'),
        fallbackTitle: 'Steins;Gate',
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    pending.completeError(
      const MangaPageFetchException('Forbidden', reasonCode: 'http_forbidden'),
    );
    await tester.pumpAndSettle();
    expect(metadata.lookups, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpArtwork(
  WidgetTester tester, {
  required MangaPageFetchClient client,
  required Widget child,
  MangaSourceCredentialStore? credentials,
  MangaSynopsisClient? metadata,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: <Override>[
      mangaPageFetchClientProvider.overrideWithValue(client),
      if (metadata != null)
        mangaSynopsisClientProvider.overrideWithValue(metadata),
      if (credentials != null)
        mangaSourceCredentialStoreProvider.overrideWithValue(credentials),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Center(child: SizedBox(width: 160, height: 220, child: child)),
      ),
    ),
  ),
);

final _publicCover = Uri.parse(
  'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/test.jpg',
);

class _CoverMetadataClient extends MangaSynopsisClient {
  Uri? cover = _publicCover;
  final lookups = <MangaExtensionTitle>[];
  @override
  Future<Uri?> lookupArtwork(MangaExtensionTitle title) async {
    lookups.add(title);
    return cover;
  }
}

class _RecordingPageClient extends MangaPageFetchClient {
  _RecordingPageClient(this._load);

  final Future<Uint8List> Function(MangaRemotePageResource resource) _load;
  final List<MangaRemotePageResource> resources = <MangaRemotePageResource>[];

  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) {
    final remote = resource as MangaRemotePageResource;
    resources.add(remote);
    return _load(remote);
  }

  @override
  void close() {}
}

class _OpaquePageClient extends MangaPageFetchClient {
  MangaFetchablePageResource? resource;

  @override
  Future<Uint8List> fetch(MangaFetchablePageResource resource) {
    this.resource = resource;
    if (resource is! MangaOpaquePageResource) {
      throw StateError('Expected an opaque artwork resource.');
    }
    return resource.loadImage();
  }

  @override
  void close() {}
}

class _DelayedCredentials extends MangaSourceCredentialStore {
  _DelayedCredentials() : super(const FlutterSecureStorage());

  final Completer<Map<String, String>> _completer =
      Completer<Map<String, String>>();
  bool requested = false;

  @override
  Future<Map<String, String>> requestHeaders(String sourceId) {
    requested = true;
    return _completer.future;
  }

  void complete(Map<String, String> headers) => _completer.complete(headers);
}

final Uint8List _onePixelPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  ),
);
