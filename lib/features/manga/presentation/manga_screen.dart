import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/manga/application/manga_acquisition_controller.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_continue_policy.dart';
import 'package:anime_tv/features/manga/application/manga_offline_summary.dart';
import 'package:anime_tv/features/manga/application/manga_tracking_controller.dart';
import 'package:anime_tv/features/manga/application/manga_reading_shelf_provider.dart';
import 'package:anime_tv/features/manga/application/manga_tracker_resume_policy.dart';
import 'package:anime_tv/features/manga/data/manga_acquisition_service.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_library_service.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_search_group.dart';
import 'package:anime_tv/features/manga/domain/manga_source_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:anime_tv/features/manga/presentation/manga_poster_grid.dart';
import 'package:anime_tv/features/manga/presentation/manga_poster_caption.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_screen.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_view.dart';
import 'package:anime_tv/features/manga/presentation/manga_tracking_dialog.dart';
import 'package:anime_tv/features/manga/presentation/manga_backup_dialog.dart';
import 'package:anime_tv/features/manga/presentation/manga_chapter_sheet.dart';
import 'package:anime_tv/features/manga/presentation/manga_details_header.dart';
import 'package:anime_tv/features/manga/presentation/manga_source_picker.dart';
import 'package:anime_tv/features/manga/presentation/manga_cover_repair_dialog.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum MangaHubSection { library, browse, downloads }

/// One user action keeps its original controllers and source across every
/// asynchronous hop. Global local downloads remain shareable; adoption binds
/// them to the profile that clicked, never the profile active when I/O finishes.
class _MangaActionBinding {
  _MangaActionBinding({
    required this.hub,
    required this.extension,
    required this.downloads,
    required this.store,
    required this.isCurrent,
  });
  final MangaHubController hub;
  final MangaExtensionController extension;
  final MangaAcquisitionController downloads;
  final MangaStore store;
  final bool Function() isCurrent;
  void check() {
    if (!isCurrent()) {
      throw StateError('Profile changed. Close and reopen this manga.');
    }
  }

  Future<void> checkEntry(MangaLibraryEntry entry) async {
    check();
    final owner = await hub.ownerKey;
    check();
    if (entry.ownerKey != owner) {
      throw StateError('This manga belongs to another profile.');
    }
  }
}

extension on MangaHubSection {
  String get label => switch (this) {
    MangaHubSection.library => 'Library',
    MangaHubSection.browse => 'Browse',
    MangaHubSection.downloads => 'Downloads',
  };

  IconData get icon => switch (this) {
    MangaHubSection.library => Icons.local_library_rounded,
    MangaHubSection.browse => Icons.explore_rounded,
    MangaHubSection.downloads => Icons.download_done_rounded,
  };
}

class MangaScreen extends ConsumerStatefulWidget {
  const MangaScreen({this.autofocusNavigation = false, super.key});

  final bool autofocusNavigation;

  @override
  ConsumerState<MangaScreen> createState() => _MangaScreenState();
}

