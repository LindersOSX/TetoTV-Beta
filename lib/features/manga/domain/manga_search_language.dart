/// Search eligibility only. Never changes installed sources or saved books.
/// An unspecified/multilingual label is not evidence of a matching translation;
/// multilingual APKs expose their individual language sources separately.
bool mangaSearchLanguageMatches(String sourceLanguage, String appLanguage) {
  String primary(String value) {
    final base = value
        .trim()
        .toLowerCase()
        .replaceAll('_', '-')
        .split('-')
        .first;
    return switch (base) {
      'eng' => 'en',
      'spa' => 'es',
      'por' => 'pt',
      'fra' || 'fre' => 'fr',
      'hin' => 'hi',
      'deu' || 'ger' => 'de',
      _ => base,
    };
  }

  final source = primary(sourceLanguage);
  final selected = primary(appLanguage);
  return RegExp(r'^[a-z]{2,3}$').hasMatch(source) &&
      !const {'all', 'mul', 'und'}.contains(source) &&
      source == selected;
}
