import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'package:anime_tv/core/preferences/caption_language.dart';
import 'package:anime_tv/core/preferences/caption_track_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/player/presentation/player_presentation_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

const playerControlsIdleTimeout = Duration(seconds: 5);
const playerControlsDoubleDownWindow = Duration(milliseconds: 450);
const playerHiddenHudSeekInitialDelay = Duration(milliseconds: 400);
const playerHiddenHudSeekRepeatInterval = Duration(milliseconds: 200);

/// Previous Episode is only meaningful after the first positive episode.
/// Keeping this rule engine-independent prevents episode 1 from exposing a
/// transport action that can never resolve to media.
bool playerPreviousEpisodeAvailable(int? episode) =>
    episode != null && episode > 1;

typedef HiddenPlayerSeekCallback =
    void Function(LogicalKeyboardKey key, {required bool repeated});

/// Turns a held Left/Right D-pad press into a bounded stream of seek requests
/// while the player HUD is hidden.
///
/// Android TV devices do not agree on their native key-repeat cadence, so the
/// initial key-down owns the immediate seek and this controller supplies a
/// stable repeat rate until the matching key-up arrives. Native repeat events
/// are consumed instead of triggering extra seeks, which also keeps decoder
/// and trick-play screenshot work from multiplying on noisy remotes.
class HiddenPlayerDpadSeekRepeater {
  HiddenPlayerDpadSeekRepeater({
    this.initialDelay = playerHiddenHudSeekInitialDelay,
    this.repeatInterval = playerHiddenHudSeekRepeatInterval,
  });

  final Duration initialDelay;
  final Duration repeatInterval;

  LogicalKeyboardKey? _heldKey;
  Timer? _delayTimer;
  Timer? _repeatTimer;

  bool get active => _heldKey != null;

  bool handleKeyEvent({
    required KeyEvent event,
    required bool controlsVisible,
    required bool enabled,
    required HiddenPlayerSeekCallback onSeek,
    VoidCallback? onBlocked,
  }) {
    final key = event.logicalKey;
    final isSeekKey =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;

    if (event is KeyUpEvent) {
      if (_heldKey != key) return false;
      cancel();
      return true;
    }
    if (!isSeekKey) return false;
    if (controlsVisible) {
      cancel();
      return false;
    }
    if (event is KeyRepeatEvent) {
      // The timer below provides a predictable cadence on every remote.
      return true;
    }
    if (event is! KeyDownEvent) return false;
    if (_heldKey == key) return true;

    cancel();
    _heldKey = key;
    if (!enabled) {
      onBlocked?.call();
      return true;
    }

    onSeek(key, repeated: false);
    _delayTimer = Timer(initialDelay, () {
      if (_heldKey != key) return;
      onSeek(key, repeated: true);
      _repeatTimer = Timer.periodic(repeatInterval, (_) {
        if (_heldKey != key) return;
        onSeek(key, repeated: true);
      });
    });
    return true;
  }

  void cancel() {
    _delayTimer?.cancel();
    _repeatTimer?.cancel();
    _delayTimer = null;
    _repeatTimer = null;
    _heldKey = null;
  }

  void dispose() => cancel();
}

/// Keeps a held D-pad Down press from reopening player controls immediately
/// after its initial key-down dismissed them.
///
/// Android TV remotes emit [KeyRepeatEvent]s while a button remains held. The
/// dismiss action moves focus back to the player surface, so without consuming
/// the repeats the surface interprets the same physical press as a request to
/// show the controls again.
bool consumeHiddenPlayerHudDownRepeat({
  required LogicalKeyboardKey key,
  required bool isRepeat,
  required bool controlsVisible,
}) {
  return isRepeat && !controlsVisible && key == LogicalKeyboardKey.arrowDown;
}

/// A newly available Skip Intro/Outro action may take focus once when playback
/// itself owns focus, or when the viewer is already navigating the transport
/// HUD. Modal routes and unrelated controls remain authoritative.
bool shouldAutoFocusSkipAction({
  required bool controlsVisible,
  required bool transportFocused,
  required bool playerRouteIsCurrent,
  bool handoffInProgress = false,
}) =>
    playerRouteIsCurrent &&
    !handoffInProgress &&
    (!controlsVisible || transportFocused);

