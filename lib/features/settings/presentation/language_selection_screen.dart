import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:anime_tv/features/settings/presentation/setup_brand_header.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/settings/presentation/before_start_screen.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the router's content unmounted until the first-run language decision.
/// Returning users bypass this screen without changing audio or CC preferences.
class LanguageSelectionGate extends ConsumerWidget {
  const LanguageSelectionGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(settingsPreferencesProvider);
    if (!preferences.loaded) {
      return const ColoredBox(
        color: Color(0xFF07090D),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!preferences.languageChoiceCompleted) {
      // The gate sits above the router Navigator and deliberately keeps its
      // account/network content unmounted. A local Navigator lets a new user
      // import safely without first completing language or account setup.
      return const _FirstLaunchSetupNavigator();
    }
    return child;
  }
}

class _FirstLaunchSetupNavigator extends StatefulWidget {
  const _FirstLaunchSetupNavigator();
  @override
  State<_FirstLaunchSetupNavigator> createState() =>
      _FirstLaunchSetupNavigatorState();
}

class _FirstLaunchSetupNavigatorState extends State<_FirstLaunchSetupNavigator>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The regular Router is intentionally unmounted behind the language gate.
  // Forward Android Back to this local stack so import never exits the app.
  @override
  Future<bool> didPopRoute() async =>
      await _navigator.currentState?.maybePop() ?? false;
  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onKeyEvent: (_, event) {
      if (const [
            LogicalKeyboardKey.escape,
            LogicalKeyboardKey.goBack,
            LogicalKeyboardKey.browserBack,
          ].contains(event.logicalKey) &&
          _navigator.currentState?.canPop() == true) {
        if (event is KeyDownEvent) _navigator.currentState!.maybePop();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => const LanguageSelectionScreen(),
      ),
    ),
  );
}

class LanguageSelectionScreen extends ConsumerStatefulWidget {
  const LanguageSelectionScreen({this.onLanguageSelected, super.key});

  /// Setup may revisit this step without resetting the persisted language gate.
  final VoidCallback? onLanguageSelected;

  @override
  ConsumerState<LanguageSelectionScreen> createState() =>
      _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState
    extends ConsumerState<LanguageSelectionScreen> {
  bool _saving = false;
  bool _importing = false;
  bool _showBeforeStart = false;
  int _importReturnIndex = 0;
  final _importFocus = FocusNode(debugLabel: 'setup.language.import');
  bool get _canImport =>
      ref.read(setupConfigImportedProvider).valueOrNull == false;
  final _languageFocusNodes = [
    for (final language in AppLanguage.values)
      FocusNode(debugLabel: 'setup.language.${language.code}'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final language = ref.read(settingsPreferencesProvider).interfaceLanguage;
      _languageFocusNodes[language.index].requestFocus();
    });
  }