class _MangaScreenState extends ConsumerState<MangaScreen> {
  late TetoLocalizations _ui;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ui = TetoLocalizations.of(context);
  }

  final _queryController = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'manga.search');
  final _refreshFocus = FocusNode(debugLabel: 'manga.refresh');
  final _fallbackContentFocus = FocusNode(debugLabel: 'manga.content.first');
  final _browseResultFocus = FocusNode(debugLabel: 'manga.browse.first-result');
  final _browseResultsScroll = ScrollController();
  final _classicNavigationFocus = FocusNode(debugLabel: 'manga.navigation');
  final _sectionFocus = <MangaHubSection, FocusNode>{
    for (final section in MangaHubSection.values)
      section: FocusNode(debugLabel: 'manga.section.${section.name}'),
  };
  MangaHubSection _section = MangaHubSection.library;
  bool _searchEditing = false;

  MangaHubController get _controller =>
      ref.read(mangaHubControllerProvider.notifier);

  _MangaActionBinding _bindAction({bool catalog = false}) {
    final hub = _controller;
    final extension = ref.read(mangaExtensionControllerProvider.notifier);
    final source = hub.snapshot.selectedSource;
    return _MangaActionBinding(
      hub: hub,
      extension: extension,
      downloads: ref.read(mangaAcquisitionControllerProvider.notifier),
      store: ref.read(mangaStoreProvider),
      isCurrent: () =>
          mounted &&
          hub.mounted &&
          extension.mounted &&
          identical(_controller, hub) &&
          identical(
            ref.read(mangaExtensionControllerProvider.notifier),
            extension,
          ) &&
          (!catalog ||
              (hub.snapshot.selectedSource?.id == source?.id &&
                  hub.snapshot.selectedSource?.uri == source?.uri)),
    );
  }

  Future<void> _openBoundReader(
    _MangaActionBinding binding,
    MangaReaderRequest request,
  ) async {
    binding.check();
    final returnFocus = FocusManager.instance.primaryFocus;
    final resumed = await binding.hub.applySavedProgress(request);
    binding.check();
    if (!mounted) return;
    await context.push<void>(MangaReaderScreen.routePath, extra: resumed);
    if (binding.isCurrent()) {
      await binding.hub.initialize();
      if (binding.isCurrent()) ref.invalidate(mangaReadingShelfProvider);
    }
    if (binding.isCurrent() && returnFocus?.context != null) {
      requestTvFocusAndReveal(returnFocus!);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!widget.autofocusNavigation && ref.read(isTelevisionProvider)) {
        requestTvFocusAndReveal(_sectionFocus[MangaHubSection.library]!);
      }
      unawaited(_controller.initialize());
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    _searchFocus.dispose();
    _refreshFocus.dispose();
    _fallbackContentFocus.dispose();
    _browseResultFocus.dispose();
    _browseResultsScroll.dispose();
    _classicNavigationFocus.dispose();
    for (final node in _sectionFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _setSection(MangaHubSection value) {
    if (_section == value) return;
    setState(() => _section = value);
    if (value != MangaHubSection.browse) {
      _queryController.clear();
      _controller.setQuery('');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_ui.text(message)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _refresh() {
    final state = ref.read(mangaHubControllerProvider);
    if (_section == MangaHubSection.downloads) {
      unawaited(
        ref.read(mangaAcquisitionControllerProvider.notifier).refresh(),
      );
    }
    final extensions = ref.read(mangaExtensionControllerProvider);
    if (_section == MangaHubSection.browse && extensions.query.isNotEmpty) {
      _searchMangaExtensions(extensions.query);
      return;
    }
    if (_section == MangaHubSection.browse && state.selectedSource != null) {
      unawaited(_controller.refresh());
    } else {
      unawaited(_controller.initialize());
    }
  }

  void _searchMangaExtensions(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    unawaited(
      ref.read(mangaExtensionControllerProvider.notifier).search(query),
    );
  }

  void _selectMangaSearchSource(String? id) {
    final controller = ref.read(mangaExtensionControllerProvider.notifier);
    final current = ref.read(mangaExtensionControllerProvider);
    if (current.selectedProviderId == id) return;
    final query = current.query;
    controller.selectProvider(id);
    if (query.isNotEmpty) _searchMangaExtensions(query);
  }

  KeyEventResult _handleHeaderKey(KeyEvent event, TetoTopLevelLayout layout) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_searchFocus.hasFocus && _searchEditing) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
        (_searchFocus.hasFocus ||
            _sectionFocus[MangaHubSection.library]!.hasFocus)) {
      layout.focusRail();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
        _searchFocus.hasFocus) {
      _sectionFocus[_section]!.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildHeader(
    MangaHubState state,
    MangaExtensionState extensions,
    TetoTopLevelLayout layout,
  ) => Column(
    key: const ValueKey('manga-scrolling-header'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _MangaHeader(
        state: state,
        queryController: _queryController,
        searchFocus: _searchFocus,
        refreshFocus: _refreshFocus,
        searchVisible: _section == MangaHubSection.browse,
        onSearchEditingChanged: (value) => _searchEditing = value,
        onSearchChanged: _controller.setQuery,
        onSearchSubmitted: _searchMangaExtensions,
        onRefresh: state.isLoading ? null : _refresh,
        onExitLeft: layout.usesPersistentNavigation
            ? layout.focusRail
            : _classicNavigationFocus.requestFocus,
        onExitDown: () => requestTvFocusAndReveal(_sectionFocus[_section]!),
      ),
      const SizedBox(height: 12),
      _MangaSectionBar(
        selected: _section,
        focusNodes: _sectionFocus,
        onSelected: _setSection,
        onExitDown: () {
          if (_section == MangaHubSection.browse &&
              extensions.enabledSources.isEmpty &&
              state.sources.isEmpty &&
              state.selectedFeed == null) {
            requestTvFocusAndReveal(_searchFocus);
            return;
          }
          requestTvFocusAndReveal(_fallbackContentFocus);
        },
        onExitUp: () => requestTvFocusAndReveal(
          _section == MangaHubSection.browse ? _searchFocus : _refreshFocus,
        ),
        onExitLeft: layout.usesPersistentNavigation
            ? layout.focusRail
            : _classicNavigationFocus.requestFocus,
      ),
      const SizedBox(height: 14),
      if (state.isLoading)
        LinearProgressIndicator(
          key: const ValueKey('manga-loading'),
          minHeight: 2,
          color: context.appPalette.accentBright,
        )
      else
        const SizedBox(height: 2),
      const SizedBox(height: 8),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(settingsPreferencesProvider);
    final state = ref.watch(mangaHubControllerProvider);
    final extensions = ref.watch(mangaExtensionControllerProvider);
    final acquisitions = ref.watch(mangaAcquisitionControllerProvider);
    ref.listen<MangaHubState>(mangaHubControllerProvider, (previous, next) {
      final error = next.error;
      if (error != null && error != previous?.error) _showMessage(error);
    });
    ref.listen<MangaAcquisitionState>(mangaAcquisitionControllerProvider, (
      previous,
      next,
    ) {
      final error = next.error;
      if (error != null && error != previous?.error) _showMessage(error);
    });
    ref.listen<MangaExtensionState>(mangaExtensionControllerProvider, (
      previous,
      next,
    ) {
      final error = next.error;
      if (error != null && error != previous?.error) _showMessage(error);
    });

    return TetoTopLevelShell(
      preferences: preferences,
      activeDestination: TopNavigationDestination.manga,
      firstContentFocusNode: _sectionFocus[_section]!,
      fallbackContentFocusNode: _fallbackContentFocus,
      autofocusRail: widget.autofocusNavigation,
      onActiveDestinationPressed: () {
        _refresh();
        requestTvFocusAndReveal(_sectionFocus[_section]!);
      },
      builder: (context, layout) => Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _handleHeaderKey(event, layout),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!layout.usesPersistentNavigation)
              MainNavigationBar(
                active: MainNavigationDestination.manga,
                preferences: preferences,
                activeFocusNode: _classicNavigationFocus,
                onActivePressed: _refresh,
              ),
            Expanded(
              child: Padding(
                padding: layout.usesSideNavigation
                    ? EdgeInsets.zero
                    : const EdgeInsets.fromLTRB(18, 12, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: switch (_section) {
                        MangaHubSection.library => MangaLibraryView(
                          onOpenTracker: _openTrackerReading,
                          key: const ValueKey('manga-library'),
                          state: state,
                          header: _buildHeader(state, extensions, layout),
                          downloads: acquisitions.isInitializing
                              ? state.downloads
                              : acquisitions.jobs,
                          onOpenDownload: _openDownload,
                          onManageSources: () =>
                              context.push('/settings/marketplace'),
                          onExitLeft: layout.usesPersistentNavigation
                              ? layout.focusRail
                              : _classicNavigationFocus.requestFocus,
                          firstFocusNode: _fallbackContentFocus,
                          onExitUp: () => requestTvFocusAndReveal(
                            _sectionFocus[MangaHubSection.library]!,
                          ),
                          onBrowse: () => _setSection(MangaHubSection.browse),
                          onOpen: _openLibraryEntry,
                          onRemove: _removeLibraryEntry,
                          onContinue: _continueLibraryEntry,
                          onMigrate: _migrateLibraryEntry,
                          onTracking: _trackLibraryEntry,
                          onAcknowledge: _acknowledgeUpdates,
                          onCheckUpdates: _checkLibraryUpdates,
                          onBackup: () async {
                            if (await showMangaBackupDialog(context, ref) &&
                                mounted) {
                              await _controller.initialize();
                            }
                          },
                        ),
                        MangaHubSection.browse => _MangaBrowseView(
                          key: const ValueKey('manga-browse'),
                          header: _buildHeader(state, extensions, layout),
                          state: state,
                          extensions: extensions,
                          firstFocusNode: _fallbackContentFocus,
                          resultFocusNode: _browseResultFocus,
                          resultScrollController: _browseResultsScroll,
                          onExitUp: () => requestTvFocusAndReveal(
                            _sectionFocus[MangaHubSection.browse]!,
                          ),
                          onExitLeft: layout.usesPersistentNavigation
                              ? layout.focusRail
                              : _classicNavigationFocus.requestFocus,
                          onSelectSource: (source) =>
                              unawaited(_controller.selectSource(source.id)),
                          onBack: _controller.back,
                          onNavigate: (link) =>
                              unawaited(_controller.navigate(link)),
                          onOpenPublication: _showPublication,
                          onManagePublication: _showPublicationMenu,
                          onSelectExtensionProvider: _selectMangaSearchSource,
                          onOpenExtensionTitle: _showExtensionTitle,
                          onManageExtensionTitle: _showExtensionMenu,
                        ),
                        MangaHubSection.downloads => _MangaDownloadsView(
                          key: const ValueKey('manga-downloads'),
                          header: _buildHeader(state, extensions, layout),
                          state: acquisitions,
                          firstFocusNode: _fallbackContentFocus,
                          onBrowse: () => _setSection(MangaHubSection.browse),
                          onOpen: _openDownload,
                          onCancel: _cancelDownload,
                          onPause: _pauseDownload,
                          onRetry: _retryDownload,
                          onDelete: _deleteDownload,
                        ),
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeLibraryEntry(MangaLibraryEntry entry) async {
    if (!await _confirm(
      title: _ui.text('Remove from library?'),
      message: _ui.text(
        'Downloaded chapters and reading history will be kept.',
      ),
      action: 'Remove',
    )) {
      return;
    }
    final extensionController = ref.read(
      mangaExtensionControllerProvider.notifier,
    );
    if (extensionController.isExtensionLibraryEntry(entry)) {
      try {
        await extensionController.removeLibraryEntry(entry);
        await _controller.initialize();
        _showMessage(_ui.text("Removed from your manga library."));
      } catch (error) {
        _showMessage(
          error is StateError
              ? error.message
              : _ui.text("TetoTV could not remove that extension title."),
        );
      }
      return;
    }
    if (await _controller.removeLibraryEntry(entry)) {
      _showMessage(_ui.text("Removed from your manga library."));
    }
  }

  Future<void> _openLibraryEntry(MangaLibraryEntry entry) async {
    final binding = _bindAction(catalog: true);
    try {
      await binding.checkEntry(entry);
      if (binding.extension.isExtensionLibraryEntry(entry)) {
        final title = await binding.extension.openLibraryEntry(entry);
        binding.check();
        if (title != null) await _showExtensionTitle(title, action: binding);
        return;
      }
      final publication = await binding.hub.openLibraryEntry(entry);
      // Catalog opening intentionally selects the saved catalog. Bind again
      // only after checking that the owning controllers are still current.
      if (!mounted ||
          !binding.hub.mounted ||
          !binding.extension.mounted ||
          !identical(_controller, binding.hub) ||
          !identical(
            ref.read(mangaExtensionControllerProvider.notifier),
            binding.extension,
          )) {
        return;
      }
      if (publication == null) {
        if (binding.hub.snapshot.error case final message?) {
          _showMessage(message);
        }
        return;
      }
      await _showPublication(publication);
    } catch (_) {
      if (mounted) {
        _showMessage(_ui.text('TetoTV could not reopen that extension title.'));
      }
    }
  }

  Future<String> _checkLibraryUpdates() async {
    final result = await ref
        .read(mangaExtensionControllerProvider.notifier)
        .checkLibraryUpdates();
    if (mounted) await _controller.initialize();
    return _ui.text(
      'Checked {checked} titles • {new} new chapters • {failed} unavailable • {remaining} left to check',
      {
        'checked': result.checked,
        'new': result.newChapters,
        'failed': result.failed,
        'remaining': result.remaining,
      },
    );
  }

  Future<void> _trackLibraryEntry(MangaLibraryEntry entry) async {
    final binding = _bindAction();
    try {
      await binding.checkEntry(entry);
      binding.check();
      if (!mounted) return;
      await showMangaTrackingDialog(
        context,
        ref,
        ownerKey: entry.ownerKey,
        sourceId: entry.sourceId,
        publicationId: entry.entryId,
        title: entry.title,
      );
    } catch (_) {}
  }

  Future<void> _acknowledgeUpdates(MangaLibraryEntry entry) async {
    final binding = _bindAction();
    try {
      await binding.checkEntry(entry);
      await binding.store.acknowledgeChapterUpdates(
        ownerKey: entry.ownerKey,
        sourceId: entry.sourceId,
        entryId: entry.entryId,
      );
      if (binding.isCurrent()) {
        await binding.hub.initialize();
        _showMessage(_ui.text('Chapter updates marked as seen.'));
      }
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(
          _ui.text('Chapter updates could not be marked as seen. Try again.'),
        );
      }
    }
  }

  Future<void> _migrateLibraryEntry(MangaLibraryEntry source) async {
    final extension = ref.read(mangaExtensionControllerProvider.notifier);
    final alternatives = ref
        .read(mangaHubControllerProvider)
        .library
        .where(
          (e) =>
              e.ownerKey == source.ownerKey &&
              extension.isExtensionLibraryEntry(e) &&
              (e.sourceId != source.sourceId || e.entryId != source.entryId),
        )
        .toList();
    if (alternatives.isEmpty) {
      _showMessage(
        _ui.text(
          'Add this manga from your new Seanime source to the library first, then choose Change source.',
        ),
      );
      return;
    }
    final target = await showTetoDialog<MangaLibraryEntry>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Choose the new source edition')),
        content: SizedBox(
          width: 620,
          height: 360,
          child: ListView.separated(
            itemCount: alternatives.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) => ListTile(
              title: Text(alternatives[index].title),
              subtitle: Text(
                alternatives[index].metadata['providerName'] as String? ?? '',
              ),
              onTap: () => Navigator.pop(context, alternatives[index]),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel')),
          ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    try {
      final title = await extension.openLibraryEntry(target);
      if (title == null) return;
      await extension.chapters(title);
      final store = ref.read(mangaStoreProvider);
      final snapshots = await store.chapterSnapshots(
        ownerKey: source.ownerKey,
        sourceId: target.sourceId,
        entryId: target.entryId,
        includeUnavailable: false,
      );
      final service = MangaLibraryService(store);
      final plan = await service.previewSourceMigration(
        source: source,
        target: target,
        targetChapters: snapshots,
      );
      if (!mounted) return;
      final confirmed = await _confirm(
        title: _ui.text('Copy reading history?'),
        message: _ui.text(
          'Copy {matched} matched chapters to {title} on {source}. {unmatched} chapters could not be matched. Check that these are the same edition and chapter numbering. Your original manga, history and downloads will stay untouched.',
          {
            'matched': plan.chapterMatches.length,
            'title': target.title,
            'source': title.providerName,
            'unmatched': plan.unmatchedChapterIds.length,
          },
        ),
        action: 'Copy history',
      );
      if (!confirmed || !mounted) return;
      if (await ref.read(mangaOwnerKeyProvider.future) != source.ownerKey) {
        return;
      }
      await service.confirmSourceMigration(plan, confirmed: true);
      if (mounted) await _controller.initialize();
      _showMessage(
        _ui.text(
          'Reading history copied. Your original source is still in the library.',
        ),
      );
    } catch (_) {
      _showMessage(
        _ui.text(
          'Source migration could not be completed. Your original library is unchanged.',
        ),
      );
    }
  }

  Future<void> _continueLibraryEntry(MangaLibraryEntry entry) async {
    final binding = _bindAction();
    try {
      await binding.checkEntry(entry);
      if (!binding.extension.isExtensionLibraryEntry(entry)) {
        return _openLibraryEntry(entry);
      }
      final owner = entry.ownerKey;
      final history = await binding.store.chapterProgressForEntry(
        ownerKey: owner,
        sourceId: entry.sourceId,
        entryId: entry.entryId,
      );
      final latest = await binding.store.progress(
        ownerKey: owner,
        sourceId: entry.sourceId,
        entryId: entry.entryId,
      );
      final cached = await binding.store.chapterSnapshots(
        ownerKey: owner,
        sourceId: entry.sourceId,
        entryId: entry.entryId,
      );
      binding.check();
      // Resolve device-local data before consulting the provider or identity.
      final jobs = await binding.store.downloadJobs(
        status: MangaDownloadJobStatus.completed,
      );
      binding.check();
      final chapterIds = <String>{
        ...cached.map((chapter) => chapter.chapterId),
        ...history.map((row) => row.chapterId),
        ...jobs
            .where(
              (job) =>
                  job.sourceId == entry.sourceId &&
                  job.entryId == entry.entryId,
            )
            .map((job) => job.chapterId),
      }.toList();
      final localChoice = selectMangaContinueChapter(
        orderedChapterIds: chapterIds,
        history: history,
        lastRead: latest,
      );
      if (localChoice != null) {
        final local = await binding.downloads.openCompleted(
          mangaExtensionDownloadJobId(
            entry.sourceId,
            entry.entryId,
            localChoice,
          ),
        );
        binding.check();
        if (local != null) {
          await _openBoundReader(binding, local);
          return;
        }
      }
      final title = await binding.extension.openLibraryEntry(entry);
      binding.check();
      if (title == null) return;
      final chapters = await binding.extension.chapters(title);
      binding.check();
      final key = selectMangaContinueChapter(
        orderedChapterIds: [
          for (final chapter in chapters)
            mangaExtensionChapterId(title.providerId, title.id, chapter.id),
        ],
        history: history,
        lastRead: latest,
      );
      final selected = chapters
          .where(
            (chapter) =>
                mangaExtensionChapterId(
                  title.providerId,
                  title.id,
                  chapter.id,
                ) ==
                key,
          )
          .firstOrNull;
      if (selected == null) {
        _showMessage(_ui.text('You have read all available chapters.'));
        return;
      }
      final request = await _readerForExtensionChapter(
        title,
        selected,
        chapterList: chapters,
        action: binding,
      );
      await _openBoundReader(binding, request);
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(
          _ui.text(
            'This manga could not be resumed. Open Chapters to retry, or read a saved download.',
          ),
        );
      }
    }
  }

  Future<void> _showExtensionMenu(MangaExtensionTitle title) async {
    final binding = _bindAction();
    final focus = FocusManager.instance.primaryFocus;
    try {
      final saved = await binding.extension.isInLibrary(title);
      binding.check();
      if (!mounted) return;
      final action = await showTetoDialog<String>(
        context: context,
        builder: (_) => MangaChoiceDialog<String>(
          title: title.title,
          value: 'details',
          markSelection: false,
          choices: {
            'details': _ui.text('Chapters'),
            'library': _ui.text(
              saved ? 'Remove from library' : 'Add to library',
            ),
            'cover': _ui.text('Choose cover'),
          },
        ),
      );
      binding.check();
      if (action == 'details') {
        await _showExtensionTitle(title, action: binding);
      }
      if (action == 'cover' && mounted) {
        await showTetoDialog<void>(
          context: context,
          builder: (_) => MangaCoverRepairDialog(
            title: title.title,
            language: title.language,
            year: title.year,
          ),
        );
      }
      if (action == 'library') {
        await binding.extension.toggleLibrary(title);
        binding.check();
        await binding.hub.initialize();
      }
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(_ui.text('That manga source could not open this title.'));
      }
    } finally {
      if (binding.isCurrent() && focus?.context != null) {
        requestTvFocusAndReveal(focus!);
      }
    }
  }

  Future<void> _openTrackerReading(MangaTrackerReadingItem item) async {
    final binding = _bindAction();
    try {
      final key = await ref
          .read(mangaTrackingControllerProvider)
          .readingBinding(item);
      binding.check();
      if (key != null) {
        final entry = await binding.store.libraryEntry(
          ownerKey: key.ownerKey,
          sourceId: key.sourceId,
          entryId: key.publicationId,
        );
        binding.check();
        if (entry != null) {
          final title = binding.extension.isExtensionLibraryEntry(entry)
              ? await binding.extension.openLibraryEntry(entry)
              : null;
          binding.check();
          if (title != null) {
            final chapters = orderedMangaChapters(
              await binding.extension.chapters(title),
            );
            binding.check();
            final next = selectMangaTrackerResumeChapter(
              chapters,
              item.completedChapters,
            );
            if (next == null) {
              await _showExtensionTitle(title, action: binding);
              return;
            }
            await _openBoundReader(
              binding,
              await _readerForExtensionChapter(
                title,
                next,
                chapterList: chapters,
                action: binding,
              ),
            );
            return;
          }
        }
      }
      _queryController.text = item.record.title;
      _setSection(MangaHubSection.browse);
      binding.extension.selectProvider(null);
      unawaited(binding.extension.search(item.record.title));
      _showMessage(
        _ui.text(
          'Choose your source, then confirm this manga in Manga tracking to enable direct resume.',
        ),
      );
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(
          _ui.text(
            'The Reading entry could not be opened. Refresh the list or reconnect the tracker.',
          ),
        );
      }
    }
  }

  Future<void> _showPublicationMenu(MangaPublication publication) async {
    final binding = _bindAction(catalog: true);
    final focus = FocusManager.instance.primaryFocus;
    final action = await showTetoDialog<String>(
      context: context,
      builder: (_) => MangaChoiceDialog<String>(
        title: publication.title,
        value: 'details',
        markSelection: false,
        choices: {
          'details': _ui.text('Chapters'),
          'read': _ui.text('Read now'),
          'download': _ui.text('Download'),
        },
      ),
    );
    if (!binding.isCurrent()) return;
    if (action == 'details') await _showPublication(publication);
    if (action == 'read') await _readPublication(publication, action: binding);
    if (action == 'download') {
      await _downloadPublication(publication, action: binding);
    }
    if (binding.isCurrent() && focus?.context != null) {
      requestTvFocusAndReveal(focus!);
    }
  }

  Future<void> _showPublication(MangaPublication publication) async {
    final binding = _bindAction(catalog: true);
    final returnFocus = FocusManager.instance.primaryFocus;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (sheetContext) => Scaffold(
          backgroundColor: context.appPalette.background,
          body: _MangaPublicationSheet(
            publication: publication,
            source: binding.hub.snapshot.selectedSource,
            inLibrary: _isInLibrary(publication),
            onRead: () async {
              if (!binding.isCurrent()) return;
              await _readPublication(publication, action: binding);
            },
            onLibrary: () async {
              if (!binding.isCurrent()) return;
              await binding.hub.toggleLibrary(publication);
              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
            },
            onDownload: () {
              if (!binding.isCurrent()) return;
              Navigator.of(sheetContext).pop();
              unawaited(_downloadPublication(publication, action: binding));
            },
          ),
        ),
      ),
    );
    if (binding.isCurrent() && returnFocus?.context != null) {
      requestTvFocusAndReveal(returnFocus!);
    }
  }

  Future<void> _showExtensionTitle(
    MangaExtensionTitle title, {
    _MangaActionBinding? action,
  }) async {
    final binding = action ?? _bindAction();
    final returnFocus = FocusManager.instance.primaryFocus;
    try {
      binding.check();
      final inLibrary = await binding.extension.isInLibrary(title);
      binding.check();
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (sheetContext) => Scaffold(
            backgroundColor: context.appPalette.background,
            body: MangaChapterSheet(
              fullScreen: true,
              metadata: () => binding.extension.metadataFor(title),
              downloads: ref.read(mangaAcquisitionControllerProvider).jobs,
              title: title,
              expectedController: binding.extension,
              initiallyInLibrary: inLibrary,
              loadChapters: () async {
                binding.check();
                final chapters = await binding.extension.chapters(title);
                binding.check();
                return chapters;
              },
              onRead: (chapter, ordered) async {
                binding.check();
                final request = await _readerForExtensionChapter(
                  title,
                  chapter,
                  chapterList: ordered,
                  action: binding,
                );
                binding.check();
                if (!sheetContext.mounted) return;
                // Leave the chapter browser underneath the reader. Back returns
                // to the same manga, with refreshed progress, instead of search.
                await _openBoundReader(binding, request);
              },
              onDownload: (chapter) async {
                binding.check();
                final request = await binding.extension.buildDownloadRequest(
                  title,
                  chapter,
                );
                binding.check();
                if (!sheetContext.mounted) return;
                await binding.downloads.start(
                  request,
                  validateAdmission: () {
                    binding.check();
                    if (!sheetContext.mounted) {
                      throw StateError('Manga chapter browser closed.');
                    }
                  },
                );
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                if (binding.isCurrent()) _setSection(MangaHubSection.downloads);
              },
              onDownloadMany: (chapters) async {
                for (final chapter in chapters.take(10)) {
                  binding.check();
                  if (!sheetContext.mounted) return;
                  final request = await binding.extension.buildDownloadRequest(
                    title,
                    chapter,
                  );
                  binding.check();
                  if (!sheetContext.mounted) return;
                  await binding.downloads.start(
                    request,
                    validateAdmission: () {
                      binding.check();
                      if (!sheetContext.mounted) {
                        throw StateError('Manga chapter browser closed.');
                      }
                    },
                  );
                }
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                if (binding.isCurrent()) _setSection(MangaHubSection.downloads);
              },
              onLibrary: () async {
                binding.check();
                final saved = await binding.extension.toggleLibrary(title);
                binding.check();
                await binding.hub.initialize();
                return saved;
              },
            ),
          ),
        ),
      );
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(_ui.text('That manga source could not open this title.'));
      }
    } finally {
      if (binding.isCurrent() && returnFocus?.context != null) {
        requestTvFocusAndReveal(returnFocus!);
      }
    }
  }

  Future<MangaReaderRequest> _readerForExtensionChapter(
    MangaExtensionTitle title,
    MangaExtensionChapter chapter, {
    List<MangaExtensionChapter>? chapterList,
    _MangaActionBinding? action,
  }) async {
    final binding = action ?? _bindAction();
    binding.check();
    final owner = await binding.hub.ownerKey;
    binding.check();
    final source = mangaExtensionSourceId(title.providerId);
    final entry = mangaExtensionEntryId(title.providerId, title.id);
    final chapterKey = mangaExtensionChapterId(
      title.providerId,
      title.id,
      chapter.id,
    );
    final local = await binding.downloads.openCompleted(
      mangaExtensionDownloadJobId(source, entry, chapterKey),
    );
    binding.check();
    final extension = binding.extension;
    List<MangaExtensionChapter>? ordered = chapterList;
    // A downloaded chapter remains readable when its source is unavailable.
    if (ordered == null && local == null) {
      ordered = await extension.chapters(title);
    }
    final resolved =
        local ??
        await extension.buildReaderRequest(
          title,
          chapter,
          chapterList: ordered,
        );
    binding.check();
    final index = ordered?.indexWhere((item) => item.id == chapter.id) ?? -1;
    final previous = index > 0 ? ordered![index - 1] : null;
    final next = index >= 0 && index + 1 < ordered!.length
        ? ordered[index + 1]
        : null;
    return binding.hub.applySavedProgress(
      MangaReaderRequest(
        ownerKey: owner,
        refreshChapter: local != null
            ? null
            : () => _readerForExtensionChapter(
                title,
                chapter,
                chapterList: ordered,
                action: binding,
              ),
        chapters: ordered == null
            ? resolved.chapters
            : [
                for (final c in ordered)
                  MangaReaderChapter(
                    id: mangaExtensionChapterId(
                      title.providerId,
                      title.id,
                      c.id,
                    ),
                    title: c.title,
                  ),
              ],
        resolveChapter: ordered == null
            ? resolved.resolveChapter
            : (id) => _readerForExtensionChapter(
                title,
                ordered!.firstWhere(
                  (c) =>
                      mangaExtensionChapterId(
                        title.providerId,
                        title.id,
                        c.id,
                      ) ==
                      id,
                ),
                chapterList: ordered,
                action: binding,
              ),
        origin: resolved.origin,
        sourceId: resolved.sourceId,
        publicationId: resolved.publicationId,
        chapterId: resolved.chapterId,
        seriesTitle: resolved.seriesTitle,
        coverUri:
            resolved.coverUri ??
            (title.imageHeaders.isEmpty ? title.image : null),
        resolveDiscordArtwork:
            resolved.resolveDiscordArtwork ?? title.resolveDiscordArtwork,
        chapterTitle: resolved.chapterTitle,
        chapterNumber: resolved.chapterNumber,
        pages: resolved.pages,
        downloadNextChapters: next == null
            ? null
            : (count) async {
                if (count < 1 || count > 5) throw ArgumentError.value(count);
                binding.check();
                final history = await extension.chapterHistory(title);
                binding.check();
                final completed = history
                    .where((row) => row.completed)
                    .map((row) => row.chapterId)
                    .toSet();
                final upcoming = ordered!
                    .skip(index + 1)
                    .where(
                      (item) => !completed.contains(
                        mangaExtensionChapterId(
                          title.providerId,
                          title.id,
                          item.id,
                        ),
                      ),
                    )
                    .take(count);
                for (final item in upcoming) {
                  binding.check();
                  final id = mangaExtensionDownloadJobId(
                    source,
                    entry,
                    mangaExtensionChapterId(
                      title.providerId,
                      title.id,
                      item.id,
                    ),
                  );
                  final existing = ref
                      .read(mangaAcquisitionControllerProvider)
                      .job(id);
                  if (existing != null &&
                      (existing.status == MangaDownloadJobStatus.completed ||
                          _isActiveDownload(existing.status))) {
                    continue;
                  }
                  final download = await extension.buildDownloadRequest(
                    title,
                    item,
                  );
                  binding.check();
                  await binding.downloads.start(
                    download,
                    validateAdmission: binding.check,
                  );
                }
              },
        resolvePreviousChapter: previous == null
            ? null
            : () => _readerForExtensionChapter(
                title,
                previous,
                chapterList: ordered,
                action: binding,
              ),
        resolveNextChapter: next == null
            ? null
            : () => _readerForExtensionChapter(
                title,
                next,
                chapterList: ordered,
                action: binding,
              ),
      ),
    );
  }

  bool _isInLibrary(MangaPublication publication) {
    final state = ref.read(mangaHubControllerProvider);
    final source = state.selectedSource;
    if (source == null) return false;
    final entryId = mangaPublicationStableId(publication);
    return state.library.any(
      (entry) => entry.sourceId == source.id && entry.entryId == entryId,
    );
  }

  Future<void> _readPublication(
    MangaPublication publication, {
    _MangaActionBinding? action,
  }) async {
    final binding = action ?? _bindAction(catalog: true);
    try {
      binding.check();
      final request = await binding.hub.buildReaderRequest(publication);
      binding.check();
      final jobId = _mangaDownloadJobId(request);
      final existing = ref.read(mangaAcquisitionControllerProvider).job(jobId);
      if (existing?.status == MangaDownloadJobStatus.completed) {
        final local = await binding.downloads.openCompleted(jobId);
        if (local != null && mounted) {
          await _openBoundReader(binding, local);
          return;
        }
      }
      if (!mounted) return;
      await _openBoundReader(binding, request);
    } on MangaReaderBuildException catch (error) {
      if (error.failure == MangaReaderBuildFailure.noImagePages) {
        try {
          final request = await _buildDownloadRequest(publication, binding);
          binding.check();
          final operation = await binding.downloads.start(
            request,
            validateAdmission: binding.check,
          );
          binding.check();
          if (!mounted) return;
          final local = await showTetoDialog<MangaReaderRequest>(
            context: context,
            barrierDismissible: false,
            builder: (context) => _MangaAcquisitionDialog(
              operation: operation,
              title: publication.title,
            ),
          );
          if (local != null && mounted) {
            await _openBoundReader(binding, local);
          }
          return;
        } on MangaCbzAcquisitionException catch (acquisitionError) {
          _showMessage(acquisitionError.message);
          return;
        } on MangaAcquisitionException catch (acquisitionError) {
          _showMessage(acquisitionError.message);
          return;
        }
      }
      _showMessage(error.message);
    } on MangaAcquisitionException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(_ui.text("TetoTV could not open that manga."));
    }
  }

  Future<void> _downloadPublication(
    MangaPublication publication, {
    _MangaActionBinding? action,
  }) async {
    final binding = action ?? _bindAction(catalog: true);
    try {
      final request = await _buildDownloadRequest(publication, binding);
      binding.check();
      await binding.downloads.start(request, validateAdmission: binding.check);
      if (!binding.isCurrent()) return;
      _setSection(MangaHubSection.downloads);
      _showMessage(_ui.text("Manga download started."));
    } on MangaReaderBuildException catch (error) {
      _showMessage(error.message);
    } on MangaCbzAcquisitionException catch (error) {
      _showMessage(error.message);
    } on MangaAcquisitionException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(_ui.text("TetoTV could not start that manga download."));
    }
  }

  Future<MangaAcquisitionRequest> _buildDownloadRequest(
    MangaPublication publication,
    _MangaActionBinding binding,
  ) async {
    binding.check();
    try {
      final reader = await binding.hub.buildReaderRequest(publication);
      binding.check();
      final pages = <MangaReadingOrderPage>[];
      for (final page in reader.pages) {
        final resource = page.resource;
        if (resource is! MangaRemotePageResource) {
          throw const MangaAcquisitionException(
            MangaAcquisitionFailureCode.invalidRequest,
            'This manga item does not contain downloadable remote pages.',
          );
        }
        pages.add(
          MangaReadingOrderPage(
            uri: resource.uri,
            headers: resource.headers,
            pixelWidth: page.pixelWidth,
            pixelHeight: page.pixelHeight,
            isCover: page.isCover,
          ),
        );
      }
      return MangaAcquisitionRequest(
        jobId: _mangaDownloadJobId(reader),
        sourceId: reader.sourceId,
        publicationId: reader.publicationId,
        chapterId: reader.chapterId,
        seriesTitle: reader.seriesTitle,
        chapterTitle: reader.chapterTitle,
        chapterNumber: reader.chapterNumber,
        initialPageIndex: reader.initialPageIndex,
        acquisition: MangaReadingOrderAcquisition(pages),
      );
    } on MangaReaderBuildException catch (error) {
      if (error.failure != MangaReaderBuildFailure.noImagePages) rethrow;
      binding.check();
      final selection = await binding.hub.selectCbzAcquisition(publication);
      binding.check();
      final chapterTitle = publication.subtitle?.trim();
      final chapterId = mangaPublicationStableId(publication);
      return MangaAcquisitionRequest.fromCbzSelection(
        jobId: _mangaDownloadJobIdFromParts(
          selection.sourceId,
          selection.publicationId,
          chapterId,
        ),
        selection: selection,
        chapterId: chapterId,
        seriesTitle: publication.title,
        chapterTitle: chapterTitle == null || chapterTitle.isEmpty
            ? publication.title
            : chapterTitle,
      );
    }
  }

  Future<void> _openDownload(MangaDownloadJob job) async {
    final binding = _bindAction();
    try {
      final request = await binding.downloads.openCompleted(job.id);
      binding.check();
      if (request == null) {
        _showMessage(_ui.text('That manga download is not ready yet.'));
        return;
      }
      await _openBoundReader(binding, request);
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(_ui.text('TetoTV could not open that manga download.'));
      }
    }
  }

  Future<void> _cancelDownload(MangaDownloadJob job) async {
    try {
      await ref
          .read(mangaAcquisitionControllerProvider.notifier)
          .cancel(job.id);
      _showMessage(_ui.text("Manga download cancelled."));
    } on MangaAcquisitionException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(_ui.text("TetoTV could not cancel that manga download."));
    }
  }

  Future<void> _retryDownload(MangaDownloadJob job) async {
    final binding = _bindAction();
    try {
      await binding.downloads.resume(job.id, validateAdmission: binding.check);
      if (binding.isCurrent()) {
        _showMessage(_ui.text("Manga download restarted."));
      }
    } on MangaAcquisitionException catch (error) {
      if (binding.isCurrent()) _showMessage(error.message);
    } catch (_) {
      if (binding.isCurrent()) {
        _showMessage(_ui.text('TetoTV could not start that manga download.'));
      }
    }
  }

  Future<void> _pauseDownload(MangaDownloadJob job) async {
    try {
      await ref.read(mangaAcquisitionControllerProvider.notifier).pause(job.id);
    } catch (_) {
      _showMessage(_ui.text('This download could not be paused. Try again.'));
    }
  }

  Future<void> _deleteDownload(MangaDownloadJob job) async {
    final confirmed = await _confirm(
      title: _ui.text("Delete {value1}?", {'value1': job.seriesTitle}),
      message: _ui.text(
        "This removes the downloaded pages from this device. Your library entry and reading progress are kept.",
      ),
      action: 'Delete',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(mangaAcquisitionControllerProvider.notifier)
          .delete(job.id);
      _showMessage(_ui.text("Downloaded manga removed."));
    } on MangaAcquisitionException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(_ui.text("TetoTV could not remove that manga download."));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async =>
      (await showTetoDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(_ui.text("Cancel")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_ui.text(action)),
            ),
          ],
        ),
      )) ??
      false;
}

