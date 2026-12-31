import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/streaming/presentation/stream_source_setup_notice.dart';
import 'http_stream_addons_panel.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_error.dart';
import 'package:anime_tv/features/aniyomi/presentation/aniyomi_screen.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/aniyomi/presentation/aniyomi_extension_filter_dialog.dart';
import 'dart:async';

import 'package:anime_tv/core/config/feature_availability.dart';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/teto_switch_indicator.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/widgets/source_audio_badge.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/application/setup_extension_selection_controller.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/marketplace/presentation/source_pairing_dialog.dart';
import 'package:anime_tv/features/marketplace/presentation/installed_provider_card.dart';
import 'package:anime_tv/features/marketplace/presentation/manga_catalog_sources_panel.dart';
import 'package:anime_tv/features/marketplace/presentation/source_links_dialog.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

enum ManageSourcesTab { installed, browse, repositories }

class MarketplaceScreen extends ConsumerStatefulWidget {
  const MarketplaceScreen({
    this.initialTab = ManageSourcesTab.installed,
    this.setupMode = false,
    this.setupHeader,
    this.onSetupInstallBusyChanged,
    this.setupSelectionController,
    this.setupContinueFocusNode,
    super.key,
  });
  final ManageSourcesTab initialTab;

  /// Reuses the real catalog and approval flow inside onboarding's own chrome.
  final bool setupMode;

