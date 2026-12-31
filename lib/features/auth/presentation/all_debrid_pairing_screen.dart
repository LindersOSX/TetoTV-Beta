import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'dart:async';

import 'package:anime_tv/features/auth/data/all_debrid_pin_auth_client.dart';
import 'package:anime_tv/features/settings/application/all_debrid_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AllDebridPairingScreen extends ConsumerStatefulWidget {
  const AllDebridPairingScreen({super.key, this.client});

  @visibleForTesting
  final AllDebridPinAuthClient? client;

  @override
  ConsumerState<AllDebridPairingScreen> createState() =>
      _AllDebridPairingScreenState();
}

class _AllDebridPairingScreenState
    extends ConsumerState<AllDebridPairingScreen> {
  late final AllDebridPinAuthClient _client;
  AllDebridPinSession? _session;
  Timer? _pollTimer;
  bool _polling = false;
  bool _authorized = false;
  String? _error;
  bool _expired = false;
  final _focus = AccountPairingFocus();
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? AllDebridPinAuthClient();
    _start();
  }

  Future<void> _start() async {
    final generation = ++_generation;
    _pollTimer?.cancel();
    setState(() {
      _session = null;
      _authorized = false;
      _error = null;
      _expired = false;
    });
    try {
      final session = await _client.start();
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      _schedulePoll(generation, session.pollInterval);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _safePairingError(error));
      }
    }
  }

  void _schedulePoll(int generation, Duration delay) {
    _pollTimer?.cancel();
    if (!mounted || generation != _generation || _authorized) return;
    _pollTimer = Timer(delay, () => unawaited(_poll(generation)));
  }

  Future<void> _poll(int generation) async {
    final session = _session;
    if (_polling ||
        session == null ||
        _authorized ||
        !mounted ||
        generation != _generation) {
      return;
    }
    if (DateTime.now().isAfter(session.expiresAt)) {
      _pollTimer?.cancel();
      setState(() {
        _expired = true;
        _error = 'The AllDebrid PIN expired.';
      });
      return;
    }
    _polling = true;
    Duration? nextPollDelay;
    try {
      final token = await _client.poll(session);
      if (token == null) {
        nextPollDelay = session.pollInterval;
        return;
      }
      if (!mounted || generation != _generation) return;
      final saved = await ref
          .read(allDebridSettingsControllerProvider.notifier)
          .saveAndValidate(token);
      if (!mounted || generation != _generation) return;
      if (!saved) {
        throw const AllDebridPinAuthException(
          'AllDebrid could not verify this account. Check that it is Premium and try again.',
        );
      }
      _pollTimer?.cancel();
      setState(() => _authorized = true);
    } on AllDebridPinAuthException catch (error) {
      if (!mounted || generation != _generation) return;
      if (error.isPollingDeferred) {
        nextPollDelay = error.retryAfter ?? const Duration(seconds: 60);
      } else {
        _pollTimer?.cancel();
        setState(() {
          _expired =
              DateTime.now().isAfter(session.expiresAt) ||
              error.code == 'PIN_EXPIRED';
          _error = error.message;
        });
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      _pollTimer?.cancel();
      setState(() => _error = _safePairingError(error));
    } finally {
      _polling = false;
      if (nextPollDelay case final delay?) {
        _schedulePoll(generation, delay);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _pollTimer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = _authorized
        ? 'connected'
        : _error != null
        ? 'error'
        : _session == null
        ? 'starting'
        : 'waiting';
    return AccountPairingScaffold(
      title: 'Connect AllDebrid',
      focus: _focus,
      focusRevision: stage,
      focusAction: _authorized || _error != null,
      onBack: context.pop,
      child: _content(context),
    );
  }

  Widget _content(BuildContext context) {
    if (_authorized) {
      return AccountPairingStatusPanel(
        focus: _focus,
        icon: Icons.check_circle_rounded,
        title: 'AllDebrid connected',
        body: 'Your API key is encrypted in the Android Keystore.',
        actionIcon: Icons.check_rounded,
        actionLabel: 'Done',
        onAction: context.pop,
      );
    }
    if (_error case final error?) {
      return AccountPairingStatusPanel(
        focus: _focus,
        icon: _expired ? Icons.timer_off_rounded : Icons.error_outline_rounded,
        error: !_expired,
        title: _expired ? 'Code expired' : 'Could not connect AllDebrid',
        body: error,
        actionLabel: _expired ? 'New code' : 'Try again',
        onAction: _start,
      );
    }
    final session = _session;
    if (session == null) {
      return AccountPairingStatusPanel(
        focus: _focus,
        busy: true,
        title: 'Creating a one-time code',
        body: 'Connecting securely to AllDebrid…',
      );
    }
    return AccountPairingDevicePanel(
      focus: _focus,
      providerName: 'AllDebrid',
      code: session.pin,
      codeCopiedMessage: 'AllDebrid PIN copied.',
      verificationUri: session.verificationUrl,
      displayUri: Uri.parse('https://alldebrid.com/pin'),
      expiresAt: session.expiresAt,
      body:
          "TetoTV saves the key only after AllDebrid confirms an active premium account.",
    );
  }
}

String _safePairingError(Object error) {
  if (error is AllDebridPinAuthException) return error.message;
  return 'AllDebrid authorization could not be completed. Try again.';
}
