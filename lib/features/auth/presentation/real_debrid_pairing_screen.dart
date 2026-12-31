import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'dart:async';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/auth/data/real_debrid_oauth_client.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class RealDebridPairingScreen extends ConsumerStatefulWidget {
  const RealDebridPairingScreen({super.key, this.client});

  /// Optional override used by widget tests. Production pairing always uses
  /// the official Real-Debrid OAuth client.
  final RealDebridOAuthClient? client;

  @override
  ConsumerState<RealDebridPairingScreen> createState() =>
      _RealDebridPairingScreenState();
}

class _RealDebridPairingScreenState
    extends ConsumerState<RealDebridPairingScreen> {
  late final RealDebridOAuthClient _client;
  RealDebridDeviceSession? _session;
  Timer? _pollTimer;
  String? _error;
  bool _expired = false;
  final _focus = AccountPairingFocus();
  bool _authorized = false;
  bool _polling = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? RealDebridOAuthClient();
    _start();
  }

  Future<void> _start() async {
    if (!mounted) return;
    final generation = ++_generation;
    _pollTimer?.cancel();
    setState(() {
      _session = null;
      _error = null;
      _expired = false;
      _authorized = false;
    });
    try {
      final session = await _client.startDeviceAuthorization();
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      _schedulePoll(generation, session.interval);
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _friendlyError(error));
      }
    }
  }

  void _schedulePoll(int generation, Duration delay) {
    _pollTimer?.cancel();
    if (!mounted || generation != _generation || _authorized) return;
    _pollTimer = Timer(delay, () => unawaited(_poll(generation)));
  }

  Future<void> _poll(int generation) async {
    if (!mounted || generation != _generation) return;
    final session = _session;
    if (_polling || session == null || _authorized) return;
    if (DateTime.now().isAfter(session.expiresAt)) {
      _pollTimer?.cancel();
      setState(() {
        _expired = true;
        _error = 'The authorization code expired.';
      });
      return;
    }
    _polling = true;
    Duration? nextPollDelay;
    try {
      final credentials = await _client.pollCredentials(session);
      if (credentials == null) {
        nextPollDelay = session.interval;
        return;
      }
      if (!mounted || generation != _generation) return;
      final tokens = await _client.exchangeDeviceCode(
        session: session,
        credentials: credentials,
      );
      if (!mounted || generation != _generation) return;
      final settingsController = ref.read(
        realDebridSettingsControllerProvider.notifier,
      );
      final valid = await settingsController.saveAndValidate(
        tokens.accessToken,
      );
      if (!mounted || generation != _generation) return;
      if (!valid) {
        final message = ref
            .read(realDebridSettingsControllerProvider)
            .errorMessage;
        throw StateError(
          message == null
              ? 'Real-Debrid account validation failed.'
              : 'Real-Debrid could not verify this account. Check that it is Premium and try again.',
        );
      }

      // Validation persists the access token. Add device-flow metadata only
      // after Premium access is confirmed so unusable credentials are never
      // treated as a connected streaming account.
      final storage = ref.read(secureStorageProvider);
      await storage.write(
        key: realDebridRefreshTokenStorageKey,
        value: tokens.refreshToken,
      );
      await storage.write(
        key: realDebridClientIdStorageKey,
        value: credentials.clientId,
      );
      await storage.write(
        key: realDebridClientSecretStorageKey,
        value: credentials.clientSecret,
      );
      await storage.write(
        key: realDebridTokenStorageKey,
        value: tokens.accessToken,
      );
      await storage.write(
        key: realDebridAccessExpiryStorageKey,
        value: tokens.expiresAt.toUtc().toIso8601String(),
      );
      if (!mounted || generation != _generation) return;
      _pollTimer?.cancel();
      setState(() => _authorized = true);
    } on RealDebridOAuthException catch (error) {
      if (!mounted || generation != _generation) return;
      if (error.isPollingDeferred) {
        nextPollDelay = error.retryAfter ?? const Duration(seconds: 60);
      } else {
        _pollTimer?.cancel();
        setState(() {
          _expired =
              error.stage == RealDebridOAuthStage.poll &&
              DateTime.now().isAfter(session.expiresAt);
          _error = error.message;
        });
      }
    } catch (error) {
      if (!mounted || generation != _generation) return;
      _pollTimer?.cancel();
      setState(() => _error = _friendlyError(error));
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
      title: 'Connect Real-Debrid',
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
        title: 'Real-Debrid connected',
        body: 'Premium status and streaming access are ready.',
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
        title: _expired ? 'Code expired' : 'Could not connect',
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
        body: 'Connecting securely to Real-Debrid…',
      );
    }
    return AccountPairingDevicePanel(
      focus: _focus,
      providerName: 'Real-Debrid',
      code: session.userCode,
      verificationUri: session.verificationUrl,
      displayUri: session.verificationUrl,
      expiresAt: session.expiresAt,
      body: "This screen updates automatically after approval.",
      qrKey: const ValueKey('real-debrid-qr-code'),
      qrSemanticsLabel: context.tr('Real-Debrid pairing link {value1}', {
        'value1': session.verificationUrl,
      }),
      codeKey: const ValueKey('real-debrid-user-code'),
    );
  }
}

String _friendlyError(Object error) {
  if (error is RealDebridOAuthException) return error.message;
  if (error is StateError || error is FormatException) {
    final text = error.toString().trim();
    return text
        .replaceFirst(
          RegExp(r'^(StateError|Bad state|FormatException):\s*'),
          '',
        )
        .trim();
  }
  return 'Real-Debrid authorization could not be completed. Try again.';
}
