import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/network/anilist_request_gate.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/tracking/application/anime_tracking_editor_service.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_score_slider.dart';
import 'package:anime_tv/features/tracking/presentation/tracking_service_icon.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Context-specific shortcuts share the editor's themed, remote-friendly footer.
class AnimeTrackingEditorAction {
  const AnimeTrackingEditorAction({
    required this.label,
    required this.icon,
    required this.onSelected,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelected;
}

Future<void> showAnimeTrackingEditor({
  required BuildContext context,
  required String title,
  required TrackingMediaIds ids,
  TrackingProvider? provider,
  bool scoreFirst = false,
  VoidCallback? onAllStatuses,
  List<AnimeTrackingEditorAction> actions = const [],
}) => showTetoDialog<void>(
  context: context,
  blurBackground: false,
  builder: (_) => AnimeTrackingEditorDialog(
    title: title,
    ids: ids,
    provider: provider,
    scoreFirst: scoreFirst,
    onAllStatuses: onAllStatuses,
    actions: actions,
  ),
);

class AnimeTrackingEditorDialog extends ConsumerStatefulWidget {
  const AnimeTrackingEditorDialog({
    required this.title,
    required this.ids,
    this.provider,
    this.scoreFirst = false,
    this.onAllStatuses,
    this.actions = const [],
    super.key,
  });
  final String title;
  final TrackingMediaIds ids;
  final TrackingProvider? provider;
  final bool scoreFirst;
  final VoidCallback? onAllStatuses;
  final List<AnimeTrackingEditorAction> actions;

  @override
  ConsumerState<AnimeTrackingEditorDialog> createState() =>
      _AnimeTrackingEditorDialogState();
}

class _AnimeTrackingEditorDialogState
    extends ConsumerState<AnimeTrackingEditorDialog> {
  List<TrackingProvider> _providers = [];
  TrackingProvider? _selected;
  AnimeTrackingEditorSession? _session;
  TrackingListStatus? _status;
  double? _score;
  bool _loading = true;
  bool _saving = false;
  bool _needsReload = false;
  bool _reloadBlocked = false;
  Timer? _reloadTimer;
  String? _message;
  int _generation = 0;
  bool _accountsOpen = false;
  Map<TrackingProvider, String> _usernames = {};
  final _firstTrackerFocus = FocusNode(
    debugLabel: 'Tracker editor change service',
  );
  final _watchingFocus = FocusNode(debugLabel: 'Tracker editor Watching');
  final _accountFocusNodes = {
    for (final provider in TrackingProvider.values)
      provider: FocusNode(debugLabel: '${provider.displayName} editor option'),
  };

  bool get _compact => MediaQuery.sizeOf(context).height < 620;

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    _firstTrackerFocus.dispose();
    _watchingFocus.dispose();
    for (final node in _accountFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _loadProviders() async {
    final service = ref.read(animeTrackingEditorServiceProvider);
    try {
      final linked = await service.linkedProviders();
      if (!mounted) return;
      final providers = widget.provider == null
          ? linked
          : linked.where((item) => item == widget.provider).toList();
      final names = await service
          .cachedUsernames(providers)
          .timeout(const Duration(seconds: 8), onTimeout: () => {});
      if (!mounted) return;
      setState(() {
        _providers = providers;
        _usernames = names;
      });
      if (providers.isEmpty) {
        setState(() {
          _loading = false;
          _message =
              'Connect an anime tracker in Settings to edit status and score.';
        });
        return;
      }
      await _load(providers.first);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message =
              'Could not load linked trackers. Close this editor and try again.';
        });
      }
    }
  }

