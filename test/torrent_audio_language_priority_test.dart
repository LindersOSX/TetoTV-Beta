import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/features/downloads/application/season_download_source_resolver.dart';
import 'package:anime_tv/features/downloads/domain/season_download_plan.dart';
import 'package:anime_tv/features/streaming/data/stremio_torrent_release_source.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_language.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_preference.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

ReleaseCandidate release(
  String name, {
  int seeders = 1,
  List<String> languages = const [],
}) => ReleaseCandidate(
  infoHash: name,
  magnetUri: 'magnet:?xt=$name',
  releaseName: name,
  sourceId: 'test',
  seeders: seeders,
  audioLanguages: languages,
  isDubbed: true,
);

void main() {
  test('season-download search keeps the same preferred language ordering', () {
    final english = release('Show English Dub 2160p');
    final spanish = release('Show Castellano 1080p');
    expect(
      rankSeasonReleaseCandidates(
        [english, spanish],
        quality: SeasonDownloadQuality.p2160,
        preferredAudio: PlaybackAudioPreference.dub,
        preferredAudioLanguage: 'spa',
      ).first,
      spanish,
    );
  });
  test(
    'audio labels distinguish Spanish variants and subtitle-only languages',
    () {
      for (final label in [
        'Show [SPA]',
        'Show Español Dub',
        'Show Castellano',
        'Show Latino',
        'Show 🇪🇸',
        'Show [JPN+SPA] Dual Audio',
      ]) {
        expect(
          releaseAudioLanguagesFromLabel(label),
          contains('spa'),
          reason: label,
        );
      }
      for (final label in [
        'Show [Spanish Subs]',
        'Show\nSubtitles: English, Spanish',
        'Show Japanese Audio • Spanish subtitles',
        'Show Multi Audio',
      ]) {
        expect(
          releaseAudioLanguagesFromLabel(label),
          isNot(contains('spa')),
          reason: label,
        );
      }
      expect(releaseAudioLanguagesFromLabel('Show [Audio: JPN] [Subs: SPA]'), [
        'jpn',
      ]);
    },
  );
  test('Stremio audio flags outside the release title survive parsing', () {
    final candidates = StremioTorrentReleaseSource.parseStreams({
      'streams': [
        {
          'infoHash': 'a' * 40,
          'name': 'Source 🇲🇽 1080p',
          'title': 'Show - 01',
          'behaviorHints': {'filename': 'Show.01.mkv'},
        },
      ],
    }, sourceId: 'installed');
    expect(candidates.single.audioLanguages, contains('spa'));
    expect(
      releaseSupportsAudioPreference(
        candidates.single,
        PlaybackAudioPreference.dub,
      ),
      isTrue,
    );
  });
  test(
    'specific audio wins every picker sort without hiding fallback results',
    () {
      final spanish = release('Show Spanish Dub 720p');
      final english = release('Show English Dub 2160p', seeders: 1000);
      final unknown = release('Show Dual Audio 1080p');
      for (final sort in DebridStreamSort.values) {
        final ranked = rankReleaseCandidates(
          [english, unknown, spanish],
          sort: sort,
          preferredAudio: PlaybackAudioPreference.dub,
          preferredAudioLanguage: 'es-MX',
        );
        expect(ranked, [spanish, unknown, english]);
      }
      expect(
        rankReleaseCandidates(
          [english, unknown],
          sort: DebridStreamSort.bestQuality,
          preferredAudio: PlaybackAudioPreference.dub,
          preferredAudioLanguage: 'spa',
        ),
        [unknown, english],
      );
    },
  );
  test(
    'autoplay and next-episode pools put language before quality and source affinity',
    () {
      final spanish = release('Show 720p', languages: ['es']);
      final english = release('Show 2160p', languages: ['en']);
      final ranked = rankAutomaticAutoplayReleases(
        [english, spanish],
        language: 'dub',
        quality: 'p2160',
        codec: 'any',
        hdr: 'any',
        allowBatch: true,
        preferredAudio: PlaybackAudioPreference.dub,
        preferredAudioLanguage: 'spa',
        rankingPreference: DebridStreamSort.bestQuality,
      );
      expect(ranked.first, spanish);
      final pools = preferredAudioLanguagePools(
        releases: [english, spanish],
        webStreams: [],
        preferredAudio: PlaybackAudioPreference.dub,
        preferredAudioLanguage: 'spa',
      );
      expect(pools.first.releases, [spanish]);
      expect(pools.last.releases, [english]);
      expect(
        compareAutomaticAutoplayReleases(
          spanish,
          english,
          preferredAudio: PlaybackAudioPreference.dub,
          preferredAudioLanguage: 'spa',
          preferredQualityHeight: 2160,
        ),
        lessThan(0),
      );
    },
  );
  test(
    'all supported audio languages can be ranked from structured metadata',
    () {
      final french = release('Show 1080p', languages: ['fra']);
      final hindi = release('Show 1080p', languages: ['hin']);
      expect(
        releaseAudioPreferenceRank(
          french,
          PlaybackAudioPreference.dub,
          preferredLanguage: 'fr',
        ),
        0,
      );
      expect(
        releaseAudioPreferenceRank(
          hindi,
          PlaybackAudioPreference.dub,
          preferredLanguage: 'hi',
        ),
        0,
      );
      expect(
        releaseAudioPreferenceRank(
          hindi,
          PlaybackAudioPreference.dub,
          preferredLanguage: 'fr',
        ),
        greaterThan(0),
      );
    },
  );
}
