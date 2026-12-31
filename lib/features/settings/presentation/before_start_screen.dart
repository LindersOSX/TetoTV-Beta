import 'package:anime_tv/core/config/community_links.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/copyable_qr_interaction.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_brand_header.dart';
import 'package:anime_tv/features/settings/presentation/setup_privacy_details_dialog.dart'
    show installationNoticeShort;
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_options.dart';
import 'package:anime_tv/features/streaming/presentation/playback_setup_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

final setupCommunityLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (_) => AndroidTvBridge.instance.openExternalWebPage,
);

/// Guidance only: no sources are bundled, installed, or enabled on this page.
class BeforeStartScreen extends ConsumerStatefulWidget {
  const BeforeStartScreen({
    required this.onContinue,
    required this.onBack,
    this.busy = false,
    super.key,
  });

  static const introduction =
      'TetoTV does not provide streaming sources. Add your own before watching online.';
  static const torrentDescription = StreamSourceSetupOptions.torrentDescription;
  static const webDescription = StreamSourceSetupOptions.webDescription;
  static const pluginSteps = StreamSourceSetupOptions.pluginSteps;
  static const libraryNote = StreamSourceSetupOptions.localDescription;

  final VoidCallback onContinue;
  final VoidCallback onBack;
  final bool busy;

  @override
  ConsumerState<BeforeStartScreen> createState() => _BeforeStartScreenState();
}

