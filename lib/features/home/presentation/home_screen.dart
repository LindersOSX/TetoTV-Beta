import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_episode_count_label.dart';
import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/layout/scroll_readiness.dart';
import 'package:anime_tv/core/desktop/desktop_context_menu.dart';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/layout/poster_card_geometry.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_shelf_focus.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/icon_label_alignment.dart';
import 'package:anime_tv/core/widgets/teto_artwork_scrim.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/core/widgets/poster_metadata_overlay.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/home/application/home_releases_provider.dart';
import 'package:anime_tv/features/home/presentation/home_release_mode_picker.dart';
import 'package:anime_tv/features/settings/application/home_release_preferences_controller.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/presentation/latest_release_labels.dart';
import 'package:anime_tv/features/catalog/presentation/localized_anime_title.dart';
import 'package:anime_tv/features/catalog/presentation/poster_audio_badge.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/home/application/top_navigation_availability.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/settings/presentation/setup_extensions_screen.dart';
import 'package:anime_tv/features/home/application/tracker_watching_shelf_provider.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/application/my_list_controller.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/presentation/catalog_tracking_action.dart';
import 'package:anime_tv/features/tracking/presentation/anime_tracking_editor_dialog.dart';
import 'package:anime_tv/features/tracking/presentation/tracking_status_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({this.autofocusNavigation = false, super.key});

  final bool autofocusNavigation;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _openingTrackerItem = false;
  bool _managingShelfItem = false;
  static const _connectTracking = [
    _ShelfItem(
      'Connect your tracker',
      'AniList or MAL',
      route: '/settings/accounts',
    ),
  ];

  final _heroFocus = FocusNode(debugLabel: 'home.watch-now');
  final _heroMyListFocus = FocusNode(debugLabel: 'home.hero-my-list');
  final _homeNavFocus = FocusNode(debugLabel: 'home.navigation.home');
  final _notificationFocus = FocusNode(debugLabel: 'home.notifications');
  final _profileFocus = FocusNode(debugLabel: 'home.profile-switcher');
  final _seasonalRetryFocus = FocusNode(
    debugLabel: 'home.recently-released.retry',
  );
  final _releaseModeFocus = FocusNode(debugLabel: 'home.latest-releases.mode');
  final _scrollController = ScrollController();
  final _verticalRepeatGate = TvDirectionalRepeatGate(
    repeatInterval: const Duration(milliseconds: 92),
  );
  final Map<HomeShelf, GlobalKey<_MediaShelfState>> _shelfKeys = {
    for (final shelf in HomeShelf.values)
      shelf: GlobalKey<_MediaShelfState>(debugLabel: 'home.${shelf.name}'),
  };
  bool _catalogFocusSettled = false;
  bool _latestNoticeVisible = false;
  bool _hasVisibleNavigationAction = true;
  Timer? _heroTimer;
  int _heroIndex = 0;
  DateTime? _lastHomeActivation;
  bool _homeRefreshInProgress = false;
  bool _headerVisibleAtTop = true;
  bool _sponsoredHeroRestoreInFlight = false;
  bool? _lastUseSideNavigation;
  bool _lastContentWasHero = true;
  HomeShelf? _lastFocusedShelf;
  int _lastFocusedColumn = 0;
  FocusNode? _lastHeroActionFocus;
  List<HomeShelf> _focusableShelfOrder = const [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleHomeScroll);
    _heroTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if ((lifecycle != null && lifecycle != AppLifecycleState.resumed) ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final count = ref.read(trendingAnimeProvider).valueOrNull?.take(5).length;
      if (count == null || count < 2) return;
      final nextIndex = ((_heroIndex % count) + 1) % count;
      setState(() => _heroIndex = nextIndex);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.autofocusNavigation) {
        _focusNavigationChrome();
      } else if ((ref.read(isTelevisionProvider) ||
              MediaQuery.sizeOf(context).width >
                  MediaQuery.sizeOf(context).height) &&
          _notificationFocus.context != null) {
        // Keep a visible header target after removing its Search shortcut.
        // Down restores the remembered featured/shelf content focus.
        _notificationFocus.requestFocus();
      } else {
        _focusHero();
      }
      unawaited(_runStartup());
    });
  }

  Future<void> _runStartup() async {
    final preferences = ref.read(settingsPreferencesProvider.notifier);
    await preferences.load();
    if (!mounted) return;
    final setup = ref.read(setupProgressProvider.notifier);
    await setup.load();
    if (!mounted) return;
    if (ref.read(setupProgressProvider).extensionInstallPending) {
      await context.push(SetupExtensionsScreen.routePath);
      return;
    }
    if (!ref.read(setupProgressProvider).completed) {
      await context.push('/setup/start');
      if (!mounted) return;
    }
    final landingRoute = preferences.takeInitialLandingRoute();
    // App-wide update prompts also work on a custom initial landing page.
    if (landingRoute != null && mounted) context.go(landingRoute);
  }

  void _focusHero({bool resetScroll = true}) {
    if (!mounted) return;
    final preferred = _lastHeroActionFocus;
    if (preferred?.context != null) {
      preferred!.requestFocus();
    } else if (_heroFocus.context != null) {
      _heroFocus.requestFocus();
    } else {
      _focusNavigationChrome();
    }
    if (resetScroll && scrollControllerIsReady(_scrollController)) {
      _scrollController.jumpTo(0);
    }
  }

  void _focusNavigationChrome() {
    if (_hasVisibleNavigationAction && _homeNavFocus.context != null) {
      _homeNavFocus.requestFocus();
    } else if (_notificationFocus.context != null) {
      _notificationFocus.requestFocus();
    } else if (_profileFocus.context != null) {
      _profileFocus.requestFocus();
    } else {
      unawaited(_revealAndFocusHeader());
    }
  }

  void _handleHomeScroll() {
    if (!mounted || !scrollControllerIsReady(_scrollController)) return;
    final visibleAtTop = _scrollController.offset <= .5;
    if (visibleAtTop == _headerVisibleAtTop) return;
    if (!visibleAtTop &&
        (_notificationFocus.hasFocus || _profileFocus.hasFocus)) {
      if (_hasVisibleNavigationAction && _homeNavFocus.context != null) {
        // A pointer/remote scroll can hide the fixed header while its bell or
        // profile still owns focus. Move focus to the visible rail and retain
        // the current Home viewport.
        _homeNavFocus.requestFocus();
      } else {
        unawaited(_revealAndFocusHeader());
      }
    }
    setState(() => _headerVisibleAtTop = visibleAtTop);
  }

  Future<void> _revealAndFocusHeader() async {
    if (!scrollControllerIsReady(_scrollController)) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_notificationFocus.context != null) {
        _notificationFocus.requestFocus();
      } else if (_profileFocus.context != null) {
        _profileFocus.requestFocus();
      }
    });
  }

  KeyEventResult _handleHeaderProfileKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final directional =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!directional) return KeyEventResult.ignored;
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        if (_notificationFocus.context != null) {
          _notificationFocus.requestFocus();
        } else {
          _focusNavigationChrome();
        }
      } else if (key == LogicalKeyboardKey.arrowDown) {
        _restoreContentFocus();
      }
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _handleHeaderNotificationKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final directional =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!directional) return KeyEventResult.ignored;
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _focusNavigationChrome();
      } else if (key == LogicalKeyboardKey.arrowRight) {
        if (_profileFocus.context != null) _profileFocus.requestFocus();
      } else if (key == LogicalKeyboardKey.arrowDown) {
        _restoreContentFocus();
      }
    }
    return KeyEventResult.handled;
  }

  void _rememberHeroFocus(FocusNode node) {
    _lastHeroActionFocus = node;
    _lastContentWasHero = true;
    _lastFocusedShelf = null;
    unawaited(_restoreSponsoredHero());
  }

  KeyEventResult _handleHeroActionKey(FocusNode _, KeyEvent event) {
    // TvFocusable reports its wrapper Focus node here. Resolve the real action
    // from the supplied nodes so horizontal D-pad movement stays deterministic.
    final activeNode = _heroMyListFocus.hasFocus
        ? _heroMyListFocus
        : _heroFocus;
    final key = event.logicalKey;
    final directional =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!directional) return KeyEventResult.ignored;
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (_notificationFocus.context != null) {
          _notificationFocus.requestFocus();
        } else if (_profileFocus.context != null) {
          _profileFocus.requestFocus();
        } else {
          _focusNavigationChrome();
        }
      } else if (key == LogicalKeyboardKey.arrowDown) {
        if (_focusableShelfOrder.isNotEmpty) {
          _focusShelf(_focusableShelfOrder.first);
        }
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        if (activeNode == _heroMyListFocus && _heroFocus.context != null) {
          _heroFocus.requestFocus();
        } else if (activeNode == _heroFocus) {
          _focusNavigationChrome();
        }
      } else if (key == LogicalKeyboardKey.arrowRight) {
        if (activeNode == _heroFocus && _heroMyListFocus.context != null) {
          _heroMyListFocus.requestFocus();
        }
      }
    }
    return KeyEventResult.handled;
  }

  Future<void> _restoreSponsoredHero() async {
    if (!mounted ||
        !ref.read(settingsPreferencesProvider).showHero ||
        !scrollControllerIsReady(_scrollController) ||
        _scrollController.offset <= .5 ||
        _sponsoredHeroRestoreInFlight) {
      return;
    }
    // Rail, search, and profile focus callbacks can fire several times while
    // a held D-pad key is moving. Coalesce those callbacks so each visit to
    // the rail drives one scroll animation instead of restarting it every
    // frame.
    _sponsoredHeroRestoreInFlight = true;
    try {
      await _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _sponsoredHeroRestoreInFlight = false;
    }
  }

  void _rememberShelfFocus(HomeShelf shelf, int column) {
    _lastContentWasHero = false;
    _lastFocusedShelf = shelf;
    _lastFocusedColumn = column;
  }

  void _focusShelf(HomeShelf shelf, {int? preferredColumn}) {
    if (!mounted) return;
    if (shelf == HomeShelf.recentlyReleased &&
        _latestNoticeVisible &&
        _seasonalRetryFocus.context?.mounted == true) {
      _seasonalRetryFocus.requestFocus();
      unawaited(
        Scrollable.ensureVisible(
          _seasonalRetryFocus.context!,
          alignment: .62,
          duration: const Duration(milliseconds: 190),
        ),
      );
      return;
    }
    final key = _shelfKeys[shelf];
    final state = key?.currentState;
    if (state == null || !state.requestFocus(preferredIndex: preferredColumn)) {
      if (shelf == HomeShelf.recentlyReleased &&
          _releaseModeFocus.context?.mounted == true) {
        _releaseModeFocus.requestFocus();
        unawaited(
          Scrollable.ensureVisible(_releaseModeFocus.context!, alignment: .62),
        );
      }
      return;
    }
    final rowContext = key?.currentContext;
    if (rowContext != null) {
      unawaited(
        Scrollable.ensureVisible(
          rowContext,
          alignment: .62,
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _restoreContentFocus() {
    final shelf = _lastFocusedShelf;
    if (!_lastContentWasHero &&
        shelf != null &&
        _focusableShelfOrder.contains(shelf)) {
      _focusShelf(shelf, preferredColumn: _lastFocusedColumn);
      return;
    }
    final preferences = ref.read(settingsPreferencesProvider);
    if (preferences.showHero && _heroFocus.context != null) {
      _focusHero(resetScroll: false);
      return;
    }
    if (_focusableShelfOrder.isNotEmpty) {
      _focusShelf(_focusableShelfOrder.first);
    }
  }

  KeyEventResult _handleShelfVerticalKey(
    KeyEvent event, {
    required int rowIndex,
    required int column,
    required bool showHero,
  }) {
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (direction == 0) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _verticalRepeatGate.accept(event);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (!_verticalRepeatGate.accept(event)) return KeyEventResult.handled;

    final targetRow = rowIndex + direction;
    if (targetRow < 0) {
      if (showHero) {
        _focusHero(resetScroll: false);
      } else {
        _focusNavigationChrome();
      }
      return KeyEventResult.handled;
    }
    if (targetRow >= _focusableShelfOrder.length) {
      return KeyEventResult.handled;
    }
    _focusShelf(_focusableShelfOrder[targetRow], preferredColumn: column);
    return KeyEventResult.handled;
  }

  Future<void> _openShelfItem(HomeShelf shelf, _ShelfItem item) async {
    if (item.trackerProgress != null) {
      if (_openingTrackerItem) return;
      _openingTrackerItem = true;
      try {
        final id =
            item.animeId ??
            (item.malMediaId == null
                ? null
                : await ref.read(
                    trackerWatchingAniListIdProvider(item.malMediaId!).future,
                  ));
        if (!mounted) return;
        await context.push(
          id == null
              ? Uri(
                  path: '/search',
                  queryParameters: {'q': item.title},
                ).toString()
              : Uri(
                  path: '/anime/$id',
                  queryParameters: {
                    'trackerProgress': '${item.trackerProgress}',
                  },
                ).toString(),
        );
      } finally {
        _openingTrackerItem = false;
        if (mounted) _focusShelf(shelf);
      }
      return;
    }
    final route =
        item.release?.sourceRoute ??
        item.route ??
        (item.animeId == null
            ? Uri(
                path: '/search',
                queryParameters: {'q': item.title},
              ).toString()
            : '/anime/${item.animeId}');
    await context.push(route);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusShelf(shelf);
    });
  }

  Future<void> _openHero(String route) async {
    await context.push(route);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusHero(resetScroll: false);
    });
  }

  void _handleHomeActivation() {
    final now = DateTime.now();
    final previous = _lastHomeActivation;
    _lastHomeActivation = now;
    if (previous == null ||
        now.difference(previous) > const Duration(milliseconds: 650)) {
      if (scrollControllerIsReady(_scrollController)) {
        unawaited(
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      return;
    }
    _lastHomeActivation = null;
    unawaited(_refreshHome());
  }

  Future<void> _refreshHome() async {
    if (_homeRefreshInProgress) return;
    _homeRefreshInProgress = true;
    ref.invalidate(trendingAnimeProvider);
    ref.invalidate(seasonalAnimeProvider);
    ref.invalidate(latestReleasesProvider);
    ref.invalidate(homeReleasesProvider);
    ref.invalidate(homeReleaseTasteProvider);
    ref.invalidate(latestReleaseListIdsProvider);
    ref.invalidate(trackingHomeProvider);
    ref.invalidate(trackingListProvider);
    ref.invalidate(recentPlaybackProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr("Refreshing Home…")),
        duration: Duration(milliseconds: 1200),
      ),
    );
    try {
      await Future.wait([
        ref.read(trendingAnimeProvider.future),
        ref.read(seasonalAnimeProvider.future),
        if (ref
            .read(homeShelfPreferencesProvider)
            .contains(HomeShelf.recentlyReleased))
          ref.read(homeReleasesProvider.future),
        ref.read(trackingHomeProvider.future),
        ref.read(recentPlaybackProvider.future),
      ]);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr("Home refreshed.")),
          duration: Duration(milliseconds: 1200),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr("Some Home shelves could not be refreshed."),
          ),
          duration: Duration(seconds: 3),
        ),
      );
    } finally {
      _homeRefreshInProgress = false;
    }
  }

  Future<void> _removeFromLocalHistory(_ShelfItem item) async {
    final mediaId = item.historyMediaId ?? item.animeId;
    if (mediaId == null) return;
    final confirmed = await showTetoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        backgroundColor: context.appPalette.surface,
        title: Text(context.tr("Remove from this TV?")),
        content: Text(
          context.tr(
            'Remove “{value1}” from local Watch History and Continue Watching? Connected anime trackers will not be changed.',
            {'value1': item.title},
          ),
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr("Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr("Remove")),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final database = ref.read(tetoTvDatabaseProvider);
    try {
      await database.removeLocalHistory(mediaId);
      await AndroidTvBridge.instance.removeWatchNext(mediaId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr("Could not remove local watch history.")),
        ),
      );
      return;
    }
    if (!mounted) return;
    ref.invalidate(recentPlaybackProvider);
    ref.invalidate(latestPlaybackProvider(mediaId));
    ref.invalidate(dismissedContinueWatchingProvider);
  }

  Future<void> _manageShelfItem(_ShelfItem item) async {
    if (_managingShelfItem) return;
    _managingShelfItem = true;
    try {
      _HomeShowAction? action;
      var allStatuses = false;
      await showAnimeTrackingEditor(
        context: context,
        title: item.title,
        ids: item.trackingIds,
        onAllStatuses:
            item.trackingIds.anilistId != null || item.trackingItems.isNotEmpty
            ? () => allStatuses = true
            : null,
        actions: [
          AnimeTrackingEditorAction(
            label: 'Open show',
            icon: Icons.open_in_new_rounded,
            onSelected: () => action = _HomeShowAction.open,
          ),
          if (item.sourceUrl != null)
            AnimeTrackingEditorAction(
              label: 'View on SIMKL',
              icon: Icons.public_rounded,
              onSelected: () => action = _HomeShowAction.viewSource,
            ),
          if (item.historyMediaId != null)
            AnimeTrackingEditorAction(
              label: 'Remove locally',
              icon: Icons.history_rounded,
              onSelected: () => action = _HomeShowAction.removeLocal,
            ),
        ],
      );
      if (!mounted) return;
      if (allStatuses) {
        await _manageShelfStatusOnAll(item);
      } else if (action == _HomeShowAction.removeLocal) {
        await _removeFromLocalHistory(item);
      } else if (action == _HomeShowAction.open) {
        await _openShelfItem(_lastFocusedShelf ?? HomeShelf.tracking, item);
      } else if (action == _HomeShowAction.viewSource &&
          item.sourceUrl != null) {
        await _openSimklSource(item.sourceUrl!);
      }
    } finally {
      _managingShelfItem = false;
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _restoreContentFocus();
        });
      }
    }
  }

  Future<void> _manageShelfStatusOnAll(_ShelfItem item) async {
    final animeId = item.trackingIds.anilistId;
    if (animeId != null) {
      await manageCatalogTrackingStatusOnAll(
        context: context,
        ref: ref,
        anime: AnimeSummary(
          id: animeId,
          idMal: item.trackingIds.malId,
          title: item.title,
          description: '',
          episodes: null,
          score: null,
        ),
      );
      return;
    }
    if (item.trackingItems.isNotEmpty) {
      final selection = await showTrackingStatusPicker(
        context,
        title: item.title,
        current: item.trackingItems.first.tracked.status,
      );
      if (!mounted || selection == null) return;
      var failures = 0;
      for (final tracked in item.trackingItems) {
        try {
          final controller = ref.read(
            trackingStatusControllerProvider.notifier,
          );
          if (selection.remove) {
            await controller.remove(tracked);
          } else {
            await controller.update(tracked, selection.status!);
          }
        } catch (_) {
          failures++;
        }
      }
      if (!mounted) return;
      ref.invalidate(trackingHomeProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failures == 0
                ? selection.remove
                      ? context.tr('{value1} removed from {value2}.', {
                          'value1': item.title,
                          'value2': item.trackingItems
                              .map((entry) => entry.provider.displayName)
                              .join(', '),
                        })
                      : context.tr('{value1} moved to {value2}.', {
                          'value1': item.title,
                          'value2': context.tr(selection.status!.displayName),
                        })
                : context.tr('Could not update this show. Try again.'),
          ),
          backgroundColor: failures == 0
              ? context.appPalette.accent
              : const Color(0xFF7D1E32),
        ),
      );
    }
  }

  Future<void> _openSimklSource(String source) async {
    final uri = Uri.tryParse(source);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'simkl.com' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.startsWith('/anime/')) {
      return;
    }
    final opened = await AndroidTvBridge.instance.openExternalWebPage(uri);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr("Could not open SIMKL on this device.")),
        ),
      );
    }
  }

  @override
  void dispose() {
    _heroFocus.dispose();
    _heroMyListFocus.dispose();
    _homeNavFocus.dispose();
    _notificationFocus.dispose();
    _profileFocus.dispose();
    _seasonalRetryFocus.dispose();
    _releaseModeFocus.dispose();
    _verticalRepeatGate.reset();
    _scrollController.dispose();
    _heroTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(windowsNavigationFocusRequestProvider, (_, _) {
      if (_homeNavFocus.context?.mounted == true &&
          _homeNavFocus.canRequestFocus) {
        _homeNavFocus.requestFocus();
      }
    });
    ref.listen(trendingAnimeProvider, (_, next) {
      if (!_catalogFocusSettled && next.valueOrNull?.isNotEmpty == true) {
        _catalogFocusSettled = true;
        // The hero keeps the same focus node while its artwork loads. Do not
        // steal focus or jump to the top after the user has started navigating.
        if (_heroFocus.hasFocus || FocusManager.instance.primaryFocus == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_heroFocus.hasFocus ||
                FocusManager.instance.primaryFocus == null) {
              _focusHero();
            }
          });
        }
      }
    });

    final trendingAsync = ref.watch(trendingAnimeProvider);
    final seasonalAsync = ref.watch(seasonalAnimeProvider);
    final trending = trendingAsync.valueOrNull;
    final seasonal = seasonalAsync.valueOrNull;
    final tracking = ref.watch(trackingHomeProvider).valueOrNull;
    final localHistory = ref.watch(recentPlaybackProvider).valueOrNull;
    final titlePreference = ref.watch(titleLanguagePreferenceProvider);
    final enabledShelves = ref.watch(homeShelfPreferencesProvider);
    final latestAsync = enabledShelves.contains(HomeShelf.recentlyReleased)
        ? ref.watch(homeReleasesProvider)
        : null;
    final releaseMode = ref.watch(homeReleaseModeProvider);
    final latestResult = latestAsync?.valueOrNull?.mode == releaseMode
        ? latestAsync?.valueOrNull
        : null;
    final trackerWatching = enabledShelves.contains(HomeShelf.trackerWatching)
        ? ref.watch(trackerWatchingShelfProvider)
        : null;
    final shelfOrder = ref.watch(homeShelfOrderProvider);
    final preferences = ref.watch(settingsPreferencesProvider);
    final accounts = ref.watch(trackingAccountsControllerProvider);
    final localProfiles = ref.watch(localProfilesControllerProvider);
    final uiTarget = ref.watch(adaptiveUiTargetProvider);
    final isTelevision = uiTarget == AdaptiveUiTarget.television;
    final dismissedIds =
        ref.watch(dismissedContinueWatchingProvider).valueOrNull ??
        const <int>{};
    final heroItems =
        trending?.take(5).toList(growable: false) ?? const <AnimeSummary>[];
    final activeHeroIndex = heroItems.isEmpty
        ? 0
        : _heroIndex % heroItems.length;
    final hero = heroItems.isEmpty ? null : heroItems[activeHeroIndex];
    final latestItems =
        latestResult?.items
            .take(20)
            .map(
              (release) =>
                  _ShelfItem.fromAnime(release.anime, titlePreference).copyWith(
                    subtitle: latestReleaseTimeLabel(context, release),
                    release: release,
                  ),
            )
            .toList(growable: false) ??
        const <_ShelfItem>[];
    final trendingItems = trending
        ?.skip(1)
        .map((anime) => _ShelfItem.fromAnime(anime, titlePreference))
        .toList(growable: false);
    final plannedItems = tracking?.planToWatch.isNotEmpty == true
        ? tracking!.planToWatch
              .map((item) => _ShelfItem.fromTracked(item, titlePreference))
              .toList(growable: false)
        : const <_ShelfItem>[];
    final completedItems = tracking?.completed
        .map((item) => _ShelfItem.fromTracked(item, titlePreference))
        .toList(growable: false);
    final historyItems = _historyShelfItems(
      localHistory: localHistory,
      tracking: tracking,
    );
    final watchingItems = _mergeContinueWatching(
      localHistory: localHistory,
      trackedWatching: tracking?.watching,
      dismissedIds: dismissedIds,
      titlePreference: titlePreference,
    );
    final followed = <HomeTrackedAnime>[
      ...?tracking?.watching,
      ...?tracking?.planToWatch,
    ];
    final airingItems = seasonal
        ?.where(
          (anime) =>
              anime.nextAiringEpisode != null &&
              _isTrackedAnime(anime, followed),
        )
        .take(20)
        .map(
          (anime) => _ShelfItem.fromAnime(anime, titlePreference).copyWith(
            subtitle: context.tr('Episode {episode} airing soon', {
              'episode': anime.nextAiringEpisode ?? 1,
            }),
          ),
        )
        .toList(growable: false);
    final shelfRows = <_HomeShelfRow>[];
    for (final shelf in shelfOrder) {
      if (!enabledShelves.contains(shelf)) continue;
      switch (shelf) {
        case HomeShelf.tracking:
          shelfRows.add(
            _HomeShelfRow(shelf: shelf, items: watchingItems, landscape: true),
          );
          break;
        case HomeShelf.trackerWatching:
          if (trackerWatching?.isLoading == true) {
            shelfRows.add(
              _HomeShelfRow(shelf: shelf, items: const [], loading: true),
            );
          } else if (trackerWatching?.valueOrNull?.isNotEmpty == true) {
            shelfRows.add(
              _HomeShelfRow(
                shelf: shelf,
                landscape: true,
                items: [
                  for (final entry in trackerWatching!.valueOrNull!)
                    _ShelfItem.fromTrackerWatching(entry, titlePreference),
                ],
              ),
            );
          }
          break;
        case HomeShelf.history:
          if (historyItems != null && historyItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: historyItems));
          }
          break;
        case HomeShelf.recentlyReleased:
          if (latestAsync?.isLoading == true && latestItems.isEmpty) {
            shelfRows.add(
              _HomeShelfRow(shelf: shelf, items: const [], loading: true),
            );
          } else if (latestItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: latestItems));
          } else {
            shelfRows.add(
              _HomeShelfRow(
                shelf: shelf,
                items: const [],
                emptyMessage: latestAsync?.hasError == true
                    ? 'Latest releases are temporarily unavailable'
                    : switch (latestResult?.notice) {
                        HomeReleaseNotice.connectTracker =>
                          'Link an anime tracker to see releases from your lists.',
                        HomeReleaseNotice.buildTaste =>
                          'Watch a few shows or add titles to your lists to get suggestions.',
                        HomeReleaseNotice.partial =>
                          'Some personalization data could not refresh.',
                        _ =>
                          releaseMode == HomeReleaseMode.myLists
                              ? 'No recent releases from your lists.'
                              : releaseMode == HomeReleaseMode.suggestions
                              ? 'No similar recent releases found. Try All releases.'
                              : 'No recent releases',
                      },
                emptyActionLabel:
                    latestAsync?.hasError == true ||
                        latestResult?.notice == HomeReleaseNotice.partial
                    ? 'Retry'
                    : latestResult?.notice == HomeReleaseNotice.connectTracker
                    ? 'Link accounts'
                    : releaseMode == HomeReleaseMode.suggestions
                    ? 'All releases'
                    : 'View all',
                onRetry:
                    latestAsync?.hasError == true ||
                        latestResult?.notice == HomeReleaseNotice.partial
                    ? () {
                        ref.invalidate(latestReleasesProvider);
                        ref.invalidate(homeReleasesProvider);
                        ref.invalidate(homeReleaseTasteProvider);
                        ref.invalidate(latestReleaseListIdsProvider);
                        ref.invalidate(trackingListProvider);
                        // The retry row is replaced by loading placeholders.
                        // Keep the remote on a surviving control while it loads.
                        _focusHero(resetScroll: false);
                      }
                    : () => unawaited(
                        context.push(
                          latestResult?.notice ==
                                  HomeReleaseNotice.connectTracker
                              ? '/settings/accounts'
                              : releaseMode == HomeReleaseMode.myLists
                              ? '/latest-releases?myList=true'
                              : '/latest-releases',
                        ),
                      ),
              ),
            );
          }
          break;
        case HomeShelf.trending:
          if (trendingItems != null && trendingItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: trendingItems));
          }
          break;
        case HomeShelf.planned:
          if (plannedItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: plannedItems));
          }
          break;
        case HomeShelf.airing:
          if (airingItems != null && airingItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: airingItems));
          }
          break;
        case HomeShelf.completed:
          if (completedItems != null && completedItems.isNotEmpty) {
            shelfRows.add(_HomeShelfRow(shelf: shelf, items: completedItems));
          }
          break;
      }
    }

    final focusableRows = shelfRows
        .where(
          (row) =>
              row.shelf == HomeShelf.recentlyReleased ||
              (!row.loading && (row.items.isNotEmpty || row.onRetry != null)),
        )
        .toList(growable: false);
    _latestNoticeVisible = shelfRows.any(
      (row) =>
          row.shelf == HomeShelf.recentlyReleased && row.emptyMessage != null,
    );
    _focusableShelfOrder = focusableRows
        .map((row) => row.shelf)
        .toList(growable: false);

    final responsivePadding = context.responsiveScreenPadding;
    final contentHorizontalPadding = EdgeInsets.only(
      left: responsivePadding.left,
      right: responsivePadding.right,
    );
    final screenSize = MediaQuery.sizeOf(context);
    // Phones, tablets, and foldables intentionally share this mobile layout.
    // Their available width can still adjust card geometry without switching
    // them to the TV interaction model.
    final usesMobileUi = uiTarget == AdaptiveUiTarget.mobile;
    final isPhoneLandscape =
        usesMobileUi && screenSize.width > screenSize.height;
    final isPhonePortrait = usesMobileUi && !isPhoneLandscape;
    final useTvRail =
        isTelevision &&
        preferences.interfaceMode != InterfaceMode.phone &&
        !context.isCompactWidth &&
        screenSize.width >= 840;
    final useSideNavigation = useTvRail || isPhoneLandscape;
    if (_lastUseSideNavigation != null &&
        _lastUseSideNavigation != useSideNavigation) {
      // Changing between Classic and Modern replaces the scroll presentation.
      // The controller can reattach at the top without notifying its listener,
      // so reconcile profile visibility after the new position is laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleHomeScroll());
    }
    _lastUseSideNavigation = useSideNavigation;
    if (useSideNavigation) {
      _hasVisibleNavigationAction =
          runtimeTopNavigationOrder(preferences).isNotEmpty ||
          (accounts.profiles.isEmpty && localProfiles.activeProfile == null);
    } else {
      _hasVisibleNavigationAction = true;
    }
    final railMetrics = isPhoneLandscape
        ? phoneLandscapeNavigationRailMetrics(
            preferences.navigationChromeSize,
            scale: preferences.navigationChromeScale,
          )
        : homeNavigationRailMetrics(
            preferences.navigationChromeSize,
            scale: preferences.navigationChromeScale,
          );
    final railWidth = railMetrics.width;
    final heroHeight = isPhoneLandscape
        ? (screenSize.height * .82).clamp(280.0, 360.0)
        : (screenSize.height * .48).clamp(300.0, 440.0);

    List<Widget> buildShelves({required bool tvNavigation}) {
      Widget? releaseControl(_HomeShelfRow row) =>
          row.shelf != HomeShelf.recentlyReleased
          ? null
          : HomeReleaseModeButton(
              key: const ValueKey('home-latest-mode'),
              mode: releaseMode,
              focusNode: _releaseModeFocus,
              onChanged: (mode) => unawaited(
                ref.read(homeReleaseModeProvider.notifier).setMode(mode),
              ),
              onFocusChanged: (focused) {
                if (focused) _rememberShelfFocus(row.shelf, 0);
              },
              onKeyEvent: (_, event) {
                if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                  if (event is KeyDownEvent) _focusShelf(row.shelf);
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
                    tvNavigation) {
                  if (event is KeyDownEvent) _focusNavigationChrome();
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                  return KeyEventResult.ignored;
                }
                return _handleShelfVerticalKey(
                  event,
                  rowIndex: _focusableShelfOrder.indexOf(row.shelf),
                  column: 0,
                  showHero: preferences.showHero,
                );
              },
            );
      return [
        for (final row in shelfRows)
          Padding(
            padding: tvNavigation
                ? EdgeInsets.fromLTRB(
                    screenSize.width >= 1400 ? 34 : 28,
                    0,
                    screenSize.width >= 1400 ? 34 : 28,
                    0,
                  )
                : contentHorizontalPadding,
            child: row.loading
                ? _MediaShelfSkeleton(
                    title: row.shelf.displayName,
                    preferences: preferences,
                    modernPosterSizing: tvNavigation,
                    headerAction: releaseControl(row),
                  )
                : row.emptyMessage != null
                ? _MediaShelfNotice(
                    title: row.shelf.displayName,
                    message: row.emptyMessage!,
                    headerAction: releaseControl(row),
                    preferences: preferences,
                    onRetry: row.onRetry,
                    actionLabel: row.emptyActionLabel,
                    retryFocusNode: _seasonalRetryFocus,
                    onFocusChanged: (focused) {
                      if (focused) _rememberShelfFocus(row.shelf, 0);
                    },
                    onKeyEvent: (_, event) {
                      if (row.shelf == HomeShelf.recentlyReleased &&
                          event.logicalKey == LogicalKeyboardKey.arrowUp) {
                        if (event is KeyDownEvent) {
                          _releaseModeFocus.requestFocus();
                        }
                        return KeyEventResult.handled;
                      }
                      if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                        if (event is KeyDownEvent) _focusNavigationChrome();
                        return KeyEventResult.handled;
                      }
                      return _handleShelfVerticalKey(
                        event,
                        rowIndex: _focusableShelfOrder.indexOf(row.shelf),
                        column: 0,
                        showHero: preferences.showHero,
                      );
                    },
                  )
                : _MediaShelf(
                    key: _shelfKeys[row.shelf],
                    title: row.shelf.displayName,
                    items: row.items,
                    headerAction: releaseControl(row),
                    headerFocusNode: row.shelf == HomeShelf.recentlyReleased
                        ? _releaseModeFocus
                        : null,
                    viewAllLabel:
                        row.shelf == HomeShelf.recentlyReleased &&
                            releaseMode == HomeReleaseMode.suggestions
                        ? 'All releases'
                        : 'View all',
                    headerNotice:
                        row.shelf == HomeShelf.recentlyReleased &&
                            latestResult?.notice == HomeReleaseNotice.partial
                        ? 'Some personalization data could not refresh.'
                        : null,
                    preferences: preferences,
                    landscape: row.landscape,
                    modernPosterSizing: tvNavigation,
                    onManage: _manageShelfItem,
                    onOpen: (item) => _openShelfItem(row.shelf, item),
                    onViewAll: row.shelf == HomeShelf.recentlyReleased
                        ? () async {
                            await context.push(
                              releaseMode == HomeReleaseMode.myLists
                                  ? '/latest-releases?myList=true'
                                  : '/latest-releases',
                            );
                          }
                        : null,
                    onFocused: (column) =>
                        _rememberShelfFocus(row.shelf, column),
                    onLeftEdge: tvNavigation ? _focusNavigationChrome : null,
                    onVerticalKey: (event, column) => _handleShelfVerticalKey(
                      event,
                      rowIndex: _focusableShelfOrder.indexOf(row.shelf),
                      column: column,
                      showHero: preferences.showHero,
                    ),
                  ),
          ),
      ];
    }

    final heroRoute = hero == null ? '/search?q=Frieren' : '/anime/${hero.id}';
    final heroPanel = _HeroPanel(
      anime: hero,
      isTelevision: isTelevision || isPhoneLandscape,
      isLoading: trendingAsync.isLoading,
      focusNode: _heroFocus,
      myListFocusNode: _heroMyListFocus,
      titlePreference: titlePreference,
      preferences: preferences,
      activeIndex: activeHeroIndex,
      itemCount: heroItems.length,
      height: useSideNavigation ? heroHeight : null,
      onOpen: () => _openHero(heroRoute),
      onManageList: hero == null
          ? null
          : () => unawaited(
              manageCatalogTrackingStatus(
                context: context,
                ref: ref,
                anime: hero,
              ),
            ),
      onActionFocused: _rememberHeroFocus,
      onActionKeyEvent: useSideNavigation ? _handleHeroActionKey : null,
    );

    Widget phoneHeader() => Padding(
      padding: EdgeInsets.fromLTRB(
        responsivePadding.left,
        10,
        responsivePadding.right,
        10,
      ),
      child: HomeTopRightHeader(
        preferences: preferences,
        notificationFocusNode: _notificationFocus,
        profileFocusNode: _profileFocus,
        onProfileKeyEvent: _handleHeaderProfileKey,
        onNotificationKeyEvent: _handleHeaderNotificationKey,
        onProfileFocusChanged: (focused) {
          if (focused) unawaited(_restoreSponsoredHero());
        },
        onNotificationFocusChanged: (focused) {
          if (focused) unawaited(_restoreSponsoredHero());
        },
        compactMobile: true,
      ),
    );

    return Scaffold(
      backgroundColor: context.appPalette == AppThemePalette.defaults
          ? Colors.black
          : context.appPalette.background,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (useSideNavigation) ...[
              Positioned.fill(
                key: const ValueKey('home-tv-content-region'),
                left: railWidth,
                child: SingleChildScrollView(
                  key: const ValueKey('home-scroll-content'),
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (preferences.showHero) heroPanel,
                      if (!preferences.showHero) const SizedBox(height: 12),
                      ...buildShelves(tvNavigation: useSideNavigation),
                      const SizedBox(height: 46),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: HomeSideNavigation(
                  preferences: preferences,
                  metrics: railMetrics,
                  homeFocusNode: _homeNavFocus,
                  autofocusActive:
                      widget.autofocusNavigation || !preferences.showHero,
                  onHomePressed: _handleHomeActivation,
                  onExitRight: _restoreContentFocus,
                  onFocusChanged: (focused) {
                    // Visiting the rail from the hero can restore the
                    // sponsored panel. A lower shelf owns its scroll offset,
                    // so moving left to the rail must leave that offset alone.
                    if (focused && _lastContentWasHero) {
                      unawaited(_restoreSponsoredHero());
                    }
                  },
                ),
              ),
              if (_headerVisibleAtTop)
                Positioned(
                  right: screenSize.width >= 1400 ? 30 : 22,
                  top: 14,
                  child: RepaintBoundary(
                    key: const ValueKey('home-fixed-profile'),
                    child: HomeTopRightHeader(
                      preferences: preferences,
                      notificationFocusNode: _notificationFocus,
                      profileFocusNode: _profileFocus,
                      onProfileKeyEvent: _handleHeaderProfileKey,
                      onNotificationKeyEvent: _handleHeaderNotificationKey,
                      onProfileFocusChanged: (focused) {
                        if (focused) unawaited(_restoreSponsoredHero());
                      },
                      onNotificationFocusChanged: (focused) {
                        if (focused) unawaited(_restoreSponsoredHero());
                      },
                    ),
                  ),
                ),
            ] else if (isPhonePortrait) ...[
              Positioned.fill(
                bottom: phoneBottomNavigationHeight,
                child: SingleChildScrollView(
                  key: const ValueKey('home-scroll-content'),
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      phoneHeader(),
                      if (preferences.showHero)
                        Padding(
                          padding: contentHorizontalPadding,
                          child: heroPanel,
                        ),
                      SizedBox(
                        height: _layoutValue(
                          18,
                          10,
                          preferences.effectiveHomeLayoutCompactness,
                        ),
                      ),
                      ...buildShelves(tvNavigation: false),
                      const SizedBox(height: 42),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: PhoneBottomNavigation(
                  preferences: preferences,
                  activeDestination: TopNavigationDestination.home,
                  activeFocusNode: _homeNavFocus,
                  onActivePressed: _handleHomeActivation,
                  onExitUp: _restoreContentFocus,
                ),
              ),
            ] else
              SingleChildScrollView(
                key: const ValueKey('home-scroll-content'),
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: contentHorizontalPadding,
                      child: MainNavigationBar(
                        active: MainNavigationDestination.home,
                        preferences: preferences,
                        homeFocusNode: _homeNavFocus,
                        autofocusActive: !preferences.showHero,
                        onHomePressed: _handleHomeActivation,
                      ),
                    ),
                    if (preferences.showHero)
                      Padding(
                        padding: contentHorizontalPadding,
                        child: heroPanel,
                      ),
                    SizedBox(
                      height: _layoutValue(
                        18,
                        10,
                        preferences.effectiveHomeLayoutCompactness,
                      ),
                    ),
                    ...buildShelves(tvNavigation: false),
                    const SizedBox(height: 42),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeShelfRow {
  const _HomeShelfRow({
    required this.shelf,
    required this.items,
    this.loading = false,
    this.landscape = false,
    this.emptyMessage,
    this.onRetry,
    this.emptyActionLabel = 'Retry',
  });

  final HomeShelf shelf;
  final List<_ShelfItem> items;
  final bool loading;
  final bool landscape;
  final String? emptyMessage;
  final String emptyActionLabel;
  final VoidCallback? onRetry;
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({
    required this.focusNode,
    required this.myListFocusNode,
    required this.titlePreference,
    required this.preferences,
    required this.isTelevision,
    required this.isLoading,
    required this.activeIndex,
    required this.itemCount,
    required this.onOpen,
    required this.onActionFocused,
    this.height,
    this.onManageList,
    this.onActionKeyEvent,
    this.anime,
  });

  final AnimeSummary? anime;
  final FocusNode focusNode;
  final FocusNode myListFocusNode;
  final TitleLanguagePreference titlePreference;
  final SettingsPreferences preferences;
  final bool isTelevision;
  final bool isLoading;
  final int activeIndex;
  final int itemCount;
  final double? height;
  final VoidCallback onOpen;
  final VoidCallback? onManageList;
  final ValueChanged<FocusNode> onActionFocused;
  final FocusOnKeyEventCallback? onActionKeyEvent;

  @override
  Widget build(BuildContext context) {
    final compact = context.isCompactWidth;
    final compactness = preferences.effectiveHomeLayoutCompactness;
    final cinematicTv = height != null && !compact;
    final shortTvHero = cinematicTv && height! < 380;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final copyWidth = compact
        // Compact Home wraps the hero in the screen gutter, then the hero
        // adds its own 15dp copy gutter. Account for both so a portrait phone
        // never lays out its title beyond the visible card.
        ? screenWidth - 62
        : isTelevision
        // Give the title the left half of the TV hero. Do not cap this on
        // larger canvases: using the available width keeps localized titles
        // readable without shrinking their type or covering the artwork.
        ? (screenWidth * .5).clamp(360.0, double.infinity)
        : screenWidth >= 1400
        ? 660.0
        : screenWidth >= 1100
        ? 570.0
        : 310.0;
    final displayTitle =
        anime?.displayTitle(titlePreference) ?? 'Frieren: Beyond Journey’s End';
    final titleStyle = Theme.of(context).textTheme.displaySmall?.copyWith(
      color: context.appPalette.primaryText,
      fontSize: cinematicTv
          ? (shortTvHero ? 33 : _layoutValue(46, 39, compactness))
          : (compact ? 29 : 39),
      height: .98,
      fontWeight: FontWeight.w900,
    );
    final baseTitleHeight = isTelevision
        ? 102.0
        : (shortTvHero ? 68.0 : (cinematicTv ? 102.0 : 80.0));
    final measuredTitleHeight = isTelevision
        ? _measureHeroTitleHeight(
            context,
            title: displayTitle,
            width: copyWidth,
            style: titleStyle,
          )
        : baseTitleHeight;
    final titleHeight = measuredTitleHeight > baseTitleHeight
        ? measuredTitleHeight.ceilToDouble()
        : baseTitleHeight;
    final baseHeroHeight =
        height ??
        (compact
            ? _layoutValue(410, 360, compactness)
            : _layoutValue(350, 290, compactness));
    // TV Home scrolls vertically, so an exceptional localized title can grow
    // the banner instead of shrinking, clipping, or painting over the facts
    // and actions below it. Normal titles keep the established hero height.
    final resolvedHeroHeight = isTelevision
        ? baseHeroHeight + titleHeight - baseTitleHeight
        : baseHeroHeight;
    final facts = <String>[
      if (anime?.seasonYear case final year?) '$year',
      if (anime?.format case final format?) format.replaceAll('_', ' '),
      if (anime?.episodes case final episodes?)
        context.tr('{value1} episodes', {'value1': episodes}),
      if (anime?.durationMinutes case final minutes?)
        context.tr('{count} min', {'count': minutes}),
    ];
    final labels = <({String text, bool accent})>[
      if (anime?.status case final status?)
        (text: _titleCaseLabel(status.replaceAll('_', ' ')), accent: true),
      for (final genre in anime?.genres.take(2) ?? const <String>[])
        (text: genre, accent: false),
    ];
    final featuredLabel = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.star_rounded,
          size: shortTvHero ? 15 : 18,
          color: context.appPalette.accentBright,
        ),
        const SizedBox(width: 8),
        Text(
          context.tr("FEATURED"),
          key: const ValueKey('home-hero-featured-label'),
          style: TextStyle(
            color: context.appPalette.accentBright,
            fontSize: shortTvHero ? 12 : 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.35,
          ),
        ),
      ],
    );
    return Container(
      key: const ValueKey('home-hero'),
      height: resolvedHeroHeight,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(color: context.appPalette.surface),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF26050C), Color(0xFF080808)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: TetoUiMotion.duration(context, TetoUiMotion.heroArtwork),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            child: isLoading
                ? const ArtworkSkeleton(key: ValueKey('hero-loading'))
                : NetworkArtwork(
                    key: ValueKey('hero-art-${anime?.id ?? 0}'),
                    // AniList does not provide a wide banner for every title.
                    // A cover is still preferable to an apparently missing
                    // carousel background, and BoxFit.cover keeps it usable
                    // in the same hero frame.
                    url: anime?.bannerImageUrl ?? anime?.coverImageUrl,
                    cacheWidth: 1280,
                  ),
          ),
          const TetoArtworkScrim(hero: true),
          if (cinematicTv)
            Positioned(
              left: 34,
              top: 14,
              height: 52,
              child: Align(
                alignment: Alignment.centerLeft,
                child: featuredLabel,
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              cinematicTv ? 34 : (compact ? 15 : 18),
              cinematicTv ? 56 : (compact ? 24 : 30),
              cinematicTv ? 28 : (compact ? 15 : 24),
              shortTvHero ? 18 : (cinematicTv ? 28 : (compact ? 18 : 22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!cinematicTv) ...[
                  featuredLabel,
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  key: ValueKey('hero-title-${anime?.id ?? 0}'),
                  width: copyWidth,
                  height: titleHeight,
                  child: AnimatedSwitcher(
                    duration: TetoUiMotion.duration(
                      context,
                      TetoUiMotion.heroTitle,
                    ),
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    child: Align(
                      key: ValueKey('hero-title-text-${anime?.id ?? 0}'),
                      alignment: Alignment.centerLeft,
                      child: _HeroTitleText(
                        title: displayTitle,
                        fitEntireTitle: isTelevision,
                        style: titleStyle,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: shortTvHero ? 7 : 9),
                _HeroMetadataLine(score: anime?.score, values: facts),
                if (labels.isNotEmpty) ...[
                  SizedBox(height: shortTvHero ? 6 : 8),
                  _HeroLabelLine(labels: labels),
                ],
                const Spacer(),
                Wrap(
                  spacing: shortTvHero ? 8 : 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _TvButton(
                      key: const ValueKey('home-hero-watch-now'),
                      focusNode: focusNode,
                      autofocus: true,
                      icon: Icons.play_arrow_rounded,
                      label: 'Watch now',
                      onPressed: onOpen,
                      onFocusChanged: (focused) {
                        if (focused) onActionFocused(focusNode);
                      },
                      onKeyEvent: onActionKeyEvent,
                    ),
                    if (onManageList != null)
                      _TvButton(
                        key: const ValueKey('home-hero-my-list'),
                        focusNode: myListFocusNode,
                        primary: false,
                        icon: Icons.add_rounded,
                        label: 'My List',
                        onPressed: onManageList!,
                        onFocusChanged: (focused) {
                          if (focused) onActionFocused(myListFocusNode);
                        },
                        onKeyEvent: onActionKeyEvent,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!compact && itemCount > 1)
            Positioned(
              right: 20,
              bottom: 18,
              child: Row(
                children: [
                  for (var index = 0; index < itemCount; index++)
                    _HeroDot(active: index == activeIndex),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroTitleText extends StatelessWidget {
  const _HeroTitleText({
    required this.title,
    required this.fitEntireTitle,
    required this.style,
  });

  final String title;
  final bool fitEntireTitle;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      maxLines: fitEntireTitle ? null : 2,
      overflow: fitEntireTitle ? TextOverflow.visible : TextOverflow.ellipsis,
      softWrap: true,
      style: style,
    );
  }
}

double _measureHeroTitleHeight(
  BuildContext context, {
  required String title,
  required double width,
  required TextStyle? style,
}) {
  final painter = TextPainter(
    text: TextSpan(text: title, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout(maxWidth: width);
  return painter.height;
}

class _HeroMetadataLine extends StatelessWidget {
  const _HeroMetadataLine({required this.values, this.score});

  final double? score;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    void add(Widget child) {
      if (items.isNotEmpty) items.add(const _HeroBullet());
      items.add(child);
    }

    if (score != null) {
      add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_rounded,
              size: 16,
              color: context.appPalette.accentBright,
            ),
            const SizedBox(width: 5),
            _HeroInlineText(score!.toStringAsFixed(1)),
          ],
        ),
      );
    }
    for (final value in values) {
      add(_HeroInlineText(value));
    }
    return Wrap(
      spacing: 9,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: items,
    );
  }
}

class _HeroLabelLine extends StatelessWidget {
  const _HeroLabelLine({required this.labels});

  final List<({String text, bool accent})> labels;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (final label in labels) {
      if (items.isNotEmpty) items.add(const _HeroBullet());
      items.add(_HeroInlineText(label.text, accent: label.accent));
    }
    return Wrap(
      spacing: 9,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: items,
    );
  }
}

class _HeroInlineText extends StatelessWidget {
  const _HeroInlineText(this.text, {this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) => Text(
    context.tr(text),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: accent
          ? context.appPalette.accentBright
          : context.appPalette.primaryText.withValues(alpha: .82),
      fontSize: 13,
      fontWeight: accent ? FontWeight.w800 : FontWeight.w600,
    ),
  );
}

class _HeroBullet extends StatelessWidget {
  const _HeroBullet();

  @override
  Widget build(BuildContext context) => Text(
    '•',
    style: TextStyle(
      color: context.appPalette.primaryText.withValues(alpha: .62),
      fontSize: 12,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _HeroDot extends StatelessWidget {
  const _HeroDot({this.active = false});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: active ? 24 : 7,
      height: 7,
      margin: const EdgeInsets.only(left: 5),
      decoration: BoxDecoration(
        color: active ? context.appPalette.accentBright : Colors.white54,
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}

double _layoutValue(double roomy, double compact, double compactness) =>
    roomy + (compact - roomy) * compactness.clamp(0, 1);

({double height, double width}) _interpolatedPosterCardMetrics(
  BuildContext context, {
  required double compactness,
  required bool matchSearchDefault,
  required double availableWidth,
}) {
  final geometry = homePosterCardGeometry(
    screenWidth: MediaQuery.sizeOf(context).width,
    compactWindow: context.isCompactWidth,
    matchSearchDefault: matchSearchDefault,
    availableWidth: availableWidth,
    compactness: compactness,
  );
  return (height: geometry.height, width: geometry.width);
}

class _MediaShelf extends StatefulWidget {
  const _MediaShelf({
    required this.title,
    required this.items,
    required this.preferences,
    required this.onOpen,
    required this.onFocused,
    required this.onVerticalKey,
    required this.modernPosterSizing,
    this.landscape = false,
    this.onLeftEdge,
    this.onManage,
    this.onViewAll,
    this.headerAction,
    this.headerFocusNode,
    this.headerNotice,
    this.viewAllLabel = 'View all',
    super.key,
  });

  final String title;
  final List<_ShelfItem> items;
  final SettingsPreferences preferences;
  final ValueChanged<_ShelfItem> onOpen;
  final ValueChanged<int> onFocused;
  final KeyEventResult Function(KeyEvent event, int column) onVerticalKey;
  final bool modernPosterSizing;
  final bool landscape;
  final VoidCallback? onLeftEdge;
  final ValueChanged<_ShelfItem>? onManage;
  final Future<void> Function()? onViewAll;
  final Widget? headerAction;
  final FocusNode? headerFocusNode;
  final String? headerNotice;
  final String viewAllLabel;

  @override
  State<_MediaShelf> createState() => _MediaShelfState();
}

class _MediaShelfState extends State<_MediaShelf> {
  late final TvShelfFocusController _focusController;
  double _itemExtent = 0;
  double _itemSpacing = 0;
  final _viewAllFocus = FocusNode(debugLabel: 'home.latest-releases.view-all');

  @override
  void initState() {
    super.initState();
    _focusController = TvShelfFocusController(
      debugLabel: 'home.shelf.${widget.title}',
      itemCount: widget.items.length,
    );
  }

  @override
  void didUpdateWidget(covariant _MediaShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousIndex = _focusController.selectedIndex;
    final previous = previousIndex < oldWidget.items.length
        ? oldWidget.items[previousIndex]
        : null;
    final previousFocus = previousIndex < _focusController.itemCount
        ? _focusController.focusNodeAt(previousIndex)
        : null;
    final ownedFocus = previousFocus?.hasFocus == true;
    _focusController.syncItemCount(widget.items.length);
    if (previous?.release != null) {
      final next = widget.items.indexWhere(
        (item) => item.animeId == previous!.animeId,
      );
      if (next >= 0) {
        _focusController.rememberIndex(next);
        if (ownedFocus && next != previousIndex) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                identical(FocusManager.instance.primaryFocus, previousFocus)) {
              requestFocus(preferredIndex: next);
            }
          });
        }
      }
    }
  }

  bool requestFocus({int? preferredIndex}) {
    return _focusController.requestFocus(
      preferredIndex: preferredIndex,
      itemExtent: _itemExtent > 0 ? _itemExtent : null,
      spacing: _itemExtent > 0 ? _itemSpacing : null,
    );
  }

  @override
  void dispose() {
    _viewAllFocus.dispose();
    _focusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildShelf(context, availableWidth: constraints.maxWidth),
  );

  Widget _buildShelf(BuildContext context, {required double availableWidth}) {
    final compactness = widget.preferences.effectiveHomeLayoutCompactness;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final posterMetrics = _interpolatedPosterCardMetrics(
      context,
      compactness: compactness,
      matchSearchDefault: widget.modernPosterSizing,
      availableWidth: availableWidth,
    );
    final spacing = 12 * widget.preferences.effectiveContentDensityScale;
    final width = widget.landscape
        ? (screenWidth >= 1600
                  ? _layoutValue(350, 304, compactness)
                  : _layoutValue(278, 238, compactness)) *
              widget.preferences.thumbnailScale
        : posterMetrics.width * widget.preferences.thumbnailScale;
    final cardHeight = widget.landscape
        ? width * 9 / 16
        : posterMetrics.height * widget.preferences.thumbnailScale;
    final artworkHeight = widget.landscape
        ? cardHeight
        : cardHeight -
              (widget.preferences.showCardSubtitles ||
                      widget.items.any((item) => item.release != null)
                  ? defaultPosterCaptionHeight
                  : 46.0);
    _itemExtent = width;
    _itemSpacing = spacing;
    return Padding(
      padding: EdgeInsets.only(bottom: _layoutValue(18, 12, compactness)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShelfHeading(
            title: widget.title,
            primary: widget.headerAction,
            secondary: widget.onViewAll == null
                ? null
                : TvFocusable(
                    key: const ValueKey('home-latest-view-all'),
                    focusNode: _viewAllFocus,
                    onPressed: () async {
                      await widget.onViewAll!();
                      if (mounted) _viewAllFocus.requestFocus();
                    },
                    onKeyEvent: (_, event) {
                      if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                          event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                        if (event is KeyDownEvent) requestFocus();
                        return KeyEventResult.handled;
                      }
                      return widget.onVerticalKey(
                        event,
                        _focusController.selectedIndex,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              context.tr(widget.viewAllLabel),
                              style: TextStyle(
                                color: context.appPalette.accentBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: context.appPalette.accentBright,
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          SizedBox(
            height:
                (MediaQuery.sizeOf(context).width >= 840 ? 2 : 9) *
                widget.preferences.effectiveContentDensityScale,
          ),
          if (widget.headerNotice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                context.tr(widget.headerNotice!),
                style: TextStyle(
                  color: context.appPalette.mutedText,
                  fontSize: 11,
                ),
              ),
            ),
          SizedBox(
            height: cardHeight,
            child: ListView.separated(
              controller: _focusController.scrollController,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: widget.items.length,
              separatorBuilder: (_, _) => SizedBox(width: spacing),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                return DesktopContextMenu(
                  actions: [
                    DesktopMenuAction(
                      'Open / resume',
                      Icons.play_arrow_rounded,
                      () => widget.onOpen(item),
                    ),
                    if (widget.onManage != null)
                      DesktopMenuAction(
                        'Manage / tracking options',
                        Icons.bookmark_outline_rounded,
                        () => widget.onManage!(item),
                      ),
                  ],
                  child: _PosterCard(
                    item: item,
                    width: width,
                    artworkHeight: artworkHeight,
                    preferences: widget.preferences,
                    landscape: widget.landscape,
                    focusNode: _focusController.focusNodeAt(index),
                    onFocusChanged: (focused) {
                      if (!focused) return;
                      _focusController.rememberIndex(index);
                      _focusController.reveal(
                        index: index,
                        itemExtent: width,
                        spacing: spacing,
                      );
                      widget.onFocused(index);
                    },
                    onKeyEvent: (_, event) {
                      if (widget.headerFocusNode != null &&
                          event.logicalKey == LogicalKeyboardKey.arrowUp) {
                        if (event is KeyDownEvent) {
                          widget.headerFocusNode!.requestFocus();
                        }
                        return KeyEventResult.handled;
                      }
                      if (widget.onViewAll != null &&
                          event.logicalKey == LogicalKeyboardKey.arrowUp) {
                        if (event is KeyDownEvent) _viewAllFocus.requestFocus();
                        return KeyEventResult.handled;
                      }
                      final horizontal = _focusController.handleHorizontalKey(
                        event,
                        currentIndex: index,
                        itemExtent: width,
                        spacing: spacing,
                        onLeftEdge: widget.onLeftEdge,
                      );
                      if (horizontal == KeyEventResult.handled) {
                        return horizontal;
                      }
                      return widget.onVerticalKey(event, index);
                    },
                    onPressed: () => widget.onOpen(item),
                    onLongPress: widget.onManage == null
                        ? null
                        : () => widget.onManage!(item),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelfHeading extends StatelessWidget {
  const _ShelfHeading({required this.title, this.primary, this.secondary});
  final String title;
  final Widget? primary, secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final label = LocalizedText(
        title,
        style: Theme.of(context).textTheme.titleLarge,
      );
      if (primary == null && secondary == null) return label;
      final stacked =
          constraints.maxWidth < 600 ||
          (MediaQuery.textScalerOf(context).scale(1) > 1.25 &&
              constraints.maxWidth < 900);
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            const SizedBox(height: 4),
            Row(
              children: [
                if (primary != null)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: primary!,
                    ),
                  ),
                if (secondary != null) Flexible(child: secondary!),
              ],
            ),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: label),
          if (primary != null) Flexible(child: primary!),
          if (secondary != null) Flexible(child: secondary!),
        ],
      );
    },
  );
}

class _MediaShelfSkeleton extends StatelessWidget {
  const _MediaShelfSkeleton({
    required this.title,
    required this.preferences,
    required this.modernPosterSizing,
    this.headerAction,
  });

  final String title;
  final SettingsPreferences preferences;
  final bool modernPosterSizing;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildSkeleton(context, availableWidth: constraints.maxWidth),
  );

  Widget _buildSkeleton(
    BuildContext context, {
    required double availableWidth,
  }) {
    final compactness = preferences.effectiveHomeLayoutCompactness;
    final posterMetrics = _interpolatedPosterCardMetrics(
      context,
      compactness: compactness,
      matchSearchDefault: modernPosterSizing,
      availableWidth: availableWidth,
    );
    final width = posterMetrics.width * preferences.thumbnailScale;
    final cardHeight = posterMetrics.height * preferences.thumbnailScale;
    final artworkHeight =
        cardHeight -
        (preferences.showCardSubtitles ? defaultPosterCaptionHeight : 46.0);
    return Padding(
      padding: EdgeInsets.only(bottom: _layoutValue(18, 12, compactness)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShelfHeading(title: title, primary: headerAction),
          SizedBox(
            height:
                (MediaQuery.sizeOf(context).width >= 840 ? 2 : 9) *
                preferences.effectiveContentDensityScale,
          ),
          SizedBox(
            height: cardHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 8,
              separatorBuilder: (_, _) => SizedBox(
                width: 10 * preferences.effectiveContentDensityScale,
              ),
              itemBuilder: (_, _) => SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: artworkHeight,
                      child: const ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                        child: ArtworkSkeleton(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(
                      height: defaultPosterTitleHeight,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: _SkeletonLine(widthFactor: .88),
                      ),
                    ),
                    if (preferences.showCardSubtitles) ...[
                      const SizedBox(height: 5),
                      const _SkeletonLine(widthFactor: .58),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaShelfNotice extends StatelessWidget {
  const _MediaShelfNotice({
    required this.title,
    required this.message,
    required this.preferences,
    this.onRetry,
    this.actionLabel = 'Retry',
    this.retryFocusNode,
    this.onKeyEvent,
    this.onFocusChanged,
    this.headerAction,
  });

  final String title;
  final String message;
  final SettingsPreferences preferences;
  final VoidCallback? onRetry;
  final String actionLabel;
  final FocusNode? retryFocusNode;
  final FocusOnKeyEventCallback? onKeyEvent;
  final ValueChanged<bool>? onFocusChanged;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) {
    final compactness = preferences.effectiveHomeLayoutCompactness;
    return Padding(
      padding: EdgeInsets.only(bottom: _layoutValue(18, 12, compactness)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShelfHeading(title: title, primary: headerAction),
          SizedBox(
            height:
                (MediaQuery.sizeOf(context).width >= 840 ? 4 : 9) *
                preferences.effectiveContentDensityScale,
          ),
          Container(
            key: ValueKey('home-shelf-notice-$title'),
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(message),
                  key: ValueKey('home-empty-${title.toLowerCase()}'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.appPalette.mutedText,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 12),
                  TetoRetryButton(
                    onPressed: onRetry!,
                    label: actionLabel,
                    icon: actionLabel == 'View all'
                        ? Icons.chevron_right_rounded
                        : Icons.refresh_rounded,
                    focusNode: retryFocusNode,
                    onKeyEvent: onKeyEvent,
                    onFocusChanged: onFocusChanged,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: widthFactor,
    child: Container(
      height: 7,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(99),
      ),
    ),
  );
}

String _localizedShelfSubtitle(
  BuildContext context,
  String subtitle, {
  int? durationMinutes,
}) {
  final episodes = RegExp(
    r'^(\d+) episodes( • Completed)?$',
  ).firstMatch(subtitle);
  if (episodes != null) {
    final count = catalogEpisodeCountLabel(
      context,
      episodes: episodes[1]!,
      durationMinutes: durationMinutes,
    );
    return episodes[2] == null ? count : '$count • ${context.tr('Completed')}';
  }
  return context.tr(subtitle);
}

class _PosterCard extends ConsumerWidget {
  const _PosterCard({
    required this.item,
    required this.width,
    required this.artworkHeight,
    required this.onPressed,
    required this.preferences,
    required this.focusNode,
    required this.onFocusChanged,
    required this.onKeyEvent,
    this.landscape = false,
    this.onLongPress,
  });

  final _ShelfItem item;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final double width;
  final double artworkHeight;
  final SettingsPreferences preferences;
  final FocusNode focusNode;
  final ValueChanged<bool> onFocusChanged;
  final FocusOnKeyEventCallback onKeyEvent;
  final bool landscape;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (landscape) return _buildLandscape(context, ref);
    AnimeSummary? historyAnime;
    if (item.historyMediaId case final mediaId? when mediaId > 0) {
      // Check already-loaded Home catalog data first. Only mounted history
      // cards need a missing lookup, shared with Details and its disk cache;
      // loading/failure must never block the saved resume position.
      historyAnime =
          ref.watch(
            trendingAnimeProvider.select(
              (value) => _historyCatalogMatch(value.valueOrNull, mediaId),
            ),
          ) ??
          ref.watch(
            seasonalAnimeProvider.select(
              (value) => _historyCatalogMatch(value.valueOrNull, mediaId),
            ),
          ) ??
          ref.watch(animeDetailsProvider(mediaId)).valueOrNull;
      if (historyAnime?.id != mediaId) historyAnime = null;
    }
    final airingStatus = historyAnime?.status ?? item.airingStatus;
    final score = historyAnime?.score ?? item.score;
    final releaseYear = historyAnime?.seasonYear ?? item.releaseYear;
    return SizedBox(
      key: ValueKey('home-poster-card-${item.animeId ?? item.title}'),
      width: width,
      child: TvFocusable(
        focusNode: focusNode,
        onFocusChanged: onFocusChanged,
        onKeyEvent: onKeyEvent,
        onPressed: onPressed,
        onLongPress: onLongPress,
        focusScale: 1.025,
        borderRadius: BorderRadius.circular(7),
        child: ColoredBox(
          color: Colors.black,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: ValueKey('home-artwork-${item.animeId ?? item.title}'),
                height: artworkHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (item.coverImageUrl == null)
                        ColoredBox(
                          color: context.appPalette.accent,
                          child: const Center(
                            child: Icon(
                              Icons.play_circle_outline_rounded,
                              color: Colors.white,
                              size: 40,
                            ),
                          ),
                        )
                      else
                        NetworkArtwork(
                          url: item.coverImageUrl,
                          cacheWidth: 190,
                        ),
                      if (item.release != null)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: context.appPalette.accent.withValues(
                                alpha: .95,
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              child: Text(
                                latestReleaseEpisodeLabel(
                                  context,
                                  item.release!,
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (item.release == null &&
                          animeAiringStatusLabel(airingStatus) != null)
                        Positioned(
                          left: 5,
                          right: 5,
                          top: 5,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: PosterAiringStatusBadge(
                              status: airingStatus,
                            ),
                          ),
                        ),
                      if (item.sourceUrl != null)
                        Positioned(
                          right: 5,
                          top: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xE6101720),
                              border: Border.all(color: Colors.white38),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Text(
                                context.tr("SIMKL"),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (preferences.showPosterMetadata && item.isAnime)
                        Positioned(
                          left: 4,
                          right: 4,
                          bottom: 4,
                          child: PosterAnimeMetadataOverlay(
                            score: score,
                            releaseYear: releaseYear,
                            status: airingStatus,
                            malId: historyAnime?.idMal ?? item.malMediaId,
                            hasJapaneseVoiceCast:
                                historyAnime?.hasJapaneseVoiceCast ??
                                item.hasJapaneseVoiceCast,
                            countryOfOrigin:
                                historyAnime?.countryOfOrigin ??
                                item.countryOfOrigin,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: defaultPosterTitleHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: LocalizedAnimeTitle(
                    item.title,
                    aniListId: item.animeId,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.appPalette.primaryText,
                      fontSize: 11,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (preferences.showCardSubtitles || item.release != null)
                SizedBox(
                  height: 14,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
                    child: Text(
                      _localizedShelfSubtitle(
                        context,
                        item.subtitle,
                        durationMinutes: item.durationMinutes,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appPalette.mutedText,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (item.progress != null) ...[
                const SizedBox(height: 5),
                LinearProgressIndicator(
                  value: item.progress,
                  minHeight: 3,
                  backgroundColor: Colors.white12,
                  color: context.appPalette.accentBright,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLandscape(BuildContext context, WidgetRef ref) {
    final episode = item.episodeNumber;
    final mediaId =
        item.animeId ??
        (item.trackerProgress != null && item.malMediaId != null
            ? ref
                  .watch(trackerWatchingAniListIdProvider(item.malMediaId!))
                  .valueOrNull
            : null);
    final episodeMetadata =
        mediaId != null && mediaId > 0 && episode != null && episode > 0
        ? ref.watch(animeEpisodeMetadataProvider(mediaId)).valueOrNull
        : null;
    final currentEpisodeMetadata = episodeMetadata?[episode];
    final episodeArtwork = currentEpisodeMetadata?.episode == episode
        ? currentEpisodeMetadata?.thumbnailUrl
        : null;
    final catalogAnime = mediaId == null
        ? null
        : ref.watch(
                trendingAnimeProvider.select(
                  (value) => _historyCatalogMatch(value.valueOrNull, mediaId),
                ),
              ) ??
              ref.watch(
                seasonalAnimeProvider.select(
                  (value) => _historyCatalogMatch(value.valueOrNull, mediaId),
                ),
              );
    final malId = catalogAnime?.idMal ?? item.malMediaId;
    return SizedBox(
      width: width,
      child: TvFocusable(
        focusNode: focusNode,
        onFocusChanged: onFocusChanged,
        onKeyEvent: onKeyEvent,
        onPressed: onPressed,
        onLongPress: onLongPress,
        focusScale: 1.025,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            key: ValueKey(
              '${item.trackerProgress == null ? 'home-continue' : 'home-tracker-watching'}-card-${item.animeId ?? item.title}',
            ),
            fit: StackFit.expand,
            children: [
              NetworkArtwork(
                url: episodeArtwork ?? item.coverImageUrl,
                fallbackUrl: item.coverImageUrl,
                cacheWidth: 560,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Color(0xF2000000)],
                    stops: [.34, 1],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: item.progress == null ? 12 : 19,
                child: LocalizedAnimeTitle(
                  item.title,
                  aniListId: item.animeId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.appPalette.primaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    shadows: const [Shadow(color: Colors.black, blurRadius: 8)],
                  ),
                ),
              ),
              if (preferences.showPosterMetadata && item.isAnime)
                Positioned(
                  left: 8,
                  right: 80,
                  top: 8,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: PosterAudioBadge(
                      malId: malId,
                      hasJapaneseVoiceCast:
                          catalogAnime?.hasJapaneseVoiceCast ??
                          item.hasJapaneseVoiceCast,
                      countryOfOrigin:
                          catalogAnime?.countryOfOrigin ?? item.countryOfOrigin,
                    ),
                  ),
                ),
              if (episode != null && episode > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .82),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      context.tr("EP {value1}", {'value1': episode}),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              if (item.progress case final progress?)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: Colors.white24,
                      color: context.appPalette.accentBright,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TvButton extends StatelessWidget {
  const _TvButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.autofocus = false,
    this.focusNode,
    this.onFocusChanged,
    this.onKeyEvent,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final bool autofocus;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocusChanged;
  final FocusOnKeyEventCallback? onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelLarge!.copyWith(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w900,
      height: 1,
      leadingDistribution: TextLeadingDistribution.even,
    );
    return TvFocusable(
      autofocus: autofocus,
      focusNode: focusNode,
      onFocusChanged: onFocusChanged,
      onKeyEvent: onKeyEvent,
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(8),
      focusScale: 1.03,
      child: Container(
        constraints: BoxConstraints(minWidth: primary ? 132 : 112),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: primary
              ? context.appPalette.accent
              : Colors.black.withValues(alpha: .48),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: primary
                ? context.appPalette.accentBright.withValues(alpha: .76)
                : context.appPalette.primaryText.withValues(alpha: .2),
            width: 1.1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: Colors.white),
            const SizedBox(width: 7),
            Transform.translate(
              offset: Offset(0, iconLabelVerticalOffset(context, labelStyle)),
              child: Text(context.tr(label), style: labelStyle),
            ),
          ],
        ),
      ),
    );
  }
}

List<_ShelfItem> _mergeContinueWatching({
  required List<PlaybackCheckpoint>? localHistory,
  required List<HomeTrackedAnime>? trackedWatching,
  required Set<int> dismissedIds,
  required TitleLanguagePreference titlePreference,
}) {
  final merged = <_ShelfItem>[];
  final localAniListIds = <int>{};
  final localMalIds = <int>{};
  final localAniListIndexes = <int, int>{};
  final localMalIndexes = <int, int>{};
  final localTitlePriorities = <int, int>{};

  // Recent local playback contains the most useful resume position, so it is
  // deliberately added first and wins whenever the tracker has the same media
  // ID. A local checkpoint must not hide unrelated titles from MAL or AniList.
  for (final checkpoint in localHistory ?? const <PlaybackCheckpoint>[]) {
    if (checkpoint.completed ||
        !localAniListIds.add(checkpoint.anilistMediaId)) {
      continue;
    }
    if (checkpoint.malMediaId case final malId?) localMalIds.add(malId);
    final index = merged.length;
    merged.add(_ShelfItem.fromCheckpoint(checkpoint));
    localAniListIndexes[checkpoint.anilistMediaId] = index;
    if (checkpoint.malMediaId case final malId?) {
      localMalIndexes[malId] = index;
    }
  }

  final seenTrackerIds = <String>{};
  for (final tracked in trackedWatching ?? const <HomeTrackedAnime>[]) {
    final aniListId =
        tracked.anilistId ??
        (tracked.provider == TrackingProvider.anilist
            ? tracked.tracked.mediaId
            : null);
    final malId =
        tracked.malId ??
        (tracked.provider == TrackingProvider.myAnimeList
            ? tracked.tracked.mediaId
            : null);
    if (aniListId != null && dismissedIds.contains(aniListId)) continue;

    final matchesLocal =
        (aniListId != null && localAniListIds.contains(aniListId)) ||
        (malId != null && localMalIds.contains(malId));
    if (matchesLocal) {
      final index = aniListId == null
          ? localMalIndexes[malId]
          : localAniListIndexes[aniListId] ?? localMalIndexes[malId];
      if (index != null) {
        // Keep the local checkpoint's episode, position, and progress while
        // applying the independently selected Title Language whenever a
        // tracker has richer title metadata. A direct AniList identity wins
        // over a secondary MAL cross-reference regardless of provider order.
        final directAniListMatch =
            aniListId != null && localAniListIndexes[aniListId] == index;
        final titlePriority = directAniListMatch ? 2 : 1;
        final replaceTitle = titlePriority > (localTitlePriorities[index] ?? 0);
        merged[index] = merged[index].copyWith(
          title: replaceTitle
              ? tracked.tracked.displayTitle(titlePreference)
              : null,
          trackingItems: [...merged[index].trackingItems, tracked],
          sourceUrl: merged[index].sourceUrl ?? tracked.effectiveSimklSourceUrl,
        );
        if (replaceTitle) localTitlePriorities[index] = titlePriority;
      }
      continue;
    }

    final trackerKey = '${tracked.provider.name}:${tracked.tracked.mediaId}';
    if (!seenTrackerIds.add(trackerKey)) continue;
    merged.add(_ShelfItem.fromTracked(tracked, titlePreference));
  }

  return merged.isEmpty ? _HomeScreenState._connectTracking : merged;
}

class _ShelfItem {
  const _ShelfItem(
    this.title,
    this.subtitle, {
    this.progress,
    this.animeId,
    this.coverImageUrl,
    this.route,
    this.score,
    this.releaseYear,
    this.durationMinutes,
    this.historyMediaId,
    this.airingStatus,
    this.malMediaId,
    this.sourceUrl,
    this.trackingItems = const [],
    this.episodeNumber,
    this.trackerProgress,
    this.hasJapaneseVoiceCast = false,
    this.countryOfOrigin,
    this.release,
  });

  final String title;
  final String subtitle;
  final double? progress;
  final int? animeId;
  final String? coverImageUrl;
  final String? route;
  final double? score;
  final int? releaseYear;
  final int? durationMinutes;
  final int? historyMediaId;
  final String? airingStatus;
  final int? malMediaId;
  final String? sourceUrl;
  final List<HomeTrackedAnime> trackingItems;
  final int? episodeNumber;
  final int? trackerProgress;
  final bool hasJapaneseVoiceCast;
  final String? countryOfOrigin;
  final LatestRelease? release;

  bool get isAnime =>
      animeId != null || malMediaId != null || trackingItems.isNotEmpty;

  TrackingMediaIds get trackingIds {
    int? valid(int? id) => id != null && id > 0 ? id : null;
    int? nativeId(TrackingProvider provider) => trackingItems
        .where((item) => item.provider == provider)
        .map((item) => valid(item.tracked.mediaId))
        .whereType<int>()
        .firstOrNull;
    return TrackingMediaIds(
      anilistId: valid(animeId),
      malId: valid(malMediaId),
      kitsuId: nativeId(TrackingProvider.kitsu),
      simklId: nativeId(TrackingProvider.simkl),
    );
  }

  factory _ShelfItem.fromAnime(
    AnimeSummary anime,
    TitleLanguagePreference titlePreference,
  ) {
    return _ShelfItem(
      anime.displayTitle(titlePreference),
      anime.episodes == null ? '' : '${anime.episodes} episodes',
      animeId: anime.id,
      malMediaId: anime.idMal,
      coverImageUrl: anime.coverImageUrl,
      score: anime.score,
      releaseYear: anime.seasonYear,
      durationMinutes: anime.durationMinutes,
      airingStatus: anime.status,
      hasJapaneseVoiceCast: anime.hasJapaneseVoiceCast,
      countryOfOrigin: anime.countryOfOrigin,
    );
  }

  factory _ShelfItem.fromCheckpoint(PlaybackCheckpoint checkpoint) {
    return _ShelfItem(
      checkpoint.title,
      'Episode ${checkpoint.episode} • ${_shortDuration(checkpoint.position)}',
      progress: checkpoint.progress,
      animeId: checkpoint.anilistMediaId,
      coverImageUrl: checkpoint.coverImageUrl,
      historyMediaId: checkpoint.anilistMediaId,
      malMediaId: checkpoint.malMediaId,
      episodeNumber: checkpoint.episode,
    );
  }

  _ShelfItem copyWith({
    String? title,
    String? subtitle,
    String? sourceUrl,
    List<HomeTrackedAnime>? trackingItems,
    LatestRelease? release,
  }) => _ShelfItem(
    title ?? this.title,
    subtitle ?? this.subtitle,
    progress: progress,
    animeId: animeId,
    coverImageUrl: coverImageUrl,
    route: route,
    score: score,
    releaseYear: releaseYear,
    durationMinutes: durationMinutes,
    historyMediaId: historyMediaId,
    airingStatus: airingStatus,
    malMediaId: malMediaId,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    trackingItems: trackingItems ?? this.trackingItems,
    episodeNumber: episodeNumber,
    trackerProgress: trackerProgress,
    hasJapaneseVoiceCast: hasJapaneseVoiceCast,
    countryOfOrigin: countryOfOrigin,
    release: release ?? this.release,
  );

  factory _ShelfItem.fromTrackerWatching(
    TrackerWatchingEntry entry,
    TitleLanguagePreference titlePreference,
  ) => _ShelfItem(
    entry.primary.tracked.displayTitle(titlePreference),
    'Episode ${entry.nextEpisode}',
    animeId: entry.anilistId,
    malMediaId: entry.malId,
    coverImageUrl: entry.primary.coverImageUrl,
    episodeNumber: entry.nextEpisode,
    trackerProgress: entry.completedEpisodes,
    progress: entry.totalEpisodes == null
        ? 0
        : (entry.completedEpisodes / entry.totalEpisodes!).clamp(0, 1),
    trackingItems: entry.items,
    airingStatus: entry.primary.tracked.airingStatus,
    sourceUrl: entry.primary.effectiveSimklSourceUrl,
  );

  factory _ShelfItem.fromTracked(
    HomeTrackedAnime item,
    TitleLanguagePreference titlePreference,
  ) {
    final tracked = item.tracked;
    final subtitle = switch (tracked.status) {
      TrackingListStatus.watching =>
        'Episode ${tracked.progress}'
            '${tracked.totalEpisodes == null ? '' : ' of ${tracked.totalEpisodes}'}',
      TrackingListStatus.planToWatch => 'Plan to watch',
      TrackingListStatus.completed =>
        tracked.totalEpisodes == null
            ? 'Completed'
            : '${tracked.totalEpisodes} episodes • Completed',
      TrackingListStatus.dropped => 'Dropped',
      TrackingListStatus.onHold => 'On hold',
    };
    return _ShelfItem(
      tracked.displayTitle(titlePreference),
      subtitle,
      progress: tracked.totalEpisodes == null || tracked.totalEpisodes == 0
          ? null
          : (tracked.progress / tracked.totalEpisodes!).clamp(0, 1),
      animeId: item.anilistId,
      malMediaId: item.malId,
      coverImageUrl: item.coverImageUrl,
      route: item.anilistId == null
          ? Uri(
              path: '/search',
              queryParameters: {'q': tracked.title},
            ).toString()
          : null,
      airingStatus: tracked.airingStatus,
      sourceUrl: item.effectiveSimklSourceUrl,
      trackingItems: [item],
      episodeNumber: tracked.progress > 0 ? tracked.progress : null,
    );
  }
}

enum _HomeShowAction { open, viewSource, removeLocal }

List<_ShelfItem>? _historyShelfItems({
  required List<PlaybackCheckpoint>? localHistory,
  required TrackingHomeData? tracking,
}) {
  if (localHistory == null) return null;
  final tracked = <HomeTrackedAnime>[
    ...?tracking?.watching,
    ...?tracking?.planToWatch,
    ...?tracking?.completed,
  ];
  return [
    for (final checkpoint in localHistory)
      _historyShelfItem(checkpoint: checkpoint, tracked: tracked),
  ];
}

_ShelfItem _historyShelfItem({
  required PlaybackCheckpoint checkpoint,
  required List<HomeTrackedAnime> tracked,
}) {
  final matches = [
    for (final item in tracked)
      if (matchesTrackingIds(
        item,
        anilistId: checkpoint.anilistMediaId,
        malId: checkpoint.malMediaId,
      ))
        item,
  ];
  String? simklSourceUrl;
  for (final item in matches) {
    simklSourceUrl ??= item.effectiveSimklSourceUrl;
  }
  return _ShelfItem.fromCheckpoint(
    checkpoint,
  ).copyWith(trackingItems: matches, sourceUrl: simklSourceUrl);
}

AnimeSummary? _historyCatalogMatch(List<AnimeSummary>? catalog, int mediaId) {
  for (final anime in catalog ?? const <AnimeSummary>[]) {
    if (anime.id == mediaId) return anime;
  }
  return null;
}

bool _isTrackedAnime(AnimeSummary anime, List<HomeTrackedAnime> tracked) {
  final normalized = _normalizedAnimeTitle(anime.title);
  return tracked.any((item) {
    if (matchesTrackingIds(item, anilistId: anime.id, malId: anime.idMal)) {
      return true;
    }
    return _normalizedAnimeTitle(item.tracked.title) == normalized;
  });
}

String _normalizedAnimeTitle(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

String _titleCaseLabel(String value) {
  final normalized = value.trim().replaceAll('_', ' ').toLowerCase();
  if (normalized.isEmpty) return value;
  return '${normalized[0].toUpperCase()}${normalized.substring(1)}';
}

String _shortDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