class _MangaAcquisitionDialog extends StatefulWidget {
  const _MangaAcquisitionDialog({required this.operation, required this.title});

  final MangaAcquisitionOperation operation;
  final String title;

  @override
  State<_MangaAcquisitionDialog> createState() =>
      _MangaAcquisitionDialogState();
}

class _MangaAcquisitionDialogState extends State<_MangaAcquisitionDialog> {
  late MangaAcquisitionProgress _progress;
  StreamSubscription<MangaAcquisitionProgress>? _subscription;
  String? _error;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _progress = widget.operation.currentProgress;
    _subscription = widget.operation.progress.listen((progress) {
      if (mounted) setState(() => _progress = progress);
    });
    unawaited(
      widget.operation.completed.then(
        (request) {
          if (mounted) Navigator.of(context).pop(request);
        },
        onError: (Object error, StackTrace _) {
          if (!mounted) return;
          setState(() {
            _error = error is MangaAcquisitionException
                ? error.message
                : 'The manga download could not be completed.';
          });
        },
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    await widget.operation.cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final fraction = _progress.fraction;
    return AlertDialog(
      title: Text(context.tr("Preparing {value1}", {'value1': widget.title})),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr(_error ?? _progressDescription(_progress))),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: fraction),
            if (_progress.pageCount case final total?) ...[
              const SizedBox(height: 8),
              Text(
                context.tr("{value1} of {value2} pages", {
                  'value1': _progress.completedPages.clamp(0, total),
                  'value2': total,
                }),
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_error == null)
          TextButton(
            onPressed: _cancelling ? null : _cancel,
            child: Text(
              _cancelling ? context.tr("Cancelling…") : context.tr("Cancel"),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            _error == null
                ? context.tr("Keep downloading")
                : context.tr("Close"),
          ),
        ),
      ],
    );
  }
}

