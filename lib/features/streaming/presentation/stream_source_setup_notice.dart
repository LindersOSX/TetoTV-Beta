import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// One explanation of online source setup, shared by onboarding and settings.
/// This is guidance, not a playback gate: local files and personal libraries
/// remain usable without an online episode provider.
class StreamSourceSetupNotice extends StatelessWidget {
  const StreamSourceSetupNotice({this.showTitle = true, super.key});

  static const title = 'Streams need a source';
  static const message = FeatureAvailability.webStreams
      ? 'Add your own torrent manifest or compatible HTTPS stream add-on. You can also play from a linked debrid library.'
      : 'TetoTV does not include streams. Add a torrent manifest or use your linked debrid library.';
  static const pluginInstructions =
      'For plugins, add a repository, then install and enable a video provider in Browse. Adding a repository alone is not enough.';

  final bool showTitle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        Icons.info_outline_rounded,
        size: 19,
        color: context.appPalette.accentBright,
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showTitle) ...[
              const LocalizedText(
                title,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
            ],
            LocalizedText(
              message,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
