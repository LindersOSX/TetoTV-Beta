import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';

/// Trackers count completed whole chapters, not scanlator variants or volumes.
/// Direct resume is safe only for one contiguous, unambiguous numbered run.
MangaExtensionChapter? selectMangaTrackerResumeChapter(
  Iterable<MangaExtensionChapter> chapters,
  int completed,
) {
  if (completed < 0 || completed > 100000) return null;
  final numbered = chapters
      .where((chapter) => chapter.chapterNumber != null)
      .toList();
  if (numbered.isEmpty ||
      numbered.any(
        (chapter) =>
            chapter.chapterNumber != chapter.chapterNumber!.truncateToDouble(),
      )) {
    return null;
  }
  numbered.sort((a, b) => a.chapterNumber!.compareTo(b.chapterNumber!));
  for (var index = 0; index < numbered.length; index++) {
    if (numbered[index].chapterNumber != index + 1) return null;
  }
  return completed < numbered.length ? numbered[completed] : null;
}