  @override
  void dispose() {
    _importFocus.dispose();
    for (final node in _languageFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handleDirection(int index, int columns, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final target = switch (key) {
      LogicalKeyboardKey.arrowUp => index - columns,
      LogicalKeyboardKey.arrowDown => index + columns,
      LogicalKeyboardKey.arrowLeft => index % columns > 0 ? index - 1 : index,
      LogicalKeyboardKey.arrowRight =>
        index % columns < columns - 1 ? index + 1 : index,
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    if (!_saving &&
        key == LogicalKeyboardKey.arrowDown &&
        target >= _languageFocusNodes.length) {
      if (_canImport) {
        _importReturnIndex = index;
        _importFocus.requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (!_saving && target >= 0 && target < _languageFocusNodes.length) {
      _languageFocusNodes[target].requestFocus();
    }
    return KeyEventResult.handled;
  }

  Future<void> _choose(AppLanguage language) async {
    if (_saving) return;
    setState(() => _saving = true);
    // Mark setup started before language/media preferences are written. The
    // legacy setup migration otherwise sees those keys as an existing install.
    await ref.read(setupProgressProvider.notifier).start();
    if (!mounted) return;
    var preserveMediaPreferences = true;
    try {
      preserveMediaPreferences =
          await ref
              .read(secureStorageProvider)
              .read(key: configurationSetupPendingStorageKey) ==
          'true';
    } catch (_) {
      // A temporary marker-read failure must not overwrite imported media
      // preferences or leave the language screen permanently saving.
    }
    if (!mounted) return;
    await ref
        .read(settingsPreferencesProvider.notifier)
        .setInterfaceLanguage(
          language,
          updateMediaPreferences: !preserveMediaPreferences,
          completeChoice: false,
        );
    if (mounted) {
      setState(() {
        _saving = false;
        _showBeforeStart = true;
      });
    }
  }

  Future<void> _continueSetup() async {
    if (_saving) return;
    setState(() => _saving = true);
    await ref
        .read(settingsPreferencesProvider.notifier)
        .completeLanguageChoice();
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onLanguageSelected?.call();
  }

  void _returnToLanguages() {
    if (_saving) return;
    setState(() => _showBeforeStart = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final language = ref.read(settingsPreferencesProvider).interfaceLanguage;
      _languageFocusNodes[language.index].requestFocus();
    });
  }

  Future<void> _importSettings() async {
    if (_saving || _importing || !_canImport) return;
    setState(() => _importing = true);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const SettingsBackupScreen(importOnly: true),
      ),
    );
    if (mounted) {
      setState(() => _importing = false);
      _importFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showBeforeStart) {
      return BeforeStartScreen(
        onContinue: _continueSetup,
        onBack: _returnToLanguages,
        busy: _saving,
      );
    }
    final palette = context.appPalette;
    final canImport =
        ref.watch(setupConfigImportedProvider).valueOrNull == false;
    return Scaffold(
      key: const ValueKey('first-launch-language-screen'),
      backgroundColor: palette.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final padding = context.responsiveScreenPadding;
            final wide =
                constraints.maxWidth >= 700 &&
                constraints.maxWidth > constraints.maxHeight;
            final compact = wide && constraints.maxHeight < 620;
            final columns = wide ? 2 : 1;
            final gap = compact ? 10.0 : 14.0;
            return SetupBackdrop(
              child: SingleChildScrollView(
                padding: padding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - padding.vertical).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SetupBrandHeader(showStatus: wide),
                          SizedBox(height: compact ? 18 : 28),
                          SetupPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SetupSectionHeading(
                                  icon: Icons.language_rounded,
                                  title: 'Choose your language',
                                  subtitle:
                                      'This sets the app language and preferred audio and captions. You can change them separately later.',
                                  compact: compact || !wide,
                                ),
                                SizedBox(height: compact ? 18 : 24),
                                for (
                                  var row = 0;
                                  row <
                                      (AppLanguage.values.length / columns)
                                          .ceil();
                                  row++
                                ) ...[
                                  if (row > 0) SizedBox(height: gap),
                                  Row(
                                    children: [
                                      for (
                                        var column = 0;
                                        column < columns;
                                        column++
                                      ) ...[
                                        if (column > 0) SizedBox(width: gap),
                                        Expanded(
                                          child: _LanguageChoiceCard(
                                            language: AppLanguage
                                                .values[row * columns + column],
                                            focusNode:
                                                _languageFocusNodes[row *
                                                        columns +
                                                    column],
                                            compact: compact,
                                            enabled: !_saving,
                                            onPressed: () => _choose(
                                              AppLanguage.values[row * columns +
                                                  column],
                                            ),
                                            onKeyEvent: (_, event) =>
                                                _handleDirection(
                                                  row * columns + column,
                                                  columns,
                                                  event,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                                if (canImport) ...[
                                  const SizedBox(height: 16),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TvFocusable(
                                      key: const ValueKey(
                                        'language-import-settings',
                                      ),
                                      focusNode: _importFocus,
                                      enabled: !_saving && !_importing,
                                      focusScale: 1,
                                      borderRadius: BorderRadius.circular(14),
                                      onPressed: _importSettings,
                                      onKeyEvent: (_, event) {
                                        if (event.logicalKey ==
                                            LogicalKeyboardKey.arrowUp) {
                                          if (event is KeyDownEvent ||
                                              event is KeyRepeatEvent) {
                                            _languageFocusNodes[_importReturnIndex]
                                                .requestFocus();
                                          }
                                          return KeyEventResult.handled;
                                        }
                                        return KeyEventResult.ignored;
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.restore_rounded,
                                              size: 20,
                                              color: palette.accentBright,
                                            ),
                                            const SizedBox(width: 8),
                                            const Flexible(
                                              child: LocalizedText(
                                                'Import settings',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LanguageChoiceCard extends StatelessWidget {
  const _LanguageChoiceCard({
    required this.language,
    required this.focusNode,
    required this.compact,
    required this.enabled,
    required this.onPressed,
    required this.onKeyEvent,
  });

  final AppLanguage language;
  final FocusNode focusNode;
  final bool compact;
  final bool enabled;
  final VoidCallback onPressed;
  final FocusOnKeyEventCallback onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final radius = BorderRadius.circular(TetoBoxStyle.radius);
    return TvFocusable(
      key: ValueKey('choose-language-${language.code}'),
      focusNode: focusNode,
      enabled: enabled,
      focusScale: 1,
      showFocusContrastKeyline: false,
      borderRadius: radius,
      onPressed: onPressed,
      onKeyEvent: onKeyEvent,
      onFocusChanged: (focused) {
        if (focused && focusNode.context != null) {
          Scrollable.ensureVisible(
            focusNode.context!,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      },
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 64 : 76),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 20,
          vertical: 12,
        ),
        decoration: TetoBoxStyle.decoration(palette),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.selectableSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: palette.accent.withValues(alpha: .42),
                ),
              ),
              child: Text(
                language.code.toUpperCase(),
                style: TextStyle(
                  color: palette.accentBright,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .5,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                language.nativeName,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: compact ? 21 : 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_rounded,
              color: palette.accentBright,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
