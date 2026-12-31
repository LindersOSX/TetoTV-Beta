import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/catalogs/library_strings.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/manga/application/manga_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_privacy_details_dialog.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'compact source controls and repository mismatch guidance are translated',
    () {
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final ui = TetoLocalizations(AppLanguage.fromCode(code));
        for (final source in [
          'Show source controls',
          'Show source details',
          'Source details',
          'Source health',
          'Not tested',
          'No problems found in the last test.',
          'Run a test to check this source.',
          'Anime and manga use different repository URLs.',
          'This catalog contains anime extensions, so it was added to Web Streams. Manga needs a manga repository.',
          'This catalog contains manga extensions, so it was added to Manga.',
          'No manga repositories enabled. Add a manga repository with Add manually, or enable one in Repositories.',
        ]) {
          expect(ui.text(source), isNot(source), reason: '$code: $source');
        }
        expect(
          ui.text('{score} out of 100', {'score': 65}),
          allOf(contains('65'), isNot(contains('{'))),
        );
      }
    },
  );
  test(
    'streaming-first setup and full privacy details translate with placeholders',
    () {
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final ui = TetoLocalizations(AppLanguage.fromCode(code));
        for (final source in [
          'Add manually',
          'API key',
          'Access token',
          'Refresh token',
          'Expiry time (UTC)',
          'For Kitsu, enter your access token, refresh token, and expiry time. QR sign-in is still available.',
          'Enter a refresh token and a valid future expiry time in UTC.',
          'Enter access token',
          'Enter a valid API key or access token.',
          'Enter an access token from your tracking account. Do not enter your password. QR sign-in is still available.',
          'Enter the API key from your debrid account. It is checked before being saved securely on this device.',
          'Could not verify this credential. Check it and try again, or connect by QR.',
          'Your sources, organized in one place.',
          'Add sources',
          'No torrent manifests yet. Your existing debrid library is still available in Downloads.',
          'Show information is temporarily unavailable. Check your connection and try again shortly.',
          'Update watch status and episode progress when playback starts.',
          'Update watch status and episode progress after 75% watched (default).',
          'Your debrid library',
          'Watch existing debrid files in Downloads → Debrid. No torrent manifests are needed for your library.',
          'Sources help find new streams. Your debrid library works without them.',
          'Checking connection…',
          'Account verified. Your debrid library is ready.',
          'Could not verify this account. Retry the check or reconnect your provider.',
          'Check connection',
          'Retry connection',
          'Add with phone',
          'Privacy details',
          'Optional error reports start enabled on new installs. They exclude accounts, viewing history, device IDs, and source URLs.',
          'Optional activity count. No account or viewing details are shared; paused or loading MPV players can count as watching.',
          setupCrashReportingDetails,
          setupBetaCountDetails,
        ]) {
          expect(ui.text(source), isNot(source), reason: '$code: $source');
        }
        expect(
          ui.text('Reconnect {provider}', {'provider': 'TorBox'}),
          contains('TorBox'),
        );
        expect(
          ui.text(
            'Tracking updates: {timing}. Change this anytime in Settings.',
            {'timing': 'FIXTURE'},
          ),
          contains('FIXTURE'),
        );
        expect(
          ui.text('Repositories: {repositories} · Manifests: {manifests}', {
            'repositories': '2',
            'manifests': '3',
          }),
          allOf(contains('2'), contains('3'), isNot(contains('{'))),
        );
      }
    },
  );
  test(
    'setup customization guide is translated in every supported language',
    () {
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final ui = TetoLocalizations(AppLanguage.fromCode(code));
        for (final source in [
          'Make TetoTV yours',
          'Customize anytime in Settings. No need to decide now.',
          'Home layout, poster sizes, and navigation.',
          'Colors, accents, and the app’s look.',
          'Subtitle size, style, and background.',
        ]) {
          expect(ui.text(source), isNot(source), reason: '$code: $source');
        }
        final section = ui.text('Theme & display');
        expect(
          ui.text('Settings → {section}', {'section': section}),
          contains(section),
        );
        expect(
          ui.text('Settings → {section}', {'section': section}),
          isNot(contains('{section}')),
        );
      }
    },
  );

  test('temporary bridge and renumbered notices are translated', () {
    for (final version in ['2.0.80+410060', '1.0.81+410061']) {
      final source = appVersionNumberingNotice(version)!;
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final translated = TetoLocalizations(
          AppLanguage.fromCode(code),
        ).text(source);
        expect(translated, isNot(source), reason: '$version: $code');
        expect(translated, contains('1.x.x'));
      }
    }
  });
  Set<String> slots(String text) => RegExp(
    r'\{([A-Za-z][A-Za-z0-9_]*)\}',
  ).allMatches(text).map((match) => match[1]!).toSet();

  test('version notices name 1.0.80 in every supported translation', () {
    for (final version in ['2.0.79+410056', '1.0.80+410057']) {
      final source = appVersionNumberingNotice(version)!;
      for (final code in ['en', 'es', 'pt', 'fr', 'hi', 'de']) {
        final translated = TetoLocalizations(
          AppLanguage.fromCode(code),
        ).text(source);
        expect(translated, contains('1.0.80 Beta'), reason: '$version: $code');
        expect(
          translated,
          isNot(contains('1.0.78')),
          reason: '$version: $code',
        );
        if (code != 'en') expect(translated, isNot(source), reason: code);
      }
    }
  });

  test(
    'all library catalog messages have complete locale and placeholder coverage',
    () {
      final keys = libraryTranslations['es']!.keys.toSet();
      expect(keys.length, greaterThan(500));
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final messages = libraryTranslations[code]!;
        expect(messages.keys.toSet(), keys, reason: code);
        for (final entry in messages.entries) {
          expect(entry.value.trim(), isNotEmpty, reason: '$code: ${entry.key}');
          expect(
            slots(entry.value),
            slots(entry.key),
            reason: '$code: ${entry.key}',
          );
        }
      }
    },
  );

  test(
    'translated UI preserves provider names, codes, usernames and media titles',
    () {
      final ui = TetoLocalizations(AppLanguage.fromCode('es'));
      expect(
        ui.text('Connect {value1}', {'value1': 'TorBox'}),
        'Conectar TorBox',
      );
      expect(
        ui.text('TorBox one-time pairing code {value1}', {'value1': '483414'}),
        contains('483414'),
      );
      expect(
        ui.text('{value1} moved to {value2}.', {
          'value1': 'The Title {value2}',
          'value2': ui.text('Watching'),
        }),
        contains('The Title {value2}'),
      );
      expect(
        ui.text('{value1} • Episode {value2}', {
          'value1': 'Steins;Gate',
          'value2': 6,
        }),
        contains('Steins;Gate'),
      );
      expect(
        ui.text('A custom provider response'),
        'A custom provider response',
      );
    },
  );

  test(
    'reader and tracking enum labels localize without changing stored values',
    () {
      final labels = [
        ...MangaReadingMode.values.map((value) => value.displayName),
        ...MangaReadingDirection.values.map((value) => value.displayName),
        ...MangaSpreadMode.values.map((value) => value.displayName),
        ...MangaPageFit.values.map((value) => value.displayName),
        ...MangaReaderBackground.values.map((value) => value.displayName),
        ...MangaTapZoneLayout.values.map((value) => value.displayName),
        ...TrackingListStatus.values.map((value) => value.displayName),
        ...MyListSort.values.map((value) => value.displayName),
      ];
      final ui = TetoLocalizations(AppLanguage.fromCode('hi'));
      for (final label in labels) {
        expect(ui.text(label), isNot(label), reason: label);
      }
      expect(MangaReadingMode.paged.name, 'paged');
      expect(TrackingListStatus.planToWatch.name, 'planToWatch');
    },
  );

  test(
    'pairing recoverable errors and provider safety disclosures are translated',
    () {
      for (final code in ['es', 'pt', 'fr', 'hi', 'de']) {
        final ui = TetoLocalizations(AppLanguage.fromCode(code));
        for (final source in [
          'TorBox is temporarily unreachable. TetoTV will keep retrying this code.',
          'This page could not be decoded safely.',
          'The one-time Discord code expired. Create a new code.',
          'Manga repositories are always user-added, and installing an extension is a separate confirmation. TetoTV bundles, prefills, and recommends no source. Only use sources you trust and are authorized to access.',
        ]) {
          expect(ui.text(source), isNot(source), reason: '$code: $source');
        }
      }
    },
  );
}
