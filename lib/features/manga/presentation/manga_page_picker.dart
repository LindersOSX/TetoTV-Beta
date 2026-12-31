import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:flutter/material.dart';

/// Lazy thumbnails reuse the reader's validated image path. Merely focusing a
/// thumbnail never changes progress; selection commits the jump.
class MangaPagePicker extends StatefulWidget {
  const MangaPagePicker({
    required this.count,
    required this.selected,
    required this.thumbnailBuilder,
    super.key,
  });
  final int count;
  final int selected;
  final IndexedWidgetBuilder thumbnailBuilder;
  @override
  State<MangaPagePicker> createState() => _MangaPagePickerState();
}

class _MangaPagePickerState extends State<MangaPagePicker> {
  final _scroll = ScrollController();
  final _close = FocusNode();
  final _nodes = <int, FocusNode>{};
  FocusNode _node(int index) => _nodes.putIfAbsent(index, () => FocusNode());
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focus(widget.selected),
    );
  }

  void _focus(int index) {
    if (!mounted || index < 0 || index >= widget.count) return;
    if (_node(index).context != null) {
      requestTvFocusAndReveal(_node(index), towardEnd: true);
      return;
    }
    if (_scroll.hasClients) {
      _scroll.jumpTo(
        (index * 104.0 - 104).clamp(0, _scroll.position.maxScrollExtent),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestTvFocusAndReveal(_node(index), towardEnd: true);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _close.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: 232,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Jump to page'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TvFocusable(
                  focusNode: _close,
                  onPressed: () => Navigator.pop(context),
                  onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                    event,
                    TvDirectionalFocusCallbacks(
                      down: () => _focus(widget.selected),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      Icons.close_rounded,
                      semanticLabel: context.tr('Close'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                key: const ValueKey('manga-page-thumbnail-strip'),
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemExtent: 104,
                itemCount: widget.count,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.all(5),
                  child: TvFocusable(
                    key: ValueKey('manga-page-thumbnail-$index'),
                    focusNode: _node(index),
                    focusScale: 1,
                    onPressed: () => Navigator.pop(context, index),
                    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                      event,
                      TvDirectionalFocusCallbacks(
                        left: () => _focus(index - 1),
                        right: () => _focus(index + 1),
                        up: _close.requestFocus,
                        down: () {},
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: ExcludeFocus(
                              child: IgnorePointer(
                                child: widget.thumbnailBuilder(context, index),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: index == widget.selected
                                ? context.appPalette.accentBright
                                : null,
                          ),
                        ),
                      ],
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
