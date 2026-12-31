import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/marketplace/presentation/source_links_dialog.dart';
import 'package:anime_tv/features/marketplace/presentation/source_pairing_dialog.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showHttpStreamAddonDialog(
  BuildContext context,
  WidgetRef ref, {
  HttpStreamAddon? replace,
}) async {
  final result = await showSourceLinksDialog(
    context,
    title: 'Connect HTTP stream add-on',
    instructions:
        'Paste your configured PenguPlay or compatible Stremio add-on link. Sign in with the provider first. Treat this personal link like a password. Your existing sources will not change.',
    inputLabel: 'Personal add-on link',
    keyboardTitle: 'Personal add-on link',
    hint: 'https://example.com/personal-config/manifest.json',
    actionLabel: 'Connect add-on',
  );
  if (result != null && context.mounted) {
    await ref
        .read(httpStreamAddonsProvider.notifier)
        .add(result.text, replace: replace);
  }
}

/// Shares the hub's focus graph. Only a redacted address is ever rendered in a
/// card or widget key; the private link appears only while the viewer enters it.
class HttpStreamAddonsPanel extends ConsumerWidget {
  const HttpStreamAddonsPanel({required this.focusFor, super.key});
  final FocusNode Function(String key, String label) focusFor;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(httpStreamAddonsProvider);
    final controller = ref.read(httpStreamAddonsProvider.notifier);
    final addFocus = focusFor('http-addon-add', 'Sources: Connect HTTP add-on');
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('HTTP stream add-ons'),
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Use your personal PenguPlay or compatible HTTP add-on alongside your existing sources. No debrid account is required for these streams.',
            ),
            style: TextStyle(color: context.appPalette.mutedText, height: 1.4),
          ),
          const SizedBox(height: 12),
          TetoRetryButton(
            key: const ValueKey('connect-http-addon'),
            label: state.busy ? 'Checking add-on…' : 'Connect HTTP add-on',
            icon: Icons.add_link_rounded,
            focusNode: addFocus,
            onPressed: () {
              if (!state.busy) {
                unawaited(showHttpStreamAddonDialog(context, ref));
              }
            },
          ),
          if (state.busy) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 10),
          TetoRetryButton(
            label: 'Add with phone',
            icon: Icons.smartphone_rounded,
            focusNode: focusFor(
              'http-addon-phone',
              'Sources: Add HTTP add-on with phone',
            ),
            onPressed: () => unawaited(showSourcePairingDialog(context)),
          ),
          if (state.message != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  context.tr(state.message!),
                  style: TextStyle(
                    color: state.failed
                        ? context.appPalette.accentBright
                        : context.appPalette.mutedText,
                  ),
                ),
              ),
            ),
          if (!ref.watch(settingsPreferencesProvider).webStreamsEnabled &&
              state.addons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Web Streams is disabled. Enable it to use your HTTP add-ons.',
              ),
            ),
            const SizedBox(height: 8),
            TetoRetryButton(
              label: 'Enable Web Streams',
              icon: Icons.play_circle_outline_rounded,
              focusNode: focusFor(
                'http-addon-enable-web',
                'Sources: Enable Web Streams',
              ),
              onPressed: () => unawaited(
                ref
                    .read(settingsPreferencesProvider.notifier)
                    .setWebStreamsEnabled(true),
              ),
            ),
          ],
          for (final addon in state.addons)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                key: ValueKey(addon.id),
                padding: const EdgeInsets.all(16),
                decoration: TetoBoxStyle.decoration(context.appPalette),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(addon.name),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      addon.displayAddress,
                      style: TextStyle(color: context.appPalette.mutedText),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      context.tr(addon.enabled ? 'Enabled' : 'Disabled'),
                      style: TextStyle(
                        color: addon.enabled
                            ? context.appPalette.accentBright
                            : context.appPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        TetoRetryButton(
                          label: 'Replace link',
                          icon: Icons.link_rounded,
                          focusNode: focusFor(
                            '${addon.id}:replace',
                            'Sources: Replace HTTP add-on link',
                          ),
                          onPressed: () => unawaited(
                            showHttpStreamAddonDialog(
                              context,
                              ref,
                              replace: addon,
                            ),
                          ),
                        ),
                        TetoRetryButton(
                          label: addon.enabled ? 'Disable' : 'Enable',
                          icon: Icons.power_settings_new_rounded,
                          focusNode: focusFor(
                            '${addon.id}:toggle',
                            'Sources: Toggle HTTP add-on',
                          ),
                          onPressed: () => unawaited(
                            controller.setEnabled(addon, !addon.enabled),
                          ),
                        ),
                        TetoRetryButton(
                          label: 'Remove',
                          icon: Icons.delete_outline_rounded,
                          focusNode: focusFor(
                            '${addon.id}:remove',
                            'Sources: Remove HTTP add-on',
                          ),
                          onPressed: () async {
                            await controller.remove(addon);
                            if (context.mounted) addFocus.requestFocus();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Personal links are hidden here and excluded from shareable presets. Full personal backups and local transfers can include them.',
            ),
            style: TextStyle(
              fontSize: 11,
              color: context.appPalette.mutedText,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
