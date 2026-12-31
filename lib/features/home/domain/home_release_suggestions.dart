import 'package:anime_tv/features/catalog/domain/latest_release.dart';

/// Genre similarity is calculated on device. No profile, list or watch history
/// is uploaded to a recommendation service. Only normal catalog IDs are fetched.
class HomeReleaseTaste {
  const HomeReleaseTaste({
    this.genres = const {},
    this.excludedIds = const {},
    this.partial = false,
  });
  final Map<String, double> genres;
  final Set<int> excludedIds;
  final bool partial;
}

List<LatestRelease> suggestHomeReleases(
  Iterable<LatestRelease> candidates,
  HomeReleaseTaste taste, {
  required DateTime asOf,
  int limit = 20,
}) {
  double affinity(LatestRelease release) {
    final genres = release.anime.genres
        .map((genre) => genre.toLowerCase())
        .toSet();
    if (genres.isEmpty) return 0;
    final match = genres.fold<double>(
      0,
      (sum, genre) => sum + (taste.genres[genre] ?? 0),
    );
    return match / genres.length;
  }

  final result = mergeLatestReleases(candidates, asOf: asOf)
      .where(
        (release) =>
            !taste.excludedIds.contains(release.anime.id) &&
            affinity(release) > 0,
      )
      .toList();
  result.sort((left, right) {
    final similarity = affinity(right).compareTo(affinity(left));
    if (similarity != 0) return similarity;
    final date = right.releasedAt.compareTo(left.releasedAt);
    return date != 0 ? date : left.anime.id.compareTo(right.anime.id);
  });
  return List.unmodifiable(result.take(limit));
}
