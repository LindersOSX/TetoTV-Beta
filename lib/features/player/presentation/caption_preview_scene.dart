import 'dart:math' as math;
import 'dart:typed_data';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';

/// A miniature of the landscape playback viewport. Use the same logical canvas
/// as the player, including TV layout and Display Studio's interface zoom.
class CaptionPreviewScene extends StatelessWidget {
  const CaptionPreviewScene({
    required this.preferences,
    this.playbackFrame,
    this.playbackViewport,
    this.videoFit = BoxFit.contain,
    super.key,
  });

  final SettingsPreferences preferences;
  final Uint8List? playbackFrame;
  final Size? playbackViewport;
  final BoxFit videoFit;

  @override
  Widget build(BuildContext context) {
    final canvas = MediaQuery.sizeOf(context);
    final viewport =
        playbackViewport ??
        Size(
          math.max(canvas.width, canvas.height),
          math.min(canvas.width, canvas.height),
        );
    final mpv = preferences.preferredPlayer == PreferredPlayer.mpv;
    // MPV/libass uses a 720-high reference and a default font size of 55.
    // Media3 uses native scaled pixels in the platform view's logical bounds.
    final scale = mpv ? viewport.height / 720 : 1.0;
    final size = preferences.captionTextSize * (mpv ? 55 / 34 : 1) * scale;
    final width = preferences.captionOutlineWidth * scale * (mpv ? 2 : 1);
    final text = context.tr('This is how your captions will look.');
    final style = TextStyle(
      fontSize: size,
      height: 1.25,
      fontFamily: mpv ? 'TetoCaptionNotoSans' : 'Roboto',
      fontWeight: mpv ? FontWeight.normal : FontWeight.w700,
    );
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.fromSize(
            key: const ValueKey('caption-preview-playback-viewport'),
            size: viewport,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF385A73),
                    Color(0xFF172B3F),
                    Color(0xFF321D3C),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  if (playbackFrame != null)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black,
                        child: Image.memory(
                          playbackFrame!,
                          key: const ValueKey('caption-preview-playback-frame'),
                          fit: videoFit,
                          cacheWidth: viewport.width.ceil().clamp(1, 1920),
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  if (playbackFrame == null)
                    Positioned(
                      left: viewport.width * .03,
                      top: viewport.height * .04,
                      child: Text(
                        context.tr('Sample scene'),
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: viewport.height * .035,
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: CustomSingleChildLayout(
                      delegate: _CaptionPositionLayout(
                        preferences.captionPosition,
                        mpv ? 34 * scale : 0,
                      ),
                      child: DecoratedBox(
                        key: const ValueKey('caption-preview-background'),
                        decoration: BoxDecoration(
                          color: Color(preferences.captionBackgroundColor),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: size * .125,
                          ),
                          child: Stack(
                            children: [
                              if (width > 0)
                                ExcludeSemantics(
                                  child: Text(
                                    text,
                                    key: const ValueKey(
                                      'caption-preview-outline',
                                    ),
                                    textAlign: TextAlign.center,
                                    textScaler: mpv
                                        ? TextScaler.noScaling
                                        : MediaQuery.textScalerOf(context),
                                    style: style.copyWith(
                                      foreground: Paint()
                                        ..style = PaintingStyle.stroke
                                        ..strokeJoin = StrokeJoin.round
                                        ..strokeWidth = width
                                        ..color = Color(
                                          preferences.captionOutlineColor,
                                        ),
                                    ),
                                  ),
                                ),
                              Text(
                                text,
                                key: const ValueKey('caption-preview-text'),
                                textAlign: TextAlign.center,
                                textScaler: mpv
                                    ? TextScaler.noScaling
                                    : MediaQuery.textScalerOf(context),
                                style: style.copyWith(
                                  color: Color(preferences.captionTextColor),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptionPositionLayout extends SingleChildLayoutDelegate {
  const _CaptionPositionLayout(this.position, this.originalBottom);
  final CaptionPosition position;
  final double originalBottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth * .92,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final anchor = switch (position.anchor) {
      CaptionPositionAnchor.top => 0.0,
      CaptionPositionAnchor.center => .5,
      CaptionPositionAnchor.bottom => 1.0,
    };
    final top = position.enabled
        ? size.height * position.safePercent / 100 - childSize.height * anchor
        : size.height - childSize.height - originalBottom;
    return Offset(
      (size.width - childSize.width) / 2,
      top.clamp(0.0, math.max(0, size.height - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_CaptionPositionLayout oldDelegate) =>
      position != oldDelegate.position ||
      originalBottom != oldDelegate.originalBottom;
}
