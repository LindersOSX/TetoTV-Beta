import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/copyable_code_interaction.dart';
import 'package:anime_tv/core/widgets/copyable_qr_interaction.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/features/settings/presentation/setup_brand_header.dart';
import 'package:flutter/material.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Presentation-only focus targets. Provider polling and credentials stay in
/// each provider's existing controller; these widgets never start a login.
class AccountPairingFocus {
  AccountPairingFocus({FocusNode? back, FocusNode? action, FocusNode? input})
    : back = back ?? FocusNode(debugLabel: 'account-pairing.back'),
      action = action ?? FocusNode(debugLabel: 'account-pairing.action'),
      input = input ?? FocusNode(debugLabel: 'account-pairing.input'),
      _ownsBack = back == null,
      _ownsAction = action == null,
      _ownsInput = input == null;

  final FocusNode back;
  final FocusNode action;
  final FocusNode input;
  final code = FocusNode(debugLabel: 'account-pairing.code');
  final qr = FocusNode(debugLabel: 'account-pairing.qr');
  final bool _ownsBack;
  final bool _ownsAction;
  final bool _ownsInput;

  void reveal(FocusNode target) =>
      requestTvFocusAndReveal(target, towardEnd: target != back);

  void enterContent() {
    for (final target in [input, code, action, qr]) {
      if (target.context != null && target.canRequestFocus) {
        reveal(target);
        return;
      }
    }
  }

  void dispose() {
    if (_ownsBack) back.dispose();
    if (_ownsAction) action.dispose();
    if (_ownsInput) input.dispose();
    code.dispose();
    qr.dispose();
  }
}

/// The same branded, scrollable canvas for every standalone account flow.
class AccountPairingScaffold extends StatefulWidget {
  const AccountPairingScaffold({
    required this.title,
    required this.focus,
    required this.onBack,
    required this.child,
    required this.focusRevision,
    this.focusAction = false,
    this.backKey,
    super.key,
  });

  final String title;
  final AccountPairingFocus focus;
  final VoidCallback onBack;
  final Widget child;
  final Object focusRevision;
  final bool focusAction;
  final Key? backKey;

  @override
  State<AccountPairingScaffold> createState() => _AccountPairingScaffoldState();
}

class _AccountPairingScaffoldState extends State<AccountPairingScaffold> {
  @override
  void initState() {
    super.initState();
    _restoreStageFocus();
  }

