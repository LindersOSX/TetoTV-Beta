import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/teto_status_banner.dart';
import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';

import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/features/downloads/presentation/download_directory_dialog.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_status_style.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/downloads/application/downloaded_episode_source_service.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/presentation/debrid_downloads_view.dart';
import 'package:anime_tv/features/downloads/presentation/download_library_playback.dart';
import 'package:anime_tv/features/downloads/presentation/download_match_dialog.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/downloads/application/season_download_controller.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/downloads/domain/download_library_search.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class DownloadManagerScreen extends ConsumerStatefulWidget {
  const DownloadManagerScreen({this.autofocusNavigation = false, super.key});

  final bool autofocusNavigation;

  @override
  ConsumerState<DownloadManagerScreen> createState() =>
      _DownloadManagerScreenState();
}

class _DownloadManagerScreenState extends ConsumerState<DownloadManagerScreen> {
  final _refreshFocus = FocusNode(debugLabel: 'downloads.refresh');
  final _directoryFocus = FocusNode(debugLabel: 'downloads.directory');
  final _firstContentFocus = FocusNode(debugLabel: 'downloads.content.first');
  final _helperContentFocus = FocusNode(debugLabel: 'downloads.content.helper');
  final _classicNavigationFocus = FocusNode(debugLabel: 'downloads.navigation');
  final _localTabFocus = FocusNode(debugLabel: 'downloads.local');
  final _debridTabFocus = FocusNode(debugLabel: 'downloads.debrid');
  final _searchFocus = FocusNode(debugLabel: 'downloads.search');
  final _localSearch = TextEditingController();
  final _debridSearch = TextEditingController();
  final _localScroll = ScrollController();
  final _debridScroll = ScrollController();
  bool _initialViewChosen = false;
  bool _debrid = false;
  bool _openingLocal = false;

  @override
  void initState() {
    super.initState();
    _localSearch.addListener(_searchChanged);
    _debridSearch.addListener(_searchChanged);
  }

  void _searchChanged() {
    if (mounted) setState(() {});
  }

