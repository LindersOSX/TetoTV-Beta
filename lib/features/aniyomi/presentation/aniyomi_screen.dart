import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/widgets/source_audio_badge.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/core/widgets/teto_switch_indicator.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_error.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_chapter_order.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_page_fetch_client.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/manga/presentation/manga_artwork.dart';
import 'package:anime_tv/features/manga/presentation/manga_reader_screen.dart';
import 'package:crypto/crypto.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class AniyomiRuntimeGate extends ConsumerWidget {
  const AniyomiRuntimeGate({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(aniyomiEnabledProvider)) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            context.tr(
              'Aniyomi extensions are available on supported Android and Windows devices.',
            ),
          ),
        ),
      );
    }
    return child;
  }
}

enum AniyomiSourcesSection { installed, browse, repositories }

class AniyomiScreen extends ConsumerStatefulWidget {
  const AniyomiScreen({
    this.section,
    this.query = '',
    this.language,
    this.sortByLanguage = false,
    this.filters = const AniyomiCatalogFilters(),
    this.mediaKind = SourceCatalogKind.all,
    this.audioFilter = SourceAudioFilter.all,
    this.selectedExtensions,
    this.onToggleSelection,
    this.selectionBusy = false,
    super.key,
  });

  /// Inline sections share the Manage sources page, without a nested screen.
  final AniyomiSourcesSection? section;
  final String query;
  final String? language;
  final bool sortByLanguage;
  final AniyomiCatalogFilters filters;
  final SourceCatalogKind mediaKind;
  final SourceAudioFilter audioFilter;
  final Set<String>? selectedExtensions;
  final ValueChanged<AniyomiRepositoryExtension>? onToggleSelection;
  final bool selectionBusy;
  static const routePath = '/settings/aniyomi';
  @override
  ConsumerState<AniyomiScreen> createState() => _AniyomiScreenState();
}

class _AniyomiScreenState extends ConsumerState<AniyomiScreen> {
  final _catalogSearch = TextEditingController();
  int _catalogPage = 0;
  String? _catalogLanguage;
  SourceAudioFilter _audioFilter = SourceAudioFilter.all;
  bool _audioInspectionVisible = false;
  static const _pageSize = 30;
  final _firstCatalogFocus = FocusNode(debugLabel: 'Extensions: first result');
  @override
  void initState() {
    super.initState();
    _loadCatalogForBrowse();
    _catalogSearch.addListener(
      () => setState(() {
        _filter = _catalogSearch.text.toLowerCase();
        _catalogPage = 0;
      }),
    );
  }

