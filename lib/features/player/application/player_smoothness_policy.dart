/// Detect sustained rendering loss, not startup/seek/pause counter bursts.
/// Uses monotonic time and resets baselines across every excluded interval.
class PlayerSmoothnessPolicy {
  Duration? _lastTick;
  Duration? _activeSince;
  int? _lastDropped;
  int _badIntervals = 0;

  void reset() {
    _lastTick = null;
    _activeSince = null;
    _lastDropped = null;
    _badIntervals = 0;
  }

  bool observe({
    required Duration tick,
    required int? droppedFrames,
    required double? sourceFps,
    required bool eligible,
    double playbackRate = 1,
  }) {
    if (!eligible || droppedFrames == null || droppedFrames < 0) {
      reset();
      return false;
    }
    final previousTick = _lastTick;
    final previousDrops = _lastDropped;
    _activeSince ??= tick;
    _lastTick = tick;
    _lastDropped = droppedFrames;
    if (previousTick == null || previousDrops == null) return false;
    final elapsed = (tick - previousTick).inMilliseconds;
    if (elapsed < 1000 || elapsed > 10000 || droppedFrames < previousDrops) {
      reset();
      return false;
    }
    // Ignore the first five seconds of natural playback after startup/seeking.
    if (tick - _activeSince! <= const Duration(seconds: 5)) return false;
    final fps = sourceFps != null && sourceFps.isFinite && sourceFps > 0
        ? sourceFps.clamp(1, 240)
        : 24.0;
    final rate = playbackRate.isFinite && playbackRate > 0 ? playbackRate : 1.0;
    final expectedFrames = fps * rate * elapsed / 1000;
    final delta = droppedFrames - previousDrops;
    final bad = delta >= 8 && delta / expectedFrames >= .08;
    _badIntervals = bad ? _badIntervals + 1 : 0;
    if (_badIntervals < 2) return false;
    _badIntervals = 0;
    return true;
  }
}