class _MangaHeader extends StatelessWidget {
  const _MangaHeader({
    required this.state,
    required this.queryController,
    required this.searchFocus,
    required this.refreshFocus,
    required this.searchVisible,
    required this.onSearchEditingChanged,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.onRefresh,
    required this.onExitLeft,
    required this.onExitDown,
  });

  final MangaHubState state;
  final TextEditingController queryController;
  final FocusNode searchFocus;
  final FocusNode refreshFocus;
  final bool searchVisible;
  final ValueChanged<bool> onSearchEditingChanged;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback? onRefresh;
  final VoidCallback onExitLeft;
  final VoidCallback onExitDown;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 720;
      final title = Row(
        children: [
          Icon(
            Icons.menu_book_rounded,
            color: context.appPalette.accentBright,
            size: compact ? 27 : 32,
          ),
          const SizedBox(width: 10),
          Text(
            context.tr("Manga"),
            style:
                (compact
                        ? Theme.of(context).textTheme.headlineSmall
                        : Theme.of(context).textTheme.headlineMedium)
                    ?.copyWith(fontWeight: FontWeight.w900),
          ),
        ],
      );
      final refresh = _MangaIconAction(
        icon: Icons.refresh_rounded,
        tooltip: context.tr("Refresh manga"),
        onPressed: onRefresh,
        focusNode: refreshFocus,
        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
          event,
          TvDirectionalFocusCallbacks(
            left: searchVisible
                ? () => requestTvFocusAndReveal(searchFocus)
                : null,
            right: () {},
            down: onExitDown,
            up: () {},
          ),
        ),
      );
      if (!searchVisible) {
        return Row(
          children: [
            Expanded(child: title),
            refresh,
          ],
        );
      }
      final search = SizedBox(
        width: compact ? double.infinity : 380,
        child: TvTextInput(
          controller: queryController,
          focusNode: searchFocus,
          labelText: context.tr("Search manga"),
          hintText: context.tr("Search manga"),
          keyboardTitle: context.tr("Search manga"),
          compactHeader: true,
          variant: TvTextInputVariant.headerSearch,
          onEditingChanged: onSearchEditingChanged,
          onChanged: onSearchChanged,
          onSubmitted: onSearchSubmitted,
          onExitRight: () => requestTvFocusAndReveal(refreshFocus),
          onExitLeft: onExitLeft,
          onExitDown: onExitDown,
          onExitUp: () {},
        ),
      );
      return compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: title),
                    refresh,
                  ],
                ),
                const SizedBox(height: 10),
                search,
              ],
            )
          : Row(
              children: [
                Expanded(child: title),
                search,
                const SizedBox(width: 10),
                refresh,
              ],
            );
    },
  );
}

