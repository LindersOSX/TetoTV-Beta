/// Advisory catalog information, never proof that every title has these tracks.
/// Interface/source locale is intentionally unrelated to this value.
enum SourceAudioSupport { notReported, sub, dub, both }

enum SourceAudioFilter {
  all,
  sub,
  dub,
  both,
  notReported;

  bool matches(SourceAudioSupport support) => switch (this) {
    all => true,
    sub =>
      support == SourceAudioSupport.sub || support == SourceAudioSupport.both,
    dub =>
      support == SourceAudioSupport.dub || support == SourceAudioSupport.both,
    both => support == SourceAudioSupport.both,
    notReported => support == SourceAudioSupport.notReported,
  };
}

SourceAudioSupport mergeSourceAudioSupport(
  Iterable<SourceAudioSupport> values,
) {
  var sub = false;
  var dub = false;
  for (final value in values) {
    sub |= value == SourceAudioSupport.sub || value == SourceAudioSupport.both;
    dub |= value == SourceAudioSupport.dub || value == SourceAudioSupport.both;
  }
  return sub && dub
      ? SourceAudioSupport.both
      : sub
      ? SourceAudioSupport.sub
      : dub
      ? SourceAudioSupport.dub
      : SourceAudioSupport.notReported;
}

/// Read only explicit, bounded Sub/Dub declarations. Never inspect generic
/// language, subtitle languages, descriptions, URLs, or unapproved executables.
SourceAudioSupport sourceAudioSupportFromMetadata(Object? value) {
  SourceAudioSupport read(Object? raw, int depth) {
    if (depth > 3) return SourceAudioSupport.notReported;
    if (raw is String) return _audioLabel(raw, named: false);
    if (raw is List) {
      return mergeSourceAudioSupport(
        raw.take(32).map((item) => read(item, depth + 1)),
      );
    }
    if (raw is! Map) return SourceAudioSupport.notReported;
    final results = <SourceAudioSupport>[];
    var count = 0;
    for (final entry in raw.entries) {
      if (++count > 64) break;
      if (entry.key is! String || (entry.key as String).length > 64) continue;
      final key = (entry.key as String).toLowerCase().replaceAll(
        RegExp('[^a-z]'),
        '',
      );
      if (const {
        'audiosupport',
        'audiocapability',
        'audiocapabilities',
        'audiomode',
        'subordub',
        'supportedaudio',
        'audiotypes',
        'capabilities',
        'audio',
      }.contains(key)) {
        results.add(read(entry.value, depth + 1));
      }
      if (!const {
        'supportssub',
        'hassub',
        'subbed',
        'supportsdub',
        'hasdub',
        'dubbed',
        'supportssubanddub',
      }.contains(key)) {
        continue;
      }
      final enabled =
          entry.value == true ||
          entry.value == 1 ||
          (entry.value is String &&
              (entry.value as String).length <= 8 &&
              const {
                'true',
                'yes',
                '1',
              }.contains((entry.value as String).toLowerCase().trim()));
      if (!enabled) continue;
      if (const {'supportssub', 'hassub', 'subbed'}.contains(key)) {
        results.add(SourceAudioSupport.sub);
      }
      if (const {'supportsdub', 'hasdub', 'dubbed'}.contains(key)) {
        results.add(SourceAudioSupport.dub);
      }
      if (key == 'supportssubanddub') results.add(SourceAudioSupport.both);
    }
    return mergeSourceAudioSupport(results);
  }

  return read(value, 0);
}

/// A source may explicitly advertise "(Sub)", "[Dub]", or a separated mode
/// in its title. Partial brand names and negative/free-form claims do not count.
SourceAudioSupport sourceAudioSupportFromName(String name) =>
    _audioLabel(name, named: true);

/// Recognize clear author declarations without executing provider code. A
/// language, subtitle list, URL, vague mention, negative or future claim does
/// not establish audio support. These remain advisory, not per-title promises.
SourceAudioSupport sourceAudioSupportFromDescription(String description) {
  if (description.length > 2048) return SourceAudioSupport.notReported;
  final text = description.toLowerCase().replaceAll(
    RegExp(r'https?://\S+'),
    '',
  );
  if (RegExp(
    r'\b(no|not|without|unsupported|neither|planned|upcoming|soon|request|todo)\b',
  ).hasMatch(text)) {
    return SourceAudioSupport.notReported;
  }
  const sub = r'(?:subs?|subbed|subtitled|softsub|hardsub)';
  const dub = r'(?:dubs?|dubbed)';
  const join = r'\s*(?:[/&+]|and|,|or)\s*';
  if (RegExp('\\b$sub$join$dub\\b|\\b$dub$join$sub\\b').hasMatch(text)) {
    return SourceAudioSupport.both;
  }
  final modes = <SourceAudioSupport>[];
  const content = r'(?:anime|animes|episodes?|streams?|content|versions?)';
  if (RegExp(
    r'\b(?:subbed|subtitled|softsub|hardsub)\s+' + content + r'\b',
  ).hasMatch(text)) {
    modes.add(SourceAudioSupport.sub);
  }
  if (RegExp('\\b$dub\\s+$content\\b|\\b$content\\s+$dub\\b').hasMatch(text)) {
    modes.add(SourceAudioSupport.dub);
  }
  return mergeSourceAudioSupport(modes);
}

SourceAudioSupport _audioLabel(String raw, {required bool named}) {
  if (raw.length > 256) return SourceAudioSupport.notReported;
  final text = raw.toLowerCase().trim();
  if (named && text.contains('://')) return SourceAudioSupport.notReported;
  if (RegExp(r'\b(no|not|without|unsupported|neither)\b').hasMatch(text)) {
    return SourceAudioSupport.notReported;
  }
  if (!named &&
      const {
        'both',
        'subanddub',
        'sub_and_dub',
        'subdub',
        'sub/dub',
      }.contains(text)) {
    return SourceAudioSupport.both;
  }
  final words = RegExp(
    r'\b(sub|subbed|subtitled|dub|dubbed)\b',
  ).allMatches(text).map((match) => match.group(1)!).toSet();
  return mergeSourceAudioSupport([
    if (words.any((word) => word.startsWith('sub'))) SourceAudioSupport.sub,
    if (words.any((word) => word.startsWith('dub'))) SourceAudioSupport.dub,
  ]);
}
