import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/widgets/teto_page_header.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final _scrollController = ScrollController();
  final _backFocusNode = FocusNode(debugLabel: 'privacy.back');
  late Future<String> _policy = rootBundle
      .loadString('docs/PRIVACY.md')
      .then(_plainTextPolicy);

  @override
  void dispose() {
    _scrollController.dispose();
    _backFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.pageDown => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.pageUp => -1,
      _ => 0,
    };
    if (direction == 0 || !_scrollController.hasClients) {
      return KeyEventResult.ignored;
    }
    final position = _scrollController.position;
    final destination = (position.pixels + direction * 240).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _scrollController.animateTo(
      destination.toDouble(),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        minimum: context.responsiveScreenPadding,
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: _handleKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TetoPageHeader(
                title: 'Privacy & data',
                backFocusNode: _backFocusNode,
                autofocusBack: true,
                onBack: Navigator.of(context).pop,
              ),
              const SizedBox(height: TetoUiSpace.section),
              Expanded(
                child: FutureBuilder<String>(
                  future: _policy,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const TetoBrowseLoading(
                        title: 'Loading privacy information',
                      );
                    }
                    if (snapshot.hasError) {
                      return TetoBrowseError(
                        title: 'The privacy disclosure could not be loaded.',
                        message:
                            'This document is bundled with TetoTV. Retry, or go back.',
                        onRetry: () => setState(
                          () => _policy = rootBundle
                              .loadString('docs/PRIVACY.md')
                              .then(_plainTextPolicy),
                        ),
                        autofocus: false,
                      );
                    }
                    return Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.only(right: 20, bottom: 32),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: SelectableText(
                            snapshot.data!,
                            style: TextStyle(
                              color: palette.primaryText.withValues(alpha: .86),
                              fontSize: 15,
                              height: 1.55,
                            ),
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
}

String _plainTextPolicy(String markdown) {
  return markdown
      .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
      .replaceAll(RegExp(r'^-\s+', multiLine: true), '• ')
      .replaceAllMapped(RegExp(r'<(https://[^>]+)>'), (match) => match[1]!)
      .replaceAll('**', '')
      .trim();
}
