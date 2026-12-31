/// Shared seek verification for both built-in engines. A method reply only
/// acknowledges the command; it does not prove the timeline reached its target.
bool playerResumeSeekVerified({
  required Duration target,
  required Duration actual,
  Duration tolerance = const Duration(seconds: 2),
}) => (actual - target).abs() <= tolerance;

/// Bounded, cancellable checkpoint restoration. Cancellation never commits a
/// stale seek or consumes the next episode's inherited checkpoint.
Future<bool> restorePlayerResumePosition({
  required Duration target,
  required bool Function() isCurrent,
  required Duration Function() position,
  required Future<void> Function(Duration) seek,
  Future<void> Function(Duration)? wait,
}) async {
  final delay = wait ?? Future<void>.delayed;
  for (var attempt = 0; attempt < 3; attempt++) {
    if (!isCurrent()) return false;
    try {
      await seek(target);
    } catch (_) {
      // An index can become seekable after the first command was rejected.
    }
    if (!isCurrent()) return false;
    await delay(const Duration(milliseconds: 700));
    if (!isCurrent()) return false;
    if (playerResumeSeekVerified(target: target, actual: position())) {
      return true;
    }
  }
  return false;
}
