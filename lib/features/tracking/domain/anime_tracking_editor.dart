import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';

/// Scores stay in the selected account's scale; they are never copied between
/// trackers or confused with a show's public community rating.
class AnimeScoreScale {
  const AnimeScoreScale({
    required this.label,
    required this.maximum,
    this.minimum = 1,
    this.step = 1,
    this.faces = false,
  });

  final String label;
  final double minimum;
  final double maximum;
  final double step;
  final bool faces;

  static const ten = AnimeScoreScale(label: '1–10', maximum: 10);
  static const kitsu = AnimeScoreScale(
    label: '1–10 · half points',
    maximum: 10,
    step: .5,
  );

  static AnimeScoreScale anilist(String format) => switch (format) {
    'POINT_100' => const AnimeScoreScale(label: '1–100', maximum: 100),
    'POINT_10_DECIMAL' => const AnimeScoreScale(
      label: '0.1–10 · decimal points',
      minimum: .1,
      maximum: 10,
      step: .1,
    ),
    'POINT_10' => ten,
    'POINT_5' => const AnimeScoreScale(label: '1–5 stars', maximum: 5),
    'POINT_3' => const AnimeScoreScale(
      label: 'Sad / Neutral / Happy',
      maximum: 3,
      faces: true,
    ),
    _ => throw StateError('AniList returned an unsupported score format.'),
  };

  void validate(double? score) {
    if (score == null) return;
    final units = (score - minimum) / step;
    if (!score.isFinite ||
        score < minimum ||
        score > maximum ||
        (units - units.round()).abs() > .00001) {
      throw ArgumentError('Choose a score supported by this tracker.');
    }
  }

  String display(double? score) {
    if (score == null) return 'Not rated';
    if (faces) {
      return switch (score.toInt()) {
        1 => 'Sad',
        2 => 'Neutral',
        3 => 'Happy',
        _ => 'Not rated',
      };
    }
    final value = score == score.roundToDouble()
        ? score.toInt().toString()
        : score.toStringAsFixed(1);
    return '$value / ${maximum.toInt()}';
  }

  double adjacent(double? score, int direction) {
    final value = score ?? (direction < 0 ? maximum + step : minimum - step);
    // Keep tenths exact so repeated D-pad adjustments do not accumulate error.
    return ((value + direction * step).clamp(minimum, maximum) * 10).round() /
        10;
  }
}

class AnimeTrackingEditorState {
  const AnimeTrackingEditorState({
    required this.scale,
    this.status,
    this.score,
  });
  final AnimeScoreScale scale;
  final TrackingListStatus? status;
  final double? score;
}

/// Stable catalog IDs only. Reading this surface never creates a list entry.
abstract interface class AnimeTrackingEditorRepository {
  Future<AnimeTrackingEditorState> readAnimeEditor(TrackingMediaIds ids);
  Future<void> updateAnimeScore({
    required TrackingMediaIds ids,
    required double? score,
    required AnimeScoreScale expectedScale,
  });
}

TrackingListStatus? parseEditorStatus(
  Object? value,
  Map<String, TrackingListStatus> statuses,
) {
  if (value == null) return null;
  final result = statuses[value];
  if (result == null) {
    throw StateError('The tracker returned an unknown status.');
  }
  return result;
}
