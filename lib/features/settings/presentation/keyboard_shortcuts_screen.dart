import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class KeyboardShortcutsScreen extends ConsumerStatefulWidget {
  const KeyboardShortcutsScreen({super.key});
  static const routePath = '/settings/keyboard-shortcuts';
  @override
  ConsumerState<KeyboardShortcutsScreen> createState() =>
      _KeyboardShortcutsScreenState();
}

class _KeyboardShortcutsScreenState
    extends ConsumerState<KeyboardShortcutsScreen> {
  String _query = '';
  bool _saving = false;
  Future<void> _save(Future<void> Function() operation) async {
    setState(() => _saving = true);
    try {
      await operation();
    } catch (error) {
      if (!mounted) return;
      final message = error is ShortcutConflict
          ? context.tr('Already used for {action}.', {
              'action': context.tr(error.action.label),
            })
          : context.tr('Could not save shortcuts. Try again.');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(DesktopShortcutAction action) async {
    // Set before pushing the route: no app/player shortcut may fire while a
    // key is being recorded, including fullscreen and interface zoom.
    final capture = ref.read(desktopShortcutCaptureProvider.notifier);
    capture.state = true;
    _ShortcutChoice? result;
    try {
      result = await showTetoDialog<_ShortcutChoice>(
        context: context,
        builder: (_) => _ShortcutCaptureDialog(action: action),
      );
    } finally {
      capture.state = false;
    }
    if (!mounted || result == null) return;
    final choice = result;
    await _save(
      () => ref
          .read(desktopShortcutsProvider.notifier)
          .rebind(action, choice.chord),
    );
  }

  Future<void> _resetAll() async {
    final confirm = await showTetoDialog<bool>(
      context: context,
      builder: (_) => const TetoConfirmationDialog(
        title: 'Reset keyboard shortcuts?',
        message:
            'Restore every shortcut to its default. Other settings will not change.',
        confirmLabel: 'Reset all',
        icon: Icons.restart_alt_rounded,
        confirmIcon: Icons.restart_alt_rounded,
      ),
    );
    if (confirm == true && mounted) {
      await _save(() => ref.read(desktopShortcutsProvider.notifier).resetAll());
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final bindings = ref.watch(desktopShortcutsProvider);
    final enabled = PlatformCapabilities.windows && bindings.loaded && !_saving;
    final actions = DesktopShortcutAction.values
        .where(
          (action) =>
              '${action.group} ${context.tr(action.group)} ${action.label} ${context.tr(action.label)} '
                      '${bindings[action]?.label ?? 'Disabled'} '
                      '${bindings[action] == null ? context.tr('Disabled') : ''}'
                  .toLowerCase()
                  .contains(_query),
        )
        .toList();
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TetoPageHeader(
                  title: 'Keyboard shortcuts',
                  icon: Icons.keyboard_command_key_rounded,
                  onBack: Navigator.of(context).pop,
                  action: PlatformCapabilities.windows
                      ? TextButton.icon(
                          onPressed: enabled ? _resetAll : null,
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          label: Text(context.tr('Reset all')),
                        )
                      : null,
                ),
                const SizedBox(height: TetoUiSpace.section),
                if (!PlatformCapabilities.windows)
                  Expanded(
                    child: TetoBrowseStatus(
                      icon: Icons.keyboard_outlined,
                      title: 'Keyboard customization is available on Windows.',
                      message: '',
                    ),
                  )
                else ...[
                  TextField(
                    key: const ValueKey('keyboard-shortcut-search'),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: context.tr('Search shortcuts'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(
                      'Click a key to change it. Saved on this PC only. Escape/Backspace and controller controls stay unchanged.',
                    ),
                    style: TextStyle(fontSize: 12, color: palette.mutedText),
                  ),
                  const SizedBox(height: TetoUiSpace.compact),
                  Expanded(
                    child: ListView(
                      key: const ValueKey('keyboard-shortcuts-list'),
                      children: [
                        if (actions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(context.tr('No matching shortcuts.')),
                          ),
                        for (final group in [
                          'Navigation',
                          'Display',
                          'Playback',
                        ])
                          if (actions.any((a) => a.group == group)) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 18,
                                bottom: 8,
                              ),
                              child: Text(
                                context.tr(group),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              context.tr(switch (group) {
                                'Navigation' =>
                                  'Search, Settings and navigation shortcuts work with TetoTV’s TV-style browsing.',
                                'Display' =>
                                  'Available throughout the Windows app.',
                                _ =>
                                  'Playback shortcuts work while watching on Windows. Text fields and open menus keep their normal keys.',
                              }),
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.mutedText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: palette.surface,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  for (final action in actions.where(
                                    (a) => a.group == group,
                                  ))
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              context.tr(action.label),
                                              style: const TextStyle(
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minWidth: 110,
                                              maxWidth: 210,
                                            ),
                                            child: OutlinedButton(
                                              key: ValueKey(
                                                'shortcut-edit-${action.name}',
                                              ),
                                              onPressed: enabled
                                                  ? () => _edit(action)
                                                  : null,
                                              child: Text(
                                                bindings[action]?.label ??
                                                    context.tr('Disabled'),
                                                maxLines: 2,
                                                textAlign: TextAlign.center,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            key: ValueKey(
                                              'shortcut-reset-${action.name}',
                                            ),
                                            tooltip: context.tr(
                                              'Reset shortcut',
                                            ),
                                            onPressed:
                                                enabled &&
                                                    bindings[action] !=
                                                        action.defaultChord
                                                ? () => _save(
                                                    () => ref
                                                        .read(
                                                          desktopShortcutsProvider
                                                              .notifier,
                                                        )
                                                        .rebind(
                                                          action,
                                                          action.defaultChord,
                                                        ),
                                                  )
                                                : null,
                                            icon: const Icon(
                                              Icons.restart_alt_rounded,
                                              size: 18,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShortcutChoice {
  const _ShortcutChoice(this.chord);
  final ShortcutChord? chord;
}

class _ShortcutCaptureDialog extends ConsumerStatefulWidget {
  const _ShortcutCaptureDialog({required this.action});
  final DesktopShortcutAction action;
  @override
  ConsumerState<_ShortcutCaptureDialog> createState() =>
      _ShortcutCaptureDialogState();
}

class _ShortcutCaptureDialogState
    extends ConsumerState<_ShortcutCaptureDialog> {
  final _focus = FocusNode(debugLabel: 'shortcut.capture');
  ShortcutChord? _candidate;
  String? _problem;
  DesktopShortcutAction? _conflictAction;
  @override
  void initState() {
    super.initState();
    _candidate = ref.read(desktopShortcutsProvider)[widget.action];
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _record(FocusNode _, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
      return KeyEventResult.handled;
    }
    final chord = ShortcutChord.fromEvent(event);
    if (chord == null) return KeyEventResult.handled;
    final conflict = ref
        .read(desktopShortcutsProvider)
        .conflict(widget.action, chord);
    setState(() {
      _candidate = chord;
      _problem = shortcutValidationProblem(widget.action, chord);
      _conflictAction = _problem == null ? conflict : null;
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr(widget.action.label),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Press the new key combination below, then Save. Press Escape to cancel.',
                ),
                style: TextStyle(
                  color: context.appPalette.mutedText,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 18),
              Focus(
                focusNode: _focus,
                autofocus: true,
                onKeyEvent: _record,
                child: GestureDetector(
                  onTap: _focus.requestFocus,
                  child: Container(
                    key: const ValueKey('shortcut-capture-area'),
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: context.appPalette.surfaceRaised,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.appPalette.accent),
                    ),
                    child: Text(
                      _candidate?.label ?? context.tr('Press a shortcut'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              if (_problem != null || _conflictAction != null) ...[
                const SizedBox(height: 12),
                Text(
                  _conflictAction != null
                      ? context.tr('Already used for {action}.', {
                          'action': context.tr(_conflictAction!.label),
                        })
                      : context.tr(_problem!),
                  key: const ValueKey('shortcut-capture-error'),
                  style: TextStyle(
                    color: context.appPalette.accentBright,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, const _ShortcutChoice(null)),
                    child: Text(context.tr('Disable')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('Cancel')),
                  ),
                  FilledButton(
                    key: const ValueKey('shortcut-capture-save'),
                    onPressed:
                        _candidate != null &&
                            _problem == null &&
                            _conflictAction == null
                        ? () => Navigator.pop(
                            context,
                            _ShortcutChoice(_candidate),
                          )
                        : null,
                    child: Text(context.tr('Save')),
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