class PlayerSkipAutoFocusGate {
  final Set<String> _claimedSegments = {};

  bool claim(String segmentKey) => _claimedSegments.add(segmentKey);

  void reset() => _claimedSegments.clear();
}

enum PlayerSkipDismissFocusTarget {
  none,
  playerRoot,
  playControl,
  watchPartyControl,
}

/// Chooses a stable focus target after the temporary Skip Intro/Outro action
/// leaves the tree. Focus should only move when that disappearing action owned
/// it; otherwise the viewer's current HUD selection remains authoritative.
PlayerSkipDismissFocusTarget playerSkipDismissFocusTarget({
  required bool skipHadFocus,
  required bool skipStillAvailable,
  required bool controlsVisible,
  required bool guestControlsLocked,
}) {
  if (!skipHadFocus || skipStillAvailable) {
    return PlayerSkipDismissFocusTarget.none;
  }
  if (!controlsVisible) return PlayerSkipDismissFocusTarget.playerRoot;
  return guestControlsLocked
      ? PlayerSkipDismissFocusTarget.watchPartyControl
      : PlayerSkipDismissFocusTarget.playControl;
}

Duration playerSeekTarget({
  required Duration position,
  required Duration offset,
  required Duration duration,
}) {
  final candidate = position + offset;
  if (candidate < Duration.zero) return Duration.zero;
  if (duration > Duration.zero && candidate > duration) return duration;
  return candidate;
}

/// Clamps an absolute scrub target without seeking to MPV's exact end time.
///
/// Some network demuxers report an exact-duration seek as end-of-file. That can
/// turn a thumb dragged to the right edge into a completed episode instead of a
/// seek. Leave one second for normal playback to finish while preserving
/// unbounded targets until the stream has published a duration.
Duration playerScrubTarget({
  required Duration target,
  required Duration duration,
}) {
  if (target <= Duration.zero) return Duration.zero;
  if (duration <= Duration.zero) return target;
  const endGuard = Duration(seconds: 1);
  final maximum = duration > endGuard ? duration - endGuard : Duration.zero;
  return target > maximum ? maximum : target;
}

/// Places the trick-play frame above the seek thumb instead of fixing it to
/// the center of the video. The calculation mirrors the responsive player
/// chrome insets while keeping the preview inside the visible safe area.
double playerSeekPreviewLeft({
  required double viewportWidth,
  required Duration position,
  required Duration duration,
  double previewWidth = 210,
}) {
  const edgeInset = 12.0;
  if (viewportWidth <= previewWidth + (edgeInset * 2)) return edgeInset;

  final compact = viewportWidth < 720;
  final outerInset = compact ? 12.0 : 28.0;
  final cardPadding = compact ? 12.0 : 18.0;
  final availableChromeWidth = (viewportWidth - (outerInset * 2)).clamp(
    0.0,
    1280.0,
  );
  final chromeLeft = (viewportWidth - availableChromeWidth) / 2;
  final trackLeft = chromeLeft + cardPadding + 20;
  final trackRight = chromeLeft + availableChromeWidth - cardPadding - 20;
  final ratio = duration > Duration.zero
      ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
      : .5;
  final desiredLeft =
      trackLeft + ((trackRight - trackLeft) * ratio) - (previewWidth / 2);
  return desiredLeft.clamp(edgeInset, viewportWidth - previewWidth - edgeInset);
}

/// Keeps the scene preview above the shared player chrome instead of covering
/// its transport controls or progress bar.
double playerSeekPreviewBottom({
  required double viewportWidth,
  required double viewportHeight,
}) {
  final compact =
      viewportWidth < 720 || (viewportHeight < 480 && viewportWidth < 800);
  return compact ? 162 : 210;
}

/// Keeps a skip-segment seek away from the exact end-of-file boundary.
///
/// Several TV decoders emit their terminal callback synchronously when asked
/// to seek to the precise duration.  The skip button would then continue its
/// own callback while completion was already tearing down the player.  Landing
/// one second before EOF lets the ordinary playback-completion path own that
/// transition without making outro skipping perceptibly slower.
Duration safeSkipSegmentTarget({
  required Duration requested,
  required Duration duration,
  Duration endGuard = const Duration(seconds: 1),
}) {
  if (requested <= Duration.zero) return Duration.zero;
  if (duration <= Duration.zero) return requested;
  final lastSafePosition = duration > endGuard
      ? duration - endGuard
      : Duration.zero;
  if (requested >= lastSafePosition) return lastSafePosition;
  return requested;
}

