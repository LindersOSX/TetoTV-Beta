import 'dart:async';
import 'package:anime_tv/core/diagnostics/windows_crash_store.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/release_highlights.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_prompt_preferences.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum AppUpdatePromptChoice { dismiss, remindLater }

/// Root-level ownership keeps launch prompts alive when Home redirects to a
/// preferred landing page. Never overlay the player, onboarding, or a dialog.
class AppUpdatePromptScope extends ConsumerStatefulWidget {
  const AppUpdatePromptScope({
    required this.router,
    required this.child,
    super.key,
  });
  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<AppUpdatePromptScope> createState() =>
      _AppUpdatePromptScopeState();
}

class _AppUpdatePromptScopeState extends ConsumerState<AppUpdatePromptScope>
    with WidgetsBindingObserver {
  bool _checkingLaunch = false;
  bool _advancing = false;
  bool _checkedLaunch = false;
  bool _presenting = false;
  bool _scheduled = false;
  String? _installedNotes;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.router.routeInformationProvider.addListener(_schedule);
    WindowsCrashStore.recoveredNativeCrash.addListener(_schedule);
  }

  @override
  void dispose() {
    _retry?.cancel();
    widget.router.routeInformationProvider.removeListener(_schedule);
    WindowsCrashStore.recoveredNativeCrash.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  void _schedule() {
    if (!mounted || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) unawaited(_advance());
    });
    // A lifecycle/timer callback may arrive while the screen is idle, without
    // any widget rebuild to produce the frame that runs this callback.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  BuildContext? get _safeContext {
    if (WidgetsBinding.instance.lifecycleState case final state?
        when state != AppLifecycleState.resumed) {
      return null;
    }
    final path = widget.router.routeInformationProvider.value.uri.path;
    if (!const {
      '/',
      '/search',
      '/my-list',
      '/discover',
      '/calendar',
      '/manga',
      '/downloads',
    }.contains(path)) {
      return null;
    }
    final navigator = widget.router.routerDelegate.navigatorKey.currentState;
    if (navigator == null || navigator.canPop()) return null;
    return navigator.overlay?.context;
  }

  void _retryWhenSafe() {
    _retry ??= Timer(const Duration(seconds: 2), () {
      _retry = null;
      _schedule();
    });
  }

  Future<void> _advance() async {
    if (_advancing || !mounted) return;
    _advancing = true;
    try {
      await _advanceOnce();
    } catch (_) {
      // An unavailable service/platform must never interrupt app launch.
      _checkedLaunch = true;
    } finally {
      _advancing = false;
    }
  }

  Future<void> _advanceOnce() async {
    if (_presenting || _checkingLaunch) return;
    final preferences = ref.read(settingsPreferencesProvider);
    final setup = ref.read(setupProgressProvider);
    if (!preferences.loaded ||
        !preferences.languageChoiceCompleted ||
        !setup.completed) {
      return;
    }
    final updater = ref.read(appUpdateControllerProvider.notifier);
    if (!_checkedLaunch) {
      _checkingLaunch = true;
      try {
        _installedNotes = await updater.takeInstalledReleaseNotes();
        // Always fetch metadata on launch, even if a previous process checked
        // recently. Download/installer approval are separate from discovery.
        await updater.checkForUpdates(downloadAvailable: false);
        _checkedLaunch = true;
      } finally {
        _checkingLaunch = false;
      }
      if (!mounted) return;
    }
    var dialogContext = _safeContext;
    if (WindowsCrashStore.recoveredNativeCrash.value) {
      if (dialogContext == null || !dialogContext.mounted) {
        _retryWhenSafe();
        return;
      }
      _presenting = true;
      WindowsCrashStore.recoveredNativeCrash.value = false;
      await showTetoDialog<void>(
        context: dialogContext,
        builder: (context) => TetoDialogPanel(
          title: 'TetoTV recovered after a crash',
          icon: Icons.restart_alt_rounded,
          message: preferences.anonymousCrashReportingEnabled
              ? 'Your library and saved progress are safe. Open the title again to resume. If available, advanced diagnostics will be included in the automatic crash report.'
              : 'Your library and saved progress are safe. Open the title again to resume. Automatic crash reporting is off.',
          actions: [
            TetoPanelAction(
              label: 'Continue',
              icon: Icons.check_rounded,
              primary: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
      if (!mounted) return;
      _presenting = false;
      dialogContext = _safeContext;
    }
    if (_installedNotes != null) {
      if (dialogContext == null || !dialogContext.mounted) {
        _retryWhenSafe();
        return;
      }
      _presenting = true;
      final notes = _installedNotes!;
      _installedNotes = null;
      await showTetoDialog<void>(
        context: dialogContext,
        builder: (_) => ReleaseHighlightsDialog(notes: notes),
      );
      if (!mounted) return;
      _presenting = false;
      dialogContext = _safeContext;
    }
    final state = ref.read(appUpdateControllerProvider);
    if (!updatePromptHasRelease(state)) return;
    final key = updatePromptReleaseKey(state);
    final choices = ref.read(appUpdatePromptPreferencesProvider);
    if (!await choices.shouldPrompt(key) || !mounted) return;
    // Recheck after storage I/O: a page or modal may have opened meanwhile.
    dialogContext = _safeContext;
    if (dialogContext == null || !dialogContext.mounted) {
      _retryWhenSafe();
      return;
    }
    if (ref.read(appUpdateControllerProvider).release != state.release) {
      _schedule();
      return;
    }
    choices.markShown(key);
    _presenting = true;
    final dialog = showTetoDialog<AppUpdatePromptChoice>(
      context: dialogContext,
      barrierDismissible: false,
      builder: (_) => const AppUpdatePromptDialog(),
    );
    // Preserve the user's existing automatic-download preference. Android's
    // installer still opens only from the explicit Update action below.
    if (state.automaticUpdates && state.phase == AppUpdatePhase.available) {
      unawaited(updater.downloadUpdate(launchInstaller: false));
    }
    final choice = await dialog;
    if (choice == AppUpdatePromptChoice.dismiss) {
      await choices.dismiss(key);
    } else {
      await choices.remindLater(key);
    }
    _presenting = false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appUpdateControllerProvider, (_, _) => _schedule());
    ref.listen(settingsPreferencesProvider, (_, _) => _schedule());
    ref.listen(setupProgressProvider, (_, _) => _schedule());
    _schedule();
    return widget.child;
  }
}

bool updatePromptHasRelease(AppUpdateState state) =>
    state.release != null &&
    {
      AppUpdatePhase.available,
      AppUpdatePhase.downloading,
      AppUpdatePhase.ready,
      AppUpdatePhase.error,
    }.contains(state.phase) &&
    shouldOfferAppRelease(
      currentVersion: state.currentVersion,
      releaseVersion: state.release!.version,
      releaseVersionCode: state.release!.androidVersionCode,
      channel: state.updateChannel,
    );

class AppUpdatePromptDialog extends ConsumerStatefulWidget {
  const AppUpdatePromptDialog({super.key});

  @override
  ConsumerState<AppUpdatePromptDialog> createState() =>
      _AppUpdatePromptDialogState();
}

class _AppUpdatePromptDialogState extends ConsumerState<AppUpdatePromptDialog> {
  bool _requested = false;
  final _notesScroll = ScrollController();

  @override
  void dispose() {
    _notesScroll.dispose();
    super.dispose();
  }

  KeyEventResult _scrollNotes(FocusNode node, KeyEvent event) {
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        !_notesScroll.hasClients) {
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.pageDown => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.pageUp => -1,
      _ => 0,
    };
    if (direction == 0) return KeyEventResult.ignored;
    final target = (_notesScroll.offset + direction * 100).clamp(
      0.0,
      _notesScroll.position.maxScrollExtent,
    );
    if (target == _notesScroll.offset) return KeyEventResult.ignored;
    _notesScroll.jumpTo(target);
    return KeyEventResult.handled;
  }

  Future<void> _update() async {
    if (_requested) return;
    setState(() => _requested = true);
    final updater = ref.read(appUpdateControllerProvider.notifier);
    try {
      final before = ref.read(appUpdateControllerProvider);
      if (before.downloadedPath == null ||
          before.phase != AppUpdatePhase.ready) {
        await updater.downloadUpdate(launchInstaller: false);
      }
      // Closing the dialog during a download must not launch an installer.
      if (mounted &&
          ref.read(appUpdateControllerProvider).phase == AppUpdatePhase.ready) {
        await updater.installDownloadedUpdate();
      }
    } finally {
      if (mounted) setState(() => _requested = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appUpdateControllerProvider);
    final release = state.release;
    final busy = state.isBusy || _requested;
    final palette = context.appPalette;
    return AlertDialog(
      key: const ValueKey('app-update-prompt'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.accent.withValues(alpha: .45)),
      ),
      title: Row(
        children: [
          Icon(
            Icons.system_update_rounded,
            color: palette.accentBright,
            size: 30,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(context.tr('A new TetoTV update is ready'))),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .42,
          ),
          child: TvFocusable(
            key: const ValueKey('update-release-notes'),
            focusScale: 1,
            onKeyEvent: _scrollNotes,
            onPressed: () {
              if (!_notesScroll.hasClients) return;
              _notesScroll.jumpTo(
                (_notesScroll.offset + 100).clamp(
                  0.0,
                  _notesScroll.position.maxScrollExtent,
                ),
              );
            },
            child: SingleChildScrollView(
              controller: _notesScroll,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (release != null)
                    Text(
                      state.updateChannel.versionLabel(release.version),
                      style: TextStyle(
                        color: palette.accentBright,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  const SizedBox(height: 12),
                  ReleaseHighlightsList(notes: release?.notes ?? ''),
                  const SizedBox(height: 16),
                  if (busy) ...[
                    LinearProgressIndicator(
                      value:
                          state.phase == AppUpdatePhase.downloading &&
                              state.progress > 0
                          ? state.progress
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text(context.tr('Preparing update…')),
                  ] else if (state.phase == AppUpdatePhase.error)
                    Text(
                      context.tr(
                        'The update could not finish. Try again or update later in Settings.',
                      ),
                    )
                  else
                    Text(
                      context.tr(
                        'Your accounts, library, and settings stay with you.',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actions: [
        TextButton(
          key: const ValueKey('update-dismiss'),
          onPressed: () =>
              Navigator.pop(context, AppUpdatePromptChoice.dismiss),
          child: Text(context.tr('Dismiss')),
        ),
        OutlinedButton(
          key: const ValueKey('update-remind-later'),
          onPressed: () =>
              Navigator.pop(context, AppUpdatePromptChoice.remindLater),
          child: Text(context.tr('Remind me later')),
        ),
        FilledButton.icon(
          key: const ValueKey('update-now'),
          autofocus: true,
          onPressed: busy ? null : _update,
          icon: const Icon(Icons.system_update_alt_rounded),
          label: Text(context.tr('Update')),
        ),
      ],
    );
  }
}
