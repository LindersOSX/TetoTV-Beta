import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter/material.dart';

/// The decision surface stays short; large inventories belong in the details
/// dialog rather than increasing the height of the import page.
class SettingsConfigReviewPanel extends StatelessWidget {
  const SettingsConfigReviewPanel({
    required this.preview,
    required this.applyPreferences,
    required this.onTogglePreferences,
    required this.onDetails,
    required this.onImport,
    required this.onCancel,
    required this.preferencesFocus,
    required this.detailsFocus,
    required this.importFocus,
    required this.cancelFocus,
    this.message,
    super.key,
  });

  final SettingsBackupPreview preview;
  final bool applyPreferences;
  final VoidCallback onTogglePreferences;
  final VoidCallback onDetails;
  final VoidCallback onImport;
  final VoidCallback onCancel;
  final FocusNode preferencesFocus;
  final FocusNode detailsFocus;
  final FocusNode importFocus;
  final FocusNode cancelFocus;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final theme = Theme.of(context).textTheme;
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            context.tr(
              preview.settingsCount == 1
                  ? '{count} setting'
                  : '{count} settings',
              {'count': preview.settingsCount},
            ),
            context.tr(
              preview.sourceCount == 1 ? '{count} source' : '{count} sources',
              {'count': preview.sourceCount},
            ),
          ].join(' • '),
          key: const ValueKey('config-review-counts'),
          style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (preview.hasExecutables || preview.reinstallCount > 0) ...[
          const SizedBox(height: 4),
          Text(
            context.tr(
              preview.hasExecutables
                  ? preview.extensionCount == 1
                        ? '{count} included extension'
                        : '{count} included extensions'
                  : '{count} extensions to reinstall',
              {
                'count': preview.hasExecutables
                    ? preview.extensionCount
                    : preview.reinstallCount,
              },
            ),
            style: theme.bodyLarge,
          ),
        ],
        const SizedBox(height: 10),
        Text(
          context.tr('Keeps your accounts and existing sources.'),
          style: theme.bodyMedium?.copyWith(color: palette.mutedText),
        ),
        if (message case final text?) ...[
          const SizedBox(height: 10),
          Text(context.tr(text), key: const ValueKey('backup-status')),
        ],
      ],
    );
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TetoPanelButton(
          key: const ValueKey('config-review-preferences'),
          focusNode: preferencesFocus,
          action: TetoPanelAction(
            label: applyPreferences
                ? 'Settings: Use config'
                : 'Settings: Keep mine',
            icon: Icons.tune_rounded,
            onPressed: onTogglePreferences,
          ),
        ),
        const SizedBox(height: 10),
        TetoPanelButton(
          key: const ValueKey('config-review-details'),
          focusNode: detailsFocus,
          action: TetoPanelAction(
            label: 'View config details',
            icon: Icons.description_outlined,
            onPressed: onDetails,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final import = TetoPanelButton(
              key: const ValueKey('config-review-import'),
              focusNode: importFocus,
              action: TetoPanelAction(
                label: 'Import settings',
                icon: Icons.restore_rounded,
                primary: true,
                onPressed: onImport,
              ),
            );
            final cancel = TetoPanelButton(
              key: const ValueKey('config-review-cancel'),
              focusNode: cancelFocus,
              action: TetoPanelAction(
                label: 'Cancel',
                icon: Icons.close_rounded,
                onPressed: onCancel,
              ),
            );
            if (constraints.maxWidth < 330) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [import, const SizedBox(height: 10), cancel],
              );
            }
            return Row(
              children: [
                Expanded(flex: 3, child: import),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: cancel),
              ],
            );
          },
        ),
      ],
    );
    return Container(
      key: const ValueKey('config-review-panel'),
      padding: const EdgeInsets.all(16),
      decoration: TetoBoxStyle.decoration(palette),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 600) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: summary),
                const SizedBox(width: 24),
                Expanded(child: controls),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [summary, const SizedBox(height: 16), controls],
          );
        },
      ),
    );
  }
}