  void _chooseDefault(bool debrid) {
    setState(() => _debrid = debrid);
    unawaited(
      ref
          .read(settingsPreferencesProvider.notifier)
          .setDefaultDownloadsView(
            debrid ? DownloadsView.debrid : DownloadsView.local,
          ),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            context.tr('{view} is now your default Downloads view.', {
              'view': context.tr(debrid ? 'Debrid' : 'Local'),
            }),
          ),
        ),
      );
  }

  void _focusFirstContent({required bool hasDownloads, required bool debrid}) {
    // Empty-state actions are not downloaded content. Own the Down packet
    // without moving focus when the active, filtered list has no downloads.
    if (!hasDownloads) return;
    final scroll = debrid ? _debridScroll : _localScroll;
    if (scroll.hasClients && scroll.offset > scroll.position.minScrollExtent) {
      scroll.jumpTo(scroll.position.minScrollExtent);
      // A lazily built first row may not exist until the list lays out again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            (ref.read(downloadLibraryEnabledProvider) && _debrid) != debrid) {
          return;
        }
        requestTvFocusAndReveal(_firstContentFocus, duration: Duration.zero);
      });
    } else {
      requestTvFocusAndReveal(_firstContentFocus, duration: Duration.zero);
    }
  }

  @override
  void dispose() {
    _refreshFocus.dispose();
    _directoryFocus.dispose();
    _firstContentFocus.dispose();
    _helperContentFocus.dispose();
    _classicNavigationFocus.dispose();
    _localTabFocus.dispose();
    _debridTabFocus.dispose();
    _searchFocus.dispose();
    _localSearch.dispose();
    _debridSearch.dispose();
    _localScroll.dispose();
    _debridScroll.dispose();
    super.dispose();
  }

  void _refresh(DownloadManagerController controller) {
    if (ref.read(downloadLibraryEnabledProvider) && _debrid) {
      ref.invalidate(debridDownloadsProvider);
      return;
    }
    unawaited(controller.initialize());
    unawaited(controller.refreshStorageUsage());
  }

  Future<void> _playLocal(DownloadJob job, bool libraryEnabled) async {
    if (_openingLocal) return;
    _openingLocal = true;
    try {
      if (libraryEnabled) {
        await openLocalDownload(context, ref, job);
      } else {
        await _openCompletedDownload(context, ref, job);
      }
    } finally {
      _openingLocal = false;
    }
  }

  Future<void> _revealLocal(DownloadJob job) async {
    try {
      final asset = await ref
          .read(downloadedEpisodeSourceServiceProvider)
          .completedJob(job.id);
      if (asset == null ||
          await WindowsDesktopBridge.channel.invokeMethod<bool>(
                'revealLocalFile',
                {'path': asset.file.absolute.path},
              ) !=
              true) {
        throw const FormatException();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Could not show this file in File Explorer.'),
            ),
          ),
        );
      }
    }
  }

  Widget _pcDownloadActions(
    DownloadJob job,
    DownloadManagerController controller,
    bool libraryEnabled,
    Widget child,
  ) => DesktopContextMenu(
    actions: [
      if (job.status == DownloadJobStatus.completed) ...[
        DesktopMenuAction(
          'Play',
          Icons.play_arrow_rounded,
          () => unawaited(_playLocal(job, libraryEnabled)),
        ),
        DesktopMenuAction(
          'Show in File Explorer',
          Icons.folder_open_rounded,
          () => unawaited(_revealLocal(job)),
        ),
        if (libraryEnabled)
          DesktopMenuAction(
            'Match / unmatch',
            Icons.link_rounded,
            () => unawaited(_playLocal(job, true)),
          ),
      ],
      if (job.status.canPause)
        DesktopMenuAction(
          'Pause',
          Icons.pause_rounded,
          () => unawaited(controller.pause(job.id)),
        ),
      if (controller.canTransfer(job) &&
          job.status == DownloadJobStatus.paused)
        DesktopMenuAction(
          'Resume',
          Icons.play_arrow_rounded,
          () => unawaited(controller.resume(job.id)),
        ),
      if (controller.canTransfer(job) &&
          job.status == DownloadJobStatus.failed)
        DesktopMenuAction(
          'Retry',
          Icons.replay_rounded,
          () => unawaited(controller.retry(job.id)),
        ),
    ],
    child: child,
  );

  KeyEventResult _moveToContent(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _refreshFocus.requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    // Do not construct the manager (which initializes its persisted queue)
    // until the encrypted master preference has finished loading. Otherwise
    // a disabled installation opened through a deep link can briefly expose
    // and start the Downloads surface using the constructor default.
    if (!preferences.loaded) {
      return const Scaffold(body: SizedBox.shrink());
    }
    if (!preferences.offlineDownloadsEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        GoRouter.maybeOf(context)?.go('/settings/accounts');
      });
      return const Scaffold(body: SizedBox.shrink());
    }
    if (!_initialViewChosen) {
      _debrid = preferences.defaultDownloadsView == DownloadsView.debrid;
      _initialViewChosen = true;
    }
    final state = ref.watch(downloadManagerProvider);
    final libraryEnabled = ref.watch(downloadLibraryEnabledProvider);
    final debrid = libraryEnabled && _debrid;
    final searchController = debrid ? _debridSearch : _localSearch;
    final search = DownloadLibrarySearch(searchController.text);
    final jobs = state.jobs
        .where(
          (job) => search.matches([
            job.seriesTitle,
            job.episodeTitle,
            job.sourceLabel,
            job.providerName,
            job.quality,
            job.audioLabel,
            '${job.episode}',
          ]),
        )
        .toList(growable: false);
    final season = ref.watch(seasonDownloadControllerProvider);
    final hasDownloads = debrid
        ? ref
              .watch(debridDownloadsProvider)
              .when(
                data: (data) => data.entries.any(
                  (entry) => search.matches([
                    entry.item.name,
                    entry.item.service.displayName,
                  ]),
                ),
                loading: () => false,
                error: (_, _) => false,
              )
        : jobs.isNotEmpty;
    void focusFirstDownload() =>
        _focusFirstContent(hasDownloads: hasDownloads, debrid: debrid);
    final controller = ref.read(downloadManagerProvider.notifier);
    Widget refreshButton(BuildContext context, TetoTopLevelLayout layout) =>
        _ManagerButton(
          key: const ValueKey('downloads-refresh'),
          autofocus: true,
          focusNode: _refreshFocus,
          icon: Icons.refresh_rounded,
          label: context.tr('Refresh'),
          onLeftEdge: () {
            if (PlatformCapabilities.windows) {
              _directoryFocus.requestFocus();
            } else if (_helperContentFocus.context != null) {
              _helperContentFocus.requestFocus();
            } else if (_firstContentFocus.context != null) {
              _firstContentFocus.requestFocus();
            } else if (layout.usesPersistentNavigation) {
              layout.focusRail();
            } else {
              _classicNavigationFocus.requestFocus();
            }
          },
          onDownEdge: _searchFocus.requestFocus,
          onPressed: () => _refresh(controller),
        );
    return TetoTopLevelShell(
      preferences: preferences,
      activeDestination: TopNavigationDestination.downloads,
      firstContentFocusNode: _refreshFocus,
      autofocusRail: widget.autofocusNavigation,
      onActiveDestinationPressed: () => _refresh(controller),
      tvContentTopPadding: 20,
      onTvProfileLeft: _refreshFocus.requestFocus,
      onTvProfileDown: _searchFocus.requestFocus,
      builder: (context, layout) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!layout.usesPersistentNavigation)
            Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) => _moveToContent(event),
              child: MainNavigationBar(
                active: MainNavigationDestination.downloads,
                preferences: preferences,
                activeFocusNode: _classicNavigationFocus,
                onActivePressed: () => _refresh(controller),
              ),
            ),
          Expanded(
            child: Padding(
              padding: layout.usesSideNavigation
                  ? EdgeInsets.zero
                  : const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final heading = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            key: const ValueKey('downloads-heading'),
                            context.tr("Downloads"),
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          Text(
                            debrid
                                ? context.tr('Debrid downloads')
                                : '${state.jobs.length} item${state.jobs.length == 1 ? '' : 's'}'
                                      ' • ${_formatBytes(state.storageUsedBytes)} used',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      );
                      final actions = <Widget>[
                        if (PlatformCapabilities.windows) ...[
                          _ManagerButton(
                            key: const ValueKey('downloads-directory'),
                            focusNode: _directoryFocus,
                            icon: Icons.folder_outlined,
                            label: context.tr('Folder'),
                            onLeftEdge: layout.focusRail,
                            onDownEdge: _searchFocus.requestFocus,
                            onPressed: () async {
                              await showDownloadDirectoryDialog(context);
                              if (mounted) _directoryFocus.requestFocus();
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                        refreshButton(context, layout),
                        // The heading shares the fixed header's vertical space;
                        // leave its bell/profile controls unobstructed on TVs.
                        if (layout.usesTvRail) const SizedBox(width: 132),
                      ];
                      if (PlatformCapabilities.windows &&
                          constraints.maxWidth < 600) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            heading,
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 8, children: actions),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: heading),
                          ...actions,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final tabs = Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final tab in [false, true])
                            DownloadLibraryButton(
                              key: ValueKey(
                                tab
                                    ? 'downloads-debrid-tab'
                                    : 'downloads-local-tab',
                              ),
                              focusNode: tab ? _debridTabFocus : _localTabFocus,
                              label: tab ? 'Debrid' : 'Local',
                              icon: tab
                                  ? Icons.cloud_outlined
                                  : Icons.download_done_rounded,
                              selected: debrid == tab,
                              isDefault:
                                  preferences.defaultDownloadsView ==
                                  (tab
                                      ? DownloadsView.debrid
                                      : DownloadsView.local),
                              onLongPress: () => _chooseDefault(tab),
                              onKeyEvent: (_, event) =>
                                  handleTvDirectionalFocusEvent(
                                    event,
                                    TvDirectionalFocusCallbacks(
                                      left: tab
                                          ? _localTabFocus.requestFocus
                                          : layout.usesPersistentNavigation
                                          ? layout.focusRail
                                          : _classicNavigationFocus
                                                .requestFocus,
                                      right: tab
                                          ? _searchFocus.requestFocus
                                          : _debridTabFocus.requestFocus,
                                      up: _refreshFocus.requestFocus,
                                      down: focusFirstDownload,
                                    ),
                                  ),
                              onPressed: () => setState(() => _debrid = tab),
                            ),
                        ],
                      );
                      final field = Row(
                        children: [
                          Expanded(
                            child: TvTextInput(
                              key: const ValueKey('downloads-search'),
                              controller: searchController,
                              focusNode: _searchFocus,
                              labelText: debrid
                                  ? 'Search Debrid downloads'
                                  : 'Search local downloads',
                              hintText: debrid
                                  ? 'Search Debrid downloads'
                                  : 'Search local downloads',
                              variant: TvTextInputVariant.headerSearch,
                              compactHeader: true,
                              maxLength: 120,
                              onExitUp: _refreshFocus.requestFocus,
                              onExitDown: focusFirstDownload,
                              onExitLeft: libraryEnabled
                                  ? _debridTabFocus.requestFocus
                                  : layout.usesPersistentNavigation
                                  ? layout.focusRail
                                  : _classicNavigationFocus.requestFocus,
                            ),
                          ),
                          if (searchController.text.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            DownloadLibraryButton(
                              key: const ValueKey('downloads-clear-search'),
                              label: 'Clear search',
                              icon: Icons.close_rounded,
                              onPressed: () {
                                searchController.clear();
                                _searchFocus.requestFocus();
                              },
                            ),
                          ],
                        ],
                      );
                      if (!libraryEnabled) return field;
                      return constraints.maxWidth < 720
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                tabs,
                                const SizedBox(height: 12),
                                field,
                              ],
                            )
                          : Row(
                              children: [
                                tabs,
                                const SizedBox(width: 20),
                                Expanded(child: field),
                              ],
                            );
                    },
                  ),
                  if (libraryEnabled) ...[
                    const SizedBox(height: 6),
                    Text(
                      context.tr(
                        'Hold Local or Debrid to set the default view.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (!debrid && season.isRunning) ...[
                    _SeasonDownloadBanner(
                      state: season,
                      focusNode: _helperContentFocus,
                      onCancel: () => ref
                          .read(seasonDownloadControllerProvider.notifier)
                          .cancel(),
                      onLeftEdge: layout.usesPersistentNavigation
                          ? layout.focusRail
                          : _classicNavigationFocus.requestFocus,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (!debrid && state.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TetoStatusBanner(
                        tone: TetoStatusTone.error,
                        message: state.errorMessage!,
                      ),
                    ),
                  Expanded(
                    child: debrid
                        ? DebridDownloadsView(
                            searchQuery: searchController.text,
                            onClearSearch: () {
                              searchController.clear();
                              _searchFocus.requestFocus();
                            },
                            firstFocusNode: _firstContentFocus,
                            emptyFocusNode: _helperContentFocus,
                            scrollController: _debridScroll,
                            onLeftEdge: layout.usesPersistentNavigation
                                ? layout.focusRail
                                : _classicNavigationFocus.requestFocus,
                            onUpEdge: _searchFocus.requestFocus,
                          )
                        : state.loading && state.jobs.isEmpty
                        ? const TetoBrowseLoading(title: 'Loading downloads')
                        : state.jobs.isEmpty
                        ? const _EmptyDownloads()
                        : jobs.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  context.tr('No downloads match your search.'),
                                ),
                                const SizedBox(height: 16),
                                DownloadLibraryButton(
                                  label: 'Clear search',
                                  icon: Icons.close_rounded,
                                  focusNode: season.isRunning
                                      ? null
                                      : _helperContentFocus,
                                  onKeyEvent: (_, event) {
                                    if (event.logicalKey !=
                                        LogicalKeyboardKey.arrowUp) {
                                      return KeyEventResult.ignored;
                                    }
                                    if (event is KeyDownEvent ||
                                        event is KeyRepeatEvent) {
                                      _searchFocus.requestFocus();
                                    }
                                    return KeyEventResult.handled;
                                  },
                                  onPressed: () {
                                    searchController.clear();
                                    _searchFocus.requestFocus();
                                  },
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            key: const ValueKey('downloads-list'),
                            controller: _localScroll,
                            padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
                            itemCount: jobs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) => _pcDownloadActions(
                              jobs[index],
                              controller,
                              libraryEnabled,
                              _DownloadJobCard(
                                key: ValueKey(
                                  'local-download:${jobs[index].id}',
                                ),
                                job: jobs[index],
                                controller: controller,
                                firstActionFocusNode: index == 0
                                    ? _firstContentFocus
                                    : null,
                                onLeftEdge: layout.usesPersistentNavigation
                                    ? layout.focusRail
                                    : _classicNavigationFocus.requestFocus,
                                onUpEdge: index == 0
                                    ? _searchFocus.requestFocus
                                    : null,
                                onPlay: () => unawaited(
                                  _playLocal(jobs[index], libraryEnabled),
                                ),
                                onMatch:
                                    libraryEnabled &&
                                        jobs[index].status ==
                                            DownloadJobStatus.completed
                                    ? () => unawaited(
                                        _playLocal(jobs[index], true),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDownloads extends StatelessWidget {
  const _EmptyDownloads();

  @override
  Widget build(BuildContext context) => const TetoBrowseStatus(
    icon: Icons.download_done_rounded,
    title: 'No offline episodes yet',
    message:
        'Long-press a torrent or web source, or choose Download season on a show.',
  );
}

class _SeasonDownloadBanner extends StatelessWidget {
  const _SeasonDownloadBanner({
    required this.state,
    required this.onCancel,
    required this.onLeftEdge,
    this.focusNode,
  });

  final SeasonDownloadState state;
  final VoidCallback onCancel;
  final VoidCallback onLeftEdge;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final processed = state.processed.clamp(0, state.total);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.phase == SeasonDownloadPhase.preparing
                  ? context.tr("Preparing season download…")
                  : context.tr("Downloading season • {value1} of {value2}", {
                      'value1': processed,
                      'value2': state.total,
                    }),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: state.phase == SeasonDownloadPhase.preparing
                  ? null
                  : state.progress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(20),
            ),
            const SizedBox(height: 5),
            Text(
              '${state.queued} saved • ${state.skipped} already added'
              '${state.failed == 0 ? '' : ' • ${state.failed} unavailable'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
        final cancel = _ManagerButton(
          key: const ValueKey('downloads-season-cancel'),
          focusNode: focusNode,
          icon: Icons.cancel_outlined,
          label: context.tr("Cancel season"),
          onLeftEdge: onLeftEdge,
          onPressed: onCancel,
        );
        return Material(
          key: const ValueKey('downloads-season-progress'),
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.video_library_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(child: details),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(alignment: Alignment.centerLeft, child: cancel),
                    ],
                  )
                : Row(
                    children: [
                      Icon(
                        Icons.video_library_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 13),
                      Expanded(child: details),
                      const SizedBox(width: 16),
                      cancel,
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _DownloadJobCard extends StatelessWidget {
  const _DownloadJobCard({
    required this.job,
    required this.controller,
    required this.onPlay,
    required this.onLeftEdge,
    this.firstActionFocusNode,
    this.onMatch,
    this.onUpEdge,
    super.key,
  });

  final DownloadJob job;
  final DownloadManagerController controller;
  final VoidCallback onPlay;
  final VoidCallback onLeftEdge;
  final FocusNode? firstActionFocusNode;
  final VoidCallback? onMatch;
  final VoidCallback? onUpEdge;

  @override
  Widget build(BuildContext context) {
    final progress = job.progress;
    final colorScheme = Theme.of(context).colorScheme;
    final actions = <Widget>[];
    void addAction({
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
    }) {
      actions.add(
        _ManagerButton(
          icon: icon,
          label: label,
          focusNode: actions.isEmpty ? firstActionFocusNode : null,
          onLeftEdge: actions.isEmpty ? onLeftEdge : null,
          onUpEdge: onUpEdge,
          onPressed: onPressed,
        ),
      );
    }

    if (job.status == DownloadJobStatus.completed) {
      addAction(
        icon: Icons.play_arrow_rounded,
        label: 'Play',
        onPressed: onPlay,
      );
      if (onMatch != null) {
        addAction(
          icon: Icons.link_rounded,
          label: 'Match / Unmatch',
          onPressed: onMatch!,
        );
      }
    }
    if (job.status.canPause) {
      addAction(
        icon: Icons.pause_rounded,
        label: 'Pause',
        onPressed: () => unawaited(controller.pause(job.id)),
      );
    }
    if (controller.canTransfer(job) && job.status == DownloadJobStatus.paused) {
      addAction(
        icon: Icons.play_arrow_rounded,
        label: 'Resume',
        onPressed: () => unawaited(controller.resume(job.id)),
      );
    }
    if (controller.canTransfer(job) && job.status == DownloadJobStatus.failed) {
      addAction(
        icon: Icons.replay_rounded,
        label: 'Retry',
        onPressed: () => unawaited(controller.retry(job.id)),
      );
    }
    if (!job.status.isTerminal && job.status != DownloadJobStatus.failed) {
      addAction(
        icon: Icons.cancel_outlined,
        label: 'Cancel',
        onPressed: () => unawaited(controller.cancel(job.id)),
      );
    }
    if (job.status == DownloadJobStatus.completed ||
        job.status == DownloadJobStatus.cancelled ||
        job.status == DownloadJobStatus.unsupported ||
        job.status == DownloadJobStatus.failed) {
      addAction(
        icon: Icons.delete_outline_rounded,
        label: 'Delete',
        onPressed: () => unawaited(controller.delete(job.id)),
      );
    }
    return Material(
      color: colorScheme.surfaceContainerHigh.withValues(alpha: .78),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(_statusIcon(job.status), color: colorScheme.primary),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr("{value1} • Episode {value2}", {
                          'value1': job.seriesTitle,
                          'value2': job.episode,
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          job.providerName ?? job.sourceLabel,
                          if (job.quality?.isNotEmpty == true) job.quality!,
                          if (job.audioLabel?.isNotEmpty == true)
                            job.audioLabel!,
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  context.tr(_statusLabel(job.status)),
                  style: TextStyle(
                    color: _statusColor(context, job.status),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress ?? (job.status.isActive ? null : 0),
              minHeight: 7,
              borderRadius: BorderRadius.circular(20),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _progressLabel(context, job),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (job.speedBytesPerSecond > 0)
                  Text(
                    context.tr("{value1}/s", {
                      'value1': _formatBytes(job.speedBytesPerSecond),
                    }),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            if (job.errorMessage case final message?) ...[
              const SizedBox(height: 9),
              Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colorScheme.error),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: actions),
          ],
        ),
      ),
    );
  }
}

Future<void> _openCompletedDownload(
  BuildContext context,
  WidgetRef ref,
  DownloadJob job,
) async {
  final asset = await ref
      .read(downloadedEpisodeSourceServiceProvider)
      .completedJob(job.id);
  if (!context.mounted) return;
  if (asset == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr("This downloaded episode is missing or incomplete."),
        ),
      ),
    );
    return;
  }

  final episode = EpisodeReference(
    anilistMediaId: job.anilistMediaId,
    malMediaId: job.malMediaId,
    title: job.seriesTitle,
    episode: job.episode,
  );
  final launch = downloadedEpisodePlaybackLaunch(
    asset: asset,
    episode: episode,
  );
  final route = Uri(
    path: '/player',
    queryParameters: {
      'source': launch.stream.uri.toString(),
      'title': launch.stream.displayName,
      'anilistId': '${job.anilistMediaId}',
      if (job.malMediaId != null) 'malId': '${job.malMediaId}',
      'episode': '${job.episode}',
    },
  );
  context.push(route.toString(), extra: launch);
}

class _ManagerButton extends StatelessWidget {
  const _ManagerButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.autofocus = false,
    this.focusNode,
    this.onLeftEdge,
    this.onUpEdge,
    this.onDownEdge,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool autofocus;
  final FocusNode? focusNode;
  final VoidCallback? onLeftEdge;
  final VoidCallback? onUpEdge;
  final VoidCallback? onDownEdge;

  @override
  Widget build(BuildContext context) => TvFocusable(
    autofocus: autofocus,
    focusNode: focusNode,
    onKeyEvent: onLeftEdge == null && onUpEdge == null && onDownEdge == null
        ? null
        : (_, event) {
            final action = switch (event.logicalKey) {
              LogicalKeyboardKey.arrowLeft => onLeftEdge,
              LogicalKeyboardKey.arrowUp => onUpEdge,
              LogicalKeyboardKey.arrowDown => onDownEdge,
              _ => null,
            };
            if (action == null) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent || event is KeyRepeatEvent) {
              action();
            }
            return KeyEventResult.handled;
          },
    onPressed: onPressed,
    focusScale: 1.025,
    borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: TetoBoxStyle.decoration(context.appPalette),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}

IconData _statusIcon(DownloadJobStatus status) => switch (status) {
  DownloadJobStatus.queued => Icons.schedule_rounded,
  DownloadJobStatus.resolving => Icons.manage_search_rounded,
  DownloadJobStatus.downloading => Icons.downloading_rounded,
  DownloadJobStatus.paused => Icons.pause_circle_outline_rounded,
  DownloadJobStatus.completed => Icons.download_done_rounded,
  DownloadJobStatus.failed => Icons.error_outline_rounded,
  DownloadJobStatus.cancelled => Icons.cancel_outlined,
  DownloadJobStatus.unsupported => Icons.block_rounded,
};

String _statusLabel(DownloadJobStatus status) => switch (status) {
  DownloadJobStatus.queued => 'QUEUED',
  DownloadJobStatus.resolving => 'PREPARING',
  DownloadJobStatus.downloading => 'DOWNLOADING',
  DownloadJobStatus.paused => 'PAUSED',
  DownloadJobStatus.completed => 'DOWNLOADED',
  DownloadJobStatus.failed => 'FAILED',
  DownloadJobStatus.cancelled => 'CANCELLED',
  DownloadJobStatus.unsupported => 'UNSUPPORTED',
};

Color _statusColor(BuildContext context, DownloadJobStatus status) {
  final palette = context.appPalette;
  final surface = Theme.of(context).colorScheme.surfaceContainerHigh;
  return switch (status) {
    DownloadJobStatus.completed => TetoStatusTone.success.foreground(
      palette,
      on: surface,
    ),
    DownloadJobStatus.failed || DownloadJobStatus.unsupported =>
      TetoStatusTone.error.foreground(palette, on: surface),
    DownloadJobStatus.cancelled => palette.mutedText,
    _ => TetoStatusTone.info.foreground(palette, on: surface),
  };
}

String _progressLabel(BuildContext context, DownloadJob job) {
  final received = _formatBytes(job.receivedBytes);
  final expected = job.expectedBytes;
  if (expected == null) return received;
  final percent = ((job.progress ?? 0) * 100).toStringAsFixed(0);
  return context.tr('{received} of {total} • {percent}%', {
    'received': received,
    'total': _formatBytes(expected),
    'percent': percent,
  });
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 ? 1 : 2)} ${units[unit]}';
}
