import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'dart:io';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/widgets/trusted_local_artwork_registry.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class NetworkArtwork extends StatelessWidget {
  const NetworkArtwork({
    required this.url,
    this.fallbackUrl,
    this.fit = BoxFit.cover,
    this.icon = Icons.movie_outlined,
    this.cacheWidth,
    super.key,
  });

  final String? url;

  /// Optional alternate artwork when the primary URL is absent or fails.
  /// Tried at most once, with the same fit and decoding size.
  final String? fallbackUrl;
  final BoxFit fit;
  final IconData icon;
  final int? cacheWidth;

  static void precache(BuildContext context, String url, {int? cacheWidth}) {
    // Prefetch is optional. The visible artwork widget handles its own
    // placeholder; a failed speculative request should not reach FlutterError.
    void ignorePrefetchError(Object _, StackTrace? _) {}
    final uri = Uri.tryParse(url);
    if (uri != null && TrustedLocalArtworkRegistry.instance.owns(uri)) {
      precacheImage(
        FileImage(File.fromUri(uri), scale: 1),
        context,
        onError: ignorePrefetchError,
      );
      return;
    }
    if (uri == null || !const {'http', 'https'}.contains(uri.scheme)) return;
    precacheImage(
      CachedNetworkImageProvider(url, maxWidth: cacheWidth ?? 800),
      context,
      onError: ignorePrefetchError,
    );
  }

  @override
  Widget build(BuildContext context) {
    final alternate = _nonEmptyUrl(fallbackUrl);
    final source = _nonEmptyUrl(url) ?? alternate;
    if (source == null) {
      return SizedBox.expand(child: ArtworkFallback(icon: icon));
    }
    return _buildSource(
      context,
      source,
      fallback: alternate == source ? null : alternate,
    );
  }

  static String? _nonEmptyUrl(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Widget _buildSource(BuildContext context, String source, {String? fallback}) {
    Widget onError() => fallback == null
        ? ArtworkFallback(icon: icon)
        : _buildSource(context, fallback);
    final uri = Uri.tryParse(source);
    if (uri != null && TrustedLocalArtworkRegistry.instance.owns(uri)) {
      return SizedBox.expand(
        child: Image.file(
          File.fromUri(uri),
          width: double.infinity,
          height: double.infinity,
          fit: fit,
          cacheWidth: cacheWidth ?? 800,
          frameBuilder: (context, child, frame, synchronous) => synchronous
              ? child
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    if (frame == null) const ArtworkSkeleton(),
                    AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: TetoUiMotion.duration(
                        context,
                        TetoUiMotion.artwork,
                      ),
                      curve: TetoUiMotion.curve,
                      child: child,
                    ),
                  ],
                ),
          errorBuilder: (_, _, _) => onError(),
        ),
      );
    }
    if (uri?.scheme == 'file') {
      return SizedBox.expand(child: onError());
    }
    return SizedBox.expand(
      child: CachedNetworkImage(
        imageUrl: source,
        width: double.infinity,
        height: double.infinity,
        fit: fit,
        memCacheWidth: cacheWidth ?? 800,
        fadeInDuration: TetoUiMotion.duration(context, TetoUiMotion.artwork),
        fadeInCurve: TetoUiMotion.curve,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => const ArtworkSkeleton(),
        errorWidget: (_, _, _) => onError(),
      ),
    );
  }
}

/// A fixed-size artwork placeholder. Its parent owns the final dimensions, so
/// poster rows never jump or stretch while an image is downloading.
class ArtworkSkeleton extends StatelessWidget {
  const ArtworkSkeleton({this.semanticLabel = 'Loading artwork', super.key});

  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Semantics(
      label: context.tr(semanticLabel),
      child: SizedBox.expand(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surfaceRaised,
            gradient: LinearGradient(
              colors: [
                palette.surfaceRaised,
                Colors.white.withValues(alpha: .055),
                palette.surfaceRaised,
              ],
              stops: const [0, .52, 1],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Center(
            child: Icon(
              Icons.image_outlined,
              color: Color(0xFF57575F),
              size: 32,
            ),
          ),
        ),
      ),
    );
  }
}

class ArtworkFallback extends StatelessWidget {
  const ArtworkFallback({required this.icon, super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return ColoredBox(
      color: palette.surfaceRaised,
      child: SizedBox.expand(
        child: Center(child: Icon(icon, color: palette.mutedText, size: 42)),
      ),
    );
  }
}
