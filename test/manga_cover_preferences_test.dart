import 'package:anime_tv/features/manga/application/manga_cover_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'cover selection survives a new store, is profile/language/edition scoped and can reset',
    () async {
      const storage = FlutterSecureStorage();
      final first = MangaCoverPreferenceStore(storage);
      final identity = mangaCoverIdentity(
        'Steins;Gate',
        language: 'en',
        year: 2011,
      );
      final cover = Uri.parse(
        'https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/47517.jpg',
      );
      await first.write('owner-a', identity, cover);
      final restored = MangaCoverPreferenceStore(storage);
      expect(await restored.read('owner-a', identity), cover);
      expect(await restored.read('owner-b', identity), isNull);
      expect(
        await restored.read(
          'owner-a',
          mangaCoverIdentity('Steins;Gate', language: 'es', year: 2011),
        ),
        isNull,
      );
      expect(
        await restored.read(
          'owner-a',
          mangaCoverIdentity('Steins;Gate 0', language: 'en', year: 2011),
        ),
        isNull,
      );
      final keys = (await storage.readAll()).keys;
      expect(keys.single, startsWith('manga_cover_choice_v1_'));
      expect(keys.single, isNot(contains('Steins')));
      expect(keys.single, isNot(contains('owner-a')));
      await restored.write('owner-a', identity, null);
      expect(await first.read('owner-a', identity), isNull);
    },
  );
  test('cover choices reject capabilities, credentials and other hosts', () async {
    final store = MangaCoverPreferenceStore(const FlutterSecureStorage());
    for (final uri in [
      'http://s4.anilist.co/file/anilistcdn/media/manga/cover/1.jpg',
      'https://s4.anilist.co/file/anilistcdn/media/manga/cover/1.jpg?token=private',
      'https://user:private@s4.anilist.co/file/anilistcdn/media/manga/cover/1.jpg',
      'https://127.0.0.1/cover.jpg',
      'https://s4.anilist.co/file/anilistcdn/media/anime/cover/1.jpg',
    ]) {
      expect(
        () => store.write('owner', 'title', Uri.parse(uri)),
        throwsFormatException,
      );
    }
    expect(await store.read('owner', 'title'), isNull);
  });
}
