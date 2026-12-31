import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:flutter/material.dart';

Future<HomeReleaseMode?> pickHomeReleaseMode(
  BuildContext context,
  HomeReleaseMode selected,
) => showTetoDialog<HomeReleaseMode>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: context.appPalette.surface,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Latest releases on Home'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Close'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final mode in HomeReleaseMode.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TvFocusable(
                  key: ValueKey('home-release-mode-${mode.name}'),
                  autofocus: mode == selected,
                  onPressed: () => Navigator.pop(context, mode),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: TetoBoxStyle.decoration(
                      context.appPalette,
                      focused: mode == selected,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          mode == selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 21,
                          color: context.appPalette.accentBright,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr(mode.label),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr(mode.description),
                                style: TextStyle(
                                  color: context.appPalette.mutedText,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  ),
);

/// Reused in Home and Display Studio. A single compact control, not another
/// filtering toolbar. Long translated labels can wrap on phones.
class HomeReleaseModeButton extends StatelessWidget {
  const HomeReleaseModeButton({
    required this.mode,
    required this.onChanged,
    this.focusNode,
    this.onKeyEvent,
    this.onFocusChanged,
    super.key,
  });
  final HomeReleaseMode mode;
  final ValueChanged<HomeReleaseMode> onChanged;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;
  final ValueChanged<bool>? onFocusChanged;

  @override
  Widget build(BuildContext context) => TvFocusable(
    focusNode: focusNode,
    onKeyEvent: onKeyEvent,
    onFocusChanged: onFocusChanged,
    onPressed: () async {
      final next = await pickHomeReleaseMode(context, mode);
      if (!context.mounted) return;
      if (next != null) onChanged(next);
      if (focusNode?.context != null) focusNode!.requestFocus();
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.tune_rounded,
            size: 17,
            color: context.appPalette.accentBright,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              context.tr(mode.label),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.appPalette.accentBright,
              ),
            ),
          ),
          const SizedBox(width: 3),
          Icon(
            Icons.expand_more_rounded,
            size: 17,
            color: context.appPalette.accentBright,
          ),
        ],
      ),
    ),
  );
}
