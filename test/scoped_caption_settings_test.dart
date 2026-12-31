import 'dart:convert';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/domain/scoped_caption_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'returning a series to global captions leaves other preferences alone',
    () {
      final series = rememberSeriesCaptionSelection(
        series: const SeriesPlaybackPreferences(
          audioLanguage: 'jpn',
          audioDelayMs: 120,
        ),
        appearance: const SettingsPreferences(captionTextSize: 45),
        enabled: true,
        language: 'spa',
      );
      final global = const SettingsPreferences(captionTextSize: 28);
      final next = useGlobalCaptionDefaults(series);
      expect(next.captionScope, CaptionPreferenceScope.global);
      expect(next.subtitlePreferenceSet, isFalse);
      expect(next.captionSettings, same(series.captionSettings));
      expect(next.audioLanguage, 'jpn');
      expect(next.audioDelayMs, 120);
      expect(effectiveCaptionSettings(global, next).captionTextSize, 28);
      expect(effectiveCaptionSettings(global, series).captionTextSize, 45);
    },
  );
  test('hold-to-save captions affects one series, not global defaults', () {
    final global = const SettingsPreferences().copyWith(
      preferredCaptionLanguage: 'eng',
      captionTextSize: 28,
    );
    const existing = SeriesPlaybackPreferences(
      captionScope: CaptionPreferenceScope.global,
      audioLanguage: 'jpn',
      audioDelayMs: 120,
    );
    final saved = rememberSeriesCaptionSelection(
      series: existing,
      appearance: global.copyWith(captionTextSize: 42),
      enabled: true,
      language: 'spa',
    );
    expect(saved.captionScope, CaptionPreferenceScope.series);
    expect(saved.subtitlePreferenceSet, isTrue);
    expect(saved.subtitleEnabled, isTrue);
    expect(saved.audioLanguage, 'jpn');
    expect(saved.audioDelayMs, 120);
    expect(global.preferredCaptionLanguage, 'eng');
    expect(global.captionTextSize, 28);
    final restored = SeriesPlaybackPreferences.fromJson(saved.toJson());
    expect(
      effectiveCaptionSettings(global, restored).preferredCaptionLanguage,
      'spa',
    );
    expect(effectiveCaptionSettings(global, restored).captionTextSize, 42);
    expect(effectiveCaptionSettings(global, existing).captionTextSize, 28);
  });

  test(
    'holding CC on Off remembers Off and retains a valid fallback language',
    () {
      final saved = rememberSeriesCaptionSelection(
        series: const SeriesPlaybackPreferences(),
        appearance: const SettingsPreferences().copyWith(
          preferredCaptionLanguage: 'fra',
        ),
        enabled: false,
        language: '',
      );
      expect(saved.subtitleEnabled, isFalse);
      expect(saved.captionSettings!.mode, 'disabled');
      expect(saved.captionSettings!.language, 'fra');
      expect(saved.captionSettings!.toJson().keys, isNot(contains('trackId')));
    },
  );
  test(
    'series captions survive a database/backup round trip without track IDs',
    () {
      final settings = const SettingsPreferences().copyWith(
        preferredCaptionMode: PreferredCaptionMode.disabled,
        preferredCaptionLanguage: 'spa',
        captionTextSize: 42,
        captionTextColor: 0xFFFFEE00,
        captionPosition: CaptionPosition.fromPreset(
          CaptionPositionPreset.raised,
        ),
      );
      final first = SeriesPlaybackPreferences(
        captionScope: CaptionPreferenceScope.series,
        captionSettings: captureCaptionSettings(settings),
      );
      final restored = SeriesPlaybackPreferences.fromJson(
        jsonDecode(jsonEncode(first.toJson())),
      );
      final nextEpisode = effectiveCaptionSettings(
        const SettingsPreferences(),
        restored,
      );
      expect(nextEpisode.preferredCaptionMode, PreferredCaptionMode.disabled);
      expect(nextEpisode.preferredCaptionLanguage, 'spa');
      expect(nextEpisode.captionTextSize, 42);
      expect(nextEpisode.captionTextColor, 0xFFFFEE00);
      expect(nextEpisode.captionPosition.preset, CaptionPositionPreset.raised);
      expect(
        restored.captionSettings!.toJson().keys,
        isNot(contains('trackId')),
      );
    },
  );
  test(
    'global scope ignores stored series overrides and follows global edits',
    () {
      final series = SeriesPlaybackPreferences(
        captionScope: CaptionPreferenceScope.global,
        captionSettings: captureCaptionSettings(
          const SettingsPreferences().copyWith(
            preferredCaptionLanguage: 'fra',
            captionTextSize: 50,
          ),
        ),
      );
      final global = const SettingsPreferences().copyWith(
        preferredCaptionLanguage: 'deu',
        captionTextSize: 24,
      );
      expect(
        effectiveCaptionSettings(global, series).preferredCaptionLanguage,
        'deu',
      );
      expect(effectiveCaptionSettings(global, series).captionTextSize, 24);
      expect(
        effectiveCaptionSettings(
          global.copyWith(captionTextSize: 28),
          series,
        ).captionTextSize,
        28,
      );
    },
  );
  test('different shows do not share appearance overrides', () {
    final one = SeriesPlaybackPreferences(
      captionSettings: captureCaptionSettings(
        const SettingsPreferences().copyWith(captionTextSize: 50),
      ),
    );
    const two = SeriesPlaybackPreferences();
    expect(
      effectiveCaptionSettings(
        const SettingsPreferences(),
        one,
      ).captionTextSize,
      50,
    );
    expect(
      effectiveCaptionSettings(
        const SettingsPreferences(),
        two,
      ).captionTextSize,
      34,
    );
  });
  test(
    'older rows preserve explicit on/off and are not converted into appearance overrides',
    () {
      final old = SeriesPlaybackPreferences.fromJson({
        'subtitlePreferenceSet': true,
        'subtitlePreferenceExplicit': true,
        'subtitleEnabled': false,
        'subtitleLanguage': 'spa',
      });
      expect(old.captionScope, CaptionPreferenceScope.series);
      expect(old.captionSettings, isNull);
      expect(old.subtitleEnabled, false);
      expect(old.subtitlePreferenceSet, true);
      expect(
        effectiveCaptionSettings(
          const SettingsPreferences(),
          old,
        ).captionTextSize,
        34,
      );
    },
  );
  test(
    'imported appearance values are bounded and missing values are safe',
    () {
      final saved = SavedCaptionSettings.fromJson({
        'mode': 'bad',
        'language': 'https://not-a-language',
        'textSize': double.infinity,
        'outlineWidth': 999,
        'textColor': -1,
      });
      expect(saved!.mode, 'automatic');
      expect(saved.language, 'eng');
      expect(saved.textSize, 34);
      expect(saved.outlineWidth, 8);
      expect(saved.textColor, 0);
      expect(SavedCaptionSettings.fromJson('no'), isNull);
    },
  );
}
