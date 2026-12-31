import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/widgets/teto_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared, scrollable phone/TV surface for local settings tools.
class LocalToolsScaffold extends StatelessWidget {
  const LocalToolsScaffold({
    required this.title,
    required this.icon,
    required this.children,
    this.onBack,
    this.onKeyEvent,
    this.backFocusNode,
    this.onBackDown,
    this.compact = false,
    super.key,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final VoidCallback? onBack;
  final FocusOnKeyEventCallback? onKeyEvent;
  final FocusNode? backFocusNode;
  final VoidCallback? onBackDown;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: onKeyEvent,
          child: FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: Padding(
              padding: context.responsiveScreenPadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TetoPageHeader(
                        title: title,
                        icon: icon,
                        backKey: const ValueKey('local-tools-back'),
                        backFocusNode: backFocusNode,
                        autofocusBack: true,
                        onBack: onBack ?? Navigator.of(context).pop,
                        onBackKeyEvent: (_, event) {
                          if (onBackDown != null &&
                              event.logicalKey ==
                                  LogicalKeyboardKey.arrowDown) {
                            if (event is KeyDownEvent) onBackDown!();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                      ),
                      SizedBox(
                        height: compact
                            ? TetoUiSpace.control
                            : TetoUiSpace.section,
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          key: const ValueKey('local-tools-scroll'),
                          padding: EdgeInsets.only(bottom: compact ? 8 : 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: children,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LocalToolPanel extends StatelessWidget {
  const LocalToolPanel({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: TetoBoxStyle.decoration(
      context.appPalette,
      color: context.appPalette.surface,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
