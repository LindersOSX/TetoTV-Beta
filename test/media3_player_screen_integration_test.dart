import 'dart:io';

import 'package:anime_tv/features/player/presentation/tv_player_screen.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/player/presentation/tv_player_screen.dart',
  ).readAsStringSync();

  String method(String start, String end) {
    final startIndex = source.indexOf(start);
    expect(startIndex, greaterThanOrEqualTo(0), reason: start);
    final endIndex = source.indexOf(end, startIndex + start.length);
    expect(endIndex, greaterThan(startIndex), reason: end);
    return source.substring(startIndex, endIndex);
  }

  test(
    'player dispose saves a checkpoint without accessing a disposed ref',
    () {
      final checkpoint = method(
        'Future<void> _persistPlayback(',
        'Future<void> _updateMediaSession(',
      );
      expect(checkpoint, contains('_checkpointTitlePreference'));
      expect(checkpoint, isNot(contains('ref.read(')));
      expect(checkpoint, contains('refreshProviders &&'));
      final dispose = source.substring(source.lastIndexOf('void dispose() {'));
      expect(dispose, contains('refreshProviders: false'));
    },
  );

  test(
    'Media3 early codec errors are retained by current-open verification',
    () {
      final errorListener = method(
        '_errorSubscription = _player.stream.error.listen(',
        '_completedSubscription =',
      );
      expect(errorListener.contains('_media3OpenError = message'), isTrue);
      final open = method(
        'Future<int?> _openCurrentMedia(',
        'Future<void> _confirmMpvStartupPlay(',
      );
      expect(open.contains('_media3OpenError = null'), isTrue);
      expect(open.contains('_throwIfMedia3OpenFailed(revision)'), isTrue);
      expect(open.contains('revision == _mediaOpenRevision'), isTrue);
      final verification = method(
        'Future<bool> _openMedia(',
        'Future<void> _trackPlayerMutation(',
      );
      expect(
        verification.contains('_throwIfMedia3OpenFailed(readinessRevision)'),
        isTrue,
      );
      expect(
        verification.contains('_throwIfMedia3OpenFailed(mediaRevision)'),
        isTrue,
      );
      expect(verification.contains('if (propagateFailure) rethrow'), isTrue);
    },
  );

  test('Media3 preference activates only on Android', () {
    for (final platform in TargetPlatform.values) {
      for (final preference in PreferredPlayer.values) {
        expect(
          useBuiltInMedia3(
            preference: preference,
            platform: platform,
            isWeb: false,
          ),
          platform == TargetPlatform.android &&
              preference == PreferredPlayer.media3,
        );
        expect(
          useBuiltInMedia3(
            preference: preference,
            platform: platform,
            isWeb: true,
          ),
          isFalse,
        );
      }
    }
  });

  test(
    'Media3 injects the common player contract without initializing MPV',
    () {
      expect(source, contains('platformPlayer: _media3Player'));
      expect(
        RegExp(
          r'if \(!_usesMedia3\) \{\s*_controller = VideoController\(',
        ).hasMatch(source),
        isTrue,
      );
      expect(source, contains('Media3VideoSurface('));
      expect(source, contains('VideoController? _controller'));
      expect(source, contains('TetoPlayerChrome('));
      expect(source, isNot(contains('NativeMedia3PlayerScreen(')));
    },
  );

  test(
    'engine identity reaches watch party, metrics, health, teardown diagnostics and HUD',
    () {
      expect(source, contains("_usesMedia3 ? 'media3' : 'mpv'"));
      expect(source, contains("_usesMedia3 ? 'Media3 (Built in)' : 'MPV'"));
      expect(RegExp(r'engine: _engineKey').allMatches(source).length, 4);
      expect(source, contains('engineKey: _engineKey'));
      expect(source, contains('recordPlayerSuccess(device.key, _engineKey)'));
      expect(source, contains('recordPlayerFailure(device.key, _engineKey)'));
      final metrics = method(
        'Future<String?> _readPlaybackPerformanceProperty',
        'Future<void> _seekWithPerformanceDiagnostics',
      );
      expect(metrics, contains('return media3.readProperty(property)'));
    },
  );

  test('Media3 surface preference has a device compatibility override', () {
    expect(source, contains('late bool _media3SurfaceViewEnabled;'));
    expect(
      RegExp(
        r'_media3SurfaceViewEnabled\s*=\s*_usesMedia3 &&\s*ref.read\(settingsPreferencesProvider\).media3SurfaceViewEnabled',
      ).hasMatch(source),
      isTrue,
    );
    expect(source, contains('useSurfaceView: _media3SurfaceViewEnabled'));
    expect(
      media3SurfaceViewForDevice(
        requested: true,
        manufacturer: 'Amazon',
        model: 'AFTKRT',
      ),
      isFalse,
    );
    expect(
      media3SurfaceViewForDevice(
        requested: true,
        manufacturer: 'Amazon',
        model: 'AFTMM',
      ),
      isTrue,
    );
    expect(
      media3SurfaceViewForDevice(
        requested: false,
        manufacturer: 'Amazon',
        model: 'AFTKRT',
      ),
      isFalse,
    );
    final surface = File(
      'lib/features/player/presentation/media3_video_surface.dart',
    ).readAsStringSync();
    expect(surface, contains('this.useSurfaceView = false'));
    expect(surface, contains('if (!widget.useSurfaceView)'));
    expect(surface, contains('return AndroidView('));
    expect(surface, contains('return PlatformViewLink('));
    expect(surface, contains('PlatformViewsService.initExpensiveAndroidView('));
    expect(surface, contains("widget.useSurfaceView ? 'surface' : 'texture'"));
  });

  test('both engines scrub without picture previews or frame extraction', () {
    expect(source, isNot(contains('_captureTrickplay')));
    expect(source, isNot(contains('_media3Player?.seekPreview(target)')));
    expect(source, isNot(contains('_seekPreview case')));
    // Final seek commits still use the normal queue and diagnostics.
    expect(source, contains('onSeek: _seekTo'));
    expect(source, contains('await _seekWithPerformanceDiagnostics(target)'));
  });

  test(
    'MPV performance recovery and surface internals do not run on Media3',
    () {
      final watchdog = method(
        'void _startPerformanceWatchdog()',
        'Future<String?> _optionalNativeProperty',
      );
      expect(watchdog, contains('if (_usesMedia3) return'));
      final detach = method(
        'Future<void> _detachAndroidVideoOutputBeforeRelease()',
        'Future<bool> _prepareForEngineHandoff',
      );
      expect(detach, contains('if (controller == null) return'));
      expect(detach, contains('controller.platform.future'));
    },
  );

  test(
    'Media3 uses the same caption preferences and registers all sidecars',
    () {
      final options = method(
        'Future<void> _applyMedia3Options()',
        'Future<void> _applySubtitle(',
      );
      expect(options, contains("'audioLanguage':"));
      expect(options, contains('..._captionStyle.media3Options'));
      // Position now travels with the shared studio style. A later legacy
      // value must not shadow the preset/manual position in this map.
      expect(options, isNot(contains("'subtitlePosition':")));
      final style = File(
        'lib/features/player/application/player_caption_style.dart',
      ).readAsStringSync();
      for (final key in [
        'subtitlePosition',
        'subtitleOverridePosition',
        'subtitleVerticalAnchor',
      ]) {
        expect(style, contains("'$key':"));
      }
      expect(
        source,
        contains('previous.captionPosition != next.captionPosition'),
      );
      expect(source, contains('platform.addSubtitleTrack('));
      expect(source, contains('select: false'));
      expect(source, contains('_selectPreferredTracks(_player.state.tracks)'));
    },
  );

  test('saved sync offsets reach the Media3 renderers with bounded values', () {
    final options = method(
      'Future<void> _applyMedia3Options()',
      'Future<void> _applySubtitle(',
    );
    expect(
      options,
      contains("'subtitleDelayMs': _subtitleDelayMs.clamp(-5000, 5000)"),
    );
    expect(
      options,
      contains("'audioDelayMs': _audioDelayMs.clamp(-5000, 5000)"),
    );
    expect(
      source,
      contains(
        'Audio timing adjustments use decoded audio instead of passthrough.',
      ),
    );
  });
}
