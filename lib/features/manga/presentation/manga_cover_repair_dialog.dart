import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/manga/application/manga_cover_preferences.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_synopsis_client.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MangaCoverRepairDialog extends ConsumerStatefulWidget {
  const MangaCoverRepairDialog({
    required this.title,
    this.language = 'unknown',
    this.year,
    super.key,
  });
  final String title;
  final String language;
  final int? year;
  @override
  ConsumerState<MangaCoverRepairDialog> createState() =>
      _MangaCoverRepairDialogState();
}

class _MangaCoverRepairDialogState
    extends ConsumerState<MangaCoverRepairDialog> {
  late final _query = TextEditingController(text: widget.title);
  final _searchFocus = FocusNode();
  final _searchButton = FocusNode();
  final _automatic = FocusNode();
  final _close = FocusNode();
  final _scroll = ScrollController();
  final _coverNodes = List.generate(
    12,
    (index) => FocusNode(debugLabel: 'manga.cover.choice.$index'),
  );
  final double _rowHeight = 110;
  List<MangaCoverCandidate> _covers = const [];
  bool _loading = false;
  bool _saving = false;
  String? _notice;
  int _revision = 0;
  late final Future<String> _owner;
  String get _identity => mangaCoverIdentity(
    widget.title,
    language: widget.language,
    year: widget.year,
  );
  @override
  void initState() {
    super.initState();
    _owner = ref.read(mangaOwnerKeyProvider.future);
    Future.microtask(_search);
  }

  @override
  void dispose() {
    _revision++;
    _query.dispose();
    _searchFocus.dispose();
    _searchButton.dispose();
    _automatic.dispose();
    _close.dispose();
    _scroll.dispose();
    for (final node in _coverNodes) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _search() async {
    if (!mounted || _loading || _saving) return;
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _notice = null;
    });
    try {
      final covers = await ref
          .read(mangaSynopsisClientProvider)
          .searchCovers(_query.text);
      if (mounted && revision == _revision) {
        setState(() {
          _covers = covers;
          if (covers.isEmpty) {
            _notice = 'No matching covers. Try another title.';
          }
        });
      }
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(
          () => _notice =
              'Cover search is unavailable. Your current cover is unchanged.',
        );
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  void _focusCover(int index) {
    if (!mounted || index < 0 || index >= _covers.length) return;
    if (_coverNodes[index].context != null) {
      requestTvFocusAndReveal(_coverNodes[index], towardEnd: true);
      return;
    }
    if (_scroll.hasClients && _coverNodes[index].context == null) {
      _scroll.jumpTo(
        (index * _rowHeight).clamp(0, _scroll.position.maxScrollExtent),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestTvFocusAndReveal(_coverNodes[index], towardEnd: true);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _save(Uri? uri) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final owner = await _owner;
      if (!mounted || await ref.read(mangaOwnerKeyProvider.future) != owner) {
        return;
      }
      await ref
          .read(mangaCoverPreferenceStoreProvider)
          .write(owner, _identity, uri);
      if (!mounted || await ref.read(mangaOwnerKeyProvider.future) != owner) {
        return;
      }
      ref.invalidate(mangaCoverOverrideProvider(_identity));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = 'The cover choice could not be saved. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('manga-cover-repair-dialog'),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    shape: TetoBoxStyle.shape(context.appPalette),
    child: SizedBox(
      width: 620,
      height: MediaQuery.sizeOf(context).height * .78,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Choose manga cover'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TvFocusable(
                  focusNode: _close,
                  onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                    event,
                    TvDirectionalFocusCallbacks(
                      down: _searchFocus.requestFocus,
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TvTextInput(
              controller: _query,
              focusNode: _searchFocus,
              labelText: context.tr('Search manga covers'),
              autofocus: true,
              maxLength: 240,
              onExitUp: _close.requestFocus,
              onExitDown: _searchButton.requestFocus,
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TvFocusable(
                    focusNode: _searchButton,
                    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                      event,
                      TvDirectionalFocusCallbacks(
                        up: _searchFocus.requestFocus,
                        down: () => _focusCover(0),
                        right: _automatic.requestFocus,
                      ),
                    ),
                    onPressed: _search,
                    enabled: !_loading && !_saving,
                    child: Container(
                      decoration: TetoBoxStyle.decoration(context.appPalette),
                      padding: const EdgeInsets.all(12),
                      child: Text(context.tr('Search covers')),
                    ),
                  ),
                ),
                Expanded(
                  child: TvFocusable(
                    focusNode: _automatic,
                    onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                      event,
                      TvDirectionalFocusCallbacks(
                        up: _searchFocus.requestFocus,
                        down: () => _focusCover(0),
                        left: _searchButton.requestFocus,
                      ),
                    ),
                    onPressed: () => _save(null),
                    enabled: !_saving,
                    child: Container(
                      decoration: TetoBoxStyle.decoration(context.appPalette),
                      padding: const EdgeInsets.all(12),
                      child: Text(context.tr('Use automatic cover')),
                    ),
                  ),
                ),
              ],
            ),
            if (_loading || _saving) const LinearProgressIndicator(),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(context.tr(_notice!)),
              ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                itemExtent: _rowHeight,
                itemCount: _covers.length,
                itemBuilder: (context, index) {
                  final cover = _covers[index];
                  return Padding(
                    padding: const EdgeInsets.all(5),
                    child: TvFocusable(
                      key: ValueKey('manga-cover-choice-$index'),
                      focusScale: 1,
                      focusNode: _coverNodes[index],
                      onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                        event,
                        TvDirectionalFocusCallbacks(
                          up: index == 0
                              ? _searchButton.requestFocus
                              : () => _focusCover(index - 1),
                          down: () => _focusCover(index + 1),
                          left: () {},
                          right: () {},
                        ),
                      ),
                      onPressed: () => _save(cover.uri),
                      enabled: !_saving,
                      child: Container(
                        decoration: TetoBoxStyle.decoration(context.appPalette),
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 56,
                              height: 78,
                              child: MangaArtwork(
                                uri: cover.uri,
                                cacheWidth: 160,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${cover.title}${cover.year == null ? '' : ' · ${cover.year}'}\nAniList',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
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
