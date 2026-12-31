import 'package:anime_tv/core/preferences/title_language_preference.dart';

/// Public, display-only metadata. This is deliberately not a playback or
/// tracking identity and cannot grant episode navigation or tracker writes.
class PlaybackPresencePresentation {
  const PlaybackPresencePresentation({
    required this.title,
    this.titleEnglish,
    this.titleRomaji,
    this.episode,
    this.artworkUrl,
  });

  final String title;
  final String? titleEnglish;
  final String? titleRomaji;

  /// Only supplied by an exact episode match or verified episode crosswalk.
  /// A title-only poster lookup must leave this null, not claim Episode 1.
  final int? episode;
  final String? artworkUrl;

  String? displayTitle(TitleLanguagePreference preference) {
    final titles = preference == TitleLanguagePreference.english
        ? [titleEnglish, titleRomaji, title]
        : [titleRomaji, titleEnglish, title];
    for (final value in titles) {
      final safe = safePlaybackPresenceTitle(value);
      if (safe != null) return safe;
    }
    return null;
  }
}

String? safePlaybackPresenceTitle(String? value) {
  final title = value?.trim();
  if (title == null ||
      title.isEmpty ||
      title.length > 1000 ||
      RegExp(
        r'[\x00-\x1f\x7f]|[a-z][a-z0-9+.-]*://',
        caseSensitive: false,
      ).hasMatch(value!)) {
    return null;
  }
  return title;
}
