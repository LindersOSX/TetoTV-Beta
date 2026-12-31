import 'dart:async';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/source_catalog_card.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_store.dart';
import 'package:anime_tv/features/manga/data/manga_catalog_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Existing OPDS/data catalogs keep their controls in the shared source hub.
/// This does not add, install, or remove anything merely by opening the page.
class MangaCatalogSourcesPanel extends ConsumerWidget {
  const MangaCatalogSourcesPanel({
    required this.focusFor,
    this.query = '',
    super.key,
  });
  final FocusNode Function(String id, String label) focusFor;
  final String query;

  void _message(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(message))));
  }

  Future<void> _credentials(
    BuildContext context,
    WidgetRef ref,
    StoredMangaSource source,
  ) async {
    final draft = await showTetoDialog<_MangaCredentialDraft>(
      context: context,
      builder: (_) => _MangaCredentialDialog(sourceName: source.name),
    );
    if (draft == null || !context.mounted) return;
    try {
      final store = ref.read(mangaSourceCredentialStoreProvider);
      if (draft.clear) {
        await store.delete(source.id);
        if (!context.mounted) return;
        _message(context, 'Credentials removed from protected storage.');
      } else if (draft.credential != null) {
        await store.write(source.id, draft.credential!);
        if (!context.mounted) return;
        _message(context, 'Credentials saved in protected storage.');
      }
    } catch (_) {
      if (!context.mounted) return;
      _message(context, 'TetoTV could not update that protected credential.');
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    StoredMangaSource source,
  ) async {
    final controller = ref.read(mangaHubControllerProvider.notifier);
    final confirmed = await showTetoDialog<bool>(
      context: context,
      builder: (dialogContext) => TetoConfirmationDialog(
        title: dialogContext.tr('Remove {value1}?', {'value1': source.name}),
        message:
            'This removes the source, its protected credential, saved library entries, reading progress, and its manga downloads from TetoTV.',
        confirmLabel: 'Remove',
        icon: Icons.delete_outline_rounded,
        confirmIcon: Icons.delete_outline_rounded,
      ),
    );
    if (confirmed != true ||
        !context.mounted ||
        !controller.mounted ||
        !identical(controller, ref.read(mangaHubControllerProvider.notifier))) {
      return;
    }
    try {
      if (await controller.removeSource(source.id)) {
        if (!context.mounted) return;
        _message(context, 'Manga source and its local data removed.');
      }
    } catch (_) {
      if (!context.mounted) return;
      _message(
        context,
        'TetoTV could not safely remove all downloaded files. The source was kept.',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref
        .watch(mangaHubControllerProvider)
        .sources
        .where(
          (source) =>
              query.trim().isEmpty ||
              source.name.toLowerCase().contains(query.trim().toLowerCase()),
        )
        .toList();
    if (sources.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Previously saved catalogs'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SourceCardGrid(
            children: [
              for (final source in sources)
                Container(
                  key: ValueKey('manga-catalog-source-${source.id}'),
                  padding: const EdgeInsets.all(12),
                  decoration: TetoBoxStyle.decoration(context.appPalette),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.menu_book_rounded, size: 28),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  source.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  source.uri.host,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: context.appPalette.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (source.kind == StoredMangaSourceKind.repository &&
                              source.enabled) ...[
                            _CatalogAction(
                              focusNode: focusFor(
                                'manga-catalog-sync-${source.id}',
                                'Manga catalog: Sync',
                              ),
                              label: context.tr('Sync'),
                              icon: Icons.sync_rounded,
                              iconOnly: true,
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(mangaHubControllerProvider.notifier)
                                      .selectSource(source.id);
                                } catch (_) {
                                  if (context.mounted) {
                                    _message(
                                      context,
                                      'TetoTV could not update that source.',
                                    );
                                  }
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: _CatalogAction(
                              focusNode: focusFor(
                                'manga-catalog-toggle-${source.id}',
                                'Manga catalog: Enable or disable',
                              ),
                              label: context.tr(
                                source.enabled ? 'Disable' : 'Enable',
                              ),
                              icon: source.enabled
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(mangaHubControllerProvider.notifier)
                                      .setSourceEnabled(
                                        source.id,
                                        !source.enabled,
                                      );
                                } catch (_) {
                                  if (context.mounted) {
                                    _message(
                                      context,
                                      'TetoTV could not update that source.',
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          _CatalogAction(
                            focusNode: focusFor(
                              'manga-catalog-credentials-${source.id}',
                              'Manga catalog: Protected credentials',
                            ),
                            label: context.tr('Protected credentials'),
                            icon: Icons.key_rounded,
                            iconOnly: true,
                            onPressed: () => _credentials(context, ref, source),
                          ),
                          const SizedBox(width: 6),
                          _CatalogAction(
                            key: ValueKey('manga-catalog-remove-${source.id}'),
                            focusNode: focusFor(
                              'manga-catalog-remove-${source.id}',
                              'Manga catalog: Remove source',
                            ),
                            label: context.tr('Remove source'),
                            icon: Icons.delete_outline_rounded,
                            iconOnly: true,
                            onPressed: () => _remove(context, ref, source),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CatalogAction extends StatelessWidget {
  const _CatalogAction({
    required this.focusNode,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.iconOnly = false,
    super.key,
  });
  final FocusNode focusNode;
  final String label;
  final IconData icon;
  final Future<void> Function() onPressed;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: TvFocusable(
      focusNode: focusNode,
      focusScale: 1,
      borderRadius: BorderRadius.circular(10),
      onPressed: () => unawaited(onPressed()),
      child: Semantics(
        label: iconOnly ? label : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          width: iconOnly ? 48 : null,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: TetoBoxStyle.decoration(
            context.appPalette,
            cornerRadius: 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18),
              if (!iconOnly) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _MangaCredentialDraft {
  const _MangaCredentialDraft.save(this.credential) : clear = false;
  const _MangaCredentialDraft.clear() : credential = null, clear = true;

  final MangaSourceCredential? credential;
  final bool clear;
}

enum _MangaCredentialKind { none, basic, bearer, apiKey }

class _MangaCredentialDialog extends StatefulWidget {
  const _MangaCredentialDialog({required this.sourceName});

  final String sourceName;

  @override
  State<_MangaCredentialDialog> createState() => _MangaCredentialDialogState();
}

class _MangaCredentialDialogState extends State<_MangaCredentialDialog> {
  final _username = TextEditingController();
  final _secret = TextEditingController();
  final _header = TextEditingController(text: 'X-API-Key');
  _MangaCredentialKind _kind = _MangaCredentialKind.basic;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _secret.dispose();
    _header.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final credential = _credentialFromFields(
        kind: _kind,
        username: _username.text,
        secret: _secret.text,
        header: _header.text,
      );
      if (credential == null) {
        throw const FormatException('Choose a credential.');
      }
      Navigator.of(context).pop(_MangaCredentialDraft.save(credential));
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr("{value1} credentials", {'value1': widget.sourceName}),
    ),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                "Credentials are kept in protected device storage and are sent only to this source’s origin.",
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<_MangaCredentialKind>(
              initialValue: _kind,
              decoration: InputDecoration(
                labelText: context.tr("Authentication"),
              ),
              items: [
                DropdownMenuItem(
                  value: _MangaCredentialKind.basic,
                  child: Text(context.tr("Username and password")),
                ),
                DropdownMenuItem(
                  value: _MangaCredentialKind.bearer,
                  child: Text(context.tr("Bearer token")),
                ),
                DropdownMenuItem(
                  value: _MangaCredentialKind.apiKey,
                  child: Text(context.tr("API key header")),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _kind = value ?? _MangaCredentialKind.basic),
            ),
            if (_kind == _MangaCredentialKind.basic) ...[
              const SizedBox(height: 12),
              TvTextInput(
                controller: _username,
                labelText: context.tr("Username"),
              ),
            ],
            if (_kind == _MangaCredentialKind.apiKey) ...[
              const SizedBox(height: 12),
              TvTextInput(
                controller: _header,
                labelText: context.tr("Header name"),
              ),
            ],
            const SizedBox(height: 12),
            TvTextInput(
              controller: _secret,
              labelText: _kind == _MangaCredentialKind.basic
                  ? context.tr("Password")
                  : _kind == _MangaCredentialKind.bearer
                  ? context.tr("Token")
                  : context.tr("API key"),
              obscureText: true,
              autofocus: true,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 10),
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () =>
            Navigator.pop(context, const _MangaCredentialDraft.clear()),
        child: Text(context.tr("Remove saved credential")),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr("Cancel")),
      ),
      FilledButton(onPressed: _save, child: Text(context.tr("Save securely"))),
    ],
  );
}

MangaSourceCredential? _credentialFromFields({
  required _MangaCredentialKind kind,
  required String username,
  required String secret,
  required String header,
}) {
  final safeSecret = secret.trim();
  if (kind == _MangaCredentialKind.none) return null;
  if (safeSecret.isEmpty) throw const FormatException('Enter the credential.');
  return switch (kind) {
    _MangaCredentialKind.none => null,
    _MangaCredentialKind.basic =>
      username.trim().isEmpty
          ? throw const FormatException('Enter the username.')
          : MangaSourceCredential.basic(
              username: username.trim(),
              password: secret,
            ),
    _MangaCredentialKind.bearer => MangaSourceCredential.bearer(safeSecret),
    _MangaCredentialKind.apiKey =>
      header.trim().isEmpty
          ? throw const FormatException('Enter the API key header name.')
          : MangaSourceCredential.apiKey(
              headerName: header.trim(),
              value: safeSecret,
            ),
  };
}
