import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/layout/poster_card_geometry.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';

({double width, double artworkHeight, double captionHeight})
mangaPosterGeometry(
  BuildContext context,
  SettingsPreferences preferences,
  double availableWidth, {
  required bool isTelevision,
}) {
  final size = MediaQuery.sizeOf(context);
  final boundedWidth = availableWidth.clamp(1.0, double.infinity);
  final phone =
      !isTelevision || preferences.interfaceMode == InterfaceMode.phone;
  final geometry = homePosterCardGeometry(
    screenWidth: MediaQuery.sizeOf(context).width,
    availableWidth: boundedWidth,
    compactWindow: context.isCompactWidth,
    matchSearchDefault: phone
        ? size.width > size.height
        : !context.isCompactWidth && size.width >= 840,
    compactness: preferences.effectiveHomeLayoutCompactness,
  );
  final caption = preferences.showCardSubtitles
      ? defaultPosterCaptionHeight
      : 46.0;
  return (
    width: (geometry.width * preferences.thumbnailScale).clamp(
      1.0,
      boundedWidth,
    ),
    artworkHeight: (geometry.height * preferences.thumbnailScale - caption)
        .clamp(1.0, double.infinity),
    captionHeight:
        caption * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
  );
}
