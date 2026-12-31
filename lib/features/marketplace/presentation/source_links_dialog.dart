import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SourceLinksInput {
  const SourceLinksInput(this.text, this.kind);
  final String text;
  final AniyomiMediaKind kind;
}

Future<SourceLinksInput?> showSourceLinksDialog(
  BuildContext context, {
  required String title,
  required String instructions,
  required String inputLabel,
  required String keyboardTitle,
  String? hint,
  String actionLabel = 'ADD ALL',
  bool chooseAniyomiKind = false,
  bool mangaEnabled = false,
}) => showTetoDialog<SourceLinksInput>(
  context: context,
  builder: (_) => _SourceLinksDialog(
    title: title,
    instructions: instructions,
    inputLabel: inputLabel,
    keyboardTitle: keyboardTitle,
    hint: hint,
    actionLabel: actionLabel,
    chooseAniyomiKind: chooseAniyomiKind,
    mangaEnabled: mangaEnabled,
  ),
);

class _SourceLinksDialog extends StatefulWidget {
  const _SourceLinksDialog({
    required this.title,
    required this.instructions,
    required this.inputLabel,
    required this.keyboardTitle,
    required this.hint,
    required this.actionLabel,
    required this.chooseAniyomiKind,
    required this.mangaEnabled,
  });
  final String title;
  final String instructions;
  final String inputLabel;
  final String keyboardTitle;
  final String? hint;
  final String actionLabel;
  final bool chooseAniyomiKind;
  final bool mangaEnabled;
  @override
  State<_SourceLinksDialog> createState() => _SourceLinksDialogState();
}

class _SourceLinksDialogState extends State<_SourceLinksDialog> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode(debugLabel: 'source-links.input');
  final _pasteFocus = FocusNode(debugLabel: 'source-links.paste');
  final _cancelFocus = FocusNode(debugLabel: 'source-links.cancel');
  final _addFocus = FocusNode(debugLabel: 'source-links.add');
  final _animeFocus = FocusNode(debugLabel: 'source-links.web-streams');
  final _mangaFocus = FocusNode(debugLabel: 'source-links.manga');
  AniyomiMediaKind _kind = AniyomiMediaKind.anime;

  @override
  void dispose() {
    _input.dispose();
    for (final node in [
      _inputFocus,
      _pasteFocus,
      _cancelFocus,
      _addFocus,
      _animeFocus,
      _mangaFocus,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _navigate(FocusNode _, KeyEvent event) {
    // A nested keyboard owns its own arrow keys, never this dialog's graph.
    if (!(ModalRoute.isCurrentOf(context) ?? true) ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final actions = [_pasteFocus, _cancelFocus, _addFocus];
    final actionIndex = actions.indexWhere((node) => node.hasFocus);
    if (actionIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowUp) {
        _inputFocus.requestFocus();
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        actions[(actionIndex - 1).clamp(0, 2)].requestFocus();
      } else if (key == LogicalKeyboardKey.arrowRight) {
        actions[(actionIndex + 1).clamp(0, 2)].requestFocus();
      } else if (key != LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (_animeFocus.hasFocus || _mangaFocus.hasFocus) {
      if (key == LogicalKeyboardKey.arrowDown) {
        _inputFocus.requestFocus();
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        _animeFocus.requestFocus();
      } else if (key == LogicalKeyboardKey.arrowRight) {
        (widget.mangaEnabled ? _mangaFocus : _animeFocus).requestFocus();
      } else if (key != LogicalKeyboardKey.arrowUp) {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    _input.text = data!.text!;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onKeyEvent: _navigate,
    child: AlertDialog(
      backgroundColor: TetoBoxStyle.fill(context.appPalette),
      shape: TetoBoxStyle.shape(context.appPalette),
      title: Text(context.tr(widget.title)),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(widget.instructions)),
              if (widget.chooseAniyomiKind) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final kind in [
                      AniyomiMediaKind.anime,
                      if (widget.mangaEnabled) AniyomiMediaKind.manga,
                    ])
                      Semantics(
                        selected: _kind == kind,
                        child: TvFocusable(
                          focusNode: kind == AniyomiMediaKind.anime
                              ? _animeFocus
                              : _mangaFocus,
                          focusScale: 1,
                          onPressed: () => setState(() => _kind = kind),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: TetoBoxStyle.decoration(
                              context.appPalette,
                              color: _kind == kind
                                  ? context.appPalette.accent.withValues(
                                      alpha: .18,
                                    )
                                  : null,
                            ),
                            child: Text(
                              context.tr(
                                kind == AniyomiMediaKind.anime
                                    ? 'Web Streams'
                                    : 'Manga',
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('Anime and manga use different repository URLs.'),
                  style: TextStyle(
                    fontSize: 12,
                    color: context.appPalette.mutedText,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TvTextInput(
                controller: _input,
                focusNode: _inputFocus,
                autofocus: true,
                labelText: context.tr(widget.inputLabel),
                hintText: widget.hint,
                keyboardTitle: context.tr(widget.keyboardTitle),
                onExitDown: _pasteFocus.requestFocus,
                onExitUp: widget.chooseAniyomiKind
                    ? () =>
                          (_kind == AniyomiMediaKind.manga
                                  ? _mangaFocus
                                  : _animeFocus)
                              .requestFocus()
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          focusNode: _pasteFocus,
          onPressed: _paste,
          icon: const Icon(Icons.content_paste_rounded),
          label: Text(context.tr('PASTE LINKS')),
        ),
        TextButton(
          focusNode: _cancelFocus,
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('CANCEL')),
        ),
        FilledButton(
          focusNode: _addFocus,
          onPressed: () =>
              Navigator.pop(context, SourceLinksInput(_input.text, _kind)),
          child: Text(context.tr(widget.actionLabel)),
        ),
      ],
    ),
  );
}
