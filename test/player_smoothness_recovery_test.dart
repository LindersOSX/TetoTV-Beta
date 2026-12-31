import 'dart:io';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/features/player/application/playback_compatibility_feedback.dart';
import 'package:anime_tv/features/player/application/player_smoothness_policy.dart';
import 'package:anime_tv/features/player/presentation/player_failover_coordinator.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

ReleaseCandidate release(
  String hash, {
  String quality = '2160p',
  String codec = 'HEVC',
  String audio = 'DTS',
}) => ReleaseCandidate(
  infoHash: hash,
  magnetUri: 'magnet:?xt=urn:btih:$hash',
  releaseName: 'Example S02E12 $quality $codec $audio',
  quality: quality,
  codec: codec,
  seeders: 10,
  sourceId: 'test',
  audioIntent: ReleaseAudioIntent.multi,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'performance recovery favors compatible codecs without overriding audio',
    () {
      final ordered = rankAutomaticPlayerFailoverCandidates<int>(
        candidates: [1, 2, 3],
        audioRank: (candidate) => candidate == 3 ? 1 : 0,
        qualityRank: (_) => 0,
        affinityRank: (_) => 0,
        compatibilityRank: (candidate) => candidate == 1 ? 6 : 0,
      );
      expect(ordered, [2, 1, 3]);
    },
  );

  test('remembered incompatibility can escape an automatic 4K filter', () {
    final bad = release('4k');
    final good = release('hd', quality: '1080p', codec: 'H264', audio: 'AAC');
    final ordered = rankAutomaticAutoplayReleases(
      [bad, good],
      language: 'dub',
      quality: 'p2160',
      codec: 'any',
      hdr: 'any',
      allowBatch: true,
      preferredAudio: PlaybackAudioPreference.dub,
      rankingPreference: DebridStreamSort.bestQuality,
      failureCounts: {releasePlaybackFormatKey(bad)!: 1},
      preferredQualityHeight: 2160,
    );
    expect(ordered, [good, bad]);
  });

  test('sustained loss triggers recovery without two 15s windows', () {
    final policy = PlayerSmoothnessPolicy();
    bool sample(int seconds, int drops) => policy.observe(
      tick: Duration(seconds: seconds),
      droppedFrames: drops,
      sourceFps: 24,
      eligible: true,
    );
    expect(sample(0, 100), isFalse);
    expect(sample(5, 150), isFalse, reason: 'ignore startup burst');
    expect(sample(10, 170), isFalse);
    expect(sample(15, 195), isTrue);
    expect(sample(20, 195), isFalse);
  });

  test(
    'smooth playback, occasional drops and isolated bursts do not fail over',
    () {
      final policy = PlayerSmoothnessPolicy();
      for (final sample in [
        (0, 0),
        (5, 0),
        (10, 5),
        (15, 30),
        (20, 31),
        (25, 32),
      ]) {
        expect(
          policy.observe(
            tick: Duration(seconds: sample.$1),
            droppedFrames: sample.$2,
            sourceFps: 24,
            eligible: true,
          ),
          isFalse,
        );
      }
    },
  );

  test(
    'pause, buffering, seek and background intervals reset the baseline',
    () {
      for (final state in ['pause', 'buffering', 'seek', 'background']) {
        final policy = PlayerSmoothnessPolicy();
        for (final seconds in [0, 5, 10]) {
          expect(
            policy.observe(
              tick: Duration(seconds: seconds),
              droppedFrames: seconds * 5,
              sourceFps: 24,
              eligible: true,
            ),
            isFalse,
          );
        }
        expect(
          policy.observe(
            tick: const Duration(seconds: 11),
            droppedFrames: 1000,
            sourceFps: 24,
            eligible: false,
          ),
          isFalse,
          reason: state,
        );
        expect(
          policy.observe(
            tick: const Duration(seconds: 15),
            droppedFrames: 1100,
            sourceFps: 24,
            eligible: true,
          ),
          isFalse,
        );
        expect(
          policy.observe(
            tick: const Duration(seconds: 20),
            droppedFrames: 1110,
            sourceFps: 24,
            eligible: true,
          ),
          isFalse,
        );
      }
    },
  );

  test(
    'reset/missing counters and long gaps cannot create false frame loss',
    () {
      final policy = PlayerSmoothnessPolicy();
      for (final sample in [
        (0, 100),
        (5, 100),
        (10, 1),
        (15, 1),
        (30, 500),
        (35, 500),
      ]) {
        expect(
          policy.observe(
            tick: Duration(seconds: sample.$1),
            droppedFrames: sample.$2,
            sourceFps: 24,
            eligible: true,
          ),
          isFalse,
        );
      }
      expect(
        policy.observe(
          tick: const Duration(seconds: 40),
          droppedFrames: null,
          sourceFps: 24,
          eligible: true,
        ),
        isFalse,
      );
    },
  );

  test('drop threshold accounts for source frame rate and playback speed', () {
    final policy = PlayerSmoothnessPolicy();
    for (final seconds in [0, 5, 10, 15, 20]) {
      expect(
        policy.observe(
          tick: Duration(seconds: seconds),
          droppedFrames: seconds * 2,
          sourceFps: 60,
          playbackRate: 2,
          eligible: true,
        ),
        isFalse,
      );
    }
  });

  test(
    'format feedback is local, device/player-specific and expires',
    () async {
      var now = DateTime.utc(2026, 10, 15);
      final feedback = PlaybackCompatibilityFeedback(
        const FlutterSecureStorage(),
        clock: () => now,
      );
      final bad = release('first');
      await feedback.recordFailure(
        deviceKey: 'fire-tv',
        engine: 'media3',
        release: bad,
      );
      final counts = await feedback.failureCounts('fire-tv', 'media3');
      expect(counts[releasePlaybackFormatKey(bad)], 1);
      expect(await feedback.failureCounts('fire-tv', 'mpv'), isEmpty);
      expect(await feedback.failureCounts('other-tv', 'media3'), isEmpty);
      expect(releasePlaybackFailureCount(release('other-episode'), counts), 1);
      expect(
        releasePlaybackFailureCount(release('avc', codec: 'H264'), counts),
        0,
      );
      expect(
        releasePlaybackFailureCount(release('hd', quality: '1080p'), counts),
        0,
      );
      expect(
        releasePlaybackFailureCount(release('aac', audio: 'AAC'), counts),
        0,
      );
      now = now.add(const Duration(hours: 25));
      expect(await feedback.failureCounts('fire-tv', 'media3'), isEmpty);
      final stored = await const FlutterSecureStorage().readAll();
      expect(stored.values.join(), isNot(contains('Example')));
      expect(stored.values.join(), isNot(contains('first')));
    },
  );

  test(
    'automatic quality ranking avoids observed failures without disabling healthy 4K',
    () {
      final bad = release('4k');
      final good = release('hd', quality: '1080p', codec: 'H264', audio: 'AAC');
      final counts = {releasePlaybackFormatKey(bad)!: 1};
      expect(
        compareAutomaticStreamReleases(
          bad,
          good,
          failureCounts: counts,
          preferredAudio: PlaybackAudioPreference.dub,
          rankingPreference: DebridStreamSort.bestQuality,
        ),
        greaterThan(0),
      );
      expect(
        compareAutomaticAutoplayReleases(
          bad,
          good,
          failureCounts: counts,
          preferredAudio: PlaybackAudioPreference.dub,
          rankingPreference: DebridStreamSort.bestQuality,
          preferredQualityHeight: 2160,
        ),
        greaterThan(0),
      );
      expect(
        compareAutomaticStreamReleases(
          bad,
          good,
          preferredAudio: PlaybackAudioPreference.dub,
          rankingPreference: DebridStreamSort.bestQuality,
        ),
        lessThan(0),
      );
    },
  );

  test(
    'only compatibility/performance recovery prefers another resolution',
    () {
      expect(
        playerFailoverSameQualityTiers(
          currentQualityHeight: 2160,
          preferCompatibleStream: true,
        ),
        [false, true],
      );
      expect(playerFailoverSameQualityTiers(currentQualityHeight: 2160), [
        true,
        false,
      ]);
      expect(
        playerFailoverSameQualityTiers(
          currentQualityHeight: 1080,
          preferCompatibleStream: true,
        ),
        [true, false],
      );
    },
  );

  test(
    'seek controls remain, thumbnail decoding is removed, recovery stays lifecycle-safe',
    () {
      final source = File(
        'lib/features/player/presentation/tv_player_screen.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('_captureTrickplay')));
      expect(source, isNot(contains('_seekPreview case')));
      expect(source, isNot(contains('_media3Player?.seekPreview(target)')));
      expect(source, contains('await _seekWithPerformanceDiagnostics(target)'));
      final watchdog = source.substring(
        source.indexOf('Future<void> _checkPlaybackPerformance()'),
        source.indexOf('Future<void> _switchDecoder('),
      );
      expect(watchdog, contains('revision != _mediaOpenRevision'));
      expect(watchdog, contains('preferCompatibleStream: true'));
      expect(watchdog, isNot(contains('_switchDecoder(')));
      expect(watchdog, contains('widget.libraryPlayback != null'));
    },
  );
}
