import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:flutter/material.dart';

/// A countdown only runs while this review screen is visible in the foreground.
/// Cancellation stops it synchronously, before touching the staged transaction.
class SettingsImportRestartPanel extends StatefulWidget {
  const SettingsImportRestartPanel({
    required this.restart,
    required this.cancel,
    this.restartFocusNode,
    super.key,
  });

  final Future<void> Function() restart;
  final Future<bool> Function() cancel;
  final FocusNode? restartFocusNode;

  @override
  State<SettingsImportRestartPanel> createState() =>
      _SettingsImportRestartPanelState();
}

class _SettingsImportRestartPanelState extends State<SettingsImportRestartPanel>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _seconds = 5;
  bool _working = false;
  bool _failed = false;
  bool _cancelling = false;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (!_foreground || _working || _failed) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          !_foreground ||
          ModalRoute.of(context)?.isCurrent == false) {
        // Do not surprise the user by restarting behind another screen/dialog.
        if (mounted) setState(() => _seconds = 5);
        return;
      }
      setState(() => _seconds--);
      if (_seconds == 0) unawaited(_restart());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed && !_working && !_failed) {
      setState(() => _seconds = 5);
      _start();
    }
  }

  Future<void> _restart() async {
    if (_working) return;
    _timer?.cancel();
    setState(() {
      _working = true;
      _failed = false;
      _cancelling = false;
    });
    try {
      await widget.restart();
      // Stay locked until the native relaunch starts a fresh Flutter bootstrap.
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _failed = true;
      });
    }
  }

  Future<void> _cancel() async {
    if (_working) return;
    _timer?.cancel();
    setState(() {
      _working = true;
      _cancelling = true;
    });
    final bool cancelled;
    try {
      cancelled = await widget.cancel();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _failed = true;
      });
      return;
    }
    if (!mounted || cancelled) return;
    setState(() {
      _working = false;
      // Require an explicit retry after failed cancellation, never auto-exit.
      _failed = true;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        Semantics(
          liveRegion: true,
          child: Text(
            context.tr(
              _failed
                  ? _cancelling
                        ? 'The import is still pending. Retry cancel or restart TetoTV to apply it.'
                        : 'Automatic restart failed. Your import is still ready. Try again or reopen TetoTV manually.'
                  : _working
                  ? _cancelling
                        ? 'Cancelling import…'
                        : 'Restarting TetoTV…'
                  : 'Import ready. Restarting in {seconds} seconds…',
              {'seconds': _seconds},
            ),
            key: const ValueKey('settings-import-countdown'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 12),
        if (_working)
          const LinearProgressIndicator()
        else if (!_failed)
          LinearProgressIndicator(value: (5 - _seconds) / 5),
        const SizedBox(height: 12),
        if (!_working)
          TetoPanelButton(
            focusNode: widget.restartFocusNode,
            action: TetoPanelAction(
              label: _failed ? 'Retry restart' : 'Restart now',
              icon: Icons.restart_alt_rounded,
              onPressed: _restart,
              primary: true,
            ),
            autofocus: true,
          ),
        const SizedBox(height: 12),
        if (!_working)
          TetoPanelButton(
            action: TetoPanelAction(
              label: 'Cancel pending import',
              icon: Icons.close_rounded,
              onPressed: _cancel,
            ),
          ),
      ],
    ),
  );
}
