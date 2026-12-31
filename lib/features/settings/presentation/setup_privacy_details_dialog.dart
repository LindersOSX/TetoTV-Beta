import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const setupCrashReportingDetails =
    'Automatic crash reports start enabled on new installs and are optional. Existing installs keep their current choice. You can turn them off here or anytime in Settings. Every report uses advanced diagnostics: crash details, device capabilities, technical settings, extension details and up to 48 hours of saved technical history. Accounts, credentials, private links, media titles and files are excluded. Fatal crashes are sent after reopening the app when possible.';
const setupBetaCountDetails =
    'Shares only whether this Beta app process is active or has an MPV player open. A paused or loading player can still count as watching. No profile, title, episode, source, device ID, URL, or media information is sent. HTTPS and abuse limits may process your IP, but it is not stored in the presence record.';
const installationNoticeDetails =
    'TetoTV automatically reports first launch and installation changes using the app version, build and platform. This notice has no opt-out. No accounts, viewing activity or persistent device identifiers are included.';
const installationNoticeShort =
    'Automatic install/update notices: version, build and platform only. No opt-out.';

class SetupPrivacyDetailsDialog extends StatefulWidget {
  const SetupPrivacyDetailsDialog({required this.isBeta, super.key});
  final bool isBeta;

  @override
  State<SetupPrivacyDetailsDialog> createState() =>
      _SetupPrivacyDetailsDialogState();
}

class _SetupPrivacyDetailsDialogState extends State<SetupPrivacyDetailsDialog> {
  final _scroll = ScrollController();
  final _reading = FocusNode(debugLabel: 'setup.privacy.reading');
  final _close = FocusNode(debugLabel: 'setup.privacy.close');

  @override
  void dispose() {
    _scroll.dispose();
    _reading.dispose();
    _close.dispose();
    super.dispose();
  }

  KeyEventResult _handleReadingKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _close.requestFocus();
      return KeyEventResult.handled;
    }
    final direction = switch (key) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.pageDown => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.pageUp => -1,
      _ => 0,
    };
    if (direction == 0 || !_scroll.hasClients) return KeyEventResult.ignored;
    _scroll.jumpTo(
      (_scroll.offset + direction * _scroll.position.viewportDimension * .5)
          .clamp(0.0, _scroll.position.maxScrollExtent),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('setup-privacy-details-panel'),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    shape: TetoBoxStyle.shape(context.appPalette),
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 760,
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                TetoBackButton(
                  focusNode: _close,
                  autofocus: true,
                  onPressed: () => Navigator.of(context).pop(),
                  onKeyEvent: (_, event) {
                    if (event is! KeyUpEvent &&
                        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                            event.logicalKey ==
                                LogicalKeyboardKey.arrowRight)) {
                      _reading.requestFocus();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: LocalizedText(
                    'Privacy details',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: TetoBoxStyle.outline(context.appPalette), height: 1),
            const SizedBox(height: 16),
            Expanded(
              child: Focus(
                focusNode: _reading,
                onKeyEvent: _handleReadingKey,
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    key: const ValueKey('setup-privacy-details-scroll'),
                    controller: _scroll,
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _section(
                          'Automatic install and update notices',
                          installationNoticeDetails,
                        ),
                        const SizedBox(height: 24),
                        _section(
                          'Anonymous crash and error reports',
                          setupCrashReportingDetails,
                        ),
                        if (widget.isBeta) ...[
                          const SizedBox(height: 24),
                          _section(
                            'Anonymous Beta live count',
                            setupBetaCountDetails,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _section(String title, String body) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LocalizedText(
        title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      LocalizedText(body, style: const TextStyle(fontSize: 16, height: 1.5)),
    ],
  );
}
