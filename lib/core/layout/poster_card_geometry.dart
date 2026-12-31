/// Canonical geometry used by the default TV catalog poster grid.
///
/// Home's Modern Layout shelves use the same calculation so poster thumbnails
/// cannot quietly drift away from Discovery or Search when a surface is tuned.
const double defaultPosterMaximumWidth = 150;
const double defaultPosterSpacing = 10;
const double defaultPosterHorizontalPadding = 8;
const double defaultPosterAspectRatio = .57;
// Reserve caption space independently of title wrapping or optional badges.
// Matching the outer card alone is not enough to keep the artwork uniform.
const double defaultPosterCaptionHeight = 60;
const double defaultPosterTitleHeight = 24;

/// Shared by Home and Manga; preserves Home's responsive/compact sizing.
({double width, double height}) homePosterCardGeometry({
  required double screenWidth,
  required double availableWidth,
  required bool compactWindow,
  required bool matchSearchDefault,
  required double compactness,
}) {
  ({double width, double height}) metrics(bool dense) {
    if (!dense && matchSearchDefault) {
      return defaultPosterCardGeometry(availableWidth);
    }
    if (screenWidth >= 1600) {
      return (width: dense ? 144 : 166, height: dense ? 238 : 278);
    }
    if (screenWidth >= 1200) {
      return (width: dense ? 118 : 138, height: dense ? 205 : 240);
    }
    return (
      width: dense ? (compactWindow ? 104 : 88) : (compactWindow ? 126 : 106),
      height: dense ? (compactWindow ? 198 : 170) : (compactWindow ? 238 : 205),
    );
  }

  final roomy = metrics(false);
  final compact = metrics(true);
  final factor = compactness.clamp(0.0, 1.0);
  return (
    width: roomy.width + (compact.width - roomy.width) * factor,
    height: roomy.height + (compact.height - roomy.height) * factor,
  );
}

({double width, double height}) defaultPosterCardGeometry(
  double availableWidth,
) {
  final gridWidth = (availableWidth - defaultPosterHorizontalPadding).clamp(
    0.0,
    double.infinity,
  );
  if (gridWidth <= 0) return (width: 0, height: 0);
  final calculatedCount =
      (gridWidth / (defaultPosterMaximumWidth + defaultPosterSpacing)).ceil();
  final count = calculatedCount < 1 ? 1 : calculatedCount;
  final width = (gridWidth - defaultPosterSpacing * (count - 1)) / count;
  return (width: width, height: width / defaultPosterAspectRatio);
}
