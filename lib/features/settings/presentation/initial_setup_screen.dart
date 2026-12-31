import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'dart:async';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/settings/application/setup_extensions_provider.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_screen.dart';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/discord/application/discord_account_link_resolver.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/discord/presentation/discord_minimum_age_confirmation_dialog.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_continue_button.dart';
import 'package:anime_tv/features/marketplace/presentation/source_pairing_dialog.dart';
import 'package:anime_tv/features/settings/application/all_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/application/torbox_settings_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_brand_header.dart';
import 'package:anime_tv/features/settings/presentation/setup_chrome.dart';
import 'package:anime_tv/features/settings/presentation/setup_credential_dialog.dart';
import 'package:anime_tv/features/settings/presentation/setup_privacy_details_dialog.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class InitialSetupScreen extends ConsumerStatefulWidget {
  const InitialSetupScreen({this.returnToMethodChoice = false, super.key});

  final bool returnToMethodChoice;

  @override
  ConsumerState<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends ConsumerState<InitialSetupScreen> {
  static const _stepCount = 6;
  static const _stepNames = [
    'Streaming',
    'Extensions',
    'Accounts',
    'Playback',
    'Customize',
    'Privacy',
  ];
  PageController? _pages;
  late final List<FocusNode> _firstChoiceFocusNodes = List.generate(
    _stepCount,
    (index) => FocusNode(
      debugLabel: index == 1
          ? 'setup.extensions.first-choice'
          : 'setup.step.${index > 1 ? index - 1 : index}.first-choice',
    ),
  );
  final _continueFocusNode = FocusNode(debugLabel: 'setup.continue');
  final _extensionSelection = SetupExtensionSelectionController();
  bool _finishing = false;
  bool _transitioning = false;
  bool _ready = false;
  int _step = 0;
  bool _hasExtensions = false;
  bool _installingExtensions = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(deviceSetupProvider).report == null) {
        unawaited(ref.read(deviceSetupProvider.notifier).scan());
      }
      unawaited(_restoreProgress());
    });
  }

  Future<void> _restoreProgress() async {
    final progress = ref.read(setupProgressProvider.notifier);
    await progress.load();
    await progress.start();
    if (!mounted) return;
    final saved = ref.read(setupProgressProvider);
    final hasExtensions = await _checkExtensions();
    if (!mounted) return;
    var index = saved.completed ? 0 : saved.step.index;
    if (saved.step == OnDeviceSetupStep.extensions && !hasExtensions) {
      index = OnDeviceSetupStep.accounts.index;
    }
    _pages = PageController(initialPage: index);
    setState(() {
      _hasExtensions = hasExtensions;
      _step = index;
      _ready = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusCurrentStep();
    });
  }

  void _focusCurrentStep() {
    final focusNode =
        (OnDeviceSetupStep.values[_step] == OnDeviceSetupStep.customize ||
            OnDeviceSetupStep.values[_step] == OnDeviceSetupStep.extensions)
        ? _continueFocusNode
        : _firstChoiceFocusNodes[_step];
    if (focusNode.context != null) focusNode.requestFocus();
  }

  Future<bool> _checkExtensions() async {
    try {
      return await ref.read(setupExtensionsAvailableProvider.future);
    } catch (_) {
      // Only insert this optional page with evidence of a configured repo.
      // Accounts/setup remain usable if preference storage is unavailable.
      return false;
    }
  }

  @override
  void dispose() {
    _extensionSelection.dispose();
    _pages?.dispose();
    for (final node in _firstChoiceFocusNodes) {
      node.dispose();
    }
    _continueFocusNode.dispose();
    super.dispose();
  }

  Future<void> _setStep(int step) async {
    var next = step.clamp(0, _stepCount - 1);
    if (!_ready ||
        _finishing ||
        _transitioning ||
        _installingExtensions ||
        next == _step) {
      return;
    }
    _transitioning = true;
    try {
      if (next == OnDeviceSetupStep.extensions.index) {
        final hasExtensions = await _checkExtensions();
        if (!mounted) return;
        _hasExtensions = hasExtensions;
        if (!hasExtensions) next += step > _step ? 1 : -1;
      }
      setState(() => _step = next);
      await Future.wait([
        ref
            .read(setupProgressProvider.notifier)
            .saveStep(OnDeviceSetupStep.values[next]),
        _pages!.animateToPage(
          next,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        ),
      ]);
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // The customization guide has no choices. Keep the next action
          // ready for remote users, including when returning with Back.
          if (mounted) _focusCurrentStep();
        });
      }
    } finally {
      _transitioning = false;
    }
  }

  Future<void> _finish() async {
    if (!_ready || _finishing || _installingExtensions) return;
    _finishing = true;
    final deviceSetup = ref.read(deviceSetupProvider.notifier);
    final setupProgress = ref.read(setupProgressProvider.notifier);
    try {
      deviceSetup.persistWhenReady();
      await setupProgress.complete();
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    } finally {
      _finishing = false;
    }
  }

  Future<void> _handleBack() async {
    if (!_ready || _transitioning || _finishing || _installingExtensions) {
      return;
    }
    if (_step > 0) {
      await _setStep(_step - 1);
      return;
    }
    if (widget.returnToMethodChoice) {
      context.go('/setup/start?focus=tv');
      return;
    }
    final leave = await showTetoDialog<bool>(
      context: context,
      builder: (_) => const TetoConfirmationDialog(
        title: 'Leave setup?',
        message: 'You can finish these choices later from Settings.',
        cancelLabel: 'Keep setting up',
        confirmLabel: 'Leave setup',
        icon: Icons.settings_outlined,
        confirmIcon: Icons.logout_rounded,
      ),
    );
    if (leave == true && mounted) await _finish();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    final hasExtensions =
        ref.watch(setupExtensionsAvailableProvider).valueOrNull ??
        _hasExtensions;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Scaffold(
        backgroundColor: context.appPalette.background,
        body: SetupBackdrop(
          child: !_ready
              ? const TetoBrowseLoading(title: 'Preparing setup')
              : SafeArea(
                  minimum: context.responsiveScreenPadding,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SetupBrandHeader(
                              showStatus: false,
                              title: 'Set up TetoTV',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _SetupProgress(
                        step: _step - (!hasExtensions && _step > 1 ? 1 : 0),
                        count: _stepCount - (hasExtensions ? 0 : 1),
                        label: _stepNames[_step],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: PageView(
                          controller: _pages,
                          physics: const NeverScrollableScrollPhysics(),
                          children:
                              [
                                    _StreamingStep(
                                      firstFocusNode: _firstChoiceFocusNodes[0],
                                    ),
                                    SetupExtensionsContent(
                                      selectionController: _extensionSelection,
                                      continueFocusNode: _continueFocusNode,
                                      onBusyChanged: (busy) {
                                        if (mounted) {
                                          setState(
                                            () => _installingExtensions = busy,
                                          );
                                        }
                                      },
                                    ),
                                    _AccountsStep(
                                      firstFocusNode: _firstChoiceFocusNodes[2],
                                      continueFocusNode: _continueFocusNode,
                                    ),
                                    _PlaybackStep(
                                      preferences: preferences,
                                      firstFocusNode: _firstChoiceFocusNodes[3],
                                      continueFocusNode: _continueFocusNode,
                                    ),
                                    const _CustomizationGuideStep(),
                                    _PrivacyStep(
                                      preferences: preferences,
                                      firstFocusNode: _firstChoiceFocusNodes[5],
                                      continueFocusNode: _continueFocusNode,
                                    ),
                                  ]
                                  .asMap()
                                  .entries
                                  .map(
                                    (entry) => ExcludeFocus(
                                      excluding: entry.key != _step,
                                      child: entry.value,
                                    ),
                                  )
                                  .toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (_step > 0 || widget.returnToMethodChoice)
                            TetoBackButton(
                              key: const ValueKey('setup-method-back'),
                              onPressed: _handleBack,
                            ),
                          const Spacer(),
                          if (_step == OnDeviceSetupStep.extensions.index)
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 360,
                                ),
                                child: SetupExtensionsContinueButton(
                                  key: const ValueKey(
                                    'setup-extensions-continue',
                                  ),
                                  controller: _extensionSelection,
                                  focusNode: _continueFocusNode,
                                  onContinue: () => _setStep(_step + 1),
                                ),
                              ),
                            )
                          else
                            _SetupButton(
                              label: _step == _stepCount - 1
                                  ? 'Finish'
                                  : 'Continue',
                              icon: _step == _stepCount - 1
                                  ? Icons.check_rounded
                                  : Icons.arrow_forward_rounded,
                              primary: true,
                              focusNode: _continueFocusNode,
                              onPressed: _installingExtensions
                                  ? null
                                  : _step == _stepCount - 1
                                  ? _finish
                                  : () => _setStep(_step + 1),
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
}

class _CustomizationGuideStep extends StatelessWidget {
  const _CustomizationGuideStep();

  @override
  Widget build(BuildContext context) => _SetupPage(
    icon: Icons.tune_rounded,
    title: 'Make TetoTV yours',
    subtitle: 'Customize anytime in Settings. No need to decide now.',
    child: LayoutBuilder(
      builder: (context, constraints) {
        const guides = [
          _CustomizationGuideCard(
            icon: Icons.dashboard_customize_outlined,
            title: 'Display Studio',
            description: 'Home layout, poster sizes, and navigation.',
            settingsSection: 'Theme & display',
          ),
          _CustomizationGuideCard(
            icon: Icons.palette_outlined,
            title: 'Theme Studio',
            description: 'Colors, accents, and the app’s look.',
            settingsSection: 'Theme & display',
          ),
          _CustomizationGuideCard(
            icon: Icons.closed_caption_outlined,
            title: 'Caption Studio',
            description: 'Subtitle size, style, and background.',
            settingsSection: 'Closed captions',
          ),
        ];
        if (constraints.maxWidth >= 650) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: guides[0]),
                const SizedBox(width: 12),
                Expanded(child: guides[1]),
                const SizedBox(width: 12),
                Expanded(child: guides[2]),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            guides[0],
            const SizedBox(height: 10),
            guides[1],
            const SizedBox(height: 10),
            guides[2],
          ],
        );
      },
    ),
  );
}

/// Informational only: setup does not change appearance or launch a studio.
class _CustomizationGuideCard extends StatelessWidget {
  const _CustomizationGuideCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.settingsSection,
  });

  final IconData icon;
  final String title;
  final String description;
  final String settingsSection;

  @override
  Widget build(BuildContext context) => SetupContentCard(
    key: ValueKey('setup-guide-$title'),
    icon: icon,
    title: title,
    description: description,
    footer: LocalizedText(
      'Settings → {section}',
      arguments: {
        'section': TetoLocalizations.of(context).text(settingsSection),
      },
      style: TextStyle(color: context.appPalette.accentBright, fontSize: 11),
    ),
  );
}

