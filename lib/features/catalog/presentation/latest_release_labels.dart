import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:flutter/widgets.dart';

String latestReleaseEpisodeLabel(BuildContext context, LatestRelease release) =>
    release.kind == LatestReleaseKind.movies
    ? context.tr('Movie')
    : release.episode != null
    ? context.tr('Episode {episode}', {'episode': release.episode!})
    : context.tr('Special');

String latestReleaseTimeLabel(
  BuildContext context,
  LatestRelease release, {
  DateTime? now,
}) {
  if (release.dateOnly) {
    return context.tr('Premiered {date}', {
      'date': TetoLocalizations.of(
        context,
      ).date(release.releasedAt, short: true, localTime: false),
    });
  }
  final age = (now ?? DateTime.now()).difference(release.releasedAt);
  if (age.inMinutes < 1) return context.tr('Just aired');
  if (age.inHours < 1) {
    return context.tr('Aired {count}m ago', {'count': age.inMinutes});
  }
  if (age.inDays < 1) {
    return context.tr('Aired {count}h ago', {'count': age.inHours});
  }
  return context.tr('Aired {date}', {
    'date': TetoLocalizations.of(context).date(release.releasedAt, short: true),
  });
}
