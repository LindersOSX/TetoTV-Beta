import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/downloads/application/download_library_service.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DownloadLibraryButton extends StatelessWidget {
  const DownloadLibraryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.autofocus = false,
    this.focusNode,
    this.selected = false,
    this.isDefault = false,
    this.onLongPress,
    this.onKeyEvent,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool autofocus;
  final bool selected;
  final bool isDefault;
  final VoidCallback? onLongPress;
  final FocusNode? focusNode;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: onPressed ?? () {},
      onLongPress: onLongPress,
      enabled: onPressed != null,
      onKeyEvent: onKeyEvent,
      focusScale: 1,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: TetoBoxStyle.decoration(palette),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_rounded : icon,
              size: 20,
              color: selected ? palette.accentBright : palette.primaryText,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.tr(label),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? palette.accentBright : palette.primaryText,
                ),
              ),
            ),
            if (isDefault) ...[
              const SizedBox(width: 10),
              Text(
                context.tr('Default'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.mutedText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Choosing an unmatched result is an explicit opt-out, not a failed match.
/// It persists so the next visit cannot silently restore an unwanted match.
class DownloadMatchDialog extends ConsumerStatefulWidget {
  const DownloadMatchDialog({
    required this.name,
    required this.containerName,
    required this.profile,
    required this.fileKey,
    this.defaultEpisode,
    this.itemKey,
    this.requireDownloadsEnabled = true,
    super.key,
  });
  final String name;
  final String containerName;
  final String profile;
  final String fileKey;
  final EpisodeReference? defaultEpisode;
  final String? itemKey;
  final bool requireDownloadsEnabled;

  @override
  ConsumerState<DownloadMatchDialog> createState() =>
      _DownloadMatchDialogState();
}

class _DownloadMatchDialogState extends ConsumerState<DownloadMatchDialog> {
  DownloadEpisodeMatch _match = const DownloadEpisodeMatch.unmatched();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int _loadRevision = 0;
  final _playFocus = FocusNode(debugLabel: 'download-match.play-matched');
  final _manualFocus = FocusNode(debugLabel: 'download-match.manual');

  bool get _allowed =>
      !widget.requireDownloadsEnabled ||
      ref.read(downloadLibraryEnabledProvider);

  void _focusPrimary() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      requestTvFocusAndReveal(
        _match.episode == null ? _manualFocus : _playFocus,
      );
    });
  }

  @override
  void dispose() {
    _loadRevision++;
    _playFocus.dispose();
    _manualFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final revision = ++_loadRevision;
    DownloadEpisodeMatch? match;
    try {
      match = await ref
          .read(downloadMatchStoreProvider)
          .read(widget.profile, widget.fileKey);
      if (!mounted || revision != _loadRevision) return;
      if (match == null && widget.defaultEpisode != null) {
        match = DownloadEpisodeMatch(widget.defaultEpisode);
      } else {
        match ??= await ref.read(
          (widget.requireDownloadsEnabled
                  ? automaticDownloadMatchProvider
                  : automaticCachedDownloadMatchProvider)((
                name: widget.name,
                container: widget.containerName,
              ))
              .future,
        );
      }
    } catch (_) {
      // Catalog failure must not block private playback or manual matching.
    }
    if (!mounted || revision != _loadRevision) return;
    setState(() {
      _match = match ?? const DownloadEpisodeMatch.unmatched();
      _loading = false;
    });
    _focusPrimary();
  }

  Future<bool> _save(DownloadEpisodeMatch match) async {
    if (_saving || !_allowed) {
      return false;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(downloadMatchStoreProvider)
          .save(widget.profile, widget.fileKey, match, itemKey: widget.itemKey);
      if (!mounted) return false;
      setState(() {
        _match = match;
        _saving = false;
      });
      _focusPrimary();
      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'The match could not be saved. Please try again.';
        });
      }
      return false;
    }
  }

  Future<void> _manual() async {
    _loadRevision++;
    setState(() => _loading = false);
    final hint = DownloadFilenameHint.parse(
      widget.name,
      container: widget.containerName,
    );
    final episode = await showTetoDialog<EpisodeReference>(
      context: context,
      blurBackground: false,
      builder: (_) => _ManualDownloadMatchDialog(
        initialTitle: hint == null ? '' : hint.searchQueries.first,
        initialEpisode: hint?.episode ?? 1,
      ),
    );
    if (!mounted || episode == null) return;
    await _save(DownloadEpisodeMatch(episode));
  }

  Future<void> _play(DownloadEpisodeMatch match) async {
    _loadRevision++;
    if (await _save(match) && mounted) Navigator.of(context).pop(match);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.requireDownloadsEnabled &&
        !ref.watch(downloadLibraryEnabledProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return const SizedBox.shrink();
    }
    final episode = _match.episode;
    return _DownloadDialogFrame(
      title: 'Download playback',
      children: [
        Text(
          widget.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        if (_loading) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        ...[
          Text(
            _loading
                ? context.tr('Checking for an episode match…')
                : episode == null
                ? context.tr('No episode match')
                : '${episode.title} • ${context.tr('Episode')} ${episode.episode}',
            style: TextStyle(
              color: context.appPalette.accentBright,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              episode == null
                  ? 'You can still watch this file. Playback without matching will not update anime trackers.'
                  : 'Matched playback updates this show on your connected trackers, using your tracking settings.',
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (episode != null)
                DownloadLibraryButton(
                  key: const ValueKey('download-play-matched'),
                  focusNode: _playFocus,
                  autofocus: true,
                  label: 'Play matched episode',
                  icon: Icons.play_arrow_rounded,
                  onPressed: _saving ? null : () => unawaited(_play(_match)),
                ),
              DownloadLibraryButton(
                key: const ValueKey('download-manual-match'),
                focusNode: _manualFocus,
                autofocus: episode == null,
                label: episode == null ? 'Match manually' : 'Change match',
                icon: Icons.link_rounded,
                onPressed: _saving ? null : () => unawaited(_manual()),
              ),
              if (episode != null)
                DownloadLibraryButton(
                  key: const ValueKey('download-unmatch'),
                  label: 'Unmatch',
                  icon: Icons.link_off_rounded,
                  onPressed: _saving
                      ? null
                      : () => unawaited(
                          _save(const DownloadEpisodeMatch.unmatched()),
                        ),
                ),
              DownloadLibraryButton(
                key: const ValueKey('download-play-unmatched'),
                label: 'Play without matching',
                icon: Icons.play_circle_outline_rounded,
                onPressed: _saving
                    ? null
                    : () => unawaited(
                        _play(const DownloadEpisodeMatch.unmatched()),
                      ),
              ),
            ],
          ),
        ],
        if (_saving) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(context.tr(_error!)),
        ],
      ],
    );
  }
}

