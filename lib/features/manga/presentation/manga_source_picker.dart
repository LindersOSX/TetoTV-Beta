import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/manga/data/manga_extension_backend.dart';
import 'package:anime_tv/features/manga/domain/manga_search_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';

/// A null id means all sources; a null dialog result means dismissal.
class MangaSourceSelection {
  const MangaSourceSelection(this.id);
  final String? id;
}

Future<MangaSourceSelection?> showMangaSourcePicker(
  BuildContext context, {
  required List<MangaExtensionBackend> sources,
  required String? selectedId,
  Map<String, MangaSearchSourceStatus> statuses = const {},
  bool liveStatus = false,
}) => showTetoDialog<MangaSourceSelection>(
  context: context,
  builder: (_) => _MangaSourcePicker(
    sources: sources,
    selectedId: selectedId,
    statuses: statuses,
    liveStatus: liveStatus,
  ),
);

class _MangaSourcePicker extends ConsumerStatefulWidget {
  const _MangaSourcePicker({
    required this.sources,
    required this.selectedId,
    required this.statuses,
    required this.liveStatus,
  });
  final Map<String, MangaSearchSourceStatus> statuses;
  final bool liveStatus;
  final List<MangaExtensionBackend> sources;
  final String? selectedId;
  @override
  ConsumerState<_MangaSourcePicker> createState() => _MangaSourcePickerState();
}

class _MangaSourcePickerState extends ConsumerState<_MangaSourcePicker> {
  late final _nodes = List.generate(
    widget.sources.length + 1,
    (i) => FocusNode(debugLabel: 'manga.source.choice.$i'),
  );
  final _closeFocus = FocusNode(debugLabel: 'manga.source.close');
  late final int _selectedIndex = widget.selectedId == null
      ? 0
      : widget.sources.indexWhere((s) => s.id == widget.selectedId) + 1;
  late final _scroll = ScrollController();
  double _rowHeight = 72;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus(_selectedIndex));
  }

  void _focus(int index) {
    if (!mounted || index < 0 || index >= _nodes.length) return;
    if (_nodes[index].context == null && _scroll.hasClients) {
      _scroll.jumpTo(
        (index * _rowHeight).clamp(0.0, _scroll.position.maxScrollExtent),
      );
    }
    requestTvFocusAndReveal(_nodes[index], towardEnd: true);
  }

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    _closeFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statuses = widget.liveStatus
        ? ref.watch(mangaExtensionControllerProvider).sourceStatuses
        : widget.statuses;
    final palette = context.appPalette;
    _rowHeight = 72 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8);
    return Dialog(
      key: const ValueKey('manga-source-dialog'),
      backgroundColor: TetoBoxStyle.fill(palette),
      shape: TetoBoxStyle.shape(palette),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: SizedBox(
        width: 520,
        height: (MediaQuery.sizeOf(context).height * .76).clamp(240, 580),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Search source'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  TvFocusable(
                    focusNode: _closeFocus,
                    onPressed: () => Navigator.pop(context),
                    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                      event,
                      TvDirectionalFocusCallbacks(
                        down: () => _focus(_selectedIndex),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Icons.close_rounded,
                        semanticLabel: context.tr('Close'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  key: const ValueKey('manga-source-dialog-list'),
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 3,
                  ),
                  itemExtent: _rowHeight,
                  itemCount: _nodes.length,
                  itemBuilder: (context, index) {
                    final source = index == 0
                        ? null
                        : widget.sources[index - 1];
                    final selected = index == _selectedIndex;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TvFocusable(
                        key: ValueKey(
                          'manga-source-choice-${source?.id ?? 'all'}',
                        ),
                        focusNode: _nodes[index],
                        focusScale: 1,
                        onPressed: () => Navigator.pop(
                          context,
                          MangaSourceSelection(source?.id),
                        ),
                        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                          event,
                          TvDirectionalFocusCallbacks(
                            up: index == 0
                                ? _closeFocus.requestFocus
                                : () => _focus(index - 1),
                            down: () => _focus(index + 1),
                            left: () {},
                            right: () {},
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: TetoBoxStyle.decoration(
                            palette,
                            color: selected
                                ? palette.accent.withValues(alpha: .16)
                                : null,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                index == 0
                                    ? Icons.manage_search_rounded
                                    : Icons.menu_book_rounded,
                                size: 22,
                                color: palette.accentBright,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      source?.name ?? context.tr('All sources'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      source == null
                                          ? context.tr(
                                              '{value1} sources ready',
                                              {'value1': widget.sources.length},
                                            )
                                          : '${source.language.toUpperCase()} · ${statuses[source.id] == null ? source.technology : context.tr(statuses[source.id]!.label)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: palette.mutedText),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (selected)
                                Icon(
                                  Icons.check_rounded,
                                  color: palette.accentBright,
                                  size: 22,
                                ),
                            ],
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
    );
  }
}