  /// Onboarding guidance shares the catalog viewport so large text and short
  /// displays can scroll it away while the parent keeps its actions visible.
  final Widget? setupHeader;
  final ValueChanged<bool>? onSetupInstallBusyChanged;
  final SetupExtensionSelectionController? setupSelectionController;
  final FocusNode? setupContinueFocusNode;

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceFocusTarget {
  const _MarketplaceFocusTarget(this.node, this.rect);

  final FocusNode node;
  final Rect rect;
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen> {
  final _hubFocus = FocusNode(
    debugLabel: 'Manage sources hub',
    canRequestFocus: false,
  );
  final _search = TextEditingController();
  final _contentScroll = ScrollController();
  late ManageSourcesTab _tab;
  bool _httpPanelVisible = false;
  @override
  void initState() {
    super.initState();
    _tab = widget.setupMode ? ManageSourcesTab.browse : widget.initialTab;
    _search.addListener(() => setState(() {}));
    _attachSelectionController();
  }

  void _attachSelectionController() => widget.setupSelectionController?.attach(
    owner: this,
    install: _installSelected,
    focusCatalog: _returnToCatalog,
  );

  @override
  void didUpdateWidget(covariant MarketplaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setupSelectionController != widget.setupSelectionController) {
      oldWidget.setupSelectionController?.detach(this);
      _attachSelectionController();
    }
  }

  void _publishSelection() => widget.setupSelectionController?.update(
    count: _selectionCount,
    installing: _batchBusy,
    message: _batchStatus,
  );

  void _selectTab(ManageSourcesTab tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
  }

  final FocusNode _backFocus = FocusNode(debugLabel: 'Marketplace: Settings');
  final FocusNode _refreshFocus = FocusNode(debugLabel: 'Marketplace: Refresh');
  final FocusNode _phoneFocus = FocusNode(
    debugLabel: 'Marketplace: Add sources with phone',
  );
  final FocusNode _addManifestFocus = FocusNode(
    debugLabel: 'Marketplace: Add Torrent source manifests',
  );
  final FocusNode _testAllProvidersFocus = FocusNode(
    debugLabel: 'Marketplace: Test all installed providers',
  );
  final FocusNode _languageFilterFocus = FocusNode(
    debugLabel: 'Marketplace: Filter provider language',
  );
  final FocusNode _catalogSortFocus = FocusNode(
    debugLabel: 'Marketplace: Sort available providers',
  );
  final Map<String, FocusNode> _dynamicFocusNodes = {};
  String? _catalogLanguage;
  bool _catalogLanguageChanged = false;
  SourceCatalogKind _catalogMediaKind = SourceCatalogKind.all;
  MarketplaceCatalogSort _catalogSort = MarketplaceCatalogSort.name;
  AniyomiCatalogFilters _extensionFilters = const AniyomiCatalogFilters();
  SourceAudioFilter _audioFilter = SourceAudioFilter.all;
  final _selectedWeb = <String, MarketplaceAddon>{};
  final _selectedNative = <String, AniyomiRepositoryExtension>{};
  bool _batchBusy = false;
  String? _batchStatus;
  bool _navigationScrollPending = false;
  FocusNode? _lastCatalogFocus;

  int get _selectionCount => _selectedWeb.length + _selectedNative.length;

  Future<bool> _installSelected() async {
    if (!FeatureAvailability.extensionCatalogs) return true;
    if (_batchBusy) return false;
    if (_selectionCount == 0) return true;
    final web = _selectedWeb.values.toList();
    final native = _selectedNative.values.toList();
    final nativeController = native.isEmpty
        ? null
        : ref.read(aniyomiControllerProvider.notifier);
    final access = nativeController?.gateway.generation;
    final webController = ref.read(marketplaceControllerProvider.notifier);
    final inspected =
        <
          ({
            AniyomiRepositoryExtension extension,
            String id,
            String signer,
            bool requiresLocalProxy,
          })
        >[];
    final failures = <String>[];
    final discoveryFailures = <String>[];
    var installed = 0;
    setState(() {
      _batchBusy = true;
      _batchStatus = null;
    });
    _publishSelection();
    widget.onSetupInstallBusyChanged?.call(true);
    try {
      // Verify every APK before the single batch trust review. Never replace
      // native inspection, signature validation or the approval lease.
      for (final extension in native) {
        if (!mounted) return false;
        setState(() {
          _batchStatus = context.tr('Checking extensions…');
        });
        _publishSelection();
        try {
          final result = await nativeController!.inspect(extension);
          nativeController.gateway.check(access!);
          inspected.add((
            extension: extension,
            id: result['inspectionId'] as String,
            signer: result['certificateSha256'] as String,
            requiresLocalProxy: result['requiresLocalProxy'] == true,
          ));
        } catch (_) {
          failures.add(extension.name);
        }
      }
      if (!mounted) return false;
      if (web.isNotEmpty || inspected.isNotEmpty) {
        final accepted = await showTetoDialog<bool>(
          context: context,
          builder: (dialogContext) => TetoDialogPanel(
            title: 'Install selected extensions?',
            icon: Icons.extension_outlined,
            message:
                'Extensions are third-party executable code. Install only ones you trust. Signature verification checks identity, not safety.',
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final addon in web)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('${addon.name} • Seanime'),
                  ),
                for (final entry in inspected)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${entry.extension.name} • Aniyomi'),
                        Text(entry.extension.packageName),
                        if (entry.extension.kind == AniyomiMediaKind.anime &&
                            entry.requiresLocalProxy)
                          LocalizedText(
                            'Playback unavailable • this extension includes a local streaming server that TetoTV does not support.',
                            style: TextStyle(
                              color: Theme.of(dialogContext).colorScheme.error,
                            ),
                          ),
                        const LocalizedText('Verified signer (SHA-256)'),
                        SelectableText(entry.signer),
                      ],
                    ),
                  ),
                if (web.isNotEmpty)
                  const LocalizedText(
                    'This third-party provider may access public HTTPS websites. It cannot access TetoTV tokens, device files, or native Android APIs. Only install repositories you trust.',
                  ),
                if (failures.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const LocalizedText(
                    'These extensions could not be installed. Keep them selected to retry.',
                  ),
                  for (final name in failures) Text(name),
                ],
              ],
            ),
            actions: [
              TetoPanelAction(
                label: 'Cancel',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.of(dialogContext).pop(false),
              ),
              TetoPanelAction(
                label: 'Install selected',
                icon: Icons.download_rounded,
                primary: true,
                onPressed: () => Navigator.of(dialogContext).pop(true),
              ),
            ],
          ),
        );
        if (!mounted || accepted != true) return false;
        final total = web.length + inspected.length;
        var completed = 0;
        void progress() {
          setState(() {
            _batchStatus = context.tr('Installing {current} of {total}…', {
              'current': completed + 1,
              'total': total,
            });
          });
          _publishSelection();
        }

        for (final addon in web) {
          if (!mounted) return false;
          progress();
          try {
            await webController.install(addon);
            if (!mounted) return false;
            _selectedWeb.remove(addon.id);
            installed++;
          } catch (_) {
            failures.add(addon.name);
          }
          completed++;
        }
        for (final entry in inspected) {
          if (!mounted) return false;
          progress();
          try {
            nativeController!.gateway.check(access!);
            await nativeController.approve(entry.id);
            if (!mounted) return false;
            _selectedNative.remove(entry.extension.identityKey);
            installed++;
            if (ref
                    .read(aniyomiControllerProvider)
                    .readiness[entry.extension.identityKey]
                    ?.stage ==
                AniyomiReadinessStage.failed) {
              discoveryFailures.add(entry.extension.name);
            }
          } catch (_) {
            failures.add(entry.extension.name);
          }
          completed++;
        }
      }
      if (!mounted) return false;
      setState(() {
        _batchStatus = context.tr('{count} installed', {'count': installed});
      });
      if (failures.isNotEmpty || discoveryFailures.isNotEmpty) {
        await showTetoDialog<void>(
          context: context,
          builder: (dialogContext) => TetoDialogPanel(
            title: failures.isNotEmpty
                ? 'Some extensions could not be installed'
                : 'Some extensions need attention',
            icon: Icons.error_outline_rounded,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (failures.isNotEmpty) ...[
                  const LocalizedText(
                    'These extensions could not be installed. Keep them selected to retry.',
                  ),
                  for (final name in failures) Text(name),
                ],
                if (discoveryFailures.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const LocalizedText(
                    'Extension installed, but source discovery failed. Retry from Installed extensions.',
                  ),
                  for (final name in discoveryFailures) Text(name),
                ],
              ],
            ),
            actions: [
              TetoPanelAction(
                label: 'Close',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ],
          ),
        );
      }
      return failures.isEmpty && discoveryFailures.isEmpty;
    } finally {
      if (mounted) {
        setState(() => _batchBusy = false);
        _publishSelection();
      }
      widget.onSetupInstallBusyChanged?.call(false);
    }
  }

  FocusNode _dynamicFocus(String key, String debugLabel) => _dynamicFocusNodes
      .putIfAbsent(key, () => FocusNode(debugLabel: debugLabel));

  @override
  void dispose() {
    widget.setupSelectionController?.detach(this);
    _contentScroll.dispose();
    _hubFocus.dispose();
    _search.dispose();
    _backFocus.dispose();
    _refreshFocus.dispose();
    _phoneFocus.dispose();
    _addManifestFocus.dispose();
    _testAllProvidersFocus.dispose();
    _languageFilterFocus.dispose();
    _catalogSortFocus.dispose();
    for (final node in _dynamicFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  _MarketplaceFocusTarget? _focusTarget(FocusNode node) {
    if (!node.canRequestFocus) return null;
    final focusContext = node.context;
    if (focusContext == null || !focusContext.mounted) return null;
    try {
      final renderObject = focusContext.findRenderObject();
      if (renderObject == null || !renderObject.attached) return null;
      final rect = node.rect;
      return rect.isFinite ? _MarketplaceFocusTarget(node, rect) : null;
    } catch (_) {
      // A lazy sliver can detach between the context, render-object, and rect
      // checks. Treat transient geometry as unavailable; the next D-pad event
      // rebuilds the graph after layout instead of crashing the application.
      return null;
    }
  }

  List<List<_MarketplaceFocusTarget>> _groupByVisualRow(
    Iterable<FocusNode> candidates,
  ) {
    final nodes = candidates.map(_focusTarget).nonNulls.toList()
      ..sort((a, b) {
        final vertical = a.rect.center.dy.compareTo(b.rect.center.dy);
        return vertical != 0
            ? vertical
            : a.rect.center.dx.compareTo(b.rect.center.dx);
      });
    final rows = <List<_MarketplaceFocusTarget>>[];
    for (final node in nodes) {
      if (rows.isEmpty ||
          (rows.last.first.rect.center.dy - node.rect.center.dy).abs() > 12) {
        rows.add(<_MarketplaceFocusTarget>[node]);
      } else {
        rows.last.add(node);
      }
    }
    for (final row in rows) {
      row.sort((a, b) => a.rect.center.dx.compareTo(b.rect.center.dx));
    }
    return rows;
  }

  List<List<_MarketplaceFocusTarget>> _navigationRows() {
    // Build the graph from mounted controls, including inline extensions and
    // search. Detached lazy children are filtered by _focusTarget above.
    final candidates = _hubFocus.descendants
        .where((node) => !node.skipTraversal && node is! FocusScopeNode)
        .toList();
    // Header and results now share one viewport and visual row order. Revealing
    // an earlier header control scrolls it back instead of pinning it on screen.
    return _groupByVisualRow(candidates);
  }

  bool _returnToCatalog() {
    if (_navigationScrollPending || _batchBusy) return false;
    final previous = _lastCatalogFocus;
    final rows = _navigationRows();
    final target = previous != null && _focusTarget(previous) != null
        ? previous
        : rows.lastOrNull?.last.node;
    if (target == null) return false;
    _focusAndReveal(target, LogicalKeyboardKey.arrowUp);
    return true;
  }

  Future<void> _revealNextLazyRow(double columnX, double contentY) async {
    if (_navigationScrollPending || !_contentScroll.hasClients) return;
    _navigationScrollPending = true;
    try {
      final position = _contentScroll.position;
      await _contentScroll.animateTo(
        (position.pixels + position.viewportDimension * .55).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
      );
      if (!mounted || !_contentScroll.hasClients) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final rows = _navigationRows().where(
        (row) =>
            row.first.rect.center.dy + _contentScroll.offset > contentY + 12,
      );
      if (rows.isNotEmpty) {
        final target = rows.first.reduce(
          (best, candidate) =>
              (candidate.rect.center.dx - columnX).abs() <
                  (best.rect.center.dx - columnX).abs()
              ? candidate
              : best,
        );
        _lastCatalogFocus = target.node;
        _focusAndReveal(target.node, LogicalKeyboardKey.arrowDown);
      }
    } finally {
      _navigationScrollPending = false;
    }
  }

  KeyEventResult _handleNavigationKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final horizontal =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;
    final vertical =
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!horizontal && !vertical) return KeyEventResult.ignored;
    if (_navigationScrollPending) return KeyEventResult.handled;

    final current = FocusManager.instance.primaryFocus;
    if (current == null) return KeyEventResult.ignored;
    final rows = _navigationRows();
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      final columnIndex = row.indexWhere((target) => target.node == current);
      if (columnIndex < 0) continue;
      _lastCatalogFocus = current;

      if (horizontal) {
        final nextColumn = key == LogicalKeyboardKey.arrowLeft
            ? columnIndex - 1
            : columnIndex + 1;
        if (nextColumn < 0 || nextColumn >= row.length) {
          return KeyEventResult.handled;
        }
        _focusAndReveal(row[nextColumn].node, key);
        return KeyEventResult.handled;
      }

      final nextRowIndex = key == LogicalKeyboardKey.arrowUp
          ? rowIndex - 1
          : rowIndex + 1;
      // Let Flutter's traversal policy scroll a lazy sliver when its next
      // semantic row has not been built yet. The following D-pad event will
      // see that mounted row and resume this explicit graph.
      if (nextRowIndex < 0) {
        return widget.setupMode
            ? KeyEventResult.ignored
            : KeyEventResult.handled;
      }
      if (nextRowIndex >= rows.length) {
        if (_contentScroll.hasClients &&
            _contentScroll.position.extentAfter > 1) {
          unawaited(
            _revealNextLazyRow(
              row[columnIndex].rect.center.dx,
              row[columnIndex].rect.center.dy + _contentScroll.offset,
            ),
          );
          return KeyEventResult.handled;
        }
        if (widget.setupMode && widget.setupContinueFocusNode != null) {
          widget.setupContinueFocusNode!.requestFocus();
          return KeyEventResult.handled;
        }
        return widget.setupMode
            ? KeyEventResult.ignored
            : KeyEventResult.handled;
      }
      final currentX = row[columnIndex].rect.center.dx;
      final nextRow = rows[nextRowIndex];
      // Moving down from a one-action semantic row (for example a Torrent
      // source Remove control) enters the next row at its primary action.
      // Otherwise, keep the closest visual column for natural reverse/grid
      // travel.
      final target = key == LogicalKeyboardKey.arrowDown && row.length == 1
          ? nextRow.first
          : nextRow.reduce(
              (best, candidate) =>
                  (candidate.rect.center.dx - currentX).abs() <
                      (best.rect.center.dx - currentX).abs()
                  ? candidate
                  : best,
            );
      _focusAndReveal(target.node, key);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _focusAndReveal(FocusNode target, LogicalKeyboardKey direction) {
    target.requestFocus();
    final targetContext = target.context;
    if (targetContext == null) return;
    final towardEnd =
        direction == LogicalKeyboardKey.arrowDown ||
        direction == LogicalKeyboardKey.arrowRight;
    unawaited(
      Scrollable.ensureVisible(
        targetContext,
        alignment: towardEnd ? 1 : 0,
        alignmentPolicy: towardEnd
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  Future<void> _addSource(
    BuildContext context,
    MarketplaceController marketplace,
    UserTorrentSourcesController torrents,
  ) async {
    final choice = await showTetoDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: TetoBoxStyle.fill(context.appPalette),
        shape: TetoBoxStyle.shape(context.appPalette),
        title: Text(context.tr('Add a source')),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LocalizedText(
                  StreamSourceSetupNotice.pluginInstructions,
                  style: TextStyle(fontSize: 13, height: 1.35),
                ),
                const SizedBox(height: 14),
                for (final type in [
                  'Torrent manifest',
                  if (FeatureAvailability.webStreams) 'HTTP stream add-on',
                  if (FeatureAvailability.seanimeSources) 'Seanime repository',
                  if (ref.read(aniyomiEnabledProvider)) 'Aniyomi repository',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _MarketplaceButton(
                      icon: Icons.add_link_rounded,
                      label: context.tr(type),
                      onPressed: () => Navigator.pop(dialogContext, type),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('Cancel')),
          ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'Torrent manifest') {
      await _addTorrentSource(context, torrents);
      return;
    }
    if (choice == 'HTTP stream add-on') {
      _httpPanelVisible = true;
      _selectTab(ManageSourcesTab.installed);
      await showHttpStreamAddonDialog(context, ref);
      return;
    }
    if (choice == 'Seanime repository') {
      await _addRepository(context, marketplace);
      return;
    }
    try {
      final input = await showSourceLinksDialog(
        context,
        title: 'Aniyomi repository',
        instructions:
            'Paste a public HTTPS repository catalog URL. Extensions are installed only after you approve them in Browse.',
        inputLabel: 'Repository URL',
        keyboardTitle: 'Repository URL',
        actionLabel: 'Add repository',
        chooseAniyomiKind: true,
        mangaEnabled: ref.read(aniyomiMangaEnabledProvider),
      );
      if (input == null || !mounted) return;
      await ref.read(aniyomiControllerProvider.notifier).initialize();
      if (!mounted) return;
      await ref
          .read(aniyomiControllerProvider.notifier)
          .addRepository(input.text.trim(), input.kind);
      if (!mounted || !context.mounted) return;
      final repository = ref
          .read(aniyomiControllerProvider)
          .repositories
          .where((entry) => entry.uri == Uri.tryParse(input.text.trim()))
          .firstOrNull;
      final actualKind = repository?.kind ?? input.kind;
      setState(
        () => _catalogMediaKind = actualKind == AniyomiMediaKind.manga
            ? SourceCatalogKind.manga
            : SourceCatalogKind.webStreams,
      );
      _selectTab(ManageSourcesTab.browse);
      if (actualKind != input.kind) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                actualKind == AniyomiMediaKind.anime
                    ? 'This catalog contains anime extensions, so it was added to Web Streams. Manga needs a manga repository.'
                    : 'This catalog contains manga extensions, so it was added to Manga.',
              ),
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr(aniyomiRepositoryErrorMessage(error))),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FeatureAvailability.extensionCatalogs) {
      return _configuredSources(context);
    }
    final state = ref.watch(marketplaceControllerProvider);
    final mangaReaderEnabled = ref.watch(mangaFeatureAvailableProvider);
    final controller = ref.read(marketplaceControllerProvider.notifier);
    final torrentSources = ref.watch(userTorrentSourcesControllerProvider);
    final httpAddons = ref.watch(httpStreamAddonsProvider);
    if (httpAddons.addons.isNotEmpty ||
        httpAddons.busy ||
        httpAddons.message != null) {
      _httpPanelVisible = true;
    }
    final torrentSourceController = ref.read(
      userTorrentSourcesControllerProvider.notifier,
    );
    final eligibleCatalog = mangaReaderEnabled
        ? state.catalog
        : state.catalog
              .where((addon) => !addon.isMangaProvider)
              .toList(growable: false);
    final aniyomiState = ref.watch(aniyomiEnabledProvider)
        ? ref.watch(aniyomiControllerProvider)
        : null;
    // Onboarding follows the language chosen on its first screen, including
    // a later restore/import. A manual selection (including All) wins until
    // this catalog closes; repository refreshes never reset that choice.
    final selectedCatalogLanguage = widget.setupMode && !_catalogLanguageChanged
        ? ref.watch(
            settingsPreferencesProvider.select(
              (preferences) => preferences.interfaceLanguage.code,
            ),
          )
        : _catalogLanguage;
    final catalogLanguages = <String>{
      ...marketplaceCatalogLanguages(eligibleCatalog),
      if (aniyomiState != null)
        ...aniyomiCatalogLanguages(
          aniyomiState.catalog,
          mangaEnabled: ref.watch(aniyomiMangaEnabledProvider),
        ),
      if (widget.setupMode && selectedCatalogLanguage != null)
        selectedCatalogLanguage,
    }.toList()..sort();
    final effectiveCatalogLanguage =
        catalogLanguages.contains(selectedCatalogLanguage)
        ? selectedCatalogLanguage
        : null;
    final effectiveMediaKind =
        !mangaReaderEnabled && _catalogMediaKind == SourceCatalogKind.manga
        ? SourceCatalogKind.all
        : _catalogMediaKind;
    final visibleCatalog = filterAndSortMarketplaceCatalog(
      eligibleCatalog,
      languageCode: effectiveCatalogLanguage,
      sort: _catalogSort,
      audioFilter: _audioFilter,
    );
    final searchedCatalog = visibleCatalog
        .where(
          (addon) => '${addon.name} ${addon.id}'.toLowerCase().contains(
            _search.text.toLowerCase(),
          ),
        )
        .where(
          (addon) => switch (effectiveMediaKind) {
            SourceCatalogKind.all => true,
            SourceCatalogKind.webStreams => addon.isOnlineStreamProvider,
            SourceCatalogKind.manga => addon.isMangaProvider,
          },
        )
        .toList();
    final installedStreamProviders = state.installed
        .where((addon) => addon.manifest.isOnlineStreamProvider)
        .where(
          (addon) => '${addon.manifest.name} ${addon.manifest.id}'
              .toLowerCase()
              .contains(_search.text.toLowerCase()),
        )
        .toList(growable: false);
    final installedMangaProviders = mangaReaderEnabled
        ? state.installed
              .where((addon) => addon.manifest.isMangaProvider)
              .where(
                (addon) => '${addon.manifest.name} ${addon.manifest.id}'
                    .toLowerCase()
                    .contains(_search.text.toLowerCase()),
              )
              .toList(growable: false)
        : const <InstalledStreamingAddon>[];
    final visibleStreamCatalog = searchedCatalog
        .where((addon) => addon.isOnlineStreamProvider)
        .toList(growable: false);
    final visibleMangaCatalog = mangaReaderEnabled
        ? searchedCatalog
              .where((addon) => addon.isMangaProvider)
              .toList(growable: false)
        : const <MarketplaceAddon>[];
    final compatibleCount = searchedCatalog
        .where((addon) => addon.isCompatible)
        .length;
    final aniyomiSection =
        aniyomiState == null ||
            (widget.setupMode &&
                aniyomiState.repositories.isEmpty &&
                aniyomiState.catalog.isEmpty &&
                aniyomiState.approved.isEmpty)
        ? null
        : SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: AniyomiScreen(
                key: ValueKey('aniyomi-inline-${_tab.name}'),
                section: AniyomiSourcesSection.values[_tab.index],
                query: _search.text,
                language: effectiveCatalogLanguage,
                sortByLanguage: _catalogSort == MarketplaceCatalogSort.language,
                filters: _extensionFilters,
                audioFilter: _audioFilter,
                mediaKind: effectiveMediaKind,
                selectedExtensions: widget.setupMode
                    ? _selectedNative.keys.toSet()
                    : null,
                selectionBusy: _batchBusy,
                onToggleSelection: (extension) {
                  if (_batchBusy) return;
                  setState(() {
                    if (_selectedNative.remove(extension.identityKey) == null) {
                      _selectedNative[extension.identityKey] = extension;
                    }
                    _batchStatus = null;
                  });
                  _publishSelection();
                },
              ),
            ),
          );
    return Focus(
      focusNode: _hubFocus,
      canRequestFocus: false,
      onKeyEvent: _handleNavigationKey,
      child: _MarketplaceSurface(
        embedded: widget.setupMode,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                controller: _contentScroll,
                slivers: [
                  if (widget.setupMode && widget.setupHeader != null)
                    SliverToBoxAdapter(child: widget.setupHeader),
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        if (!widget.setupMode) ...[
                          Row(
                            children: [
                              TetoBackButton(
                                autofocus: true,
                                focusNode: _backFocus,
                                onPressed: context.pop,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      context.tr("Manage sources"),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.headlineMedium,
                                    ),
                                  ],
                                ),
                              ),
                              _MarketplaceButton(
                                icon: Icons.refresh_rounded,
                                label: context.isCompactWidth
                                    ? null
                                    : context.tr("Refresh"),
                                focusNode: _refreshFocus,
                                onPressed: state.loading
                                    ? null
                                    : () async {
                                        await controller.refresh();
                                        if (!mounted) return;
                                        if (ref.read(aniyomiEnabledProvider)) {
                                          await ref
                                              .read(
                                                aniyomiControllerProvider
                                                    .notifier,
                                              )
                                              .refreshCatalog();
                                        }
                                      },
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const StreamSourceSetupNotice(
                            key: ValueKey('manage-stream-source-notice'),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final tab in ManageSourcesTab.values)
                                _MarketplaceButton(
                                  key: ValueKey('source-tab-${tab.name}'),
                                  active: _tab == tab,
                                  focusNode: _dynamicFocus(
                                    'tab:${tab.name}',
                                    'Sources: ${tab.name}',
                                  ),
                                  icon: _tab == tab
                                      ? Icons.check_rounded
                                      : switch (tab) {
                                          ManageSourcesTab.installed =>
                                            Icons.extension_outlined,
                                          ManageSourcesTab.browse =>
                                            Icons.explore_outlined,
                                          ManageSourcesTab.repositories =>
                                            Icons.hub_outlined,
                                        },
                                  label: context.tr(switch (tab) {
                                    ManageSourcesTab.installed => 'Installed',
                                    ManageSourcesTab.browse => 'Browse',
                                    ManageSourcesTab.repositories =>
                                      'Repositories',
                                  }),
                                  onPressed: () => _selectTab(tab),
                                ),
                              _MarketplaceButton(
                                focusNode: _phoneFocus,
                                icon: Icons.qr_code_rounded,
                                label: context.tr('Add sources with phone'),
                                onPressed: () =>
                                    showSourcePairingDialog(context),
                              ),
                              _MarketplaceButton(
                                focusNode: _addManifestFocus,
                                icon: Icons.add_rounded,
                                label: context.tr('Add manually'),
                                onPressed: () => _addSource(
                                  context,
                                  controller,
                                  torrentSourceController,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_tab != ManageSourcesTab.repositories &&
                            !widget.setupMode) ...[
                          const SizedBox(height: 12),
                          TvTextInput(
                            controller: _search,
                            variant: TvTextInputVariant.headerSearch,
                            compactHeader: true,
                            labelText: context.tr('Search sources'),
                            hintText: context.tr('Search sources'),
                            keyboardTitle: context.tr('Search sources'),
                          ),
                        ],
                        if (!widget.setupMode) const SizedBox(height: 12),
                      ],
                    ),
                  ),
                  if (_tab == ManageSourcesTab.installed && _httpPanelVisible)
                    SliverToBoxAdapter(
                      child: HttpStreamAddonsPanel(focusFor: _dynamicFocus),
                    ),
                  if (state.loading && state.repositories.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: context.appPalette.accentBright,
                        ),
                      ),
                    )
                  else ...[
                    if (_tab == ManageSourcesTab.repositories) ...[
                      _section(
                        context,
                        icon: Icons.cloud_download_outlined,
                        title: context.tr("Torrent source manifests"),
                        subtitle: context.tr(
                          "Optional Stremio-compatible manifests you add yourself. TetoTV does not include or recommend a torrent catalog.",
                        ),
                      ),
                      if (torrentSources.manifestUrls.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              context.tr(
                                "No torrent manifests yet. Your existing debrid library is still available in Downloads.",
                              ),
                              style: TextStyle(
                                color: context.appPalette.mutedText,
                              ),
                            ),
                          ),
                        )
                      else
                        SliverList.builder(
                          itemCount: torrentSources.manifestUrls.length,
                          itemBuilder: (context, index) {
                            final url = torrentSources.manifestUrls[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _TorrentSourceTile(
                                url: url,
                                removeFocusNode: _dynamicFocus(
                                  'torrent:$url:remove',
                                  'Marketplace torrent source Remove',
                                ),
                                onRemove: () =>
                                    torrentSourceController.remove(url),
                              ),
                            );
                          },
                        ),
                      _section(
                        context,
                        icon: Icons.hub_outlined,
                        title: context.tr('Seanime Repositories'),
                        subtitle: context.tr(
                          "Catalogs for web sources. Choose individual sources in Browse.",
                        ),
                      ),
                      SliverList.builder(
                        itemCount: state.repositories.length,
                        itemBuilder: (context, index) {
                          final repository = state.repositories[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _RepositoryTile(
                              repository: repository,
                              error: state.repositoryErrors[repository.url],
                              toggleFocusNode: _dynamicFocus(
                                'repository:${repository.url}:toggle',
                                'Marketplace repository Enabled',
                              ),
                              removeFocusNode: _dynamicFocus(
                                'repository:${repository.url}:remove',
                                'Marketplace repository Remove',
                              ),
                              onToggle: () => controller.setRepositoryEnabled(
                                repository,
                                !repository.enabled,
                              ),
                              onRemove: () => _confirmRepositoryRemoval(
                                context,
                                repository,
                                controller,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    if (_tab == ManageSourcesTab.installed) ...[
                      if (installedStreamProviders.isEmpty &&
                          httpAddons.addons.isEmpty &&
                          installedMangaProviders.isEmpty &&
                          (aniyomiState?.approved.isEmpty ?? true))
                        SliverToBoxAdapter(
                          child: _EmptyCatalog(
                            errors: const {},
                            message: context.tr(
                              'No web providers installed. Open Browse to choose sources from your repositories.',
                            ),
                          ),
                        ),
                      if (installedStreamProviders.isNotEmpty) ...[
                        _section(
                          context,
                          icon: Icons.live_tv_rounded,
                          title: context.tr("Installed anime stream providers"),
                          subtitle: context.tr(
                            "Enabled providers participate in Web Stream searches. Stream compatibility is checked automatically every 24 hours.",
                          ),
                          trailing: _MarketplaceButton(
                            icon: state.testingAllProviders
                                ? Icons.hourglass_top_rounded
                                : Icons.fact_check_outlined,
                            label: state.testingAllProviders
                                ? context.tr("Testing all…")
                                : context.tr("Test all"),
                            focusNode: _testAllProvidersFocus,
                            onPressed: state.testingAllProviders
                                ? null
                                : () => controller.testAllInstalledProviders(),
                          ),
                        ),
                        _sourceGrid(
                          itemCount: installedStreamProviders.length,
                          builder: (context, index) {
                            final addon = installedStreamProviders[index];
                            return InstalledProviderCard(
                              key: ValueKey(
                                'marketplace.addon.${addon.manifest.id}',
                              ),
                              flipFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:details',
                                'Marketplace installed addon Details',
                              ),
                              addon: addon,
                              health: state.providerHealth[addon.manifest.id],
                              message:
                                  state.providerMessages[addon.manifest.id],
                              busy: state.busyAddonId == addon.manifest.id,
                              testFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:test',
                                'Marketplace installed addon Test',
                              ),
                              toggleFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:toggle',
                                'Marketplace installed addon Toggle',
                              ),
                              resetFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:reset',
                                'Marketplace installed addon Reset',
                              ),
                              uninstallFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:uninstall',
                                'Marketplace installed addon Uninstall',
                              ),
                              onToggle: () => controller.setAddonEnabled(
                                addon.manifest.id,
                                !addon.enabled,
                              ),
                              onUninstall: () =>
                                  _confirmUninstall(context, addon, controller),
                              onTest: () => controller.testAddon(addon),
                              onReset: () => controller.resetAddonHealth(
                                addon.manifest.id,
                              ),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 28)),
                      ],
                      if (installedMangaProviders.isNotEmpty) ...[
                        _section(
                          context,
                          icon: Icons.menu_book_rounded,
                          title: context.tr("Installed manga providers"),
                          subtitle: context.tr(
                            mangaReaderEnabled
                                ? "Enabled manga sources appear in Manga. Stream compatibility tests do not apply to manga providers."
                                : "Manga reader is disabled. Installed sources are kept and can only be uninstalled here.",
                          ),
                        ),
                        _sourceGrid(
                          itemCount: installedMangaProviders.length,
                          builder: (context, index) {
                            final addon = installedMangaProviders[index];
                            return InstalledProviderCard(
                              key: ValueKey(
                                'marketplace.addon.${addon.manifest.id}',
                              ),
                              flipFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:details',
                                'Marketplace installed addon Details',
                              ),
                              addon: addon,
                              health: null,
                              message: null,
                              busy: state.busyAddonId == addon.manifest.id,
                              toggleFocusNode: mangaReaderEnabled
                                  ? _dynamicFocus(
                                      'installed:${addon.manifest.id}:toggle',
                                      'Marketplace installed addon Toggle',
                                    )
                                  : null,
                              uninstallFocusNode: _dynamicFocus(
                                'installed:${addon.manifest.id}:uninstall',
                                'Marketplace installed addon Uninstall',
                              ),
                              onToggle: mangaReaderEnabled
                                  ? () => controller.setAddonEnabled(
                                      addon.manifest.id,
                                      !addon.enabled,
                                    )
                                  : null,
                              onUninstall: () =>
                                  _confirmUninstall(context, addon, controller),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 28)),
                      ],
                    ],
                    if (_tab == ManageSourcesTab.browse) ...[
                      if (eligibleCatalog.isNotEmpty && !widget.setupMode)
                        _section(
                          context,
                          icon: Icons.storefront_outlined,
                          title: context.tr('Seanime Repositories'),
                          subtitle: context.tr(
                            '{count} compatible web providers. Install only sources you trust.',
                            {'count': compatibleCount},
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _CatalogToolbar(
                            search: widget.setupMode
                                ? TvTextInput(
                                    controller: _search,
                                    variant: TvTextInputVariant.headerSearch,
                                    compactHeader: true,
                                    labelText: context.tr('Search sources'),
                                    hintText: context.tr('Search sources'),
                                    keyboardTitle: context.tr('Search sources'),
                                  )
                                : null,
                            refresh: widget.setupMode
                                ? _MarketplaceButton(
                                    icon: Icons.refresh_rounded,
                                    label: null,
                                    focusNode: _refreshFocus,
                                    onPressed: state.loading
                                        ? null
                                        : () async {
                                            await controller.refresh();
                                            if (mounted &&
                                                ref.read(
                                                  aniyomiEnabledProvider,
                                                )) {
                                              await ref
                                                  .read(
                                                    aniyomiControllerProvider
                                                        .notifier,
                                                  )
                                                  .refreshCatalog();
                                            }
                                          },
                                  )
                                : null,
                            children: [
                              _MarketplaceButton(
                                key: const ValueKey('source-type-filter'),
                                icon: Icons.category_outlined,
                                label: context.tr('Type: {value1}', {
                                  'value1': _catalogKindLabel(
                                    context,
                                    effectiveMediaKind,
                                  ),
                                }),
                                focusNode: _dynamicFocus(
                                  'source-type-filter',
                                  'Sources: Filter source type',
                                ),
                                onPressed: () async {
                                  final selected = await _chooseCatalogKind(
                                    context,
                                    selected: effectiveMediaKind,
                                    mangaEnabled: mangaReaderEnabled,
                                  );
                                  if (!mounted || selected == null) {
                                    return;
                                  }
                                  setState(() => _catalogMediaKind = selected);
                                },
                              ),
                              _MarketplaceButton(
                                icon: Icons.translate_rounded,
                                label: effectiveCatalogLanguage == null
                                    ? context.tr("Language: All")
                                    : context.tr("Language: {value1}", {
                                        'value1':
                                            marketplaceCatalogLanguageLabel(
                                              effectiveCatalogLanguage,
                                            ),
                                      }),
                                focusNode: _languageFilterFocus,
                                onPressed: catalogLanguages.isEmpty
                                    ? null
                                    : () async {
                                        final selection =
                                            await _chooseCatalogLanguage(
                                              context,
                                              languages: catalogLanguages,
                                              selected:
                                                  effectiveCatalogLanguage,
                                            );
                                        if (!mounted || selection == null) {
                                          return;
                                        }
                                        setState(() {
                                          _catalogLanguageChanged = true;
                                          _catalogLanguage =
                                              selection.languageCode;
                                        });
                                      },
                              ),
                              _MarketplaceButton(
                                key: const ValueKey('source-audio-filter'),
                                icon: Icons.record_voice_over_outlined,
                                label: context.tr('Audio: {value1}', {
                                  'value1': context.tr(
                                    sourceAudioFilterLabel(_audioFilter),
                                  ),
                                }),
                                focusNode: _dynamicFocus(
                                  'audio-filter',
                                  'Sources: Filter audio support',
                                ),
                                onPressed: () async {
                                  final selected =
                                      await chooseSourceAudioFilter(
                                        context,
                                        _audioFilter,
                                      );
                                  if (!mounted || selected == null) return;
                                  setState(() => _audioFilter = selected);
                                },
                              ),
                              if (!widget.setupMode)
                                _MarketplaceButton(
                                  icon: Icons.sort_by_alpha_rounded,
                                  label:
                                      _catalogSort ==
                                          MarketplaceCatalogSort.name
                                      ? context.tr("Sort: Name")
                                      : context.tr("Sort: Language"),
                                  focusNode: _catalogSortFocus,
                                  onPressed:
                                      eligibleCatalog.isEmpty &&
                                          (aniyomiState?.catalog.isEmpty ??
                                              true)
                                      ? null
                                      : () async {
                                          final selected =
                                              await _chooseCatalogSort(
                                                context,
                                                selected: _catalogSort,
                                              );
                                          if (!mounted || selected == null) {
                                            return;
                                          }
                                          setState(
                                            () => _catalogSort = selected,
                                          );
                                        },
                                ),
                              if (aniyomiState != null && !widget.setupMode)
                                _MarketplaceButton(
                                  key: const ValueKey('extension-filters'),
                                  focusNode: _dynamicFocus(
                                    'extension-filters',
                                    'Sources: Extension filters',
                                  ),
                                  icon: Icons.filter_alt_outlined,
                                  label: _extensionFilters.activeCount == 0
                                      ? context.tr('Extension filters')
                                      : context.tr(
                                          'Extension filters ({count})',
                                          {
                                            'count':
                                                _extensionFilters.activeCount,
                                          },
                                        ),
                                  onPressed: () async {
                                    final selected =
                                        await showAniyomiExtensionFilters(
                                          context,
                                          _extensionFilters,
                                        );
                                    if (!mounted || selected == null) {
                                      return;
                                    }
                                    setState(
                                      () => _extensionFilters = selected,
                                    );
                                  },
                                ),
                              if (_catalogLanguage != null ||
                                  _audioFilter != SourceAudioFilter.all ||
                                  effectiveMediaKind != SourceCatalogKind.all ||
                                  _search.text.isNotEmpty ||
                                  _extensionFilters.activeCount > 0)
                                _MarketplaceButton(
                                  key: const ValueKey('source-clear-filters'),
                                  focusNode: _dynamicFocus(
                                    'clear-filters',
                                    'Sources: Clear filters',
                                  ),
                                  icon: Icons.filter_alt_off_outlined,
                                  label: context.tr('Clear filters'),
                                  onPressed: () => setState(() {
                                    _search.clear();
                                    _catalogLanguageChanged = true;
                                    _catalogLanguage = null;
                                    _catalogMediaKind = SourceCatalogKind.all;
                                    _extensionFilters =
                                        const AniyomiCatalogFilters();
                                    _audioFilter = SourceAudioFilter.all;
                                  }),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Seanime first, followed by the APK catalog in both setup flows.
                      if (eligibleCatalog.isEmpty &&
                          (aniyomiState?.repositories.isEmpty ?? true))
                        SliverToBoxAdapter(
                          child: _EmptyCatalog(
                            errors: state.repositoryErrors,
                            message: mangaReaderEnabled
                                ? null
                                : context.tr(
                                    "No web providers in your repositories yet. Add a web repository to browse its sources.",
                                  ),
                          ),
                        )
                      else if (eligibleCatalog.isNotEmpty &&
                          searchedCatalog.isEmpty)
                        SliverToBoxAdapter(
                          child: _EmptyCatalog(
                            errors: const {},
                            message: context.tr(
                              'No sources match these filters.',
                            ),
                          ),
                        )
                      else ...[
                        if (visibleStreamCatalog.isNotEmpty) ...[
                          _providerKindSection(
                            context,
                            icon: Icons.live_tv_rounded,
                            title: context.tr("Anime stream providers"),
                            subtitle: context.tr(
                              "Install these for anime playback results in Web Streams.",
                            ),
                          ),
                          _catalogGrid(
                            addons: visibleStreamCatalog,
                            state: state,
                            controller: controller,
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 20)),
                        ],
                        if (visibleMangaCatalog.isNotEmpty) ...[
                          _providerKindSection(
                            context,
                            icon: Icons.menu_book_rounded,
                            title: context.tr("Manga providers"),
                            subtitle: context.tr(
                              "Install these sources to browse, read, and download titles from Manga.",
                            ),
                          ),
                          _catalogGrid(
                            addons: visibleMangaCatalog,
                            state: state,
                            controller: controller,
                          ),
                        ],
                      ],
                    ],
                    ?aniyomiSection,
                    if (ref.watch(mangaFeatureAvailableProvider) &&
                        _tab == ManageSourcesTab.installed)
                      SliverToBoxAdapter(
                        child: MangaCatalogSourcesPanel(
                          query: _search.text,
                          focusFor: _dynamicFocus,
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 28)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _configuredSources(BuildContext context) {
    final sources = ref.watch(userTorrentSourcesControllerProvider);
    final controller = ref.read(userTorrentSourcesControllerProvider.notifier);
    return Focus(
      focusNode: _hubFocus,
      canRequestFocus: false,
      onKeyEvent: _handleNavigationKey,
      child: _MarketplaceSurface(
        embedded: widget.setupMode,
        child: CustomScrollView(
          controller: _contentScroll,
          slivers: [
            SliverToBoxAdapter(
              child: Row(
                children: [
                  if (!widget.setupMode) ...[
                    TetoBackButton(
                      autofocus: true,
                      focusNode: _backFocus,
                      onPressed: context.pop,
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Text(
                      context.tr('Manage sources'),
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  _MarketplaceButton(
                    focusNode: _addManifestFocus,
                    icon: Icons.add_link_rounded,
                    label: context.tr('Torrent manifest'),
                    onPressed: () => _addTorrentSource(context, controller),
                  ),
                ],
              ),
            ),
            if (!widget.setupMode)
              SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _MarketplaceButton(
                    focusNode: _phoneFocus,
                    icon: Icons.qr_code_rounded,
                    label: context.tr('Add sources with phone'),
                    onPressed: () => showSourcePairingDialog(context),
                  ),
                ),
              ),
            _section(
              context,
              icon: Icons.cloud_download_outlined,
              title: context.tr('Torrent source manifests'),
              subtitle: context.tr(
                'Optional Stremio-compatible manifests you add yourself. TetoTV does not include or recommend a torrent catalog.',
              ),
            ),
            if (sources.manifestUrls.isEmpty)
              SliverToBoxAdapter(
                child: Text(
                  context.tr(
                    'No torrent manifests yet. Your existing debrid library is still available in Downloads.',
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: sources.manifestUrls.length,
                itemBuilder: (context, index) {
                  final url = sources.manifestUrls[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TorrentSourceTile(
                      url: url,
                      removeFocusNode: _dynamicFocus(
                        'torrent:$url:remove',
                        'Marketplace torrent source Remove',
                      ),
                      onRemove: () => controller.remove(url),
                    ),
                  );
                },
              ),
            if (FeatureAvailability.webStreams)
              SliverToBoxAdapter(
                child: HttpStreamAddonsPanel(focusFor: _dynamicFocus),
              ),
          ],
        ),
      ),
    );
  }

  Widget _catalogGrid({
    required List<MarketplaceAddon> addons,
    required MarketplaceState state,
    required MarketplaceController controller,
  }) => _sourceGrid(
    itemCount: addons.length,
    builder: (context, index) => _catalogCard(addons[index], state, controller),
  );

  Widget _sourceGrid({
    required int itemCount,
    required Widget Function(BuildContext, int) builder,
  }) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final columns = SourceCatalogCard.columnsFor(constraints.crossAxisExtent);
      // Lazy rows fit their content instead of reserving an empty card footer.
      // Long translations and scaled text can grow without clipping actions.
      return SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, row) => Padding(
            padding: const EdgeInsets.only(bottom: SourceCatalogCard.spacing),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var column = 0; column < columns; column++) ...[
                  if (column > 0)
                    const SizedBox(width: SourceCatalogCard.spacing),
                  Expanded(
                    child: row * columns + column < itemCount
                        ? builder(context, row * columns + column)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
          childCount: (itemCount / columns).ceil(),
        ),
      );
    },
  );

  Widget _catalogCard(
    MarketplaceAddon addon,
    MarketplaceState state,
    MarketplaceController controller,
  ) {
    final installed = state.installedById(addon.id);
    final busy = state.busyAddonId == addon.id;
    return _CatalogAddonCard(
      addon: addon,
      installed: installed,
      updateAvailable: state.updateAvailable(addon),
      busy: busy,
      selected: widget.setupMode ? _selectedWeb.containsKey(addon.id) : null,
      selectionBusy: _batchBusy,
      onToggleSelection: () {
        if (_batchBusy) return;
        setState(() {
          if (_selectedWeb.remove(addon.id) == null) {
            _selectedWeb[addon.id] = addon;
          }
          _batchStatus = null;
        });
        _publishSelection();
      },
      actionFocusNode: _dynamicFocus(
        'catalog:${addon.id}:action',
        'Marketplace catalog addon action',
      ),
      onInstall: addon.isCompatible && !busy
          ? () => _confirmInstall(
              context,
              addon,
              controller,
              isMangaReaderAvailable: () =>
                  ref.read(mangaFeatureAvailableProvider),
            )
          : null,
    );
  }
}

class _MarketplaceSurface extends StatelessWidget {
  const _MarketplaceSurface({required this.embedded, required this.child});
  final bool embedded;
  final Widget child;

  @override
  Widget build(BuildContext context) => embedded
      ? child
      : Scaffold(
          backgroundColor: context.appPalette == AppThemePalette.defaults
              ? Colors.black
              : context.appPalette.background,
          body: SafeArea(
            minimum: context.responsiveScreenPadding,
            child: child,
          ),
        );
}

/// One compact TV toolbar, with a wrapping phone/large-text fallback.
class _CatalogToolbar extends StatelessWidget {
  const _CatalogToolbar({required this.children, this.search, this.refresh});
  final List<Widget> children;
  final Widget? search, refresh;

  @override
  Widget build(BuildContext context) {
    final filters = Wrap(spacing: 10, runSpacing: 10, children: children);
    if (search == null) return filters;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 850 &&
            children.length <= 3 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.1) {
          return Row(
            children: [
              Expanded(flex: 2, child: search!),
              for (final filter in children) ...[
                const SizedBox(width: 10),
                Flexible(child: filter),
              ],
              if (refresh != null) ...[const SizedBox(width: 10), refresh!],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: search!),
                if (refresh != null) ...[const SizedBox(width: 10), refresh!],
              ],
            ),
            const SizedBox(height: 10),
            filters,
          ],
        );
      },
    );
  }
}

SliverToBoxAdapter _section(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  Widget? trailing,
}) => SliverToBoxAdapter(
  child: Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: context.appPalette.accentBright),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.appPalette.mutedText,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing],
      ],
    ),
  ),
);

