import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Owns a startup-only Navigator: the router and its launch prompts stay
/// unmounted until the durable import receipt has been acknowledged. This also
/// works before the first-run language gate has created its local Navigator.
class SettingsConfigAppliedGate extends ConsumerStatefulWidget {
  const SettingsConfigAppliedGate({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<SettingsConfigAppliedGate> createState() =>
      _SettingsConfigAppliedGateState();
}

class _SettingsConfigAppliedGateState
    extends ConsumerState<SettingsConfigAppliedGate>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  bool _loaded = false;
  bool _presented = false;
  SettingsConfigAppliedNotice? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    try {
      final text = await ref
          .read(secureStorageProvider)
          .read(key: configurationAppliedNoticeStorageKey);
      if (mounted) _notice = SettingsConfigAppliedNotice.decode(text);
    } catch (_) {
      // A temporary read failure must not prevent normal app startup. The
      // durable receipt stays in storage for the next launch.
    } finally {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (_notice == null) return false;
    await _navigator.currentState?.maybePop();
    return true;
  }

  void _present(BuildContext context) {
    if (_presented) return;
    _presented = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !context.mounted) return;
      await showTetoDialog<void>(
        context: context,
        useRootNavigator: false,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: TetoDialogPanel(
            key: const ValueKey('config-applied-dialog'),
            title: 'Config applied',
            icon: Icons.check_circle_outline_rounded,
            message: _notice!.needsSetup
                ? 'Your config has been applied. Continue from Language with your imported choices, then link your accounts in the normal setup flow.'
                : 'Your config has been applied. Your existing accounts and profiles have been kept.',
            actions: [
              TetoPanelAction(
                label: _notice!.needsSetup ? 'Continue setup' : 'Continue',
                icon: Icons.arrow_forward_rounded,
                primary: true,
                focusLabel: 'config-applied.continue',
                onPressed: _acknowledge,
              ),
            ],
          ),
        ),
      );
    });
  }

  Future<void> _acknowledge() async {
    // Keep the receipt if storage fails so reopening cannot silently lose it.
    try {
      await ref
          .read(secureStorageProvider)
          .delete(key: configurationAppliedNoticeStorageKey);
      if (mounted) setState(() => _notice = null);
    } catch (_) {
      // The focused action remains available for retry; no credentials or
      // import payload are included in diagnostics.
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    if (!_loaded || !preferences.loaded) {
      return const ColoredBox(
        color: Color(0xFF07090D),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_notice == null) return widget.child;
    return Navigator(
      key: _navigator,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (context) {
          _present(context);
          return const Scaffold(body: SetupBackdrop(child: SizedBox.expand()));
        },
      ),
    );
  }
}
