import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/all_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/simkl_account_controller.dart';
import 'package:anime_tv/features/settings/application/torbox_settings_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<bool?> showSetupDebridKeyDialog(
  BuildContext context,
  DebridService service,
) => showTetoDialog<bool>(
  context: context,
  blurBackground: false,
  builder: (_) => Consumer(
    builder: (context, ref, _) => SetupCredentialDialog(
      providerName: service.displayName,
      tracking: false,
      onConnect: (key) => switch (service) {
        DebridService.realDebrid =>
          ref
              .read(realDebridSettingsControllerProvider.notifier)
              .saveAndValidate(key),
        DebridService.torBox =>
          ref
              .read(torBoxSettingsControllerProvider.notifier)
              .saveAndValidate(key),
        DebridService.allDebrid =>
          ref
              .read(allDebridSettingsControllerProvider.notifier)
              .saveAndValidate(key),
        DebridService.premiumize =>
          ref
              .read(premiumizeSettingsControllerProvider.notifier)
              .saveAndValidate(key),
      },
    ),
  ),
);

Future<bool?> showSetupTrackingTokenDialog(
  BuildContext context,
  TrackingProvider provider,
) => showTetoDialog<bool>(
  context: context,
  blurBackground: false,
  builder: (_) => Consumer(
    builder: (context, ref, _) => SetupCredentialDialog(
      providerName: provider.displayName,
      tracking: true,
      onConnectSession: provider == TrackingProvider.kitsu
          ? (token, refreshToken, expiresAt) async {
              final accounts = ref.read(
                trackingAccountsControllerProvider.notifier,
              );
              if (!await accounts.validateToken(provider, token)) return false;
              await accounts.saveTokenSet(
                provider,
                accessToken: token,
                refreshToken: refreshToken,
                expiresAt: expiresAt,
              );
              return true;
            }
          : null,
      onConnect: (token) async {
        if (provider == TrackingProvider.kitsu) return false;
        final accounts = ref.read(trackingAccountsControllerProvider.notifier);
        if (provider == TrackingProvider.simkl) {
          // Use the existing validated import path: SIMKL credentials require
          // their matching public application ID, not a bare token write.
          await ref
              .read(simklAccountControllerProvider.notifier)
              .saveImportedToken(token);
          await accounts.load();
        } else {
          if (!await accounts.validateToken(provider, token)) return false;
          await accounts.save(provider, token);
        }
        return true;
      },
    ),
  ),
);

/// Uses the existing secure-storage validation paths. Raw credentials and
/// provider error messages never enter setup copy, diagnostics, or routing.
class SetupCredentialDialog extends StatefulWidget {
  const SetupCredentialDialog({
    required this.providerName,
    required this.tracking,
    required this.onConnect,
    this.onConnectSession,
    super.key,
  });
  final String providerName;
  final bool tracking;
  final Future<bool> Function(String) onConnect;
  final Future<bool> Function(String, String, DateTime)? onConnectSession;

  @override
  State<SetupCredentialDialog> createState() => _SetupCredentialDialogState();
}

