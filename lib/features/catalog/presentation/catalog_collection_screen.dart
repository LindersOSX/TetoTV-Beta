import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_credit_details.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum CatalogCollectionType { studio, staff }

class CatalogCollectionScreen extends ConsumerStatefulWidget {
  const CatalogCollectionScreen({
    required this.id,
    required this.name,
    required this.type,
    super.key,
  });
  final int id;
  final String name;
  final CatalogCollectionType type;

  @override
  ConsumerState<CatalogCollectionScreen> createState() =>
      _CatalogCollectionScreenState();
}

class _CatalogCollectionScreenState
    extends ConsumerState<CatalogCollectionScreen> {
  final _backFocus = FocusNode();

  @override
  void dispose() {
    _backFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final request = (
      id: widget.id,
      studio: widget.type == CatalogCollectionType.studio,
      page: 1,
    );
    final results = ref.watch(catalogCreditsPageProvider(request));
    return Scaffold(
      backgroundColor: context.appPalette.background,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TetoBackButton(
                  focusNode: _backFocus,
                  autofocus: true,
                  onPressed: context.pop,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        context.tr(
                          request.studio ? 'Studio titles' : 'Anime credits',
                        ),
                        style: TextStyle(color: context.appPalette.mutedText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: results.when(
                loading: () => const TetoBrowseLoading(),
                error: (_, _) => TetoBrowseStatus(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load anime',
                  message:
                      'The catalog could not be reached. Please try again.',
                  actions: TetoRetryButton(
                    onPressed: () =>
                        ref.invalidate(catalogCreditsPageProvider(request)),
                  ),
                ),
                data: (page) => _CollectionResults(
                  key: ValueKey((widget.id, widget.type, page)),
                  initialPage: page,
                  id: widget.id,
                  studio: request.studio,
                  onBackFocus: _backFocus.requestFocus,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionResults extends ConsumerStatefulWidget {
  const _CollectionResults({
    required this.initialPage,
    required this.id,
    required this.studio,
    required this.onBackFocus,
    super.key,
  });
  final CatalogCreditsPage initialPage;
  final int id;
  final bool studio;
  final VoidCallback onBackFocus;

  @override
  ConsumerState<_CollectionResults> createState() => _CollectionResultsState();
}

class _CollectionResultsState extends ConsumerState<_CollectionResults> {
  late final List<AnimeSummary> _items = [...widget.initialPage.items];
  late bool _hasNextPage = widget.initialPage.hasNextPage;
  final _moreFocus = FocusNode();
  int _nextPage = 2;
  bool _loading = false;
  bool _failed = false;

  @override
  void dispose() {
    _moreFocus.dispose();
    super.dispose();
  }

  Future<void> _loadMore() async {
    if (!_hasNextPage || _loading) return;
    final client = ref.read(catalogClientProvider);
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = widget.studio
          ? await client.studioAnimePage(widget.id, page: _nextPage)
          : await client.staffAnimePage(widget.id, page: _nextPage);
      if (!mounted) return;
      setState(() {
        final known = _items.map((anime) => anime.id).toSet();
        _items.addAll(page.items.where((anime) => known.add(anime.id)));
        _hasNextPage = page.hasNextPage;
        _nextPage++;
        _loading = false;
      });
      if (!_hasNextPage && _moreFocus.hasFocus) widget.onBackFocus();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: _items.isEmpty
            ? const TetoBrowseStatus(
                icon: Icons.video_library_outlined,
                title: 'No matches found',
                message: 'No titles are available yet.',
              )
            : CatalogGrid(
                items: List.unmodifiable(_items),
                titlePreference: ref.watch(titleLanguagePreferenceProvider),
                autofocus: false,
                showEpisodeCounts: true,
                onNavigateUpFromFirstRow: widget.onBackFocus,
                onNavigateDownFromLastRow: _hasNextPage
                    ? _moreFocus.requestFocus
                    : null,
              ),
      ),
      if (_hasNextPage) ...[
        const SizedBox(height: 8),
        TvFocusable(
          key: const ValueKey('credits-load-more'),
          focusNode: _moreFocus,
          enabled: !_loading,
          onPressed: _loadMore,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            decoration: TetoBoxStyle.decoration(context.appPalette),
            child: Text(
              context.tr(
                _loading
                    ? 'Loading'
                    : _failed
                    ? 'Retry'
                    : 'Load more',
              ),
            ),
          ),
        ),
      ],
    ],
  );
}
