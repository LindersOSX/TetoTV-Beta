import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bleachFile =
      'BLEACH.Thousand.Year.Blood.War.S01E46.THE.END.1080p.DSNP.WEB-DL.DUAL.AAC2.0.H.264-VARYG.mkv';
  const calamity = AnimeSummary(
    id: 185874,
    idMal: 60636,
    title: 'BLEACH: Thousand-Year Blood War - The Calamity',
    description: '',
    episodes: 10,
    score: 9,
    format: 'TV',
    seasonYear: 2026,
  );
  const theEnd = CatalogEpisodeMetadata(
    episode: 6,
    title: 'The End',
    tvdbShowId: 74796,
    tvdbSeasonNumber: 17,
    tvdbEpisodeNumber: 46,
    absoluteEpisodeNumber: 412,
  );

  test(
    'provided BLEACH E47 THE END 2 retains identity-checked split-part mapping',
    () {
      const filename =
          'BLEACH.Thousand.Year.Blood.War.S01E47.THE.END.2.1080p.DSNP.WEB-DL.DUAL.AAC2.0.H.264-VARYG.mkv';
      final hint = DownloadFilenameHint.parse(filename)!;
      expect(hint.episode, 47);
      expect(hint.episodeTitle, 'THE END 2');
      final match = uniqueMappedDownloadEpisodeMatch(hint, [
        (
          anime: calamity,
          metadata: {
            7: const CatalogEpisodeMetadata(
              episode: 7,
              title: 'The End 2',
              tvdbShowId: 74796,
              tvdbSeasonNumber: 17,
              tvdbEpisodeNumber: 47,
            ),
          },
        ),
      ]);
      expect(match?.anilistMediaId, calamity.id);
      expect(match?.episode, 7);
      expect(uniqueDownloadEpisodeMatch(hint, [calamity]), isNull);
    },
  );

  test(
    'continuing-count mappings work for generic split seasons and aliases',
    () {
      const laterPart = AnimeSummary(
        id: 200,
        idMal: 1200,
        title: 'Example Adventure Part II',
        titleEnglish: 'Example Adventure - A New Beginning',
        synonyms: ['ExampleAdventure: A New Beginning'],
        description: '',
        episodes: 12,
        score: 8,
        format: 'TV',
      );
      const metadata = CatalogEpisodeMetadata(
        episode: 2,
        title: 'A Fresh Start',
        tvdbShowId: 12000,
        tvdbSeasonNumber: 1,
        tvdbEpisodeNumber: 14,
        absoluteEpisodeNumber: 14,
      );
      for (final name in [
        'Example.Adventure.S01E14.A.Fresh.Start.1080p.mkv',
        '[Group] ExampleAdventure - 14 [720p].mkv',
      ]) {
        final hint = DownloadFilenameHint.parse(name)!;
        expect(uniqueDownloadEpisodeMatch(hint, [laterPart]), isNull);
        final matched = uniqueMappedDownloadEpisodeMatch(hint, [
          (anime: laterPart, metadata: {2: metadata}),
        ]);
        expect(matched?.anilistMediaId, 200);
        expect(matched?.malMediaId, 1200);
        expect(matched?.episode, 2);
      }
      for (final title in [
        'Example Adventure Extra: The Return',
        'Example Adventure Special Part II',
        'Example Adventures: The Return',
      ]) {
        expect(
          isDownloadNumberingCandidate(
            const DownloadFilenameHint('example adventure', 14, 1, null),
            _anime(1, title: title),
          ),
          isFalse,
          reason: title,
        );
      }
    },
  );

  test(
    'BLEACH continuing count is resolved only by a verified episode crosswalk',
    () {
      final hint = DownloadFilenameHint.parse(bleachFile)!;
      expect(hint.episodeTitle, 'THE END');
      expect(uniqueDownloadEpisodeMatch(hint, [calamity]), isNull);
      final matched = uniqueMappedDownloadEpisodeMatch(hint, [
        (anime: calamity, metadata: {6: theEnd}),
      ]);
      expect(matched?.anilistMediaId, 185874);
      expect(matched?.malMediaId, 60636);
      expect(matched?.episode, 6);
      expect(matched?.episodeCount, 10);
      expect(
        DownloadEpisodeMatch.fromJson(
          DownloadEpisodeMatch(matched).toJson(),
        )?.episode?.episode,
        6,
      );
    },
  );

  test(
    'verified mappings support TVDB season and absolute numbering without count arithmetic',
    () {
      for (final filename in [
        'BLEACH.Thousand.Year.Blood.War.S17E46.THE.END.1080p.mkv',
        'BLEACH.Thousand.Year.Blood.War.E412.THE.END.1080p.mkv',
      ]) {
        expect(
          uniqueMappedDownloadEpisodeMatch(
            DownloadFilenameHint.parse(filename)!,
            [
              (anime: calamity, metadata: {6: theEnd}),
            ],
          )?.episode,
          6,
        );
      }
      expect(
        uniqueMappedDownloadEpisodeMatch(
          DownloadFilenameHint.parse(
            'BLEACH.Thousand.Year.Blood.War.S02E46.1080p.mkv',
          )!,
          [
            (anime: calamity, metadata: {6: theEnd}),
          ],
        ),
        isNull,
      );
    },
  );

  test(
    'wrong titles, invalid rows, missing crosswalks and overlapping mappings stay manual',
    () {
      final hint = DownloadFilenameHint.parse(bleachFile)!;
      final otherPart = AnimeSummary(
        id: 999,
        title: '${calamity.title} - Another Cut',
        description: '',
        episodes: 10,
        score: 8,
        format: 'TV',
      );
      for (final metadata in <Map<int, CatalogEpisodeMetadata>>[
        {},
        {5: theEnd},
        {
          6: const CatalogEpisodeMetadata(
            episode: 6,
            title: 'Another episode',
            tvdbShowId: 74796,
            tvdbSeasonNumber: 17,
            tvdbEpisodeNumber: 46,
          ),
        },
        {
          6: const CatalogEpisodeMetadata(
            episode: 6,
            title: 'The End',
            tvdbEpisodeNumber: 46,
          ),
        },
        {
          11: const CatalogEpisodeMetadata(
            episode: 11,
            tvdbShowId: 74796,
            tvdbSeasonNumber: 17,
            tvdbEpisodeNumber: 46,
          ),
        },
      ]) {
        expect(
          uniqueMappedDownloadEpisodeMatch(hint, [
            (anime: calamity, metadata: metadata),
          ]),
          isNull,
        );
      }
      expect(
        uniqueMappedDownloadEpisodeMatch(hint, [
          (anime: calamity, metadata: {6: theEnd}),
          (anime: otherPart, metadata: {6: theEnd}),
        ]),
        isNull,
      );
      expect(
        uniqueMappedDownloadEpisodeMatch(hint, [
          (anime: _anime(1, title: 'Unrelated Show'), metadata: {6: theEnd}),
        ]),
        isNull,
      );
      expect(
        uniqueMappedDownloadEpisodeMatch(hint, [
          (
            anime: _anime(1, title: 'BLEACH Thousand Year Blood Warfare'),
            metadata: {6: theEnd},
          ),
        ]),
        isNull,
      );
    },
  );

  test('symbols and Roman parts retain the correct installment', () {
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('spice and wolf', 6, null, null),
        [_anime(1, title: 'Spice & Wolf')],
      )?.anilistMediaId,
      1,
    );
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('hunter x hunter', 6, null, null),
        [_anime(1, title: 'Hunter×Hunter')],
      )?.anilistMediaId,
      1,
    );
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('show part iii', 6, null, null),
        [_anime(1, title: 'Show Part 3')],
      )?.anilistMediaId,
      1,
    );
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('show', 6, null, null),
        [_anime(1, title: 'Show Part III')],
      ),
      isNull,
    );
  });

  for (final sample in <({String file, String title, int number, int? season})>[
    (
      file: '[SubsPlease] Dandadan - 06v2 [1080p] [ABCDEF01].mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (
      file: 'DAN.DA.DAN.1x06.2160p.WEB-DL.mkv',
      title: 'dan da dan',
      number: 6,
      season: 1,
    ),
    (
      file: 'Dandadan [E06] [1080p].mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (
      file: 'Dandadan.Episode.06.Episode.Title.mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (
      file: 'Dandadan.06.1080p.WEB-DL.mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (
      file: '[Group] Dandadan 06 [1080p].mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (file: 'Dandadan-06v2.mkv', title: 'dandadan', number: 6, season: null),
    (
      file: 'Dandadan Season 2 - 06.mkv',
      title: 'dandadan',
      number: 6,
      season: 2,
    ),
    (
      file: 'Dandadan 2nd Season EP06.mkv',
      title: 'dandadan',
      number: 6,
      season: 2,
    ),
    (
      file: 'Dandadan Second Season - 06.mkv',
      title: 'dandadan',
      number: 6,
      season: 2,
    ),
    (
      file: 'Dandadan (2024) - 06.mkv',
      title: 'dandadan',
      number: 6,
      season: null,
    ),
    (file: 'Dandadan.2024.S01E06.mkv', title: 'dandadan', number: 6, season: 1),
    (file: 'ダンダダン 第06話.mkv', title: 'ダンダダン', number: 6, season: null),
  ]) {
    test('release convention: ${sample.file}', () {
      final hint = DownloadFilenameHint.parse(sample.file);
      expect(hint?.title, sample.title);
      expect(hint?.episode, sample.number);
      expect(hint?.season, sample.season);
    });
  }

  test('number-only and episode-title files inherit the pack season/year', () {
    for (final file in [
      '06.mkv',
      '06 - Episode title.mkv',
      'Episode 06.mkv',
      '2x06.mkv',
    ]) {
      final hint = DownloadFilenameHint.parse(
        file,
        container: '[Group] Dandadan Season 2 (2025) (01-12) [1080p]',
      );
      expect(hint?.title, 'dandadan', reason: file);
      expect(hint?.episode, 6, reason: file);
      expect(hint?.season, 2, reason: file);
      expect(hint?.year, 2025, reason: file);
    }
    final scoped = DownloadFilenameHint.parse(
      'Dandadan - 06.mkv',
      container: 'Dandadan S02 [1080p]',
    );
    expect(scoped?.season, 2);
    expect(
      DownloadFilenameHint.parse(
        'Dandadan.S01E06.mkv',
        container: 'Dandadan Season 2',
      ),
      isNull,
    );
    expect(
      DownloadFilenameHint.parse(
        'Dandadan (2024) - 06.mkv',
        container: 'Dandadan (2025)',
      ),
      isNull,
    );
  });

  test('bracketed and compact season metadata is preserved, not discarded', () {
    for (final file in [
      'Dandadan [S02] [E06] [1080p].mkv',
      'Dandadan [Season 2] - 06.mkv',
      'Dandadan.Season2.E06.mkv',
      'Dandadan [2nd Season] [2x06].mkv',
      'Dandadan Season II - 06.mkv',
    ]) {
      final hint = DownloadFilenameHint.parse(file);
      expect(hint?.title, 'dandadan', reason: file);
      expect(hint?.episode, 6, reason: file);
      expect(hint?.season, 2, reason: file);
    }
    final dated = DownloadFilenameHint.parse('Dandadan [2025] [S02E06].mkv');
    expect(dated?.year, 2025);
    expect(dated?.season, 2);
    expect(DownloadFilenameHint.parse('Show [S01E01-E02].mkv'), isNull);
    expect(DownloadFilenameHint.parse('Show [S01E01-E02] E01.mkv'), isNull);
    expect(DownloadFilenameHint.parse('Show [S02] S01E01.mkv'), isNull);
    expect(DownloadFilenameHint.parse('01-12.mkv', container: 'Show'), isNull);
  });

  test(
    'ranges, conflicting labels and technical numbers never become episodes',
    () {
      for (final file in [
        'Show S01E01E02.mkv',
        'Show - 01+02.mkv',
        'Show - 01~12.mkv',
        'Show - 01 & 02.mkv',
        'Show Season 2 S01E06.mkv',
        'Show 1.mkv',
        'Show 2024.mkv',
        'Show 1080p.mkv',
        'Show [1080p][AAC][10bit].mkv',
        'Show S01 2160p.mkv',
        'https://private.example/Show.S01E01.mkv',
        'Show\nS01E01.mkv',
      ]) {
        expect(DownloadFilenameHint.parse(file), isNull, reason: file);
      }
    },
  );

  test(
    'separator and season alias variants match without fuzzy title guessing',
    () {
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dandadan', 6, 1, null),
          [_anime(1)],
        )?.anilistMediaId,
        1,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, 2, null),
          [_anime(2, title: 'Dandadan 2nd Season')],
        )?.anilistMediaId,
        2,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, 2, null),
          [_anime(2, title: 'Dandadan Second Season')],
        )?.anilistMediaId,
        2,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, 1, null),
          [_anime(1, title: 'Dandadan Season 1')],
        )?.anilistMediaId,
        1,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, null, null),
          [_anime(2, title: 'Dandadan Second Season')],
        ),
        isNull,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, null, null),
          [_anime(2, title: 'Dandadan Specials')],
        ),
        isNull,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 6, null, null),
          [_anime(1), _anime(2, title: 'Dandadan')],
        ),
        isNull,
      );
    },
  );

  test(
    'BLEACH E45 is recognized but never guessed as a split-part episode',
    () {
      final hint = DownloadFilenameHint.parse(
        'BLEACH.Thousand.Year.Blood.War.S01E45.DEFEND.YOU.1080p.DSNP.WEB-'
        'DL.DUAL.AAC2.0.H.264-VARYG.mkv',
      )!;
      expect(hint.displayTitle, 'BLEACH Thousand Year Blood War');
      expect(hint.episode, 45);
      expect(
        uniqueDownloadEpisodeMatch(hint, [
          _anime(1, title: 'BLEACH: Thousand-Year Blood War'),
          _anime(2, title: 'BLEACH: Thousand-Year Blood War - The Conflict'),
        ]),
        isNull,
      );
    },
  );

  test(
    'recognizes explicit episodes and fansub labels without using quality as an episode',
    () {
      final hint = DownloadFilenameHint.parse(
        '[Group] DAN.DA.DAN.S01E06.2160p.WEB-DL.x265.mkv',
      );
      expect(hint?.title, 'dan da dan');
      expect(hint?.episode, 6);
      expect(hint?.season, 1);
      expect(
        DownloadFilenameHint.parse(
          '[Group] Serial Experiments Lain - 13 [1080p].mkv',
        )?.episode,
        13,
      );
      expect(
        DownloadFilenameHint.parse('DAN.DA.DAN.S01.2160p.WEB-DL.mkv'),
        isNull,
      );
      expect(DownloadFilenameHint.parse('Show - 01-12.mkv'), isNull);
      expect(DownloadFilenameHint.parse('Show.S01E01-E02.mkv'), isNull);
      expect(DownloadFilenameHint.parse('1080p.mkv'), isNull);
    },
  );

  test(
    'number-only files use a clean pack title and conflicting seasons fail closed',
    () {
      final hint = DownloadFilenameHint.parse(
        '06.mkv',
        container: '[Group] DAN.DA.DAN.S01.2160p.WEB-DL',
      );
      expect(hint?.title, 'dan da dan');
      expect(hint?.episode, 6);
      expect(hint?.season, 1);
      expect(DownloadFilenameHint.parse('06.mkv'), isNull);
      expect(DownloadFilenameHint.parse('Show S02.S01E06.mkv'), isNull);
    },
  );

  test(
    'auto matching requires a unique exact alias and an in-range episode',
    () {
      const hint = DownloadFilenameHint('dan da dan', 6, 1, null);
      expect(uniqueDownloadEpisodeMatch(hint, [_anime(1)])?.anilistMediaId, 1);
      expect(uniqueDownloadEpisodeMatch(hint, [_anime(1), _anime(2)]), isNull);
      expect(
        uniqueDownloadEpisodeMatch(hint, [
          _anime(1),
          _anime(1),
        ])?.anilistMediaId,
        1,
      );
      expect(
        uniqueDownloadEpisodeMatch(hint, [
          _anime(1, title: 'DAN DA DAN Special'),
        ]),
        isNull,
      );
      expect(
        uniqueDownloadEpisodeMatch(
          const DownloadFilenameHint('dan da dan', 13, 1, null),
          [_anime(1)],
        ),
        isNull,
      );
    },
  );

  test('sequel season and remake year never map to the original', () {
    const later = DownloadFilenameHint('dan da dan', 6, 2, null);
    expect(uniqueDownloadEpisodeMatch(later, [_anime(1)]), isNull);
    expect(
      uniqueDownloadEpisodeMatch(later, [
        _anime(2, title: 'DAN DA DAN Season 2'),
      ])?.anilistMediaId,
      2,
    );
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('dan da dan season 2', 6, 1, null),
        [_anime(2, title: 'DAN DA DAN Season 2')],
      ),
      isNull,
    );
    expect(
      uniqueDownloadEpisodeMatch(
        const DownloadFilenameHint('dan da dan', 1, 1, 2020),
        [_anime(1)],
      ),
      isNull,
    );
  });

  test(
    'public match round-trip retains tracker IDs and completion metadata',
    () {
      final original = DownloadEpisodeMatch(
        downloadCatalogEpisode(_anime(7), 12),
      );
      final decoded = DownloadEpisodeMatch.fromJson(original.toJson())!;
      expect(decoded.episode?.anilistMediaId, 7);
      expect(decoded.episode?.malMediaId, 1007);
      expect(decoded.episode?.episode, 12);
      expect(decoded.episode?.episodeCount, 12);
      expect(decoded.episode?.status, 'FINISHED');
      expect(decoded.episode?.format, 'TV');
      expect(decoded.toJson().keys, isNot(contains('source')));
    },
  );

  test(
    'unmatch is a persisted opt-out and corrupt identities are rejected',
    () {
      expect(
        DownloadEpisodeMatch.fromJson(
          const DownloadEpisodeMatch.unmatched().toJson(),
        )?.episode,
        isNull,
      );
      final valid = DownloadEpisodeMatch(
        downloadCatalogEpisode(_anime(1), 1),
      ).toJson();
      for (final mutation in [
        <String, Object?>{'anilist': 0},
        {'episode': 0},
        {'episode': 13},
        {'mal': -1},
        {'count': '12'},
        {'title': ''},
        {'version': 99},
      ]) {
        expect(DownloadEpisodeMatch.fromJson({...valid, ...mutation}), isNull);
      }
    },
  );
}

AnimeSummary _anime(int id, {String title = 'DAN DA DAN'}) => AnimeSummary(
  id: id,
  idMal: 1000 + id,
  title: title,
  description: '',
  episodes: 12,
  score: 8,
  seasonYear: 2024,
  status: 'FINISHED',
  format: 'TV',
);
