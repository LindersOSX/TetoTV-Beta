import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:flutter/material.dart';

/// Shared guidance only; this never installs or approves example sources.
class StreamSourceSetupOptions extends StatelessWidget {
  const StreamSourceSetupOptions({super.key, this.firstRun = false});

  final bool firstRun;

  static const torrentDescription =
      'Add a torrent manifest, such as Torrentio, and connect a paid debrid service like TorBox or Real-Debrid.';
  static const directDescription =
      'Play torrent releases directly without a debrid service.';
  static const webDescription =
      'Connect a compatible HTTPS stream add-on to play in TetoTV without a debrid account.';
  static const pluginSteps =
      'Open Settings > Services > Manage sources to connect your HTTPS add-on.';
  static const localDescription =
      'Local files and personal libraries work without these streaming sources.';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _Method(
        icon: Icons.cloud_download_outlined,
        title: 'Debrid streaming',
        description: torrentDescription,
      ),
      Padding(
        padding: EdgeInsets.symmetric(vertical: firstRun ? 4 : 14),
        child: Divider(
          height: 1,
          color: TetoBoxStyle.outline(context.appPalette),
        ),
      ),
      const _Method(
        icon: Icons.public_rounded,
        title: 'Direct torrent',
        description: directDescription,
      ),
      if (FeatureAvailability.webStreams) ...[
        const SizedBox(height: 10),
        _Method(
          icon: Icons.language_rounded,
          title: 'HTTP stream add-ons',
          description: webDescription,
        ),
        if (!firstRun) ...[
          const SizedBox(height: 10),
          LocalizedText(
            pluginSteps,
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ],
      if (firstRun) ...[
        const SizedBox(height: 8),
        const _Method(
          icon: Icons.video_library_outlined,
          title: 'Local playback',
          description: localDescription,
        ),
      ],
    ],
  );
}

class _Method extends StatelessWidget {
  const _Method({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title, description;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 25, color: context.appPalette.accentBright),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocalizedText(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            LocalizedText(
              description,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
