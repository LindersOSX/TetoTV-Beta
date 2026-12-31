import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/catalog/presentation/latest_release_labels.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class LatestReleasesScreen extends ConsumerStatefulWidget {
  const LatestReleasesScreen({this.initialMyList = false, super.key});
  final bool initialMyList;
  static const routePath = '/latest-releases';
  @override
  ConsumerState<LatestReleasesScreen> createState() =>
      _LatestReleasesScreenState();
}

class _LatestReleasesScreenState extends ConsumerState<LatestReleasesScreen> {
  LatestReleaseFilter _filter = defaultLatestReleaseFilter;
  final _backFocus = FocusNode(debugLabel: 'releases.back');
  final _refreshFocus = FocusNode(debugLabel: 'releases.refresh');
  final _firstCardFocus = FocusNode(debugLabel: 'releases.first-card');
  final _moreFocus = FocusNode(debugLabel: 'releases.more');
  final _connectFocus = FocusNode(debugLabel: 'releases.connect');
  final _kindFocus = {
    for (final kind in LatestReleaseKind.values)
      kind: FocusNode(debugLabel: 'releases.filter.${kind.name}'),
  };
  final _scopeFocus = {
    for (final scope in [false, true])
      scope: FocusNode(debugLabel: 'releases.scope.$scope'),
  };
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _filter = (kind: LatestReleaseKind.all, myList: widget.initialMyList);
  }

  @override
  void dispose() {
    for (final node in [
      _backFocus,
      _refreshFocus,
      _firstCardFocus,
      _moreFocus,
      _connectFocus,
      ..._kindFocus.values,
      ..._scopeFocus.values,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  void _setFilter(LatestReleaseFilter next) {
    if (next == _filter) return;
    setState(() => _filter = next);
  }

  Future<void> _refresh() async {
    if (_filter.myList) {
      for (final status in TrackingListStatus.values) {
        ref.invalidate(trackingListProvider(status));
      }
      ref.invalidate(latestReleaseListIdsProvider);
    } else {
      await ref.read(latestReleasesFeedProvider(_filter).notifier).refresh();
    }
    ref.invalidate(latestReleasesProvider);
  }

  KeyEventResult _headerKey(FocusNode _, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (event is KeyDownEvent) _kindFocus[_filter.kind]!.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(latestReleasesFeedProvider(_filter));
    final list = _filter.myList
        ? ref.watch(latestReleaseListIdsProvider).valueOrNull
        : null;
    final palette = context.appPalette;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final entries = {
      for (final release in state.items) release.anime.id: release,
    };
    ref.listen(latestReleasesFeedProvider(_filter), (previous, next) {
      if (previous?.hasNextPage == true &&
          !next.hasNextPage &&
          _moreFocus.hasFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _kindFocus[_filter.kind]!.requestFocus();
        });
      }
    });
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 18 : 28,
            20,
            compact ? 18 : 28,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TetoBackButton(
                    focusNode: _backFocus,
                    autofocus: true,
                    onKeyEvent: _headerKey,
                    onPressed: () => context.pop(),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Latest releases'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.tr('New episodes, movies & specials'),
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: compact ? 11 : 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: context.tr('Refresh'),
                    child: _ReleaseControl(
                      controlKey: const ValueKey('releases-refresh'),
                      focusNode: _refreshFocus,
                      label: compact ? null : context.tr('Refresh'),
                      icon: Icons.refresh_rounded,
                      onKeyEvent: _headerKey,
                      onPressed: () => unawaited(_refresh()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final kind in LatestReleaseKind.values)
                    _ReleaseControl(
                      controlKey: ValueKey('release-kind-${kind.name}'),
                      focusNode: _kindFocus[kind]!,
                      label: context.tr(kind.label),
                      selected: _filter.kind == kind,
                      onPressed: () =>
                          _setFilter((kind: kind, myList: _filter.myList)),
                    ),
                  SizedBox(width: compact ? 0 : 10),
                  for (final scope in [false, true])
                    _ReleaseControl(
                      controlKey: ValueKey('release-scope-$scope'),
                      focusNode: _scopeFocus[scope]!,
                      label: context.tr(scope ? 'My List' : 'All shows'),
                      icon: scope
                          ? Icons.bookmarks_outlined
                          : Icons.public_rounded,
                      selected: _filter.myList == scope,
                      onPressed: () =>
                          _setFilter((kind: _filter.kind, myList: scope)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 15,
                    color: palette.mutedText,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      context.tr(
                        'Past 30 days. Catalog dates; sources are checked when selected.',
                      ),
                      style: TextStyle(
                        color: palette.mutedText,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (state.items.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('{count} titles · newest first', {
                          'count': state.items.length,
                        }),
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (state.loading)
                      SizedBox.square(
                        dimension: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.accentBright,
                        ),
                      ),
                  ],
                ),
                if (state.failed || list?.partial == true) ...[
                  const SizedBox(height: 7),
                  Text(
                    context.tr(
                      state.failed
                          ? 'Could not refresh. Showing the previous releases.'
                          : 'Some tracker lists could not be refreshed.',
                    ),
                    style: TextStyle(color: palette.accentBright, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 7),
              ],
              Expanded(
                child: state.loading && state.items.isEmpty
                    ? const TetoBrowseLoading(title: 'Loading latest releases')
                    : state.failed && state.items.isEmpty
                    ? TetoBrowseStatus(
                        icon: Icons.cloud_off_rounded,
                        title: 'Latest releases are temporarily unavailable',
                        message:
                            'The catalog or your tracker could not be reached. Please try again.',
                        actions: TetoRetryButton(
                          onPressed: () => unawaited(_refresh()),
                        ),
                      )
                    : state.items.isEmpty
                    ? TetoBrowseStatus(
                        icon: _filter.myList
                            ? Icons.bookmarks_outlined
                            : Icons.update_rounded,
                        title: _filter.myList && list?.connected == false
                            ? 'Connect your tracker'
                            : 'No recent releases',
                        message: _filter.myList && list?.connected == false
                            ? 'Link a tracker to see recent releases from My List.'
                            : 'No matching releases were found in the past 30 days. Try another filter.',
                        actions: _filter.myList && list?.connected == false
                            ? _ReleaseControl(
                                focusNode: _connectFocus,
                                label: context.tr('Connect tracker'),
                                onPressed: () =>
                                    context.push('/settings/accounts'),
                              )
                            : null,
                      )
                    : CatalogGrid(
                        key: ValueKey(_filter),
                        items: state.items
                            .map((release) => release.anime)
                            .toList(growable: false),
                        titlePreference: ref.watch(
                          titleLanguagePreferenceProvider,
                        ),
                        autofocus: false,
                        firstFocusNode: _firstCardFocus,
                        itemBadgeText: (anime) => latestReleaseEpisodeLabel(
                          context,
                          entries[anime.id]!,
                        ),
                        itemSubtitleText: (anime) =>
                            latestReleaseTimeLabel(context, entries[anime.id]!),
                        onNavigateUpFromFirstRow: () =>
                            _kindFocus[_filter.kind]!.requestFocus(),
                        onNavigateDownFromLastRow: state.hasNextPage
                            ? _moreFocus.requestFocus
                            : null,
                        onOpen: (anime) async {
                          if (_opening) return;
                          _opening = true;
                          try {
                            await context.push(entries[anime.id]!.sourceRoute);
                          } finally {
                            _opening = false;
                          }
                        },
                        onLongPress: (anime) =>
                            context.push('/anime/${anime.id}'),
                      ),
              ),
              if (state.hasNextPage) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.center,
                  child: _ReleaseControl(
                    controlKey: const ValueKey('releases-load-more'),
                    focusNode: _moreFocus,
                    label: context.tr(
                      state.loadingMore
                          ? 'Loading…'
                          : state.moreFailed
                          ? 'Retry loading more'
                          : 'Load more releases',
                    ),
                    icon: state.moreFailed
                        ? Icons.refresh_rounded
                        : Icons.expand_more_rounded,
                    enabled: !state.loadingMore,
                    onPressed: () => unawaited(
                      ref
                          .read(latestReleasesFeedProvider(_filter).notifier)
                          .loadMore(),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseControl extends StatelessWidget {
  const _ReleaseControl({
    required this.focusNode,
    required this.onPressed,
    this.label,
    this.icon,
    this.selected = false,
    this.enabled = true,
    this.controlKey,
    this.onKeyEvent,
  });
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final String? label;
  final IconData? icon;
  final bool selected, enabled;
  final Key? controlKey;
  final FocusOnKeyEventCallback? onKeyEvent;
  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Semantics(
      selected: selected,
      child: TvFocusable(
        key: controlKey,
        focusNode: focusNode,
        onKeyEvent: onKeyEvent,
        enabled: enabled,
        onPressed: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42, minWidth: 42),
          padding: EdgeInsets.symmetric(
            horizontal: label == null ? 11 : 15,
            vertical: 11,
          ),
          decoration: TetoBoxStyle.decoration(
            palette,
            color: selected ? palette.accent.withValues(alpha: .22) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null)
                Icon(
                  icon,
                  size: 18,
                  color: selected ? palette.accentBright : palette.mutedText,
                ),
              if (icon != null && label != null) const SizedBox(width: 7),
              if (label != null)
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? palette.accentBright
                        : palette.primaryText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
