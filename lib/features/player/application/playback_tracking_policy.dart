import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';

/// Both list membership and episode progress wait for the chosen timing.
/// Preparing a stream is never playback. Both engines require decoded video,
/// excluding buffering, provisional seeks, opens and teardown. A verified end
/// may arrive after the engine has stopped playing.
bool playbackCanStartTracking({
  required bool playing,
  required bool buffering,
  required bool decodedVideo,
  required bool opening,
  required bool closing,
  required bool provisionalSeek,
  required Duration position,
  required Duration duration,
  required TrackerUpdateThreshold threshold,
  bool playbackEnded = false,
}) =>
    (playing || playbackEnded) &&
    !buffering &&
    decodedVideo &&
    !opening &&
    !closing &&
    !provisionalSeek &&
    position > Duration.zero &&
    trackerUpdateThresholdReached(
      position: position,
      duration: duration,
      threshold: threshold,
      playbackEnded: playbackEnded,
    );
