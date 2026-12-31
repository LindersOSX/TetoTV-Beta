import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:flutter/material.dart';

/// The same branding and setup badge across first-run and revisited setup.
class SetupBrandHeader extends StatelessWidget {
  const SetupBrandHeader({
    required this.showStatus,
    this.title = 'TetoTV',
    super.key,
  });

  final bool showStatus;
  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10)),
          child: Image.asset(
            'assets/branding/tetotv_icon.png',
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LocalizedText(
            title,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
        if (showStatus)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: TetoBoxStyle.decoration(palette, cornerRadius: 99),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 17, color: palette.accentBright),
                const SizedBox(width: 7),
                LocalizedText(
                  'Setup',
                  style: TextStyle(
                    color: palette.primaryText,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: .8,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
