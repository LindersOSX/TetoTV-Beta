import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:flutter/material.dart';

/// Requests the only eligibility fact TetoTV retains for Discord linking.
/// No birth date, age, or location is collected.
Future<DiscordMinimumAgeConfirmation?> showDiscordMinimumAgeConfirmationDialog(
  BuildContext context,
) {
  return showTetoDialog<DiscordMinimumAgeConfirmation>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      backgroundColor: TetoBoxStyle.fill(context.appPalette),
      shape: TetoBoxStyle.shape(context.appPalette),
      title: Text(context.tr("Discord age requirement")),
      content: Text(
        context.tr(
          "I confirm I meet Discord's minimum age of at least 13, or the older minimum required where I live.",
        ),
      ),
      actions: [
        AccountPairingAction(
          key: const ValueKey('discord-age-cancel'),
          primary: false,
          label: 'Cancel',
          icon: Icons.close_rounded,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AccountPairingAction(
          key: const ValueKey('discord-age-confirm'),
          autofocus: true,
          label: 'I meet the requirement',
          icon: Icons.check_rounded,
          onPressed: () => Navigator.of(
            context,
          ).pop(const DiscordMinimumAgeConfirmation.current()),
        ),
      ],
    ),
  );
}
