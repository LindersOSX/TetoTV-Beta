import 'dart:math' as math;
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/features/manga/domain/manga_page_bookmark.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:flutter/material.dart';

class MangaReaderDestination {
  const MangaReaderDestination(this.chapterId, {this.bookmark});
  final String chapterId;
  final MangaPageBookmark? bookmark;
}

/// A single reader control for chapter jumps and exact-page anchors.
/// Header/close stay reachable while long lists scroll independently.
class MangaReaderLibrarySheet extends StatefulWidget {
  const MangaReaderLibrarySheet({
    required this.request,
    required this.pageIndex,
    required this.bookmarks,
    required this.onToggleBookmark,
    super.key,
  });
  final MangaReaderRequest request;
  final int pageIndex;
  final List<MangaPageBookmark> bookmarks;
  final Future<List<MangaPageBookmark>> Function() onToggleBookmark;
  @override
  State<MangaReaderLibrarySheet> createState() =>
      _MangaReaderLibrarySheetState();
}

class _MangaReaderLibrarySheetState extends State<MangaReaderLibrarySheet> {
  late List<MangaPageBookmark> _bookmarks = widget.bookmarks;
  bool _savedPages = false;
  bool _busy = false;
  ScrollController? _chapterScroll;
  @override
  void dispose() {
    _chapterScroll?.dispose();
    super.dispose();
  }

  String? _error;
  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final marked = _bookmarks.any(
      (b) =>
          b.chapterId == request.chapterId && b.pageIndex == widget.pageIndex,
    );
    final chapterExtent = math.max(
      88.0,
      MediaQuery.textScalerOf(context).scale(16) * 2.6 + 24,
    );
    final currentChapter = request.chapters.indexWhere(
      (c) => c.id == request.chapterId,
    );
    _chapterScroll ??= ScrollController(
      initialScrollOffset: math.max(0, currentChapter) * chapterExtent,
    );
    final canPick =
        request.resolveChapter != null && request.chapters.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: math.min(680, MediaQuery.sizeOf(context).height * .88),
          ),
          child: Material(
            color: context.appPalette.surface,
            shape: TetoBoxStyle.shape(context.appPalette),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Chapters & bookmarks'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        autofocus: true,
                        tooltip: context.tr('Close'),
                        key: const ValueKey('manga-library-close'),
                        style: ButtonStyle(
                          side: WidgetStateProperty.resolveWith(
                            (states) => BorderSide(
                              width: 2,
                              color: states.contains(WidgetState.focused)
                                  ? context.appPalette.focusRing
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('manga-bookmark-page'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() {
                                    _busy = true;
                                    _error = null;
                                  });
                                  try {
                                    final updated = await widget
                                        .onToggleBookmark();
                                    if (mounted) {
                                      setState(() => _bookmarks = updated);
                                    }
                                  } catch (_) {
                                    if (mounted) {
                                      setState(
                                        () => _error =
                                            'This bookmark could not be saved. Try again.',
                                      );
                                    }
                                  } finally {
                                    if (mounted) setState(() => _busy = false);
                                  }
                                },
                          icon: Icon(
                            marked
                                ? Icons.bookmark_remove_rounded
                                : Icons.bookmark_add_rounded,
                          ),
                          label: Text(
                            context.tr(
                              marked
                                  ? 'Remove page bookmark'
                                  : 'Bookmark this page',
                            ),
                          ),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(context.tr(_error!)),
                          ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(context.tr('Chapters')),
                              selected: !_savedPages,
                              onSelected: (_) =>
                                  setState(() => _savedPages = false),
                            ),
                            ChoiceChip(
                              label: Text(context.tr('Page bookmarks')),
                              selected: _savedPages,
                              onSelected: (_) =>
                                  setState(() => _savedPages = true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _savedPages
                      ? _bookmarks.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(
                                    context.tr('No page bookmarks yet.'),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(12),
                                itemCount: _bookmarks.length,
                                itemBuilder: (context, index) {
                                  final b = _bookmarks[index];
                                  final available =
                                      b.chapterId == request.chapterId ||
                                      (canPick &&
                                          request.chapters.any(
                                            (c) => c.id == b.chapterId,
                                          ));
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: OutlinedButton(
                                      onPressed: available
                                          ? () => Navigator.pop(
                                              context,
                                              MangaReaderDestination(
                                                b.chapterId,
                                                bookmark: b,
                                              ),
                                            )
                                          : null,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(b.chapterTitle),
                                            Text(
                                              context.tr(
                                                'Page {value1} of {value2}',
                                                {
                                                  'value1': b.pageIndex + 1,
                                                  'value2': b.pageCount,
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              )
                      : !canPick
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              context.tr(
                                'Other chapters are not available from this source.',
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _chapterScroll,
                          itemExtent: chapterExtent,
                          padding: const EdgeInsets.all(12),
                          itemCount: request.chapters.length,
                          itemBuilder: (context, index) {
                            final c = request.chapters[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: OutlinedButton.icon(
                                icon: Icon(
                                  c.id == request.chapterId
                                      ? Icons.menu_book_rounded
                                      : Icons.article_outlined,
                                ),
                                onPressed: () => Navigator.pop(
                                  context,
                                  MangaReaderDestination(c.id),
                                ),
                                label: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    c.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
