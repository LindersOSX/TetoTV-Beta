import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/domain/manga_search_language.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in AppLanguage.values) {
    test('matches ${language.code} and its ISO media-language alias', () {
      expect(mangaSearchLanguageMatches(language.code, language.code), isTrue);
      expect(
        mangaSearchLanguageMatches(language.mediaLanguage, language.code),
        isTrue,
      );
      for (final other in AppLanguage.values.where(
        (value) => value != language,
      )) {
        expect(mangaSearchLanguageMatches(other.code, language.code), isFalse);
      }
    });
  }

  test('regional variants match the interface primary language', () {
    for (final (source, selected) in [
      (' EN_us ', 'en'),
      ('en-GB', 'en-US'),
      ('es-419', 'es'),
      ('pt-BR', 'pt'),
      ('pt_PT', 'pt'),
      ('fre', 'fr'),
      ('ger', 'de'),
    ]) {
      expect(
        mangaSearchLanguageMatches(source, selected),
        isTrue,
        reason: source,
      );
    }
  });

  test('unknown and generic multilingual labels never imply a translation', () {
    for (final source in [
      '',
      'all',
      'ALL',
      'multi',
      'unknown',
      'und',
      'mul',
      '*',
      'en,fr',
      'English',
    ]) {
      expect(mangaSearchLanguageMatches(source, 'en'), isFalse, reason: source);
    }
    expect(mangaSearchLanguageMatches('unknown', 'unknown'), isFalse);
    expect(mangaSearchLanguageMatches('all', 'all'), isFalse);
  });

  test(
    'Seanime search eligibility uses content locale, not script language',
    () {
      InstalledStreamingAddon addon(
        String id,
        String locale, {
        bool enabled = true,
      }) => InstalledStreamingAddon(
        manifest: MarketplaceAddon(
          id: id,
          name: id,
          description: '',
          author: 'Fixture',
          manifestUri: Uri.parse('https://example.test/$id.json'),
          repositoryUrl: 'https://example.test/repo.json',
          language: 'javascript',
          type: 'manga-provider',
          locale: locale,
        ),
        payload: 'class Provider {}',
        enabled: enabled,
        installedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final state = MangaExtensionState(
        providers: [
          addon('english.one', 'en'),
          addon('english.two', 'en-US'),
          addon('french', 'fr'),
          addon('unspecified', ''),
          addon('disabled.english', 'en', enabled: false),
        ],
      );
      expect(state.searchSources.map((source) => source.id), [
        'english.one',
        'english.two',
      ]);
      expect(
        state
            .copyWith(searchLanguage: AppLanguage.french)
            .searchSources
            .single
            .id,
        'french',
      );
      expect(
        state.enabledSources,
        hasLength(4),
        reason: 'The installed inventory is not changed',
      );
    },
  );

  test('language guidance is translated with placeholder parity', () {
    for (final language in AppLanguage.values.where(
      (value) => value != AppLanguage.english,
    )) {
      final localizations = TetoLocalizations(language);
      for (final key in [
        'Searching sources in {language}',
        'No manga sources for your app language',
        'No enabled manga sources match your app language. Add a matching source in Manage sources or change App language in Settings.',
      ]) {
        final translated = localizations.text(key);
        expect(translated, isNot(key), reason: '${language.code}: $key');
        expect(
          RegExp(r'\{[^}]+\}').allMatches(translated).map((match) => match[0]),
          RegExp(r'\{[^}]+\}').allMatches(key).map((match) => match[0]),
        );
      }
    }
  });
}
