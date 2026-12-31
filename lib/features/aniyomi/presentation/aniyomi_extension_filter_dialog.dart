import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_switch_indicator.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_catalog_filter.dart';
import 'package:flutter/material.dart';

Future<AniyomiCatalogFilters?> showAniyomiExtensionFilters(
  BuildContext context,
  AniyomiCatalogFilters current,
) => showTetoDialog<AniyomiCatalogFilters>(
  context: context,
  builder: (_) => _ExtensionFiltersDialog(current: current),
);

class _ExtensionFiltersDialog extends StatefulWidget {
  const _ExtensionFiltersDialog({required this.current});
  final AniyomiCatalogFilters current;
  @override
  State<_ExtensionFiltersDialog> createState() =>
      _ExtensionFiltersDialogState();
}

class _ExtensionFiltersDialogState extends State<_ExtensionFiltersDialog> {
  late AniyomiCatalogFilters _filters = widget.current;
  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('aniyomi-extension-filter-dialog'),
    backgroundColor: TetoBoxStyle.fill(context.appPalette),
    shape: TetoBoxStyle.shape(context.appPalette),
    title: Text(context.tr('Extension filters')),
    content: SizedBox(
      width: 620,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final status in AniyomiCatalogInstallFilter.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FilterRow(
                  key: ValueKey('extension-filter-${status.name}'),
                  autofocus: status == _filters.installState,
                  label: context.tr(switch (status) {
                    AniyomiCatalogInstallFilter.all => 'All extensions',
                    AniyomiCatalogInstallFilter.notInstalled => 'Not installed',
                    AniyomiCatalogInstallFilter.installed => 'Installed',
                  }),
                  selected: status == _filters.installState,
                  onPressed: () => setState(
                    () => _filters = _filters.copyWith(installState: status),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _FilterRow(
              key: const ValueKey('extension-filter-adult'),
              label: context.tr('Hide adult extensions'),
              selected: _filters.hideAdult,
              toggle: true,
              onPressed: () => setState(
                () => _filters = _filters.copyWith(
                  hideAdult: !_filters.hideAdult,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _FilterRow(
              key: const ValueKey('extension-filter-unavailable'),
              label: context.tr('Hide unavailable extensions'),
              selected: _filters.hideUnavailable,
              toggle: true,
              onPressed: () => setState(
                () => _filters = _filters.copyWith(
                  hideUnavailable: !_filters.hideUnavailable,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Unavailable means torrent-only or an unsupported API. Other extensions may still need features TetoTV does not support.',
              ),
              style: TextStyle(color: context.appPalette.mutedText),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _filters),
        child: Text(context.tr('Apply filters')),
      ),
    ],
  );
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.autofocus = false,
    this.toggle = false,
    super.key,
  });
  final String label;
  final bool selected;
  final bool autofocus;
  final bool toggle;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TvFocusable(
    autofocus: autofocus,
    focusScale: 1,
    borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
    onPressed: onPressed,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: TetoBoxStyle.decoration(
        context.appPalette,
        color: selected
            ? context.appPalette.accent.withValues(alpha: .18)
            : null,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          if (toggle)
            TetoSwitchIndicator(value: selected)
          else
            Icon(selected ? Icons.check_circle_outline : Icons.circle_outlined),
        ],
      ),
    ),
  );
}
