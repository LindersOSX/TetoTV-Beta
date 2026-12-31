import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/layout/poster_card_geometry.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shelf_focus.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/poster_metadata_overlay.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/teto_status_banner.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/application/tracking_sync_service.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_editor_dialog.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class MyListScreen extends ConsumerStatefulWidget {
  const MyListScreen({this.autofocusNavigation = false, super.key});

  final bool autofocusNavigation;

  @override
  ConsumerState<MyListScreen> createState() => _MyListScreenState();
}

class _MyListScreenState extends ConsumerState<MyListScreen> {
  TrackingListStatus _status = TrackingListStatus.watching;
  final Map<TrackingListStatus, TrackingListResult> _lastUsableResults = {};
  final _statusFocusNodes = <TrackingListStatus, FocusNode>{
    for (final status in TrackingListStatus.values)
      status: FocusNode(debugLabel: 'my-list.status.${status.name}'),
  };
  final _statusRepeatGate = TvDirectionalRepeatGate(
    repeatInterval: const Duration(milliseconds: 92),
  );
  final _refreshFocus = FocusNode(debugLabel: 'my-list.refresh');
  final _sortFocus = FocusNode(debugLabel: 'my-list.sort');
  final _retrySyncFocus = FocusNode(debugLabel: 'my-list.retry-sync');
  final _trackedShelfKey = GlobalKey<_TrackedShelfState>();
  bool _updating = false;
  bool _refreshing = false;
  bool _retryingSync = false;

  @override
  void dispose() {
    _statusRepeatGate.reset();
    for (final node in _statusFocusNodes.values) {
      node.dispose();
    }
    _refreshFocus.dispose();
    _sortFocus.dispose();
    _retrySyncFocus.dispose();
    super.dispose();
  }

