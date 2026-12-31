import 'dart:async';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/tv/tv_shelf_focus.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'manga_poster_geometry.dart';
import 'manga_poster_caption.dart';

/// Manga-only shelf. It uses Home's poster geometry, theme and remote focus
/// controller without depending on anime history or tracker episode data.
class MangaLibraryShelf extends ConsumerStatefulWidget {
  const MangaLibraryShelf({
    required this.id,
    required this.title,
    required this.entries,
    required this.progress,
    required this.preferences,
    required this.onOpen,
    required this.onManage,
    required this.onUp,
    required this.onDown,
    required this.onLeftEdge,
    this.showReadingProgress = false,
    this.offlineEntryKeys = const {},
    super.key,
  });

  final String id;
  final String title;
  final List<MangaLibraryEntry> entries;
  final Map<String, MangaReadingProgress> progress;
  final SettingsPreferences preferences;
  final ValueChanged<MangaLibraryEntry> onOpen;
  final ValueChanged<MangaLibraryEntry> onManage;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeftEdge;
  final bool showReadingProgress;
  final Set<String> offlineEntryKeys;

  @override
  ConsumerState<MangaLibraryShelf> createState() => MangaLibraryShelfState();
}

class MangaLibraryShelfState extends ConsumerState<MangaLibraryShelf> {
  late final TvShelfFocusController _focus;
  double _width = 150;
  double _spacing = 12;

  @override
  void initState() {
    super.initState();
    _focus = TvShelfFocusController(
      debugLabel: 'manga.library.shelf.${widget.id}',
      itemCount: widget.entries.length,
    );
  }

  @override
  void didUpdateWidget(covariant MangaLibraryShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    _focus.syncItemCount(widget.entries.length);
  }

  void requestFocus() {
    _focus.requestFocus(itemExtent: _width, spacing: _spacing);
  }

  void _revealShelf() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _focus.itemCount == 0 ||
          !_focus.focusNodeAt(_focus.selectedIndex).hasFocus) {
        return;
      }
      final viewport = Scrollable.maybeOf(context, axis: Axis.vertical);
      final render = context.findRenderObject();
      if (viewport == null || render == null || !render.attached) return;
      // Only move the vertical viewport. The shelf controller independently
      // handles lazy horizontal cards, including rapid/reversed key presses.
      unawaited(
        viewport.position.ensureVisible(
          render,
          alignment: .05,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final preferences = widget.preferences;
      final geometry = mangaPosterGeometry(
        context,
        preferences,
        constraints.maxWidth,
        isTelevision: ref.watch(isTelevisionProvider),
      );
      _spacing = 12 * preferences.effectiveContentDensityScale;
      _width = geometry.width;
      _width = _width.clamp(0.0, constraints.maxWidth);
      final artworkHeight = geometry.artworkHeight;
      final captionHeight = geometry.captionHeight;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(widget.title),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  '${widget.entries.length}',
                  style: TextStyle(color: context.appPalette.mutedText),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: artworkHeight + captionHeight,
              child: ListView.separated(
                key: ValueKey('manga-library-shelf-${widget.id}'),
                controller: _focus.scrollController,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: widget.entries.length,
                separatorBuilder: (_, _) => SizedBox(width: _spacing),
                itemBuilder: (context, index) {
                  final entry = widget.entries[index];
                  final progress =
                      widget.progress['${entry.sourceId}\n${entry.entryId}'];
                  final node = _focus.focusNodeAt(index);
                  return SizedBox(
                    width: _width,
                    child: TvFocusable(
                      key: ValueKey(
                        'manga-${widget.id}-${entry.sourceId}-${entry.entryId}',
                      ),
                      focusNode: node,
                      focusScale: 1.025,
                      onFocusChanged: (focused) {
                        if (!focused) return;
                        _focus.rememberIndex(index);
                        _focus.reveal(
                          index: index,
                          itemExtent: _width,
                          spacing: _spacing,
                        );
                        _revealShelf();
                      },
                      onKeyEvent: (_, event) {
                        final horizontal = _focus.handleHorizontalKey(
                          event,
                          currentIndex: index,
                          itemExtent: _width,
                          spacing: _spacing,
                          onLeftEdge: widget.onLeftEdge,
                        );
                        if (horizontal == KeyEventResult.handled) {
                          return horizontal;
                        }
                        return handleTvDirectionalFocusEvent(
                          event,
                          TvDirectionalFocusCallbacks(
                            up: widget.onUp,
                            down: widget.onDown,
                          ),
                        );
                      },
                      onPressed: () => widget.onOpen(entry),
                      onLongPress: () => widget.onManage(entry),
                      child: Semantics(
                        label: entry.title,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            TetoBoxStyle.radius,
                          ),
                          child: ColoredBox(
                            color: context.appPalette.surface,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: artworkHeight,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      MangaArtwork(
                                        uri: entry.coverUri,
                                        fallbackTitle: entry.title,
                                        fallbackLanguage:
                                            entry.metadata['language']
                                                as String? ??
                                            'unknown',
                                        fallbackSynonyms:
                                            entry.metadata['synonyms'] is List
                                            ? (entry.metadata['synonyms']
                                                      as List)
                                                  .whereType<String>()
                                                  .take(32)
                                                  .toList()
                                            : const [],
                                        fallbackYear:
                                            entry.metadata['year'] is int
                                            ? entry.metadata['year'] as int
                                            : null,
                                        cacheWidth: 600,
                                      ),
                                      if (entry.newChapterCount > 0)
                                        Positioned(
                                          top: 8,
                                          right: 8,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: context.appPalette.accent,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '+${entry.newChapterCount}',
                                              style: TextStyle(
                                                color: contrastForeground(
                                                  context.appPalette.accent,
                                                ),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (widget.offlineEntryKeys.contains(
                                        '${entry.sourceId}\n${entry.entryId}',
                                      ))
                                        Positioned(
                                          left: 6,
                                          bottom: 6,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: Colors.black87,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 4,
                                                  ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.download_done_rounded,
                                                    size: 14,
                                                    color: context
                                                        .appPalette
                                                        .accentBright,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    context.tr('Offline'),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                MangaPosterCaption(
                                  title: entry.title,
                                  subtitle:
                                      widget.showReadingProgress &&
                                          progress != null
                                      ? context
                                            .tr('Ch. {chapter} · p. {page}', {
                                              'chapter': _chapterLabel(
                                                progress.chapterNumber,
                                              ),
                                              'page': progress.pageIndex + 1,
                                            })
                                      : entry.metadata['trackerSubtitle']
                                            is String
                                      ? entry.metadata['trackerSubtitle']
                                            as String
                                      : context.tr(_statusLabel(entry.status)),
                                  progress:
                                      widget.showReadingProgress &&
                                          progress != null
                                      ? progress.pageCount == null ||
                                                progress.pageCount! <= 0
                                            ? 0
                                            : ((progress.pageIndex + 1) /
                                                      progress.pageCount!)
                                                  .clamp(0.0, 1.0)
                                      : null,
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
          ],
        ),
      );
    },
  );
}

String _chapterLabel(double? number) => number == null
    ? '—'
    : number == number.roundToDouble()
    ? number.toInt().toString()
    : number.toString();

String _statusLabel(MangaLibraryStatus status) => switch (status) {
  MangaLibraryStatus.planToRead => 'Plan to read',
  MangaLibraryStatus.reading => 'Reading',
  MangaLibraryStatus.completed => 'Completed',
  MangaLibraryStatus.onHold => 'On hold',
  MangaLibraryStatus.dropped => 'Dropped',
};
