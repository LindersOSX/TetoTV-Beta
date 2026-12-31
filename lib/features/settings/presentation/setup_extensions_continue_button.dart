import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One footer action: install the selection, then leave only after success.
class SetupExtensionsContinueButton extends StatelessWidget {
  const SetupExtensionsContinueButton({
    required this.controller,
    required this.onContinue,
    this.focusNode,
    this.idleLabel = 'Continue',
    this.enabled = true,
    this.busy = false,
    super.key,
  });

  final SetupExtensionSelectionController controller;
  final VoidCallback onContinue;
  final FocusNode? focusNode;
  final String idleLabel;
  final bool enabled;
  final bool busy;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (event.logicalKey != LogicalKeyboardKey.arrowUp) {
          return KeyEventResult.ignored;
        }
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          if (controller.focusCatalog()) return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TetoPanelButton(
        focusNode: focusNode,
        action: TetoPanelAction(
          label: controller.busy
              ? controller.status ?? 'Please wait…'
              : busy
              ? 'Please wait…'
              : controller.selectedCount > 0
              ? context.tr('Install & continue ({count})', {
                  'count': controller.selectedCount,
                })
              : idleLabel,
          icon: controller.busy || busy
              ? Icons.hourglass_top_rounded
              : controller.selectedCount > 0
              ? Icons.download_rounded
              : Icons.arrow_forward_rounded,
          primary: true,
          onPressed: () async {
            if (!enabled || busy || controller.busy) return;
            final success = await controller.installSelected();
            if (!context.mounted) return;
            if (success) {
              onContinue();
            } else {
              focusNode?.requestFocus();
            }
          },
        ),
      ),
    ),
  );
}