bool skipSegmentReachesPlaybackEnd({
  required Duration requestedEnd,
  required Duration duration,
  Duration endGuard = const Duration(seconds: 1),
}) => duration > Duration.zero && requestedEnd >= duration - endGuard;

/// Serializes native decoder release. Native TV players can throw while a
/// decoder is already failing; callers must never treat that failure as
/// permission to start another engine or pop the route while the old surface
/// may still be owned. Whether a later attempt is safe is engine-specific.
class PlayerReleaseCoordinator {
  PlayerReleaseCoordinator({this.waitTimeout});

  /// Bounds the caller's wait, never the native ownership operation. A timed
  /// out release remains joined on retry until its real result arrives.
  final Duration? waitTimeout;
  Future<bool>? _activeRelease;
  bool _released = false;
  Object? _lastFailure;
  StackTrace? _lastFailureStackTrace;
  int _attemptCount = 0;

  bool get released => _released;
  Object? get lastFailure => _lastFailure;
  StackTrace? get lastFailureStackTrace => _lastFailureStackTrace;
  int get attemptCount => _attemptCount;

  Future<bool> release(Future<void> Function() releaseAction) {
    if (_released) return Future<bool>.value(true);
    final active = _activeRelease;
    if (active != null) return _waitForRelease(active);
    final operation = _runRelease(releaseAction);
    _activeRelease = operation;
    return _waitForRelease(operation);
  }

  Future<bool> _waitForRelease(Future<bool> operation) {
    final timeout = waitTimeout;
    if (timeout == null) return operation;
    return operation.timeout(
      timeout,
      onTimeout: () {
        _lastFailure = TimeoutException(
          'Native player release is still pending.',
        );
        _lastFailureStackTrace = StackTrace.current;
        return false;
      },
    );
  }

  Future<bool> _runRelease(Future<void> Function() releaseAction) async {
    _attemptCount++;
    try {
      // A synchronous native failure must also finish asynchronously, after
      // release() has assigned ownership of this attempt. Otherwise a failed
      // Future could remain installed forever and every retry would rejoin it.
      await Future<void>.sync(releaseAction);
      _released = true;
      _lastFailure = null;
      _lastFailureStackTrace = null;
      return true;
    } catch (error, stackTrace) {
      _lastFailure = error;
      _lastFailureStackTrace = stackTrace;
      return false;
    } finally {
      _activeRelease = null;
    }
  }
}