  void _loadCatalogForBrowse() {
    if (widget.section == null ||
        widget.section == AniyomiSourcesSection.browse) {
      scheduleMicrotask(() {
        if (mounted) {
          unawaited(
            _run(
              () => ref
                  .read(aniyomiControllerProvider.notifier)
                  .ensureCatalogLoaded(),
            ),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _firstCatalogFocus.dispose();
    _catalogSearch.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AniyomiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) _loadCatalogForBrowse();
    if (oldWidget.query != widget.query ||
        oldWidget.language != widget.language ||
        oldWidget.sortByLanguage != widget.sortByLanguage ||
        oldWidget.mediaKind != widget.mediaKind ||
        oldWidget.audioFilter != widget.audioFilter ||
        oldWidget.filters != widget.filters) {
      _catalogPage = 0;
    }
  }

  bool _working = false;
  String _filter = '';
  void _changeCatalogPage(int page) {
    setState(() => _catalogPage = page);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _firstCatalogFocus.context == null) return;
      _firstCatalogFocus.requestFocus();
      unawaited(
        Scrollable.ensureVisible(_firstCatalogFocus.context!, alignment: 0),
      );
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await task();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                error is AniyomiRepositoryParseException ||
                        error is AniyomiFailure &&
                            const {
                              'unsupported_anime_api',
                              'unsupported_manga_api',
                            }.contains(error.code)
                    ? aniyomiRepositoryErrorMessage(error)
                    : 'This extension could not complete the request. It may require an unsupported API, network feature, or repository format.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _add(AniyomiMediaKind kind) async {
    final input = TextEditingController();
    try {
      final accepted = await showTetoDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.tr('Add repository')),
          content: SizedBox(
            width: 620,
            child: TvTextInput(
              controller: input,
              autofocus: true,
              labelText: context.tr('HTTPS catalog links'),
              keyboardTitle: context.tr('Repository links'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Add repository')),
            ),
          ],
        ),
      );
      if (accepted == true && mounted) {
        await ref
            .read(aniyomiControllerProvider.notifier)
            .addRepository(input.text.trim(), kind);
      }
    } finally {
      input.dispose();
    }
  }

  Future<void> _install(AniyomiRepositoryExtension extension) async {
    final controller = ref.read(aniyomiControllerProvider.notifier);
    final access = controller.gateway.generation;
    final inspected = await controller.inspect(extension);
    if (!mounted) return;
    controller.gateway.check(access);
    final trusted = await showTetoDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Trust this extension?')),
        content: SizedBox(
          width: 650,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  extension.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'Extensions are third-party executable code. Install only ones you trust. Signature verification checks identity, not safety.',
                  ),
                ),
                const SizedBox(height: 12),
                Text(extension.packageName),
                Text(extension.versionName),
                if (extension.kind == AniyomiMediaKind.anime &&
                    inspected['requiresLocalProxy'] == true) ...[
                  const SizedBox(height: 12),
                  Text(
                    context.tr(
                      'Playback unavailable • this extension includes a local streaming server that TetoTV does not support.',
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(context.tr('Verified signer (SHA-256)')),
                SelectableText('${inspected['certificateSha256']}'),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'You can revoke this extension’s approval from Manage sources at any time.',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Trust and install')),
          ),
        ],
      ),
    );
    if (trusted != true || !mounted) return;
    controller.gateway.check(access);
    await controller.approve(inspected['inspectionId'] as String);
    if (!mounted) return;
    final readiness = ref
        .read(aniyomiControllerProvider)
        .readiness[extension.identityKey];
    if (readiness?.stage == AniyomiReadinessStage.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Extension installed, but source discovery failed. Retry from Installed extensions.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _restore(Map<String, dynamic> installed) async {
    final controller = ref.read(aniyomiControllerProvider.notifier);
    // Explicit recovery only: no background downloads or automatic approvals.
    await controller.refreshCatalog();
    if (!mounted) return;
    final matches = ref
        .read(aniyomiControllerProvider)
        .catalog
        .where((entry) => entry.identityKey == installed['extensionId']);
    final extension =
        matches
            .where((entry) => entry.versionName == installed['versionName'])
            .firstOrNull ??
        matches.firstOrNull;
    if (extension == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'This extension is no longer in your repositories. Add its repository again to reinstall it.',
            ),
          ),
        ),
      );
      return;
    }
    // Reuse verification and the visible trust prompt. Native approval still
    // rejects signer changes and version downgrades against the saved identity.
    await _install(extension);
  }

  Future<void> _chooseLanguage(List<String> languages, String? selected) async {
    final choice = await showTetoDialog<_CatalogLanguageSelection>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        backgroundColor: dialogContext.appPalette.surface,
        title: Text(dialogContext.tr('Filter extension language')),
        children: [
          for (final language in <String?>[null, ...languages])
            Semantics(
              selected: selected == language,
              child: TextButton(
                key: ValueKey('aniyomi-language-option-${language ?? 'any'}'),
                autofocus: selected == language,
                onPressed: () => Navigator.pop(
                  dialogContext,
                  _CatalogLanguageSelection(language),
                ),
                child: Row(
                  children: [
                    Icon(
                      selected == language ? Icons.check : Icons.language,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _catalogLanguageLabel(dialogContext, language),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      _catalogLanguage = choice.language;
      _catalogPage = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aniyomiControllerProvider);
    final mangaEnabled = ref.watch(aniyomiMangaEnabledProvider);
    final controller = ref.read(aniyomiControllerProvider.notifier);
    final busy = _working || state.busy || state.discovering;
    final routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final audioInspectionRoute = ModalRoute.of(context);
    _audioInspectionVisible =
        routeIsCurrent && TickerMode.valuesOf(context).enabled;
    if (_audioInspectionVisible &&
        state.sources.isNotEmpty &&
        !state.discovering) {
      scheduleMicrotask(() {
        if (mounted && (audioInspectionRoute?.isCurrent ?? true)) {
          unawaited(
            controller.refreshAudioSupport(
              isVisible: () =>
                  mounted &&
                  _audioInspectionVisible &&
                  (audioInspectionRoute?.isCurrent ?? true) &&
                  (WidgetsBinding.instance.lifecycleState == null ||
                      WidgetsBinding.instance.lifecycleState ==
                          AppLifecycleState.resumed),
            ),
          );
        }
      });
    }
    final languages =
        aniyomiCatalogLanguages(state.catalog, mangaEnabled: mangaEnabled)
          ..sort((left, right) {
            final leftRank = left == 'unknown' ? 2 : (left == 'all' ? 1 : 0);
            final rightRank = right == 'unknown' ? 2 : (right == 'all' ? 1 : 0);
            if (leftRank != rightRank) return leftRank.compareTo(rightRank);
            return _catalogLanguageLabel(
              context,
              left,
            ).compareTo(_catalogLanguageLabel(context, right));
          });
    // Keep a selected language visible even if a repository refresh removes
    // its last result. The user can clear it instead of silently changing it.
    if (_catalogLanguage != null && !languages.contains(_catalogLanguage)) {
      languages.add(_catalogLanguage!);
    }
    final filteredCatalog =
        filterAniyomiCatalog(
              state.catalog,
              mangaEnabled: mangaEnabled,
              language: widget.section == null
                  ? _catalogLanguage
                  : widget.language,
              query: widget.section == null ? _filter : widget.query,
              filters: widget.filters,
              audioFilter: widget.section == null
                  ? _audioFilter
                  : widget.audioFilter,
              inspectedAudioSupport: state.audioSupport,
              installedIds: state.approved
                  .map((entry) => entry['extensionId'])
                  .whereType<String>()
                  .toSet(),
            )
            .where(
              (extension) => switch (widget.mediaKind) {
                SourceCatalogKind.all => true,
                SourceCatalogKind.webStreams =>
                  extension.kind == AniyomiMediaKind.anime,
                SourceCatalogKind.manga =>
                  extension.kind == AniyomiMediaKind.manga,
              },
            )
            .toList();
    if (widget.section != null) {
      filteredCatalog.sort((a, b) {
        if (widget.sortByLanguage) {
          final languageOrder = a.language.compareTo(b.language);
          if (languageOrder != 0) return languageOrder;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    final catalogPage = _catalogPage.clamp(
      0,
      filteredCatalog.isEmpty ? 0 : (filteredCatalog.length - 1) ~/ _pageSize,
    );
    // Saved approvals can predate stored display names. Search the same
    // repository-resolved name shown on the card, not only the package ID.
    final displayedApproved = state.approved
        .map(
          (installed) => {
            ...installed,
            'name':
                state.catalog
                    .where(
                      (entry) => entry.identityKey == installed['extensionId'],
                    )
                    .firstOrNull
                    ?.name ??
                installed['name'] ??
                _sourceDisplayName(state.sources, installed['extensionId']) ??
                installed['packageName'],
          },
        )
        .where(
          (entry) => '${entry['name']} ${entry['packageName']}'
              .toLowerCase()
              .contains(widget.query.toLowerCase()),
        );
    final children = <Widget>[
      if (widget.section != null && !state.available)
        _SourceNotice(
          message: context.tr(
            'Waiting for a supported isolated extension runtime.',
          ),
        ),
      if (widget.section != null && busy && routeIsCurrent)
        const LinearProgressIndicator(),
      if (widget.section != null && state.errors.isNotEmpty)
        _SourceNotice(
          message: context.tr(
            'Some repositories or extensions could not load. Refresh repositories or retry the failed extension. Unsupported extensions stay unavailable.',
          ),
        ),
      if (widget.section == null) ...[
        Text(
          context.tr(
            'Android and Windows support anime APIs 14, 16 and 17 and manga APIs 1.4–1.6. WebView, custom transports and native-player commands are not supported. No repositories are bundled.',
          ),
        ),
        const SizedBox(height: 16),
        if (!state.available)
          Text(
            context.tr('Waiting for a supported isolated extension runtime.'),
          ),
        if (busy && routeIsCurrent) const LinearProgressIndicator(),
        if (widget.section == null)
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Action(
                label: context.tr('Add anime repository'),
                icon: Icons.video_library_outlined,
                enabled: !busy && state.available,
                autofocus: true,
                onPressed: () => _run(() => _add(AniyomiMediaKind.anime)),
              ),
              if (mangaEnabled)
                _Action(
                  label: context.tr('Add manga repository'),
                  icon: Icons.menu_book_outlined,
                  enabled: !busy && state.available,
                  onPressed: () => _run(() => _add(AniyomiMediaKind.manga)),
                ),
              _Action(
                label: context.tr('Refresh repositories'),
                icon: Icons.refresh,
                enabled: !busy && state.available,
                onPressed: () => _run(controller.refreshCatalog),
              ),
            ],
          ),
        const SizedBox(height: 22),
      ],
      if (widget.section == null ||
          widget.section == AniyomiSourcesSection.repositories) ...[
        Text(
          context.tr('Aniyomi repositories'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (state.repositories.isEmpty)
          _SourceNotice(
            message: context.tr(
              'Add an Aniyomi repository with your phone or Add manually to browse extensions.',
            ),
          ),
        for (final repo in state.repositories)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: TetoBoxStyle.decoration(context.appPalette),
              child: Row(
                children: [
                  Icon(
                    Icons.hub_outlined,
                    color: context.appPalette.accentBright,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              repo.kind == AniyomiMediaKind.anime
                                  ? context.tr('Anime repository')
                                  : context.tr('Manga repository'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SourceTechnologyBadge(label: 'Aniyomi'),
                          ],
                        ),
                        Text(
                          repo.uri.toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _Action(
                    key: ValueKey('aniyomi-repository-toggle-${repo.key}'),
                    label: context.tr(repo.enabled ? 'Enabled' : 'Disabled'),
                    icon: Icons.link_rounded,
                    compact: true,
                    toggleValue: repo.enabled,
                    showLabel: MediaQuery.sizeOf(context).width >= 600,
                    enabled: !busy,
                    onPressed: () => _run(
                      () =>
                          controller.setRepositoryEnabled(repo, !repo.enabled),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Action(
                    label: context.tr('Remove'),
                    icon: Icons.delete_outline,
                    compact: true,
                    showLabel: MediaQuery.sizeOf(context).width >= 600,
                    enabled: !busy,
                    onPressed: () =>
                        _run(() => controller.removeRepository(repo)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 22),
      ],
      if (widget.section == null ||
          widget.section == AniyomiSourcesSection.installed) ...[
        Text(
          context.tr('Aniyomi extensions'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (state.approved.isEmpty)
          _SourceNotice(
            message: context.tr(
              'No extensions installed yet. Browse your repositories to install sources you trust.',
            ),
          ),
        SourceCardGrid(
          children: [
            for (final installed in displayedApproved)
              _InstalledExtension(
                installed: installed,
                audioSupport: mergeSourceAudioSupport([
                  state.audioSupport[installed['extensionId']] ??
                      SourceAudioSupport.notReported,
                  state.catalog
                          .where(
                            (extension) =>
                                extension.identityKey ==
                                installed['extensionId'],
                          )
                          .firstOrNull
                          ?.audioSupport ??
                      SourceAudioSupport.notReported,
                  sourceAudioSupportFromName('${installed['name'] ?? ''}'),
                  for (final source in state.sources)
                    if (source.extensionId == installed['extensionId'])
                      sourceAudioSupportFromName(source.name),
                ]),
                kind: _mediaKind(installed['kind']),
                mangaEnabled: mangaEnabled,
                readiness: state.readiness[installed['extensionId']],
                busy: busy,
                onRestore: () => _run(() => _restore(installed)),
                onRetry: _mediaKind(installed['kind']) == null
                    ? null
                    : () => _run(
                        () => controller.retryDiscovery(
                          installed['extensionId'] as String,
                          kind: _mediaKind(installed['kind'])!,
                        ),
                      ),
                onRevoke: () => _run(
                  () => controller.revoke(installed['extensionId'] as String),
                ),
              ),
          ],
        ),
        if (widget.section == null && state.errors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              context.tr(
                'Some repositories or extensions could not load. Refresh repositories or retry the failed extension. Unsupported extensions stay unavailable.',
              ),
            ),
          ),
        if (mangaEnabled) ...[
          const SizedBox(height: 22),
          Text(
            context.tr('Browse'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            context.tr(
              'Ready anime sources join the normal show source search. Ready manga sources open the existing reader below.',
            ),
          ),
          for (final source in state.sources.where(
            (s) => s.kind == AniyomiMediaKind.manga,
          ))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _Action(
                label: '${source.name} • ${source.language}',
                icon: Icons.menu_book,
                enabled: !busy,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AniyomiRuntimeGate(
                      child: _AniyomiMangaGate(
                        child: _MangaBrowser(source: source),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 22),
      ],
      if (widget.section == null ||
          widget.section == AniyomiSourcesSection.browse) ...[
        Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              context.tr('Aniyomi extensions'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              context.tr('{count} matching extensions', {
                'count': filteredCatalog.length,
              }),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.section == null)
          TvTextInput(
            controller: _catalogSearch,
            labelText: context.tr('Search extensions'),
            keyboardTitle: context.tr('Search extensions'),
          ),
        if (widget.section == null) const SizedBox(height: 12),
        if (widget.section == null)
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Action(
                key: const ValueKey('aniyomi-language-filter'),
                label: context.tr('Language: {value1}', {
                  'value1': _catalogLanguageLabel(context, _catalogLanguage),
                }),
                icon: Icons.language,
                onPressed: () => _chooseLanguage(languages, _catalogLanguage),
              ),
              _Action(
                key: const ValueKey('aniyomi-audio-filter'),
                label: context.tr('Audio: {value1}', {
                  'value1': context.tr(sourceAudioFilterLabel(_audioFilter)),
                }),
                icon: Icons.record_voice_over_outlined,
                onPressed: () async {
                  final selected = await chooseSourceAudioFilter(
                    context,
                    _audioFilter,
                  );
                  if (!mounted || selected == null) return;
                  setState(() {
                    _audioFilter = selected;
                    _catalogPage = 0;
                  });
                },
              ),
              if (_catalogLanguage != null ||
                  _filter.isNotEmpty ||
                  _audioFilter != SourceAudioFilter.all)
                _Action(
                  key: const ValueKey('aniyomi-clear-filters'),
                  label: context.tr('Clear filters'),
                  icon: Icons.filter_alt_off_outlined,
                  onPressed: () {
                    _catalogSearch.clear();
                    setState(() {
                      _catalogLanguage = null;
                      _audioFilter = SourceAudioFilter.all;
                      _catalogPage = 0;
                    });
                  },
                ),
            ],
          ),
        if (filteredCatalog.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              context.tr(
                widget.mediaKind == SourceCatalogKind.manga &&
                        !state.repositories.any(
                          (repo) =>
                              repo.enabled &&
                              repo.kind == AniyomiMediaKind.manga,
                        )
                    ? 'No manga repositories enabled. Add a manga repository with Add manually, or enable one in Repositories.'
                    : 'No extensions match this filter',
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = SourceCatalogCard.columnsFor(constraints.maxWidth);
            final width =
                (constraints.maxWidth -
                    SourceCatalogCard.spacing * (columns - 1)) /
                columns;
            return Wrap(
              spacing: SourceCatalogCard.spacing,
              runSpacing: SourceCatalogCard.spacing,
              children: [
                for (final extension
                    in filteredCatalog
                        .skip(catalogPage * _pageSize)
                        .take(_pageSize))
                  SizedBox(
                    width: width,
                    child: _ExtensionCatalogCard(
                      key: ValueKey('aniyomi-catalog-${extension.identityKey}'),
                      extension: extension,
                      audioSupport: extension.kind == AniyomiMediaKind.anime
                          ? aniyomiCatalogAudioSupport(
                              extension,
                              state.audioSupport,
                            )
                          : null,
                      installed: state.approved.any(
                        (entry) =>
                            entry['extensionId'] == extension.identityKey,
                      ),
                      busy: busy,
                      selected: widget.selectedExtensions?.contains(
                        extension.identityKey,
                      ),
                      selectionBusy: widget.selectionBusy,
                      onToggleSelection: () =>
                          widget.onToggleSelection?.call(extension),
                      focusNode:
                          extension == filteredCatalog[catalogPage * _pageSize]
                          ? _firstCatalogFocus
                          : null,
                      onInstall: () => _run(() => _install(extension)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        if (filteredCatalog.length > _pageSize)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              context.tr('Page {page} of {pages}', {
                'page': catalogPage + 1,
                'pages': (filteredCatalog.length + _pageSize - 1) ~/ _pageSize,
              }),
            ),
          ),
        Wrap(
          spacing: 12,
          children: [
            if (catalogPage > 0)
              _Action(
                label: context.tr('Previous'),
                icon: Icons.chevron_left,
                onPressed: () => _changeCatalogPage(catalogPage - 1),
              ),
            if ((catalogPage + 1) * _pageSize < filteredCatalog.length)
              _Action(
                label: context.tr('Next'),
                icon: Icons.chevron_right,
                onPressed: () => _changeCatalogPage(catalogPage + 1),
              ),
          ],
        ),
      ],
    ];
    if (widget.section != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Manage extensions'))),
      body: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        // A bounded page keeps a live first-result focus target after paging,
        // even when the old page was scrolled to its bottom.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _CatalogLanguageSelection {
  const _CatalogLanguageSelection(this.language);
  final String? language;
}

String _catalogLanguageLabel(BuildContext context, String? code) {
  if (code == null) return context.tr('All languages');
  if (code == 'all') return context.tr('Multilingual');
  if (code == 'unknown') return context.tr('Unknown');
  for (final language in AppLanguage.values) {
    if (language.code == code) return language.nativeName;
  }
  // Autonyms are intentionally independent of the current interface language.
  return const {
        'ar': 'العربية',
        'bn': 'বাংলা',
        'id': 'Bahasa Indonesia',
        'it': 'Italiano',
        'ja': '日本語',
        'ko': '한국어',
        'ml': 'മലയാളം',
        'mr': 'मराठी',
        'nl': 'Nederlands',
        'pl': 'Polski',
        'ru': 'Русский',
        'sr': 'Српски',
        'ta': 'தமிழ்',
        'te': 'తెలుగు',
        'th': 'ไทย',
        'tr': 'Türkçe',
        'uk': 'Українська',
        'vi': 'Tiếng Việt',
        'zh': '中文',
      }[code] ??
      code.toUpperCase();
}

class _ExtensionCatalogCard extends StatelessWidget {
  const _ExtensionCatalogCard({
    required this.extension,
    required this.audioSupport,
    required this.installed,
    required this.busy,
    required this.onInstall,
    this.selected,
    this.selectionBusy = false,
    this.onToggleSelection,
    this.focusNode,
    super.key,
  });
  final AniyomiRepositoryExtension extension;
  final SourceAudioSupport? audioSupport;
  final bool installed;
  final bool busy;
  final FocusNode? focusNode;
  final VoidCallback onInstall;
  final bool? selected;
  final bool selectionBusy;
  final VoidCallback? onToggleSelection;

  @override
  Widget build(BuildContext context) {
    final available = aniyomiCatalogEntryAvailable(extension);
    final card = SourceCatalogCard(
      uniformHeight: true,
      title: aniyomiExtensionDisplayName(extension.name),
      subtitle:
          '${extension.language.toUpperCase()} • v${extension.versionName}',
      technology: 'Aniyomi',
      audioSupport: audioSupport,
      action: selected != null
          ? SourceCatalogSelectionIndicator(
              selected: selected!,
              unavailableLabel: !available
                  ? 'Incompatible runtime'
                  : installed
                  ? 'Installed'
                  : null,
            )
          : _Action(
              key: ValueKey('aniyomi-install-${extension.identityKey}'),
              focusNode: focusNode,
              compact: true,
              label: context.tr(
                !available
                    ? 'Incompatible runtime'
                    : installed
                    ? 'Reinstall'
                    : 'Install',
              ),
              icon: busy ? Icons.hourglass_top_rounded : Icons.download_rounded,
              enabled: !busy && available,
              onPressed: onInstall,
            ),
    );
    if (selected == null) return card;
    return SourceCatalogSelectionTile(
      selected: selected!,
      enabled: !busy && !selectionBusy && available && !installed,
      focusNode: focusNode,
      onToggle: onToggleSelection ?? () {},
      child: card,
    );
  }
}

class _InstalledExtension extends StatelessWidget {
  const _InstalledExtension({
    required this.installed,
    required this.kind,
    required this.mangaEnabled,
    required this.readiness,
    required this.busy,
    required this.onRetry,
    required this.onRevoke,
    required this.onRestore,
    required this.audioSupport,
  });
  final Map<String, dynamic> installed;
  final AniyomiMediaKind? kind;
  final bool mangaEnabled;
  final AniyomiReadiness? readiness;
  final bool busy;
  final VoidCallback? onRetry;
  final VoidCallback onRevoke;
  final VoidCallback onRestore;
  final SourceAudioSupport audioSupport;

  @override
  Widget build(BuildContext context) {
    final stage = readiness?.stage ?? AniyomiReadinessStage.installed;
    final missingSnapshot = readiness?.failure?.code == 'snapshot_unavailable';
    final usable = kind != AniyomiMediaKind.manga || mangaEnabled;
    final status = missingSnapshot
        ? context.tr('Extension files missing • reinstall needed')
        : !usable
        ? context.tr('Manga is disabled in Settings.')
        : switch (stage) {
            AniyomiReadinessStage.installed => context.tr(
              'Installed • sources not checked',
            ),
            AniyomiReadinessStage.checking => context.tr(
              'Installed • checking sources…',
            ),
            AniyomiReadinessStage.ready => context.tr(
              kind == AniyomiMediaKind.anime &&
                      installed['requiresLocalProxy'] == true
                  ? 'Loaded • local server required for playback'
                  : readiness!.sourceCount == 1
                  ? 'Ready • 1 source'
                  : 'Ready • {count} sources',
              {'count': readiness!.sourceCount},
            ),
            AniyomiReadinessStage.failed => context.tr(
              'Installed • source discovery failed',
            ),
          };
    return SourceCatalogCard(
      title: aniyomiExtensionDisplayName(
        '${installed['name'] ?? installed['packageName'] ?? ''}',
      ),
      subtitle: status,
      technology: 'Aniyomi',
      audioSupport: kind == AniyomiMediaKind.anime ? audioSupport : null,
      action: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          if (onRetry != null &&
              !missingSnapshot &&
              usable &&
              (stage == AniyomiReadinessStage.failed ||
                  stage == AniyomiReadinessStage.installed))
            _Action(
              label: context.tr('Retry source discovery'),
              icon: Icons.refresh,
              compact: true,
              enabled: !busy,
              onPressed: onRetry!,
            ),
          if (missingSnapshot && usable)
            _Action(
              label: context.tr('Reinstall extension'),
              icon: Icons.download,
              compact: true,
              enabled: !busy,
              onPressed: onRestore,
            ),
          _Action(
            label: context.tr('Revoke approval'),
            icon: Icons.block,
            compact: true,
            enabled: !busy,
            onPressed: onRevoke,
          ),
        ],
      ),
    );
  }
}

String aniyomiExtensionDisplayName(String name) =>
    name.replaceFirst(RegExp(r'^Aniyomi:\s*', caseSensitive: false), '').trim();

AniyomiMediaKind? _mediaKind(Object? value) =>
    AniyomiMediaKind.values.where((kind) => kind.name == value).firstOrNull;

String? _sourceDisplayName(List<AniyomiRuntimeSource> sources, Object? id) {
  final names = sources
      .where((source) => source.extensionId == id)
      .map((source) => source.name.trim())
      .where((name) => name.isNotEmpty)
      .toSet()
      .take(3)
      .join(', ');
  return names.isEmpty ? null : names;
}

class _AniyomiMangaGate extends ConsumerWidget {
  const _AniyomiMangaGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(aniyomiMangaEnabledProvider)) return child;
    return Scaffold(
      appBar: AppBar(),
      body: Center(child: Text(context.tr('Manga is disabled in Settings.'))),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.leading,
    this.enabled = true,
    this.autofocus = false,
    this.focusNode,
    this.compact = false,
    this.toggleValue,
    this.showLabel = true,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Widget? leading;
  final bool enabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool compact;
  final bool? toggleValue;
  final bool showLabel;
  @override
  Widget build(BuildContext context) => TvFocusable(
    enabled: enabled,
    autofocus: autofocus,
    focusNode: focusNode,
    focusScale: 1,
    borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
    showFocusContrastKeyline: false,
    onPressed: onPressed,
    child: Semantics(
      label: showLabel ? null : label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 18,
          vertical: compact ? 9 : 14,
        ),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (toggleValue case final value?)
              TetoSwitchIndicator(value: value, compact: true)
            else
              leading ?? Icon(icon, size: compact ? 18 : null),
            if (showLabel) ...[
              SizedBox(width: compact ? 7 : 12),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 12 : null),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _SourceNotice extends StatelessWidget {
  const _SourceNotice({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('aniyomi-source-notice'),
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(18),
    child: Text(message, style: TextStyle(color: context.appPalette.mutedText)),
  );
}

class _MangaBrowser extends ConsumerStatefulWidget {
  const _MangaBrowser({required this.source});
  final AniyomiRuntimeSource source;
  @override
  ConsumerState<_MangaBrowser> createState() => _MangaBrowserState();
}

class _MangaBrowserState extends ConsumerState<_MangaBrowser> {
  int _chapterPage = 0;
  final _query = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _title;
  int _page = 1;
  bool _hasNext = false;
  bool _busy = false;
  String? _error;
  bool _searched = false;
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } catch (_) {
      if (mounted) {
        // Keep failures visible instead of leaving a blank results area after
        // a transient snackbar disappears. Never render provider exception text.
        setState(() {
          _error =
              'This extension could not complete the request. It may require an unsupported API, network feature, or repository format.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search(int page) async {
    final gateway = ref.read(aniyomiGatewayProvider);
    final access = gateway.generation;
    _checkMangaAccess(gateway, access);
    final data = await gateway.request({
      ...widget.source.arguments('search'),
      'query': _query.text.trim(),
      'page': page,
    });
    _checkMangaAccess(gateway, access);
    if (!mounted) return;
    setState(() {
      _title = null;
      _searched = true;
      _items = aniyomiMaps(data['items']);
      _page = page;
      _hasNext = data['hasNextPage'] == true;
    });
  }

  Future<void> _chapters(Map<String, dynamic> title) async {
    final gateway = ref.read(aniyomiGatewayProvider);
    final access = gateway.generation;
    _checkMangaAccess(gateway, access);
    // Search results are intentionally partial in the Aniyomi contract. Load
    // canonical details before chapters so extensions that derive chapter
    // requests from a normalized title URL/status do not receive an incomplete
    // search DTO. This also supplies the reader with the best available cover.
    final detailData = await gateway.request({
      ...widget.source.arguments('details'),
      'url': title['url'],
      'title': title['title'],
    });
    _checkMangaAccess(gateway, access);
    final rawDetails = detailData['item'];
    if (rawDetails is! Map) throw const AniyomiFailure('invalid_result');
    final details = Map<String, dynamic>.from(rawDetails);
    if (details['url'] is! String || details['title'] is! String) {
      throw const AniyomiFailure('invalid_result');
    }
    final data = await gateway.request({
      ...widget.source.arguments('chapters'),
      'url': details['url'],
      'title': details['title'],
    });
    _checkMangaAccess(gateway, access);
    if (!mounted) return;
    setState(() {
      _title = details;
      _items = orderAniyomiChapters(aniyomiMaps(data['chapters']));
      _chapterPage = 0;
    });
  }

  String _digest(String value) => sha256.convert(utf8.encode(value)).toString();

  void _checkMangaAccess(AniyomiGateway gateway, int access) {
    gateway.check(access);
    if (!ref.read(aniyomiMangaEnabledProvider)) {
      throw const AniyomiFailure('manga_disabled');
    }
  }

  Future<void> _read(Map<String, dynamic> chapter) async {
    final gateway = ref.read(aniyomiGatewayProvider);
    final access = gateway.generation;
    final ownerFuture = ref.read(mangaOwnerKeyProvider.future);
    final hub = ref.read(mangaHubControllerProvider.notifier);
    final owner = await ownerFuture;
    final title = _title!;
    final source = widget.source;
    final chapters = List<Map<String, dynamic>>.of(_items);
    final ordered = aniyomiChaptersHaveReliableOrder(chapters);
    // Bind all chapter callbacks to the opening profile and developer lease.
    void check() {
      _checkMangaAccess(gateway, access);
      if (!mounted ||
          !identical(ownerFuture, ref.read(mangaOwnerKeyProvider.future))) {
        throw const AniyomiFailure('developer_access_revoked');
      }
    }

    Future<MangaReaderRequest> load(Map<String, dynamic> selected) async {
      check();
      final data = await gateway.request({
        ...source.arguments('pages'),
        'url': selected['url'],
        'title': title['title'],
      });
      check();
      final rawPages = aniyomiMaps(data['pages']);
      if (rawPages.isEmpty || rawPages.length > 1000) {
        throw const AniyomiFailure('invalid_result');
      }
      final pages = <MangaReaderPage>[];
      for (final item in rawPages) {
        final capability = item['imageCapability'];
        if (capability is! AniyomiImageCapability) {
          throw const AniyomiFailure('invalid_result');
        }
        pages.add(
          MangaReaderPage(
            id: 'page.${pages.length}',
            index: pages.length,
            resource: _aniyomiImageResource(capability),
          ),
        );
      }
      final index = chapters.indexWhere((c) => c['url'] == selected['url']);
      final number = selected['number'];
      final request = MangaReaderRequest(
        ownerKey: owner,
        sourceId: 'aniyomi.${_digest(source.key)}',
        origin: MangaReaderOrigin.aniyomi,
        publicationId: _digest('${title['url']}'),
        chapterId: _digest('${selected['url']}'),
        seriesTitle: '${title['title']}',
        chapterTitle: '${selected['name']}',
        chapterNumber: number is num && number > 0 ? number.toDouble() : null,
        refreshChapter: () => load(selected),
        chapters: [
          for (final c in chapters)
            MangaReaderChapter(
              id: _digest('${c['url']}'),
              title: '${c['name']}',
            ),
        ],
        resolveChapter: (id) =>
            load(chapters.firstWhere((c) => _digest('${c['url']}') == id)),
        // Protected Aniyomi covers stay as runtime-only image capabilities;
        // they are never persisted or copied into Discord presence metadata.
        coverUri: null,
        pages: pages,
        resolvePreviousChapter: ordered && index > 0
            ? () => load(chapters[index - 1])
            : null,
        resolveNextChapter: ordered && index >= 0 && index + 1 < chapters.length
            ? () => load(chapters[index + 1])
            : null,
      );
      final resumed = await hub.applySavedProgress(request);
      check();
      return resumed;
    }

    final request = await load(chapter);
    check();
    if (!mounted) return;
    await context.push<void>(MangaReaderScreen.routePath, extra: request);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 80,
      leadingWidth: 72,
      leading: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: TetoBackButton(onPressed: () => Navigator.of(context).pop()),
      ),
      titleSpacing: 4,
      title: Row(
        children: [
          const SourceBrandLogo(technology: 'Aniyomi'),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title?['title'] as String? ?? widget.source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_title != null)
                  Text(
                    widget.source.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    body: FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_title == null)
            TvTextInput(
              controller: _query,
              labelText: context.tr('Search manga'),
              keyboardTitle: context.tr('Search manga'),
            ),
          if (_title == null) const SizedBox(height: 12),
          if (_title == null)
            _Action(
              label: context.tr('Search'),
              icon: Icons.search,
              enabled: !_busy,
              onPressed: () => _run(() => _search(1)),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (!_busy && _error != null)
            Padding(
              key: const ValueKey('aniyomi-manga-request-error'),
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                context.tr(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            )
          else if (!_busy && _searched && _items.isEmpty)
            Padding(
              key: const ValueKey('aniyomi-manga-empty-results'),
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(context.tr('No manga on this page')),
            ),
          for (final item
              in _items.skip(_title == null ? 0 : _chapterPage * 100).take(100))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _Action(
                label: '${item[_title == null ? 'title' : 'name']}',
                icon: _title == null ? Icons.menu_book : Icons.auto_stories,
                leading: _title == null
                    ? _AniyomiMangaSearchCover(
                        capability:
                            item['imageCapability'] as AniyomiImageCapability?,
                      )
                    : null,
                enabled: !_busy,
                onPressed: () =>
                    _run(() => _title == null ? _chapters(item) : _read(item)),
              ),
            ),
          if (_title == null)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Wrap(
                spacing: 16,
                children: [
                  if (_page > 1)
                    _Action(
                      label: context.tr('Previous'),
                      icon: Icons.chevron_left,
                      enabled: !_busy,
                      onPressed: () => _run(() => _search(_page - 1)),
                    ),
                  if (_hasNext)
                    _Action(
                      label: context.tr('Next'),
                      icon: Icons.chevron_right,
                      enabled: !_busy,
                      onPressed: () => _run(() => _search(_page + 1)),
                    ),
                ],
              ),
            ),
          if (_title != null)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Wrap(
                spacing: 12,
                children: [
                  if (_chapterPage > 0)
                    _Action(
                      label: context.tr('Previous'),
                      icon: Icons.chevron_left,
                      onPressed: () => setState(() => _chapterPage--),
                    ),
                  if ((_chapterPage + 1) * 100 < _items.length)
                    _Action(
                      label: context.tr('Next'),
                      icon: Icons.chevron_right,
                      onPressed: () => setState(() => _chapterPage++),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _AniyomiMangaSearchCover extends StatelessWidget {
  const _AniyomiMangaSearchCover({required this.capability});

  final AniyomiImageCapability? capability;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('aniyomi-manga-search-cover'),
    width: 64,
    height: 88,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: MangaArtwork(
        uri: null,
        resource: capability == null
            ? null
            : _aniyomiImageResource(capability!, artwork: true),
        fit: BoxFit.contain,
        cacheWidth: 256,
      ),
    ),
  );
}

MangaOpaquePageResource _aniyomiImageResource(
  AniyomiImageCapability capability, {
  bool artwork = false,
}) => MangaOpaquePageResource(
  cacheIdentity: capability,
  allowPlatformArtworkTranscode: artwork,
  loadImage: () async {
    try {
      return await capability.load();
    } on AniyomiFailure catch (error) {
      throw MangaPageFetchException(switch (error.code) {
        'image_busy' => 'Too many manga images are loading. Try again shortly.',
        'image_capability_invalid' ||
        'image_request_cancelled_or_expired' ||
        'developer_access_revoked' =>
          'This manga image access expired. Return to the chapter list and reopen it.',
        'image_response_too_large' =>
          'This manga image is larger than the safe limit.',
        'image_not_supported' ||
        'image_malformed' => 'The manga page is not a supported image.',
        'image_dimensions_exceeded' =>
          'The manga page dimensions exceed the safe decode limit.',
        _ => 'This manga image could not be loaded. Try again.',
      }, reasonCode: error.code);
    }
  },
);
