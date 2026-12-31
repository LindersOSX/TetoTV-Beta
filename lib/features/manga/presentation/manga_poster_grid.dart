import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'manga_poster_geometry.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/rendering.dart';

/// Remote movement follows visual rows, including lazy, offscreen rows. The
/// last row and horizontal edges never wrap back into page chrome.
class MangaPosterGrid extends ConsumerStatefulWidget {
  const MangaPosterGrid({
    required this.itemIds,
    required this.firstFocusNode,
    required this.scrollController,
    required this.onExitUp,
    required this.onExitLeft,
    required this.itemBuilder,
    super.key,
  });

  final List<String> itemIds;
  final FocusNode firstFocusNode;
  final ScrollController scrollController;
  final VoidCallback onExitUp;
  final VoidCallback onExitLeft;
  final Widget Function(BuildContext, int, FocusNode) itemBuilder;

  @override
  ConsumerState<MangaPosterGrid> createState() => _MangaPosterGridState();
}

class _MangaPosterGridState extends ConsumerState<MangaPosterGrid> {
  final _nodes = <String, FocusNode>{};
  bool _mountingTarget = false;

  FocusNode _node(int index) => index == 0
      ? widget.firstFocusNode
      : _nodes.putIfAbsent(
          widget.itemIds[index],
          () => FocusNode(debugLabel: 'manga.browse.result.$index'),
        );

  @override
  void didUpdateWidget(covariant MangaPosterGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final removed = _nodes.keys
        .where((id) => !widget.itemIds.contains(id))
        .toList();
    for (final id in removed) {
      final node = _nodes.remove(id)!;
      // Old lazy children detach at the end of this rebuild.
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
    }
  }

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _move(int from, int to, int columns, double rowStride) {
    if (_mountingTarget || from == to) return;
    final target = _node(to);
    if (target.context == null) {
      final object = _node(from).context?.findRenderObject();
      final scroll = widget.scrollController;
      if (object == null || !scroll.hasClients) return;
      final viewport = RenderAbstractViewport.of(object);
      final currentRowOffset = viewport.getOffsetToReveal(object, 0).offset;
      final nextRowOffset =
          currentRowOffset + (to ~/ columns - from ~/ columns) * rowStride;
      _mountingTarget = true;
      scroll.jumpTo(nextRowOffset.clamp(0.0, scroll.position.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mountingTarget = false;
        if (mounted) requestTvFocusAndReveal(target, towardEnd: to > from);
      });
    } else {
      requestTvFocusAndReveal(target, towardEnd: to > from);
    }
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final preferences = ref.watch(settingsPreferencesProvider);
      final gap = 12.0 * preferences.effectiveContentDensityScale;
      final geometry = mangaPosterGeometry(
        context,
        preferences,
        constraints.crossAxisExtent,
        isTelevision: ref.watch(isTelevisionProvider),
      );
      final targetWidth = geometry.width;
      final columns =
          ((constraints.crossAxisExtent + gap) / (targetWidth + gap))
              .floor()
              .clamp(1, 30);
      final height = geometry.artworkHeight + geometry.captionHeight;
      final stride = height + 14;
      final last = widget.itemIds.length - 1;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      return SliverGrid.builder(
        itemCount: widget.itemIds.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: height,
          crossAxisSpacing: gap,
          mainAxisSpacing: 14,
        ),
        itemBuilder: (context, index) {
          final rowStart = index ~/ columns * columns;
          final rowEnd = (rowStart + columns - 1).clamp(0, last);
          void horizontal(bool right) {
            final forward = right != rtl;
            if (forward && index < rowEnd) {
              _move(index, index + 1, columns, stride);
            } else if (!forward && index > rowStart) {
              _move(index, index - 1, columns, stride);
            } else if (!right) {
              widget.onExitLeft();
            }
          }

          return Focus(
            canRequestFocus: false,
            onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
              event,
              TvDirectionalFocusCallbacks(
                left: () => horizontal(false),
                right: () => horizontal(true),
                up: () => index < columns
                    ? widget.onExitUp()
                    : _move(index, index - columns, columns, stride),
                down: () {
                  if (rowStart + columns <= last) {
                    _move(
                      index,
                      (index + columns).clamp(0, last),
                      columns,
                      stride,
                    );
                  }
                },
              ),
            ),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: targetWidth,
                height: height,
                child: widget.itemBuilder(context, index, _node(index)),
              ),
            ),
          );
        },
      );
    },
  );
}
