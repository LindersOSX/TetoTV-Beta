import 'dart:io';

import 'package:anime_tv/features/player/application/player_caption_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const defaults = PlayerCaptionStyle(
    textSize: 34,
    textColor: 0xFFFFFFFF,
    backgroundColor: 0,
    outlineColor: 0xFF000000,
    outlineWidth: 2.5,
  );
  const custom = PlayerCaptionStyle(
    textSize: 12,
    textColor: 0xFFFFCC33,
    backgroundColor: 0x66112233,
    outlineColor: 0xFFCC3388,
    outlineWidth: 5,
  );

  test('untouched defaults preserve authored subtitle styles', () {
    expect(defaults.overridesSourceStyle, isFalse);
    expect(defaults.mpvProperties['sub-ass-override'], 'scale');
    expect(defaults.mpvProperties['sub-scale'], '1.0');
    expect(defaults.mpvProperties['sub-border-style'], 'outline-and-shadow');
    expect(defaults.media3Options['subtitleOverrideStyles'], isFalse);
  });

  test('both engines receive every custom studio appearance field', () {
    expect(custom.overridesSourceStyle, isTrue);
    expect(custom.mpvProperties, {
      'sub-font-size': '55',
      'sub-scale': '${12 / 34}',
      'sub-border-size': '5.0',
      'sub-border-color': '#FFCC3388',
      'sub-color': '#FFFFCC33',
      'sub-back-color': '#66112233',
      'sub-border-style': 'background-box',
      'sub-ass-override': 'force',
      'sub-align-y': 'bottom',
      'sub-margin-y': '34',
      'sub-pos': '100',
    });
    expect(custom.media3Options, {
      'subtitleSize': 12,
      'subtitleColor': 0xFFFFCC33,
      'subtitleOutlineColor': 0xFFCC3388,
      'subtitleOutlineWidth': 5,
      'subtitleBackground': 0x66112233,
      'subtitleBold': true,
      'subtitleOverrideStyles': true,
      'subtitlePosition': 100,
      'subtitleOverridePosition': false,
      'subtitleVerticalAnchor': 'bottom',
    });
  });

  test('transparent background and zero outline remain supported', () {
    const style = PlayerCaptionStyle(
      textSize: 20,
      textColor: 0xFF112233,
      backgroundColor: 0x00112233,
      outlineColor: 0x00445566,
      outlineWidth: 0,
    );
    expect(style.mpvProperties['sub-border-style'], 'outline-and-shadow');
    expect(style.mpvProperties['sub-border-size'], '0.0');
    expect(style.mpvProperties['sub-back-color'], '#00112233');
    expect(style.media3Options['subtitleOutlineWidth'], 0);
  });

  test('native numeric ranges match the studio 12 to 60 and 0 to 8', () {
    for (final entry in [(-10.0, -1.0, 12, 0), (99.0, 99.0, 60, 8)]) {
      final style = PlayerCaptionStyle(
        textSize: entry.$1,
        textColor: 0xFFFFFFFF,
        backgroundColor: 0,
        outlineColor: 0xFF000000,
        outlineWidth: entry.$2,
      );
      expect(style.media3Options['subtitleSize'], entry.$3);
      expect(style.media3Options['subtitleOutlineWidth'], entry.$4);
      expect(double.parse(style.mpvProperties['sub-scale']!), entry.$3 / 34);
    }
  });

  test('initial open and live tuning share the caption style contract', () {
    final source = File(
      'lib/features/player/presentation/tv_player_screen.dart',
    ).readAsStringSync();
    final initial = source.substring(
      source.indexOf('Future<void> _configureNativePlayback()'),
      source.indexOf('Future<void> _configureNativeAudioPreference('),
    );
    final live = source.substring(
      source.indexOf('Future<void> _applyPlayerTuning()'),
      source.indexOf('Future<void> _applySubtitle({'),
    );
    expect(initial, contains('..._captionStyle.mpvProperties'));
    expect(live, contains('..._captionStyle.mpvProperties'));
    expect(live, contains('..._captionStyle.media3Options'));
    expect(
      source.contains('effectiveCaptionSettings(next, _seriesPreferences)'),
      isTrue,
    );
    expect(
      source,
      isNot(contains('_subtitleSize = _seriesPreferences.subtitleSize')),
    );
    expect(source, contains('selectedId == PlayerCaptionMenuAction.studio'));
    expect(
      source,
      contains(
        'final engine = _usesMedia3 ? PreferredPlayer.media3 : PreferredPlayer.mpv',
      ),
    );
    expect(source, contains('playerOverride: engine'));
  });
}