class _MangaSectionBar extends StatelessWidget {
  const _MangaSectionBar({
    required this.selected,
    required this.focusNodes,
    required this.onSelected,
    required this.onExitLeft,
    required this.onExitDown,
    this.onExitUp,
  });

  final MangaHubSection selected;
  final Map<MangaHubSection, FocusNode> focusNodes;
  final ValueChanged<MangaHubSection> onSelected;
  final VoidCallback onExitLeft;
  final VoidCallback onExitDown;
  final VoidCallback? onExitUp;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final section in MangaHubSection.values) ...[
          _MangaSectionButton(
            section: section,
            selected: section == selected,
            focusNode: focusNodes[section]!,
            onPressed: () => onSelected(section),
            onExitDown: onExitDown,
            onExitUp: onExitUp,
            onExitLeft: section == MangaHubSection.library
                ? onExitLeft
                : () => requestTvFocusAndReveal(
                    focusNodes[MangaHubSection.values[section.index - 1]]!,
                  ),
            onExitRight: section == MangaHubSection.values.last
                ? () {}
                : () => requestTvFocusAndReveal(
                    focusNodes[MangaHubSection.values[section.index + 1]]!,
                    towardEnd: true,
                  ),
          ),
          if (section != MangaHubSection.values.last) const SizedBox(width: 8),
        ],
      ],
    ),
  );
}

class _MangaSectionButton extends StatelessWidget {
  const _MangaSectionButton({
    required this.section,
    required this.selected,
    required this.focusNode,
    required this.onPressed,
    required this.onExitLeft,
    required this.onExitRight,
    required this.onExitDown,
    this.onExitUp,
  });