  Future<void> _load(TrackingProvider provider) async {
    if (_saving || (_selected == provider && (_reloadBlocked || _loading))) {
      return;
    }
    _reloadTimer?.cancel();
    final generation = ++_generation;
    setState(() {
      _selected = provider;
      _session = null;
      _loading = true;
      _needsReload = false;
      _reloadBlocked = false;
      _message = null;
    });
    try {
      final session = await ref
          .read(animeTrackingEditorServiceProvider)
          .open(provider, widget.ids)
          .timeout(const Duration(seconds: 45));
      if (!mounted || generation != _generation) return;
      setState(() {
        _session = session;
        if (session.username != null) _usernames[provider] = session.username!;
        _status = session.state.status;
        _score = session.state.score;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _deferReloadIfRateLimited(error);
        _loading = false;
        _message = _errorMessage(error);
      });
    }
  }

  void _deferReloadIfRateLimited(Object error) {
    if (error is! DioException || error.response?.statusCode != 429) return;
    _reloadBlocked = true;
    _reloadTimer?.cancel();
    _reloadTimer = Timer(
      AniListRequestGate.retryDelay(error.response?.headers),
      () {
        if (mounted) setState(() => _reloadBlocked = false);
      },
    );
  }

  String _errorMessage(Object error) {
    if (error is DioException && error.response?.statusCode == 429) {
      return 'This tracker is temporarily limiting requests. Please wait, then reload. Your account is still linked.';
    }
    return error is StateError
        ? error.message.toString()
        : 'Could not reach this tracker. Reload before trying again.';
  }

  void _invalidateLists() {
    if (!mounted) return;
    for (final status in TrackingListStatus.values) {
      ref.invalidate(trackingListProvider(status));
    }
    ref.invalidate(trackingHomeProvider);
  }

