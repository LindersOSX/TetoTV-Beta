import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/marketplace/presentation/marketplace_screen.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_continue_button.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_brand_header.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Final, local part of phone setup. Repository import never installs or trusts
/// third-party executables; this screen retains the real explicit approval flow.
class SetupExtensionsScreen extends ConsumerStatefulWidget {
  const SetupExtensionsScreen({super.key});

  static const routePath = '/setup/extensions';

  @override
  ConsumerState<SetupExtensionsScreen> createState() =>
      _SetupExtensionsScreenState();
}

class _SetupExtensionsScreenState extends ConsumerState<SetupExtensionsScreen> {
  final _finishFocus = FocusNode(debugLabel: 'setup.extensions.finish');
  final _selection = SetupExtensionSelectionController();
  bool _loading = true;
  bool _finishing = false;
  bool _installing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_prepare());
    });
  }

  Future<void> _prepare() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      await ref.read(setupProgressProvider.notifier).load();
      final hasRepositories = await ref.read(
        setupExtensionsAvailableProvider.future,
      );
      if (!mounted) return;
      if (!hasRepositories) {
        await _finish();
        return;
      }
      setState(() => _loading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _finishFocus.requestFocus();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _finish() async {
    if (_finishing || _installing) return;
    setState(() => _finishing = true);
    try {
      await ref.read(setupProgressProvider.notifier).complete();
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedText('Setup could not be saved. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  void _back() {
    if (_finishing || _installing) return;
    if (context.canPop()) {
      context.pop();
    } else {
      unawaited(_finish());
    }
  }

  @override
  void dispose() {
    _selection.dispose();
    _finishFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_finishing && !_installing && context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: Scaffold(
      key: const ValueKey('phone-setup-extensions-screen'),
      backgroundColor: context.appPalette.background,
      body: SetupBackdrop(
        child: SafeArea(
          minimum: context.responsiveScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SetupBrandHeader(showStatus: false, title: 'Set up TetoTV'),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const TetoBrowseLoading(title: 'Preparing setup')
                    : _failed
                    ? TetoBrowseError(
                        title: 'Could not load sources',
                        message: 'Check your connection and try again.',
                        onRetry: () {
                          ref.invalidate(setupExtensionsAvailableProvider);
                          unawaited(_prepare());
                        },
                      )
                    : SetupExtensionsContent(
                        selectionController: _selection,
                        continueFocusNode: _finishFocus,
                        onBusyChanged: (busy) {
                          if (mounted) setState(() => _installing = busy);
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TetoBackButton(
                    key: const ValueKey('setup-extensions-back'),
                    onPressed: _back,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: SetupExtensionsContinueButton(
                          key: const ValueKey('setup-extensions-finish'),
                          controller: _selection,
                          focusNode: _finishFocus,
                          enabled: !_loading && !_failed,
                          busy: _finishing,
                          idleLabel: 'Start TetoTV',
                          onContinue: () => unawaited(_finish()),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Shared with on-device onboarding so both setup methods use exactly the
/// same source selection, batch installation and trust checks.
class SetupExtensionsContent extends StatelessWidget {
  const SetupExtensionsContent({
    required this.selectionController,
    this.continueFocusNode,
    this.onBusyChanged,
    super.key,
  });

  final SetupExtensionSelectionController selectionController;
  final FocusNode? continueFocusNode;
  final ValueChanged<bool>? onBusyChanged;

  @override
  Widget build(BuildContext context) => MarketplaceScreen(
    key: const ValueKey('setup-extensions-step'),
    setupMode: true,
    onSetupInstallBusyChanged: onBusyChanged,
    setupSelectionController: selectionController,
    setupContinueFocusNode: continueFocusNode,
    setupHeader: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SetupSectionHeading(
        compact: context.isCompactWidth,
        icon: Icons.extension_outlined,
        title: 'Install extensions',
        subtitle:
            'Select the extensions you want, then choose Continue to install them. You can add more later.',
      ),
    ),
  );
}
