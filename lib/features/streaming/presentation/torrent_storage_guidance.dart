import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/streaming/data/direct_torrent_stream_resolver.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';

/// Provider-reported labels are only estimates. A batch's size is not the
/// selected episode's size, and the platform still decides whether to play.
int? estimatedSingleVideoBytes(ReleaseCandidate release) {
  if (release.isBatch) return null;
  final bytes = releaseSizeBytes(release);
  return bytes != null && bytes > 0 && bytes <= (1 << 50) ? bytes.ceil() : null;
}

int? estimatedTorrentStorageBytes(
  DirectTorrentCapability capability,
  ReleaseCandidate release,
) {
  final reserve = capability.reservedBytes;
  final buffer = capability.minimumBufferBytes;
  if (reserve == null || buffer == null) return null;
  if (buffer > 0) return buffer + reserve;
  final video = estimatedSingleVideoBytes(release);
  return video == null ? null : video + reserve;
}

int? smallerTorrentSizeLimit(
  DirectTorrentCapability capability,
  DirectTorrentStorageException failure,
  ReleaseCandidate? failed,
) {
  // Every file needs the same minimum buffer. Filtering small files cannot
  // fix a device that cannot allocate it.
  if (failure.boundedBuffer || (capability.minimumBufferBytes ?? 0) > 0) {
    return null;
  }
  final maxFile = capability.maximumFileBytes;
  if (failure.fileLimit) return maxFile > 0 ? maxFile : null;
  final free = failure.availableBytes ?? capability.availableBytes;
  final reserve = capability.reservedBytes;
  if (free != null && reserve != null) {
    final budget = free - reserve;
    if (budget <= 0) return null;
    return maxFile > 0 && maxFile < budget ? maxFile : budget;
  }
  final size = failed == null ? null : estimatedSingleVideoBytes(failed);
  return size != null && size > 1 ? size - 1 : null;
}

bool isWithinTorrentSizeLimit(ReleaseCandidate release, int limit) {
  final size = estimatedSingleVideoBytes(release);
  return size != null && size <= limit;
}

String torrentStorageSizeLabel(int bytes) {
  const mib = 1024 * 1024;
  const gib = 1024 * mib;
  if (bytes >= gib) return '${(bytes / gib).toStringAsFixed(2)} GB';
  return '${(bytes / mib).toStringAsFixed(bytes < mib ? 2 : 0)} MB';
}
