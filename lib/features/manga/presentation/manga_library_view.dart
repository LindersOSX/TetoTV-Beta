import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_shelf.dart';
import 'package:anime_tv/features/manga/presentation/manga_cover_repair_dialog.dart';
import 'package:anime_tv/features/manga/presentation/manga_tracker_reading_shelf.dart';
import 'package:anime_tv/features/manga/domain/manga_tracking_models.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum MangaLibrarySort { title, recentlyRead, recentlyAdded, updates }

String mangaLibraryStatusLabel(MangaLibraryStatus status) => switch (status) {
  MangaLibraryStatus.planToRead => 'Plan to read',
  MangaLibraryStatus.reading => 'Reading',
  MangaLibraryStatus.completed => 'Completed',
  MangaLibraryStatus.onHold => 'On hold',
  MangaLibraryStatus.dropped => 'Dropped',
};

String _entryKey(String source, String entry) => '$source\n$entry';

List<MangaLibraryEntry> filterMangaLibrary({
  required Iterable<MangaLibraryEntry> entries,
  required Iterable<MangaReadingProgress> progress,
  required Iterable<MangaDownloadJob> downloads,
  String query = '',
  String? category,
  MangaLibraryStatus? status,
  bool updatesOnly = false,
  bool downloadedOnly = false,
  MangaLibrarySort sort = MangaLibrarySort.title,
}) {
  final history = {
    for (final p in progress) _entryKey(p.sourceId, p.entryId): p,
  };
  final offline = {
    for (final d in downloads)
      if (d.status == MangaDownloadJobStatus.completed)
        _entryKey(d.sourceId, d.entryId),
  };
  final search = query.trim().toLowerCase();
  final result = entries
      .where(
        (entry) =>
            (search.isEmpty || entry.title.toLowerCase().contains(search)) &&
            (category == null || entry.category == category) &&
            (status == null || entry.status == status) &&
            (!updatesOnly || entry.newChapterCount > 0) &&
            (!downloadedOnly ||
                offline.contains(_entryKey(entry.sourceId, entry.entryId))),
      )
      .toList();
  result.sort((a, b) {
    final byValue = switch (sort) {
      MangaLibrarySort.title => 0,
      MangaLibrarySort.recentlyAdded => b.updatedAt.compareTo(a.updatedAt),
      MangaLibrarySort.updates => b.newChapterCount.compareTo(
        a.newChapterCount,
      ),
      MangaLibrarySort.recentlyRead =>
        (history[_entryKey(b.sourceId, b.entryId)]
                    ?.updatedAt
                    .millisecondsSinceEpoch ??
                0)
            .compareTo(
              history[_entryKey(a.sourceId, a.entryId)]
                      ?.updatedAt
                      .millisecondsSinceEpoch ??
                  0,
            ),
    };
    return byValue != 0
        ? byValue
        : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
  return result;
}

class MangaLibraryView extends ConsumerStatefulWidget {
  const MangaLibraryView({
    required this.state,
    required this.firstFocusNode,
    required this.onBrowse,
    required this.onOpen,
    required this.onContinue,
    required this.onRemove,
    required this.onBackup,
    required this.onCheckUpdates,
    this.onMigrate,
    this.onTracking,
    this.onAcknowledge,
    this.onExitUp,
    this.header,
    this.downloads,
    this.onOpenDownload,
    this.onManageSources,
    this.onOpenTracker,
    this.onExitLeft,
    super.key,
  });
  final MangaHubState state;
  final FocusNode firstFocusNode;
  final VoidCallback onBrowse;
  final ValueChanged<MangaLibraryEntry> onOpen;
  final ValueChanged<MangaLibraryEntry> onContinue;
  final ValueChanged<MangaLibraryEntry> onRemove;
  final ValueChanged<MangaLibraryEntry>? onMigrate;
  final ValueChanged<MangaLibraryEntry>? onTracking;
  final ValueChanged<MangaLibraryEntry>? onAcknowledge;
  final VoidCallback? onExitUp;
  final Widget? header;
  final List<MangaDownloadJob>? downloads;
  final ValueChanged<MangaDownloadJob>? onOpenDownload;
  final VoidCallback? onManageSources;
  final ValueChanged<MangaTrackerReadingItem>? onOpenTracker;
  final VoidCallback? onExitLeft;
  final Future<void> Function() onBackup;
  final Future<String> Function() onCheckUpdates;
  @override
  ConsumerState<MangaLibraryView> createState() => _MangaLibraryViewState();
}

class _MangaLibraryViewState extends ConsumerState<MangaLibraryView> {
  final _query = TextEditingController();
  final _sortFocus = FocusNode(debugLabel: 'manga.library.sort');
  final _categoryFocus = FocusNode(debugLabel: 'manga.library.category');
  final _statusFocus = FocusNode(debugLabel: 'manga.library.status');
  final _updatesFocus = FocusNode(debugLabel: 'manga.library.updates');
  final _downloadedFocus = FocusNode(debugLabel: 'manga.library.downloaded');
  final _filtersFocus = FocusNode(debugLabel: 'manga.library.filters');
  final _toolsFocus = FocusNode(debugLabel: 'manga.library.tools');
  final _doneFocus = FocusNode(debugLabel: 'manga.library.filters.done');
  final _clearFocus = FocusNode(debugLabel: 'manga.library.filters.clear');
  StateSetter? _updateFilterDialog;
  final _retryFocus = FocusNode(debugLabel: 'manga.library.retry');
  final _shelfKeys = <String, GlobalKey<MangaLibraryShelfState>>{};
  final _trackerShelf = GlobalKey<MangaTrackerReadingShelfState>();
  List<String> _visibleShelves = [];
  final _browseFocus = FocusNode(debugLabel: 'manga.library.browse');
  bool _hasVisibleEntries = false;
  bool _hasHistoryError = false;
  MangaLibrarySort _sort = MangaLibrarySort.title;
  String? _category;
  MangaLibraryStatus? _status;
  bool _updatesOnly = false;
  bool _downloadedOnly = false;
  bool _checking = false;
  bool _backingUp = false;
  String? _notice;
  late Future<List<MangaReadingProgress>> _progress;
  List<MangaDownloadJob> get _downloads =>
      widget.downloads ?? widget.state.downloads;
  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  void _loadProgress() {
    final store = ref.read(mangaStoreProvider);
    _progress = ref
        .read(mangaOwnerKeyProvider.future)
        .then((owner) => store.latestProgressForOwner(owner));
  }

  @override
  void didUpdateWidget(MangaLibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.library != widget.state.library) _loadProgress();
  }

  @override
  void dispose() {
    _query.dispose();
    for (final node in [
      _sortFocus,
      _categoryFocus,
      _statusFocus,
      _updatesFocus,
      _downloadedFocus,
      _filtersFocus,
      _toolsFocus,
      _doneFocus,
      _clearFocus,
      _retryFocus,
      _browseFocus,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  List<FocusNode> get _filterFocusNodes => [
    _sortFocus,
    _categoryFocus,
    _statusFocus,
    _updatesFocus,
    _downloadedFocus,
    _clearFocus,
    _doneFocus,
  ];

  FocusNode get _firstFilterFocus =>
      _hasHistoryError ? _retryFocus : _filtersFocus;

  void _focusContent() {
    if (_trackerShelf.currentState?.requestFocus() == true) return;
    if (_hasVisibleEntries && _visibleShelves.isNotEmpty) {
      _shelfKeys[_visibleShelves.first]?.currentState?.requestFocus();
    } else {
      requestTvFocusAndReveal(_browseFocus, towardEnd: true);
    }
  }

  void _moveShelf(String id, int direction) {
    final index = _visibleShelves.indexOf(id);
    final next = index + direction;
    if (next < 0) {
      if (_trackerShelf.currentState?.requestFocus() == true) return;
      _focusLastFilterRow();
    } else if (next < _visibleShelves.length) {
      _shelfKeys[_visibleShelves[next]]?.currentState?.requestFocus();
    }
  }

  Future<void> _manage(MangaLibraryEntry entry, bool canContinue) async {
    final previousFocus = FocusManager.instance.primaryFocus;
    final action = await showTetoDialog<String>(
      context: context,
      builder: (context) => MangaChoiceDialog<String>(
        title: entry.title,
        value: 'chapters',
        markSelection: false,
        choices: {
          if (canContinue) 'continue': context.tr('Continue reading'),
          'chapters': context.tr('Chapters'),
          'organize': context.tr('Organize'),
          'cover': context.tr('Choose cover'),
          if (widget.onMigrate != null) 'source': context.tr('Change source'),
          if (widget.onTracking != null)
            'tracking': context.tr('Manga tracking'),
          if (entry.newChapterCount > 0 && widget.onAcknowledge != null)
            'updates': context.tr('Mark updates seen'),
          'remove': context.tr('Remove'),
        },
      ),
    );
    if (!mounted) return;
    if (previousFocus?.context != null) requestTvFocusAndReveal(previousFocus!);
    switch (action) {
      case 'continue':
        widget.onContinue(entry);
      case 'chapters':
        widget.onOpen(entry);
      case 'organize':
        await _organize(entry);
      case 'cover':
        await showTetoDialog<void>(
          context: context,
          builder: (_) => MangaCoverRepairDialog(
            title: entry.title,
            language: entry.metadata['language'] as String? ?? 'unknown',
            year: entry.metadata['year'] as int?,
          ),
        );
        if (mounted && previousFocus?.context != null) {
          requestTvFocusAndReveal(previousFocus!);
        }
      case 'source':
        widget.onMigrate?.call(entry);
      case 'tracking':
        widget.onTracking?.call(entry);
      case 'updates':
        widget.onAcknowledge?.call(entry);
      case 'remove':
        widget.onRemove(entry);
    }
  }

  Widget _buildShelves(
    List<MangaLibraryEntry> entries,
    List<MangaReadingProgress> history,
    bool canContinue,
  ) {
    final progress = {
      for (final p in history) _entryKey(p.sourceId, p.entryId): p,
    };
    final reading =
        entries
            .where(
              (entry) =>
                  progress.containsKey(
                    _entryKey(entry.sourceId, entry.entryId),
                  ) &&
                  entry.status != MangaLibraryStatus.completed &&
                  entry.status != MangaLibraryStatus.dropped,
            )
            .toList()
          ..sort(
            (a, b) =>
                progress[_entryKey(b.sourceId, b.entryId)]!.updatedAt.compareTo(
                  progress[_entryKey(a.sourceId, a.entryId)]!.updatedAt,
                ),
          );
    final offline = {
      for (final job in _downloads)
        if (job.status == MangaDownloadJobStatus.completed)
          _entryKey(job.sourceId, job.entryId),
    };
    final shelves =
        <({String id, String title, List<MangaLibraryEntry> entries})>[
          if (canContinue && reading.isNotEmpty)
            (id: 'continue', title: 'Continue reading', entries: reading),
          (id: 'library', title: 'My library', entries: entries),
          if (entries.any((entry) => entry.newChapterCount > 0))
            (
              id: 'updates',
              title: 'New chapters',
              entries: entries
                  .where((entry) => entry.newChapterCount > 0)
                  .toList(),
            ),
          if (entries.any(
            (entry) =>
                offline.contains(_entryKey(entry.sourceId, entry.entryId)),
          ))
            (
              id: 'downloaded',
              title: 'Downloaded',
              entries: entries
                  .where(
                    (entry) => offline.contains(
                      _entryKey(entry.sourceId, entry.entryId),
                    ),
                  )
                  .toList(),
            ),
        ];
    _visibleShelves = shelves.map((shelf) => shelf.id).toList();
    final preferences = ref.watch(settingsPreferencesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
          child: Text(
            context.tr(
              'Select a manga to open chapters. Hold OK or press Menu for options.',
            ),
            style: TextStyle(color: context.appPalette.mutedText, fontSize: 12),
          ),
        ),
        for (final shelf in shelves)
          MangaLibraryShelf(
            key: _shelfKeys.putIfAbsent(
              shelf.id,
              () => GlobalKey<MangaLibraryShelfState>(),
            ),
            id: shelf.id,
            title: shelf.title,
            entries: shelf.entries,
            progress: progress,
            preferences: preferences,
            showReadingProgress: shelf.id == 'continue',
            offlineEntryKeys: offline,
            onOpen: shelf.id == 'continue'
                ? widget.onContinue
                : shelf.id == 'downloaded' && widget.onOpenDownload != null
                ? (entry) => _openOffline(
                    entry,
                    progress[_entryKey(entry.sourceId, entry.entryId)],
                  )
                : widget.onOpen,
            onManage: (entry) => unawaited(_manage(entry, canContinue)),
            onUp: () => _moveShelf(shelf.id, -1),
            onDown: () => _moveShelf(shelf.id, 1),
            onLeftEdge:
                widget.onExitLeft ??
                () => requestTvFocusAndReveal(widget.firstFocusNode),
          ),
      ],
    );
  }

  void _openOffline(MangaLibraryEntry entry, MangaReadingProgress? progress) {
    final jobs =
        _downloads
            .where(
              (job) =>
                  job.status == MangaDownloadJobStatus.completed &&
                  job.sourceId == entry.sourceId &&
                  job.entryId == entry.entryId,
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (jobs.isEmpty) return;
    final lastRead = jobs
        .where((job) => job.chapterId == progress?.chapterId)
        .firstOrNull;
    widget.onOpenDownload?.call(lastRead ?? jobs.first);
  }

  Rect? _filterRect(FocusNode node) {
    final render = node.context?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  void _moveFilterFocus(FocusNode current, TraversalDirection direction) {
    final origin = _filterRect(current);
    if (origin == null) return;
    final vertical =
        direction == TraversalDirection.up ||
        direction == TraversalDirection.down;
    final forward =
        direction == TraversalDirection.down ||
        direction == TraversalDirection.right;
    final candidates = <(FocusNode, Rect)>[];
    for (final node in _filterFocusNodes) {
      if (identical(node, current) || !node.canRequestFocus) continue;
      final rect = _filterRect(node);
      if (rect == null) continue;
      final dy = rect.center.dy - origin.center.dy;
      final dx = rect.center.dx - origin.center.dx;
      // Wrap centers controls within a row. Restrict horizontal movement to
      // that row, and vertical movement to the next rendered row, not to the
      // first library entry. This also follows wrapping on smaller screens
      // and when translated text or larger fonts create additional rows.
      if (vertical
          ? (forward ? dy > 4 : dy < -4)
          : dy.abs() <= 4 && (forward ? dx > 4 : dx < -4)) {
        candidates.add((node, rect));
      }
    }
    if (candidates.isNotEmpty) {
      candidates.sort((a, b) {
        final aPrimary = vertical
            ? (a.$2.center.dy - origin.center.dy).abs()
            : (a.$2.center.dx - origin.center.dx).abs();
        final bPrimary = vertical
            ? (b.$2.center.dy - origin.center.dy).abs()
            : (b.$2.center.dx - origin.center.dx).abs();
        if ((aPrimary - bPrimary).abs() > 4) {
          return aPrimary.compareTo(bPrimary);
        }
        return (a.$2.center.dx - origin.center.dx).abs().compareTo(
          (b.$2.center.dx - origin.center.dx).abs(),
        );
      });
      requestTvFocusAndReveal(candidates.first.$1, towardEnd: forward);
    }
  }

  void _focusLastFilterRow() {
    requestTvFocusAndReveal(_filtersFocus);
  }

  KeyEventResult _toolbarKey(FocusNode node, KeyEvent event) =>
      handleTvDirectionalFocusEvent(
        event,
        TvDirectionalFocusCallbacks(
          up: () => requestTvFocusAndReveal(widget.firstFocusNode),
          down: _focusContent,
          left: node == _toolsFocus
              ? () => requestTvFocusAndReveal(_filtersFocus)
              : widget.onExitLeft ??
                    () => requestTvFocusAndReveal(widget.firstFocusNode),
          right: () => requestTvFocusAndReveal(_toolsFocus),
        ),
      );

  void _changeFilter(VoidCallback change) {
    setState(change);
    _updateFilterDialog?.call(() {});
  }

  bool get _filtersActive =>
      _sort != MangaLibrarySort.title ||
      _category != null ||
      _status != null ||
      _updatesOnly ||
      _downloadedOnly;

  Future<void> _showFilters() async {
    final categories =
        widget.state.library
            .map((e) => e.category)
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sortFocus.context != null) {
          requestTvFocusAndReveal(_sortFocus);
        }
      });
      await showTetoDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, update) {
            _updateFilterDialog = update;
            return Dialog(
              key: const ValueKey('manga-library-filters-dialog'),
              backgroundColor: TetoBoxStyle.fill(context.appPalette),
              shape: TetoBoxStyle.shape(context.appPalette),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr('Filter & sort'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 18),
                      _choice<MangaLibrarySort>(
                        context.tr('Sort'),
                        _sort,
                        {
                          for (final value in MangaLibrarySort.values)
                            value: context.tr(switch (value) {
                              MangaLibrarySort.title => 'Title',
                              MangaLibrarySort.recentlyRead => 'Recently read',
                              MangaLibrarySort.recentlyAdded =>
                                'Recently added',
                              MangaLibrarySort.updates => 'New chapters',
                            }),
                        },
                        (value) => _changeFilter(() => _sort = value),
                        focusNode: _sortFocus,
                        icon: Icons.sort_rounded,
                        width: double.infinity,
                      ),
                      const SizedBox(height: 10),
                      _choice<String>(
                        context.tr('Category'),
                        _category ?? '',
                        {
                          '': context.tr('All categories'),
                          for (final category in categories) category: category,
                        },
                        (value) => _changeFilter(
                          () => _category = value.isEmpty ? null : value,
                        ),
                        focusNode: _categoryFocus,
                        icon: Icons.folder_outlined,
                        width: double.infinity,
                      ),
                      const SizedBox(height: 10),
                      _choice<String>(
                        context.tr('Status'),
                        _status?.name ?? '',
                        {
                          '': context.tr('All statuses'),
                          for (final status in MangaLibraryStatus.values)
                            status.name: context.tr(
                              mangaLibraryStatusLabel(status),
                            ),
                        },
                        (value) => _changeFilter(
                          () => _status = value.isEmpty
                              ? null
                              : MangaLibraryStatus.values.byName(value),
                        ),
                        focusNode: _statusFocus,
                        icon: Icons.bookmark_outline_rounded,
                        width: double.infinity,
                      ),
                      const SizedBox(height: 10),
                      MangaLibraryAction(
                        label: context.tr('New chapters'),
                        icon: Icons.auto_awesome_outlined,
                        selected: _updatesOnly,
                        focusNode: _updatesFocus,
                        onKeyEvent: (_, event) =>
                            _filterKey(_updatesFocus, event),
                        onPressed: () =>
                            _changeFilter(() => _updatesOnly = !_updatesOnly),
                      ),
                      const SizedBox(height: 10),
                      MangaLibraryAction(
                        label: context.tr('Downloaded'),
                        icon: Icons.download_done_rounded,
                        selected: _downloadedOnly,
                        focusNode: _downloadedFocus,
                        onKeyEvent: (_, event) =>
                            _filterKey(_downloadedFocus, event),
                        onPressed: () => _changeFilter(
                          () => _downloadedOnly = !_downloadedOnly,
                        ),
                      ),
                      const SizedBox(height: 18),
                      MangaLibraryAction(
                        label: context.tr('Clear filters'),
                        icon: Icons.filter_alt_off_rounded,
                        focusNode: _clearFocus,
                        onKeyEvent: (_, event) =>
                            _filterKey(_clearFocus, event),
                        onPressed: () => _changeFilter(() {
                          _sort = MangaLibrarySort.title;
                          _category = null;
                          _status = null;
                          _updatesOnly = false;
                          _downloadedOnly = false;
                        }),
                      ),
                      const SizedBox(height: 10),
                      MangaLibraryAction(
                        label: context.tr('Done'),
                        icon: Icons.check_rounded,
                        focusNode: _doneFocus,
                        onKeyEvent: (_, event) => _filterKey(_doneFocus, event),
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _updateFilterDialog = null;
      if (mounted) requestTvFocusAndReveal(_filtersFocus);
    }
  }

  Future<void> _showTools() async {
    final action = await showTetoDialog<String>(
      context: context,
      builder: (_) => MangaChoiceDialog<String>(
        title: context.tr('Manga settings'),
        value: 'updates',
        markSelection: false,
        choices: {
          if (!_checking) 'updates': context.tr('Check chapter updates'),
          if (!_backingUp) 'backup': context.tr('Backup & restore'),
          if (widget.onManageSources != null)
            'sources': context.tr('Manage sources'),
        },
      ),
    );
    if (!mounted) return;
    requestTvFocusAndReveal(_toolsFocus);
    switch (action) {
      case 'updates':
        await _check();
      case 'backup':
        await _backup();
      case 'sources':
        widget.onManageSources?.call();
    }
  }

  KeyEventResult _filterKey(FocusNode current, KeyEvent event) {
    return handleTvDirectionalFocusEvent(
      event,
      TvDirectionalFocusCallbacks(
        up: () => _moveFilterFocus(current, TraversalDirection.up),
        down: () => _moveFilterFocus(current, TraversalDirection.down),
        left: () => _moveFilterFocus(current, TraversalDirection.left),
        right: () => _moveFilterFocus(current, TraversalDirection.right),
      ),
    );
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _notice = null;
    });
    try {
      final result = await widget.onCheckUpdates();
      if (mounted) setState(() => _notice = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = context.tr(
            'Chapter updates could not be checked. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _organize(MangaLibraryEntry entry) async {
    final hub = ref.read(mangaHubControllerProvider.notifier);
    final store = ref.read(mangaStoreProvider);
    final category = TextEditingController(text: entry.category);
    var status = entry.status;
    final confirmed = await showTetoDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: TetoBoxStyle.fill(context.appPalette),
          shape: TetoBoxStyle.shape(context.appPalette),
          title: Text(context.tr('Organize manga')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TvTextInput(
                    controller: category,
                    labelText: context.tr('Category'),
                    maxLength: 80,
                  ),
                  const SizedBox(height: 16),
                  MangaLibraryAction(
                    label: context.tr(mangaLibraryStatusLabel(status)),
                    icon: Icons.bookmark_outline_rounded,
                    onPressed: () async {
                      final value = await showTetoDialog<MangaLibraryStatus>(
                        context: context,
                        builder: (_) => MangaChoiceDialog<MangaLibraryStatus>(
                          title: context.tr('Status'),
                          value: status,
                          choices: {
                            for (final value in MangaLibraryStatus.values)
                              value: context.tr(mangaLibraryStatusLabel(value)),
                          },
                        ),
                      );
                      if (value != null && context.mounted) {
                        setDialogState(() => status = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            MangaLibraryAction(
              onPressed: () => Navigator.pop(context, false),
              label: context.tr('Cancel'),
              icon: Icons.close_rounded,
            ),
            MangaLibraryAction(
              onPressed: () => Navigator.pop(context, true),
              label: context.tr('Save'),
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ),
    );
    final categoryValue = category.text.trim();
    // Dialog route descendants may still reference the controller during exit.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    category.dispose();
    if (confirmed != true || !mounted) return;
    try {
      final owner = await hub.ownerKey;
      if (!mounted ||
          !hub.mounted ||
          !identical(ref.read(mangaHubControllerProvider.notifier), hub) ||
          entry.ownerKey != owner) {
        return;
      }
      await store.setLibraryOrganization(
        ownerKey: owner,
        sourceId: entry.sourceId,
        entryId: entry.entryId,
        category: categoryValue,
        status: status,
      );
      if (mounted &&
          hub.mounted &&
          identical(ref.read(mangaHubControllerProvider.notifier), hub)) {
        await hub.initialize();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = context.tr(
            'Your library changes could not be saved. Try again.',
          ),
        );
      }
    }
  }

  Future<void> _backup() async {
    if (_backingUp) return;
    setState(() {
      _backingUp = true;
      _notice = null;
    });
    try {
      await widget.onBackup();
      if (mounted) setState(_loadProgress);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = context.tr(
            'Backup & restore could not be opened. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<MangaReadingProgress>>(
    future: _progress,
    builder: (context, snapshot) {
      final history = snapshot.connectionState == ConnectionState.done
          ? snapshot.data ?? const <MangaReadingProgress>[]
          : const <MangaReadingProgress>[];
      final entries = filterMangaLibrary(
        entries: widget.state.library,
        progress: history,
        downloads: _downloads,
        query: _query.text,
        category: _category,
        status: _status,
        updatesOnly: _updatesOnly,
        downloadedOnly: _downloadedOnly,
        sort: _sort,
      );
      _hasVisibleEntries = entries.isNotEmpty;
      _hasHistoryError = snapshot.hasError;
      final search = TvTextInput(
        controller: _query,
        focusNode: widget.firstFocusNode,
        labelText: context.tr('Search library'),
        maxLength: 160,
        onExitDown: () =>
            requestTvFocusAndReveal(_firstFilterFocus, towardEnd: true),
        onExitRight: () => requestTvFocusAndReveal(_filtersFocus),
        onExitLeft: widget.onExitLeft,
        onExitUp: widget.onExitUp,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => setState(() {}),
      );
      final filters = MangaLibraryAction(
        key: const ValueKey('manga-library-filters'),
        label: context.tr('Filter & sort'),
        icon: Icons.tune_rounded,
        selected: _filtersActive ? true : null,
        focusNode: _filtersFocus,
        onKeyEvent: (_, event) => _toolbarKey(_filtersFocus, event),
        onPressed: _showFilters,
      );
      final tools = MangaLibraryAction(
        key: const ValueKey('manga-library-tools'),
        label: context.tr('Manga settings'),
        icon: Icons.more_horiz_rounded,
        focusNode: _toolsFocus,
        onKeyEvent: (_, event) => _toolbarKey(_toolsFocus, event),
        onPressed: _showTools,
      );
      return CustomScrollView(
        key: const ValueKey('manga-library-list'),
        slivers: [
          if (widget.header != null) SliverToBoxAdapter(child: widget.header),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) =>
                        constraints.maxWidth >= 900
                        ? Row(
                            children: [
                              Expanded(child: search),
                              const SizedBox(width: 12),
                              filters,
                              const SizedBox(width: 10),
                              tools,
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              search,
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [filters, tools],
                              ),
                            ],
                          ),
                  ),
                  if (snapshot.hasError) ...[
                    const SizedBox(height: 12),
                    Text(
                      context.tr(
                        'Reading history could not be loaded. Retry before continuing.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    MangaLibraryAction(
                      label: context.tr('Retry history'),
                      focusNode: _retryFocus,
                      icon: Icons.refresh_rounded,
                      onKeyEvent: (_, event) => _toolbarKey(_retryFocus, event),
                      onPressed: () {
                        setState(_loadProgress);
                        requestTvFocusAndReveal(_filtersFocus);
                      },
                    ),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: 12),
                    Semantics(liveRegion: true, child: Text(_notice!)),
                  ],
                ],
              ),
            ),
          ),
          if (widget.onOpenTracker != null &&
              !_filtersActive &&
              _query.text.trim().isEmpty)
            SliverToBoxAdapter(
              child: MangaTrackerReadingShelf(
                key: _trackerShelf,
                onOpen: widget.onOpenTracker!,
                onUp: _focusLastFilterRow,
                onDown: () {
                  if (_visibleShelves.isNotEmpty) {
                    _shelfKeys[_visibleShelves.first]?.currentState
                        ?.requestFocus();
                  } else {
                    requestTvFocusAndReveal(_browseFocus, towardEnd: true);
                  }
                },
                onLeft:
                    widget.onExitLeft ??
                    () => requestTvFocusAndReveal(widget.firstFocusNode),
              ),
            ),
          if (widget.state.isLoading && entries.isEmpty)
            const SliverToBoxAdapter(child: TetoBrowseLoading())
          else if (entries.isEmpty)
            SliverToBoxAdapter(
              child: TetoBrowseStatus(
                icon: Icons.auto_stories_rounded,
                title: widget.state.library.isEmpty
                    ? 'Your manga library is empty'
                    : 'No manga matches these filters',
                message: widget.state.library.isEmpty
                    ? 'Find your next read'
                    : '',
                actions: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (_filtersActive)
                      MangaLibraryAction(
                        label: context.tr('Clear filters'),
                        icon: Icons.filter_alt_off_rounded,
                        onPressed: () => _changeFilter(() {
                          _query.clear();
                          _sort = MangaLibrarySort.title;
                          _category = null;
                          _status = null;
                          _updatesOnly = false;
                          _downloadedOnly = false;
                        }),
                      ),
                    MangaLibraryAction(
                      label: context.tr('Browse manga'),
                      focusNode: _browseFocus,
                      icon: Icons.explore_outlined,
                      onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                        event,
                        TvDirectionalFocusCallbacks(up: _focusLastFilterRow),
                      ),
                      onPressed: widget.onBrowse,
                    ),
                  ],
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: _buildShelves(
                entries,
                history,
                !snapshot.hasError &&
                    snapshot.connectionState == ConnectionState.done,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      );
    },
  );
  Widget _choice<T>(
    String label,
    T value,
    Map<T, String> choices,
    ValueChanged<T> onChanged, {
    required FocusNode focusNode,
    required IconData icon,
    required double width,
  }) => SizedBox(
    width: width,
    child: Semantics(
      label: label,
      value: choices[value] ?? choices.values.first,
      child: TvFocusable(
        key: ValueKey('${focusNode.debugLabel}.control'),
        focusNode: focusNode,
        focusScale: 1,
        onKeyEvent: (_, event) => _filterKey(focusNode, event),
        onPressed: () async {
          final next = await showTetoDialog<T>(
            context: context,
            builder: (_) => MangaChoiceDialog<T>(
              title: label,
              value: choices.containsKey(value) ? value : choices.keys.first,
              choices: choices,
            ),
          );
          if (!mounted) return;
          if (next != null) onChanged(next);
          requestTvFocusAndReveal(focusNode);
        },
        child: Tooltip(
          message: choices[value] ?? choices.values.first,
          child: _MangaLibraryControlSurface(
            label: choices[value] ?? choices.values.first,
            caption: label,
            icon: icon,
            chevron: true,
          ),
        ),
      ),
    ),
  );
}

class MangaLibraryAction extends StatelessWidget {
  const MangaLibraryAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    this.onKeyEvent,
    this.selected,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  /// Null is an ordinary action; a bool exposes an independent toggle state.
  final bool? selected;
  @override
  Widget build(BuildContext context) => TvFocusable(
    focusNode: focusNode,
    onKeyEvent: onKeyEvent,
    onFocusChanged: (focused) {
      if (focused) {
        unawaited(
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 120),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    },
    focusScale: 1,
    enabled: onPressed != null,
    onPressed: onPressed ?? () {},
    child: Semantics(
      toggled: selected,
      child: _MangaLibraryControlSurface(
        label: label,
        icon: icon,
        enabled: onPressed != null,
        selected: selected,
      ),
    ),
  );
}

class _MangaLibraryControlSurface extends StatelessWidget {
  const _MangaLibraryControlSurface({
    required this.label,
    required this.icon,
    this.caption,
    this.selected,
    this.chevron = false,
    this.enabled = true,
  });
  final String label;
  final String? caption;
  final IconData icon;
  final bool? selected;
  final bool chevron;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final active = selected == true;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration:
          TetoBoxStyle.decoration(
            palette,
            color: active ? palette.accent.withValues(alpha: .14) : null,
          ).copyWith(
            border: active
                ? Border.all(color: palette.accent.withValues(alpha: .5))
                : null,
          ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 20,
            color: enabled ? palette.accentBright : palette.mutedText,
          ),
          const SizedBox(width: 10),
          Flexible(
            fit: chevron ? FlexFit.tight : FlexFit.loose,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (caption != null)
                  Text(
                    caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      color: palette.mutedText,
                    ),
                  ),
                Text(
                  label,
                  maxLines: caption == null ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: enabled ? palette.primaryText : palette.mutedText,
                  ),
                ),
              ],
            ),
          ),
          if (chevron || selected != null) ...[
            const SizedBox(width: 10),
            Icon(
              chevron
                  ? Icons.expand_more_rounded
                  : active
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: active ? palette.accentBright : palette.mutedText,
            ),
          ],
        ],
      ),
    );
  }
}

