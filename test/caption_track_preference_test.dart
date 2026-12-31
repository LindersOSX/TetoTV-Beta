import 'dart:convert';

import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/player/presentation/player_caption_picker.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/domain/scoped_caption_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('recognizes portable roles from common caption labels', () {
    for (final label in [
      'English (Signs & Songs)',
      'Signs/Songs',
      'Signs and Songs',
      'English Forced',
      'S&S',
      'English [Signs]',
    ]) {
      expect(
        captionTrackPreferenceForTitle(label),
        CaptionTrackPreference.signsAndSongs,
        reason: label,
      );
    }
    for (final label in [
      'English CC',
      'English [SDH]',
      'Closed Captions',
      'English hearing-impaired',
    ]) {
      expect(
        captionTrackPreferenceForTitle(label),
        CaptionTrackPreference.hearingImpaired,
        reason: label,
      );
    }
    for (final label in [
      null,
      'English',
      'Full subtitles',
      'Full subtitles including signs and songs',
      'Assignation',
    ]) {
      expect(
        captionTrackPreferenceForTitle(label),
        CaptionTrackPreference.full,
        reason: label,
      );
    }
    expect(
      decodeCaptionTrackPreference('unknown'),
      CaptionTrackPreference.automatic,
    );
    expect(
      decodeCaptionTrackPreference({'unsafe': true}),
      CaptionTrackPreference.automatic,
    );
  });

  test(
    'series signs choice survives SQLite and selects new episode track IDs',
    () async {
      final sql = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(sql.close);
      await sql.execute(
        'CREATE TABLE series_preferences ('
        'anilist_media_id INTEGER PRIMARY KEY, preferences_json TEXT NOT NULL, '
        'updated_at INTEGER NOT NULL)',
      );
      final database = TetoTvDatabase.forTesting(sql);
      final saved = rememberSeriesCaptionSelection(
        series: const SeriesPlaybackPreferences(),
        appearance: const SettingsPreferences(),
        enabled: true,
        language: 'eng',
        trackPreference: captionTrackPreferenceForTitle(
          'English (Signs/Songs)',
        ),
      );
      await database.saveSeriesPreferences(42, saved);
      final loaded = await database.seriesPreferences(42);
      expect(
        loaded.subtitleTrackPreference,
        CaptionTrackPreference.signsAndSongs,
      );
      expect(loaded.captionScope, CaptionPreferenceScope.series);
      expect(loaded.subtitlePreferenceSet, isTrue);
      expect(loaded.subtitleEnabled, isTrue);
      final next = preferredPlayerCaptionTrack(
        const [
          SubtitleTrack('media3-9', 'English CC', 'eng'),
          SubtitleTrack('media3-4', 'English Full', 'eng'),
          SubtitleTrack('media3-7', 'English (Forced)', 'eng'),
        ],
        language: loaded.subtitleLanguage,
        preference: loaded.subtitleTrackPreference,
      );
      expect(next!.id, 'media3-7');
      final backup = SeriesPlaybackPreferences.fromJson(
        jsonDecode(jsonEncode(loaded.toJson())),
      );
      expect(
        preferredPlayerCaptionTrack(
          const [
            SubtitleTrack('77', 'English Full', 'en-US'),
            SubtitleTrack('3', 'English [Signs & Songs]', 'eng'),
          ],
          language: backup.subtitleLanguage,
          preference: backup.subtitleTrackPreference,
        )!.id,
        '3',
      );
      expect(
        (await database.seriesPreferences(43)).subtitleTrackPreference,
        CaptionTrackPreference.automatic,
      );
      expect(saved.toJson(), isNot(contains('trackId')));
    },
  );

  test('explicit full and SDH choices win over other same-language tracks', () {
    const tracks = [
      SubtitleTrack('1', 'English CC', 'eng'),
      SubtitleTrack('2', 'English Signs & Songs', 'eng'),
      SubtitleTrack('3', 'English Full', 'eng'),
    ];
    expect(
      preferredPlayerCaptionTrack(
        tracks,
        language: 'eng',
        preference: CaptionTrackPreference.full,
      )!.id,
      '3',
    );
    expect(
      preferredPlayerCaptionTrack(
        tracks.reversed.toList(),
        language: 'eng',
        preference: CaptionTrackPreference.hearingImpaired,
      )!.id,
      '1',
    );
  });

  test('legacy preferences retain their automatic same-language selection', () {
    final old = SeriesPlaybackPreferences.fromJson({});
    expect(old.subtitleTrackPreference, CaptionTrackPreference.automatic);
    expect(
      preferredPlayerCaptionTrack(const [
        SubtitleTrack('1', 'English Signs/Songs', 'eng'),
        SubtitleTrack('2', 'English Full', 'eng'),
      ], language: 'eng')!.id,
      '2',
    );
  });

  test(
    'fallback never replaces saved intent and a late signs track can win',
    () {
      const saved = SeriesPlaybackPreferences(
        subtitlePreferenceSet: true,
        subtitleTrackPreference: CaptionTrackPreference.signsAndSongs,
      );
      const early = [SubtitleTrack('1', 'English CC', 'eng')];
      expect(
        preferredPlayerCaptionTrack(
          early,
          language: 'eng',
          preference: saved.subtitleTrackPreference,
        )!.id,
        '1',
      );
      expect(
        preferredPlayerCaptionTrack(
          [...early, const SubtitleTrack('2', 'English Signs', 'eng')],
          language: 'eng',
          preference: saved.subtitleTrackPreference,
        )!.id,
        '2',
      );
      expect(
        saved.subtitleTrackPreference,
        CaptionTrackPreference.signsAndSongs,
      );
    },
  );

  test('role never overrides language or makes commentary a valid match', () {
    expect(
      preferredPlayerCaptionTrack(
        const [
          SubtitleTrack('1', 'Spanish Forced', 'spa'),
          SubtitleTrack('2', 'English Full', 'eng'),
        ],
        language: 'eng',
        preference: CaptionTrackPreference.signsAndSongs,
      )!.id,
      '2',
    );
    expect(
      preferredPlayerCaptionTrack(
        const [
          SubtitleTrack('1', 'Spanish Forced', 'spa'),
          SubtitleTrack('2', 'English Commentary Signs', 'eng'),
        ],
        language: 'eng',
        preference: CaptionTrackPreference.signsAndSongs,
      ),
      isNull,
    );
  });

  test('Off retains track role for later re-enabling and styling copies', () {
    final saved = rememberSeriesCaptionSelection(
      series: const SeriesPlaybackPreferences(
        subtitleTrackPreference: CaptionTrackPreference.signsAndSongs,
      ),
      appearance: const SettingsPreferences(),
      enabled: false,
      language: '',
    );
    expect(saved.subtitleEnabled, isFalse);
    expect(
      saved.copyWith(subtitleDelayMs: 100).subtitleTrackPreference,
      CaptionTrackPreference.signsAndSongs,
    );
  });
}