  final MangaHubSection section;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback onExitLeft;
  final VoidCallback? onExitRight;
  final VoidCallback onExitDown;
  final VoidCallback? onExitUp;

  @override
  Widget build(BuildContext context) => TvFocusable(
    key: ValueKey('manga-section-${section.name}'),
    focusNode: focusNode,
    onPressed: onPressed,
    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
      event,
      TvDirectionalFocusCallbacks(
        left: onExitLeft,
        right: onExitRight,
        down: onExitDown,
        up: onExitUp,
      ),
    ),
    borderRadius: BorderRadius.circular(10),
    focusScale: 1.02,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      constraints: const BoxConstraints(minHeight: 42),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: selected
            ? context.appPalette.accent.withValues(alpha: .24)
            : context.appPalette.surface.withValues(alpha: .88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected
              ? context.appPalette.accentBright.withValues(alpha: .82)
              : context.appPalette.primaryText.withValues(alpha: .10),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(section.icon, size: 19),
          const SizedBox(width: 7),
          Text(
            context.tr(section.label),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );
}

class _MangaBrowseView extends StatelessWidget {
  const _MangaBrowseView({
    required this.header,
    required this.state,
    required this.extensions,
    required this.firstFocusNode,
    required this.resultFocusNode,
    required this.resultScrollController,
    required this.onExitUp,
    required this.onExitLeft,
    required this.onSelectSource,
    required this.onBack,
    required this.onNavigate,
    required this.onOpenPublication,
    required this.onManagePublication,
    required this.onSelectExtensionProvider,
    required this.onOpenExtensionTitle,
    required this.onManageExtensionTitle,
    super.key,
  });

  final MangaHubState state;
  final Widget header;
  final MangaExtensionState extensions;
  final FocusNode firstFocusNode;
  final FocusNode resultFocusNode;
  final ScrollController resultScrollController;
  final VoidCallback onExitUp;
  final VoidCallback onExitLeft;
  final ValueChanged<StoredMangaSource> onSelectSource;
  final bool Function() onBack;
  final ValueChanged<MangaCatalogLink> onNavigate;
  final ValueChanged<MangaPublication> onOpenPublication;
  final ValueChanged<MangaPublication> onManagePublication;
  final ValueChanged<String?> onSelectExtensionProvider;
  final ValueChanged<MangaExtensionTitle> onOpenExtensionTitle;
  final ValueChanged<MangaExtensionTitle> onManageExtensionTitle;

  Future<void> _chooseGroup(
    BuildContext context,
    MangaSearchGroup group, {
    bool manage = false,
  }) async {
    final focus = FocusManager.instance.primaryFocus;
    var title = group.representative;
    if (group.titles.length > 1) {
      final selected = await showTetoDialog<int>(
        context: context,
        builder: (_) => MangaChoiceDialog<int>(
          title: context.tr('Choose a source'),
          value: 0,
          markSelection: false,
          choices: {
            for (var i = 0; i < group.titles.length; i++)
              i: '${group.titles[i].providerName} · ${group.titles[i].language.toUpperCase()}\n${group.titles[i].title}',
          },
        ),
      );
      if (!context.mounted) return;
      if (selected == null) {
        if (focus?.context != null) requestTvFocusAndReveal(focus!);
        return;
      }
      title = group.titles[selected];
    }
    if (manage) {
      onManageExtensionTitle(title);
    } else {
      onOpenExtensionTitle(title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = state.sources
        .where(
          (source) =>
              source.enabled && source.kind != StoredMangaSourceKind.repository,
        )
        .toList(growable: false);
    final enabledExtensions = extensions.searchSources;
    final showingExtensionSearch =
        extensions.searching ||
        extensions.query.isNotEmpty ||
        extensions.results.isNotEmpty;
    if (showingExtensionSearch) {
      final groups = groupMangaSearchResults(extensions.results);
      return CustomScrollView(
        key: const ValueKey('manga-extension-results'),
        controller: resultScrollController,
        slivers: [
          SliverToBoxAdapter(child: header),
          SliverToBoxAdapter(
            child: _MangaExtensionSearchHeader(
              state: extensions,
              focusNode: firstFocusNode,
              onExitUp: onExitUp,
              onExitDown: extensions.results.isEmpty
                  ? () {}
                  : () {
                      // A lazy grid may have disposed its first offscreen card.
                      // Rebuild that row before asking it to receive TV focus.
                      if (resultScrollController.hasClients) {
                        resultScrollController.jumpTo(0);
                      }
                      requestTvFocusAndReveal(resultFocusNode);
                    },
              onSelectProvider: onSelectExtensionProvider,
            ),
          ),
          if (extensions.searching)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            ),
          if (extensions.results.isEmpty && !extensions.searching)
            SliverFillRemaining(
              hasScrollBody: true,
              child: _MangaEmptyState(
                icon: Icons.search_off_rounded,
                title: context.tr("No extension results"),
                message: extensions.error != null
                    ? context.tr(extensions.error!)
                    : extensions.failures.isEmpty
                    ? context.tr(
                        "Try another title or choose Search all sources.",
                      )
                    : context.tr(
                        "{value1} source(s) could not complete this search.",
                        {'value1': extensions.failures.length},
                      ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(3, 8, 3, 30),
              sliver: MangaPosterGrid(
                itemIds: [for (final group in groups) group.key],
                firstFocusNode: resultFocusNode,
                scrollController: resultScrollController,
                onExitUp: () => requestTvFocusAndReveal(firstFocusNode),
                onExitLeft: onExitLeft,
                itemBuilder: (context, index, focusNode) =>
                    _MangaExtensionTitleCard(
                      title: groups[index].representative,
                      sourceCount: groups[index].titles.length,
                      focusNode: focusNode,
                      onPressed: () =>
                          unawaited(_chooseGroup(context, groups[index])),
                      onLongPress: () => unawaited(
                        _chooseGroup(context, groups[index], manage: true),
                      ),
                    ),
              ),
            ),
        ],
      );
    }
    if (state.selectedFeed == null) {
      return ListView(
        key: const ValueKey('manga-source-picker'),
        padding: const EdgeInsets.fromLTRB(3, 3, 3, 24),
        children: [
          header,
          if (enabledExtensions.isNotEmpty) ...[
            _MangaExtensionSearchHeader(
              state: extensions,
              focusNode: firstFocusNode,
              onExitUp: onExitUp,
              onExitDown: () {},
              onSelectProvider: onSelectExtensionProvider,
            ),
            const SizedBox(height: 28),
            _MangaSearchWelcome(),
          ] else
            _MangaEmptyState(
              icon: Icons.menu_book_rounded,
              title: context.tr(
                extensions.enabledSources.isEmpty
                    ? 'No manga sources'
                    : 'No manga sources for your app language',
              ),
              message: context.tr(
                extensions.enabledSources.isEmpty
                    ? 'Add manga sources in Settings → Manage sources. No sources are bundled.'
                    : 'No enabled manga sources match your app language. Add a matching source in Manage sources or change App language in Settings.',
              ),
            ),
          if (catalogs.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              context.tr("Choose a catalog"),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              context.tr("Only sources you add are shown here."),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var index = 0; index < catalogs.length; index++)
                  _MangaActionButton(
                    key: ValueKey('manga-open-source-${catalogs[index].id}'),
                    icon: Icons.menu_book_rounded,
                    label: catalogs[index].name,
                    focusNode: index == 0 && enabledExtensions.isEmpty
                        ? firstFocusNode
                        : null,
                    onPressed: () => onSelectSource(catalogs[index]),
                  ),
              ],
            ),
          ],
        ],
      );
    }

    final feed = state.selectedFeed!;
    final navigation = <MangaNavigationItem>[
      ...feed.navigation,
      for (final group in feed.groups) ...group.navigation,
    ];
    final publications = state.visiblePublications;
    return CustomScrollView(
      key: ValueKey('manga-feed-${feed.documentUri}'),
      controller: resultScrollController,
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 3, 3, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (state.breadcrumbs.isNotEmpty) ...[
                      TetoBackButton(
                        tooltip: context.tr("Previous catalog"),
                        onPressed: onBack,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            feed.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (feed.subtitle case final subtitle?)
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                        ],
                      ),
                    ),
                    _MangaSourceBadge(source: state.selectedSource!),
                  ],
                ),
                if (navigation.isNotEmpty) ...[
                  const SizedBox(height: 13),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      children: [
                        for (
                          var index = 0;
                          index < navigation.length;
                          index++
                        ) ...[
                          _MangaActionButton(
                            icon: Icons.folder_open_rounded,
                            label: navigation[index].title,
                            focusNode: publications.isEmpty && index == 0
                                ? firstFocusNode
                                : null,
                            onPressed: () {
                              final links = navigation[index].links.where(
                                (link) => !link.isAcquisition && !link.isCover,
                              );
                              if (links.isNotEmpty) onNavigate(links.first);
                            },
                          ),
                          if (index != navigation.length - 1)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (publications.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _MangaEmptyState(
              icon: state.query.isEmpty
                  ? Icons.auto_stories_outlined
                  : Icons.search_off_rounded,
              title: state.query.isEmpty
                  ? context.tr("No manga on this page")
                  : context.tr("No matches"),
              message: state.query.isEmpty
                  ? context.tr(
                      "Open one of the catalog folders above or refresh this source.",
                    )
                  : context.tr("Try a different title, author, or tag."),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(3, 2, 3, 30),
            sliver: MangaPosterGrid(
              itemIds: [
                for (final publication in publications)
                  mangaPublicationStableId(publication),
              ],
              firstFocusNode: resultFocusNode,
              scrollController: resultScrollController,
              onExitUp: () => requestTvFocusAndReveal(firstFocusNode),
              onExitLeft: onExitLeft,
              itemBuilder: (context, index, focusNode) => _MangaPublicationCard(
                publication: publications[index],
                source: state.selectedSource,
                focusNode: focusNode,
                onPressed: () => onOpenPublication(publications[index]),
                onLongPress: () => onManagePublication(publications[index]),
              ),
            ),
          ),
      ],
    );
  }
}

class _MangaExtensionSearchHeader extends StatelessWidget {
  const _MangaExtensionSearchHeader({
    required this.state,
    required this.focusNode,
    required this.onExitUp,
    required this.onExitDown,
    required this.onSelectProvider,
  });

