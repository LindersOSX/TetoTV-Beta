import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Premiumize supports OAuth device authorization only for registered OAuth
/// clients. TetoTV therefore uses Premiumize's official API-key flow here and
/// validates the key with `account/info` before it is saved.
class PremiumizePairingScreen extends ConsumerStatefulWidget {
  const PremiumizePairingScreen({super.key});

  @override
  ConsumerState<PremiumizePairingScreen> createState() =>
      _PremiumizePairingScreenState();
}

class _PremiumizePairingScreenState
    extends ConsumerState<PremiumizePairingScreen> {
  final _tokenController = TextEditingController();
  final _tokenFocus = FocusNode(debugLabel: 'premiumize.api-key');
  bool _connected = false;
  bool _connecting = false;
  late final _focus = AccountPairingFocus(input: _tokenFocus);

  @override
  void dispose() {
    _focus.dispose();
    _tokenController.dispose();
    _tokenFocus.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_connecting ||
        ref.read(premiumizeSettingsControllerProvider).isLoading) {
      return;
    }
    setState(() => _connecting = true);
    try {
      final saved = await ref
          .read(premiumizeSettingsControllerProvider.notifier)
          .saveAndValidate(_tokenController.text);
      if (!mounted || !saved) return;
      _tokenController.clear();
      setState(() => _connected = true);
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(premiumizeSettingsControllerProvider);
    return AccountPairingScaffold(
      title: 'Connect Premiumize',
      focus: _focus,
      focusRevision: _connected
          ? 'connected'
          : _connecting || state.isLoading
          ? 'validating'
          : state.errorMessage != null
          ? 'error'
          : 'form',
      focusAction: _connected || _connecting || state.errorMessage != null,
      onBack: context.pop,
      child: _connected
          ? AccountPairingStatusPanel(
              focus: _focus,
              icon: Icons.check_circle_rounded,
              title: 'Premiumize connected',
              body: 'Your API key is encrypted in the Android Keystore.',
              actionIcon: Icons.check_rounded,
              actionLabel: 'Done',
              onAction: context.pop,
            )
          : _form(context, state),
    );
  }

  Widget _form(BuildContext context, PremiumizeSettingsState state) {
    final busy = _connecting || state.isLoading;
    return AccountPairingPanel(
      maxWidth: 720,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: AccountPairingBadge(
              label: busy ? 'Validating…' : 'API key',
              icon: Icons.key_rounded,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('Use your Premiumize API key'),
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Open premiumize.me/account on your phone, copy the API key, then enter or paste it below. The key is sent only as a secure Bearer header for validation.',
            ),
            style: TextStyle(color: context.appPalette.mutedText, height: 1.5),
          ),
          const SizedBox(height: 24),
          TvTextInput(
            controller: _tokenController,
            focusNode: _tokenFocus,
            labelText: context.tr('Premiumize API key'),
            hintText: state.hasSavedToken
                ? context.tr('Enter a replacement key')
                : context.tr('Enter API key'),
            keyboardTitle: context.tr('Enter Premiumize API key'),
            obscureText: true,
            restoreFocusAfterSubmit: false,
            onExitUp: () => _focus.reveal(_focus.back),
            onExitLeft: () => _focus.reveal(_focus.back),
            onExitDown: () => _focus.reveal(_focus.action),
            onSubmitted: (_) => _connect(),
          ),
          if (state.errorMessage case final message?) ...[
            const SizedBox(height: 16),
            AccountPairingNotice(message: message, error: true),
          ],
          const SizedBox(height: 20),
          AccountPairingAction(
            busy: busy,
            focusNode: _focus.action,
            icon: busy ? Icons.hourglass_top_rounded : Icons.lock_rounded,
            label: busy ? 'Validating…' : 'Connect securely',
            onPressed: busy ? null : _connect,
            onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
              event,
              TvDirectionalFocusCallbacks(
                up: () => _focus.reveal(_tokenFocus),
                left: () => _focus.reveal(_focus.back),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