class MangaChoiceDialog<T> extends StatefulWidget {
  const MangaChoiceDialog({
    super.key,
    required this.title,
    required this.value,
    required this.choices,
    this.markSelection = true,
  });
  final String title;
  final T value;
  final Map<T, String> choices;
  final bool markSelection;
  @override
  State<MangaChoiceDialog<T>> createState() =>
      _MangaLibraryChoiceDialogState<T>();
}

class _MangaLibraryChoiceDialogState<T> extends State<MangaChoiceDialog<T>> {
  late final _entries = widget.choices.entries.toList();
  late final _selected = _entries
      .indexWhere((entry) => entry.key == widget.value)
      .clamp(0, _entries.length - 1);
  late final _nodes = List.generate(
    _entries.length,
    (index) => FocusNode(debugLabel: 'manga.library.choice.$index'),
  );
  final _close = FocusNode(debugLabel: 'manga.library.choice.close');
  final _scroll = ScrollController();
  double _rowHeight = 64;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus(_selected));
  }

  void _focus(int index) {
    if (!mounted || index < 0 || index >= _nodes.length) return;
    if (_nodes[index].context == null && _scroll.hasClients) {
      _scroll.jumpTo(
        (index * _rowHeight).clamp(0, _scroll.position.maxScrollExtent),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) requestTvFocusAndReveal(_nodes[index], towardEnd: true);
      });
    } else {
      requestTvFocusAndReveal(_nodes[index], towardEnd: true);
    }
  }

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    _close.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    _rowHeight = 64 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    return Dialog(
      key: const ValueKey('manga-library-choice-dialog'),
      backgroundColor: TetoBoxStyle.fill(palette),
      shape: TetoBoxStyle.shape(palette),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: SizedBox(
        width: 520,
        height: (_entries.length * _rowHeight + 112).clamp(
          220,
          (MediaQuery.sizeOf(context).height * .76).clamp(220, 580),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  TvFocusable(
                    focusNode: _close,
                    onPressed: () => Navigator.pop(context),
                    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                      event,
                      TvDirectionalFocusCallbacks(
                        down: () => _focus(_selected),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        Icons.close_rounded,
                        semanticLabel: context.tr('Close'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(3),
                  itemExtent: _rowHeight,
                  itemCount: _entries.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      selected: widget.markSelection
                          ? _entries[index].key == widget.value
                          : null,
                      child: TvFocusable(
                        focusNode: _nodes[index],
                        focusScale: 1,
                        onPressed: () =>
                            Navigator.pop(context, _entries[index].key),
                        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                          event,
                          TvDirectionalFocusCallbacks(
                            up: index == 0
                                ? _close.requestFocus
                                : () => _focus(index - 1),
                            down: () => _focus(index + 1),
                            left: () {},
                            right: () {},
                          ),
                        ),
                        child: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: TetoBoxStyle.decoration(
                            palette,
                            color:
                                widget.markSelection &&
                                    _entries[index].key == widget.value
                                ? palette.accent.withValues(alpha: .14)
                                : null,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Tooltip(
                                  message: _entries[index].value,
                                  child: Text(
                                    _entries[index].value,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              if (widget.markSelection &&
                                  _entries[index].key == widget.value) ...[
                                const SizedBox(width: 12),
                                Icon(
                                  Icons.check_rounded,
                                  color: palette.accentBright,
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
