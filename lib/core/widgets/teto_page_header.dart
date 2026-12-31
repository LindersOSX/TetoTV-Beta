import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:flutter/material.dart';

/// Page title and navigation shared by Settings tools and studios.
class TetoPageHeader extends StatelessWidget {
  const TetoPageHeader({
    required this.title,
    required this.onBack,
    this.subtitle,
    this.icon,
    this.action,
    this.backKey,
    this.backFocusNode,
    this.onBackKeyEvent,
    this.autofocusBack = false,
    this.stacked = false,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final String? subtitle;
  final IconData? icon;
  final Widget? action;
  final Key? backKey;
  final FocusNode? backFocusNode;
  final FocusOnKeyEventCallback? onBackKeyEvent;
  final bool autofocusBack;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final back = TetoBackButton(
      key: backKey,
      onPressed: onBack,
      focusNode: backFocusNode,
      onKeyEvent: onBackKeyEvent,
      autofocus: autofocusBack,
    );
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            context.tr(title),
            style: (stacked ? type.headlineMedium : type.headlineSmall)
                ?.copyWith(
                  color: context.appPalette.primaryText,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
        if (subtitle case final subtitle?)
          Text(
            context.tr(subtitle),
            style: type.bodyLarge?.copyWith(
              color: context.appPalette.mutedText,
            ),
          ),
      ],
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          back,
          const SizedBox(height: TetoUiSpace.control),
          copy,
          if (action != null) ...[
            const SizedBox(height: TetoUiSpace.compact),
            action!,
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final actionBelow = action != null && constraints.maxWidth < 540;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                back,
                const SizedBox(width: TetoUiSpace.control),
                if (icon case final icon?) ...[
                  Icon(icon, color: context.appPalette.accentBright),
                  const SizedBox(width: TetoUiSpace.compact),
                ],
                Expanded(child: copy),
                if (action != null && !actionBelow) ...[
                  const SizedBox(width: TetoUiSpace.control),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * .38,
                    ),
                    child: action!,
                  ),
                ],
              ],
            ),
            if (actionBelow) ...[
              const SizedBox(height: TetoUiSpace.compact),
              action!,
            ],
          ],
        );
      },
    );
  }
}