  KeyEventResult _handleStatusKey(
    KeyEvent event, {
    required TrackingListStatus status,
    required TetoTopLevelLayout layout,
  }) {
    final key = event.logicalKey;
    final direction = switch (key) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    final directional = direction != 0 || key == LogicalKeyboardKey.arrowDown;
    if (!directional) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _statusRepeatGate.accept(event);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (!_statusRepeatGate.accept(event)) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.arrowDown) {
      if (_retrySyncFocus.context != null) {
        _retrySyncFocus.requestFocus();
      } else {
        _trackedShelfKey.currentState?.requestFocus();
      }
      return KeyEventResult.handled;
    }
    final index = TrackingListStatus.values.indexOf(status);
    final next = index + direction;
    if (next < 0) {
      if (layout.usesPersistentNavigation) layout.focusRail();
      return KeyEventResult.handled;
    }
    if (next >= TrackingListStatus.values.length) {
      _refreshFocus.requestFocus();
      return KeyEventResult.handled;
    }
    _statusFocusNodes[TrackingListStatus.values[next]]!.requestFocus();
    return KeyEventResult.handled;
  }

  KeyEventResult _handleHeaderActionKey(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _statusFocusNodes[TrackingListStatus.onHold]!.requestFocus();
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _handleRetrySyncKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _statusFocusNodes[_status]!.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
        (_trackedShelfKey.currentState?.requestFocus() ?? false)) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _retryTrackingSync() async {
    if (_retryingSync) return;
    final service = ref.read(trackingSyncServiceProvider);
    setState(() => _retryingSync = true);
    try {
      await service.flush();
      if (!mounted) return;
      final remaining = await service.pendingProviders();
      if (!mounted) return;
      _showSyncFeedback(
        remaining.isEmpty
            ? context.tr('No tracker updates are pending.')
            : context.tr('Updates are still saved locally. Try again later.'),
      );
    } catch (_) {
      if (mounted) {
        _showSyncFeedback(
          context.tr('Could not retry tracker sync. Try again later.'),
        );
      }
    } finally {
      if (mounted) setState(() => _retryingSync = false);
    }
  }

  void _showSyncFeedback(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    for (final status in TrackingListStatus.values) {
      ref.invalidate(trackingListProvider(status));
    }
    ref.invalidate(trackingHomeProvider);
    try {
      final listFuture = ref.read(trackingListProvider(_status).future);
      final homeFuture = ref.read(trackingHomeProvider.future);
      final result = await listFuture;
      await homeFuture;
      if (!mounted) return;
      if (result.allAttemptedFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                "Could not refresh {value1}. No tracker data was changed.",
                {'value1': result.failedProviderNames},
              ),
            ),
            backgroundColor: TetoStatusTone.error.surface(context.appPalette),
          ),
        );
        return;
      }
      if (result.hasFailures) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                "Refreshed available data. {value1} could not be reached.",
                {'value1': result.failedProviderNames},
              ),
            ),
            backgroundColor: TetoStatusTone.warning.surface(context.appPalette),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              "Refresh complete. Showing available connected tracker data.",
            ),
          ),
          backgroundColor: TetoStatusTone.success.surface(context.appPalette),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr("Could not refresh every tracker: {value1}", {
              'value1': error,
            }),
          ),
          backgroundColor: const Color(0xFF7D1E32),
        ),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _chooseSort(MyListSort current) async {
    final selected = await showTetoDialog<MyListSort>(
      context: context,
      barrierDismissible: true,
      builder: (context) => _SortDialog(current: current),
    );
    if (selected == null || !mounted) return;
    await ref.read(myListSortProvider.notifier).setSort(selected);
  }

  void _open(HomeTrackedAnime item) {
    final route = item.anilistId == null
        ? Uri(
            path: '/search',
            queryParameters: {'q': item.tracked.title},
          ).toString()
        : '/anime/${item.anilistId}';
    context.push(route);
  }

  Future<void> _manage(
    HomeTrackedAnime item,
    TitleLanguagePreference titlePreference,
  ) async {
    final selected = await showTetoDialog<_MyListSelection>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _StatusDialog(
        item: item,
        titlePreference: titlePreference,
        onAdjustScore: () {
          Navigator.of(dialogContext).pop();
          showAnimeTrackingEditor(
            context: context,
            title: item.tracked.displayTitle(titlePreference),
            provider: item.provider,
            scoreFirst: true,
            ids: TrackingMediaIds(
              anilistId: item.anilistId,
              malId: item.malId,
              kitsuId: item.provider == TrackingProvider.kitsu
                  ? item.tracked.mediaId
                  : null,
              simklId: item.provider == TrackingProvider.simkl
                  ? item.tracked.mediaId
                  : null,
            ),
          );
        },
        onOpen: () {
          Navigator.of(dialogContext).pop();
          _open(item);
        },
        onViewSource: item.tracked.sourceUrl == null
            ? null
            : () => _openTrackingSource(item.tracked.sourceUrl!),
      ),
    );
    if (selected == null || !mounted) return;
    if (!selected.remove && selected.status == item.tracked.status) return;
    setState(() => _updating = true);
    try {
      final controller = ref.read(trackingStatusControllerProvider.notifier);
      TrackingListStatus? actualStatus;
      if (selected.remove) {
        await controller.remove(item);
      } else {
        actualStatus = await controller.update(item, selected.status!);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selected.remove
                ? context.tr("{value1} removed from {value2}.", {
                    'value1': item.tracked.displayTitle(titlePreference),
                    'value2': item.provider.displayName,
                  })
                : context.tr("{value1} moved to {value2}.", {
                    'value1': item.tracked.displayTitle(titlePreference),
                    'value2': context.tr(
                      (actualStatus ?? selected.status!).displayName,
                    ),
                  }),
          ),
          backgroundColor: context.appPalette.accent,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr("Could not update the list: {value1}", {
              'value1': error,
            }),
          ),
          backgroundColor: const Color(0xFF7D1E32),
        ),
      );
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _openTrackingSource(String source) async {
    final uri = Uri.tryParse(source);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'simkl.com' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment) {
      return;
    }
    final opened = await AndroidTvBridge.instance.openExternalWebPage(uri);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr("Could not open SIMKL on this device.")),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(trackingListProvider(_status));
    final pendingSync = _visiblePendingSync(
      ref.watch(pendingTrackingSyncProvider),
    );
    ref.listen(pendingTrackingSyncProvider, (previous, next) {
      if (_visiblePendingSync(next).isEmpty && _retrySyncFocus.hasFocus) {
        _statusFocusNodes[_status]!.requestFocus();
      }
    });
    final titlePreference = ref.watch(titleLanguagePreferenceProvider);
    final sort = ref.watch(myListSortProvider);
    final preferences = ref.watch(settingsPreferencesProvider);
    return TetoTopLevelShell(
      preferences: preferences,
      activeDestination: TopNavigationDestination.myList,
      firstContentFocusNode: _statusFocusNodes[_status]!,
      autofocusRail: widget.autofocusNavigation,
      builder: (context, layout) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!layout.usesPersistentNavigation)
            MainNavigationBar(
              active: MainNavigationDestination.myList,
              preferences: preferences,
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final tabs = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final status in TrackingListStatus.values) ...[
                    _StatusTab(
                      status: status,
                      selected: status == _status,
                      focusNode: _statusFocusNodes[status],
                      autofocus: status == TrackingListStatus.watching,
                      onKeyEvent: (_, event) => _handleStatusKey(
                        event,
                        status: status,
                        layout: layout,
                      ),
                      onPressed: () => setState(() => _status = status),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              );
              if (constraints.maxWidth < 1400) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr("My List"),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontSize: layout.usesTvRail ? 30 : null,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        _RefreshButton(
                          refreshing: _refreshing,
                          compact: true,
                          focusNode: _refreshFocus,
                          onKeyEvent: (_, event) =>
                              _handleHeaderActionKey(event),
                          onPressed: _refresh,
                        ),
                        const SizedBox(width: 8),
                        _SortButton(
                          sort: sort,
                          compact: true,
                          iconOnly:
                              layout.usesPhoneBottomNavigation &&
                              constraints.maxWidth < 420,
                          focusNode: _sortFocus,
                          onKeyEvent: (_, event) =>
                              _handleHeaderActionKey(event),
                          onPressed: () => _chooseSort(sort),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: tabs,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Text(
                    context.tr("My List"),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: layout.usesTvRail ? 30 : null,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 22),
                  tabs,
                  const Spacer(),
                  _RefreshButton(
                    refreshing: _refreshing,
                    focusNode: _refreshFocus,
                    onKeyEvent: (_, event) => _handleHeaderActionKey(event),
                    onPressed: _refresh,
                  ),
                  const SizedBox(width: 8),
                  _SortButton(
                    sort: sort,
                    focusNode: _sortFocus,
                    onKeyEvent: (_, event) => _handleHeaderActionKey(event),
                    onPressed: () => _chooseSort(sort),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          if (pendingSync.isNotEmpty)
            _PendingTrackingSyncBanner(
              providers: pendingSync,
              focusNode: _retrySyncFocus,
              retrying: _retryingSync,
              onKeyEvent: (_, event) => _handleRetrySyncKey(event),
              onRetry: _retryTrackingSync,
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: list.when(
                    loading: () =>
                        const TetoBrowseLoading(title: 'Loading your list'),
                    error: (_, _) => TetoBrowseError(
                      title: context.tr("Could not load {value1}", {
                        'value1': context.tr(_status.displayName),
                      }),
                      message:
                          'Your tracker could not be reached. Check the connection or linked account, then retry.',
                      onRetry: () => unawaited(_refresh()),
                      autofocus: false,
                    ),
                    data: (result) {
                      if (!result.allAttemptedFailed) {
                        _lastUsableResults[_status] = result;
                      }
                      final previous = _lastUsableResults[_status];
                      final visibleItems = result.allAttemptedFailed
                          ? previous?.items ?? const <HomeTrackedAnime>[]
                          : result.items;
                      if (visibleItems.isEmpty && result.allAttemptedFailed) {
                        return _ListMessage(
                          icon: Icons.cloud_off_rounded,
                          title: context.tr("Trackers could not be refreshed"),
                          body: context.tr(
                            "{value1} could not be reached. Check the connection or account, then choose Refresh.",
                            {'value1': result.failedProviderNames},
                          ),
                        );
                      }
                      if (visibleItems.isEmpty) {
                        return _ListMessage(
                          icon: Icons.video_library_outlined,
                          title: context.tr("{value1} is empty", {
                            'value1': context.tr(_status.displayName),
                          }),
                          body: context.tr(
                            "Connect an anime tracker, or change a title to this status.",
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (result.hasFailures)
                            _TrackerWarningBanner(
                              message: result.allAttemptedFailed
                                  ? context.tr(
                                      "{value1} could not be refreshed. Showing the previous results.",
                                      {'value1': result.failedProviderNames},
                                    )
                                  : context.tr(
                                      "{value1} could not be refreshed. Showing data from the tracker that responded.",
                                      {'value1': result.failedProviderNames},
                                    ),
                            ),
                          Expanded(
                            child: _TrackedShelf(
                              key: _trackedShelfKey,
                              items: sortMyListItems(visibleItems, sort),
                              titlePreference: titlePreference,
                              onPressed: _open,
                              onManage: (item) =>
                                  _manage(item, titlePreference),
                              preferences: preferences,
                              modernPosterSizing: layout.usesTvRail,
                              onLeftEdge: layout.usesPersistentNavigation
                                  ? layout.focusRail
                                  : null,
                              onMoveUp: () =>
                                  (_retrySyncFocus.context != null
                                          ? _retrySyncFocus
                                          : _statusFocusNodes[_status]!)
                                      .requestFocus(),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                if (_updating)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Color(0x99000000),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: context.appPalette.accentBright,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Text(
              context.tr(
                "Select to view episodes. Hold OK or press Menu for quick watchlist actions.",
              ),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusTab extends StatelessWidget {
  const _StatusTab({
    required this.status,
    required this.selected,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.onKeyEvent,
  });

  final TrackingListStatus status;
  final bool selected;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool autofocus;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      focusNode: focusNode,
      autofocus: autofocus,
      onKeyEvent: onKeyEvent,
      focusScale: 1.03,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? context.appPalette.accent
              : context.appPalette.surface.withValues(alpha: .92),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected
                ? context.appPalette.accentBright
                : context.appPalette.primaryText.withValues(alpha: .1),
          ),
        ),
        child: Text(
          context.tr(status.displayName),
          style: TextStyle(
            color: selected
                ? contrastForeground(context.appPalette.accent)
                : context.appPalette.primaryText,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({
    required this.sort,
    required this.onPressed,
    this.compact = false,
    this.iconOnly = false,
    this.focusNode,
    this.onKeyEvent,
  });

  final MyListSort sort;
  final VoidCallback onPressed;
  final bool compact;
  final bool iconOnly;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final button = TvFocusable(
      key: const ValueKey('my-list-sort'),
      onPressed: onPressed,
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      focusScale: 1.03,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: iconOnly ? 13 : 14,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: context.appPalette.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort_rounded, size: 18),
            if (!iconOnly) ...[
              const SizedBox(width: 7),
              Text(
                compact
                    ? context.tr(sort.displayName)
                    : context.tr("Sort: {value1}", {
                        'value1': context.tr(sort.displayName),
                      }),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(Icons.expand_more_rounded, size: 18),
            ],
          ],
        ),
      ),
    );
    if (!iconOnly) return button;
    return Tooltip(
      message: context.tr("Sort: {value1}", {
        'value1': context.tr(sort.displayName),
      }),
      child: button,
    );
  }
}

class _RefreshButton extends StatelessWidget {
  const _RefreshButton({
    required this.refreshing,
    required this.onPressed,
    this.compact = false,
    this.focusNode,
    this.onKeyEvent,
  });

  final bool refreshing;
  final VoidCallback onPressed;
  final bool compact;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      key: const Key('my-list-refresh'),
      onPressed: refreshing ? () {} : onPressed,
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
      focusScale: 1.03,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: context.appPalette.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (refreshing)
              SizedBox.square(
                dimension: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.appPalette.accentBright,
                ),
              )
            else
              const Icon(Icons.refresh_rounded, size: 18),
            if (!compact) ...[
              const SizedBox(width: 7),
              Text(
                refreshing ? context.tr("Refreshing") : context.tr("Refresh"),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SortDialog extends StatelessWidget {
  const _SortDialog({required this.current});

  final MyListSort current;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(24),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr("Sort My List"),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            for (final sort in MyListSort.values) ...[
              TvFocusable(
                autofocus: sort == current,
                onPressed: () => Navigator.of(context).pop(sort),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: sort == current
                        ? context.appPalette.accent
                        : context.appPalette.surfaceRaised,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        sort == current
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_off_rounded,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        context.tr(sort.displayName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (sort != MyListSort.values.last) const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrackedShelf extends StatefulWidget {
  const _TrackedShelf({
    required this.items,
    required this.titlePreference,
    required this.onPressed,
    required this.onManage,
    required this.preferences,
    required this.modernPosterSizing,
    required this.onMoveUp,
    this.onLeftEdge,
    super.key,
  });

  final List<HomeTrackedAnime> items;
  final TitleLanguagePreference titlePreference;
  final ValueChanged<HomeTrackedAnime> onPressed;
  final ValueChanged<HomeTrackedAnime> onManage;
  final SettingsPreferences preferences;
  final bool modernPosterSizing;
  final VoidCallback? onLeftEdge;
  final VoidCallback onMoveUp;

  @override
  State<_TrackedShelf> createState() => _TrackedShelfState();
}

class _TrackedShelfState extends State<_TrackedShelf> {
  late final TvShelfFocusController _focusController;
  double _itemExtent = 0;
  double _itemSpacing = 0;

  @override
  void initState() {
    super.initState();
    _focusController = TvShelfFocusController(
      debugLabel: 'my-list.cards',
      itemCount: widget.items.length,
    );
  }

  @override
  void didUpdateWidget(covariant _TrackedShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    _focusController.syncItemCount(widget.items.length);
  }

  bool requestFocus() {
    return _focusController.requestFocus(
      itemExtent: _itemExtent > 0 ? _itemExtent : null,
      spacing: _itemExtent > 0 ? _itemSpacing : null,
    );
  }

  @override
  void dispose() {
    _focusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildShelf(context, availableWidth: constraints.maxWidth),
  );

  Widget _buildShelf(BuildContext context, {required double availableWidth}) {
    final roomy = _myListPosterMetrics(
      context,
      dense: false,
      matchSearchDefault: widget.modernPosterSizing,
      availableWidth: availableWidth,
    );
    final compact = _myListPosterMetrics(
      context,
      dense: true,
      matchSearchDefault: widget.modernPosterSizing,
      availableWidth: availableWidth,
    );
    final amount = widget.preferences.effectiveHomeLayoutCompactness;
    final metrics = (
      width: roomy.width + (compact.width - roomy.width) * amount,
      height: roomy.height + (compact.height - roomy.height) * amount,
    );
    _itemExtent = metrics.width * widget.preferences.thumbnailScale;
    _itemSpacing = 10 * widget.preferences.effectiveContentDensityScale;
    return ListView.separated(
      controller: _focusController.scrollController,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.fromLTRB(4, 5, 4, 24),
      itemCount: widget.items.length,
      separatorBuilder: (_, _) => SizedBox(width: _itemSpacing),
      itemBuilder: (context, index) {
        final item = widget.items[index];
        final totalEpisodes = item.tracked.totalEpisodes;
        final progress = totalEpisodes == null || totalEpisodes <= 0
            ? null
            : (item.tracked.progress / totalEpisodes).clamp(0.0, 1.0);
        return Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: ValueKey('my-list-poster-card-${item.anilistId}'),
            width: metrics.width * widget.preferences.thumbnailScale,
            height: metrics.height * widget.preferences.thumbnailScale,
            child: DesktopContextMenu(
              actions: [
                DesktopMenuAction(
                  'Open / resume',
                  Icons.play_arrow_rounded,
                  () => widget.onPressed(item),
                ),
                DesktopMenuAction(
                  'Manage / tracking options',
                  Icons.bookmark_outline_rounded,
                  () => widget.onManage(item),
                ),
              ],
              child: TvFocusable(
                focusNode: _focusController.focusNodeAt(index),
                onFocusChanged: (focused) {
                  if (!focused) return;
                  _focusController.rememberIndex(index);
                  _focusController.reveal(
                    index: index,
                    itemExtent: _itemExtent,
                    spacing: _itemSpacing,
                  );
                },
                onKeyEvent: (_, event) {
                  final horizontal = _focusController.handleHorizontalKey(
                    event,
                    currentIndex: index,
                    itemExtent: _itemExtent,
                    spacing: _itemSpacing,
                    onLeftEdge: widget.onLeftEdge,
                  );
                  if (horizontal == KeyEventResult.handled) return horizontal;
                  if (event.logicalKey != LogicalKeyboardKey.arrowUp) {
                    return KeyEventResult.ignored;
                  }
                  if (event is KeyDownEvent || event is KeyRepeatEvent) {
                    widget.onMoveUp();
                  }
                  return KeyEventResult.handled;
                },
                onPressed: () => widget.onPressed(item),
                onLongPress: () => widget.onManage(item),
                focusScale: 1.025,
                borderRadius: BorderRadius.circular(8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.appPalette.surface.withValues(alpha: .94),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: context.appPalette.primaryText.withValues(
                        alpha: .1,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            NetworkArtwork(
                              url: item.coverImageUrl,
                              cacheWidth: 210,
                            ),
                            if (animeAiringStatusLabel(
                                  item.tracked.airingStatus,
                                ) !=
                                null)
                              Positioned(
                                left: 7,
                                top: 7,
                                child: PosterAiringStatusBadge(
                                  status: item.tracked.airingStatus,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          item.tracked.displayTitle(widget.titlePreference),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.appPalette.primaryText,
                            fontSize: 11,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          item.tracked.totalEpisodes == null
                              ? context.tr("Episode {value1}", {
                                  'value1': item.tracked.progress,
                                })
                              : context.tr("Episode {value1} / {value2}", {
                                  'value1': item.tracked.progress,
                                  'value2': item.tracked.totalEpisodes!,
                                }),
                          style: TextStyle(
                            color: context.appPalette.mutedText,
                            fontSize: 9,
                          ),
                        ),
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 5),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              value: progress,
                              color: context.appPalette.accentBright,
                              backgroundColor: context.appPalette.primaryText
                                  .withValues(alpha: .12),
                            ),
                          ),
                        ),
                      ] else
                        const SizedBox(height: 6),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

({double height, double width}) _myListPosterMetrics(
  BuildContext context, {
  required bool dense,
  required bool matchSearchDefault,
  required double availableWidth,
}) {
  if (!dense && matchSearchDefault) {
    final geometry = defaultPosterCardGeometry(availableWidth);
    return (height: geometry.height, width: geometry.width);
  }
  final screenWidth = MediaQuery.sizeOf(context).width;
  if (screenWidth >= 1600) {
    return (height: dense ? 238 : 278, width: dense ? 144 : 166);
  }
  if (screenWidth >= 1200) {
    return (height: dense ? 205 : 240, width: dense ? 118 : 138);
  }
  final compact = context.isCompactWidth;
  return (
    height: dense ? (compact ? 198 : 170) : (compact ? 238 : 205),
    width: dense ? (compact ? 104 : 88) : (compact ? 126 : 106),
  );
}

class _StatusDialog extends StatelessWidget {
  const _StatusDialog({
    required this.item,
    required this.titlePreference,
    required this.onOpen,
    required this.onAdjustScore,
    this.onViewSource,
  });

  final HomeTrackedAnime item;
  final TitleLanguagePreference titlePreference;
  final VoidCallback onOpen;
  final VoidCallback onAdjustScore;
  final VoidCallback? onViewSource;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 760,
        padding: const EdgeInsets.all(28),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.tracked.displayTitle(titlePreference),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 7),
            Text(
              context.tr("{value1} • Currently {value2}", {
                'value1': item.provider.displayName,
                'value2': context.tr(item.tracked.status.displayName),
              }),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            Text(
              context.tr("Move to"),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final status in TrackingListStatus.values)
                  _DialogChoice(
                    status: status,
                    current: status == item.tracked.status,
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(_MyListSelection.status(status)),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            TvFocusable(
              onPressed: onAdjustScore,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: TetoBoxStyle.decoration(context.appPalette),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_outline_rounded, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('Adjust score'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _RemoveButton(
                    label: context.tr("Remove from {value1}", {
                      'value1': context.tr(item.tracked.status.displayName),
                    }),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(const _MyListSelection.remove()),
                  ),
                ),
                const SizedBox(width: 14),
                if (onViewSource != null) ...[
                  _SourceButton(onPressed: onViewSource!),
                  const SizedBox(width: 14),
                ],
                _OpenButton(onPressed: onOpen),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                "Remove deletes the tracker list entry. Dropped keeps the show in your list as something you started and stopped.",
              ),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        color: context.appPalette.surfaceRaised,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 18,
              child: Image.network(
                'https://us.simkl.in/img_favicon/v2/favicon-192x192.png',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.open_in_new_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.tr("View on SIMKL"),
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyListSelection {
  const _MyListSelection.status(this.status) : remove = false;
  const _MyListSelection.remove() : status = null, remove = true;

  final TrackingListStatus? status;
  final bool remove;
}

class _DialogChoice extends StatelessWidget {
  const _DialogChoice({
    required this.status,
    required this.current,
    required this.onPressed,
  });

  final TrackingListStatus status;
  final bool current;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      autofocus: current,
      onPressed: onPressed,
      focusScale: 1.03,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 128,
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        color: current
            ? context.appPalette.accent
            : context.appPalette.surfaceRaised,
        child: Text(
          context.tr(status.displayName),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _OpenButton extends StatelessWidget {
  const _OpenButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        color: context.appPalette.accent,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        child: Text(
          context.tr("View episodes"),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        color: const Color(0xFF4A1420),
        child: Row(
          children: [
            const Icon(Icons.remove_circle_outline_rounded, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Set<TrackingProvider> _visiblePendingSync(
  AsyncValue<Set<TrackingProvider>> status,
) => status.hasError ? const {} : status.valueOrNull ?? const {};

class _PendingTrackingSyncBanner extends StatelessWidget {
  const _PendingTrackingSyncBanner({
    required this.providers,
    required this.focusNode,
    required this.retrying,
    required this.onKeyEvent,
    required this.onRetry,
  });

  final Set<TrackingProvider> providers;
  final FocusNode focusNode;
  final bool retrying;
  final FocusOnKeyEventCallback onKeyEvent;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final names = TrackingProvider.values
        .where(providers.contains)
        .map((provider) => provider.displayName)
        .join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: TetoUiSpace.control),
      child: TetoStatusBanner(
        tone: TetoStatusTone.warning,
        title: context.tr('Saved locally · Sync pending'),
        message: names,
        actions: [
          TetoRetryButton(
            key: const Key('my-list-retry-sync'),
            focusNode: focusNode,
            onKeyEvent: onKeyEvent,
            enabled: !retrying,
            onPressed: onRetry,
            compact: true,
            label: retrying ? 'Syncing…' : 'Retry sync',
          ),
        ],
      ),
    );
  }
}

class _TrackerWarningBanner extends StatelessWidget {
  const _TrackerWarningBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: TetoUiSpace.control),
    child: TetoStatusBanner(tone: TetoStatusTone.warning, message: message),
  );
}

class _ListMessage extends StatelessWidget {
  const _ListMessage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return TetoBrowseStatus(icon: icon, title: title, message: body);
  }
}
