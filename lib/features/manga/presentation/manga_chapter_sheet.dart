import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/application/manga_continue_policy.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/domain/manga_extension_models.dart';
import 'package:anime_tv/features/manga/domain/manga_chapter_access_exception.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:anime_tv/features/manga/presentation/manga_details_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Source chapter browsing, with profile-local status and explicit downloads.
/// Display filters never alter the reading-order list passed to [onRead].
class MangaChapterSheet extends ConsumerStatefulWidget {
  const MangaChapterSheet({
    required this.title,
    required this.initiallyInLibrary,
    required this.loadChapters,
    required this.onRead,
    required this.onDownload,
    required this.onDownloadMany,
    required this.onLibrary,
    this.expectedController,
    this.fullScreen = false,
    this.metadata,
    this.downloads = const [],
    super.key,
  });

  final MangaExtensionTitle title;
  final bool initiallyInLibrary;
  final Future<List<MangaExtensionChapter>> Function() loadChapters;
  final FutureOr<void> Function(
    MangaExtensionChapter chapter,
    List<MangaExtensionChapter> fullOrderedList,
  )
  onRead;
  final FutureOr<void> Function(MangaExtensionChapter chapter) onDownload;
  final FutureOr<void> Function(List<MangaExtensionChapter> chapters)
  onDownloadMany;
  final Future<bool> Function() onLibrary;
  final MangaExtensionController? expectedController;
  final bool fullScreen;
  final MangaExtensionMetadata? Function()? metadata;
  final List<MangaDownloadJob> downloads;

  @override
  ConsumerState<MangaChapterSheet> createState() => _MangaChapterSheetState();
}

class _MangaChapterSheetState extends ConsumerState<MangaChapterSheet> {
  late final MangaExtensionController _controller;
  late bool _inLibrary;
  List<MangaExtensionChapter> _ordered = const [];
  Map<String, MangaReadingProgress> _history = const {};
  MangaReadingProgress? _lastRead;
  bool _loading = true;
  bool _loadFailed = false;
  bool _historyLoading = true;
  bool _historyFailed = false;
  bool _libraryBusy = false;
  bool _openBusy = false;
  bool _downloadBusy = false;
  bool _descending = false;
  bool _unreadOnly = false;
  bool _bookmarksOnly = false;
  bool _showOptions = false;
  String? _operationError;
  final Set<String> _statusBusy = {};
  int _loadGeneration = 0;
  int _historyGeneration = 0;
  final _scrollController = ScrollController();
  final _closeFocus = FocusNode(debugLabel: 'manga.chapters.close');
  final _synopsisFocus = FocusNode(debugLabel: 'manga.chapters.synopsis');
  final _continueFocus = FocusNode(debugLabel: 'manga.chapters.continue');
  final _libraryFocus = FocusNode(debugLabel: 'manga.chapters.library');
  final _optionsFocus = FocusNode(debugLabel: 'manga.chapters.options');
  final _optionFocus = [
    for (var i = 0; i < 5; i++)
      FocusNode(debugLabel: 'manga.chapters.option.$i'),
  ];
  final _rowFocus = <String, FocusNode>{};
  final _rowKeys = <String, GlobalKey>{};
  final _listKey = GlobalKey();
  List<MangaExtensionChapter> _visibleChapters = const [];
  bool _mountingRow = false;
  MangaExtensionMetadata? _metadata;
  bool _descriptionLoading = false;
  int _descriptionGeneration = 0;
  bool _focusedInitialAction = false;