class _ManualDownloadMatchDialog extends ConsumerStatefulWidget {
  const _ManualDownloadMatchDialog({
    required this.initialTitle,
    required this.initialEpisode,
  });
  final String initialTitle;
  final int initialEpisode;
  @override
  ConsumerState<_ManualDownloadMatchDialog> createState() =>
      _ManualDownloadMatchDialogState();
}

class _ManualDownloadMatchDialogState
    extends ConsumerState<_ManualDownloadMatchDialog> {
  final _search = TextEditingController();
  final _number = TextEditingController(text: '1');
  List<AnimeSummary> _results = const [];
  AnimeSummary? _selected;
  bool _loading = false;
  String? _error;
  int _revision = 0;
  final _backFocus = FocusNode(debugLabel: 'download-match.back');
  final _searchFocus = FocusNode(debugLabel: 'download-match.search');
  final _findFocus = FocusNode(debugLabel: 'download-match.find');
  final _episodeFocus = FocusNode(debugLabel: 'download-match.episode');
  final _saveFocus = FocusNode(debugLabel: 'download-match.save');
  final _chooseFocus = FocusNode(debugLabel: 'download-match.choose');
  final _resultFocus = <FocusNode>[];

  void _focus(FocusNode target, {bool down = false}) =>
      requestTvFocusAndReveal(target, towardEnd: down, duration: Duration.zero);

  KeyEventResult _vertical(
    KeyEvent event, {
    required VoidCallback up,
    required VoidCallback down,
  }) => handleTvDirectionalFocusEvent(
    event,
    TvDirectionalFocusCallbacks(up: up, down: down),
  );

  void _select(AnimeSummary anime) {
    setState(() {
      _selected = anime;
      _error = null;
    });
    _focus(_episodeFocus);
  }

  void _chooseAgain() {
    setState(() {
      _selected = null;
      _error = null;
    });
    _focus(_searchFocus);
  }

  @override
  void initState() {
    super.initState();
    _search.text = widget.initialTitle;
    _number.text = '${widget.initialEpisode}';
    if (widget.initialTitle.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_find(moveFocus: false));
      });
    }
  }

  @override
  void dispose() {
    _revision++;
    _search.dispose();
    _number.dispose();
    for (final node in [
      _backFocus,
      _searchFocus,
      _findFocus,
      _episodeFocus,
      _saveFocus,
      _chooseFocus,
      ..._resultFocus,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _find({bool moveFocus = true}) async {
    final query = _search.text.trim();
    if (query.length < 2) {
      setState(() => _error = 'Enter at least two characters.');
      return;
    }
    final revision = ++_revision;
    if (moveFocus) _focus(_findFocus);
    setState(() {
      _loading = true;
      _error = null;
      _results = const [];
    });
    try {
      final results = await ref
          .read(searchAnimeProvider(query).future)
          .timeout(const Duration(seconds: 15));
      if (!mounted || revision != _revision) return;
      for (final node in _resultFocus) {
        node.dispose();
      }
      _resultFocus.clear();
      final unique = <int, AnimeSummary>{
        for (final anime in results) anime.id: anime,
      }.values.take(100).toList(growable: false);
      _resultFocus.addAll([
        for (final anime in unique)
          FocusNode(debugLabel: 'download-match.result-${anime.id}'),
      ]);
      setState(() {
        _results = unique;
        _loading = false;
        _error = results.isEmpty
            ? 'No shows found. Try a different title.'
            : null;
      });
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() {
          _loading = false;
          _error =
              'Search is unavailable. You can go back and play without matching.';
        });
      }
    }
  }

  void _confirm() {
    final anime = _selected!;
    final number = int.tryParse(_number.text);
    if (number == null ||
        number <= 0 ||
        number > 100000 ||
        (anime.episodes != null && number > anime.episodes!)) {
      setState(
        () => _error = anime.episodes == null
            ? 'Enter a valid episode number.'
            : 'Choose an episode from 1 to ${anime.episodes}.',
      );
      return;
    }
    Navigator.of(context).pop(downloadCatalogEpisode(anime, number));
  }

  @override
  Widget build(BuildContext context) => _DownloadDialogFrame(
    title: 'Match to a show',
    backFocusNode: _backFocus,
    onBackKeyEvent: (_, event) => _vertical(
      event,
      up: () {},
      down: () =>
          _focus(_selected == null ? _searchFocus : _episodeFocus, down: true),
    ),
    children: [
      if (_selected case final anime?) ...[
        Text(anime.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 14),
        TvTextInput(
          key: const ValueKey('download-match-episode'),
          controller: _number,
          labelText: context.tr('Episode number'),
          numericOnly: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          focusNode: _episodeFocus,
          onExitUp: () => _focus(_backFocus),
          onExitDown: () => _focus(_saveFocus, down: true),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _confirm(),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            DownloadLibraryButton(
              label: 'Save match',
              focusNode: _saveFocus,
              onKeyEvent: (_, event) => _vertical(
                event,
                up: () => _focus(_episodeFocus),
                down: () {},
              ),
              icon: Icons.check_rounded,
              onPressed: _confirm,
            ),
            DownloadLibraryButton(
              label: 'Choose another show',
              focusNode: _chooseFocus,
              onKeyEvent: (_, event) => _vertical(
                event,
                up: () => _focus(_episodeFocus),
                down: () {},
              ),
              icon: Icons.search_rounded,
              onPressed: _chooseAgain,
            ),
          ],
        ),
      ] else ...[
        TvTextInput(
          key: const ValueKey('download-match-search'),
          controller: _search,
          labelText: context.tr('Search anime'),
          autofocus: true,
          focusNode: _searchFocus,
          restoreFocusAfterSubmit: false,
          onExitUp: () => _focus(_backFocus),
          onExitDown: () => _focus(_findFocus, down: true),
          onSubmitted: (_) => unawaited(_find()),
        ),
        const SizedBox(height: 12),
        DownloadLibraryButton(
          label: 'Search',
          key: const ValueKey('download-match-find'),
          focusNode: _findFocus,
          onKeyEvent: (_, event) => _vertical(
            event,
            up: () => _focus(_searchFocus),
            down: () {
              if (_results.isNotEmpty) _focus(_resultFocus.first, down: true);
            },
          ),
          icon: Icons.search_rounded,
          onPressed: _loading ? null : () => unawaited(_find()),
        ),
        if (_loading) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        for (var index = 0; index < _results.length; index++)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: DownloadLibraryButton(
              key: ValueKey('download-match-result-${_results[index].id}'),
              focusNode: _resultFocus[index],
              onKeyEvent: (_, event) => _vertical(
                event,
                up: () =>
                    _focus(index == 0 ? _findFocus : _resultFocus[index - 1]),
                down: () {
                  if (index + 1 < _resultFocus.length) {
                    _focus(_resultFocus[index + 1], down: true);
                  }
                },
              ),
              label:
                  '${_results[index].title}${_results[index].seasonYear == null ? '' : ' • ${_results[index].seasonYear}'}',
              icon: Icons.movie_outlined,
              onPressed: () => _select(_results[index]),
            ),
          ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(context.tr(_error!)),
      ],
    ],
  );
}

class _DownloadDialogFrame extends StatelessWidget {
  const _DownloadDialogFrame({
    required this.title,
    required this.children,
    this.backFocusNode,
    this.onBackKeyEvent,
  });
  final String title;
  final List<Widget> children;
  final FocusNode? backFocusNode;
  final FocusOnKeyEventCallback? onBackKeyEvent;
  @override
  Widget build(BuildContext context) => Dialog(
    shape: TetoBoxStyle.shape(context.appPalette),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    insetPadding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 680,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                TetoBackButton(
                  focusNode: backFocusNode,
                  onKeyEvent: onBackKeyEvent,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    context.tr(title),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
