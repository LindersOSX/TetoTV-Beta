import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/manga/application/manga_reading_shelf_provider.dart';
import 'package:anime_tv/features/manga/domain/manga_tracking_models.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/presentation/manga_library_shelf.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MangaTrackerReadingShelf extends ConsumerStatefulWidget {
  const MangaTrackerReadingShelf({
    required this.onOpen,
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    super.key,
  });
  final ValueChanged<MangaTrackerReadingItem> onOpen;
  final VoidCallback onUp, onDown, onLeft;
  @override
  ConsumerState<MangaTrackerReadingShelf> createState() =>
      MangaTrackerReadingShelfState();
}

class MangaTrackerReadingShelfState
    extends ConsumerState<MangaTrackerReadingShelf> {
  final _shelf = GlobalKey<MangaLibraryShelfState>();
  final _refresh = FocusNode();
  int _maximum = 100;
  bool requestFocus() {
    if (_shelf.currentState != null) {
      _shelf.currentState!.requestFocus();
      return true;
    }
    if (_refresh.context != null) {
      requestTvFocusAndReveal(_refresh);
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(trackingAccountsControllerProvider);
    if (!accounts.isConnected(TrackingProvider.anilist) &&
        !accounts.isConnected(TrackingProvider.myAnimeList)) {
      return const SizedBox.shrink();
    }
    final reading = ref.watch(mangaReadingShelfProvider(_maximum));
    final items =
        reading.asData?.value.items ?? const <MangaTrackerReadingItem>[];
    final rows = <String, MangaTrackerReadingItem>{
      for (final item in items)
        '${item.record.provider.slug}.${item.record.mediaId}': item,
    };
    final entries = [
      for (final row in rows.entries)
        MangaLibraryEntry(
          ownerKey: 'tracker-preview',
          sourceId: 'tracker.${row.value.record.provider.slug}',
          entryId: row.key,
          title: row.value.record.title,
          metadata: {
            'trackerSubtitle':
                '${row.value.record.provider.displayName} · ${context.tr('Ch. {chapter}', {'chapter': row.value.completedChapters})}',
          },
          coverUri: row.value.cover,
          status: MangaLibraryStatus.reading,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entries.isNotEmpty)
          MangaLibraryShelf(
            key: _shelf,
            id: 'tracker-reading',
            title: 'My List · Reading',
            entries: entries,
            progress: const {},
            preferences: ref.watch(settingsPreferencesProvider),
            onOpen: (entry) => widget.onOpen(rows[entry.entryId]!),
            onManage: (entry) => widget.onOpen(rows[entry.entryId]!),
            onUp: widget.onUp,
            onDown: () => requestTvFocusAndReveal(_refresh),
            onLeftEdge: widget.onLeft,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              reading.isLoading
                  ? context.tr('Loading My List · Reading…')
                  : context.tr(
                      'No manga marked Reading on your linked trackers.',
                    ),
            ),
          ),
        if (reading.hasError || reading.valueOrNull?.errors.isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              context.tr(
                'Some Reading lists are unavailable. Reconnect the account or refresh to retry.',
              ),
            ),
          ),
        Wrap(
          spacing: 12,
          children: [
            TvFocusable(
              focusNode: _refresh,
              onPressed: () {
                if (!reading.isLoading) {
                  ref.invalidate(mangaReadingShelfProvider(_maximum));
                }
              },
              onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
                event,
                TvDirectionalFocusCallbacks(
                  up: () => _shelf.currentState == null
                      ? widget.onUp()
                      : _shelf.currentState!.requestFocus(),
                  down: widget.onDown,
                  left: widget.onLeft,
                ),
              ),
              child: Container(
                decoration: TetoBoxStyle.decoration(context.appPalette),
                padding: const EdgeInsets.all(12),
                child: Text(context.tr('Refresh Reading list')),
              ),
            ),
            if (reading.valueOrNull?.hasMore == true && _maximum < 1000)
              TvFocusable(
                onPressed: () => setState(() => _maximum += 100),
                child: Container(
                  decoration: TetoBoxStyle.decoration(context.appPalette),
                  padding: const EdgeInsets.all(12),
                  child: Text(context.tr('Load more')),
                ),
              ),
          ],
        ),
        if (reading.valueOrNull?.hasMore == true && _maximum >= 1000)
          Text(
            context.tr('Showing the first 1,000 Reading entries per tracker.'),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
