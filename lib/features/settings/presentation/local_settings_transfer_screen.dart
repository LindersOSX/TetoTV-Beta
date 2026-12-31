import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/data/local_settings_transfer.dart';
import 'package:anime_tv/features/settings/data/nearby_transfer_discovery.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/presentation/local_tools_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum _TransferStage { menu, starting, waiting, searching, code, sending, sent }

/// Camera-free transfer: Receive -> nearby device -> six digits -> import review.
/// Discovery is untrusted location metadata, not authentication. The account
/// exporter runs only after the six-digit SRP proofs have authenticated both apps.
class LocalSettingsTransferScreen extends StatefulWidget {
  const LocalSettingsTransferScreen({
    required this.service,
    this.discovery,
    this.receiverFactory,
    this.send,
    this.receiveOnOpen = false,
    super.key,
  });
  final SettingsBackupService service;
  final bool receiveOnOpen;
  final NearbyTransferDiscovery? discovery;
  final Future<NearbySettingsReceiver> Function()? receiverFactory;
  final Future<void> Function(
    NearbyTransferDevice,
    String,
    LocalSettingsTransferCancellation,
  )?
  send;

  @override
  State<LocalSettingsTransferScreen> createState() =>
      _LocalSettingsTransferScreenState();
}

class _LocalSettingsTransferScreenState
    extends State<LocalSettingsTransferScreen>
    with WidgetsBindingObserver {
  final _code = TextEditingController();
  final _codeFocus = FocusNode(debugLabel: 'transfer.code');
  final _actionFocus = FocusNode(debugLabel: 'transfer.action');
  late final NearbyTransferDiscovery _discovery;
  NearbySettingsReceiver? _receiver;
  LocalSettingsTransferCancellation? _sending;
  StreamSubscription<List<NearbyTransferDevice>>? _search;
  List<NearbyTransferDevice> _devices = const [];
  NearbyTransferDevice? _selected;
  _TransferStage _stage = _TransferStage.menu;
  String? _message;
  bool _searchComplete = false;
  int _generation = 0;
  Future<void> _cleanup = Future.value();

  @override
  void initState() {
    super.initState();
    _discovery = widget.discovery ?? nearbyTransferDiscoveryForPlatform();
    WidgetsBinding.instance.addObserver(this);
    if (widget.receiveOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_receive());
      });
    }
  }

  Future<void> _release() {
    _generation++;
    final receiver = _receiver;
    final search = _search;
    _receiver = null;
    _search = null;
    _sending?.cancel();
    _sending = null;
    _code.clear();
    final previous = _cleanup;
    _cleanup = () async {
      await previous;
      // Cancellation of an old DNS-SD operation must finish before a new
      // session starts, otherwise its cleanup could stop the replacement.
      await Future.wait<void>([
        if (receiver != null) receiver.close().catchError((_) {}),
        if (search != null) search.cancel().catchError((_) {}),
        _discovery
            .stop()
            .timeout(const Duration(seconds: 3))
            .catchError((_) {}),
      ]);
    }();
    return _cleanup;
  }

  void _reset([String? message]) {
    unawaited(_release());
    if (!mounted) return;
    setState(() {
      _stage = _TransferStage.menu;
      _selected = null;
      _devices = const [];
      _message = message;
    });
    _focusAction();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_release());
    _code.dispose();
    _codeFocus.dispose();
    _actionFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _reset(
        'Transfer paused. Keep TetoTV open on both devices and start again.',
      );
    }
  }

  void _focusAction() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _actionFocus.context != null) _actionFocus.requestFocus();
  });

  Future<void> _receive() async {
    if (_stage == _TransferStage.starting) return;
    await _release();
    if (!mounted) return;
    final generation = ++_generation;
    setState(() {
      _stage = _TransferStage.starting;
      _message = null;
    });
    try {
      final receiver =
          await (widget.receiverFactory ?? startNearbySettingsReceiver)();
      // Attach immediately, including when an earlier start was cancelled.
      unawaited(
        receiver.received.then(
          (preview) {
            if (mounted && generation == _generation) {
              Navigator.of(context).pop(preview);
            }
          },
          onError: (Object error) {
            if (mounted && generation == _generation) {
              _reset(
                error is SettingsBackupException
                    ? error.message
                    : 'This code expired. Choose Receive for a new code.',
              );
            }
          },
        ),
      );
      if (!mounted || generation != _generation) {
        await receiver.close();
        return;
      }
      _receiver = receiver;
      await _discovery.advertise(
        session: receiver.session,
        port: receiver.port,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _stage = _TransferStage.waiting);
      _focusAction();
    } catch (_) {
      if (mounted && generation == _generation) {
        _reset(
          'Could not start receiving. Connect both devices to the same private Wi-Fi and try again.',
        );
      }
    }
  }

  Future<void> _findDevices() async {
    await _release();
    if (!mounted) return;
    final generation = ++_generation;
    setState(() {
      _stage = _TransferStage.searching;
      _devices = const [];
      _searchComplete = false;
      _message = null;
    });
    _search = _discovery.discover().listen(
      (devices) {
        if (!mounted || generation != _generation) return;
        final firstResult = _devices.isEmpty && devices.isNotEmpty;
        setState(() => _devices = devices);
        if (firstResult) _focusAction();
      },
      onError: (_) {
        if (mounted && generation == _generation) {
          setState(() {
            _searchComplete = true;
            _message =
                'Nearby search is unavailable. Check Wi-Fi and choose Search again.';
          });
        }
      },
      onDone: () {
        if (mounted && generation == _generation) {
          _search = null;
          setState(() => _searchComplete = true);
        }
      },
    );
    _focusAction();
  }

  Future<void> _choose(NearbyTransferDevice device) async {
    await _release();
    if (!mounted) return;
    setState(() {
      _selected = device;
      _stage = _TransferStage.code;
      _message = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  Future<void> _send() async {
    if (_stage != _TransferStage.code || _selected == null) return;
    final code = _code.text;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _message =
            'Enter the six-digit code shown on the receiving device.',
      );
      _codeFocus.requestFocus();
      return;
    }
    final generation = ++_generation;
    final selected = _selected!;
    final cancellation = LocalSettingsTransferCancellation();
    _sending = cancellation;
    _code.clear();
    setState(() {
      _stage = _TransferStage.sending;
      _message = null;
    });
    try {
      if (widget.send != null) {
        await widget.send!(selected, code, cancellation);
      } else {
        await sendNearbySettingsTransfer(
          device: selected,
          code: code,
          export: widget.service.exportForTransfer,
          cancellation: cancellation,
        );
      }
      if (!mounted || generation != _generation) return;
      _sending = null;
      setState(() => _stage = _TransferStage.sent);
      _focusAction();
    } catch (error) {
      if (!mounted || generation != _generation) return;
      _sending = null;
      setState(() {
        _stage = _TransferStage.code;
        _message = error is SettingsBackupException
            ? error.message
            : 'Could not send your setup. Check the code and Wi-Fi, then try again.';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeFocus.requestFocus();
      });
    }
  }

  void _back() {
    if (_stage == _TransferStage.menu) {
      Navigator.of(context).pop();
    } else {
      _reset();
    }
  }

  Widget _button(
    String label,
    IconData icon,
    VoidCallback action, {
    bool primary = false,
    bool focus = false,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TetoPanelButton(
      key: key,
      focusNode: focus ? _actionFocus : null,
      action: TetoPanelAction(
        label: label,
        icon: icon,
        onPressed: action,
        primary: primary,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final code = _receiver?.code;
    return PopScope(
      canPop: _stage == _TransferStage.menu,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _reset();
      },
      child: LocalToolsScaffold(
        title: 'Transfer over Wi-Fi',
        icon: Icons.phonelink_rounded,
        onBack: _back,
        onBackDown: () =>
            (_stage == _TransferStage.code ? _codeFocus : _actionFocus)
                .requestFocus(),
        onKeyEvent: (_, event) {
          if (_stage == _TransferStage.code &&
              _actionFocus.hasPrimaryFocus &&
              event.logicalKey == LogicalKeyboardKey.arrowUp) {
            if (event is KeyDownEvent || event is KeyRepeatEvent) {
              _codeFocus.requestFocus();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        children: [
          LocalToolPanel(
            children: [
              if (_message != null) ...[
                Text(
                  context.tr(_message!),
                  key: const ValueKey('transfer-status'),
                ),
                const SizedBox(height: 14),
              ],
              if (_stage == _TransferStage.menu) ...[
                const LocalizedText(
                  'Connect both devices to the same Wi-Fi. Choose Receive on your new device, then Send on your old device.',
                ),
                _button(
                  'Receive',
                  Icons.download_rounded,
                  _receive,
                  primary: true,
                  focus: true,
                ),
                _button('Send', Icons.send_rounded, _findDevices),
              ] else if (_stage == _TransferStage.waiting && code != null) ...[
                const LocalizedText('Your transfer code'),
                const SizedBox(height: 18),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${code.substring(0, 3)} ${code.substring(3)}',
                    key: const ValueKey('transfer-receive-code'),
                    style: TextStyle(
                      fontSize: 64,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 6,
                      color: palette.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const LocalizedText(
                  'On your old device, choose Send, select this device, and enter these six digits.',
                ),
                const SizedBox(height: 12),
                const LocalizedText(
                  'Waiting for your other device. Keep this screen open. This code expires after 5 minutes.',
                ),
                _button('Cancel', Icons.close_rounded, _reset, focus: true),
              ] else if (_stage == _TransferStage.searching) ...[
                const LocalizedText('Choose your new device'),
                const SizedBox(height: 12),
                const LocalizedText(
                  'Choose Receive in TetoTV on the other device. It will appear here automatically.',
                ),
                if (_devices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: LocalizedText(
                      _searchComplete
                          ? 'No nearby devices found. Check Wi-Fi on both devices, then search again.'
                          : 'Searching nearby…',
                    ),
                  ),
                for (var i = 0; i < _devices.length; i++)
                  _button(
                    _devices[i].name,
                    Icons.phonelink_rounded,
                    () => _choose(_devices[i]),
                    focus: i == 0,
                    key: ValueKey('nearby-${_devices[i].session}'),
                  ),
                _button(
                  'Search again',
                  Icons.refresh_rounded,
                  _findDevices,
                  focus: _devices.isEmpty,
                ),
                _button('Cancel', Icons.close_rounded, _reset),
              ] else if (_stage == _TransferStage.code) ...[
                Text(
                  _selected!.name,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                TvTextInput(
                  key: const ValueKey('transfer-code'),
                  controller: _code,
                  focusNode: _codeFocus,
                  labelText: 'Six-digit code',
                  keyboardType: TextInputType.number,
                  numericOnly: true,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onExitDown: _actionFocus.requestFocus,
                  onSubmitted: (_) => _send(),
                ),
                const SizedBox(height: 12),
                const LocalizedText(
                  'Sends your settings and saved logins securely to this device. Enter the code shown on its Receive screen.',
                ),
                _button(
                  'Send setup',
                  Icons.send_rounded,
                  _send,
                  primary: true,
                  focus: true,
                ),
                _button(
                  'Choose another device',
                  Icons.phonelink_rounded,
                  _findDevices,
                ),
                _button('Cancel', Icons.close_rounded, _reset),
              ] else if (_stage == _TransferStage.sent) ...[
                Icon(
                  Icons.check_circle_rounded,
                  size: 48,
                  color: palette.accent,
                ),
                const SizedBox(height: 16),
                const LocalizedText(
                  'Your setup was received. Review and approve the import on your new device.',
                ),
                _button(
                  'Done',
                  Icons.check_rounded,
                  () => Navigator.of(context).pop(),
                  primary: true,
                  focus: true,
                ),
              ] else ...[
                LocalizedText(
                  _stage == _TransferStage.sending
                      ? 'Sending your setup securely…'
                      : 'Getting ready…',
                ),
                const SizedBox(height: 18),
                const LinearProgressIndicator(),
                _button('Cancel', Icons.close_rounded, _reset, focus: true),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
