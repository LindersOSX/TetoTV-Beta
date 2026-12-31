import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'dart:async';

import 'package:anime_tv/features/discord/application/discord_device_pairing_controller.dart';
import 'package:anime_tv/features/discord/domain/discord_device_pairing.dart';
import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DiscordDevicePairingScreen extends ConsumerStatefulWidget {
  const DiscordDevicePairingScreen({super.key});

  @override
  ConsumerState<DiscordDevicePairingScreen> createState() =>
      _DiscordDevicePairingScreenState();
}

class _DiscordDevicePairingScreenState
    extends ConsumerState<DiscordDevicePairingScreen>
    with WidgetsBindingObserver {
  late final DiscordDevicePairingController _controller;
  final _backFocus = FocusNode(debugLabel: 'discord-pairing.back');
  final _statusActionFocus = FocusNode(
    debugLabel: 'discord-pairing.status-action',
  );
  DiscordMinimumAgeConfirmation? _minimumAgeConfirmation;
  late final _focus = AccountPairingFocus(
    back: _backFocus,
    action: _statusActionFocus,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ref.read(discordDevicePairingControllerProvider.notifier);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.pollNow());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // PopScope and _close handle normal navigation. Avoid publishing provider
    // state while Riverpod is unmounting this consumer during ancestor/test
    // teardown; the controller's own dispose still cancels the native session.
    unawaited(Future<void>.microtask(_controller.stop));
    _focus.dispose();
    _backFocus.dispose();
    _statusActionFocus.dispose();
    super.dispose();
  }

  void _close() {
    _controller.stop();
    context.pop();
  }

  void _confirmAndStart() {
    const confirmation = DiscordMinimumAgeConfirmation.current();
    setState(() => _minimumAgeConfirmation = confirmation);
    unawaited(_controller.start(confirmation));
  }

  void _restart() {
    final confirmation = _minimumAgeConfirmation;
    if (confirmation != null) unawaited(_controller.start(confirmation));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discordDevicePairingControllerProvider);
    final ageConfirmation = _minimumAgeConfirmation == null;
    final actionStage = switch (state.stage) {
      DiscordDevicePairingStage.completed ||
      DiscordDevicePairingStage.expired ||
      DiscordDevicePairingStage.failed ||
      DiscordDevicePairingStage.stopped => true,
      _ => false,
    };
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _controller.stop();
      },
      child: AccountPairingScaffold(
        title: 'Connect Discord',
        focus: _focus,
        backKey: const ValueKey('discord-pairing-back'),
        focusRevision: ageConfirmation ? 'age-confirmation' : state.stage,
        focusAction: ageConfirmation || actionStage,
        onBack: _close,
        child: ageConfirmation
            ? AccountPairingStatusPanel(
                focus: _focus,
                icon: Icons.verified_user_outlined,
                title: 'Discord age requirement',
                body:
                    "I confirm I meet Discord's minimum age of at least 13, or the older minimum required where I live.",
                actionKey: const ValueKey('discord-age-confirm'),
                actionIcon: Icons.check_rounded,
                actionLabel: 'I meet the requirement',
                onAction: _confirmAndStart,
              )
            : _content(state),
      ),
    );
  }

  Widget _content(DiscordDevicePairingState state) => switch (state.stage) {
    DiscordDevicePairingStage.waiting => AccountPairingDevicePanel(
      focus: _focus,
      providerName: 'Discord',
      code: state.session!.userCode,
      verificationUri: state.session!.verificationUriComplete,
      displayUri: state.session!.verificationUri,
      expiresAt: state.session!.expiresAt,
      qrKey: const ValueKey('discord-pairing-qr'),
      qrSemanticsLabel: 'Discord device authorization link',
      body:
          'TetoTV updates automatically after you approve the request. Your Discord password is never entered on this device.',
    ),
    DiscordDevicePairingStage.linking => AccountPairingStatusPanel(
      focus: _focus,
      busy: true,
      title: 'Discord approved',
      body: 'Saving the secure link on this device…',
    ),
    DiscordDevicePairingStage.completed => AccountPairingStatusPanel(
      focus: _focus,
      icon: Icons.check_circle_rounded,
      title: 'Discord linked',
      body:
          'Discord is linked and Rich Presence is enabled. If it is still connecting, use Retry in Settings.',
      actionIcon: Icons.check_rounded,
      actionLabel: 'Done',
      onAction: _close,
    ),
    DiscordDevicePairingStage.expired => AccountPairingStatusPanel(
      focus: _focus,
      icon: Icons.timer_off_rounded,
      title: 'Code expired',
      body: state.message ?? 'Create a new one-time code and try again.',
      actionLabel: 'New code',
      onAction: _restart,
    ),
    DiscordDevicePairingStage.failed => AccountPairingStatusPanel(
      focus: _focus,
      icon: Icons.error_outline_rounded,
      error: true,
      title: 'Could not connect Discord',
      body:
          state.message ??
          'Check the internet connection, then create a new code.',
      actionLabel: 'Try again',
      onAction: _restart,
    ),
    DiscordDevicePairingStage.stopped => AccountPairingStatusPanel(
      focus: _focus,
      icon: Icons.link_off_rounded,
      title: 'Pairing stopped',
      body: 'Return to Settings when you are ready to connect Discord.',
      actionLabel: 'Try again',
      onAction: _restart,
    ),
    DiscordDevicePairingStage.idle ||
    DiscordDevicePairingStage.starting => AccountPairingStatusPanel(
      focus: _focus,
      busy: true,
      title: 'Creating a one-time code',
      body: 'Connecting securely to Discord…',
    ),
  };
}
