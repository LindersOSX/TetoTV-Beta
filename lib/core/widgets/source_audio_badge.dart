import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:flutter/material.dart';

String sourceAudioSupportLabel(SourceAudioSupport support) => switch (support) {
  SourceAudioSupport.sub => 'SUB',
  SourceAudioSupport.dub => 'DUB',
  SourceAudioSupport.both => 'SUB + DUB',
  SourceAudioSupport.notReported => 'Not reported',
};

String sourceAudioFilterLabel(SourceAudioFilter filter) => switch (filter) {
  SourceAudioFilter.all => 'All',
  SourceAudioFilter.sub => 'SUB',
  SourceAudioFilter.dub => 'DUB',
  SourceAudioFilter.both => 'SUB + DUB',
  SourceAudioFilter.notReported => 'Not reported',
};

class SourceAudioBadge extends StatelessWidget {
  const SourceAudioBadge({required this.support, super.key});
  final SourceAudioSupport support;
  @override
  Widget build(BuildContext context) {
    final known = support != SourceAudioSupport.notReported;
    return Tooltip(
      message: context.tr(
        known
            ? 'Reported audio support. Availability varies by title.'
            : 'This source does not declare SUB/DUB support. It may still work; check the available streams.',
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: context.appPalette.accent.withValues(alpha: known ? .13 : .04),
          border: Border.all(
            color:
                (known
                        ? context.appPalette.accent
                        : context.appPalette.mutedText)
                    .withValues(alpha: .3),
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          context.tr(sourceAudioSupportLabel(support)),
          style: TextStyle(
            fontSize: 10,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: known
                ? context.appPalette.accentBright
                : context.appPalette.mutedText,
          ),
        ),
      ),
    );
  }
}

Future<SourceAudioFilter?> chooseSourceAudioFilter(
  BuildContext context,
  SourceAudioFilter selected,
) => showTetoDialog<SourceAudioFilter>(
  context: context,
  builder: (context) => SimpleDialog(
    key: const ValueKey('source-audio-filter-dialog'),
    backgroundColor: context.appPalette.surface,
    title: Text(context.tr('Filter audio support')),
    children: [
      for (final filter in SourceAudioFilter.values)
        TextButton(
          key: ValueKey('source-audio-option-${filter.name}'),
          autofocus: selected == filter,
          onPressed: () => Navigator.pop(context, filter),
          child: Row(
            children: [
              Icon(
                selected == filter
                    ? Icons.check_circle_outline
                    : Icons.circle_outlined,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(context.tr(sourceAudioFilterLabel(filter)))),
            ],
          ),
        ),
      Padding(
        // Explain inclusive Sub/Dub filtering without adding card clutter.
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        child: Text(
          context.tr(
            'SUB and DUB filters also include sources that report both.',
          ),
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 12,
            height: 1.35,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
        child: Text(
          context.tr(
            'Some sources do not report audio support. Choose All to see every extension.',
          ),
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: 12,
            height: 1.35,
          ),
        ),
      ),
    ],
  ),
);