SliverToBoxAdapter _providerKindSection(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
}) => SliverToBoxAdapter(
  child: Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: context.appPalette.secondaryAccent),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    ),
  ),
);

class _RepositoryTile extends StatelessWidget {
  const _RepositoryTile({
    required this.repository,
    required this.error,
    required this.toggleFocusNode,
    required this.removeFocusNode,
    required this.onToggle,
    required this.onRemove,
  });

  final AddonRepository repository;
  final String? error;
  final FocusNode toggleFocusNode;
  final FocusNode removeFocusNode;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: TetoBoxStyle.decoration(context.appPalette),
      child: Row(
        children: [
          Icon(
            repository.enabled ? Icons.link_rounded : Icons.link_off_rounded,
            color: repository.enabled
                ? context.appPalette.secondaryAccent
                : context.appPalette.mutedText,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      context.tr("User repository"),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SourceTechnologyBadge(label: 'Seanime'),
                  ],
                ),
                Text(
                  repository.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (error != null)
                  Text(
                    error!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFFF929B),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          _MarketplaceButton(
            icon: Icons.link_rounded,
            toggleValue: repository.enabled,
            label: context.isCompactWidth
                ? null
                : repository.enabled
                ? context.tr("Enabled")
                : context.tr("Disabled"),
            focusNode: toggleFocusNode,
            onPressed: onToggle,
          ),
          const SizedBox(width: 8),
          _MarketplaceButton(
            icon: Icons.delete_outline_rounded,
            label: context.isCompactWidth ? null : context.tr("Remove"),
            focusNode: removeFocusNode,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _TorrentSourceTile extends StatelessWidget {
  const _TorrentSourceTile({
    required this.url,
    required this.removeFocusNode,
    required this.onRemove,
  });

  final String url;
  final FocusNode removeFocusNode;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    decoration: TetoBoxStyle.decoration(context.appPalette),
    child: Row(
      children: [
        Icon(
          Icons.cloud_done_outlined,
          color: context.appPalette.secondaryAccent,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr("User torrent source"),
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        _MarketplaceButton(
          icon: Icons.delete_outline_rounded,
          label: context.isCompactWidth ? null : context.tr("Remove"),
          focusNode: removeFocusNode,
          onPressed: onRemove,
        ),
      ],
    ),
  );
}

class _CatalogAddonCard extends StatelessWidget {
  const _CatalogAddonCard({
    required this.addon,
    required this.installed,
    required this.updateAvailable,
    required this.busy,
    required this.actionFocusNode,
    required this.onInstall,
    this.selected,
    this.selectionBusy = false,
    this.onToggleSelection,
  });

  final MarketplaceAddon addon;
  final InstalledStreamingAddon? installed;
  final bool updateAvailable;
  final bool busy;
  final FocusNode actionFocusNode;
  final VoidCallback? onInstall;
  final bool? selected;
  final bool selectionBusy;
  final VoidCallback? onToggleSelection;

  @override
  Widget build(BuildContext context) {
    final unsupported = !addon.isCompatible;
    final card = SourceCatalogCard(
      key: ValueKey('marketplace.addon.${addon.id}'),
      uniformHeight: true,
      title: addon.name,
      subtitle:
          '${addon.locale.toUpperCase()}'
          '${addon.version == null ? '' : ' • v${addon.version}'}',
      technology: 'Seanime',
      audioSupport: addon.isOnlineStreamProvider ? addon.audioSupport : null,
      action: selected != null
          ? SourceCatalogSelectionIndicator(
              selected: selected!,
              unavailableLabel: unsupported
                  ? 'Incompatible runtime'
                  : installed != null && !updateAvailable
                  ? 'Installed'
                  : null,
            )
          : _MarketplaceButton(
              compact: true,
              icon: busy
                  ? Icons.hourglass_top_rounded
                  : updateAvailable
                  ? Icons.system_update_alt_rounded
                  : installed == null
                  ? Icons.download_rounded
                  : Icons.check_rounded,
              label: busy
                  ? context.tr("Installing…")
                  : updateAvailable
                  ? context.tr("Update")
                  : installed == null
                  ? unsupported
                        ? context.tr("Incompatible runtime")
                        : context.tr("Install")
                  : context.tr("Installed"),
              focusNode: actionFocusNode,
              onPressed: installed != null && !updateAvailable
                  ? null
                  : onInstall,
            ),
    );
    if (selected == null) return card;
    return SourceCatalogSelectionTile(
      key: ValueKey('setup-select-web-${addon.id}'),
      selected: selected!,
      enabled:
          !busy &&
          !selectionBusy &&
          !unsupported &&
          (installed == null || updateAvailable),
      focusNode: actionFocusNode,
      onToggle: onToggleSelection ?? () {},
      child: card,
    );
  }
}

class _MarketplaceButton extends StatelessWidget {
  const _MarketplaceButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.toggleValue,
    this.active = false,
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final String? label;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool? toggleValue;
  final bool active;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return ExcludeFocus(
      excluding: disabled,
      child: IgnorePointer(
        ignoring: disabled,
        child: Opacity(
          opacity: disabled ? .42 : 1,
          child: TvFocusable(
            focusNode: focusNode,
            enabled: !disabled,
            onPressed: onPressed ?? () {},
            borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
            focusScale: 1,
            showFocusContrastKeyline: false,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 13,
                vertical: 9,
              ),
              decoration: TetoBoxStyle.decoration(
                context.appPalette,
                color: active
                    ? context.appPalette.accent.withValues(alpha: .18)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (toggleValue case final value?)
                    TetoSwitchIndicator(value: value, compact: true)
                  else
                    Icon(icon, size: compact ? 18 : 20),
                  if (label != null) ...[
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 12 : null,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.errors, this.message});

  final Map<String, String> errors;
  final String? message;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('manage-sources-empty-panel'),
    padding: const EdgeInsets.all(20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          errors.isEmpty ? Icons.extension_outlined : Icons.refresh_rounded,
          color: context.appPalette.accentBright,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message ??
                (errors.isEmpty
                    ? 'No compatible providers were found.'
                    : 'Repositories could not be loaded. Select Refresh to retry.'),
            textAlign: TextAlign.start,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: context.appPalette.mutedText,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CatalogLanguageSelection {
  const _CatalogLanguageSelection(this.languageCode);

  final String? languageCode;
}

Future<_CatalogLanguageSelection?> _chooseCatalogLanguage(
  BuildContext context, {
  required List<String> languages,
  required String? selected,
}) => showTetoDialog<_CatalogLanguageSelection>(
  context: context,
  builder: (dialogContext) => SimpleDialog(
    backgroundColor: dialogContext.appPalette.surface,
    title: Text(context.tr("Filter provider language")),
    children: [
      TextButton(
        autofocus: selected == null,
        onPressed: () =>
            Navigator.pop(dialogContext, const _CatalogLanguageSelection(null)),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(context.tr("All languages")),
        ),
      ),
      for (final language in languages)
        TextButton(
          autofocus: selected == language,
          onPressed: () =>
              Navigator.pop(dialogContext, _CatalogLanguageSelection(language)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(marketplaceCatalogLanguageLabel(language)),
          ),
        ),
    ],
  ),
);

Future<MarketplaceCatalogSort?> _chooseCatalogSort(
  BuildContext context, {
  required MarketplaceCatalogSort selected,
}) => showTetoDialog<MarketplaceCatalogSort>(
  context: context,
  builder: (dialogContext) => SimpleDialog(
    backgroundColor: dialogContext.appPalette.surface,
    title: Text(context.tr("Sort available providers")),
    children: [
      TextButton(
        autofocus: selected == MarketplaceCatalogSort.name,
        onPressed: () =>
            Navigator.pop(dialogContext, MarketplaceCatalogSort.name),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(context.tr("Name (A–Z)")),
        ),
      ),
      TextButton(
        autofocus: selected == MarketplaceCatalogSort.language,
        onPressed: () =>
            Navigator.pop(dialogContext, MarketplaceCatalogSort.language),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(context.tr("Language, then name")),
        ),
      ),
    ],
  ),
);

Future<void> _addRepository(
  BuildContext context,
  MarketplaceController controller,
) async {
  final input = await showSourceLinksDialog(
    context,
    title: 'Add Seanime repositories',
    instructions:
        'Paste or enter up to 32 public HTTPS catalog links. Separate multiple links with spaces or put one on each line.',
    inputLabel: 'HTTPS catalog links',
    hint: 'https://example.com/marketplace.json',
    keyboardTitle: 'Repository links',
  );
  if (input == null || !context.mounted) return;
  final result = await controller.addRepositories(input.text);
  if (context.mounted) {
    final detail = result.rejected.isEmpty
        ? result.summary
        : '${result.summary} ${result.rejected.first}';
    _notice(context, detail);
  }
}

Future<void> _addTorrentSource(
  BuildContext context,
  UserTorrentSourcesController controller,
) async {
  final input = await showSourceLinksDialog(
    context,
    title: 'Add torrent source manifests',
    instructions:
        'Paste or enter multiple Torrent source manifests you trust. Separate links with spaces or put one on each line. Only use sources for content you are authorized to access.',
    inputLabel: 'HTTPS manifest links',
    hint: 'https://example.com/addon/manifest.json',
    keyboardTitle: 'Torrent manifest links',
  );
  if (input == null || !context.mounted) return;
  final result = await controller.addAll(input.text);
  if (context.mounted) {
    final detail = result.rejected.isEmpty
        ? result.summary
        : '${result.summary} ${result.rejected.first}';
    _notice(context, detail);
  }
}

String _catalogKindLabel(BuildContext context, SourceCatalogKind kind) =>
    context.tr(switch (kind) {
      SourceCatalogKind.all => 'All source types',
      SourceCatalogKind.webStreams => 'Web Streams',
      SourceCatalogKind.manga => 'Manga',
    });

Future<SourceCatalogKind?> _chooseCatalogKind(
  BuildContext context, {
  required SourceCatalogKind selected,
  required bool mangaEnabled,
}) => showTetoDialog<SourceCatalogKind>(
  context: context,
  builder: (dialogContext) => SimpleDialog(
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    shape: TetoBoxStyle.shape(context.appPalette),
    title: Text(context.tr('Source type')),
    children: [
      for (final kind in [
        SourceCatalogKind.all,
        SourceCatalogKind.webStreams,
        if (mangaEnabled) SourceCatalogKind.manga,
      ])
        TextButton(
          autofocus: kind == selected,
          onPressed: () => Navigator.pop(dialogContext, kind),
          child: Text(_catalogKindLabel(dialogContext, kind)),
        ),
    ],
  ),
);

Future<void> _confirmInstall(
  BuildContext context,
  MarketplaceAddon addon,
  MarketplaceController controller, {
  required bool Function() isMangaReaderAvailable,
}) async {
  if (addon.isMangaProvider && !isMangaReaderAvailable()) {
    _notice(context, context.tr('Manga reader is disabled in Settings.'));
    return;
  }
  final accepted = await _confirm(
    context,
    title: context.tr("Install {value1}?", {'value1': addon.name}),
    body: addon.isMangaProvider
        ? context.tr(
            "This third-party manga provider can receive your manga searches and selected title/chapter IDs, and its public HTTPS hosts can see ordinary connection data such as your IP address. It cannot access TetoTV tokens, device files, or native Android APIs. Only install providers you trust.",
          )
        : context.tr(
            "This third-party provider may access public HTTPS websites. It cannot access TetoTV tokens, device files, or native Android APIs. Only install repositories you trust.",
          ),
    action: 'INSTALL',
  );
  if (!accepted) return;
  if (addon.isMangaProvider && !isMangaReaderAvailable()) {
    if (context.mounted) {
      _notice(context, context.tr('Manga reader is disabled in Settings.'));
    }
    return;
  }
  try {
    await controller.install(addon);
  } catch (error) {
    if (context.mounted) _notice(context, error.toString());
  }
}

Future<void> _confirmUninstall(
  BuildContext context,
  InstalledStreamingAddon addon,
  MarketplaceController controller,
) async {
  if (await _confirm(
    context,
    title: context.tr("Uninstall {value1}?", {'value1': addon.manifest.name}),
    body: addon.manifest.isMangaProvider
        ? context.tr(
            "This source will no longer appear in Manga. Saved reading progress and downloaded chapters are not changed.",
          )
        : context.tr(
            "Its web streams will no longer appear. Playback history and tracking are not changed.",
          ),
    action: 'UNINSTALL',
  )) {
    await controller.uninstall(addon.manifest.id);
  }
}

Future<void> _confirmRepositoryRemoval(
  BuildContext context,
  AddonRepository repository,
  MarketplaceController controller,
) async {
  if (await _confirm(
    context,
    title: context.tr("Remove repository?"),
    body: context.tr(
      "Already installed providers remain installed. Add the repository URL again later if you want its catalog back.",
    ),
    action: 'REMOVE',
  )) {
    await controller.removeRepository(repository);
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) => showMarketplaceConfirmationDialog(
  context,
  title: title,
  body: body,
  action: action,
  autofocusAction: action == 'INSTALL' || action == 'UNINSTALL',
);

/// Shows the Marketplace confirmation used for install and removal actions.
///
/// Install and uninstall actions deliberately own initial focus so a TV remote
/// can confirm them immediately. Left and right are handled explicitly because
/// the shared panel preserves the established one-press focus behavior.
Future<bool> showMarketplaceConfirmationDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool autofocusAction = false,
}) async {
  return await showTetoDialog<bool>(
        context: context,
        builder: (_) => TetoConfirmationDialog(
          title: title,
          message: body,
          confirmLabel: action,
          cancelLabel: 'CANCEL',
          icon: action == 'INSTALL'
              ? Icons.extension_rounded
              : Icons.delete_outline_rounded,
          confirmIcon: action == 'INSTALL'
              ? Icons.download_rounded
              : Icons.delete_outline_rounded,
          autofocusConfirm: autofocusAction,
          cancelFocusLabel: 'marketplace.confirm.cancel',
          confirmFocusLabel: 'marketplace.confirm.action',
        ),
      ) ??
      false;
}

void _notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: const Color(0xFF3A1119)),
  );
}
