import 'package:anime_tv/features/downloads/domain/download_library_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty queries keep all library entries', () {
    expect(DownloadLibrarySearch('   ').matches(['A show']), isTrue);
    expect(DownloadLibrarySearch('').matches([]), isTrue);
  });

  test('ignores case and filename separators; every query term must match', () {
    final search = DownloadLibrarySearch('CHAINSAW man 1080p');
    expect(search.matches(['[Group] Chainsaw.Man-S01', '1080P']), isTrue);
    expect(search.matches(['Chainsaw Man', '720P']), isFalse);
    expect(
      DownloadLibrarySearch('torbox dan').matches(['DAN.DA.DAN', 'TorBox']),
      isTrue,
    );
  });

  test('preserves international titles and literal user input', () {
    expect(DownloadLibrarySearch('進撃').matches(['進撃の巨人']), isTrue);
    expect(DownloadLibrarySearch('.*').matches(['Any title']), isFalse);
    expect(
      DownloadLibrarySearch('title(').matches(['Title (Season 1)']),
      isTrue,
    );
  });
}