class _PlaybackStep extends ConsumerWidget {
  const _PlaybackStep({
    required this.preferences,
    required this.firstFocusNode,
    required this.continueFocusNode,
  });

  final SettingsPreferences preferences;
  final FocusNode firstFocusNode;
  final FocusNode continueFocusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(settingsPreferencesProvider.notifier);
    final titlePreference = ref.watch(titleLanguagePreferenceProvider);
    final report = ref.watch(deviceSetupProvider).report;
    final showCompatibilityAdvice =
        report != null &&
        report.profile.sdk > 0 &&
        !report.profile.codecs.any(
          (codec) => codec.hardware && codec.mime == 'video/avc',
        );
    return _SetupPage(
      icon: Icons.play_circle_outline_rounded,
      title: 'Choose your playback defaults',
      subtitle: 'Set your language, subtitles, input, and skipping.',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns = constraints.maxWidth >= 700;
          final blockWidth = twoColumns
              ? (constraints.maxWidth - 12) / 2
              : constraints.maxWidth;
          Widget block(Widget child) =>
              SizedBox(width: blockWidth, child: child);

          return Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.start,
            children: [
              block(
                _SetupChoiceRow(
                  label: 'Audio & subtitle default',
                  icon: Icons.translate_rounded,
                  children: [
                    for (final audio in PlaybackAudioPreference.values)
                      _SetupChoice(
                        label: audio.displayName,
                        focusNode: audio == PlaybackAudioPreference.values.first
                            ? firstFocusNode
                            : null,
                        selected: preferences.preferredAudio == audio,
                        onPressed: () => controller.setPreferredAudio(audio),
                      ),
                  ],
                ),
              ),
              block(
                _SetupChoiceRow(
                  label: 'Anime title language',
                  icon: Icons.title_rounded,
                  children: [
                    for (final language in TitleLanguagePreference.values)
                      _SetupChoice(
                        label: language.displayName,
                        onKeyEvent:
                            language == TitleLanguagePreference.values.last
                            ? (_, event) => handleTvDirectionalFocusEvent(
                                event,
                                TvDirectionalFocusCallbacks(
                                  right: () => _requestSetupFocus(
                                    continueFocusNode,
                                    towardEnd: true,
                                  ),
                                ),
                              )
                            : null,
                        selected: titlePreference == language,
                        onPressed: () => ref
                            .read(titleLanguagePreferenceProvider.notifier)
                            .setPreference(language),
                      ),
                  ],
                ),
              ),
              block(
                _SetupChoiceRow(
                  label: 'Text input',
                  icon: Icons.keyboard_outlined,
                  children: [
                    _SetupChoice(
                      label: 'TetoTV keyboard',
                      selected: preferences.useBuiltInKeyboard,
                      onPressed: () => controller.setUseBuiltInKeyboard(true),
                    ),
                    _SetupChoice(
                      label: 'Device keyboard',
                      selected: !preferences.useBuiltInKeyboard,
                      onPressed: () => controller.setUseBuiltInKeyboard(false),
                    ),
                  ],
                ),
              ),
              block(
                _SetupChoiceRow(
                  label: 'Automatic skipping',
                  icon: Icons.skip_next_outlined,
                  children: [
                    _SetupChoice(
                      label: 'Skip intros',
                      selected: preferences.autoSkipIntros,
                      onPressed: () => controller.setAutoSkipIntros(
                        !preferences.autoSkipIntros,
                      ),
                    ),
                    _SetupChoice(
                      label: 'Skip outros',
                      onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                        event,
                        TvDirectionalFocusCallbacks(
                          right: () => _requestSetupFocus(
                            continueFocusNode,
                            towardEnd: true,
                          ),
                        ),
                      ),
                      selected: preferences.autoSkipOutros,
                      onPressed: () => controller.setAutoSkipOutros(
                        !preferences.autoSkipOutros,
                      ),
                    ),
                  ],
                ),
              ),
              if (showCompatibilityAdvice)
                SizedBox(
                  width: constraints.maxWidth,
                  child: const _SetupNote(
                    key: ValueKey('setup-compatibility-warning'),
                    icon: Icons.info_outline_rounded,
                    text:
                        'For smoother playback on this TV, start with 1080p H.264 releases. TetoTV will use compatibility playback automatically.',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// Reveal only the step's vertical phone scroller. Walking every ancestor would
// also move the horizontal setup pager without changing the selected step.
void _requestSetupFocus(FocusNode node, {bool towardEnd = false}) {
  final targetContext = node.context;
  if (targetContext == null || !node.canRequestFocus) return;
  node.requestFocus();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = node.context;
    if (context == null || !node.hasFocus) return;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null ||
        axisDirectionToAxis(scrollable.axisDirection) != Axis.vertical) {
      return;
    }
    final target = context.findRenderObject();
    if (target == null || !target.attached) return;
    unawaited(
      scrollable.position.ensureVisible(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        alignmentPolicy: towardEnd
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
  });
}

class _AccountsStep extends ConsumerStatefulWidget {
  const _AccountsStep({
    required this.firstFocusNode,
    required this.continueFocusNode,
  });

  final FocusNode firstFocusNode;
  final FocusNode continueFocusNode;

  @override
  ConsumerState<_AccountsStep> createState() => _AccountsStepState();
}

class _AccountsStepState extends ConsumerState<_AccountsStep> {
  final _connectFocusNode = FocusNode(debugLabel: 'setup.accounts.connect');
  final _manualFocusNode = FocusNode(debugLabel: 'setup.accounts.manual');
  final _discordFocusNode = FocusNode(debugLabel: 'setup.accounts.discord');
  final _trackerFocusNodes = {
    for (final provider in TrackingProvider.values.skip(1))
      provider: FocusNode(debugLabel: 'setup.accounts.${provider.name}'),
  };
  void _focusConnect() => _requestSetupFocus(_connectFocusNode);
  void _focusContinue() =>
      _requestSetupFocus(widget.continueFocusNode, towardEnd: true);

  @override
  void dispose() {
    _connectFocusNode.dispose();
    _manualFocusNode.dispose();
    _discordFocusNode.dispose();
    for (final node in _trackerFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    final accounts = ref.watch(trackingAccountsControllerProvider);
    final trackingConnected = accounts.isConnected(
      preferences.trackingProvider,
    );
    final isTelevision = ref.watch(isTelevisionProvider);
    final discord = ref.watch(discordPresenceControllerProvider);
    final discordController = ref.read(
      discordPresenceControllerProvider.notifier,
    );
    final canLinkDiscord = discord.loaded && discord.available && !discord.busy;
    void focusDiscordOrContinue() {
      if (canLinkDiscord) {
        _requestSetupFocus(_discordFocusNode, towardEnd: true);
      } else {
        _focusContinue();
      }
    }

    final discordLabel = discord.busy
        ? 'Connecting Discord'
        : !discord.loaded
        ? 'Checking Discord'
        : !discord.available
        ? 'Discord unavailable on this device'
        : discord.desktopClient
        ? discord.enabled
              ? 'Discord desktop presence enabled'
              : 'Enable Discord desktop presence (optional)'
        : discord.linked
        ? discord.enabled
              ? 'Discord linked and enabled'
              : 'Discord linked but disabled'
        : 'Link Discord (optional)';
    return _SetupPage(
      icon: Icons.people_alt_outlined,
      title: 'Connect your accounts',
      subtitle: 'Sync your watchlist and Discord presence, or skip either one.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SetupCardRow(
            children: [
              SetupContentCard(
                key: const ValueKey('setup-accounts-tracker-card'),
                icon: Icons.bookmark_outline_rounded,
                title: 'Anime list',
                footer: Text(
                  context.tr(
                    'Tracking updates: {timing}. Change this anytime in Settings.',
                    {
                      'timing': context.tr(
                        preferences.trackerUpdateThreshold.displayName,
                      ),
                    },
                  ),
                  key: const ValueKey('setup-tracker-timing'),
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SetupOptions(
                      children: [
                        for (final provider in TrackingProvider.values)
                          _SetupChoice(
                            label: provider.displayName,
                            focusNode: provider == TrackingProvider.values.first
                                ? widget.firstFocusNode
                                : _trackerFocusNodes[provider],
                            selected: preferences.trackingProvider == provider,
                            onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                              event,
                              TvDirectionalFocusCallbacks(
                                left: switch (provider) {
                                  TrackingProvider.myAnimeList =>
                                    () => _requestSetupFocus(
                                      widget.firstFocusNode,
                                    ),
                                  TrackingProvider.simkl =>
                                    () => _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .kitsu]!,
                                    ),
                                  _ => () {},
                                },
                                right: switch (provider) {
                                  TrackingProvider.anilist =>
                                    () => _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .myAnimeList]!,
                                    ),
                                  TrackingProvider.kitsu =>
                                    () => _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .simkl]!,
                                    ),
                                  _ => focusDiscordOrContinue,
                                },
                                down: () {
                                  if (provider == TrackingProvider.anilist) {
                                    _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .kitsu]!,
                                    );
                                    return;
                                  }
                                  if (provider ==
                                      TrackingProvider.myAnimeList) {
                                    _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .simkl]!,
                                    );
                                    return;
                                  }
                                  // Keep the bottom tracker row in its
                                  // action column: Kitsu -> QR, SIMKL -> manual.
                                  _requestSetupFocus(
                                    provider == TrackingProvider.simkl
                                        ? _manualFocusNode
                                        : _connectFocusNode,
                                  );
                                },
                                up: switch (provider) {
                                  TrackingProvider.kitsu =>
                                    () => _requestSetupFocus(
                                      widget.firstFocusNode,
                                    ),
                                  TrackingProvider.simkl =>
                                    () => _requestSetupFocus(
                                      _trackerFocusNodes[TrackingProvider
                                          .myAnimeList]!,
                                    ),
                                  _ => null,
                                },
                              ),
                            ),
                            onPressed: () => ref
                                .read(settingsPreferencesProvider.notifier)
                                .setTrackingProvider(provider),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _SetupButton(
                          focusNode: _connectFocusNode,
                          label: trackingConnected
                              ? '${preferences.trackingProvider.displayName} connected'
                              : 'Connect ${preferences.trackingProvider.displayName}',
                          icon: trackingConnected
                              ? Icons.check_rounded
                              : Icons.qr_code_rounded,
                          onKeyEvent: (_, event) =>
                              handleTvDirectionalFocusEvent(
                                event,
                                TvDirectionalFocusCallbacks(
                                  up: () => _requestSetupFocus(
                                    _trackerFocusNodes[TrackingProvider.kitsu]!,
                                  ),
                                  down: focusDiscordOrContinue,
                                  right: () =>
                                      _requestSetupFocus(_manualFocusNode),
                                ),
                              ),
                          onPressed: () => context.push(switch (preferences
                              .trackingProvider) {
                            TrackingProvider.anilist => '/pair/anilist',
                            TrackingProvider.myAnimeList => '/pair/myanimelist',
                            TrackingProvider.kitsu => '/pair/kitsu',
                            TrackingProvider.simkl => '/pair/simkl',
                          }),
                        ),
                        _SetupButton(
                          key: const ValueKey('setup-tracker-manual'),
                          focusNode: _manualFocusNode,
                          label: 'Add manually',
                          icon: Icons.keyboard_outlined,
                          onKeyEvent: (_, event) =>
                              handleTvDirectionalFocusEvent(
                                event,
                                TvDirectionalFocusCallbacks(
                                  left: _focusConnect,
                                  up: () => _requestSetupFocus(
                                    _trackerFocusNodes[TrackingProvider.simkl]!,
                                  ),
                                  down: focusDiscordOrContinue,
                                  right: focusDiscordOrContinue,
                                ),
                              ),
                          onPressed: () => showSetupTrackingTokenDialog(
                            context,
                            preferences.trackingProvider,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SetupContentCard(
                key: const ValueKey('setup-accounts-discord-card'),
                icon: Icons.forum_outlined,
                title: 'Discord presence',
                footer: LocalizedText(
                  'Connections are optional. TetoTV never sees or stores your account passwords.',
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!canLinkDiscord)
                      _FeaturePill(Icons.forum_rounded, discordLabel)
                    else
                      _SetupButton(
                        focusNode: _discordFocusNode,
                        label: discordLabel,
                        icon: discord.linked
                            ? Icons.check_rounded
                            : Icons.forum_rounded,
                        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                          event,
                          TvDirectionalFocusCallbacks(
                            down: _focusContinue,
                            right: _focusContinue,
                            up: _focusConnect,
                            left: () => _requestSetupFocus(
                              _trackerFocusNodes[TrackingProvider.myAnimeList]!,
                            ),
                          ),
                        ),
                        onPressed: discord.linked
                            ? () =>
                                  discordController.setEnabled(!discord.enabled)
                            : () async {
                                final resolver = ref.read(
                                  discordAccountLinkResolverProvider,
                                );
                                final flow = await resolver.resolve(
                                  startupTelevision: isTelevision,
                                );
                                if (!context.mounted) return;
                                if (flow == DiscordAccountLinkFlow.deviceQr) {
                                  await context.push('/pair/discord');
                                } else {
                                  final confirmation =
                                      await showDiscordMinimumAgeConfirmationDialog(
                                        context,
                                      );
                                  if (confirmation != null) {
                                    await discordController.linkAccount(
                                      confirmation,
                                    );
                                  }
                                }
                              },
                      ),
                    if (discord.error case final error?) ...[
                      const SizedBox(height: 9),
                      Text(
                        error,
                        style: TextStyle(
                          color: context.appPalette.accentBright,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StreamingStep extends ConsumerStatefulWidget {
  const _StreamingStep({required this.firstFocusNode});

  final FocusNode firstFocusNode;

  @override
  ConsumerState<_StreamingStep> createState() => _StreamingStepState();
}

class _StreamingStepState extends ConsumerState<_StreamingStep> {
  final _connectFocus = FocusNode(debugLabel: 'setup.debrid.connect');
  final _checkFocus = FocusNode(debugLabel: 'setup.debrid.check');
  final _phoneFocus = FocusNode(debugLabel: 'setup.sources.phone');
  final _checkingServices = <DebridService>{};
  final _failedChecks = <DebridService>{};

  @override
  void dispose() {
    _connectFocus.dispose();
    _checkFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  Future<void> _checkConnection(DebridService service) async {
    if (_checkingServices.contains(service)) return;
    setState(() {
      _checkingServices.add(service);
      _failedChecks.remove(service);
    });
    try {
      await switch (service) {
        DebridService.realDebrid =>
          ref.read(realDebridSettingsControllerProvider.notifier).load(),
        DebridService.torBox =>
          ref.read(torBoxSettingsControllerProvider.notifier).load(),
        DebridService.allDebrid =>
          ref.read(allDebridSettingsControllerProvider.notifier).load(),
        DebridService.premiumize =>
          ref.read(premiumizeSettingsControllerProvider.notifier).load(),
      };
    } catch (_) {
      // Do not display raw provider exceptions or credentials in onboarding.
      if (mounted) setState(() => _failedChecks.add(service));
    } finally {
      if (mounted) setState(() => _checkingServices.remove(service));
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    final realDebrid = ref.watch(realDebridSettingsControllerProvider);
    final torBox = ref.watch(torBoxSettingsControllerProvider);
    final allDebrid = ref.watch(allDebridSettingsControllerProvider);
    final premiumize = ref.watch(premiumizeSettingsControllerProvider);
    final marketplace = ref.watch(marketplaceControllerProvider);
    final torrentSources = ref.watch(userTorrentSourcesControllerProvider);
    final nativeRepositoryCount =
        FeatureAvailability.aniyomi && ref.watch(aniyomiEnabledProvider)
        ? ref.watch(
            aniyomiControllerProvider.select(
              (state) => state.repositories.length,
            ),
          )
        : 0;
    final repositoryCount =
        marketplace.repositories.length + nativeRepositoryCount;
    final manifestCount = torrentSources.manifestUrls.length;
    final service = preferences.debridProvider;
    final (hasToken, loading, verified, hasError) = switch (service) {
      DebridService.realDebrid => (
        realDebrid.hasSavedToken,
        realDebrid.isLoading,
        realDebrid.account != null,
        realDebrid.errorMessage != null,
      ),
      DebridService.torBox => (
        torBox.hasSavedToken,
        torBox.isLoading,
        torBox.account != null,
        torBox.errorMessage != null,
      ),
      DebridService.allDebrid => (
        allDebrid.hasSavedToken,
        allDebrid.isLoading,
        allDebrid.account != null,
        allDebrid.errorMessage != null,
      ),
      DebridService.premiumize => (
        premiumize.hasSavedToken,
        premiumize.isLoading,
        premiumize.account != null,
        premiumize.errorMessage != null,
      ),
    };
    final checking = loading || _checkingServices.contains(service);
    final failed = hasError || _failedChecks.contains(service);
    final connected = hasToken && verified && !failed && !checking;
    final provider = _SetupGroup(
      icon: Icons.cloud_done_outlined,
      title: 'Debrid provider',
      children: [
        _SetupOptions(
          children: [
            for (final choice in DebridService.values)
              _SetupChoice(
                label: choice.displayName,
                focusNode: choice == DebridService.values.first
                    ? widget.firstFocusNode
                    : null,
                selected: service == choice,
                onPressed: () => ref
                    .read(settingsPreferencesProvider.notifier)
                    .setDebridProvider(choice),
              ),
          ],
        ),
        const SizedBox(height: 12),
        LocalizedText(
          'Debrid services are paid third-party services and are not affiliated with TetoTV. You need an active paid subscription from your chosen provider to use debrid features.',
          key: const ValueKey('setup-debrid-paid-notice'),
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 12,
            height: 1.4,
          ),
        ),
        if (checking || connected || hasToken || failed) ...[
          const SizedBox(height: 12),
          Row(
            key: const ValueKey('setup-debrid-verification'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                checking
                    ? Icons.hourglass_top_rounded
                    : connected
                    ? Icons.verified_outlined
                    : Icons.info_outline_rounded,
                size: 19,
                color: context.appPalette.accentBright,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LocalizedText(
                  checking
                      ? 'Checking connection…'
                      : connected
                      ? 'Account verified. Your debrid library is ready.'
                      : 'Could not verify this account. Retry the check or reconnect your provider.',
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _SetupButton(
              key: const ValueKey('setup-debrid-manual'),
              label: 'Enter API key',
              icon: Icons.keyboard_outlined,
              onPressed: checking
                  ? null
                  : () => showSetupDebridKeyDialog(context, service),
            ),
            _SetupButton(
              focusNode: _connectFocus,
              onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                event,
                TvDirectionalFocusCallbacks(
                  right: !hasToken && !failed
                      ? () => _requestSetupFocus(_phoneFocus)
                      : null,
                ),
              ),
              label: hasToken
                  ? context.tr('Reconnect {provider}', {
                      'provider': service.displayName,
                    })
                  : 'Connect ${service.displayName}',
              icon: Icons.qr_code_rounded,
              onPressed: checking
                  ? null
                  : () => context.push(switch (service) {
                      DebridService.realDebrid => '/pair/realdebrid',
                      DebridService.torBox => '/pair/torbox',
                      DebridService.allDebrid => '/pair/alldebrid',
                      DebridService.premiumize => '/pair/premiumize',
                    }),
            ),
            if (hasToken || failed)
              _SetupButton(
                key: const ValueKey('setup-debrid-check'),
                focusNode: _checkFocus,
                retainFocusWhenDisabled: true,
                label: failed ? 'Retry connection' : 'Check connection',
                icon: Icons.refresh_rounded,
                onPressed: checking ? null : () => _checkConnection(service),
              ),
          ],
        ),
      ],
    );
    final sources = _SetupGroup(
      icon: Icons.video_library_outlined,
      title: 'Your sources',
      children: [
        const StreamSourceSetupNotice(
          key: ValueKey('setup-stream-source-notice'),
          showTitle: false,
        ),
        const SizedBox(height: 6),
        LocalizedText(
          'Only add sources you trust and are authorized to use.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 11,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.tr('Repositories: {repositories} · Manifests: {manifests}', {
            'repositories': '$repositoryCount',
            'manifests': '$manifestCount',
          }),
          key: const ValueKey('setup-source-counts'),
          style: TextStyle(
            color: context.appPalette.accentBright,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _SetupButton(
              label: 'Add with phone',
              focusNode: _phoneFocus,
              icon: Icons.phone_android_rounded,
              onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                event,
                TvDirectionalFocusCallbacks(
                  left: () => _requestSetupFocus(_connectFocus),
                ),
              ),
              onPressed: () => showSourcePairingDialog(context),
            ),
            _SetupButton(
              key: const ValueKey('setup-sources-manual'),
              label: 'Add manually',
              icon: Icons.keyboard_outlined,
              onPressed: () => context.push('/settings/marketplace'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: TetoBoxStyle.outline(context.appPalette)),
        const SizedBox(height: 10),
        const LocalizedText(
          'Your debrid library',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        LocalizedText(
          'Watch existing debrid files in Downloads → Debrid. No torrent manifests are needed for your library.',
          key: const ValueKey('setup-debrid-library-hint'),
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ],
    );
    return _SetupPage(
      icon: Icons.cloud_done_rounded,
      title: 'Set up streaming',
      subtitle:
          'Choose a debrid provider if you use one. Connecting it now is optional.',
      child: LayoutBuilder(
        builder: (_, constraints) => constraints.maxWidth >= 650
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: provider),
                    const SizedBox(width: 14),
                    Expanded(child: sources),
                  ],
                ),
              )
            : Column(children: [provider, const SizedBox(height: 14), sources]),
      ),
    );
  }
}

class _SetupGroup extends StatelessWidget {
  const _SetupGroup({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SetupContentCard(
    icon: icon,
    title: title,
    compactHeading: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    ),
  );
}

class _PrivacyStep extends ConsumerWidget {
  const _PrivacyStep({
    required this.preferences,
    required this.firstFocusNode,
    required this.continueFocusNode,
  });

  final SettingsPreferences preferences;
  final FocusNode firstFocusNode;
  final FocusNode continueFocusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsPreferencesProvider.notifier);
    final isBeta = ref.watch(isInstalledBetaBuildProvider);
    return _SetupPage(
      icon: Icons.privacy_tip_outlined,
      title: 'One last choice',
      subtitle: 'Review the optional privacy controls used by this build.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SetupCardRow(
            children: [
              SetupContentCard(
                key: const ValueKey('setup-privacy-reports-card'),
                icon: Icons.bug_report_outlined,
                title: 'Anonymous crash and error reports',
                footer: LocalizedText(
                  'Optional error reports start enabled on new installs. They exclude accounts, viewing history, device IDs, and source URLs.',
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                child: _SetupOptions(
                  singleColumnOnCompact: true,
                  children: [
                    _SetupChoice(
                      label: 'Do not send',
                      focusNode: firstFocusNode,
                      selected: !preferences.anonymousCrashReportingEnabled,
                      onPressed: () =>
                          settings.setAnonymousCrashReportingEnabled(false),
                    ),
                    _SetupChoice(
                      label: 'Allow error reports',
                      selected: preferences.anonymousCrashReportingEnabled,
                      onPressed: () =>
                          settings.setAnonymousCrashReportingEnabled(true),
                    ),
                  ],
                ),
              ),
              if (isBeta)
                SetupContentCard(
                  key: const ValueKey('setup-privacy-count-card'),
                  icon: Icons.people_outline_rounded,
                  title: 'Anonymous Beta live count',
                  footer: LocalizedText(
                    'Optional activity count. No account or viewing details are shared; paused or loading MPV players can count as watching.',
                    style: TextStyle(
                      color: context.appPalette.mutedText,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  child: _SetupOptions(
                    singleColumnOnCompact: true,
                    children: [
                      _SetupChoice(
                        label: 'Count me in',
                        selected: preferences.anonymousUsageCountEnabled,
                        onPressed: () =>
                            settings.setAnonymousUsageCountEnabled(true),
                      ),
                      _SetupChoice(
                        label: 'Opt out',
                        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                          event,
                          TvDirectionalFocusCallbacks(
                            right: () => _requestSetupFocus(
                              continueFocusNode,
                              towardEnd: true,
                            ),
                          ),
                        ),
                        selected: !preferences.anonymousUsageCountEnabled,
                        onPressed: () =>
                            settings.setAnonymousUsageCountEnabled(false),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: _SetupButton(
              key: const ValueKey('setup-privacy-more-info'),
              label: 'More info',
              icon: Icons.info_outline_rounded,
              onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                event,
                TvDirectionalFocusCallbacks(
                  down: () =>
                      _requestSetupFocus(continueFocusNode, towardEnd: true),
                ),
              ),
              onPressed: () => showTetoDialog<void>(
                context: context,
                blurBackground: false,
                builder: (_) => SetupPrivacyDetailsDialog(isBeta: isBeta),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _SetupNote(
            icon: Icons.check_circle_outline_rounded,
            text:
                'That’s it. Your choices are saved on this TV and remain available in Settings.',
          ),
        ],
      ),
    );
  }
}

class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final contentWidth = constraints.maxWidth.clamp(0.0, 900.0).toDouble();
      final card = SizedBox(
        width: contentWidth,
        child: SetupPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SetupSectionHeading(
                icon: icon,
                title: title,
                subtitle: subtitle,
                compact: true,
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      );
      if (context.isCompactWidth) {
        return SingleChildScrollView(child: Center(child: card));
      }
      // TV steps always stay inside the current viewport. Large-content steps
      // scale down as a unit instead of hiding their final choices below a
      // scroll edge that is easy to miss with a remote.
      return ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          child: FittedBox(
            key: const ValueKey('setup-tv-fit-without-scroll'),
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: card,
          ),
        ),
      );
    },
  );
}

class _SetupProgress extends StatelessWidget {
  const _SetupProgress({
    required this.step,
    required this.count,
    required this.label,
  });

  final int step;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          LocalizedText(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
          ),
          const Spacer(),
          LocalizedText(
            '{step} of {count}',
            arguments: {'step': step + 1, 'count': count},
            style: TextStyle(color: context.appPalette.mutedText, fontSize: 11),
          ),
        ],
      ),
      const SizedBox(height: 7),
      Row(
        children: [
          for (var index = 0; index < count; index++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 3,
                decoration: BoxDecoration(
                  color: index <= step
                      ? context.appPalette.accentBright
                      : context.appPalette.mutedText.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            if (index != count - 1) const SizedBox(width: 5),
          ],
        ],
      ),
    ],
  );
}

/// Uniform option cells instead of uneven pills. No scrollable grid is needed,
/// so TV focus stays within the current setup page.
class _SetupOptions extends StatelessWidget {
  const _SetupOptions({
    required this.children,
    this.singleColumnOnCompact = false,
  });
  final List<Widget> children;
  final bool singleColumnOnCompact;

  @override
  Widget build(BuildContext context) {
    final columns = singleColumnOnCompact && context.isCompactWidth ? 1 : 2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < children.length; row += columns) ...[
          if (row > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: children[row]),
              if (columns > 1 && row + 1 < children.length) ...[
                const SizedBox(width: 10),
                Expanded(child: children[row + 1]),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _SetupChoiceRow extends StatelessWidget {
  const _SetupChoiceRow({
    required this.label,
    required this.children,
    this.icon,
  });

  final String label;
  final List<Widget> children;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final choices = _SetupOptions(children: children);
    if (icon case final leading?) {
      return SetupContentCard(
        icon: leading,
        title: label,
        compactHeading: true,
        child: choices,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocalizedText(
          label,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        choices,
      ],
    );
  }
}

class _SetupChoice extends StatelessWidget {
  const _SetupChoice({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.focusNode,
    this.onKeyEvent,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TvFocusable(
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      onPressed: onPressed,
      focusScale: 1,
      showFocusContrastKeyline: false,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: TetoBoxStyle.decoration(
          context.appPalette,
          color: selected
              ? Color.alphaBlend(
                  context.appPalette.accent.withValues(alpha: .08),
                  TetoBoxStyle.fill(context.appPalette),
                )
              : TetoBoxStyle.fill(context.appPalette),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 24),
              child: LocalizedText(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (selected)
              Positioned(
                right: 0,
                child: Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: context.appPalette.accentBright,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
    decoration: TetoBoxStyle.decoration(
      context.appPalette,
      color: context.appPalette.surfaceRaised,
      cornerRadius: 99,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: context.appPalette.secondaryAccent),
        const SizedBox(width: 7),
        Flexible(child: LocalizedText(label)),
      ],
    ),
  );
}

class _SetupNote extends StatelessWidget {
  const _SetupNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 660),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: TetoBoxStyle.decoration(
      context.appPalette,
      color: context.appPalette.surfaceRaised,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: context.appPalette.secondaryAccent),
        const SizedBox(width: 10),
        Flexible(
          child: LocalizedText(
            text,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _SetupButton extends StatelessWidget {
  const _SetupButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.focusNode,
    this.retainFocusWhenDisabled = false,
    this.onKeyEvent,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool compact = false;
  final FocusNode? focusNode;
  final bool retainFocusWhenDisabled;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: onPressed == null,
    child: ExcludeFocus(
      excluding: onPressed == null && !retainFocusWhenDisabled,
      child: Opacity(
        opacity: onPressed == null ? .55 : 1,
        child: TvFocusable(
          focusNode: focusNode,
          onKeyEvent: onKeyEvent,
          onPressed: onPressed ?? () {},
          enabled: onPressed != null,
          focusScale: 1,
          showFocusContrastKeyline: false,
          borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
            decoration: TetoBoxStyle.decoration(
              context.appPalette,
              color: primary
                  ? context.appPalette.accent
                  : TetoBoxStyle.fill(context.appPalette),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: compact ? 18 : 20,
                  color: primary
                      ? contrastForeground(context.appPalette.accent)
                      : null,
                ),
                SizedBox(width: compact ? 8 : 10),
                Flexible(
                  child: LocalizedText(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: primary
                          ? contrastForeground(context.appPalette.accent)
                          : null,
                      fontSize: compact ? 12 : 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
