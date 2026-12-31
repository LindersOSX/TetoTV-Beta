/// A portable track role, not an episode-local track number or source URL.
enum CaptionTrackPreference { automatic, full, signsAndSongs, hearingImpaired }

CaptionTrackPreference decodeCaptionTrackPreference(Object? value) =>
    CaptionTrackPreference.values
        .where((preference) => preference.name == value)
        .firstOrNull ??
    CaptionTrackPreference.automatic;

CaptionTrackPreference captionTrackPreferenceForTitle(String? title) {
  final label = (title ?? '').toLowerCase();
  // A full track can explicitly say that it also includes signs and songs.
  if (RegExp(r'\bfull\b').hasMatch(label)) {
    return CaptionTrackPreference.full;
  }
  if (RegExp(r'\b(signs?|songs?|forced)\b|\bs\s*[&+]\s*s\b').hasMatch(label)) {
    return CaptionTrackPreference.signsAndSongs;
  }
  if (RegExp(
    r'\b(sdh|cc|hearing[ -]impaired|closed captions?)\b',
  ).hasMatch(label)) {
    return CaptionTrackPreference.hearingImpaired;
  }
  return CaptionTrackPreference.full;
}
