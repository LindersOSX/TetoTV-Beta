import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final releaseReinstallLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (_) => AndroidTvBridge.instance.openExternalWebPage,
);

/// Guidance only. Never uninstalls the app or bypasses Android's version check.
Future<void> showAppReleaseReinstallGuide(
  BuildContext context, {
  required AppReleaseInfo release,
  required AppUpdateChannel channel,
}) async {
  final repository = channel == AppUpdateChannel.beta
      ? tetoTvBetaReleaseRepository
      : tetoTvPublicReleaseRepository;
  final page = Uri.https(
    'github.com',
    '/$repository/releases/tag/${release.tagName}',
  );
  while (true) {
    if (!context.mounted) return;
    final action = await showTetoDialog<String>(
      context: context,
      builder: (dialogContext) => TetoDialogPanel(
        key: const ValueKey('app-release-reinstall-guide'),
        title: 'Install an older version',
        icon: Icons.history_rounded,
        message:
            'Android cannot install a lower build over this app. Back up your settings before uninstalling. Uninstalling removes local app data and may remove downloaded media.',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              channel.versionLabel(release.version),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            const LocalizedText(
              '1. Export your settings to a file outside the app.',
            ),
            const SizedBox(height: 8),
            const LocalizedText(
              '2. Download the older APK from its GitHub release page.',
            ),
            const SizedBox(height: 8),
            const LocalizedText(
              '3. Uninstall TetoTV, install the older APK, then import your backup.',
            ),
            const SizedBox(height: 12),
            const LocalizedText(
              'Older versions may not support every setting in a newer backup. TetoTV will not uninstall itself.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              page.toString(),
              key: const ValueKey('older-release-page'),
            ),
          ],
        ),
        actions: [
          TetoPanelAction(
            label: 'Close',
            icon: Icons.close_rounded,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          TetoPanelAction(
            label: 'Back up settings',
            icon: Icons.save_alt_rounded,
            onPressed: () => Navigator.of(dialogContext).pop('backup'),
          ),
          TetoPanelAction(
            label: 'Open release page',
            icon: Icons.open_in_new_rounded,
            primary: true,
            onPressed: () => Navigator.of(dialogContext).pop('release'),
          ),
        ],
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'backup') {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SettingsBackupScreen()),
      );
    } else if (action == 'release') {
      var opened = false;
      try {
        opened = await ProviderScope.containerOf(
          context,
          listen: false,
        ).read(releaseReinstallLauncherProvider)(page);
      } catch (_) {
        // Keep a selectable URL available on devices without a browser.
      }
      if (opened || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedText(
            'Could not open the browser. Copy the release link from this guide.',
          ),
        ),
      );
    }
  }
}
