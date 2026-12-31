import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'dart:async';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/auth/data/torbox_device_auth_client.dart';
import 'package:anime_tv/features/settings/application/torbox_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

typedef TorBoxPairingDiagnosticRecorder =
    Future<void> Function(Map<String, Object?> details);

class TorBoxPairingScreen extends ConsumerStatefulWidget {
  const TorBoxPairingScreen({super.key, this.client, this.diagnosticRecorder});

  @visibleForTesting
  final TorBoxDeviceAuthClient? client;

  @visibleForTesting
  final TorBoxPairingDiagnosticRecorder? diagnosticRecorder;

  @override
  ConsumerState<TorBoxPairingScreen> createState() =>
      _TorBoxPairingScreenState();
}

class _TorBoxPairingScreenState extends ConsumerState<TorBoxPairingScreen>
    with WidgetsBindingObserver {
  late final TorBoxDeviceAuthClient _client;
  late final TorBoxPairingDiagnosticRecorder _diagnosticRecorder;
  TorBoxDeviceSession? _session;
  Timer? _pollTimer;
  bool _polling = false;
  bool _authorized = false;
  bool _pendingRecorded = false;
  String? _error;
  bool _expired = false;
  final _focus = AccountPairingFocus();
  String? _temporaryNotice;
  String? _pendingToken;
  int _transientFailureCount = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _client = widget.client ?? TorBoxDeviceAuthClient();
    _diagnosticRecorder =
        widget.diagnosticRecorder ??
        (details) => TetoTvDatabase.instance.recordDiagnosticEvent(
          category: 'torbox-pairing',
          message: 'TorBox pairing stage',
          details: details,
        );
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted || _authorized) return;
    final session = _session;
    if (session == null || _error != null) return;
    if (_pollTimer?.isActive != true) {
      _schedulePolling(session, _generation);
    }
    // Android can suspend Dart timers while another screen or app is open.
    // Poll immediately on resume so a TorBox approval is not missed while the
    // user switches back from the browser.
    unawaited(_poll(_generation));
  }

  void _schedulePolling(
    TorBoxDeviceSession session,
    int generation, {
    Duration? delay,
  }) {
    _pollTimer?.cancel();
    _pollTimer = Timer(delay ?? session.interval, () => _poll(generation));
  }

  void _recordStage(String stage, {String? outcome, int? retry}) {
    // These values are fixed internal labels. Never add the user/device code,
    // provider token, authorization URL, exception text, or hostname here.
    unawaited(
      _diagnosticRecorder({
        'flow': 'direct-device',
        'stage': stage,
        'outcome': ?outcome,
        'retry': ?retry?.clamp(1, 99),
      }),
    );
  }

  Duration _transientRetryDelay(Duration providerInterval) {
    final exponent = (_transientFailureCount - 1).clamp(0, 3);
    final multiplier = 1 << exponent;
    final milliseconds = providerInterval.inMilliseconds * multiplier;
    return Duration(
      milliseconds: milliseconds.clamp(
        providerInterval.inMilliseconds,
        const Duration(seconds: 30).inMilliseconds,
      ),
    );
  }

  Future<void> _start() async {
    if (!mounted) return;
    final generation = ++_generation;
    _pollTimer?.cancel();
    _recordStage('start');
    setState(() {
      _session = null;
      _authorized = false;
      _pendingRecorded = false;
      _error = null;
      _expired = false;
      _temporaryNotice = null;
      _pendingToken = null;
      _transientFailureCount = 0;
    });
    try {
      final session = await _client.start();
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      _recordStage('pending');
      _pendingRecorded = true;
      _schedulePolling(session, generation);
    } catch (error) {
      if (mounted && generation == _generation) {
        _recordStage('terminal', outcome: 'start-failed');
        setState(
          () => _error = error is TorBoxDeviceAuthException
              ? error.message
              : 'TorBox could not start device authorization. Try again.',
        );
      }
    }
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
    if (_pendingToken == null && DateTime.now().isAfter(session.expiresAt)) {
      _pollTimer?.cancel();
      _recordStage('expired', outcome: 'provider-expiry');
      setState(() {
        _expired = true;
        _error = 'The TorBox authorization code expired.';
      });
      return;
    }
    _polling = true;
    try {
      final token = _pendingToken ?? await _client.poll(session);
      if (!mounted || generation != _generation) return;
      if (token == null) {
        _transientFailureCount = 0;
        if (!_pendingRecorded) {
          _recordStage('pending');
          _pendingRecorded = true;
        }
        if (_temporaryNotice != null) {
          setState(() => _temporaryNotice = null);
        }
        _schedulePolling(session, generation);
        return;
      }
      _pendingToken = token;
      final saved = await ref
          .read(torBoxSettingsControllerProvider.notifier)
          .saveAndValidate(token);
      if (!mounted || generation != _generation) return;
      if (!saved) {
        final settingsState = ref.read(torBoxSettingsControllerProvider);
        if (settingsState.retryableError) {
          throw const TorBoxDeviceAuthException(
            'TorBox approved this device, but its API is temporarily unreachable. TetoTV will keep retrying.',
            code: 'provider_temporarily_unavailable',
            retryable: true,
          );
        }
        throw StateError(
          settingsState.errorMessage ??
              'TorBox could not validate this account.',
        );
      }
      _pollTimer?.cancel();
      _recordStage('approved');
      setState(() {
        _authorized = true;
        _temporaryNotice = null;
        _pendingToken = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (error is TorBoxDeviceAuthException && error.retryable) {
        _transientFailureCount += 1;
        final retryDelay = _transientRetryDelay(session.interval);
        _recordStage(
          'transient-retry',
          outcome: 'provider-unreachable',
          retry: _transientFailureCount,
        );
        setState(() => _temporaryNotice = error.message);
        _schedulePolling(session, generation, delay: retryDelay);
        return;
      }
      _pollTimer?.cancel();
      _recordStage('terminal', outcome: _terminalOutcome(error));
      setState(() {
        _expired = _terminalOutcome(error) == 'provider-expired';
        _error = error is TorBoxDeviceAuthException
            ? error.message
            : 'TorBox could not validate this account. Try again.';
      });
    } finally {
      _polling = false;
    }
  }

  String _terminalOutcome(Object error) {
    if (error is TorBoxDeviceAuthException) {
      return switch (error.code) {
        'ITEM_NOT_FOUND' || 'AUTHORIZATION_EXPIRED' => 'provider-expired',
        'PLAN_RESTRICTED_FEATURE' => 'paid-plan-required',
        _ => 'provider-rejected',
      };
    }
    if (error is FormatException) return 'invalid-provider-response';
    return 'account-validation-failed';
  }

  @override
  void dispose() {
    _generation++;
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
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
      title: 'Connect TorBox',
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
        title: 'TorBox connected',
        body: 'Your API token is encrypted in the Android Keystore.',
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
        title: _expired ? 'Code expired' : 'Could not connect TorBox',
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
        body: 'Connecting securely to TorBox…',
      );
    }
    return AccountPairingDevicePanel(
      focus: _focus,
      providerName: 'TorBox',
      code: session.userCode,
      verificationUri: session.verificationUrl,
      displayUri: session.friendlyVerificationUrl,
      expiresAt: session.expiresAt,
      body:
          "TorBox updates this screen automatically after approval. Device authorization requires a paid TorBox plan.",

      notice: _temporaryNotice,
      help:
          "Sign in to torbox.app in the same browser before approving. TorBox's Continue button may not respond in Chrome. If that happens, use Edge, Firefox, or another browser and enter this current code again. Keep this screen open while approving; TetoTV will keep retrying.",
    );
  }
}
