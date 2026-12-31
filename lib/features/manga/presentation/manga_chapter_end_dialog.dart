import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:flutter/material.dart';

enum MangaChapterEndAction { next, chapters, keepReading }

/// Only opened by an explicit forward action beyond the final page.
/// Arriving at the last page never hides artwork or starts another chapter.
class MangaChapterEndDialog extends StatefulWidget {
  const MangaChapterEndDialog({
    required this.title,
    required this.chapter,
    required this.hasNextChapter,
    super.key,
  });
  final String title;
  final String chapter;
  final bool hasNextChapter;

  @override
  State<MangaChapterEndDialog> createState() => _MangaChapterEndDialogState();
}

class _MangaChapterEndDialogState extends State<MangaChapterEndDialog> {
  late final _actions = [
    if (widget.hasNextChapter) MangaChapterEndAction.next,
    MangaChapterEndAction.chapters,
    MangaChapterEndAction.keepReading,
  ];
  late final _nodes = [
    for (final action in _actions)
      FocusNode(debugLabel: 'manga.end.${action.name}'),
  ];

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('manga-chapter-end-dialog'),
    shape: TetoBoxStyle.shape(context.appPalette),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 520,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.task_alt_rounded,
              size: 36,
              color: context.appPalette.accentBright,
            ),
            const SizedBox(height: 12),
            Text(
              context.tr('Chapter complete'),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              widget.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            Text(
              widget.chapter,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.appPalette.mutedText),
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < _actions.length; i++) ...[
              TvFocusable(
                key: ValueKey('manga-end-${_actions[i].name}'),
                autofocus: i == 0,
                focusNode: _nodes[i],
                focusScale: 1,
                onFocusChanged: (focused) {
                  if (focused) requestTvFocusAndReveal(_nodes[i]);
                },
                onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                  event,
                  TvDirectionalFocusCallbacks(
                    up: () => requestTvFocusAndReveal(
                      _nodes[(i - 1).clamp(0, _nodes.length - 1)],
                    ),
                    down: () => requestTvFocusAndReveal(
                      _nodes[(i + 1).clamp(0, _nodes.length - 1)],
                      towardEnd: true,
                    ),
                    left: () {},
                    right: () {},
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(_actions[i]),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TetoBoxStyle.translucentControlDecoration(
                    context.appPalette,
                  ),
                  child: Row(
                    children: [
                      Icon(switch (_actions[i]) {
                        MangaChapterEndAction.next => Icons.skip_next_rounded,
                        MangaChapterEndAction.chapters =>
                          Icons.format_list_bulleted_rounded,
                        MangaChapterEndAction.keepReading =>
                          Icons.auto_stories_rounded,
                      }),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.tr(switch (_actions[i]) {
                            MangaChapterEndAction.next => 'Next chapter',
                            MangaChapterEndAction.chapters =>
                              'Back to chapters',
                            MangaChapterEndAction.keepReading => 'Keep reading',
                          }),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i < _actions.length - 1) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    ),
  );
}
