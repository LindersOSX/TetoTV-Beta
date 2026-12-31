import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopPreferencesPanel extends ConsumerWidget {
  const DesktopPreferencesPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(desktopPreferencesProvider);
    final bindings = DesktopShortcutScope.bindingsOf(context);
    String hint(String title, DesktopShortcutAction action) =>
        bindings[action] == null
        ? context.tr(title)
        : '${context.tr(title)} (${bindings[action]!.label})';
    Future<void> save({bool? closeToTray}) async {
      try {
        await ref
            .read(desktopPreferencesProvider.notifier)
            .update(closeToTray: closeToTray);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr('Could not save display preferences. Try again.'),
              ),
            ),
          );
        }
      }
    }

    Future<void> zoom(int direction) async {
      try {
        await ref
            .read(desktopPreferencesProvider.notifier)
            .changeUiScale(direction);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr('Could not save display preferences. Try again.'),
              ),
            ),
          );
        }
      }
    }

    return Container(
      key: const ValueKey('windows-desktop-preferences'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.appPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.appPalette.mutedText.withValues(alpha: .18),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile.adaptive(
              key: const ValueKey('windows-close-to-tray'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(
                context.tr('Keep downloads running when closing the window'),
              ),
              subtitle: Text(
                context.tr(
                  'Close hides TetoTV in the tray. Right-click its tray icon to quit. Off by default.',
                ),
              ),
              secondary: const Icon(Icons.downloading_rounded),
              value: value.closeToTray,
              onChanged: value.loaded
                  ? (enabled) => save(closeToTray: enabled)
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(context.tr('Interface size')),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: hint('Smaller', DesktopShortcutAction.zoomOut),
                        onPressed: value.loaded && value.uiScale > .75
                            ? () => zoom(-1)
                            : null,
                        icon: const Icon(Icons.remove_rounded, size: 19),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${(value.uiScale * 100).round()}%',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: hint('Larger', DesktopShortcutAction.zoomIn),
                        onPressed: value.loaded && value.uiScale < 2
                            ? () => zoom(1)
                            : null,
                        icon: const Icon(Icons.add_rounded, size: 19),
                      ),
                      TextButton(
                        onPressed: value.loaded && value.uiScale != 1
                            ? () => zoom(0)
                            : null,
                        child: Text(
                          hint('Reset', DesktopShortcutAction.zoomReset),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                context.tr(
                  'Saved on this PC only. TetoTV keeps its TV-style interface.',
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: context.appPalette.mutedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
