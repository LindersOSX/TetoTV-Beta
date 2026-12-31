/// App-owned messages only. Never presents provider exception text, URLs, or transport state.
class MangaChapterAccessException extends StateError {
  MangaChapterAccessException.verification()
    : super(
        'This source requires website verification. Try another source or a saved download.',
      );
  MangaChapterAccessException.browser()
    : super(
        'This source needs Android 9 or newer and an up-to-date System WebView. Update if available or choose another source.',
      );
  MangaChapterAccessException.pages()
    : super(
        'This source did not provide readable pages. Retry this chapter or choose another source.',
      );
  MangaChapterAccessException.timeout()
    : super(
        'This source took too long to open the chapter. Check your connection and retry.',
      );
}