  void _focusInitialAction() {
    if (!widget.fullScreen ||
        _focusedInitialAction ||
        _loading ||
        _historyLoading ||
        !ref.read(isTelevisionProvider)) {
      return;
    }
    _focusedInitialAction = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sameProfile &&
          _continueFocus.context != null &&
          _continueChapter != null) {
        requestTvFocusAndReveal(_continueFocus);
      }
    });
  }

  @override
  void dispose() {
    _descriptionGeneration++;
    _scrollController.dispose();
    _closeFocus.dispose();
    _synopsisFocus.dispose();
    _continueFocus.dispose();
    _libraryFocus.dispose();
    _optionsFocus.dispose();
    for (final node in _optionFocus) {
      node.dispose();
    }
    for (final node in _rowFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _chapterFocus(MangaExtensionChapter chapter, int action) =>
      _rowFocus.putIfAbsent(
        '${chapter.id}\n$action',
        () => FocusNode(debugLabel: 'manga.chapters.${chapter.id}.$action'),
      );

  void _focusChapter(int index, int action, {int? from}) {
    if (_mountingRow || index < 0 || index >= _visibleChapters.length) return;
    final node = _chapterFocus(_visibleChapters[index], action);
    if (node.context == null && _scrollController.hasClients) {
      final row = from == null
          ? _listKey.currentContext?.findRenderObject()
          : _rowKeys[_visibleChapters[from].id]?.currentContext
                ?.findRenderObject();
      if (row == null) return;
      final offset = RenderAbstractViewport.of(
        row,
      ).getOffsetToReveal(row, 0).offset;
      final delta = from != null && row is RenderBox
          ? (index - from) * row.size.height
          : 0.0;
      _mountingRow = true;
      _scrollController.jumpTo(
        (offset + delta).clamp(0.0, _scrollController.position.maxScrollExtent),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mountingRow = false;
        if (mounted) {
          requestTvFocusAndReveal(
            node,
            towardEnd: from == null || index > from,
          );
        }
      });
    } else {
      requestTvFocusAndReveal(node, towardEnd: from == null || index > from);
    }
  }

  KeyEventResult _chapterNavigation(int index, int action, KeyEvent event) =>
      handleTvDirectionalFocusEvent(
        event,
        TvDirectionalFocusCallbacks(
          left: () => _focusChapter(index, (action - 1).clamp(0, 3)),
          right: () => _focusChapter(index, (action + 1).clamp(0, 3)),
          up: () {
            if (index == 0) {
              requestTvFocusAndReveal(
                _continueChapter == null ? _closeFocus : _continueFocus,
              );
            } else {
              _focusChapter(index - 1, action, from: index);
            }
          },
          down: () => _focusChapter(index + 1, action, from: index),
        ),
      );

  KeyEventResult _optionNavigation(int index, KeyEvent event) =>
      handleTvDirectionalFocusEvent(
        event,
        TvDirectionalFocusCallbacks(
          left: () => requestTvFocusAndReveal(
            _optionFocus[index == 0 || index == 3 ? index : index - 1],
          ),
          right: () => requestTvFocusAndReveal(
            _optionFocus[index == 2 || index == 4 ? index : index + 1],
          ),
          up: () => requestTvFocusAndReveal(
            index < 3
                ? [
                    _libraryFocus,
                    _continueChapter == null ? _libraryFocus : _continueFocus,
                    _optionsFocus,
                  ][index]
                : _optionFocus[index - 3],
          ),
          down: () => index < 3
              ? requestTvFocusAndReveal(_optionFocus[index == 0 ? 3 : 4])
              : _focusChapter(0, 0),
        ),
      );

  @override
  void initState() {
    super.initState();
    _controller =
        widget.expectedController ??
        ref.read(mangaExtensionControllerProvider.notifier);
    _inLibrary = widget.initiallyInLibrary;
    _metadata = widget.title.metadata;
    unawaited(_loadChapters());
    unawaited(_refreshHistory());
  }

  bool get _sameProfile =>
      mounted &&
      _controller.mounted &&
      identical(
        ref.read(mangaExtensionControllerProvider.notifier),
        _controller,
      );

  bool _checkProfile() {
    if (_sameProfile) return true;
    if (mounted) {
      setState(() {
        _operationError = 'Profile changed. Close and reopen this manga.';
      });
    }
    return false;
  }

  String _chapterKey(MangaExtensionChapter chapter) => mangaExtensionChapterId(
    widget.title.providerId,
    widget.title.id,
    chapter.id,
  );

  MangaReadingProgress? _progress(MangaExtensionChapter chapter) =>
      _history[_chapterKey(chapter)];

  bool get _statusAvailable => !_historyLoading && !_historyFailed;

  Future<void> _loadChapters() async {
    if (!_checkProfile()) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final chapters = await widget.loadChapters();
      if (!_sameProfile || generation != _loadGeneration) return;
      setState(() {
        _ordered = List.unmodifiable(orderedMangaChapters(chapters));
        _metadata = widget.metadata?.call() ?? widget.title.metadata;
        _loading = false;
      });
      _focusInitialAction();
      unawaited(_loadDescription());
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
      unawaited(_loadDescription());
    }
  }

  Future<void> _loadDescription() async {
    if (!_sameProfile ||
        _descriptionLoading ||
        _metadata?.description?.trim().isNotEmpty == true) {
      return;
    }
    final generation = ++_descriptionGeneration;
    setState(() => _descriptionLoading = true);
    try {
      final result = await ref
          .read(mangaSynopsisClientProvider)
          .lookup(widget.title);
      if (!_sameProfile || generation != _descriptionGeneration) return;
      if (_metadata?.description?.trim().isNotEmpty != true && result != null) {
        setState(
          () => _metadata = MangaExtensionMetadata(
            description: result.description,
            descriptionSource: result.descriptionSource,
            author: _metadata?.author,
            artist: _metadata?.artist,
            genre: _metadata?.genre,
            statusLabel: _metadata?.statusLabel,
          ),
        );
      }
    } catch (_) {
      // Description lookup must never block chapters, reveal URLs, or change identity.
    } finally {
      if (_sameProfile && generation == _descriptionGeneration) {
        setState(() => _descriptionLoading = false);
      }
    }
  }

  Future<void> _refreshHistory() async {
    if (!_checkProfile()) return;
    final generation = ++_historyGeneration;
    setState(() {
      _historyLoading = true;
      _historyFailed = false;
    });
    try {
      final results = await Future.wait<Object?>([
        _controller.chapterHistory(widget.title),
        _controller.lastRead(widget.title),
      ]);
      if (!_sameProfile || generation != _historyGeneration) return;
      final rows = results[0]! as List<MangaReadingProgress>;
      setState(() {
        _history = {for (final row in rows) row.chapterId: row};
        _lastRead = results[1] as MangaReadingProgress?;
        _historyLoading = false;
      });
      _focusInitialAction();
    } catch (_) {
      if (!mounted || generation != _historyGeneration) return;
      setState(() {
        _historyLoading = false;
        _historyFailed = true;
      });
    }
  }

  MangaExtensionChapter? get _continueChapter {
    if (!_statusAvailable) return null;
    final selected = selectMangaContinueChapter(
      orderedChapterIds: _ordered.map(_chapterKey).toList(),
      history: _history.values,
      lastRead: _lastRead,
    );
    return _ordered
        .where((chapter) => _chapterKey(chapter) == selected)
        .firstOrNull;
  }

  List<MangaExtensionChapter> _nextUnread(int maximum) {
    final next = _continueChapter;
    if (next == null) return const [];
    return List.unmodifiable(
      _ordered
          .skip(_ordered.indexOf(next))
          .where((chapter) => !(_progress(chapter)?.completed ?? false))
          .take(maximum),
    );
  }

  Future<void> _toggleLibrary() async {
    if (_libraryBusy || !_checkProfile()) return;
    setState(() {
      _libraryBusy = true;
      _operationError = null;
    });
    try {
      final saved = await widget.onLibrary();
      if (_sameProfile) setState(() => _inLibrary = saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _operationError = 'Your library could not be updated. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _libraryBusy = false);
    }
  }

  Future<void> _read(MangaExtensionChapter chapter) async {
    if (_openBusy || !_checkProfile()) return;
    final returnFocus = FocusManager.instance.primaryFocus;
    setState(() {
      _openBusy = true;
      _operationError = null;
    });
    try {
      await widget.onRead(chapter, _ordered);
      if (_sameProfile) await _refreshHistory();
    } catch (error) {
      if (mounted) {
        setState(() {
          _operationError = error is MangaChapterAccessException
              ? error.message
              : 'This chapter could not be opened. Check the source and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _openBusy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_sameProfile && returnFocus?.context != null) {
            requestTvFocusAndReveal(returnFocus!);
          }
        });
      }
    }
  }

  Future<void> _download(
    List<MangaExtensionChapter> chapters, {
    bool batch = false,
  }) async {
    if (_downloadBusy || chapters.isEmpty || !_checkProfile()) return;
    setState(() {
      _downloadBusy = true;
      _operationError = null;
    });
    try {
      if (batch) {
        await widget.onDownloadMany(List.unmodifiable(chapters.take(10)));
      } else {
        await widget.onDownload(chapters.first);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _operationError = error is MangaChapterAccessException
              ? error.message
              : 'Downloads could not be queued. Check the source and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _downloadBusy = false);
    }
  }

  Future<void> _setStatus(
    MangaExtensionChapter chapter, {
    required bool bookmark,
  }) async {
    if (!_statusAvailable ||
        _statusBusy.contains(chapter.id) ||
        !_checkProfile()) {
      return;
    }
    final old = _progress(chapter);
    setState(() {
      _statusBusy.add(chapter.id);
      _operationError = null;
    });
    try {
      if (bookmark) {
        await _controller.bookmark(
          widget.title,
          chapter,
          bookmarked: !(old?.bookmarked ?? false),
        );
      } else {
        await _controller.markRead(
          widget.title,
          chapter,
          completed: !(old?.completed ?? false),
        );
      }
      if (_sameProfile) await _refreshHistory();
    } catch (_) {
      if (mounted) {
        setState(() {
          _operationError = 'Chapter status could not be saved. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _statusBusy.remove(chapter.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _ordered
        .where(
          (chapter) =>
              (!_unreadOnly || !(_progress(chapter)?.completed ?? false)) &&
              (!_bookmarksOnly || (_progress(chapter)?.bookmarked ?? false)),
        )
        .toList(growable: false);
    final displayed = _descending
        ? filtered.reversed.toList(growable: false)
        : filtered;
    _visibleChapters = displayed;
    final television = ref.watch(isTelevisionProvider);
    final next = _continueChapter;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: widget.fullScreen
              ? const BoxConstraints.expand()
              : const BoxConstraints(maxWidth: 1120, maxHeight: 900),
          child: Material(
            color: widget.fullScreen
                ? context.appPalette.background
                : TetoBoxStyle.fill(context.appPalette),
            shape: widget.fullScreen
                ? null
                : RoundedRectangleBorder(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(TetoBoxStyle.radius),
                    ),
                    side: BorderSide(
                      color: TetoBoxStyle.outline(context.appPalette),
                    ),
                  ),
            clipBehavior: Clip.antiAlias,
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: Focus(
                onKeyEvent: (_, event) {
                  if (event is KeyDownEvent &&
                      (event.logicalKey == LogicalKeyboardKey.escape ||
                          event.logicalKey == LogicalKeyboardKey.goBack)) {
                    Navigator.of(context).maybePop();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                      child: Row(
                        children: [
                          if (!widget.fullScreen)
                            Expanded(
                              child: Text(
                                context.tr(
                                  widget.fullScreen ? 'Manga' : 'Chapters',
                                ),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          _ChapterAction(
                            label: context.tr(
                              widget.fullScreen ? 'Back' : 'Close',
                            ),
                            icon: widget.fullScreen
                                ? Icons.arrow_back_rounded
                                : Icons.close_rounded,
                            focusNode: _closeFocus,
                            onKeyEvent: television
                                ? (_, event) => handleTvDirectionalFocusEvent(
                                    event,
                                    TvDirectionalFocusCallbacks(
                                      down: () => requestTvFocusAndReveal(
                                        _synopsisFocus.context != null
                                            ? _synopsisFocus
                                            : next == null
                                            ? _libraryFocus
                                            : _continueFocus,
                                      ),
                                      right: () {},
                                      up: () {},
                                    ),
                                  )
                                : null,
                            autofocus:
                                _loading || _loadFailed || _ordered.isEmpty,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          if (widget.fullScreen) ...[
                            const SizedBox(width: 16),
                            Icon(
                              Icons.menu_book_rounded,
                              color: context.appPalette.accentBright,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                context.tr('Manga'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: CustomScrollView(
                        key: const ValueKey('manga-chapter-scroll'),
                        controller: _scrollController,
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _header(context),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      _ChapterAction(
                                        key: const ValueKey(
                                          'manga-chapter-library',
                                        ),
                                        label: context.tr(
                                          _libraryBusy
                                              ? 'Updating…'
                                              : _inLibrary
                                              ? 'Remove from library'
                                              : 'Add to library',
                                        ),
                                        icon: _inLibrary
                                            ? Icons.library_add_check_rounded
                                            : Icons.library_add_rounded,
                                        focusNode: _libraryFocus,
                                        onKeyEvent: television
                                            ? (
                                                _,
                                                event,
                                              ) => handleTvDirectionalFocusEvent(
                                                event,
                                                TvDirectionalFocusCallbacks(
                                                  down: () => _showOptions
                                                      ? requestTvFocusAndReveal(
                                                          _optionFocus[0],
                                                        )
                                                      : _focusChapter(0, 0),
                                                  up: () =>
                                                      requestTvFocusAndReveal(
                                                        _synopsisFocus
                                                                    .context !=
                                                                null
                                                            ? _synopsisFocus
                                                            : _closeFocus,
                                                      ),
                                                  left: () {},
                                                  right: next == null
                                                      ? () =>
                                                            requestTvFocusAndReveal(
                                                              _optionsFocus,
                                                            )
                                                      : () =>
                                                            requestTvFocusAndReveal(
                                                              _continueFocus,
                                                            ),
                                                ),
                                              )
                                            : null,
                                        onPressed: _libraryBusy
                                            ? null
                                            : _toggleLibrary,
                                      ),
                                      if (next != null)
                                        _ChapterAction(
                                          key: const ValueKey(
                                            'manga-chapter-continue',
                                          ),
                                          label: _lastRead == null
                                              ? context.tr('Read now')
                                              : '${context.tr('Continue reading')} · ${context.tr('Ch. {chapter}', {'chapter': next.chapter})}',
                                          icon: Icons.auto_stories_rounded,
                                          prominent: true,
                                          autofocus: true,
                                          focusNode: _continueFocus,
                                          onKeyEvent: television
                                              ? (
                                                  _,
                                                  event,
                                                ) => handleTvDirectionalFocusEvent(
                                                  event,
                                                  TvDirectionalFocusCallbacks(
                                                    down: () => _showOptions
                                                        ? requestTvFocusAndReveal(
                                                            _optionFocus[1],
                                                          )
                                                        : _focusChapter(0, 0),
                                                    up: () =>
                                                        requestTvFocusAndReveal(
                                                          _synopsisFocus
                                                                      .context !=
                                                                  null
                                                              ? _synopsisFocus
                                                              : _closeFocus,
                                                        ),
                                                    left: () =>
                                                        requestTvFocusAndReveal(
                                                          _libraryFocus,
                                                        ),
                                                    right: () =>
                                                        requestTvFocusAndReveal(
                                                          _optionsFocus,
                                                        ),
                                                  ),
                                                )
                                              : null,
                                          onPressed: _openBusy
                                              ? null
                                              : () => _read(next),
                                        ),
                                      if (!_loading &&
                                          !_loadFailed &&
                                          _ordered.isNotEmpty)
                                        _ChapterAction(
                                          key: const ValueKey(
                                            'manga-chapter-options',
                                          ),
                                          label: context.tr('Chapter options'),
                                          icon: Icons.tune_rounded,
                                          selected: _showOptions,
                                          focusNode: _optionsFocus,
                                          onPressed: () => setState(
                                            () => _showOptions = !_showOptions,
                                          ),
                                          onKeyEvent: television
                                              ? (
                                                  _,
                                                  event,
                                                ) => handleTvDirectionalFocusEvent(
                                                  event,
                                                  TvDirectionalFocusCallbacks(
                                                    left: () =>
                                                        requestTvFocusAndReveal(
                                                          next == null
                                                              ? _libraryFocus
                                                              : _continueFocus,
                                                        ),
                                                    right: () {},
                                                    up: () =>
                                                        requestTvFocusAndReveal(
                                                          _synopsisFocus
                                                                      .context !=
                                                                  null
                                                              ? _synopsisFocus
                                                              : _closeFocus,
                                                        ),
                                                    down: () => _showOptions
                                                        ? requestTvFocusAndReveal(
                                                            _optionFocus[2],
                                                          )
                                                        : _focusChapter(0, 0),
                                                  ),
                                                )
                                              : null,
                                        ),
                                    ],
                                  ),
                                  if (next != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Text(
                                        next.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: context.appPalette.mutedText,
                                        ),
                                      ),
                                    ),
                                  if (_operationError case final error?)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Semantics(
                                        liveRegion: true,
                                        child: Text(
                                          context.tr(error),
                                          style: TextStyle(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.error,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_historyFailed)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: _message(
                                        context,
                                        'Reading status could not be loaded. Retry before using progress filters or batch downloads.',
                                        retry: _refreshHistory,
                                        retryKey: 'manga-chapter-history-retry',
                                      ),
                                    ),
                                  if (!_loading &&
                                      !_loadFailed &&
                                      _ordered.isNotEmpty) ...[
                                    if (_showOptions) ...[
                                      const SizedBox(height: 16),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          _ChapterAction(
                                            key: const ValueKey(
                                              'manga-chapter-sort',
                                            ),
                                            label: context.tr(
                                              _descending
                                                  ? 'Descending'
                                                  : 'Ascending',
                                            ),
                                            icon: Icons.sort_rounded,
                                            focusNode: _optionFocus[0],
                                            onKeyEvent: television
                                                ? (_, event) =>
                                                      _optionNavigation(
                                                        0,
                                                        event,
                                                      )
                                                : null,
                                            onPressed: () => setState(
                                              () => _descending = !_descending,
                                            ),
                                          ),
                                          _ChapterAction(
                                            key: const ValueKey(
                                              'manga-chapter-unread-filter',
                                            ),
                                            label: context.tr('Unread only'),
                                            icon: Icons.visibility_off_outlined,
                                            selected: _unreadOnly,
                                            focusNode: _optionFocus[1],
                                            onKeyEvent: television
                                                ? (_, event) =>
                                                      _optionNavigation(
                                                        1,
                                                        event,
                                                      )
                                                : null,
                                            onPressed: _statusAvailable
                                                ? () => setState(
                                                    () => _unreadOnly =
                                                        !_unreadOnly,
                                                  )
                                                : null,
                                          ),
                                          _ChapterAction(
                                            key: const ValueKey(
                                              'manga-chapter-bookmarks-filter',
                                            ),
                                            label: context.tr('Bookmarks only'),
                                            icon: Icons.bookmarks_outlined,
                                            selected: _bookmarksOnly,
                                            focusNode: _optionFocus[2],
                                            onKeyEvent: television
                                                ? (_, event) =>
                                                      _optionNavigation(
                                                        2,
                                                        event,
                                                      )
                                                : null,
                                            onPressed: _statusAvailable
                                                ? () => setState(
                                                    () => _bookmarksOnly =
                                                        !_bookmarksOnly,
                                                  )
                                                : null,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          for (final count in [5, 10])
                                            _ChapterAction(
                                              key: ValueKey(
                                                'manga-chapter-download-$count',
                                              ),
                                              label: context.tr(
                                                count == 5
                                                    ? 'Download next 5 unread'
                                                    : 'Download next 10 unread',
                                              ),
                                              icon: Icons
                                                  .download_for_offline_outlined,
                                              focusNode:
                                                  _optionFocus[count == 5
                                                      ? 3
                                                      : 4],
                                              onKeyEvent: television
                                                  ? (_, event) =>
                                                        _optionNavigation(
                                                          count == 5 ? 3 : 4,
                                                          event,
                                                        )
                                                  : null,
                                              onPressed:
                                                  _downloadBusy ||
                                                      !_statusAvailable ||
                                                      next == null
                                                  ? null
                                                  : () => _download(
                                                      _nextUnread(count),
                                                      batch: true,
                                                    ),
                                            ),
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                          context.tr('{count} chapters', {
                                            'count': displayed.length,
                                          }),
                                        ),
                                        if (_unreadOnly)
                                          _badge(
                                            context,
                                            'Unread only',
                                            Icons.visibility_off_outlined,
                                          ),
                                        if (_bookmarksOnly)
                                          _badge(
                                            context,
                                            'Bookmarks only',
                                            Icons.bookmarks_outlined,
                                          ),
                                      ],
                                    ),
                                    if (_statusAvailable && next == null)
                                      Text(context.tr('All chapters read')),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (_loading || _historyLoading)
                            const SliverToBoxAdapter(
                              child: LinearProgressIndicator(),
                            ),
                          if (_loadFailed)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: _message(
                                  context,
                                  'This manga source could not load its chapters.',
                                  retry: _loadChapters,
                                  retryKey: 'manga-chapter-load-retry',
                                ),
                              ),
                            ),
                          if (!_loading && !_loadFailed && displayed.isEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  context.tr(
                                    _ordered.isEmpty
                                        ? 'No chapters found'
                                        : 'No chapters match these filters.',
                                  ),
                                ),
                              ),
                            ),
                          SliverPadding(
                            key: _listKey,
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            sliver: SliverList.builder(
                              itemCount: _loading || _loadFailed
                                  ? 0
                                  : displayed.length,
                              itemBuilder: (context, index) =>
                                  _chapterRow(context, displayed[index], index),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => MangaDetailsHeader(
    title: widget.title.title,
    cover: MangaArtwork(
      uri: widget.title.image,
      resource: widget.title.imageResource,
      headers: widget.title.imageHeaders,
      fallbackTitle: widget.title.title,
      fallbackLanguage: widget.title.language,
      fallbackSynonyms: widget.title.synonyms,
      fallbackYear: widget.title.year,
      cacheWidth: 450,
    ),
    subtitle:
        '${widget.title.providerName} • ${widget.title.language.toUpperCase()}'
        '${widget.title.year == null ? '' : ' • ${widget.title.year}'}'
        '${_metadata?.statusLabel == null ? '' : ' • ${context.tr(_metadata!.statusLabel!)}'}',
    description: _metadata?.description,
    descriptionLoading: _loading || _descriptionLoading,
    descriptionSource: _metadata?.descriptionSource,
    author: _metadata?.author,
    artist: _metadata?.artist,
    genre: _metadata?.genre,
    synopsisFocusNode: _synopsisFocus,
    onSynopsisKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
      event,
      TvDirectionalFocusCallbacks(
        up: () => requestTvFocusAndReveal(_closeFocus),
        down: () => requestTvFocusAndReveal(
          _continueChapter == null ? _libraryFocus : _continueFocus,
        ),
      ),
    ),
  );
  Widget _message(
    BuildContext context,
    String message, {
    required VoidCallback retry,
    required String retryKey,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.tr(message)),
      const SizedBox(height: 10),
      _ChapterAction(
        key: ValueKey(retryKey),
        label: context.tr('Retry'),
        icon: Icons.refresh_rounded,
        onPressed: retry,
      ),
    ],
  );

  Widget _chapterRow(
    BuildContext context,
    MangaExtensionChapter chapter,
    int index,
  ) {
    final television = ref.watch(isTelevisionProvider);
    FocusOnKeyEventCallback? navigation(int action) => television
        ? (_, event) => _chapterNavigation(index, action, event)
        : null;
    final progress = _progress(chapter);
    final downloaded = widget.downloads.any(
      (job) =>
          job.sourceId == mangaExtensionSourceId(widget.title.providerId) &&
          job.entryId ==
              mangaExtensionEntryId(widget.title.providerId, widget.title.id) &&
          job.chapterId == _chapterKey(chapter) &&
          job.status == MangaDownloadJobStatus.completed,
    );
    final read = progress?.completed ?? false;
    final bookmarked = progress?.bookmarked ?? false;
    final busy = _statusBusy.contains(chapter.id) || !_statusAvailable;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          chapter.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (chapter.scanlator case final group?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              group,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.appPalette.mutedText),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            if (_statusAvailable)
              _badge(
                context,
                read ? 'Already read' : 'Unread',
                read
                    ? Icons.check_circle_outline
                    : Icons.radio_button_unchecked,
              ),
            if (_statusAvailable && bookmarked)
              _badge(context, 'Bookmarked', Icons.bookmark_rounded),
            if (downloaded)
              _badge(context, 'Downloaded', Icons.download_done_rounded),
            if (_statusAvailable && !read && (progress?.pageCount ?? 0) > 0)
              Text(
                context.tr('Page {page} of {total}', {
                  'page': progress!.pageIndex + 1,
                  'total': progress.pageCount!,
                }),
                style: TextStyle(color: context.appPalette.mutedText),
              ),
          ],
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ChapterAction(
          key: ValueKey('manga-chapter-read-${chapter.id}'),
          label: context.tr('Read'),
          icon: Icons.auto_stories_rounded,
          prominent: true,
          focusNode: _chapterFocus(chapter, 0),
          onKeyEvent: navigation(0),
          onPressed: _openBusy ? null : () => _read(chapter),
        ),
        _ChapterAction(
          key: ValueKey('manga-chapter-download-${chapter.id}'),
          label: context.tr('Download'),
          icon: Icons.download_rounded,
          focusNode: _chapterFocus(chapter, 1),
          onKeyEvent: navigation(1),
          onPressed: _downloadBusy ? null : () => _download([chapter]),
        ),
        _ChapterAction(
          key: ValueKey('manga-chapter-status-${chapter.id}'),
          label: context.tr(read ? 'Mark unread' : 'Mark read'),
          icon: read ? Icons.remove_done_rounded : Icons.done_all_rounded,
          compact: television,
          focusNode: _chapterFocus(chapter, 2),
          onKeyEvent: navigation(2),
          onPressed: busy ? null : () => _setStatus(chapter, bookmark: false),
        ),
        _ChapterAction(
          key: ValueKey('manga-chapter-bookmark-${chapter.id}'),
          label: context.tr(bookmarked ? 'Remove bookmark' : 'Bookmark'),
          icon: bookmarked
              ? Icons.bookmark_remove_outlined
              : Icons.bookmark_add_outlined,
          compact: television,
          focusNode: _chapterFocus(chapter, 3),
          onKeyEvent: navigation(3),
          onPressed: busy ? null : () => _setStatus(chapter, bookmark: true),
        ),
      ],
    );
    return KeyedSubtree(
      key: _rowKeys.putIfAbsent(chapter.id, () => GlobalKey()),
      child: Container(
        key: ValueKey('manga-chapter-row-${chapter.id}'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.all(television ? 12 : 14),
        decoration: BoxDecoration(
          color: context.appPalette.primaryText.withValues(alpha: .035),
          border: Border.all(
            color: context.appPalette.primaryText.withValues(alpha: .1),
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < (television ? 700 : 900) ||
                MediaQuery.textScalerOf(context).scale(1) > 1.5) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [info, const SizedBox(height: 14), actions],
              );
            }
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 20),
                if (television) actions else Expanded(flex: 3, child: actions),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, String label, IconData icon) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: context.appPalette.mutedText),
      const SizedBox(width: 5),
      Text(
        context.tr(label),
        style: TextStyle(fontSize: 12, color: context.appPalette.mutedText),
      ),
    ],
  );
}

class _ChapterAction extends StatelessWidget {
  const _ChapterAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.prominent = false,
    this.selected = false,
    this.autofocus = false,
    this.compact = false,
    this.focusNode,
    this.onKeyEvent,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool prominent;
  final bool selected;
  final bool autofocus;
  final bool compact;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final active = prominent || selected;
    final foreground = active
        ? contrastForeground(context.appPalette.accent)
        : context.appPalette.primaryText;
    return Tooltip(
      message: label,
      child: Semantics(
        label: compact ? label : null,
        button: compact,
        excludeSemantics: compact,
        selected: selected,
        child: TvFocusable(
          autofocus: autofocus,
          focusNode: focusNode,
          onKeyEvent: onKeyEvent,
          enabled: onPressed != null,
          focusScale: 1.015,
          borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
          onPressed: onPressed ?? () {},
          onFocusChanged: (focused) {
            if (focused) {
              unawaited(
                Scrollable.ensureVisible(
                  context,
                  duration: const Duration(milliseconds: 140),
                  alignmentPolicy:
                      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                ),
              );
            }
          },
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 100),
            opacity: onPressed == null ? .45 : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 46, minWidth: 46),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: active
                  ? TetoBoxStyle.decoration(
                      context.appPalette,
                      color: context.appPalette.accent,
                    )
                  : TetoBoxStyle.translucentControlDecoration(
                      context.appPalette,
                    ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 19, color: foreground),
                  if (!compact) const SizedBox(width: 8),
                  if (!compact)
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: foreground,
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
}
