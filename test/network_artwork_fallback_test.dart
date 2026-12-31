import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _banner = 'https://images.example/banner.jpg';
const _poster = 'https://images.example/poster.jpg';

void main() {
  testWidgets('healthy primary artwork does not build the alternate image', (
    tester,
  ) async {
    final result = await _buildArtwork(
      tester,
      const NetworkArtwork(
        url: _banner,
        fallbackUrl: _poster,
        cacheWidth: 1200,
      ),
    );
    final image = _networkImage(result.$1);
    expect(image.imageUrl, _banner);
    expect(image.fit, BoxFit.cover);
    expect(image.memCacheWidth, 1200);
    expect(result.$1, isA<SizedBox>());
  });

  for (final missing in <String?>[null, '', '   ']) {
    testWidgets(
      'missing primary $missing uses poster with the original fit and size',
      (tester) async {
        final result = await _buildArtwork(
          tester,
          NetworkArtwork(url: missing, fallbackUrl: _poster, cacheWidth: 480),
        );
        final image = _networkImage(result.$1);
        expect(image.imageUrl, _poster);
        expect(image.fit, BoxFit.cover);
        expect(image.memCacheWidth, 480);
      },
    );
  }

  testWidgets('failed banner falls back once, preserving fit and decode size', (
    tester,
  ) async {
    final result = await _buildArtwork(
      tester,
      const NetworkArtwork(
        url: _banner,
        fallbackUrl: _poster,
        fit: BoxFit.contain,
        cacheWidth: 480,
        icon: Icons.video_library_outlined,
      ),
    );
    final banner = _networkImage(result.$1);
    final alternate = banner.errorWidget!(
      result.$2,
      _banner,
      StateError('Banner unavailable'),
    );
    final poster = _networkImage(alternate);
    expect(poster.imageUrl, _poster);
    expect(poster.fit, BoxFit.contain);
    expect(poster.memCacheWidth, 480);
    final finalFallback = poster.errorWidget!(
      result.$2,
      _poster,
      StateError('Poster unavailable'),
    );
    expect(finalFallback, isA<ArtworkFallback>());
    expect(
      (finalFallback as ArtworkFallback).icon,
      Icons.video_library_outlined,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('identical primary and fallback are not retried', (tester) async {
    final result = await _buildArtwork(
      tester,
      const NetworkArtwork(url: _poster, fallbackUrl: ' $_poster '),
    );
    final image = _networkImage(result.$1);
    expect(
      image.errorWidget!(result.$2, _poster, StateError('Unavailable')),
      isA<ArtworkFallback>(),
    );
  });

  testWidgets('missing both sources keeps the existing placeholder', (
    tester,
  ) async {
    final result = await _buildArtwork(
      tester,
      const NetworkArtwork(url: null, fallbackUrl: ' '),
    );
    expect((result.$1 as SizedBox).child, isA<ArtworkFallback>());
  });

  testWidgets(
    'the default without an alternate retains its existing error UI',
    (tester) async {
      final result = await _buildArtwork(
        tester,
        const NetworkArtwork(url: _banner),
      );
      final image = _networkImage(result.$1);
      expect(image.imageUrl, _banner);
      expect(
        image.errorWidget!(result.$2, _banner, StateError('Unavailable')),
        isA<ArtworkFallback>(),
      );
    },
  );

  testWidgets('fallback cannot bypass the trusted-local-file policy', (
    tester,
  ) async {
    final result = await _buildArtwork(
      tester,
      const NetworkArtwork(
        url: 'file:///untrusted/banner.jpg',
        fallbackUrl: _poster,
      ),
    );
    expect(_networkImage((result.$1 as SizedBox).child!).imageUrl, _poster);
    final blocked = await _buildArtwork(
      tester,
      const NetworkArtwork(
        url: _banner,
        fallbackUrl: 'file:///untrusted/poster.jpg',
      ),
    );
    final image = _networkImage(blocked.$1);
    final alternate = image.errorWidget!(
      blocked.$2,
      _banner,
      StateError('Unavailable'),
    );
    expect((alternate as SizedBox).child, isA<ArtworkFallback>());
  });
}

CachedNetworkImage _networkImage(Widget widget) =>
    (widget as SizedBox).child! as CachedNetworkImage;

// Inspect builders without mounting image requests: deterministic failure
// coverage needs neither real HTTP nor an image cache/decoder.
Future<(Widget, BuildContext)> _buildArtwork(
  WidgetTester tester,
  NetworkArtwork artwork,
) async {
  late Widget result;
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Builder(
        builder: (context) {
          captured = context;
          result = artwork.build(context);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return (result, captured);
}