  @override
  void didUpdateWidget(covariant AccountPairingScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRevision != widget.focusRevision ||
        oldWidget.focusAction != widget.focusAction) {
      _restoreStageFocus();
    }
  }

  void _restoreStageFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = widget.focusAction
          ? widget.focus.action
          : widget.focus.back;
      if (target.context != null) widget.focus.reveal(target);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.appPalette.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, viewport) {
          final compact = viewport.maxWidth < 600;
          final short = viewport.maxHeight < 540;
          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 36,
              vertical: short ? 12 : 24,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  children: [
                    Row(
                      children: [
                        TetoBackButton(
                          key: widget.backKey,
                          focusNode: widget.focus.back,
                          onKeyEvent: (_, event) =>
                              handleTvDirectionalFocusEvent(
                                event,
                                TvDirectionalFocusCallbacks(
                                  down: widget.focus.enterContent,
                                  right: widget.focus.enterContent,
                                ),
                              ),
                          onPressed: widget.onBack,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: SetupBrandHeader(
                            showStatus: false,
                            title: widget.title,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: short ? 16 : 24),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, content) => SingleChildScrollView(
                          key: const ValueKey('account-pairing-scroll'),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (content.maxHeight - 8).clamp(
                                0,
                                double.infinity,
                              ),
                            ),
                            child: Center(child: widget.child),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class AccountPairingPanel extends StatelessWidget {
  const AccountPairingPanel({
    required this.child,
    this.maxWidth = 900,
    this.framed = true,
    super.key,
  });
  final Widget child;
  final double maxWidth;
  // Forms and pairing codes stay framed; standalone status messages do not.
  final bool framed;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(maxWidth: maxWidth),
    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 20 : 28),
    decoration: framed ? TetoBoxStyle.decoration(context.appPalette) : null,
    child: child,
  );
}

class AccountPairingBadge extends StatelessWidget {
  const AccountPairingBadge({
    required this.label,
    this.icon = Icons.sync_rounded,
    super.key,
  });
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: TetoBoxStyle.decoration(
      context.appPalette,
      color: Color.alphaBlend(
        context.appPalette.accent.withValues(alpha: .08),
        TetoBoxStyle.fill(context.appPalette),
      ),
      cornerRadius: 99,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: context.appPalette.accentBright),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            context.tr(label),
            style: TextStyle(
              color: context.appPalette.primaryText,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class AccountPairingAction extends StatelessWidget {
  const AccountPairingAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    this.onKeyEvent,
    this.autofocus = false,
    this.primary = true,
    this.busy = false,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;
  final bool autofocus;
  final bool primary;
  // Keep an in-flight action reachable so repeated Select cannot activate a
  // newly focused Back button. It ignores activation but still has D-pad exits.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      autofocus: autofocus,
      enabled: busy || onPressed != null,
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      onPressed: onPressed ?? () {},
      focusScale: 1,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: TetoBoxStyle.decoration(
          palette,
          color: onPressed == null || !primary
              ? TetoBoxStyle.fill(palette)
              : palette.accent,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color: onPressed == null
                  ? palette.mutedText
                  : primary
                  ? contrastForeground(palette.accent)
                  : palette.primaryText,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                context.tr(label),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onPressed == null
                      ? palette.mutedText
                      : primary
                      ? contrastForeground(palette.accent)
                      : palette.primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loading, approval, expiry, failure and success share an unframed layout.
class AccountPairingStatusPanel extends StatelessWidget {
  const AccountPairingStatusPanel({
    required this.title,
    required this.body,
    required this.focus,
    this.icon = Icons.link_rounded,
    this.busy = false,
    this.error = false,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.refresh_rounded,
    this.actionKey,
    super.key,
  });
  final String title;
  final String body;
  final AccountPairingFocus focus;
  final IconData icon;
  final bool busy;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData actionIcon;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) => AccountPairingPanel(
    maxWidth: 720,
    framed: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(
              color: context.appPalette.accentBright,
            ),
          )
        else
          Icon(
            icon,
            size: 64,
            color: error
                ? Theme.of(context).colorScheme.error
                : context.appPalette.accentBright,
          ),
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Text(
            context.tr(title),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.tr(body),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.appPalette.mutedText, height: 1.5),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 24),
          AccountPairingAction(
            key: actionKey,
            focusNode: focus.action,
            label: actionLabel!,
            icon: actionIcon,
            onPressed: onAction,
            onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
              event,
              TvDirectionalFocusCallbacks(
                up: () => focus.reveal(focus.back),
                left: () => focus.reveal(focus.back),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Scannable QR on TV, readable code first on phones. URLs and codes are
/// supplied by validated provider sessions, never rebuilt or logged here.
class DesktopPairingBrowserAction extends StatelessWidget {
  const DesktopPairingBrowserAction({required this.uri, super.key});
  final Uri uri;
  @override
  Widget build(BuildContext context) {
    if (!PlatformCapabilities.windows) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: AccountPairingAction(
        label: 'Open on this PC',
        icon: Icons.open_in_browser_rounded,
        primary: false,
        onPressed: () async {
          try {
            if (await WindowsDesktopBridge.openWebPage(uri)) return;
          } catch (_) {
            /* Show a fixed, credential-free explanation. */
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: LocalizedText(
                  'No browser could open the account page. Copy the pairing link and open it in your browser.',
                ),
              ),
            );
          }
        },
      ),
    );
  }
}

class AccountPairingDevicePanel extends StatelessWidget {
  const AccountPairingDevicePanel({
    required this.providerName,
    required this.code,
    required this.verificationUri,
    required this.displayUri,
    required this.expiresAt,
    required this.focus,
    required this.body,
    this.qrSemanticsLabel,
    this.qrKey,
    this.codeKey,
    this.codeCopiedMessage,
    this.notice,
    this.help,
    super.key,
  });
  final String providerName;
  final String code;
  final Uri verificationUri;
  final Uri displayUri;
  final DateTime expiresAt;
  final AccountPairingFocus focus;
  final String body;
  final String? qrSemanticsLabel;
  final Key? qrKey;
  final Key? codeKey;
  final String? codeCopiedMessage;
  final String? notice;
  final String? help;

  @override
  Widget build(BuildContext context) => AccountPairingPanel(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 650;
        final minutes = (expiresAt.difference(DateTime.now()).inSeconds / 60)
            .ceil()
            .clamp(1, 1440);
        void back() => focus.reveal(focus.back);
        void codeFocus() => focus.reveal(focus.code);
        void qrFocus() => focus.reveal(focus.qr);
        void scrollDown() {
          final position = Scrollable.maybeOf(context)?.position;
          if (position == null || !position.hasContentDimensions) return;
          position.animateTo(
            (position.pixels + 140).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
          );
        }

        final qr = Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
            event,
            TvDirectionalFocusCallbacks(
              up: compact ? codeFocus : back,
              left: back,
              right: codeFocus,
              down: scrollDown,
            ),
          ),
          child: CopyableQrInteraction(
            focusNode: focus.qr,
            data: verificationUri.toString(),
            semanticsLabel:
                qrSemanticsLabel ??
                context.tr('QR code for {value1}', {'value1': providerName}),
            confirmationMessage: context.tr('{value1} pairing link copied.', {
              'value1': providerName,
            }),
            child: Container(
              key: qrKey,
              width: compact ? 180 : 220,
              height: compact ? 180 : 220,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
              ),
              child: QrImageView(
                data: verificationUri.toString(),
                semanticsLabel:
                    qrSemanticsLabel ??
                    context.tr('QR code for {value1}', {
                      'value1': providerName,
                    }),
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.Q,
                padding: EdgeInsets.zero,
                eyeStyle: const QrEyeStyle(color: Colors.black),
                dataModuleStyle: const QrDataModuleStyle(color: Colors.black),
              ),
            ),
          ),
        );
        final instructions = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AccountPairingBadge(label: 'WAITING FOR APPROVAL'),
            const SizedBox(height: 16),
            Text(
              context.tr(
                PlatformCapabilities.windows
                    ? 'Approve in your browser'
                    : 'Scan with your phone',
              ),
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            DesktopPairingBrowserAction(uri: verificationUri),
            Text(
              context.tr('Or open {value1} and enter:', {'value1': displayUri}),
              style: TextStyle(
                color: context.appPalette.mutedText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                event,
                TvDirectionalFocusCallbacks(
                  up: back,
                  left: compact ? back : qrFocus,
                  right: compact ? qrFocus : () {},
                  down: compact ? qrFocus : scrollDown,
                ),
              ),
              child: CopyableCodeInteraction(
                focusNode: focus.code,
                code: code,
                semanticsLabel: context.tr(
                  '{value1} one-time pairing code {value2}',
                  {'value1': providerName, 'value2': code},
                ),
                confirmationMessage: codeCopiedMessage == null
                    ? context.tr('{value1} pairing code copied.', {
                        'value1': providerName,
                      })
                    : context.tr(codeCopiedMessage!),
                child: Container(
                  key: codeKey,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: TetoBoxStyle.decoration(context.appPalette),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      code,
                      maxLines: 1,
                      style: TextStyle(
                        color: context.appPalette.primaryText,
                        fontSize: compact ? 28 : 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              context.tr(body),
              style: TextStyle(
                color: context.appPalette.mutedText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'This one-time code expires in about {minutes} minutes.',
                {'minutes': minutes},
              ),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 12,
              ),
            ),
          ],
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              instructions,
              const SizedBox(height: 24),
              Align(child: qr),
            ] else
              Row(
                children: [
                  qr,
                  const SizedBox(width: 32),
                  Expanded(child: instructions),
                ],
              ),
            if (notice != null) ...[
              const SizedBox(height: 20),
              AccountPairingNotice(message: notice!),
            ],
            if (help != null) ...[
              const SizedBox(height: 16),
              Text(
                context.tr(help!),
                style: TextStyle(
                  color: context.appPalette.mutedText,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class AccountPairingNotice extends StatelessWidget {
  const AccountPairingNotice({
    required this.message,
    this.error = false,
    super.key,
  });
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.cloud_sync_outlined,
            color: error
                ? Theme.of(context).colorScheme.error
                : context.appPalette.accentBright,
            size: 21,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              context.tr(message),
              style: TextStyle(
                color: context.appPalette.primaryText,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