  final MangaExtensionState state;
  final FocusNode focusNode;
  final VoidCallback onExitUp;
  final VoidCallback onExitDown;
  final ValueChanged<String?> onSelectProvider;

  @override
  Widget build(BuildContext context) {
    final sources = state.searchSources;
    final selected = sources
        .where((s) => s.id == state.selectedProviderId)
        .firstOrNull;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          state.query.isEmpty
              ? context.tr('Browse manga')
              : context.tr('Results for “{value1}”', {'value1': state.query}),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (state.sourceStatuses.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            [
              for (final status in MangaSearchSourceStatus.values)
                if (state.sourceStatuses.values.contains(status))
                  '${state.sourceStatuses.values.where((value) => value == status).length} ${context.tr(status.label)}',
            ].join(' · '),
            key: const ValueKey('manga-search-source-summary'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.appPalette.mutedText,
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          context.tr('Searching sources in {language}', {
            'language': state.searchLanguage.nativeName,
          }),
          key: const ValueKey('manga-search-language'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.appPalette.mutedText),
        ),
        const SizedBox(height: 4),
        Text(
          state.query.isEmpty
              ? context.tr('{value1} sources ready', {'value1': sources.length})
              : state.searching
              ? context.tr(
                  '{value1} result(s) so far • searching enabled sources…',
                  {'value1': groupMangaSearchResults(state.results).length},
                )
              : context.tr(
                  '{value1} result(s) from installed manga extensions',
                  {'value1': groupMangaSearchResults(state.results).length},
                ),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.appPalette.mutedText),
        ),
      ],
    );
    final picker = SizedBox(
      width: 230,
      child: TvFocusable(
        key: const ValueKey('manga-source-filter'),
        focusNode: focusNode,
        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
          event,
          TvDirectionalFocusCallbacks(up: onExitUp, down: onExitDown),
        ),
        borderRadius: BorderRadius.circular(10),
        focusScale: 1,
        onPressed: () async {
          final selection = await showMangaSourcePicker(
            context,
            sources: sources,
            selectedId: state.selectedProviderId,
            statuses: state.sourceStatuses,
            liveStatus: true,
          );
          if (!context.mounted) return;
          if (selection != null) onSelectProvider(selection.id);
          requestTvFocusAndReveal(focusNode);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: TetoBoxStyle.decoration(
            context.appPalette,
            cornerRadius: 10,
          ),
          child: Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                size: 19,
                color: context.appPalette.accentBright,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  selected?.name ?? context.tr('All sources'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.expand_more_rounded, size: 19),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 3, 3, 10),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 12), picker],
              )
            : Row(
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 16),
                  picker,
                ],
              ),
      ),
    );
  }
}

class _MangaSearchWelcome extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.appPalette.accent.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            Icons.auto_stories_rounded,
            size: 36,
            color: context.appPalette.accentBright,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          context.tr('Find your next read'),
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
            'Search a title above to explore your installed manga sources.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.appPalette.mutedText),
        ),
      ],
    ),
  );
}

class _MangaExtensionTitleCard extends StatelessWidget {
  const _MangaExtensionTitleCard({
    required this.title,
    required this.onPressed,
    required this.onLongPress,
    this.focusNode,
    this.sourceCount = 1,
  });

  final MangaExtensionTitle title;
  final int sourceCount;
  final VoidCallback onPressed;
  final VoidCallback onLongPress;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
    key: ValueKey(
      'manga-extension-title-${title.providerId}-${title.id.hashCode}',
    ),
    focusNode: focusNode,
    onPressed: onPressed,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(11),
    focusScale: 1.025,
    child: DecoratedBox(
      decoration: _panelDecoration(context, radius: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10),
              ),
              child: MangaArtwork(
                uri: title.image,
                resource: title.imageResource,
                headers: title.imageHeaders,
                fallbackTitle: title.title,
                fallbackLanguage: title.language,
                fallbackSynonyms: title.synonyms,
                fallbackYear: title.year,
                icon: Icons.menu_book_rounded,
                cacheWidth: 420,
              ),
            ),
          ),
          MangaPosterCaption(
            title: title.title,
            subtitle: sourceCount > 1
                ? context.tr('{value1} sources · {value2}', {
                    'value1': sourceCount,
                    'value2': title.language.toUpperCase(),
                  })
                : '${title.providerName} • ${title.language.toUpperCase()}${title.year == null ? '' : ' • ${title.year}'}',
          ),
        ],
      ),
    ),
  );
}

class _MangaDownloadsView extends ConsumerWidget {
  const _MangaDownloadsView({
    required this.header,
    required this.state,
    required this.firstFocusNode,
    required this.onBrowse,
    required this.onOpen,
    required this.onCancel,
    required this.onPause,
    required this.onRetry,
    required this.onDelete,
    super.key,
  });

  final MangaAcquisitionState state;
  final Widget header;
  final FocusNode firstFocusNode;
  final VoidCallback onBrowse;
  final ValueChanged<MangaDownloadJob> onOpen;
  final ValueChanged<MangaDownloadJob> onCancel;
  final ValueChanged<MangaDownloadJob> onPause;
  final ValueChanged<MangaDownloadJob> onRetry;
  final ValueChanged<MangaDownloadJob> onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = state.jobs;
    final storage = ref.watch(mangaOfflineStorageProvider);
    return CustomScrollView(
      key: const ValueKey('manga-download-list'),
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              storage.when(
                data: (usage) => context
                    .tr('{value1} used · {value2} chapters available offline', {
                      'value1': mangaStorageSizeLabel(usage.bytes),
                      'value2': usage.chapters,
                    }),
                loading: () => context.tr('Checking manga storage…'),
                error: (_, _) => context.tr('Storage usage unavailable'),
              ),
              key: const ValueKey('manga-offline-storage'),
            ),
          ),
        ),
        if (state.isInitializing && jobs.isEmpty)
          const SliverToBoxAdapter(child: TetoBrowseLoading())
        else if (jobs.isEmpty)
          SliverToBoxAdapter(
            child: _MangaEmptyState(
              icon: Icons.download_for_offline_outlined,
              title: context.tr("No downloaded manga"),
              message: context.tr(
                "Download a title from one of your sources to read it without a connection.",
              ),
              actionLabel: context.tr("Browse manga"),
              onAction: onBrowse,
              focusNode: firstFocusNode,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(3, 3, 3, 30),
            sliver: SliverList.separated(
              itemCount: jobs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _MangaDownloadCard(
                job: jobs[index],
                progress: state.progress[jobs[index].id],
                focusNode: index == 0 ? firstFocusNode : null,
                onOpen: () => onOpen(jobs[index]),
                onCancel: () => onCancel(jobs[index]),
                onPause: () => onPause(jobs[index]),
                onRetry: () => onRetry(jobs[index]),
                onDelete: () => onDelete(jobs[index]),
              ),
            ),
          ),
      ],
    );
  }
}

class _MangaPublicationCard extends StatelessWidget {
  const _MangaPublicationCard({
    required this.publication,
    required this.source,
    required this.onPressed,
    required this.onLongPress,
    this.focusNode,
  });

  final MangaPublication publication;
  final StoredMangaSource? source;
  final VoidCallback onPressed;
  final VoidCallback onLongPress;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
    key: ValueKey('manga-publication-${mangaPublicationStableId(publication)}'),
    focusNode: focusNode,
    onPressed: onPressed,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(11),
    focusScale: 1.025,
    child: DecoratedBox(
      decoration: _panelDecoration(context, radius: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10),
              ),
              child: MangaArtwork(
                uri: _cover(publication),
                fallbackTitle: publication.title,
                sourceId: source?.id,
                sourceUri: source?.uri,
                icon: Icons.menu_book_rounded,
                cacheWidth: 420,
              ),
            ),
          ),
          MangaPosterCaption(
            title: publication.title,
            subtitle: publication.authors.isEmpty
                ? (publication.languages.isEmpty
                      ? 'Manga'
                      : publication.languages.join(' · '))
                : publication.authors.map((author) => author.name).join(', '),
          ),
        ],
      ),
    ),
  );
}

class _MangaDownloadCard extends StatelessWidget {
  const _MangaDownloadCard({
    required this.job,
    required this.onOpen,
    required this.onCancel,
    required this.onPause,
    required this.onRetry,
    required this.onDelete,
    this.progress,
    this.focusNode,
  });