class _BeforeStartScreenState extends ConsumerState<BeforeStartScreen> {
  bool get _shortViewport => MediaQuery.sizeOf(context).height < 600;
  final _back = FocusNode(debugLabel: 'setup.before-start.back');
  final _import = FocusNode(debugLabel: 'setup.before-start.import');
  final _discord = FocusNode(debugLabel: 'setup.before-start.discord');
  final _qr = FocusNode(debugLabel: 'setup.before-start.qr');
  final _setupCheck = FocusNode(debugLabel: 'setup.before-start.setup-check');
  final _continue = FocusNode(debugLabel: 'setup.before-start.continue');
  bool _importing = false;
  bool _openingDiscord = false;
  bool get _canImport =>
      ref.read(setupConfigImportedProvider).valueOrNull == false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _continue.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final node in [
      _back,
      _import,
      _qr,
      _discord,
      _setupCheck,
      _continue,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _importSettings() async {
    if (_importing || widget.busy || !_canImport) return;
    setState(() => _importing = true);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const SettingsBackupScreen(importOnly: true),
      ),
    );
    if (!mounted) return;
    setState(() => _importing = false);
    requestTvFocusAndReveal(_import);
  }

  Future<void> _joinDiscord() async {
    if (_openingDiscord) return;
    setState(() => _openingDiscord = true);
    var opened = false;
    try {
      opened = await ref.read(setupCommunityLauncherProvider)(
        Uri.parse(tetoTvDiscordInvite),
      );
    } catch (_) {
      // No browser on some TVs. Keep the QR and a clipboard fallback usable.
    }
    if (!mounted) return;
    setState(() => _openingDiscord = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
          content: const LocalizedText(
            'Could not open Discord. Scan the QR code or copy the invite.',
          ),
          action: SnackBarAction(
            label: context.tr('Copy Discord invite'),
            onPressed: () async {
              try {
                await Clipboard.setData(
                  const ClipboardData(text: tetoTvDiscordInvite),
                );
              } catch (_) {
                // The still-visible QR remains available without clipboard.
              }
            },
          ),
        ),
      );
    }
  }

  Future<void> _checkSetup() async {
    final route = await showPlaybackSetupCheck(context);
    if (!mounted) return;
    if (route != null) await GoRouter.maybeOf(context)?.push(route);
    if (mounted) requestTvFocusAndReveal(_setupCheck);
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (const [
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.goBack,
      LogicalKeyboardKey.browserBack,
    ].contains(key)) {
      if (event is KeyDownEvent && !widget.busy && !_importing) widget.onBack();
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final nodes = [
      _back,
      _qr,
      _discord,
      _setupCheck,
      if (_canImport) _import,
      _continue,
    ];
    final index = nodes.indexWhere((node) => node.hasFocus);
    if (index < 0) return KeyEventResult.ignored;
    final delta = switch (key) {
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    requestTvFocusAndReveal(nodes[(index + delta).clamp(0, nodes.length - 1)]);
    return KeyEventResult.handled;
  }

  Widget _action({
    required String key,
    required String label,
    required IconData icon,
    required FocusNode focus,
    required VoidCallback onPressed,
    bool primary = false,
  }) => TetoPanelButton(
    key: ValueKey(key),
    focusNode: focus,
    action: TetoPanelAction(
      label: label,
      icon: icon,
      primary: primary,
      onPressed: onPressed,
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !widget.busy && !_importing) widget.onBack();
    },
    child: Focus(
      canRequestFocus: false,
      onKeyEvent: _handleKey,
      child: Scaffold(
        key: const ValueKey('before-start-screen'),
        backgroundColor: context.appPalette.background,
        body: SetupBackdrop(
          child: SafeArea(
            child: Padding(
              padding: context.responsiveScreenPadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          TetoBackButton(
                            key: const ValueKey('before-start-back'),
                            focusNode: _back,
                            onPressed: () {
                              if (!widget.busy) widget.onBack();
                            },
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: SetupBrandHeader(
                              title: 'Before you start',
                              showStatus: false,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: _shortViewport ? 10 : 16),
                      Expanded(
                        child: SingleChildScrollView(
                          key: const ValueKey('before-start-content'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LocalizedText(
                                BeforeStartScreen.introduction,
                                style: TextStyle(
                                  color: context.appPalette.mutedText,
                                  fontSize: 15,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 8),
                              LocalizedText(
                                'You only need one streaming method to get started.',
                                style: TextStyle(
                                  color: context.appPalette.accentBright,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: _shortViewport ? 8 : 14),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  const methods = StreamSourceSetupOptions(
                                    firstRun: true,
                                  );
                                  final tools = _tools(context);
                                  if (constraints.maxWidth >= 740) {
                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(flex: 7, child: methods),
                                        const SizedBox(width: 30),
                                        Expanded(flex: 4, child: tools),
                                      ],
                                    );
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      methods,
                                      const SizedBox(height: 20),
                                      tools,
                                    ],
                                  );
                                },
                              ),
                              SizedBox(height: _shortViewport ? 8 : 14),
                              LocalizedText(
                                installationNoticeShort,
                                style: TextStyle(
                                  color: context.appPalette.mutedText,
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: _shortViewport ? 8 : 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: context.isCompactWidth ? double.infinity : 240,
                          child: _action(
                            key: 'before-start-continue',
                            label: 'Continue setup',
                            icon: widget.busy
                                ? Icons.hourglass_top_rounded
                                : Icons.arrow_forward_rounded,
                            focus: _continue,
                            primary: true,
                            onPressed: () {
                              if (!widget.busy && !_importing) {
                                widget.onContinue();
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _tools(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CopyableQrInteraction(
            data: tetoTvDiscordInvite,
            semanticsLabel: 'QR code for the TetoTV Discord invite',
            confirmationMessage: 'Discord invite copied.',
            focusNode: _qr,
            showHint: false,
            child: Container(
              key: const ValueKey('before-start-discord-qr'),
              width: _shortViewport ? 84 : 100,
              height: _shortViewport ? 84 : 100,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: tetoTvDiscordInvite,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LocalizedText(
                  'Need help?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                _action(
                  key: 'before-start-discord',
                  label: 'Join Discord',
                  icon: _openingDiscord
                      ? Icons.hourglass_top_rounded
                      : Icons.open_in_new_rounded,
                  focus: _discord,
                  onPressed: _joinDiscord,
                ),
                const SizedBox(height: 6),
                _action(
                  key: 'before-start-check-setup',
                  label: 'Check my setup',
                  icon: Icons.fact_check_outlined,
                  focus: _setupCheck,
                  onPressed: _checkSetup,
                ),
              ],
            ),
          ),
        ],
      ),
      if (ref.watch(setupConfigImportedProvider).valueOrNull == false) ...[
        SizedBox(height: _shortViewport ? 8 : 16),
        const LocalizedText(
          'Have a configuration?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        LocalizedText(
          'Import a preconfigured setup to get started faster.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 13,
            height: 1.35,
          ),
        ),
        SizedBox(height: _shortViewport ? 4 : 10),
        _action(
          key: 'before-start-import',
          label: 'Import settings',
          icon: _importing
              ? Icons.hourglass_top_rounded
              : Icons.file_download_outlined,
          focus: _import,
          onPressed: _importSettings,
        ),
      ],
    ],
  );
}
