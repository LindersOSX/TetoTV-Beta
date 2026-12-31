import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/preferences/caption_language.dart';
import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/core/preferences/saved_caption_settings.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/features/settings/domain/scoped_caption_settings.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_color_presets.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_studio_components.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/player/presentation/caption_preview_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CaptionStudioScreen extends ConsumerStatefulWidget {
  const CaptionStudioScreen({
    this.playerOverride,
    this.playbackFrame,
    this.playbackViewport,
    this.videoFit = BoxFit.contain,
    this.seriesMediaId,
    this.seriesTitle,
    super.key,
  });

  /// The HUD previews the engine actually playing, not a next-open preference.
  final PreferredPlayer? playerOverride;

  /// Exists only for this route; never persisted or included in diagnostics.
  final Uint8List? playbackFrame;
  final Size? playbackViewport;
  final BoxFit videoFit;
  final int? seriesMediaId;
  final String? seriesTitle;

  static const routePath = '/settings/caption-studio';

  @override
  ConsumerState<CaptionStudioScreen> createState() =>
      _CaptionStudioScreenState();
}

class _CaptionColorOption {
  const _CaptionColorOption(this.value, this.label);

  final int value;
  final String label;
}

final _textColors = <_CaptionColorOption>[
  _CaptionColorOption(0xFFFFFFFF, 'White'),
  _CaptionColorOption(0xFFFFF1D6, 'Warm white'),
  _CaptionColorOption(0xFFFFFF66, 'Yellow'),
  _CaptionColorOption(0xFFFFC857, 'Gold'),
  _CaptionColorOption(0xFF66E7FF, 'Cyan'),
  _CaptionColorOption(0xFF98C9FF, 'Sky blue'),
  _CaptionColorOption(0xFFC9F77B, 'Lime'),
  _CaptionColorOption(0xFFFFA8CE, 'Pink'),
  for (final preset in tetoColorPresets)
    if (preset.$2 != Colors.white)
      _CaptionColorOption(preset.$2.toARGB32(), preset.$1),
];

final _backgroundColors = <_CaptionColorOption>[
  _CaptionColorOption(0x00000000, 'Off'),
  _CaptionColorOption(0x99000000, 'Dark'),
  _CaptionColorOption(0xDD000000, 'Strong'),
  _CaptionColorOption(0xFF000000, 'Black'),
  _CaptionColorOption(0xDD10233D, 'Navy'),
  _CaptionColorOption(0xDD3B1947, 'Plum'),
  _CaptionColorOption(0xDD163A32, 'Forest'),
  _CaptionColorOption(0xDD4A1E2C, 'Burgundy'),
  for (final preset in tetoColorPresets)
    if (preset.$2 != Colors.black)
      _CaptionColorOption(
        (preset.$2.toARGB32() & 0x00FFFFFF) | 0xDD000000,
        preset.$1,
      ),
];

final _outlineColors = <_CaptionColorOption>[
  const _CaptionColorOption(0xFF000000, 'Black'),
  ..._textColors.where((option) => option.value != 0xFF000000),
];

class _CaptionStudioScreenState extends ConsumerState<CaptionStudioScreen> {
  late SettingsPreferences _draft;
  bool _edited = false;
  bool _saving = false;
  bool _seriesLoading = false;
  bool _seriesLoadFailed = false;
  SeriesPlaybackPreferences? _series;
  CaptionPreferenceScope _scope = CaptionPreferenceScope.global;
  SettingsPreferences? _savedSeriesDraft;
  final _scopeFocus = FocusNode(debugLabel: 'caption-studio.scope');
  final _backFocus = FocusNode(debugLabel: 'caption-studio.back');
  final _modeFocus = FocusNode(debugLabel: 'caption-studio.default-mode');
  final _languageFocus = FocusNode(debugLabel: 'caption-studio.language');
  final _textColorFocus = FocusNode(debugLabel: 'caption-studio.text-color');
  final _backgroundFocus = FocusNode(debugLabel: 'caption-studio.background');
  final _outlineColorFocus = FocusNode(
    debugLabel: 'caption-studio.outline-color',
  );
  final _outlineWidthFocus = FocusNode(
    debugLabel: 'caption-studio.outline-width',
  );
  final _sizeFocus = FocusNode(debugLabel: 'caption-studio.text-size');
  final _positionFocus = FocusNode(
    debugLabel: 'caption-studio.position-preset',
  );
  final _heightFocus = FocusNode(debugLabel: 'caption-studio.position-height');
  final _applyFocus = FocusNode(debugLabel: 'caption-studio.apply');
  final _resetFocus = FocusNode(debugLabel: 'caption-studio.reset');

  @override
  void initState() {
    super.initState();
    _draft = ref.read(settingsPreferencesProvider);
    if (widget.seriesMediaId != null) {
      _seriesLoading = true;
      _loadSeries();
    }
  }

