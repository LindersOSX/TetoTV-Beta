import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';

/// Deliberately conservative: punctuation, edition/subtitle and language stay
/// part of the identity. Synonyms alone never merge two different publications.
class MangaSearchGroup {
  MangaSearchGroup(this.key, Iterable<MangaExtensionTitle> titles)
    : titles = List.unmodifiable(titles);
  final String key;
  final List<MangaExtensionTitle> titles;
  MangaExtensionTitle get representative => titles.firstWhere(
    (title) => title.image != null || title.imageResource != null,
    orElse: () => titles.first,
  );
}

List<MangaSearchGroup> groupMangaSearchResults(
  Iterable<MangaExtensionTitle> results,
) {
  final all = results.toList(growable: false);
  String identity(MangaExtensionTitle title) =>
      '${title.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}\n${title.language.trim().toLowerCase()}';
  final years = <String, Set<int>>{};
  for (final title in all) {
    if (title.year != null) {
      years.putIfAbsent(identity(title), () => {}).add(title.year!);
    }
  }
  final buckets = <String, List<List<MangaExtensionTitle>>>{};
  for (final title in all) {
    final name = title.title.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final language = title.language.trim().toLowerCase();
    // Unknown language is not evidence that two translations are the same.
    final unknownLanguage = const {
      'unknown',
      '',
      'all',
      'multi',
    }.contains(language);
    final conflictingYears = (years[identity(title)]?.length ?? 0) > 1;
    final key =
        '$name\n$language${unknownLanguage || conflictingYears && title.year == null
            ? '\n${title.providerId}\n${title.id}'
            : conflictingYears
            ? '\n${title.year}'
            : ''}';
    final partitions = buckets.putIfAbsent(key, () => []);
    final group = partitions
        .where(
          (items) =>
              !items.any((item) => item.providerId == title.providerId) &&
              !items.any(
                (item) =>
                    item.year != null &&
                    title.year != null &&
                    item.year != title.year,
              ),
        )
        .firstOrNull;
    if (group == null) {
      partitions.add([title]);
    } else {
      group.add(title);
    }
  }
  return [
    for (final bucket in buckets.entries)
      for (var index = 0; index < bucket.value.length; index++)
        MangaSearchGroup('${bucket.key}\n$index', bucket.value[index]),
  ];
}

enum MangaSearchSourceStatus {
  queued,
  searching,
  matches,
  noMatches,
  accessBlocked,
  unavailable;

  String get label => switch (this) {
    queued => 'Waiting',
    searching => 'Searching',
    matches => 'Matches found',
    noMatches => 'No matches',
    accessBlocked => 'Access blocked',
    unavailable => 'Source unavailable',
  };
}
