import 'dart:async';

import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timingKey = 'tracking_episode_update_threshold';

  SettingsPreferencesController controller(Map<String, String> values) {
    final result = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => values[key],
      writeValue: (key, value) async => values[key] = value,
    );
    addTearDown(result.dispose);
    return result;
  }

  test(
    '75% is the missing-value default and saved choices survive retired migration',
    () async {
      for (final old in [
        null,
        'playbackStart',
        'halfway',
        'threeQuarters',
        'nearlyFinished',
        'episodeEnd',
      ]) {
        final values = <String, String>{timingKey: ?old};
        final initial = controller(values);
        await initial.load();
        expect(
          initial.state.trackerUpdateThreshold,
          old == null
              ? TrackerUpdateThreshold.threeQuarters
              : TrackerUpdateThreshold.values.byName(old),
        );
        expect(values[timingKey], old);
        expect(values[trackerPlaybackStartMigration1080Key], 'true');

        for (final selected in TrackerUpdateThreshold.values) {
          await initial.setTrackerUpdateThreshold(selected);
          final restarted = controller(values);
          await restarted.load();
          await restarted.load();
          expect(
            restarted.state.trackerUpdateThreshold,
            selected,
            reason: 'old: $old',
          );
          expect(values[timingKey], selected.name);
        }
      }
    },
  );

  test(
    'an explicit timing/player choice before load survives startup and restart',
    () async {
      final values = <String, String>{timingKey: 'nearlyFinished'};
      final initial = controller(values);
      await initial.setTrackerUpdateThreshold(TrackerUpdateThreshold.halfway);
      await initial.setPreferredPlayer(PreferredPlayer.mpv);
      await initial.setMedia3SurfaceViewEnabled(false);
      await initial.load();
      final restarted = controller(values);
      await restarted.load();
      expect(
        restarted.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.halfway,
      );
      expect(restarted.state.preferredPlayer, PreferredPlayer.mpv);
      expect(restarted.state.media3SurfaceViewEnabled, isFalse);
    },
  );

  test(
    'a choice while encrypted reads are pending wins over migration',
    () async {
      final gate = Completer<void>();
      final reading = Completer<void>();
      final values = <String, String>{
        timingKey: 'nearlyFinished',
        'player_preferred_engine': 'media3',
      };
      final initial = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (key) async {
          final snapshot = values[key];
          if (!reading.isCompleted) reading.complete();
          await gate.future;
          return snapshot;
        },
        writeValue: (key, value) async => values[key] = value,
      );
      addTearDown(initial.dispose);
      final loading = initial.load();
      await reading.future;
      await initial.setTrackerUpdateThreshold(
        TrackerUpdateThreshold.episodeEnd,
      );
      await initial.setPreferredPlayer(PreferredPlayer.mpv);
      gate.complete();
      await loading;
      expect(
        initial.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.episodeEnd,
      );
      expect(initial.state.preferredPlayer, PreferredPlayer.mpv);
      final restarted = controller(values);
      await restarted.load();
      expect(
        restarted.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.episodeEnd,
      );
      expect(restarted.state.preferredPlayer, PreferredPlayer.mpv);
    },
  );

  test(
    'failed threshold or marker reads do not acknowledge the retired migration',
    () async {
      for (final failedKey in [
        timingKey,
        trackerPlaybackStartMigration1080Key,
      ]) {
        final values = <String, String>{timingKey: 'halfway'};
        var fail = true;
        final initial = SettingsPreferencesController(
          const FlutterSecureStorage(),
          readValue: (key) async {
            if (fail && key == failedKey) throw StateError('unavailable');
            return values[key];
          },
          writeValue: (key, value) async => values[key] = value,
        );
        addTearDown(initial.dispose);
        await initial.load();
        expect(values[trackerPlaybackStartMigration1080Key], isNull);
        expect(values[timingKey], 'halfway');
        fail = false;
        await initial.load();
        expect(values[trackerPlaybackStartMigration1080Key], 'true');
        expect(values[timingKey], 'halfway');
      }
    },
  );

  test(
    'a failed acknowledgment write does not commit its marker or change timing',
    () async {
      final values = <String, String>{timingKey: 'halfway'};
      var fail = true;
      final initial = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (key) async => values[key],
        writeValue: (key, value) async {
          if (fail && key == trackerPlaybackStartMigration1080Key) {
            throw StateError('unavailable');
          }
          values[key] = value;
        },
      );
      addTearDown(initial.dispose);
      await initial.load();
      expect(values[trackerPlaybackStartMigration1080Key], isNull);
      expect(values[timingKey], 'halfway');
      fail = false;
      await initial.load();
      expect(values[trackerPlaybackStartMigration1080Key], 'true');
      expect(values[timingKey], 'halfway');
    },
  );

  test(
    'a malformed saved threshold falls back to 75% and manual Start survives restart',
    () async {
      final values = <String, String>{timingKey: 'invalid'};
      final initial = controller(values);
      expect(
        initial.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.threeQuarters,
      );
      await initial.load();
      expect(
        initial.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.threeQuarters,
      );
      await initial.setTrackerUpdateThreshold(
        TrackerUpdateThreshold.playbackStart,
      );
      final restarted = controller(values);
      await restarted.load();
      expect(
        restarted.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.playbackStart,
      );
    },
  );
}
