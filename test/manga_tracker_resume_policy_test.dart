import 'package:anime_tv/features/manga/application/manga_tracker_resume_policy.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:flutter_test/flutter_test.dart';

MangaExtensionChapter chapter(String number, {String? id}) =>
    MangaExtensionChapter(
      id: id ?? number,
      title: number,
      chapter: number,
      index: 0,
    );
void main() {
  test('tracker resume picks next chapter independent of source sort', () {
    final chapters = [chapter('3'), chapter('2'), chapter('1')];
    expect(selectMangaTrackerResumeChapter(chapters, 1)?.id, '2');
    expect(selectMangaTrackerResumeChapter(chapters, 0)?.id, '1');
    expect(selectMangaTrackerResumeChapter(chapters, 3), isNull);
  });
  test(
    'duplicates, gaps, volume restarts and fractional chapters require a choice',
    () {
      for (final chapters in [
        [chapter('1'), chapter('2'), chapter('2', id: 'another-scanlator')],
        [chapter('1'), chapter('3')],
        [chapter('10'), chapter('11')],
        [chapter('1'), chapter('1.5'), chapter('2')],
      ]) {
        expect(selectMangaTrackerResumeChapter(chapters, 1), isNull);
      }
    },
  );
}
