import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_library_search.dart';
import 'package:anime_tv/features/downloads/presentation/download_library_playback.dart';
import 'package:anime_tv/features/downloads/presentation/download_match_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DebridDownloadsView extends ConsumerStatefulWidget {
  const DebridDownloadsView({
    required this.firstFocusNode,
    required this.onLeftEdge,
    required this.onUpEdge,
    this.searchQuery = '',
    this.onClearSearch,
    this.emptyFocusNode,
    this.scrollController,
    super.key,
  });
  final FocusNode firstFocusNode;
  final VoidCallback onLeftEdge;
  final VoidCallback onUpEdge;
  final String searchQuery;
  final VoidCallback? onClearSearch;
  final FocusNode? emptyFocusNode;
  final ScrollController? scrollController;
  @override
  ConsumerState<DebridDownloadsView> createState() =>
      _DebridDownloadsViewState();
}

class _DebridDownloadsViewState extends ConsumerState<DebridDownloadsView> {
  bool _opening = false;

  Future<void> _open(DebridDownloadEntry entry) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await openDebridDownload(context, ref, entry);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  KeyEventResult _edge(KeyEvent event, {bool first = false}) {
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        (first && event.logicalKey == LogicalKeyboardKey.arrowUp)) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          widget.onLeftEdge();
        } else {
          widget.onUpEdge();
        }
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(downloadLibraryEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final snapshot = ref.watch(debridDownloadsProvider);
    final palette = context.appPalette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(
            'Your account downloads • Match an episode or play any available video',
          ),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.mutedText),
        ),
        const SizedBox(height: 6),
        if (_opening) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: snapshot.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: DownloadLibraryButton(
                label: 'Try again',
                icon: Icons.refresh_rounded,
                focusNode: widget.emptyFocusNode ?? widget.firstFocusNode,
                onKeyEvent: (_, event) => _edge(event, first: true),
                onPressed: () => ref.invalidate(debridDownloadsProvider),
              ),
            ),
            data: (data) {
              final search = DownloadLibrarySearch(widget.searchQuery);
              final entries = data.entries
                  .where(
                    (entry) => search.matches([
                      entry.item.name,
                      entry.item.service.displayName,
                    ]),
                  )
                  .toList(growable: false);
              final noMatches = entries.isEmpty && data.entries.isNotEmpty;
              return ListView.builder(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
                itemCount: entries.isEmpty ? 1 : entries.length + 1,
                itemBuilder: (context, row) {
                  if (row == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final error in data.errors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              context.tr(error),
                              style: TextStyle(color: palette.mutedText),
                            ),
                          ),
                        if (entries.isEmpty) ...[
                          Text(
                            context.tr(
                              noMatches
                                  ? 'No downloads match your search.'
                                  : data.connected == 0
                                  ? 'Connect a Debrid account in Settings → Accounts to see its downloads.'
                                  : 'No Debrid downloads found in your connected accounts.',
                            ),
                          ),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: DownloadLibraryButton(
                              label: noMatches ? 'Clear search' : 'Refresh',
                              icon: noMatches
                                  ? Icons.close_rounded
                                  : Icons.refresh_rounded,
                              focusNode:
                                  widget.emptyFocusNode ??
                                  widget.firstFocusNode,
                              onKeyEvent: (_, event) =>
                                  _edge(event, first: true),
                              onPressed: noMatches
                                  ? widget.onClearSearch ?? widget.onUpEdge
                                  : () =>
                                        ref.invalidate(debridDownloadsProvider),
                            ),
                          ),
                        ],
                      ],
                    );
                  }
                  final index = row - 1;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TvFocusable(
                      key: ValueKey(
                        'debrid-download:${entries[index].item.service.slug}:${entries[index].item.id}',
                      ),
                      focusNode: index == 0 ? widget.firstFocusNode : null,
                      onPressed: () {
                        if (entries[index].item.ready) {
                          unawaited(_open(entries[index]));
                        }
                      },
                      // A remote hold must be one menu activation, not a
                      // sequence of primary ActivateIntents from repeat keys.
                      onLongPress: () {
                        if (entries[index].item.ready) {
                          unawaited(_open(entries[index]));
                        }
                      },
                      onKeyEvent: (_, event) => _edge(event, first: index == 0),
                      focusScale: 1,
                      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        decoration: TetoBoxStyle.decoration(palette),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              entries[index].item.ready
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_download_outlined,
                              color: palette.accentBright,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entries[index].item.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${entries[index].item.service.displayName} • ${context.tr(entries[index].item.ready ? 'Ready to watch' : 'Not ready yet')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: palette.mutedText),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              entries[index].item.ready
                                  ? Icons.chevron_right_rounded
                                  : Icons.hourglass_empty_rounded,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