/// Keeps a failed close actionable on TV without permitting unsafe route exit.
class PlayerReleaseRecoveryPanel extends StatelessWidget {
  const PlayerReleaseRecoveryPanel({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  // A fresh scope lets Retry take focus after the already-focused closing
  // screen changes to recovery. Autofocus in the old scope alone is ignored.
  Widget build(BuildContext context) => FocusScope(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.tr(
                  'Could not release the player safely. Press Exit to retry.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              TvFocusable(
                key: const ValueKey('player-close-retry'),
                autofocus: true,
                animateFocus: false,
                onPressed: onRetry,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  decoration: TetoBoxStyle.decoration(context.appPalette),
                  child: Text(context.tr('Retry')),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

KeyEventResult handlePlayerReleaseRecoveryKey(
  KeyEvent event, {
  required VoidCallback onRetry,
}) {
  final key = event.logicalKey;
  if (key == LogicalKeyboardKey.goBack ||
      key == LogicalKeyboardKey.browserBack ||
      key == LogicalKeyboardKey.escape) {
    if (event is KeyUpEvent) onRetry();
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight ||
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.gameButtonA) {
    return KeyEventResult.ignored;
  }
  // Let the focused retry button's activation shortcuts handle Select.
  // Never forward transport
  // commands to an engine whose teardown is pending or has failed.
  return KeyEventResult.handled;
}

/// Closed diagnostic code for a failed player teardown. Raw native exception
/// messages can contain media paths or provider URLs, so lifecycle reporting
/// must classify the failure without copying those messages.
String playerReleaseFailureCode(Object? error) {
  if (error is PlatformException) {
    final code = error.code.trim().toLowerCase();
    final details = error.details;
    if (code == 'media3_command_failed' && details is Map) {
      final kind = details['exceptionKind'];
      if (const {
        'network_on_main_thread',
        'concurrent_modification',
        'security',
        'illegal_state',
      }.contains(kind)) {
        return 'media3_$kind';
      }
    }
    return const {
          'media3_release_pending',
          'media3_closed',
          'media3_command_failed',
          'media3_invalid_argument',
          'media3_unsupported',
        }.contains(code)
        ? code
        : 'platform_error';
  }
  if (error is TimeoutException) return 'timeout';
  if (error is StateError) return 'state_error';
  if (error is AssertionError) return 'assertion_error';
  return 'unknown_error';
}

class PlayerReleaseDiagnosticFailure implements Exception {
  const PlayerReleaseDiagnosticFailure({
    required this.engine,
    required this.reasonCode,
  });

  final String engine;
  final String reasonCode;

  @override
  String toString() =>
      'Player release failed (engine=$engine, reason=$reasonCode).';
}

/// Detects an intentional double press of D-pad Down without treating a held
/// button (which produces key-repeat events) as two presses.
class PlayerDoubleDownDetector {
  PlayerDoubleDownDetector({this.window = playerControlsDoubleDownWindow});

  final Duration window;
  DateTime? _lastDownAt;

  bool register(LogicalKeyboardKey key, {DateTime? at}) {
    if (key != LogicalKeyboardKey.arrowDown) {
      _lastDownAt = null;
      return false;
    }
    final now = at ?? DateTime.now();
    final previous = _lastDownAt;
    _lastDownAt = now;
    if (previous == null || now.difference(previous) > window) return false;
    _lastDownAt = null;
    return true;
  }

  void reset() => _lastDownAt = null;
}

String canonicalPlayerLanguage(String? value) {
  final normalized = (value ?? '').trim().toLowerCase().replaceAll('_', '-');
  if (normalized.isEmpty ||
      const {
        'und',
        'zxx',
        'mul',
        'unknown',
        'undetermined',
      }.contains(normalized)) {
    return '';
  }
  if (RegExp(
    r'(^|[^a-z])(english|eng|en(?:-[a-z]{2})?|dub(?:bed)?)([^a-z]|$)',
  ).hasMatch(normalized)) {
    return 'eng';
  }
  return canonicalCaptionLanguageCode(normalized);
}

/// Resolves the language a player actually exposed for a track.
///
/// Containers commonly put `und`, `zxx`, or `mul` in the ISO language field
/// while keeping the useful value in a label such as "English Dub". Treat
/// those placeholders as absent so an episode transition can retain the
/// viewer's real Dub/Sub choice.
String canonicalPlayerTrackLanguage({String? language, String? title}) {
  final fromLanguage = canonicalPlayerLanguage(language);
  if (fromLanguage.isNotEmpty) return fromLanguage;
  return canonicalPlayerLanguage(title);
}

/// Whether persisted per-series audio intent changed enough to invalidate a
/// prepared next episode. The explicit flag matters even when the canonical
/// language matches the global default.
bool playerAudioIntentChanged({
  required String previousLanguage,
  required bool previousPreferenceSet,
  required String nextLanguage,
  required bool nextPreferenceSet,
}) =>
    previousPreferenceSet != nextPreferenceSet ||
    canonicalPlayerLanguage(previousLanguage) !=
        canonicalPlayerLanguage(nextLanguage);

/// Chooses which observed audio language may be persisted for a series.
///
/// Automatic/default/fallback tracks are observations, not user intent. Once
/// a viewer explicitly picks Dub or Sub for a series, only another manual
/// selection may replace it.
String persistedPlayerAudioLanguage({
  required String storedLanguage,
  required bool audioPreferenceSet,
  String? observedLanguage,
  String? observedTitle,
  bool manualSelection = false,
}) {
  if (audioPreferenceSet && !manualSelection) return storedLanguage;
  final observed = canonicalPlayerTrackLanguage(
    language: observedLanguage,
    title: observedTitle,
  );
  return observed.isEmpty ? storedLanguage : observed;
}

bool playerTrackMatchesLanguage({
  String? language,
  String? title,
  required String preferredLanguage,
}) {
  final wanted = canonicalPlayerLanguage(preferredLanguage);
  if (wanted.isEmpty) return false;
  if (canonicalPlayerLanguage(language) == wanted) return true;
  if (canonicalPlayerLanguage(title) == wanted) return true;
  final rawTitle = (title ?? '').toLowerCase();
  return rawTitle.contains(preferredLanguage.toLowerCase());
}

int playerTrackLanguageScore({
  String? language,
  String? title,
  required String preferredLanguage,
  bool isDefault = false,
  bool subtitle = false,
  CaptionTrackPreference captionPreference = CaptionTrackPreference.automatic,
}) {
  if (!playerTrackMatchesLanguage(
    language: language,
    title: title,
    preferredLanguage: preferredLanguage,
  )) {
    return 0;
  }
  final label = (title ?? '').toLowerCase();
  var score = 100;
  if (isDefault) score += 8;
  if (label.contains('commentary') || label.contains('descriptive')) {
    score -= 120;
  }
  if (subtitle &&
      (label.contains('signs') ||
          label.contains('songs') ||
          label.contains('forced'))) {
    score -= 25;
  }
  if (subtitle &&
      score > 0 &&
      captionPreference != CaptionTrackPreference.automatic &&
      captionTrackPreferenceForTitle(title) == captionPreference) {
    score += 50;
  }
  return score;
}

class PlayerTrackOption<T> {
  const PlayerTrackOption({
    required this.value,
    required this.label,
    this.detail,
    this.icon,
  });

  final T value;
  final String label;
  final String? detail;
  final IconData? icon;
}

Future<T?> showPlayerTrackPicker<T>({
  required BuildContext context,
  required String title,
  required IconData icon,
  required List<PlayerTrackOption<T>> options,
  required T selectedValue,
  String? description,
}) {
  final palette = context.appPalette;
  return showTetoDialog<T>(
    context: context,
    barrierColor: PlatformCapabilities.windows
        ? const Color(0x33000000)
        : palette == AppThemePalette.defaults
        ? const Color(0x99000000)
        : palette.background.withValues(alpha: .60),
    builder: (context) => PlayerTrackPicker<T>(
      title: title,
      icon: icon,
      options: options,
      selectedValue: selectedValue,
      description: description,
    ),
  );
}

const playerPlaybackSpeedValues = <double>[.5, .75, 1, 1.25, 1.5, 1.75, 2];

String playerPlaybackSpeedLabel(double speed) {
  final whole = speed == speed.roundToDouble();
  return '${whole ? speed.toStringAsFixed(0) : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '')}x';
}

Future<double?> showPlayerPlaybackSpeedPicker({
  required BuildContext context,
  required double current,
}) {
  final selected = playerPlaybackSpeedValues.reduce(
    (closest, candidate) =>
        (candidate - current).abs() < (closest - current).abs()
        ? candidate
        : closest,
  );
  return showPlayerTrackPicker<double>(
    context: context,
    title: context.tr("Playback speed"),
    icon: Icons.speed_rounded,
    selectedValue: selected,
    options: [
      for (final speed in playerPlaybackSpeedValues)
        PlayerTrackOption(value: speed, label: playerPlaybackSpeedLabel(speed)),
    ],
  );
}

const playerCaptionSizeValues = <double>[12, 18, 28, 34, 42, 50];

String playerCaptionSizeLabel(double size) => size.round().toString();

double nearestPlayerCaptionSize(double size) => playerCaptionSizeValues.reduce(
  (closest, candidate) =>
      (candidate - size).abs() < (closest - size).abs() ? candidate : closest,
);

Future<double?> showPlayerCaptionSizePicker({
  required BuildContext context,
  required double current,
}) {
  return showPlayerTrackPicker<double>(
    context: context,
    title: context.tr("Choose caption size"),
    icon: Icons.text_fields_rounded,
    selectedValue: nearestPlayerCaptionSize(current),
    options: [
      for (final size in playerCaptionSizeValues)
        PlayerTrackOption(value: size, label: playerCaptionSizeLabel(size)),
    ],
  );
}

class PlayerTrackPicker<T> extends StatefulWidget {
  const PlayerTrackPicker({
    required this.title,
    required this.icon,
    required this.options,
    required this.selectedValue,
    this.description,
    super.key,
  });

  final String title;
  final IconData icon;
  final List<PlayerTrackOption<T>> options;
  final T selectedValue;
  final String? description;

  @override
  State<PlayerTrackPicker<T>> createState() => _PlayerTrackPickerState<T>();
}

class _PlayerTrackPickerState<T> extends State<PlayerTrackPicker<T>> {
  int? _choicesSignature;
  bool _revealScheduled = false;

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final icon = widget.icon;
    final options = widget.options;
    final selectedValue = widget.selectedValue;
    final description = widget.description;
    if (PlatformCapabilities.windows) {
      return TetoCompactMenu<T>(
        title: title,
        icon: icon,
        selectedValue: selectedValue,
        description: description,
        entries: [
          for (final option in options)
            TetoCompactMenuEntry(
              value: option.value,
              label: option.label,
              detail: option.detail,
              icon: option.icon,
            ),
        ],
      );
    }
    final palette = context.appPalette;
    // A live list can move the focused action beyond the viewport without a
    // focus-change event. Reveal that same action after the new layout.
    final signature = Object.hashAll(
      options.map(
        (option) => Object.hash(option.value, option.label, option.detail),
      ),
    );
    if (_choicesSignature != signature) {
      _choicesSignature = signature;
      if (!_revealScheduled) {
        _revealScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _revealScheduled = false;
          if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
            return;
          }
          final focusedContext = FocusManager.instance.primaryFocus?.context;
          if (focusedContext == null ||
              !focusedContext.mounted ||
              focusedContext
                      .findAncestorWidgetOfExactType<PlayerTrackPicker<T>>() !=
                  widget) {
            return;
          }
          unawaited(
            Scrollable.ensureVisible(
              focusedContext,
              alignment: .5,
              duration: const Duration(milliseconds: 100),
            ),
          );
        });
      }
    }
    final usesDefaultPalette = palette == AppThemePalette.defaults;
    final hasSelected = options.any((option) => option.value == selectedValue);
    return Dialog(
      key: const ValueKey('player-track-picker'),
      alignment: Alignment.bottomCenter,
      insetPadding: const EdgeInsets.fromLTRB(32, 24, 32, 28),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1040,
          maxHeight: description == null ? 220 : 270,
        ),
        child: DecoratedBox(
          key: const ValueKey('player-track-picker-panel'),
          decoration: BoxDecoration(
            color: usesDefaultPalette
                ? const Color(0xFA080808)
                : palette.surface.withValues(alpha: .98),
            borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
            border: Border.all(color: TetoBoxStyle.outline(palette)),
            boxShadow: [
              BoxShadow(
                color: usesDefaultPalette
                    ? const Color(0x99000000)
                    : palette.background.withValues(alpha: .60),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: palette.accentBright, size: 20),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (MediaQuery.sizeOf(context).width >= 600) ...[
                      const SizedBox(width: 8),
                      Text(
                        context.tr("Select with D-pad"),
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
                if (description != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.mutedText, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    // Keep neighboring choices mounted even with large text,
                    // so a remote can move to them before they scroll in.
                    scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                    itemCount: options.length,
                    // Late audio/caption discovery may insert tracks before
                    // Close or Studio. Keep focus attached to the same action,
                    // never to whichever track inherits its old list index.
                    findItemIndexCallback: (key) {
                      if (key is! ValueKey<T>) return null;
                      final index = options.indexWhere(
                        (option) => option.value == key.value,
                      );
                      return index < 0 ? null : index;
                    },
                    separatorBuilder: (_, _) => const SizedBox(width: 9),
                    itemBuilder: (context, index) {
                      final option = options[index];
                      final selected = option.value == selectedValue;
                      return TvFocusable(
                        key: ValueKey<T>(option.value),
                        autofocus: selected || (!hasSelected && index == 0),
                        focusScale: 1.02,
                        borderRadius: BorderRadius.circular(
                          TetoBoxStyle.radius,
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(option.value),
                        child: Container(
                          key: ValueKey('player-track-option-$index'),
                          constraints: const BoxConstraints(
                            minWidth: 150,
                            maxWidth: 280,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? palette.accent.withValues(alpha: .3)
                                : usesDefaultPalette
                                ? const Color(0xFF171717)
                                : palette.surfaceRaised,
                            borderRadius: BorderRadius.circular(
                              TetoBoxStyle.radius,
                            ),
                            border: Border.all(
                              color: selected
                                  ? palette.accentBright.withValues(alpha: .72)
                                  : TetoBoxStyle.outline(palette),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : option.icon ?? Icons.circle_outlined,
                                size: 18,
                                color: selected
                                    ? palette.accentBright
                                    : palette.mutedText,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      option.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: usesDefaultPalette
                                            ? Colors.white
                                            : palette.primaryText,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (option.detail case final detail?)
                                      Text(
                                        detail,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.mutedText,
                                          fontSize: 10,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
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
      ),
    );
  }
}

Future<bool?> showPlayerExitConfirmation(BuildContext context) {
  final palette = context.appPalette;
  return showTetoDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: palette.usesDefaultPlayerPalette
        ? const Color(0x99000000)
        : palette.background.withValues(alpha: .60),
    builder: (_) => const PlayerExitDialog(),
  );
}

/// A remote-safe exit prompt shared by the Flutter playback engines.
///
/// Arrow navigation is handled explicitly because some TV firmware does not
/// move focus between mixed Material button types inside an [AlertDialog].
class PlayerExitDialog extends StatefulWidget {
  const PlayerExitDialog({super.key});

  @override
  State<PlayerExitDialog> createState() => _PlayerExitDialogState();
}

class _PlayerExitDialogState extends State<PlayerExitDialog> {
  final _continueFocus = FocusNode(debugLabel: 'player.exit.continue');
  final _exitFocus = FocusNode(debugLabel: 'player.exit.confirm');

  @override
  void dispose() {
    _continueFocus.dispose();
    _exitFocus.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _continueFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _exitFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Dialog(
      key: const ValueKey('player-exit-dialog'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Focus(
        onKeyEvent: _handleKey,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: DecoratedBox(
            key: const ValueKey('player-exit-panel'),
            decoration: BoxDecoration(
              color: palette.playerSurface(
                defaultColor: const Color(0xFA09090B),
              ),
              borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
              border: Border.all(color: TetoBoxStyle.outline(palette)),
              boxShadow: [
                BoxShadow(
                  color: palette.usesDefaultPlayerPalette
                      ? const Color(0xA0000000)
                      : palette.background.withValues(alpha: .63),
                  blurRadius: 28,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr("Exit video?"),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: palette.playerPrimaryText(),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr("Your current playback position will be saved."),
                    style: TextStyle(
                      color: palette.playerMutedText(
                        defaultColor: const Color(0xFFF0EAEC),
                      ),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 400;
                      final continueButton = TvFocusable(
                        key: const ValueKey('player-exit-continue'),
                        focusNode: _continueFocus,
                        autofocus: true,
                        focusScale: 1.015,
                        borderRadius: BorderRadius.circular(
                          TetoBoxStyle.radius,
                        ),
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Container(
                          key: const ValueKey('player-exit-continue-surface'),
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: palette.playerSelectableSurface(
                              defaultColor: const Color(0xA629292E),
                            ),
                            borderRadius: BorderRadius.circular(
                              TetoBoxStyle.radius,
                            ),
                            border: Border.all(
                              color: TetoBoxStyle.outline(palette),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.play_arrow_rounded,
                                color: palette.playerPrimaryText(),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  context.tr("Continue watching"),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.playerPrimaryText(),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      final exitButton = TvFocusable(
                        key: const ValueKey('player-exit-confirm'),
                        focusNode: _exitFocus,
                        focusScale: 1.015,
                        borderRadius: BorderRadius.circular(
                          TetoBoxStyle.radius,
                        ),
                        onPressed: () => Navigator.of(context).pop(true),
                        child: Container(
                          key: const ValueKey('player-exit-confirm-surface'),
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            borderRadius: BorderRadius.circular(
                              TetoBoxStyle.radius,
                            ),
                            border: Border.all(
                              color: TetoBoxStyle.outline(palette),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.logout_rounded,
                                color: palette.playerPrimaryActionText(),
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  context.tr("Exit video"),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.playerPrimaryActionText(),
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (compact) {
                        return Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: continueButton,
                            ),
                            const SizedBox(height: 10),
                            SizedBox(width: double.infinity, child: exitButton),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: continueButton),
                          const SizedBox(width: 12),
                          Expanded(child: exitButton),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