  Future<void> _save({bool remove = false}) async {
    final session = _session;
    if (_saving || _needsReload || session == null) return;
    final selectedStatus = _status;
    final selectedScore = _score;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      if (remove) {
        await session.remove().timeout(const Duration(seconds: 35));
      } else {
        if (selectedStatus != null && selectedStatus != session.state.status) {
          await session
              .setStatus(selectedStatus)
              .timeout(const Duration(seconds: 35));
          // Confirm the service's actual status before a subsequent score write.
          await session.read();
        }
        if (selectedScore != session.state.score) {
          await session
              .setScore(selectedScore)
              .timeout(const Duration(seconds: 35));
        }
      }
      _invalidateLists();
      final latest = await session.read();
      if (!mounted) return;
      setState(() {
        _status = latest.status;
        _score = latest.score;
        _message = 'Saved on ${session.provider.displayName}.';
      });
    } catch (error) {
      _invalidateLists();
      if (!mounted) return;
      // Status and rating endpoints may succeed independently. Never imply
      // rollback or blindly resend an uncertain write after a network failure.
      setState(() {
        _deferReloadIfRateLimited(error);
        _needsReload = true;
        _message = '${_errorMessage(error)} Some changes may already be saved.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _button(
    String label,
    VoidCallback onPressed, {
    bool enabled = true,
    bool selected = false,
    bool primary = false,
    bool autofocus = false,
    bool translateLabel = true,
    bool stretchLabel = false,
    bool centered = false,
    IconData? icon,
    Widget? leading,
    Widget? trailing,
    FocusNode? focusNode,
    Key? key,
  }) => Builder(
    builder: (buttonContext) => Semantics(
      selected: selected,
      child: TvFocusable(
        key: key ?? ValueKey('anime-tracker-button-$label'),
        focusNode: focusNode,
        autofocus: autofocus,
        enabled: enabled,
        onPressed: onPressed,
        focusScale: 1,
        onFocusChanged: (focused) {
          if (focused) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (buttonContext.mounted) {
                Scrollable.ensureVisible(
                  buttonContext,
                  duration: Duration.zero,
                );
              }
            });
          }
        },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: _compact ? 12 : 14,
            vertical: _compact ? 8 : 11,
          ),
          decoration:
              TetoBoxStyle.decoration(
                context.appPalette,
                color: primary
                    ? enabled
                          ? context.appPalette.accent
                          : context.appPalette.surfaceRaised
                    : selected
                    ? Color.alphaBlend(
                        context.appPalette.accent.withValues(alpha: .14),
                        TetoBoxStyle.fill(context.appPalette),
                      )
                    : null,
              ).copyWith(
                border: Border.all(
                  color: primary && enabled
                      ? context.appPalette.accent
                      : selected
                      ? context.appPalette.accent.withValues(alpha: .65)
                      : TetoBoxStyle.outline(context.appPalette),
                ),
              ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: centered
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              ?leading,
              if (icon != null)
                Icon(
                  icon,
                  size: 18,
                  color: primary && enabled
                      ? contrastForeground(context.appPalette.accent)
                      : selected
                      ? context.appPalette.accentBright
                      : context.appPalette.mutedText,
                ),
              if (icon != null || leading != null) const SizedBox(width: 9),
              Flexible(
                fit: stretchLabel ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  translateLabel ? context.tr(label) : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: _compact ? 13 : 14,
                    fontWeight: FontWeight.w700,
                    color: primary && enabled
                        ? contrastForeground(context.appPalette.accent)
                        : enabled
                        ? context.appPalette.primaryText
                        : context.appPalette.mutedText,
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 14), trailing],
            ],
          ),
        ),
      ),
    ),
  );

  void _closeAccounts() {
    setState(() => _accountsOpen = false);
    _firstTrackerFocus.requestFocus();
  }

  void _toggleAccounts() {
    if (_saving || _providers.length < 2) return;
    if (_accountsOpen) {
      _closeAccounts();
      return;
    }
    setState(() => _accountsOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _accountsOpen) {
        _accountFocusNodes[_selected]?.requestFocus();
      }
    });
  }

  Widget _accountIdentity() {
    final selected = _selected;
    if (selected == null) return const SizedBox.shrink();
    final palette = context.appPalette;
    final avatarSize = _compact ? 38.0 : 44.0;
    return Semantics(
      key: const ValueKey('anime-tracker-account-identity'),
      label: context.tr('{service} account', {'service': selected.displayName}),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            key: ValueKey('anime-tracker-avatar-${selected.slug}'),
            width: avatarSize,
            height: avatarSize,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: palette.surfaceRaised,
              borderRadius: BorderRadius.circular(10),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: TetoBoxStyle.outline(palette)),
            ),
            child: NetworkArtwork(
              url: _session?.accountProfile?.avatarUrl,
              cacheWidth: (avatarSize * 2).round(),
              icon: Icons.person_rounded,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  selected.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.primaryText,
                    fontSize: _compact ? 14 : 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _usernames[selected] ?? context.tr('Linked account'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.mutedText,
                    fontSize: _compact ? 12 : 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountPicker() => Container(
    key: const ValueKey('anime-tracker-account-options'),
    padding: const EdgeInsets.all(10),
    decoration: TetoBoxStyle.decoration(context.appPalette),
    child: Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        for (final provider in _providers)
          SizedBox(
            width: 260,
            child: _button(
              _usernames[provider] ?? context.tr('Linked account'),
              () {
                _closeAccounts();
                if (provider != _selected) _load(provider);
              },
              translateLabel: false,
              stretchLabel: true,
              leading: TrackingServiceIcon(provider: provider, size: 25),
              trailing: Text(
                provider.displayName,
                style: TextStyle(
                  fontSize: 11,
                  color: context.appPalette.mutedText,
                ),
              ),
              selected: _selected == provider,
              focusNode: _accountFocusNodes[provider],
              key: ValueKey('anime-tracker-${provider.slug}'),
            ),
          ),
      ],
    ),
  );

  Widget _sectionTitle(String label) => Text(
    context.tr(label),
    style: Theme.of(context).textTheme.titleMedium?.copyWith(
      fontSize: _compact ? 16 : 18,
      fontWeight: FontWeight.w700,
    ),
  );

  IconData _statusIcon(TrackingListStatus status) => switch (status) {
    TrackingListStatus.watching => Icons.play_circle_outline_rounded,
    TrackingListStatus.planToWatch => Icons.schedule_rounded,
    TrackingListStatus.completed => Icons.check_circle_outline_rounded,
    TrackingListStatus.dropped => Icons.block_rounded,
    TrackingListStatus.onHold => Icons.pause_circle_outline_rounded,
  };

  Widget _header() => LayoutBuilder(
    builder: (context, constraints) {
      final title = Text(
        widget.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontSize: _compact ? 22 : 28,
          fontWeight: FontWeight.w700,
        ),
      );
      final subtitle = Text(
        context.tr('Score and status are saved only to the selected tracker.'),
        style: TextStyle(color: context.appPalette.mutedText, fontSize: 13),
      );
      if (constraints.maxWidth >= 700) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [title, const SizedBox(height: 8), subtitle],
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(width: _compact ? 170 : 200, child: _accountIdentity()),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          title,
          const SizedBox(height: 8),
          subtitle,
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SizedBox(width: 200, child: _accountIdentity()),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final editable = !_saving && !_needsReload;
    final dirty =
        session != null &&
        (_status != session.state.status || _score != session.state.score);
    final statusSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionTitle('Watch status'),
        SizedBox(height: _compact ? 6 : 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final buttons = [
              for (final status in TrackingListStatus.values)
                _button(
                  status.displayName,
                  () => setState(() => _status = status),
                  enabled: editable,
                  selected: _status == status,
                  centered: true,
                  icon: _statusIcon(status),
                  focusNode: status == TrackingListStatus.watching
                      ? _watchingFocus
                      : null,
                  key: ValueKey('anime-tracker-status-${status.name}'),
                ),
            ];
            if (constraints.maxWidth >= 720) {
              return Row(
                children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i != 0) const SizedBox(width: 9),
                    Expanded(child: buttons[i]),
                  ],
                ],
              );
            }
            return Wrap(spacing: 9, runSpacing: 9, children: buttons);
          },
        ),
      ],
    );
    final scoreSection = session == null
        ? const SizedBox.shrink()
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final slider = AnimeTrackingScoreSlider(
                    key: ValueKey(
                      'anime-score-slider-${session.provider.slug}',
                    ),
                    scale: session.state.scale,
                    value: _score,
                    enabled: editable,
                    compact: _compact,
                    framed: false,
                    showValue: false,
                    autofocus: true,
                    onExitDown: _watchingFocus.requestFocus,
                    onChanged: (score) => setState(() => _score = score),
                  );
                  final clear = _button(
                    'Clear score',
                    () => setState(() => _score = null),
                    icon: Icons.delete_outline_rounded,
                    enabled: editable && _score != null,
                    key: const ValueKey('anime-score-clear'),
                  );
                  final header = Row(
                    children: [
                      Icon(
                        Icons.bar_chart_rounded,
                        size: _compact ? 21 : 25,
                        color: context.appPalette.accentBright,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('Score'),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: _compact ? 13 : 15,
                              ),
                            ),
                            Text(
                              context.tr(session.state.scale.label),
                              style: TextStyle(
                                color: context.appPalette.mutedText,
                                fontSize: _compact ? 11 : 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: const ValueKey('anime-tracker-score-value'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: TetoBoxStyle.decoration(context.appPalette),
                        child: Text(
                          context.tr(session.state.scale.display(_score)),
                          style: TextStyle(
                            color: context.appPalette.accentBright,
                            fontWeight: FontWeight.w700,
                            fontSize: _compact ? 12 : 14,
                          ),
                        ),
                      ),
                      if (constraints.maxWidth >= 500) ...[
                        const SizedBox(width: 10),
                        clear,
                      ],
                    ],
                  );
                  return Container(
                    key: const ValueKey('anime-tracker-score-surface'),
                    padding: EdgeInsets.all(_compact ? 10 : 16),
                    decoration: TetoBoxStyle.decoration(context.appPalette),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        const SizedBox(height: 4),
                        slider,
                        if (constraints.maxWidth < 500) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: clear,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          );
    // TV keeps actions pinned below the form. On narrow touch screens, let
    // those actions scroll with the form rather than consume its viewport.
    final inlineFooter = MediaQuery.sizeOf(context).width < 600;
    final footer = <Widget>[
      Padding(
        padding: EdgeInsets.symmetric(vertical: _compact ? 10 : 14),
        child: Divider(
          height: 1,
          color: TetoBoxStyle.outline(context.appPalette),
        ),
      ),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          _button(
            _saving ? 'Saving…' : 'Save',
            () => _save(),
            enabled: editable && dirty,
            primary: true,
            icon: Icons.save_outlined,
            key: const ValueKey('anime-tracker-save'),
          ),
          if (_selected != null)
            _button(
              'Reload',
              () => _load(_selected!),
              enabled: !_saving && !_loading && !_reloadBlocked,
              icon: Icons.refresh_rounded,
            ),
          if (session?.state.status != null)
            _button(
              'Remove from tracker',
              () => _confirmRemove(),
              enabled: editable,
              icon: Icons.link_off_rounded,
            ),
          if (widget.onAllStatuses != null)
            _button(
              'Status on all linked trackers',
              () {
                Navigator.of(context).pop();
                widget.onAllStatuses!();
              },
              enabled: !_saving,
              icon: Icons.link_rounded,
            ),
          for (final action in widget.actions)
            _button(
              action.label,
              () {
                action.onSelected();
                Navigator.of(context).pop();
              },
              enabled: !_saving,
              icon: action.icon,
            ),
          _button(
            'Close',
            () => Navigator.of(context).pop(),
            autofocus: _providers.isEmpty && !_loading,
            icon: Icons.close_rounded,
          ),
          if (_providers.length > 1)
            _button(
              'Change tracker',
              _toggleAccounts,
              enabled: !_saving,
              selected: _accountsOpen,
              icon: Icons.swap_horiz_rounded,
              focusNode: _firstTrackerFocus,
              key: const ValueKey('anime-tracker-account-selector'),
            ),
        ],
      ),
    ];
    return PopScope(
      canPop: !_accountsOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _accountsOpen) _closeAccounts();
      },
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (_accountsOpen &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
                  event.logicalKey == LogicalKeyboardKey.arrowRight ||
                  event.logicalKey == LogicalKeyboardKey.escape ||
                  event.logicalKey == LogicalKeyboardKey.goBack)) {
            _closeAccounts();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 20,
          ),
          child: Container(
            key: const ValueKey('anime-tracker-editor-surface'),
            width: 1160,
            padding: EdgeInsets.all(_compact ? 16 : 20),
            decoration: TetoBoxStyle.decoration(
              context.appPalette,
              // Keep the underlying episode screen barely visible, without
              // dimming the editor's text or adding a live blur filter.
              color: context.appPalette.surface.withValues(alpha: .95),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height - (_compact ? 72 : 80))
                        .clamp(180, 800),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  SizedBox(height: _compact ? 16 : 30),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_accountsOpen) ...[
                            _accountPicker(),
                            SizedBox(height: _compact ? 10 : 18),
                          ],
                          if (_loading)
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (session != null) ...[
                            scoreSection,
                            SizedBox(height: _compact ? 10 : 20),
                            statusSection,
                            SizedBox(height: _compact ? 8 : 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 17,
                                  color: context.appPalette.mutedText,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context.tr(
                                      session.state.status == null
                                          ? 'Not in this tracker list. Choose a watch status to add it.'
                                          : 'Score changes keep your watched episode progress.',
                                    ),
                                    style: TextStyle(
                                      color: context.appPalette.mutedText,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_message != null) ...[
                            const SizedBox(height: 12),
                            Text(context.tr(_message!)),
                          ],
                          if (inlineFooter) ...footer,
                        ],
                      ),
                    ),
                  ),
                  if (!inlineFooter) ...footer,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemove() async {
    final confirm = await showTetoDialog<bool>(
      context: context,
      blurBackground: false,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Remove from tracker?')),
        content: Text(
          context.tr(
            'This deletes the selected tracker entry, including its score and episode progress.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('Remove')),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) await _save(remove: true);
  }
}
