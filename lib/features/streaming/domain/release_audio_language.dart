import 'package:anime_tv/core/preferences/caption_language.dart';

/// Audio metadata only. A subtitle-language list is not evidence of an audio
/// track. Unlabelled dual/multi audio deliberately remains unknown.
List<String> releaseAudioLanguagesFromLabel(String label) {
  var value = label.substring(0, label.length.clamp(0, 8192)).toLowerCase();
  value = value.replaceAll(
    RegExp(
      r'\[[^\]\r\n]*(?:sub(?:titles?|bed|titled|s)?|captions?)[^\]\r\n]*\]|\([^\)\r\n]*(?:sub(?:titles?|bed|titled|s)?|captions?)[^\)\r\n]*\)',
    ),
    ' ',
  );
  final tokens = <String>{};
  for (var line in value.split(RegExp(r'[\r\n•|]+'))) {
    if (RegExp(
          r'\b(?:sub(?:titles?|bed|titled|s)?|captions?)\b',
        ).hasMatch(line) &&
        !RegExp(r'\b(?:audio|dub|dubbed)\b').hasMatch(line)) {
      continue;
    }
    // Remove language-before-subtitle clauses in mixed audio/subtitle lines.
    line = line
        .replaceAll(
          RegExp(
            r'\b[a-záéíóúñçã]+\s+(?:sub(?:titles?|bed|titled|s)?|captions?)\b',
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b(?:sub(?:titles?|bed|titled|s)?|captions?)\s*:[^;]*'),
          ' ',
        );
    for (final option in preferredCaptionLanguageOptions) {
      final aliases = {
        option.code,
        ...option.aliases.where((alias) => alias.length > 2),
        if (option.code == 'spa') ...[
          'esp',
          'español',
          'espanol',
          'castellano',
          'latino',
          'latam',
        ],
        if (option.code == 'fra') 'français',
        if (option.code == 'por') ...['português', 'portugues', 'pt-br'],
        if (option.code == 'ita') 'italiano',
      };
      final aliasPattern = aliases.map(RegExp.escape).join('|');
      if (RegExp(
        '(?:^|[^a-z])(?:$aliasPattern)'
        r'(?=$|[^a-z])',
      ).hasMatch(line)) {
        tokens.add(option.code);
      }
      // Two-letter codes need an explicit audio field or bracket, not a word
      // in the show's name ("It", "No", "Hi", and so on).
      for (final alias in option.aliases.where((alias) => alias.length == 2)) {
        if (RegExp(
          '(?:audio\\s*[:=]\\s*|\\[)${RegExp.escape(alias)}(?:\\]|\\b)',
        ).hasMatch(line)) {
          tokens.add(option.code);
        }
      }
    }
    for (final entry in const {
      'spa': ['🇪🇸', '🇲🇽', '🇦🇷'],
      'eng': ['🇬🇧', '🇺🇸'],
      'jpn': ['🇯🇵'],
      'por': ['🇵🇹', '🇧🇷'],
      'fra': ['🇫🇷'],
      'deu': ['🇩🇪'],
      'ita': ['🇮🇹'],
      'hin': ['🇮🇳'],
    }.entries) {
      if (entry.value.any(line.contains)) tokens.add(entry.key);
    }
  }
  return tokens.toList(growable: false);
}