class _SetupCredentialDialogState extends State<SetupCredentialDialog> {
  final _controller = TextEditingController();
  final _refreshController = TextEditingController();
  final _expiryController = TextEditingController();
  final _inputFocus = FocusNode(debugLabel: 'setup.credential.input');
  final _refreshFocus = FocusNode(debugLabel: 'setup.credential.refresh');
  final _expiryFocus = FocusNode(debugLabel: 'setup.credential.expiry');
  final _connectFocus = FocusNode(debugLabel: 'setup.credential.connect');
  final _cancelFocus = FocusNode(debugLabel: 'setup.credential.cancel');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.clear();
    _controller.dispose();
    _refreshController.clear();
    _refreshController.dispose();
    _expiryController.clear();
    _expiryController.dispose();
    _inputFocus.dispose();
    _refreshFocus.dispose();
    _expiryFocus.dispose();
    _connectFocus.dispose();
    _cancelFocus.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final credential = _controller.text.trim();
    if (credential.isEmpty || credential.length > 4096) {
      setState(() => _error = 'Enter a valid API key or access token.');
      _inputFocus.requestFocus();
      return;
    }
    final refreshToken = _refreshController.text.trim();
    final expiryText = _expiryController.text.trim();
    final expiresAt = DateTime.tryParse(expiryText)?.toUtc();
    if (widget.onConnectSession != null &&
        (refreshToken.isEmpty ||
            refreshToken.length > 4096 ||
            !expiryText.endsWith('Z') ||
            expiresAt == null ||
            !expiresAt.isAfter(DateTime.now().toUtc()) ||
            expiresAt.isAfter(
              DateTime.now().toUtc().add(const Duration(days: 3650)),
            ))) {
      setState(
        () => _error =
            'Enter a refresh token and a valid future expiry time in UTC.',
      );
      (refreshToken.isEmpty ? _refreshFocus : _expiryFocus).requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var success = false;
    try {
      final connectSession = widget.onConnectSession;
      success = connectSession != null
          ? await connectSession(credential, refreshToken, expiresAt!)
          : await widget.onConnect(credential);
    } catch (_) {
      // Network/authentication exceptions may include secret request data.
    }
    if (!mounted) return;
    if (success) {
      _controller.clear();
      _refreshController.clear();
      _expiryController.clear();
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error =
            'Could not verify this credential. Check it and try again, or connect by QR.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          child: SetupPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SetupSectionHeading(
                  icon: Icons.key_rounded,
                  title: context.tr('Connect {provider}', {
                    'provider': widget.providerName,
                  }),
                  subtitle: widget.onConnectSession != null
                      ? 'For Kitsu, enter your access token, refresh token, and expiry time. QR sign-in is still available.'
                      : widget.tracking
                      ? 'Enter an access token from your tracking account. Do not enter your password. QR sign-in is still available.'
                      : 'Enter the API key from your debrid account. It is checked before being saved securely on this device.',
                  compact: true,
                ),
                const SizedBox(height: 18),
                ExcludeFocus(
                  excluding: _busy,
                  child: IgnorePointer(
                    ignoring: _busy,
                    child: Column(
                      children: [
                        TvTextInput(
                          key: const ValueKey('setup-credential-input'),
                          controller: _controller,
                          focusNode: _inputFocus,
                          autofocus: true,
                          obscureText: true,
                          maxLength: 4096,
                          labelText: context.tr(
                            widget.tracking ? 'Access token' : 'API key',
                          ),
                          keyboardTitle: context.tr(
                            widget.tracking
                                ? 'Enter access token'
                                : 'Enter API key',
                          ),
                          onSubmitted: (_) => widget.onConnectSession != null
                              ? _refreshFocus.requestFocus()
                              : _connect(),
                          onExitDown: () =>
                              (widget.onConnectSession != null
                                      ? _refreshFocus
                                      : _connectFocus)
                                  .requestFocus(),
                          onExitRight: () => _connectFocus.requestFocus(),
                        ),
                        if (widget.onConnectSession != null) ...[
                          const SizedBox(height: 10),
                          TvTextInput(
                            key: const ValueKey('setup-credential-refresh'),
                            controller: _refreshController,
                            focusNode: _refreshFocus,
                            obscureText: true,
                            maxLength: 4096,
                            labelText: context.tr('Refresh token'),
                            keyboardTitle: context.tr('Refresh token'),
                            onSubmitted: (_) => _expiryFocus.requestFocus(),
                            onExitUp: () => _inputFocus.requestFocus(),
                            onExitDown: () => _expiryFocus.requestFocus(),
                            onExitRight: () => _connectFocus.requestFocus(),
                          ),
                          const SizedBox(height: 10),
                          TvTextInput(
                            key: const ValueKey('setup-credential-expiry'),
                            controller: _expiryController,
                            focusNode: _expiryFocus,
                            maxLength: 40,
                            labelText: context.tr('Expiry time (UTC)'),
                            keyboardTitle: context.tr('Expiry time (UTC)'),
                            hintText: 'YYYY-MM-DDTHH:MM:SSZ',
                            onSubmitted: (_) => _connect(),
                            onExitUp: () => _refreshFocus.requestFocus(),
                            onExitDown: () => _connectFocus.requestFocus(),
                            onExitRight: () => _connectFocus.requestFocus(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  LocalizedText(
                    error,
                    key: const ValueKey('setup-credential-error'),
                    style: TextStyle(color: context.appPalette.accentBright),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: _action(
                        'Cancel',
                        Icons.close_rounded,
                        _cancelFocus,
                        () => Navigator.of(context).pop(false),
                        right: _connectFocus,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: _action(
                        _busy ? 'Checking connection…' : 'Connect',
                        Icons.link_rounded,
                        _connectFocus,
                        _connect,
                        left: _cancelFocus,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _action(
    String label,
    IconData icon,
    FocusNode focus,
    VoidCallback onPressed, {
    FocusNode? left,
    FocusNode? right,
  }) => TvFocusable(
    focusNode: focus,
    enabled: !_busy,
    focusScale: 1,
    showFocusContrastKeyline: false,
    onPressed: onPressed,
    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
      event,
      TvDirectionalFocusCallbacks(
        left: left == null ? null : () => left.requestFocus(),
        right: right == null ? null : () => right.requestFocus(),
        up: () => (widget.onConnectSession != null ? _expiryFocus : _inputFocus)
            .requestFocus(),
      ),
    ),
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: TetoBoxStyle.decoration(context.appPalette),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: LocalizedText(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}