  final MangaDownloadJob job;
  final MangaAcquisitionProgress? progress;
  final FocusNode? focusNode;
  final VoidCallback onOpen;
  final VoidCallback onCancel;
  final VoidCallback onPause;
  final VoidCallback onRetry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final active = _isActiveDownload(job.status);
    final completedPages = progress?.completedPages ?? job.completedPages;
    final pageCount = progress?.pageCount ?? job.pageCount;
    final fraction = pageCount == null || pageCount == 0
        ? null
        : completedPages / pageCount;
    final primary = switch (job.status) {
      MangaDownloadJobStatus.completed => _MangaActionButton(
        icon: Icons.auto_stories_rounded,
        label: context.tr("Read"),
        focusNode: focusNode,
        prominent: true,
        onPressed: onOpen,
      ),
      MangaDownloadJobStatus.queued ||
      MangaDownloadJobStatus.resolving ||
      MangaDownloadJobStatus.downloading => _MangaActionButton(
        icon: Icons.pause_rounded,
        label: context.tr("Pause"),
        focusNode: focusNode,
        onPressed: onPause,
      ),
      _ => _MangaActionButton(
        icon: Icons.refresh_rounded,
        label: job.status == MangaDownloadJobStatus.paused
            ? context.tr('Resume')
            : context.tr("Retry"),
        focusNode: focusNode,
        onPressed: onRetry,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _panelDecoration(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: context.appPalette.accent.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_downloadIcon(job.status)),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            job.seriesTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        _MangaStatusBadge(
                          label: progress == null
                              ? context.tr(_downloadLabel(job.status))
                              : context.tr(_progressLabel(progress!)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      job.chapterLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (active || fraction != null) ...[
                      const SizedBox(height: 9),
                      LinearProgressIndicator(value: fraction?.clamp(0, 1)),
                    ],
                    if (job.errorMessage case final error?) ...[
                      const SizedBox(height: 6),
                      Text(
                        error,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
          final actions = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              primary,
              if (active) ...[
                const SizedBox(width: 8),
                _MangaIconAction(
                  icon: Icons.close_rounded,
                  tooltip: context.tr('Cancel'),
                  onPressed: onCancel,
                ),
              ],
              const SizedBox(width: 8),
              _MangaIconAction(
                icon: Icons.delete_outline_rounded,
                tooltip: active
                    ? context.tr("Cancel and delete")
                    : context.tr("Delete download"),
                onPressed: onDelete,
              ),
            ],
          );
          if (constraints.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 16),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _MangaPublicationSheet extends StatelessWidget {
  const _MangaPublicationSheet({
    required this.publication,
    required this.source,
    required this.inLibrary,
    required this.onRead,
    required this.onLibrary,
    required this.onDownload,
  });

  final MangaPublication publication;
  final StoredMangaSource? source;
  final bool inLibrary;
  final VoidCallback onRead;
  final VoidCallback onLibrary;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              TetoBackButton(onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Text(
                context.tr('Manga'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MangaDetailsHeader(
                  title: publication.title,
                  subtitle: [
                    if (publication.subtitle != null) publication.subtitle!,
                    ...publication.languages.map(
                      (language) => language.toUpperCase(),
                    ),
                  ].join(' • '),
                  author: publication.authors
                      .map((author) => author.name)
                      .join(', '),
                  description: publication.description,
                  genre: publication.subjects.join(' · '),
                  cover: MangaArtwork(
                    uri: _cover(publication),
                    fallbackTitle: publication.title,
                    sourceId: source?.id,
                    sourceUri: source?.uri,
                    cacheWidth: 450,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _MangaActionButton(
                      icon: Icons.auto_stories_rounded,
                      label: context.tr('Read now'),
                      autofocus: true,
                      prominent: true,
                      onPressed: onRead,
                    ),
                    _MangaActionButton(
                      icon: inLibrary
                          ? Icons.bookmark_remove_rounded
                          : Icons.bookmark_add_rounded,
                      label: context.tr(
                        inLibrary ? 'Remove from library' : 'Add to library',
                      ),
                      onPressed: onLibrary,
                    ),
                    _MangaActionButton(
                      icon: Icons.download_rounded,
                      label: context.tr('Download'),
                      onPressed: onDownload,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _MangaEmptyState extends StatelessWidget {
  const _MangaEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.focusNode,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TetoBrowseStatus(
    icon: icon,
    title: title,
    message: message,
    actions: actionLabel != null && onAction != null
        ? _MangaActionButton(
            icon: Icons.arrow_forward_rounded,
            label: actionLabel!,
            focusNode: focusNode,
            onPressed: onAction,
            prominent: true,
          )
        : null,
  );
}

class _MangaActionButton extends StatelessWidget {
  const _MangaActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.prominent = false,
    this.onKeyEvent,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool prominent;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return ExcludeFocus(
      excluding: !enabled,
      child: Opacity(
        opacity: enabled ? 1 : .42,
        child: TvFocusable(
          focusNode: focusNode,
          onKeyEvent: onKeyEvent,
          autofocus: autofocus,
          enabled: enabled,
          onPressed: onPressed ?? () {},
          borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
          focusScale: 1.025,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: prominent
                ? TetoBoxStyle.decoration(
                    context.appPalette,
                    color: context.appPalette.accent,
                  )
                : TetoBoxStyle.translucentControlDecoration(context.appPalette),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: prominent
                      ? contrastForeground(context.appPalette.accent)
                      : context.appPalette.primaryText,
                ),
                if (label.isNotEmpty) ...[
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: prominent
                            ? contrastForeground(context.appPalette.accent)
                            : context.appPalette.primaryText,
                      ),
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

class _MangaIconAction extends StatelessWidget {
  const _MangaIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.focusNode,
    this.onKeyEvent,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: _MangaActionButton(
      icon: icon,
      label: '',
      onPressed: onPressed,
      focusNode: focusNode,
      onKeyEvent: onKeyEvent,
    ),
  );
}

class _MangaStatusBadge extends StatelessWidget {
  const _MangaStatusBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: context.appPalette.accent.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(
        color: context.appPalette.accent.withValues(alpha: .46),
      ),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: context.appPalette.accentBright,
        fontSize: 9,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _MangaSourceBadge extends StatelessWidget {
  const _MangaSourceBadge({required this.source});

  final StoredMangaSource source;

  @override
  Widget build(BuildContext context) => _MangaStatusBadge(label: source.name);
}

BoxDecoration _panelDecoration(
  BuildContext context, {
  double radius = 12,
  Color? borderColor,
}) => BoxDecoration(
  color: context.appPalette.surface.withValues(alpha: .90),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(
    color: borderColor ?? context.appPalette.primaryText.withValues(alpha: .10),
  ),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: .22),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ],
);

Uri? _cover(MangaPublication publication) {
  for (final image in publication.images) {
    if (image.isCover) return image.uri;
  }
  return publication.images.isEmpty ? null : publication.images.first.uri;
}

String _downloadLabel(MangaDownloadJobStatus status) => switch (status) {
  MangaDownloadJobStatus.queued => 'QUEUED',
  MangaDownloadJobStatus.resolving => 'PREPARING',
  MangaDownloadJobStatus.downloading => 'DOWNLOADING',
  MangaDownloadJobStatus.paused => 'PAUSED',
  MangaDownloadJobStatus.completed => 'AVAILABLE OFFLINE',
  MangaDownloadJobStatus.failed => 'FAILED',
  MangaDownloadJobStatus.cancelled => 'CANCELLED',
  MangaDownloadJobStatus.needsReauthorization => 'RECONNECT',
};

String _progressLabel(MangaAcquisitionProgress progress) =>
    switch (progress.phase) {
      MangaAcquisitionPhase.queued => 'QUEUED',
      MangaAcquisitionPhase.paused => 'PAUSED',
      MangaAcquisitionPhase.resolving => 'PREPARING',
      MangaAcquisitionPhase.downloading => 'DOWNLOADING',
      MangaAcquisitionPhase.extracting => 'EXTRACTING',
      MangaAcquisitionPhase.completed => 'READY',
      MangaAcquisitionPhase.failed => 'FAILED',
      MangaAcquisitionPhase.cancelled => 'CANCELLED',
    };

String _progressDescription(MangaAcquisitionProgress progress) =>
    switch (progress.phase) {
      MangaAcquisitionPhase.queued => 'Waiting to start…',
      MangaAcquisitionPhase.paused =>
        'The manga download is paused. Resume it when you are ready.',
      MangaAcquisitionPhase.resolving => 'Checking the source securely…',
      MangaAcquisitionPhase.downloading => 'Downloading manga pages…',
      MangaAcquisitionPhase.extracting => 'Checking and preparing the CBZ…',
      MangaAcquisitionPhase.completed => 'Ready to read.',
      MangaAcquisitionPhase.failed => 'The manga download failed.',
      MangaAcquisitionPhase.cancelled => 'The manga download was cancelled.',
    };

bool _isActiveDownload(MangaDownloadJobStatus status) => switch (status) {
  MangaDownloadJobStatus.queued ||
  MangaDownloadJobStatus.resolving ||
  MangaDownloadJobStatus.downloading => true,
  _ => false,
};

String _mangaDownloadJobId(MangaReaderRequest request) =>
    _mangaDownloadJobIdFromParts(
      request.sourceId,
      request.publicationId,
      request.chapterId,
    );

String _mangaDownloadJobIdFromParts(
  String sourceId,
  String publicationId,
  String chapterId,
) =>
    'manga.${sha256.convert(utf8.encode('$sourceId\n$publicationId\n$chapterId')).toString().substring(0, 48)}';

IconData _downloadIcon(MangaDownloadJobStatus status) => switch (status) {
  MangaDownloadJobStatus.queued => Icons.schedule_rounded,
  MangaDownloadJobStatus.resolving => Icons.manage_search_rounded,
  MangaDownloadJobStatus.downloading => Icons.downloading_rounded,
  MangaDownloadJobStatus.paused => Icons.pause_circle_outline_rounded,
  MangaDownloadJobStatus.completed => Icons.download_done_rounded,
  MangaDownloadJobStatus.failed => Icons.error_outline_rounded,
  MangaDownloadJobStatus.cancelled => Icons.cancel_outlined,
  MangaDownloadJobStatus.needsReauthorization => Icons.key_off_rounded,
};
