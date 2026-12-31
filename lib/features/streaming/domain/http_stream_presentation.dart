/// Provider decoration is presentation, never evidence of an audio language.
/// Call this only after audio metadata (including language flags) is parsed.
String cleanHttpStreamText(String value) => String.fromCharCodes(
  value.runes.where(
    (rune) =>
        !(rune >= 0x1F000 && rune <= 0x1FAFF) &&
        !(rune >= 0x23E9 && rune <= 0x23F3) &&
        !(rune >= 0x2600 &&
            rune <= 0x27BF &&
            rune != 0x2605 &&
            rune != 0x2606) &&
        !const {
          0x200D,
          0xFE0E,
          0xFE0F,
          0x20E3,
          0x231A,
          0x231B,
          0x2B50,
          0x2B55,
          0x00A9,
          0x00AE,
          0x203C,
          0x2049,
          0x2122,
          0x2139,
          0x2328,
          0x23CF,
          0x23F8,
          0x23F9,
          0x23FA,
          0x25AA,
          0x25AB,
          0x25B6,
          0x25C0,
          0x25FB,
          0x25FC,
          0x25FD,
          0x25FE,
          0x2B05,
          0x2B06,
          0x2B07,
          0x2B1B,
          0x2B1C,
          0x3030,
          0x303D,
          0x3297,
          0x3299,
        }.contains(rune),
  ),
).replaceAll(RegExp(r'[ \t]+'), ' ').trim();

({String title, String? provider, String? detail}) httpStreamPresentation({
  required String name,
  required String description,
  required String alternateTitle,
  required String provider,
  required String fallback,
}) {
  final text = cleanHttpStreamText('$description\n$alternateTitle\n$name');
  final parts = text
      .split(RegExp(r'[\r\n•·|]+'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final metadata = RegExp(
    r'^(?:(?:source|subtitles?|captions?|audio|quality|size|codec|format|bitrate)\s*:|(?:\d{3,4}p|4k|hls|dash|mkv|mp4|h\.?26[45]|hevc|av1|sub|dub|dual audio)$|~?\d+(?:\.\d+)?\s*(?:mbps|kbps|[kmgt]i?b)\b)',
    caseSensitive: false,
  );
  final title = parts.where((part) {
    return !metadata.hasMatch(part) &&
        !part.toLowerCase().startsWith(provider.toLowerCase());
  }).firstOrNull;
  final source = RegExp(
    r'\bSource:\s*([^\r\n•·|]+)',
    caseSensitive: false,
  ).firstMatch(text)?.group(1)?.trim();
  final details = <String>{
    for (final pattern in [
      r'\b(?:H\.?26[45]|HEVC|AV1|VP9)\b',
      r'\b(?:HLS|MKV|MP4)\b',
      r'\b\d+(?:\.\d+)?\s*(?:[KMGT]i?B)\b',
      r'~?\d+(?:\.\d+)?\s*(?:Mbps|Kbps)\b',
    ])
      ?RegExp(pattern, caseSensitive: false).firstMatch(text)?.group(0),
  };
  var display = title ?? cleanHttpStreamText(fallback);
  final episode = parts
      .where(
        (part) => RegExp(
          r'^(?:S\d+E\d+|Episode\s+\d+)$',
          caseSensitive: false,
        ).hasMatch(part),
      )
      .firstOrNull;
  if (title != null &&
      episode != null &&
      !RegExp(
        r'\b(?:S\d+E\d+|Episode\s+\d+)\b',
        caseSensitive: false,
      ).hasMatch(display)) {
    display = '$display • $episode';
  }
  return (
    title: display.substring(0, display.length.clamp(0, 220)),
    provider: source == null || source.isEmpty ? null : '$provider • $source',
    detail: details.isEmpty ? null : details.join(' • '),
  );
}
