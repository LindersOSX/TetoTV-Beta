import 'dart:io';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/player/domain/playback_presence_metadata.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _filename =
    'BLEACH.Thousand.Year.Blood.War.S01E45.DEFEND.YOU.1080p.DSNP.WEB-'
    'DL.DUAL.AAC2.0.H.264-VARYG.mkv';
const _catalog = EpisodeReference(
  anilistMediaId: 123,
  title: 'Catalog fallback',
  titleEnglish: 'BLEACH: Thousand-Year Blood War',
  titleRomaji: 'BLEACH: Sennen Kessen-hen',
  episode: 13,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'normal anime activity uses the preferred catalog title and episode',
    () {
      final english = playbackPresenceMetadata(
        catalogEpisode: _catalog,
        titlePreference: TitleLanguagePreference.english,
      );
      expect(english.title, 'BLEACH: Thousand-Year Blood War');
      expect(english.episode, 13);
      expect(english.shareDiscordPresence, isTrue);
      final romaji = playbackPresenceMetadata(
        catalogEpisode: _catalog,
        titlePreference: TitleLanguagePreference.romaji,
      );
      expect(romaji.title, 'BLEACH: Sennen Kessen-hen');
      expect(romaji.episode, 13);
    },
  );

  test(
    'a matched private stream prefers public metadata over its filename',
    () {
      final request = _request(
        _filename,
        identity: LibraryWatchPartyIdentity(
          anilistMediaId: 456,
          title: 'BLEACH: Thousand-Year Blood War - The Conflict',
          episode: 6,
          episodeCount: 14,
        ),
      );
      final metadata = _metadata(request);
      expect(metadata.title, 'BLEACH: Thousand-Year Blood War - The Conflict');
      expect(
        metadata.episode,
        6,
        reason: 'do not use file absolute episode 45',
      );
      expect(request.isolation.animeTrackingEnabled, isFalse);
      expect(request.isolation.animeCheckpointEnabled, isFalse);
    },
  );

  for (final service in DebridService.values) {
    test(
      '${service.displayName} account filenames get clean display-only metadata',
      () {
        final request = _request(
          _filename,
          provider: 'account-${service.slug}',
        );
        final metadata = _metadata(request);
        expect(metadata.title, 'BLEACH Thousand Year Blood War');
        expect(metadata.episode, 45);
        expect(metadata.shareDiscordPresence, isTrue);
        expect(metadata.title, isNot(contains('1080p')));
        expect(metadata.title, isNot(contains('VARYG')));
        expect(metadata.title, isNot(contains('.mkv')));
        expect(request.watchPartyIdentity, isNull);
        expect(request.isolation.animeTrackingEnabled, isFalse);
        expect(request.isolation.animeCheckpointEnabled, isFalse);
        expect(request.isolation.nextEpisodeEnabled, isFalse);
      },
    );
  }

  test(
    'fansub labels retain readable capitalization without altering matching',
    () {
      final hint = DownloadFilenameHint.parse(
        '[Group] Serial Experiments Lain - 13 [1080p][AAC].mkv',
      );
      expect(hint?.title, 'serial experiments lain');
      expect(hint?.displayTitle, 'Serial Experiments Lain');
      expect(hint?.episode, 13);
      final metadata = _metadata(
        _request('[Group] Serial Experiments Lain - 13 [1080p][AAC].mkv'),
      );
      expect(metadata.title, 'Serial Experiments Lain');
      expect(metadata.episode, 13);
    },
  );

  test(
    'unknown and ambiguous files never borrow the selected show or Episode 1',
    () {
      for (final label in [
        '1080p.mkv',
        'Unknown Movie.mkv',
        'Show - 01-12.mkv',
        'Show.S01E01-E02.mkv',
        'Show.S01.2160p.WEB-DL.mkv',
        '01.mkv',
      ]) {
        final metadata = _metadata(_request(label));
        expect(metadata.title, 'Private media', reason: label);
        expect(metadata.episode, 0, reason: label);
        expect(metadata.shareDiscordPresence, isFalse, reason: label);
      }
    },
  );

  test(
    'URL, control characters and private device filenames are not published',
    () {
      for (final label in [
        'https://secret.example/Show.S01E45.mkv?token=private',
        'Show\u0000.S01E45.mkv',
        'Show\n.S01E45.mkv',
      ]) {
        final metadata = _metadata(_request(label));
        expect(metadata.title, 'Private media');
        expect(metadata.episode, 0);
      }
      final device = _metadata(_request(_filename, provider: 'library-device'));
      expect(device.title, 'Private media');
      expect(device.episode, 0);
      expect(device.shareDiscordPresence, isFalse);
      final friendly = _metadata(
        _request('My Movie', provider: 'library-plex'),
      );
      expect(friendly.title, 'My Movie');
      expect(friendly.episode, 0);
      expect(friendly.shareDiscordPresence, isFalse);
      final slashTitle = _metadata(
        _request('Fate/stay night', provider: 'library-plex'),
      );
      expect(slashTitle.title, 'Fate/stay night');
      expect(slashTitle.shareDiscordPresence, isFalse);
    },
  );

  test(
    'clean account metadata reaches the Android/Discord media-session payload',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('dev.tetotv/android_tv');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      for (final request in [
        _request(_filename),
        _request('Unknown Movie.mkv'),
      ]) {
        final metadata = _metadata(request);
        await AndroidTvBridge.instance.updateMediaSession(
          title: metadata.title,
          episode: metadata.episode,
          position: const Duration(seconds: 2),
          duration: const Duration(minutes: 24),
          playing: true,
          shareDiscordPresence: metadata.shareDiscordPresence,
        );
      }
      expect(calls.map((call) => call.method), [
        'updateMediaSession',
        'updateMediaSession',
      ]);
      final known = calls.first.arguments as Map<Object?, Object?>;
      expect(known['title'], 'BLEACH Thousand Year Blood War');
      expect(known['episode'], 45);
      expect(known['subtitle'], 'Episode 45');
      expect(known['playing'], isTrue);
      expect(known['shareDiscordPresence'], isTrue);
      expect(known['positionMs'], 2000);
      expect(known.values.join(' '), isNot(contains(_filename)));
      final unknown = calls.last.arguments as Map<Object?, Object?>;
      expect(unknown['title'], 'Private media');
      expect(unknown['episode'], 0);
      expect(unknown['subtitle'], 'Watching');
      expect(unknown['shareDiscordPresence'], isFalse);
      expect(unknown, isNot(contains('anilistId')));
      expect(unknown, isNot(contains('source')));
    },
  );

  test('MPV and Media3 share the corrected activity publishing path', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> _updateMediaSession(');
    final end = source.indexOf('void _handleMediaAction(', start);
    final method = source.substring(start, end);
    expect(method, contains('playbackPresenceMetadata('));
    expect(method, contains('libraryRequest: widget.libraryPlayback?.request'));
    expect(method, contains('title: metadata.title'));
    expect(method, contains('episode: metadata.episode'));
    expect(
      method,
      contains('shareDiscordPresence: metadata.shareDiscordPresence'),
    );
    expect(method, isNot(contains('_catalogEpisodeNumber ?? 1')));
    expect(method, isNot(contains('if (_usesMedia3)')));
    final native = File(
      'android/app/src/main/kotlin/dev/animetv/anime_tv/MainActivity.kt',
    ).readAsStringSync();
    expect(native, contains('DiscordRichPresenceBridge.updatePlayback(data)'));
    final discord = File(
      'android/app/src/main/kotlin/dev/animetv/anime_tv/DiscordRichPresenceBridge.kt',
    ).readAsStringSync();
    final updateStart = discord.indexOf('fun updatePlayback(data:');
    final updateEnd = discord.indexOf('fun updatePlayback(', updateStart + 1);
    final dispatch = discord.substring(updateStart, updateEnd);
    expect(dispatch, contains('data["shareDiscordPresence"] == false'));
    expect(dispatch, matches(r'clearPlayback\(\)\s*return'));
    expect(
      dispatch.indexOf('clearPlayback()'),
      lessThan(dispatch.indexOf('title =')),
    );
  });

  test(
    'public episode navigation does not opt a private server into Discord sharing',
    () {
      final request = _request(
        'Private server episode title',
        provider: 'library-jellyfin',
        identity: LibraryWatchPartyIdentity(
          anilistMediaId: 456,
          title: 'Public catalog title',
          episode: 7,
        ),
      );
      final metadata = _metadata(request);
      expect(metadata.title, 'Public catalog title');
      expect(metadata.episode, 7);
      expect(metadata.shareDiscordPresence, isFalse);
    },
  );
}

PlaybackPresenceMetadata _metadata(LibraryPlaybackRequest request) =>
    playbackPresenceMetadata(
      catalogEpisode: _catalog,
      titlePreference: TitleLanguagePreference.english,
      libraryRequest: request,
    );

LibraryPlaybackRequest _request(
  String title, {
  String provider = 'account-realdebrid',
  LibraryWatchPartyIdentity? identity,
}) => LibraryPlaybackRequest(
  source: Uri.parse('https://example.invalid/video'),
  title: title,
  releaseName: title,
  streamLabel: 'Private stream label',
  checkpointKey: 'private-checkpoint',
  timelineIdentity: 'private-timeline',
  sourceProviderId: provider,
  watchPartyIdentity: identity,
);
