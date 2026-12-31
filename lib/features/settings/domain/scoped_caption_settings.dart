import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';

SavedCaptionSettings captureCaptionSettings(SettingsPreferences value) =>
    SavedCaptionSettings(
      mode: value.preferredCaptionMode.name,
      language: value.preferredCaptionLanguage,
      textColor: value.captionTextColor,
      backgroundColor: value.captionBackgroundColor,
      outlineColor: value.captionOutlineColor,
      outlineWidth: value.captionOutlineWidth,
      textSize: value.captionTextSize,
      position: value.captionPosition,
    );

SettingsPreferences projectCaptionSettings(
  SettingsPreferences global,
  SavedCaptionSettings? saved,
) {
  if (saved == null) return global;
  return global.copyWith(
    preferredCaptionMode:
        PreferredCaptionMode.values
            .where((v) => v.name == saved.mode)
            .firstOrNull ??
        PreferredCaptionMode.automatic,
    preferredCaptionLanguage: saved.language,
    captionTextColor: saved.textColor,
    captionBackgroundColor: saved.backgroundColor,
    captionOutlineColor: saved.outlineColor,
    captionOutlineWidth: saved.outlineWidth,
    captionTextSize: saved.textSize,
    captionPosition: saved.position,
  );
}

SettingsPreferences effectiveCaptionSettings(
  SettingsPreferences global,
  SeriesPlaybackPreferences series,
) => projectCaptionSettings(
  global,
  series.captionScope == CaptionPreferenceScope.series
      ? series.captionSettings
      : null,
);

/// Change the active scope without editing the app-wide defaults or unrelated
/// series playback settings. The stored series style stays dormant.
SeriesPlaybackPreferences useGlobalCaptionDefaults(
  SeriesPlaybackPreferences series,
) => series.copyWith(
  captionScope: CaptionPreferenceScope.global,
  subtitlePreferenceSet: false,
);

/// Remember a language/role/Off choice, never a file-specific native track ID.
SeriesPlaybackPreferences rememberSeriesCaptionSelection({
  required SeriesPlaybackPreferences series,
  required SettingsPreferences appearance,
  required bool enabled,
  required String language,
  CaptionTrackPreference? trackPreference,
}) {
  final preferredLanguage = language.isEmpty
      ? appearance.preferredCaptionLanguage
      : language;
  return series.copyWith(
    captionScope: CaptionPreferenceScope.series,
    subtitlePreferenceSet: true,
    subtitleEnabled: enabled,
    subtitleLanguage: preferredLanguage,
    subtitleTrackPreference: trackPreference,
    captionSettings: captureCaptionSettings(
      appearance.copyWith(
        preferredCaptionMode: enabled
            ? PreferredCaptionMode.enabled
            : PreferredCaptionMode.disabled,
        preferredCaptionLanguage: preferredLanguage,
      ),
    ),
  );
}
