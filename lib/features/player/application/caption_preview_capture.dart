import 'dart:typed_data';

/// Best-effort, memory-only capture of the active engine's video surface.
/// A protected surface, timeout or stale playback must never block the studio.
Future<Uint8List?> captureCaptionPreviewFrame({
  required Future<Uint8List?> Function() capture,
  required bool Function() isCurrent,
  Duration timeout = const Duration(seconds: 2),
}) async {
  if (!isCurrent()) return null;
  try {
    final bytes = await capture().timeout(timeout);
    if (!isCurrent() ||
        bytes == null ||
        bytes.isEmpty ||
        bytes.length > 8 * 1024 * 1024) {
      return null;
    }
    return bytes;
  } catch (_) {
    return null;
  }
}