  Future<void> _loadSeries() async {
    if (mounted) {
      setState(() {
        _seriesLoading = true;
        _seriesLoadFailed = false;
      });
    }
    try {
      final series = await ref
          .read(tetoTvDatabaseProvider)
          .seriesPreferences(widget.seriesMediaId!);
      if (!mounted) return;
      final global = ref.read(settingsPreferencesProvider);
      var effective = effectiveCaptionSettings(global, series);
      if (series.captionSettings == null && series.subtitlePreferenceSet) {
        effective = effective.copyWith(
          preferredCaptionMode: series.subtitleEnabled
              ? PreferredCaptionMode.enabled
              : PreferredCaptionMode.disabled,
          preferredCaptionLanguage: series.subtitleLanguage,
        );
      }
      setState(() {
        _series = series;
        _scope = series.captionScope;
        _draft = _scope == CaptionPreferenceScope.series ? effective : global;
        _savedSeriesDraft = _draft;
        _seriesLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _seriesLoading = false;
          _seriesLoadFailed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _backFocus.dispose();
    _scopeFocus.dispose();
    _modeFocus.dispose();
    _languageFocus.dispose();
    _textColorFocus.dispose();
    _backgroundFocus.dispose();
    _outlineColorFocus.dispose();
    _outlineWidthFocus.dispose();
    _sizeFocus.dispose();
    _positionFocus.dispose();
    _heightFocus.dispose();
    _applyFocus.dispose();
    _resetFocus.dispose();
    super.dispose();
  }

  bool _isArrow(KeyEvent event, LogicalKeyboardKey key) =>
      (event is KeyDownEvent || event is KeyRepeatEvent) &&
      event.logicalKey == key;

  void _focusAndReveal(FocusNode node) {
    node.requestFocus();
    if (node.context case final context?) {
      Scrollable.ensureVisible(
        context,
        alignment: .8,
        duration: TetoUiMotion.duration(context, TetoUiMotion.focus),
      );
    }
  }

  void _focusAvailableAction() => _focusAndReveal(
    _applyFocus.canRequestFocus && _applyFocus.context != null
        ? _applyFocus
        : _resetFocus,
  );

  KeyEventResult _actionKey(FocusNode _, KeyEvent event) {
    if (_isArrow(event, LogicalKeyboardKey.arrowUp)) {
      _focusAndReveal(_heightFocus);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _verticalKey(KeyEvent event, FocusNode up, FocusNode down) {
    if (_isArrow(event, LogicalKeyboardKey.arrowUp)) {
      _focusAndReveal(up);
      return KeyEventResult.handled;
    }
    if (_isArrow(event, LogicalKeyboardKey.arrowDown)) {
      _focusAndReveal(down);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _editColor({
    required bool background,
    bool outline = false,
  }) async {
    final result = await showTetoDialog<int>(
      context: context,
      builder: (_) => _CaptionColorPickerDialog(
        title: outline
            ? 'Outline color'
            : background
            ? 'Caption background'
            : 'Text color',
        options: outline
            ? _outlineColors
            : background
            ? _backgroundColors
            : _textColors,
        identity: outline ? 'outline' : null,
        initialColor: background
            ? _draft.captionBackgroundColor
            : outline
            ? _draft.captionOutlineColor
            : _draft.captionTextColor,
        allowAlpha: background,
      ),
    );
    if (!mounted) return;
    if (result != null) {
      _change(
        background
            ? _draft.copyWith(captionBackgroundColor: result)
            : outline
            ? _draft.copyWith(captionOutlineColor: result)
            : _draft.copyWith(captionTextColor: result),
      );
    }
    _focusAndReveal(
      outline
          ? _outlineColorFocus
          : background
          ? _backgroundFocus
          : _textColorFocus,
    );
  }

  void _change(SettingsPreferences next) => setState(() {
    _draft = next;
    _edited = true;
  });

  bool _hasChanges(SettingsPreferences saved) =>
      (_series != null && _scope != _series!.captionScope) ||
      _draft.preferredCaptionMode != saved.preferredCaptionMode ||
      _draft.preferredCaptionLanguage != saved.preferredCaptionLanguage ||
      _draft.captionTextColor != saved.captionTextColor ||
      _draft.captionBackgroundColor != saved.captionBackgroundColor ||
      _draft.captionOutlineColor != saved.captionOutlineColor ||
      _draft.captionOutlineWidth != saved.captionOutlineWidth ||
      _draft.captionTextSize != saved.captionTextSize ||
      _draft.captionPosition != saved.captionPosition;

  Future<void> _apply() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (_scope == CaptionPreferenceScope.series &&
          widget.seriesMediaId != null) {
        final database = ref.read(tetoTvDatabaseProvider);
        final latest = await database.seriesPreferences(widget.seriesMediaId!);
        final next = latest.copyWith(
          captionScope: _scope,
          captionSettings: captureCaptionSettings(_draft),
          subtitlePreferenceSet:
              _draft.preferredCaptionMode != PreferredCaptionMode.automatic,
          subtitleEnabled:
              _draft.preferredCaptionMode != PreferredCaptionMode.disabled,
          subtitleLanguage: _draft.preferredCaptionLanguage,
          // Styling changes must not turn a saved Signs/Songs selection into
          // the container's first English track. Automatic mode or a newly
          // chosen language deliberately returns to the default track policy.
          subtitleTrackPreference:
              _draft.preferredCaptionMode == PreferredCaptionMode.automatic ||
                  _draft.preferredCaptionLanguage != latest.subtitleLanguage
              ? CaptionTrackPreference.automatic
              : latest.subtitleTrackPreference,
        );
        await database.saveSeriesPreferences(widget.seriesMediaId!, next);
        if (!mounted) return;
        setState(() {
          _series = next;
          _savedSeriesDraft = _draft;
          _edited = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Caption settings saved for this series.'),
            ),
          ),
        );
        return;
      }
      final saved = ref.read(settingsPreferencesProvider);
      final controller = ref.read(settingsPreferencesProvider.notifier);
      if (_draft.preferredCaptionMode != saved.preferredCaptionMode) {
        await controller.setPreferredCaptionMode(_draft.preferredCaptionMode);
      }
      if (_draft.preferredCaptionLanguage != saved.preferredCaptionLanguage) {
        await controller.setPreferredCaptionLanguage(
          _draft.preferredCaptionLanguage,
        );
      }
      if (_draft.captionTextColor != saved.captionTextColor) {
        await controller.setCaptionTextColor(_draft.captionTextColor);
      }
      if (_draft.captionBackgroundColor != saved.captionBackgroundColor) {
        await controller.setCaptionBackgroundColor(
          _draft.captionBackgroundColor,
        );
      }
      if (_draft.captionTextSize != saved.captionTextSize) {
        await controller.setCaptionTextSize(_draft.captionTextSize);
      }
      if (_draft.captionOutlineColor != saved.captionOutlineColor) {
        await controller.setCaptionOutlineColor(_draft.captionOutlineColor);
      }
      if (_draft.captionOutlineWidth != saved.captionOutlineWidth) {
        await controller.setCaptionOutlineWidth(_draft.captionOutlineWidth);
      }
      if (_draft.captionPosition != saved.captionPosition) {
        await controller.setCaptionPosition(_draft.captionPosition);
      }
      if (widget.seriesMediaId != null && _series != null) {
        final database = ref.read(tetoTvDatabaseProvider);
        final latest = await database.seriesPreferences(widget.seriesMediaId!);
        final next = useGlobalCaptionDefaults(latest);
        await database.saveSeriesPreferences(widget.seriesMediaId!, next);
        _series = next;
      }
      if (!mounted) return;
      setState(() {
        _draft = ref.read(settingsPreferencesProvider);
        _edited = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Caption settings applied.'))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Caption settings could not be applied.')),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reset() {
    const defaults = SettingsPreferences();
    _change(
      _draft.copyWith(
        preferredCaptionMode: defaults.preferredCaptionMode,
        preferredCaptionLanguage: defaults.preferredCaptionLanguage,
        captionTextColor: defaults.captionTextColor,
        captionBackgroundColor: defaults.captionBackgroundColor,
        captionTextSize: defaults.captionTextSize,
        captionOutlineColor: defaults.captionOutlineColor,
        captionOutlineWidth: defaults.captionOutlineWidth,
        captionPosition: defaults.captionPosition,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final saved = ref.watch(settingsPreferencesProvider);
    if (saved.loaded &&
        !_edited &&
        !_saving &&
        _scope == CaptionPreferenceScope.global) {
      _draft = saved;
    }
    if (saved.loaded &&
        !_edited &&
        !_saving &&
        _scope == CaptionPreferenceScope.series &&
        _series != null) {
      _draft = effectiveCaptionSettings(saved, _series!);
      if (_series!.captionSettings == null && _series!.subtitlePreferenceSet) {
        _draft = _draft.copyWith(
          preferredCaptionMode: _series!.subtitleEnabled
              ? PreferredCaptionMode.enabled
              : PreferredCaptionMode.disabled,
          preferredCaptionLanguage: _series!.subtitleLanguage,
        );
      }
      _savedSeriesDraft = _draft;
    }
    final baseline = _scope == CaptionPreferenceScope.series
        ? _savedSeriesDraft ?? saved
        : saved;
    final changed = saved.loaded && !_seriesLoading && _hasChanges(baseline);

    final screen = Scaffold(
      key: const ValueKey('caption-studio-screen'),
      backgroundColor: palette.background,
      body: SafeArea(
        child: !saved.loaded || _seriesLoading
            ? const TetoBrowseLoading(title: 'Loading Caption Studio')
            : _seriesLoadFailed
            ? TetoBrowseError(
                title: 'Caption settings could not be loaded',
                message:
                    'Retry to load this series without changing your global defaults.',
                onRetry: _loadSeries,
                onBack: () => Navigator.maybePop(context),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: PlatformCapabilities.windows ? 1080 : 1400,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TetoUiSpace.pageCompact,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        TetoStudioHeader(
                          backFocusNode: _backFocus,
                          onBackKeyEvent: (_, event) {
                            if (_isArrow(event, LogicalKeyboardKey.arrowDown)) {
                              _focusAndReveal(
                                _series != null ? _scopeFocus : _modeFocus,
                              );
                              return KeyEventResult.handled;
                            }
                            return KeyEventResult.ignored;
                          },
                          title: 'Caption Studio',
                          subtitle:
                              'Preview caption language, colors, size, and position before applying.',
                          onBack: () => Navigator.maybePop(context),
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 820;
                              final controls = ListView(
                                scrollCacheExtent:
                                    const ScrollCacheExtent.pixels(4000),
                                padding: EdgeInsets.only(
                                  right: wide ? 12 : 0,
                                  bottom: 96,
                                ),
                                children: [
                                  ..._buildControls(context),
                                  const SizedBox(height: TetoUiSpace.section),
                                  TetoStudioActions(
                                    key: const ValueKey(
                                      'caption-studio-actions',
                                    ),
                                    applyKey: const ValueKey(
                                      'caption-studio-apply',
                                    ),
                                    resetKey: const ValueKey(
                                      'caption-studio-reset',
                                    ),
                                    onApply: changed && !_saving
                                        ? _apply
                                        : null,
                                    onReset: _saving ? null : _reset,
                                    applyFocusNode: _applyFocus,
                                    resetFocusNode: _resetFocus,
                                    onApplyKeyEvent: _actionKey,
                                    onResetKeyEvent: (node, event) {
                                      if (_isArrow(
                                            event,
                                            LogicalKeyboardKey.arrowLeft,
                                          ) &&
                                          _applyFocus.canRequestFocus) {
                                        _focusAndReveal(_applyFocus);
                                        return KeyEventResult.handled;
                                      }
                                      return _actionKey(node, event);
                                    },
                                  ),
                                ],
                              );
                              final preview = _CaptionPreview(
                                playbackFrame: widget.playbackFrame,
                                playbackViewport: widget.playbackViewport,
                                videoFit: widget.videoFit,
                                draft: widget.playerOverride == null
                                    ? _draft
                                    : _draft.copyWith(
                                        preferredPlayer: widget.playerOverride,
                                      ),
                              );
                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: controls),
                                    const SizedBox(width: 18),
                                    Expanded(
                                      child: SizedBox(
                                        height: 390,
                                        child: preview,
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  SizedBox(
                                    height: constraints.maxHeight
                                        .clamp(0, 230)
                                        .toDouble(),
                                    child: preview,
                                  ),
                                  const SizedBox(height: 12),
                                  Expanded(child: controls),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
    return PlatformCapabilities.windows
        ? DesktopInteractionScope(
            enabled: true,
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(visualDensity: VisualDensity.compact),
              child: screen,
            ),
          )
        : screen;
  }

  List<Widget> _buildControls(BuildContext context) {
    final palette = context.appPalette;
    final language = _draft.preferredCaptionLanguage;
    final languageOptions = preferredCaptionLanguageOptions;
    return [
      if (_series != null) ...[
        Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) => _verticalKey(event, _backFocus, _modeFocus),
          child: DropdownButtonFormField<CaptionPreferenceScope>(
            key: ValueKey('caption-studio-scope-${_scope.name}'),
            focusNode: _scopeFocus,
            initialValue: _scope,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('Save captions for'),
              border: const OutlineInputBorder(),
            ),
            dropdownColor: palette.surface,
            items: [
              DropdownMenuItem(
                value: CaptionPreferenceScope.global,
                child: Text(context.tr('Global — all series')),
              ),
              DropdownMenuItem(
                value: CaptionPreferenceScope.series,
                child: Text(context.tr('This series')),
              ),
            ],
            onChanged: _saving
                ? null
                : (scope) {
                    if (scope != null) {
                      setState(() {
                        _scope = scope;
                        _edited = true;
                      });
                    }
                  },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _scope == CaptionPreferenceScope.series
              ? context.tr('Saved for this series and its next episodes.')
              : context.tr(
                  'Uses the global defaults. Other series keep their own overrides.',
                ),
          style: TextStyle(color: palette.mutedText, fontSize: 12),
        ),
        const SizedBox(height: 12),
      ],
      Text(
        context.tr(
          'Custom text styling can replace embedded fonts and formatting. Image or burned-in captions cannot be restyled.',
        ),
        style: TextStyle(color: palette.mutedText, fontSize: 12),
      ),
      const SizedBox(height: 12),
      Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _verticalKey(
          event,
          _series != null ? _scopeFocus : _backFocus,
          _languageFocus,
        ),
        child: DropdownButtonFormField<PreferredCaptionMode>(
          key: const ValueKey('caption-studio-default-mode'),
          focusNode: _modeFocus,
          autofocus: true,
          initialValue: _draft.preferredCaptionMode,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: context.tr('Default captions'),
            border: const OutlineInputBorder(),
          ),
          dropdownColor: palette.surface,
          items: [
            for (final mode in PreferredCaptionMode.values)
              DropdownMenuItem(
                value: mode,
                child: Text(context.tr(mode.displayName)),
              ),
          ],
          onChanged: (mode) {
            if (mode != null) {
              _change(_draft.copyWith(preferredCaptionMode: mode));
            }
          },
        ),
      ),
      const SizedBox(height: 12),
      Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) =>
            _verticalKey(event, _modeFocus, _textColorFocus),
        child: DropdownButtonFormField<String>(
          focusNode: _languageFocus,
          key: ValueKey('caption-studio-language-$language'),
          initialValue: language,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: context.tr('Preferred subtitle language'),
            border: const OutlineInputBorder(),
          ),
          dropdownColor: palette.surface,
          items: [
            if (!languageOptions.any((option) => option.code == language))
              DropdownMenuItem(
                value: language,
                child: Text(captionLanguageDisplayName(language)),
              ),
            for (final option in languageOptions)
              DropdownMenuItem(
                value: option.code,
                child: Text(context.tr(option.label)),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              _change(_draft.copyWith(preferredCaptionLanguage: value));
            }
          },
        ),
      ),
      const SizedBox(height: 18),
      TetoStudioSectionTitle(context.tr('Text color')),
      _CaptionColorTile(
        key: const ValueKey('caption-studio-text-color'),
        title: 'Text color',
        options: _textColors,
        selected: _draft.captionTextColor,
        allowAlpha: false,
        focusNode: _textColorFocus,
        onKeyEvent: (_, event) =>
            _verticalKey(event, _languageFocus, _backgroundFocus),
        onPressed: () => _editColor(background: false),
      ),
      const SizedBox(height: 18),
      TetoStudioSectionTitle(context.tr('Caption background')),
      _CaptionColorTile(
        key: const ValueKey('caption-studio-background-color'),
        title: 'Caption background',
        options: _backgroundColors,
        selected: _draft.captionBackgroundColor,
        allowAlpha: true,
        focusNode: _backgroundFocus,
        onKeyEvent: (_, event) =>
            _verticalKey(event, _textColorFocus, _outlineColorFocus),
        onPressed: () => _editColor(background: true),
      ),
      const SizedBox(height: 18),
      TetoStudioSectionTitle(context.tr('Text outline')),
      _CaptionColorTile(
        key: const ValueKey('caption-studio-outline-color'),
        identity: 'outline',
        title: 'Outline color',
        options: _outlineColors,
        selected: _draft.captionOutlineColor,
        allowAlpha: false,
        focusNode: _outlineColorFocus,
        onKeyEvent: (_, event) =>
            _verticalKey(event, _backgroundFocus, _outlineWidthFocus),
        onPressed: () => _editColor(background: false, outline: true),
      ),
      const SizedBox(height: 10),
      _CaptionSizeSlider(
        key: const ValueKey('caption-studio-outline-slider'),
        title: 'Outline thickness',
        minimum: 0,
        maximum: 8,
        step: .5,
        lowLabel: 'Off',
        highLabel: 'Thick',
        value: _draft.captionOutlineWidth,
        focusNode: _outlineWidthFocus,
        onDown: () => _focusAndReveal(_sizeFocus),
        onUp: () => _focusAndReveal(_outlineColorFocus),
        onChanged: (value) =>
            _change(_draft.copyWith(captionOutlineWidth: value)),
      ),
      const SizedBox(height: 18),
      TetoStudioSectionTitle(context.tr('Text size')),
      _CaptionSizeSlider(
        key: const ValueKey('caption-studio-size-slider'),
        value: _draft.captionTextSize,
        focusNode: _sizeFocus,
        onDown: () => _focusAndReveal(_positionFocus),
        onUp: () => _focusAndReveal(_outlineWidthFocus),
        onChanged: (value) =>
            _change(_draft.copyWith(captionTextSize: value.roundToDouble())),
      ),
      const SizedBox(height: 18),
      TetoStudioSectionTitle(context.tr('Caption position')),
      Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _verticalKey(event, _sizeFocus, _heightFocus),
        child: DropdownButtonFormField<CaptionPositionPreset>(
          key: ValueKey(
            'caption-studio-position-${_draft.captionPosition.preset.name}',
          ),
          focusNode: _positionFocus,
          initialValue: _draft.captionPosition.preset,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: context.tr('Position preset'),
            border: const OutlineInputBorder(),
          ),
          dropdownColor: palette.surface,
          items: [
            for (final preset in CaptionPositionPreset.values)
              if (preset != CaptionPositionPreset.custom ||
                  _draft.captionPosition.preset == CaptionPositionPreset.custom)
                DropdownMenuItem(
                  value: preset,
                  child: Text(context.tr(preset.label)),
                ),
          ],
          onChanged: (preset) {
            if (preset != null) {
              _change(
                _draft.copyWith(
                  captionPosition: preset == CaptionPositionPreset.custom
                      ? CaptionPosition(
                          enabled: true,
                          anchor: _draft.captionPosition.anchor,
                          percent: _draft.captionPosition.safePercent,
                        )
                      : CaptionPosition.fromPreset(preset),
                ),
              );
            }
          },
        ),
      ),
      const SizedBox(height: 10),
      _CaptionSizeSlider(
        key: const ValueKey('caption-studio-position-slider'),
        title: 'Vertical position',
        minimum: _draft.captionPosition.minimum,
        maximum: _draft.captionPosition.maximum,
        valueSuffix: '%',
        lowLabel: 'Top',
        highLabel: 'Bottom',
        value: _draft.captionPosition.safePercent,
        focusNode: _heightFocus,
        onUp: () => _focusAndReveal(_positionFocus),
        onDown: _focusAvailableAction,
        onChanged: (value) => _change(
          _draft.copyWith(
            captionPosition: CaptionPosition(
              enabled: true,
              anchor: _draft.captionPosition.anchor,
              percent: value.roundToDouble(),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        context.tr(
          'Original preserves source placement. Manual positioning applies to text captions, not burned-in captions.',
        ),
        style: TextStyle(color: palette.mutedText, fontSize: 12, height: 1.35),
      ),
    ];
  }
}

String _captionColorHex(int value, bool allowAlpha) =>
    '#${(allowAlpha ? value : value & 0xFFFFFF).toRadixString(16).padLeft(allowAlpha ? 8 : 6, '0').toUpperCase()}';

class _CaptionColorTile extends StatelessWidget {
  const _CaptionColorTile({
    required this.title,
    required this.options,
    required this.selected,
    required this.allowAlpha,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onPressed,
    this.identity,
    super.key,
  });

  final String title;
  final List<_CaptionColorOption> options;
  final int selected;
  final bool allowAlpha;
  final FocusNode focusNode;
  final FocusOnKeyEventCallback onKeyEvent;
  final VoidCallback onPressed;
  final String? identity;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final name =
        options
            .where((option) => option.value == selected)
            .firstOrNull
            ?.label ??
        'Current custom color';
    return TvFocusable(
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: TetoBoxStyle.decoration(palette),
        child: Row(
          children: [
            Container(
              key: ValueKey(
                identity != null
                    ? 'caption-studio-$identity-swatch'
                    : allowAlpha
                    ? 'caption-studio-background-swatch'
                    : 'caption-studio-text-swatch',
              ),
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Color(selected),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: palette.mutedText.withValues(alpha: .5),
                ),
              ),
              child: selected == 0
                  ? Icon(
                      Icons.block_rounded,
                      color: palette.mutedText,
                      size: 22,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(title),
                    style: TextStyle(
                      color: palette.primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    context.tr(name),
                    style: TextStyle(color: palette.mutedText, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _captionColorHex(selected, allowAlpha),
              style: TextStyle(
                color: palette.mutedText,
                fontFamily: 'monospace',
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: palette.accentBright),
          ],
        ),
      ),
    );
  }
}

class _CaptionColorPickerDialog extends StatefulWidget {
  const _CaptionColorPickerDialog({
    required this.title,
    required this.options,
    required this.initialColor,
    required this.allowAlpha,
    this.identity,
  });
  final String title;
  final List<_CaptionColorOption> options;
  final int initialColor;
  final bool allowAlpha;
  final String? identity;

  @override
  State<_CaptionColorPickerDialog> createState() =>
      _CaptionColorPickerDialogState();
}

class _CaptionColorPickerDialogState extends State<_CaptionColorPickerDialog> {
  late int _selected = widget.initialColor;
  final _pickerKey = GlobalKey<_CaptionColorChoicesState>();
  final _exactFocus = FocusNode(debugLabel: 'caption-color.exact');
  final _cancelFocus = FocusNode(debugLabel: 'caption-color.cancel');
  final _useFocus = FocusNode(debugLabel: 'caption-color.use');

  @override
  void dispose() {
    _exactFocus.dispose();
    _cancelFocus.dispose();
    _useFocus.dispose();
    super.dispose();
  }

  KeyEventResult _actionKey(KeyEvent event, FocusNode horizontal) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _exactFocus.requestFocus();
    } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.arrowRight) {
      horizontal.requestFocus();
    } else if (event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('caption-studio-color-picker'),
    title: Text(context.tr(widget.title)),
    content: SizedBox(
      width: 680,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _captionColorHex(_selected, widget.allowAlpha),
              key: const ValueKey('caption-studio-selected-hex'),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 16),
            _CaptionColorChoices(
              key: _pickerKey,
              options: widget.options,
              selected: _selected,
              initialColor: widget.initialColor,
              onChanged: (color) => setState(() => _selected = color),
              nextFocusNode: _exactFocus,
            ),
            const SizedBox(height: 16),
            Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) {
                if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                  return KeyEventResult.ignored;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                  _pickerKey.currentState?.focusSelected();
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                  _cancelFocus.requestFocus();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: OutlinedButton.icon(
                key: ValueKey(
                  widget.identity != null
                      ? 'caption-studio-${widget.identity}-exact-color'
                      : widget.allowAlpha
                      ? 'caption-studio-background-exact-color'
                      : 'caption-studio-text-exact-color',
                ),
                focusNode: _exactFocus,
                onPressed: () async {
                  final color = await showTetoDialog<int>(
                    context: context,
                    builder: (_) => _ExactCaptionColorDialog(
                      initialColor: _selected,
                      allowAlpha: widget.allowAlpha,
                    ),
                  );
                  if (!mounted) return;
                  if (color != null) setState(() => _selected = color);
                  _exactFocus.requestFocus();
                },
                icon: const Icon(Icons.colorize_rounded),
                label: Text(context.tr('Exact hex color')),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _actionKey(event, _useFocus),
        child: TextButton(
          key: const ValueKey('caption-studio-cancel-color'),
          focusNode: _cancelFocus,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Cancel')),
        ),
      ),
      Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _actionKey(event, _cancelFocus),
        child: FilledButton(
          key: const ValueKey('caption-studio-use-color'),
          focusNode: _useFocus,
          onPressed: () => Navigator.of(context).pop(_selected),
          child: Text(context.tr('Use color')),
        ),
      ),
    ],
  );
}

class _CaptionColorChoices extends StatefulWidget {
  const _CaptionColorChoices({
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.initialColor,
    required this.nextFocusNode,
    super.key,
  });

  final List<_CaptionColorOption> options;
  final int selected;
  final ValueChanged<int> onChanged;
  final int initialColor;
  final FocusNode nextFocusNode;

  @override
  State<_CaptionColorChoices> createState() => _CaptionColorChoicesState();
}

class _CaptionColorChoicesState extends State<_CaptionColorChoices> {
  late final _options = <_CaptionColorOption>[
    if (!widget.options.any((option) => option.value == widget.initialColor))
      _CaptionColorOption(widget.initialColor, 'Current custom color'),
    ...widget.options,
  ];
  final _nodes = <int, FocusNode>{};
  FocusNode _node(int value) => _nodes.putIfAbsent(
    value,
    () => FocusNode(debugLabel: 'caption-color.preset-$value'),
  );

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _focus(FocusNode node) {
    node.requestFocus();
    if (node.context case final context?) {
      Scrollable.ensureVisible(
        context,
        alignment: .5,
        duration: TetoUiMotion.duration(context, TetoUiMotion.focus),
      );
    }
  }

  void focusSelected() => _focus(
    _node(
      _options.any((option) => option.value == widget.selected)
          ? widget.selected
          : _options.first.value,
    ),
  );

  KeyEventResult _key(int index, int columns, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final column = index % columns;
    int? next;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      if (column > 0) next = index - 1;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      if (column < columns - 1 && index + 1 < _options.length) next = index + 1;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (index >= columns) next = index - columns;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (index + columns >= _options.length) {
        _focus(widget.nextFocusNode);
      } else {
        next = index + columns;
      }
    } else {
      return KeyEventResult.ignored;
    }
    if (next != null) _focus(_node(_options[next].value));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ((constraints.maxWidth + 9) / 57).floor().clamp(
          1,
          _options.length,
        );
        return Semantics(
          container: true,
          label: 'Caption color picker',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  for (var index = 0; index < _options.length; index++)
                    Tooltip(
                      message: context.tr(_options[index].label),
                      child: TvFocusable(
                        key: ValueKey(
                          'caption-studio-color-${_options[index].value}',
                        ),
                        focusNode: _node(_options[index].value),
                        autofocus: _options[index].value == widget.initialColor,
                        onKeyEvent: (_, event) => _key(index, columns, event),
                        onPressed: () =>
                            widget.onChanged(_options[index].value),
                        borderRadius: BorderRadius.circular(12),
                        focusScale: 1.08,
                        child: Semantics(
                          label: context.tr(_options[index].label),
                          selected: widget.selected == _options[index].value,
                          button: true,
                          child: Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _options[index].value == 0
                                  ? TetoBoxStyle.fill(palette)
                                  : Color(_options[index].value),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: widget.selected == _options[index].value
                                    ? palette.focusRing
                                    : _options[index].value == 0
                                    ? TetoBoxStyle.outline(palette)
                                    : contrastForeground(
                                        Color(_options[index].value),
                                      ).withValues(alpha: .32),
                                width: widget.selected == _options[index].value
                                    ? 3
                                    : 1,
                              ),
                            ),
                            child: Icon(
                              _options[index].value == 0
                                  ? Icons.block_rounded
                                  : widget.selected == _options[index].value
                                  ? Icons.check_rounded
                                  : null,
                              color: _options[index].value == 0
                                  ? palette.mutedText
                                  : contrastForeground(
                                      Color(_options[index].value),
                                    ),
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExactCaptionColorDialog extends StatefulWidget {
  const _ExactCaptionColorDialog({
    required this.initialColor,
    required this.allowAlpha,
  });

  final int initialColor;
  final bool allowAlpha;

  @override
  State<_ExactCaptionColorDialog> createState() =>
      _ExactCaptionColorDialogState();
}

class _ExactCaptionColorDialogState extends State<_ExactCaptionColorDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final hex = widget.allowAlpha
        ? widget.initialColor.toRadixString(16).padLeft(8, '0').toUpperCase()
        : (widget.initialColor & 0xFFFFFF)
              .toRadixString(16)
              .padLeft(6, '0')
              .toUpperCase();
    _controller = TextEditingController(text: '#$hex');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _useColor() {
    final value = _controller.text.trim().replaceFirst('#', '');
    final valid = RegExp(
      widget.allowAlpha
          ? r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$'
          : r'^[0-9a-fA-F]{6}$',
    ).hasMatch(value);
    if (!valid) {
      setState(
        () => _error = widget.allowAlpha
            ? 'Use 6 or 8 hex digits.'
            : 'Use 6 hex digits.',
      );
      return;
    }
    final parsed = int.parse(value, radix: 16);
    Navigator.of(context).pop(value.length == 6 ? 0xFF000000 | parsed : parsed);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('Exact hex color')),
    content: TextField(
      key: const ValueKey('caption-studio-exact-color-input'),
      controller: _controller,
      autocorrect: false,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(
        hintText: widget.allowAlpha ? '#AARRGGBB' : '#RRGGBB',
        errorText: _error,
      ),
      onSubmitted: (_) => _useColor(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.tr('Cancel')),
      ),
      FilledButton(
        key: const ValueKey('caption-studio-use-exact-color'),
        onPressed: _useColor,
        child: Text(context.tr('Use color')),
      ),
    ],
  );
}

class _CaptionSizeSlider extends StatefulWidget {
  const _CaptionSizeSlider({
    required this.value,
    required this.focusNode,
    required this.onDown,
    required this.onUp,
    required this.onChanged,
    this.title = 'Text size',
    this.minimum = 12,
    this.maximum = 60,
    this.step = 1,
    this.lowLabel = 'Small',
    this.highLabel = 'Large',
    this.valueSuffix = '',
    super.key,
  });

  final double value;
  final FocusNode focusNode;
  final VoidCallback onDown;
  final VoidCallback onUp;
  final ValueChanged<double> onChanged;
  final String title;
  final double minimum;
  final double maximum;
  final double step;
  final String lowLabel;
  final String highLabel;
  final String valueSuffix;

  @override
  State<_CaptionSizeSlider> createState() => _CaptionSizeSliderState();
}

class _CaptionSizeSliderState extends State<_CaptionSizeSlider> {
  bool _focused = false;
  bool _adjusting = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Focus(
      focusNode: widget.focusNode,
      onFocusChange: (value) => setState(() {
        _focused = value;
        if (!value) _adjusting = false;
      }),
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.select ||
            event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.gameButtonA) {
          setState(() => _adjusting = !_adjusting);
          return KeyEventResult.handled;
        }
        if (_adjusting &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack)) {
          setState(() => _adjusting = false);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight) {
          if (!_adjusting) return KeyEventResult.handled;
          widget.onChanged(
            (widget.value +
                    (event.logicalKey == LogicalKeyboardKey.arrowRight
                        ? widget.step
                        : -widget.step))
                .clamp(widget.minimum, widget.maximum),
          );
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          if (_adjusting) setState(() => _adjusting = false);
          widget.onDown();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          if (_adjusting) setState(() => _adjusting = false);
          widget.onUp();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        decoration: TetoBoxStyle.decoration(palette, focused: _focused),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${context.tr(widget.title)}  ${widget.value % 1 == 0 ? widget.value.toInt() : widget.value}${widget.valueSuffix}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            ExcludeFocus(
              child: Slider(
                value: widget.value.clamp(widget.minimum, widget.maximum),
                min: widget.minimum,
                max: widget.maximum,
                divisions: ((widget.maximum - widget.minimum) / widget.step)
                    .round(),
                label: '${widget.value}',
                onChanged: widget.onChanged,
              ),
            ),
            Row(
              children: [
                Text(context.tr(widget.lowLabel)),
                const Spacer(),
                Text(context.tr(widget.highLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CaptionPreview extends StatelessWidget {
  const _CaptionPreview({
    required this.draft,
    this.playbackFrame,
    this.playbackViewport,
    required this.videoFit,
  });

  final SettingsPreferences draft;
  final Uint8List? playbackFrame;
  final Size? playbackViewport;
  final BoxFit videoFit;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TetoStudioPreviewFrame(
      key: const ValueKey('caption-studio-preview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Live preview'),
            style: TextStyle(
              color: palette.mutedText,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CaptionPreviewScene(
                preferences: draft,
                playbackFrame: playbackFrame,
                playbackViewport: playbackViewport,
                videoFit: videoFit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
