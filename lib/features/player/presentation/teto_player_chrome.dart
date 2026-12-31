import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_ui_tokens.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/teto_backdrop_blur.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:anime_tv/features/player/presentation/player_resolution_badge.dart';
import 'package:anime_tv/features/player/presentation/windows_player_hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const double _playerControlFocusGutter = 20;
const double _playerProgressFocusBorderWidth = 1.4;
const double _compactPlayerSeekBubbleFontSize = 14;
const double _regularPlayerSeekBubbleFontSize = 18;
// Match the tighter pre-2.0.45 resting HUD. The seek bubble paints over the
// lower control area instead of consuming layout height, so scrubbing does not
// require a larger reserve or move the separate Skip action.
const double _compactPlayerChromeReservedHeight = 136;
const double _regularPlayerChromeReservedHeight = 130;
const Color _defaultPlayerChromePanel = Color(0xD6080808);
const Color _defaultPlayerChromeShadow = Color(0xA8000000);
const Color _defaultPlayerControlSurface = Color(0x8F242429);
const Color _defaultPlayerSkipSurface = Color(0xB30B0B0D);
const Color _defaultPlayerSkipShadow = Color(0x77000000);
const playerSkipIdleTimeout = Duration(seconds: 3);
const playerSkipHiddenTimeout = Duration(seconds: 5);
const playerSkipFadeDuration = Duration(milliseconds: 350);
const double playerSkipIdleOpacity = .3;

bool _usesDefaultPlayerPalette(AppThemePalette palette) =>
    palette == AppThemePalette.defaults;

/// A wide landscape phone/tablet gets the same player chrome density as TV.
/// Narrow landscape phones still use the compact, scrollable control row.
bool _isCompactPlayerViewport(Size viewport) =>
    viewport.width < 720 || (viewport.height < 480 && viewport.width < 800);

Color _playerChromePanelColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? _defaultPlayerChromePanel
    : Color.lerp(
        palette.background,
        palette.surface,
        .62,
      )!.withValues(alpha: .84);

Color _playerChromeShadowColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? _defaultPlayerChromeShadow
    : Color.lerp(palette.background, Colors.black, .85)!.withValues(alpha: .66);

Color _playerControlSurfaceColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? _defaultPlayerControlSurface
    : palette.selectableSurface.withValues(alpha: .56);

Color _playerSkipSurfaceColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? _defaultPlayerSkipSurface
    : Color.lerp(
        palette.background,
        palette.surface,
        .55,
      )!.withValues(alpha: .70);

Color _playerSkipShadowColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? _defaultPlayerSkipShadow
    : _playerChromeShadowColor(palette).withValues(alpha: .47);

Color _playerPrimaryTextColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette) ? Colors.white : palette.primaryText;

Color _playerPrimaryControlTextColor(AppThemePalette palette) =>
    _usesDefaultPlayerPalette(palette)
    ? Colors.white
    : contrastForeground(palette.accent);

Color _playerProgressTrackColor(AppThemePalette palette) =>
    (_usesDefaultPlayerPalette(palette) ? Colors.white : palette.primaryText)
        .withValues(alpha: .24);

/// Bottom inset for the floating Skip Intro/Outro action.
///
/// The reserve grows with accessible text scaling so the skip action remains
/// clear of the adaptive HUD without reducing the user's configured text size.
double playerSkipOverlayBottomInset({
  required Size viewport,
  required bool controlsVisible,
  double safeAreaBottom = 0,
  double textScaleFactor = 1,
  bool expandedHeader = false,
  bool scrubbing = false,
  bool desktopControls = false,
}) {
  if (!controlsVisible) return 26 + safeAreaBottom.clamp(0, 160);
  final compact = _isCompactPlayerViewport(viewport);
  final base = compact
      ? _compactPlayerChromeReservedHeight
      : _regularPlayerChromeReservedHeight;
  final scale = textScaleFactor.clamp(1, 3);
  final accessibleGrowth = (scale - 1) * 68;
  // Watch Party badges can wrap the HUD header onto another line on TV
  // viewports. Reserve that line so Skip Intro/Outro stays visibly detached
  // from the panel instead of landing on top of its badges or border.
  final expandedHeaderGrowth = expandedHeader ? 44.0 : 0.0;
  // The bubble overlays the fixed HUD, so beginning a scrub must not move the
  // chrome or the separate Skip action. [scrubbing] remains an explicit
  // compatibility input but no longer changes geometry.
  return base +
      (desktopControls ? 20 : 0) +
      accessibleGrowth +
      expandedHeaderGrowth +
      safeAreaBottom.clamp(0, 160);
}

/// Visual language shared by every Flutter-backed playback engine.
///
/// Engine integration remains deliberately outside this widget. MPV provides
/// its current state and callbacks so playback mechanics stay separate from
/// the player UI.
class TetoPlayerChrome extends StatelessWidget {
  const TetoPlayerChrome({
    required this.engineKey,
    required this.title,
    required this.streamLabel,
    required this.position,
    required this.duration,
    required this.isPlaying,
    required this.playFocusNode,
    required this.seekBackSeconds,
    required this.seekForwardSeconds,
    required this.onSeek,
    this.onSeekPreview,
    required this.onRewind,
    required this.onPlayPause,
    required this.onForward,
    this.onPreviousEpisode,
    this.previousEpisodeEnabled = true,
    this.onNextEpisode,
    this.nextEpisodeEnabled = true,
    required this.onAudio,
    required this.onSubtitles,
    this.onSaveSeriesCaptions,
    required this.onPicture,
    this.onPlaybackSpeed,
    this.playbackSpeed = 1,
    this.playbackSpeedFocusNode,
    this.playbackSpeedEnabled = true,
    this.onSources,
    this.onWatchTogether,
    this.watchTogetherFocusNode,
    this.progressFocusNode,
    this.onScrubInteractionChanged,
    this.onInteraction,
    required this.onOptions,
    required this.onDismiss,
    this.partyStatus,
    this.watchingCount,
    this.videoResolution,
    this.playbackControlsLocked = false,
    this.backdropBlurEnabled = true,
    this.footerHint = 'D-pad controls  |  J/L seek  |  Menu/Y options',
    this.desktopControls,
    this.onBack,
    super.key,
  });

  final String engineKey;
  final Widget? desktopControls;
  final VoidCallback? onBack;
  final String title;
  final String streamLabel;
  final PlayerVideoResolution? videoResolution;
  final String? partyStatus;
  final int? watchingCount;
  final bool playbackControlsLocked;
  final bool backdropBlurEnabled;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final FocusNode playFocusNode;
  final int seekBackSeconds;
  final int seekForwardSeconds;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration>? onSeekPreview;
  final VoidCallback onRewind;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;
  final VoidCallback? onPreviousEpisode;
  final bool previousEpisodeEnabled;
  final VoidCallback? onNextEpisode;
  final bool nextEpisodeEnabled;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback? onSaveSeriesCaptions;
  final VoidCallback onPicture;
  final VoidCallback? onPlaybackSpeed;
  final double playbackSpeed;
  final FocusNode? playbackSpeedFocusNode;
  final bool playbackSpeedEnabled;
  final VoidCallback? onSources;
  final VoidCallback? onWatchTogether;
  final FocusNode? watchTogetherFocusNode;
  final FocusNode? progressFocusNode;
  final ValueChanged<bool>? onScrubInteractionChanged;
  final VoidCallback? onInteraction;
  final VoidCallback onOptions;
  final VoidCallback onDismiss;
  final String footerHint;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final palette = context.appPalette;
    if (PlatformCapabilities.windows) {
      return playerHudStatusOverlay(
        context: context,
        engineKey: engineKey,
        partyStatus: partyStatus,
        watchingCount: watchingCount,
        videoResolution: videoResolution,
        child: DesktopInteractionScope(
          enabled: true,
          child: WindowsPlayerHud(
            title: title,
            onBack: onBack,
            tools: desktopControls,
            onInteraction: onInteraction,
            timeline: WindowsPlayerTimeline(
              position: position,
              duration: duration,
              enabled: !playbackControlsLocked && duration > Duration.zero,
              focusNode: progressFocusNode,
              onSeek: (target) =>
                  onSeek(playerScrubTarget(target: target, duration: duration)),
              onInteraction: onInteraction,
              onDraggingChanged: onScrubInteractionChanged,
            ),
            controls: _TetoPlayerControlStrip(
              engineKey: engineKey,
              preferScrollable: false,
              isPlaying: isPlaying,
              playFocusNode: playFocusNode,
              seekBackSeconds: seekBackSeconds,
              seekForwardSeconds: seekForwardSeconds,
              playbackControlsLocked: playbackControlsLocked,
              onRewind: onRewind,
              onPlayPause: onPlayPause,
              onForward: onForward,
              onPreviousEpisode: onPreviousEpisode,
              previousEpisodeEnabled: previousEpisodeEnabled,
              onNextEpisode: onNextEpisode,
              nextEpisodeEnabled: nextEpisodeEnabled,
              onPlaybackSpeed: onPlaybackSpeed,
              playbackSpeed: playbackSpeed,
              playbackSpeedFocusNode: playbackSpeedFocusNode,
              playbackSpeedEnabled: playbackSpeedEnabled,
              onAudio: onAudio,
              onSubtitles: onSubtitles,
              onSaveSeriesCaptions: onSaveSeriesCaptions,
              onPicture: onPicture,
              onSources: onSources,
              onWatchTogether: onWatchTogether,
              watchTogetherFocusNode: watchTogetherFocusNode,
              onOptions: onOptions,
              onInteraction: onInteraction,
              onMoveDown: progressFocusNode?.requestFocus ?? onDismiss,
              onDismiss: onDismiss,
            ),
          ),
        ),
      );
    }
    final compact = _isCompactPlayerViewport(media.size);
    final accessibleLayout = media.textScaler.scale(1) > 1.4;
    final horizontalInset = compact
        ? 12.0
        : (media.size.width * .025).clamp(24.0, 48.0);
    final bottomInset = compact ? 6.0 : 12.0;
    final canSeek = !playbackControlsLocked && duration > Duration.zero;
    final wideReferenceLayout =
        !compact && !accessibleLayout && media.size.width >= 900;
    final moveFromControls = canSeek && progressFocusNode != null
        ? progressFocusNode!.requestFocus
        : onDismiss;

    final hud = Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        minimum: EdgeInsets.fromLTRB(
          horizontalInset,
          0,
          horizontalInset,
          bottomInset,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(compact ? 12 : 16),
                  child: TetoBackdropBlur(
                    filterKey: ValueKey('$engineKey-player-backdrop-blur'),
                    // Do no filter work for an idle/hidden HUD or under a popup.
                    enabled:
                        backdropBlurEnabled &&
                        (ModalRoute.of(context)?.isCurrent ?? true),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            // The readable tint also works with native SurfaceView video,
            // which Flutter's compositor cannot always sample for backdrop blur.
            _PlayerChromeTapBoundary(
              enabled: desktopControls != null,
              onTap: () => onInteraction?.call(),
              child: DecoratedBox(
                key: ValueKey('$engineKey-bottom-player-chrome'),
                decoration: BoxDecoration(
                  color: _playerChromePanelColor(palette),
                  borderRadius: BorderRadius.circular(compact ? 12 : 16),
                  border: Border.all(
                    color: palette.accent.withValues(alpha: .78),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _playerChromeShadowColor(palette),
                      blurRadius: 26,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 10 : 16,
                    compact ? 5 : 6,
                    compact ? 10 : 16,
                    compact ? 4 : 5,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TetoPlayerHeader(
                        desktopControls: desktopControls,
                        onBack: onBack,
                        engineKey: engineKey,
                        title: title,
                        streamLabel: streamLabel,
                        compact: compact,
                        accessibleLayout: accessibleLayout,
                        alignBadgesRight: wideReferenceLayout,
                      ),
                      const SizedBox(height: 4),
                      _TetoPlayerControlStrip(
                        engineKey: engineKey,
                        preferScrollable:
                            compact ||
                            accessibleLayout ||
                            (media.size.height < 480 &&
                                media.size.width > media.size.height &&
                                media.size.width < 900),
                        isPlaying: isPlaying,
                        playFocusNode: playFocusNode,
                        seekBackSeconds: seekBackSeconds,
                        seekForwardSeconds: seekForwardSeconds,
                        playbackControlsLocked: playbackControlsLocked,
                        onRewind: onRewind,
                        onPlayPause: onPlayPause,
                        onForward: onForward,
                        onPreviousEpisode: onPreviousEpisode,
                        previousEpisodeEnabled: previousEpisodeEnabled,
                        onNextEpisode: onNextEpisode,
                        nextEpisodeEnabled: nextEpisodeEnabled,
                        onPlaybackSpeed: onPlaybackSpeed,
                        playbackSpeed: playbackSpeed,
                        playbackSpeedFocusNode: playbackSpeedFocusNode,
                        playbackSpeedEnabled: playbackSpeedEnabled,
                        onAudio: onAudio,
                        onSubtitles: onSubtitles,
                        onSaveSeriesCaptions: onSaveSeriesCaptions,
                        onPicture: onPicture,
                        onSources: onSources,
                        onWatchTogether: onWatchTogether,
                        watchTogetherFocusNode: watchTogetherFocusNode,
                        onOptions: onOptions,
                        onInteraction: onInteraction,
                        onMoveDown: moveFromControls,
                        onDismiss: onDismiss,
                        inlineTime: wideReferenceLayout
                            ? _PlayerProgressTime(
                                key: ValueKey('$engineKey-inline-player-time'),
                                position: position,
                                duration: duration,
                                compact: false,
                                palette: palette,
                              )
                            : null,
                      ),
                      const SizedBox(height: 5),
                      _TetoPlayerProgressScrubber(
                        engineKey: engineKey,
                        position: position,
                        duration: duration,
                        enabled: canSeek,
                        compact: compact,
                        palette: palette,
                        focusNode: progressFocusNode,
                        returnFocusNode: playFocusNode,
                        seekBackSeconds: seekBackSeconds,
                        seekForwardSeconds: seekForwardSeconds,
                        footerHint: footerHint,
                        onSeek: onSeek,
                        onSeekPreview: onSeekPreview,
                        onInteractionChanged: onScrubInteractionChanged,
                        onDismiss: onDismiss,
                        showSupplementalRow: !wideReferenceLayout,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return playerHudStatusOverlay(
      context: context,
      child: hud,
      engineKey: engineKey,
      partyStatus: partyStatus,
      watchingCount: watchingCount,
      videoResolution: videoResolution,
    );
  }
}

/// One top-right HUD group shared by TV, Windows and the mini-player.
Widget playerHudStatusOverlay({
  required BuildContext context,
  required Widget child,
  required String engineKey,
  String? partyStatus,
  int? watchingCount,
  PlayerVideoResolution? videoResolution,
}) {
  if (partyStatus == null && watchingCount == null && videoResolution == null) {
    return child;
  }
  final media = MediaQuery.of(context);
  final compact =
      PlatformCapabilities.windows || _isCompactPlayerViewport(media.size);
  final horizontalInset = compact
      ? 16.0
      : (media.size.width * .025).clamp(24.0, 48.0);
  // This remains inside the caller's HUD visibility/focus boundary, but
  // outside the transport panel. It adds no focus target or video blur.
  return Stack(
    children: [
      child,
      Positioned(
        top: media.padding.top + (compact ? 12 : 28),
        right: media.padding.right + horizontalInset,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth:
                (media.size.width -
                        media.padding.horizontal -
                        2 * horizontalInset)
                    .clamp(0.0, 560.0),
          ),
          child: _PlayerPartySummary(
            engineKey: engineKey,
            status: partyStatus,
            watchingCount: watchingCount,
            videoResolution: videoResolution,
            compact: compact,
          ),
        ),
      ),
    ],
  );
}

class _PlayerChromeTapBoundary extends StatelessWidget {
  const _PlayerChromeTapBoundary({
    required this.enabled,
    required this.onTap,
    required this.child,
  });
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => enabled
      ? GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        )
      : child;
}

class _PlayerPartySummary extends StatelessWidget {
  const _PlayerPartySummary({
    required this.engineKey,
    required this.status,
    required this.watchingCount,
    required this.compact,
    this.videoResolution,
  });

  final String engineKey;
  final String? status;
  final int? watchingCount;
  final bool compact;
  final PlayerVideoResolution? videoResolution;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final count = watchingCount?.clamp(1, 21);
    final style = TextStyle(
      color: palette.primaryText,
      fontSize: compact ? 11 : 13,
      fontWeight: FontWeight.w700,
      height: 1.15,
    );
    return IgnorePointer(
      child: DecoratedBox(
        key: ValueKey('$engineKey-watch-party-overlay'),
        decoration: BoxDecoration(
          color: _playerChromePanelColor(palette).withValues(alpha: .88),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.accent.withValues(alpha: .25)),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 7 : 9,
          ),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              if (status != null || count != null)
                Icon(
                  Icons.group_outlined,
                  color: palette.accentBright,
                  size: compact ? 16 : 18,
                ),
              if (status != null)
                Text(
                  status!,
                  key: ValueKey('$engineKey-watch-party-status'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              if (count != null)
                Semantics(
                  key: ValueKey('$engineKey-watch-party-watching'),
                  excludeSemantics: true,
                  label: context.tr(
                    count == 1
                        ? '{count} person watching'
                        : '{count} people watching',
                    {'count': count},
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr('{count} watching', {'count': count}),
                        style: style,
                      ),
                    ],
                  ),
                ),
              if (videoResolution case final resolution?)
                PlayerResolutionBadge(resolution: resolution, embedded: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps playback actions visually grouped without changing their remote-control
/// traversal order. Wide TVs anchor transport and episode actions to the left
/// and utilities to the right. Smaller viewports use the same order inside a
/// horizontal scroller, so every action remains reachable without shrinking
/// the established 40dp controls.
class _TetoPlayerControlStrip extends StatefulWidget {
  const _TetoPlayerControlStrip({
    required this.engineKey,
    required this.preferScrollable,
    required this.isPlaying,
    required this.playFocusNode,
    required this.seekBackSeconds,
    required this.seekForwardSeconds,
    required this.playbackControlsLocked,
    required this.onRewind,
    required this.onPlayPause,
    required this.onForward,
    required this.onPreviousEpisode,
    required this.previousEpisodeEnabled,
    required this.onNextEpisode,
    required this.nextEpisodeEnabled,
    required this.onPlaybackSpeed,
    required this.playbackSpeed,
    required this.playbackSpeedFocusNode,
    required this.playbackSpeedEnabled,
    required this.onAudio,
    required this.onSubtitles,
    required this.onSaveSeriesCaptions,
    required this.onPicture,
    required this.onSources,
    required this.onWatchTogether,
    required this.watchTogetherFocusNode,
    required this.onOptions,
    required this.onInteraction,
    required this.onMoveDown,
    required this.onDismiss,
    this.inlineTime,
  });

  final String engineKey;
  final bool preferScrollable;
  final bool isPlaying;
  final FocusNode playFocusNode;
  final int seekBackSeconds;
  final int seekForwardSeconds;
  final bool playbackControlsLocked;
  final VoidCallback onRewind;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;
  final VoidCallback? onPreviousEpisode;
  final bool previousEpisodeEnabled;
  final VoidCallback? onNextEpisode;
  final bool nextEpisodeEnabled;
  final VoidCallback? onPlaybackSpeed;
  final double playbackSpeed;
  final FocusNode? playbackSpeedFocusNode;
  final bool playbackSpeedEnabled;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback? onSaveSeriesCaptions;
  final VoidCallback onPicture;
  final VoidCallback? onSources;
  final VoidCallback? onWatchTogether;
  final FocusNode? watchTogetherFocusNode;
  final VoidCallback onOptions;
  final VoidCallback? onInteraction;
  final VoidCallback onMoveDown;
  final VoidCallback onDismiss;
  final Widget? inlineTime;

  @override
  State<_TetoPlayerControlStrip> createState() =>
      _TetoPlayerControlStripState();
}

class _TetoPlayerControlStripState extends State<_TetoPlayerControlStrip> {
  static const double _controlExtent = 40;
  static const double _controlGap = 8;
  static const double _utilityGroupGap = 28;
  static const double _inlineTimeGap = 18;
  static const double _inlineTimeWidth = 118;

  late final FocusNode _previousFocus = _controlFocus('previous-episode');
  late final FocusNode _rewindFocus = _controlFocus('rewind');
  late final FocusNode _forwardFocus = _controlFocus('fast-forward');
  late final FocusNode _nextFocus = _controlFocus('next-episode');
  late final FocusNode _speedFocus = _controlFocus('playback-speed');
  late final FocusNode _audioFocus = _controlFocus('audio');
  late final FocusNode _captionsFocus = _controlFocus('captions');
  late final FocusNode _pictureFocus = _controlFocus('picture');
  late final FocusNode _sourcesFocus = _controlFocus('sources');
  late final FocusNode _watchPartyFocus = _controlFocus('watch-party');
  late final FocusNode _optionsFocus = _controlFocus('options');

  FocusNode _controlFocus(String label) =>
      FocusNode(debugLabel: 'player.control.$label');

  @override
  void dispose() {
    _previousFocus.dispose();
    _rewindFocus.dispose();
    _forwardFocus.dispose();
    _nextFocus.dispose();
    _speedFocus.dispose();
    _audioFocus.dispose();
    _captionsFocus.dispose();
    _pictureFocus.dispose();
    _sourcesFocus.dispose();
    _watchPartyFocus.dispose();
    _optionsFocus.dispose();
    super.dispose();
  }

  FocusNode get _effectiveSpeedFocus =>
      widget.playbackSpeedFocusNode ?? _speedFocus;

  FocusNode get _effectiveWatchPartyFocus =>
      widget.watchTogetherFocusNode ?? _watchPartyFocus;

  double _groupWidth(int count) =>
      count <= 0 ? 0 : count * _controlExtent + (count - 1) * _controlGap;

  Widget _group({required String name, required List<Widget> controls}) {
    return Row(
      key: ValueKey('${widget.engineKey}-$name-controls'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < controls.length; index++) ...[
          if (index > 0) const SizedBox(width: _controlGap),
          controls[index],
        ],
      ],
    );
  }

  List<_PlayerHudControlDefinition> _definitions({required bool scrolling}) {
    final locked = widget.playbackControlsLocked;
    return [
      if (widget.onPreviousEpisode != null)
        _PlayerHudControlDefinition(
          icon: Icons.skip_previous_rounded,
          label: 'Previous Episode',
          focusNode: _previousFocus,
          enabled: !locked && widget.previousEpisodeEnabled,
          onPressed: widget.onPreviousEpisode!,
          revealScrollStart: scrolling,
          group: _PlayerHudControlGroup.transport,
        ),
      _PlayerHudControlDefinition(
        icon: Icons.fast_rewind_rounded,
        label: 'Back ${widget.seekBackSeconds}s',
        focusNode: _rewindFocus,
        enabled: !locked,
        onPressed: widget.onRewind,
        revealScrollStart: scrolling && widget.onPreviousEpisode == null,
        group: _PlayerHudControlGroup.transport,
      ),
      _PlayerHudControlDefinition(
        icon: widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        label: widget.isPlaying ? 'Pause' : 'Play',
        focusNode: widget.playFocusNode,
        enabled: !locked,
        primary: true,
        onPressed: widget.onPlayPause,
        group: _PlayerHudControlGroup.transport,
      ),
      _PlayerHudControlDefinition(
        icon: Icons.fast_forward_rounded,
        label: 'Forward ${widget.seekForwardSeconds}s',
        focusNode: _forwardFocus,
        enabled: !locked,
        onPressed: widget.onForward,
        group: _PlayerHudControlGroup.transport,
      ),
      if (widget.onNextEpisode != null)
        _PlayerHudControlDefinition(
          icon: Icons.skip_next_rounded,
          label: 'Next Episode',
          focusNode: _nextFocus,
          enabled: !locked && widget.nextEpisodeEnabled,
          onPressed: widget.onNextEpisode!,
          group: _PlayerHudControlGroup.transport,
        ),
      if (widget.onPlaybackSpeed != null)
        _PlayerHudControlDefinition(
          icon: Icons.speed_rounded,
          displayText: _playbackSpeedLabel(widget.playbackSpeed),
          label: 'Playback Speed',
          focusNode: _effectiveSpeedFocus,
          enabled: !locked && widget.playbackSpeedEnabled,
          onPressed: widget.onPlaybackSpeed!,
          group: _PlayerHudControlGroup.utility,
        ),
      _PlayerHudControlDefinition(
        icon: Icons.audiotrack_rounded,
        label: 'Audio',
        focusNode: _audioFocus,
        enabled: !locked,
        onPressed: widget.onAudio,
        group: _PlayerHudControlGroup.utility,
      ),
      _PlayerHudControlDefinition(
        icon: Icons.closed_caption_rounded,
        label: 'CC',
        focusNode: _captionsFocus,
        enabled: !locked,
        onPressed: widget.onSubtitles,
        onLongPress: widget.onSaveSeriesCaptions,
        group: _PlayerHudControlGroup.utility,
      ),
      _PlayerHudControlDefinition(
        icon: Icons.aspect_ratio_rounded,
        label: 'Picture',
        focusNode: _pictureFocus,
        enabled: !locked,
        onPressed: widget.onPicture,
        group: _PlayerHudControlGroup.utility,
      ),
      if (widget.onSources != null)
        _PlayerHudControlDefinition(
          icon: Icons.video_library_rounded,
          label: 'Sources',
          focusNode: _sourcesFocus,
          enabled: !locked,
          onPressed: widget.onSources!,
          group: _PlayerHudControlGroup.utility,
        ),
      if (widget.onWatchTogether != null)
        _PlayerHudControlDefinition(
          icon: Icons.groups_rounded,
          label: 'Watch Party',
          focusNode: _effectiveWatchPartyFocus,
          enabled: true,
          onPressed: widget.onWatchTogether!,
          group: _PlayerHudControlGroup.utility,
        ),
      _PlayerHudControlDefinition(
        icon: Icons.tune_rounded,
        label: 'Options',
        focusNode: _optionsFocus,
        enabled: !locked,
        onPressed: widget.onOptions,
        revealScrollEnd: scrolling,
        group: _PlayerHudControlGroup.utility,
      ),
    ];
  }

  List<Widget> _controlsFor(
    List<_PlayerHudControlDefinition> definitions,
    _PlayerHudControlGroup group,
  ) {
    final focusable = definitions.where((control) => control.enabled).toList();
    return [
      for (final definition in definitions.where(
        (control) => control.group == group,
      ))
        TetoPlayerControl(
          icon: definition.icon,
          displayText: definition.displayText,
          label: definition.label,
          iconOnly: true,
          focusNode: definition.focusNode,
          primary: definition.primary,
          enabled: definition.enabled,
          revealScrollStart: definition.revealScrollStart,
          revealScrollEnd: definition.revealScrollEnd,
          onPressed: definition.onPressed,
          onLongPress: definition.onLongPress,
          onInteraction: widget.onInteraction,
          moveLeftFocusNode: _neighborOf(focusable, definition, offset: -1),
          moveRightFocusNode: _neighborOf(focusable, definition, offset: 1),
          onMoveDown: widget.onMoveDown,
          onDismiss: widget.onDismiss,
        ),
    ];
  }

  FocusNode? _neighborOf(
    List<_PlayerHudControlDefinition> focusable,
    _PlayerHudControlDefinition definition, {
    required int offset,
  }) {
    if (!definition.enabled) return null;
    final index = focusable.indexOf(definition);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= focusable.length) return null;
    return focusable[target].focusNode;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final definitions = _definitions(scrolling: false);
        final transport = _controlsFor(
          definitions,
          _PlayerHudControlGroup.transport,
        );
        final utility = _controlsFor(
          definitions,
          _PlayerHudControlGroup.utility,
        );
        final minimumSpacedWidth =
            (_playerControlFocusGutter * 2) +
            _groupWidth(transport.length) +
            (widget.inlineTime == null
                ? 0
                : _inlineTimeGap + _inlineTimeWidth) +
            _utilityGroupGap +
            _groupWidth(utility.length);
        final spaced =
            !widget.preferScrollable &&
            constraints.maxWidth >= minimumSpacedWidth;
        if (spaced) {
          return FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: Padding(
              key: ValueKey('${widget.engineKey}-player-controls-spaced'),
              padding: const EdgeInsets.symmetric(
                horizontal: _playerControlFocusGutter,
              ),
              child: Row(
                children: [
                  _group(name: 'transport', controls: transport),
                  if (widget.inlineTime case final inlineTime?) ...[
                    const SizedBox(width: _inlineTimeGap),
                    SizedBox(width: _inlineTimeWidth, child: inlineTime),
                  ],
                  const SizedBox(width: _utilityGroupGap),
                  const Spacer(),
                  _group(name: 'utility', controls: utility),
                ],
              ),
            ),
          );
        }

        final scrollingDefinitions = _definitions(scrolling: true);
        final scrollingTransport = _controlsFor(
          scrollingDefinitions,
          _PlayerHudControlGroup.transport,
        );
        final scrollingUtility = _controlsFor(
          scrollingDefinitions,
          _PlayerHudControlGroup.utility,
        );
        return FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: SingleChildScrollView(
            key: ValueKey('${widget.engineKey}-player-controls-scroll'),
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            // TvFocusable paints a scaled focus ring and glow outside the
            // pill's layout bounds. Keep an equal reserve at both limits.
            padding: const EdgeInsets.symmetric(
              horizontal: _playerControlFocusGutter,
            ),
            child: Row(
              children: [
                _group(name: 'transport', controls: scrollingTransport),
                const SizedBox(width: _utilityGroupGap),
                _group(name: 'utility', controls: scrollingUtility),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _PlayerHudControlGroup { transport, utility }

class _PlayerHudControlDefinition {
  const _PlayerHudControlDefinition({
    required this.icon,
    required this.label,
    required this.focusNode,
    required this.enabled,
    required this.onPressed,
    required this.group,
    this.displayText,
    this.onLongPress,
    this.primary = false,
    this.revealScrollStart = false,
    this.revealScrollEnd = false,
  });

  final IconData icon;
  final String label;
  final String? displayText;
  final FocusNode focusNode;
  final bool enabled;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final _PlayerHudControlGroup group;
  final bool primary;
  final bool revealScrollStart;
  final bool revealScrollEnd;
}

String _playbackSpeedLabel(double speed) {
  final whole = speed == speed.roundToDouble();
  final value = whole
      ? speed.toStringAsFixed(0)
      : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '${value}x';
}

class _TetoPlayerHeader extends StatelessWidget {
  const _TetoPlayerHeader({
    required this.engineKey,
    required this.title,
    required this.streamLabel,
    required this.compact,
    required this.accessibleLayout,
    required this.alignBadgesRight,
    this.desktopControls,
    this.onBack,
  });

  final String engineKey;
  final String title;
  final String streamLabel;
  final bool compact;
  final bool accessibleLayout;
  final bool alignBadgesRight;
  final Widget? desktopControls;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final titleWidget = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
    );
    final badges = <Widget>[
      _PlayerBadge(key: ValueKey('$engineKey-source-badge'), text: streamLabel),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (desktopControls != null) {
          return Row(
            key: ValueKey('$engineKey-desktop-hud-header'),
            children: [
              if (onBack != null) ...[
                IconButton(
                  tooltip: context.tr('Back'),
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: constraints.maxWidth >= 900
                    ? titleWidget
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          titleWidget,
                          const SizedBox(height: 2),
                          Text(
                            streamLabel,
                            key: ValueKey('$engineKey-source-badge'),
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
              if (constraints.maxWidth >= 900) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * .18,
                  ),
                  child: badges.first,
                ),
              ],
              const SizedBox(width: 8),
              desktopControls!,
            ],
          );
        }
        if (alignBadgesRight) {
          return Padding(
            // Match the transport strip's trailing focus gutter so the source
            // badge ends at the final utility button, not the panel's edge.
            padding: const EdgeInsets.only(right: _playerControlFocusGutter),
            child: Row(
              key: ValueKey('$engineKey-player-header-spaced'),
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleWidget),
                const SizedBox(width: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * .3,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 10,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: badges,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: accessibleLayout ? 8 : 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: accessibleLayout
                    ? constraints.maxWidth
                    : constraints.maxWidth * (compact ? .8 : .76),
              ),
              child: titleWidget,
            ),
            ...badges,
          ],
        );
      },
    );
  }
}

class _TetoPlayerProgressScrubber extends StatefulWidget {
  const _TetoPlayerProgressScrubber({
    required this.engineKey,
    required this.position,
    required this.duration,
    required this.enabled,
    required this.compact,
    required this.palette,
    required this.returnFocusNode,
    required this.seekBackSeconds,
    required this.seekForwardSeconds,
    required this.footerHint,
    required this.onSeek,
    this.onSeekPreview,
    required this.onDismiss,
    this.focusNode,
    this.onInteractionChanged,
    this.showSupplementalRow = true,
  });

  final String engineKey;
  final Duration position;
  final Duration duration;
  final bool enabled;
  final bool compact;
  final AppThemePalette palette;
  final FocusNode? focusNode;
  final FocusNode returnFocusNode;
  final int seekBackSeconds;
  final int seekForwardSeconds;
  final String footerHint;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration>? onSeekPreview;
  final VoidCallback onDismiss;
  final ValueChanged<bool>? onInteractionChanged;
  final bool showSupplementalRow;

  @override
  State<_TetoPlayerProgressScrubber> createState() =>
      _TetoPlayerProgressScrubberState();
}

class _TetoPlayerProgressScrubberState
    extends State<_TetoPlayerProgressScrubber> {
  late final FocusNode _ownedFocusNode = FocusNode(
    debugLabel: 'player.progress.scrubber',
  );
  late final FocusNode _sliderGestureFocus = FocusNode(
    debugLabel: 'player.progress.pointer',
    canRequestFocus: false,
    skipTraversal: true,
  );
  Timer? _keyboardCommitTimer;
  Timer? _framePreviewTimer;
  Timer? _previewSettleTimer;
  LogicalKeyboardKey? _heldSeekKey;
  double? _previewMilliseconds;
  Duration? _interactionDuration;
  bool _focused = false;
  bool _interacting = false;

  FocusNode get _focusNode => widget.focusNode ?? _ownedFocusNode;

  Duration get _scrubDuration => _interacting && _interactionDuration != null
      ? _interactionDuration!
      : widget.duration;

  double get _scrubMaximumMilliseconds =>
      _scrubDuration.inMilliseconds.clamp(0, 1 << 53).toDouble();

  double get _externalMilliseconds => widget.position.inMilliseconds
      .clamp(0, _scrubMaximumMilliseconds.round())
      .toDouble();

  double get _displayMilliseconds =>
      (_previewMilliseconds ?? _externalMilliseconds).clamp(
        0,
        _scrubMaximumMilliseconds,
      );

  @override
  void didUpdateWidget(covariant _TetoPlayerProgressScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final preview = _previewMilliseconds;
    if (preview == null) return;
    if (!widget.enabled || _scrubMaximumMilliseconds <= 0) {
      _previewMilliseconds = null;
      return;
    }
    if (!_interacting && (preview - _externalMilliseconds).abs() <= 750) {
      _previewSettleTimer?.cancel();
      _previewMilliseconds = null;
      return;
    }
    _previewMilliseconds = playerScrubTarget(
      target: Duration(milliseconds: preview.round()),
      duration: _scrubDuration,
    ).inMilliseconds.toDouble();
  }

  @override
  void dispose() {
    _keyboardCommitTimer?.cancel();
    _framePreviewTimer?.cancel();
    _previewSettleTimer?.cancel();
    _ownedFocusNode.dispose();
    _sliderGestureFocus.dispose();
    super.dispose();
  }

  void _setInteracting(bool interacting) {
    if (_interacting == interacting) return;
    setState(() {
      if (interacting) {
        _interactionDuration = widget.duration > Duration.zero
            ? widget.duration
            : null;
      } else {
        _interactionDuration = null;
      }
      _interacting = interacting;
    });
    widget.onInteractionChanged?.call(interacting);
  }

  void _setPreview(double value) {
    if (!widget.enabled || _scrubMaximumMilliseconds <= 0) return;
    final bounded = playerScrubTarget(
      target: Duration(milliseconds: value.round()),
      duration: _scrubDuration,
    ).inMilliseconds.toDouble();
    setState(() {
      _previewMilliseconds = bounded;
    });
    _scheduleFramePreview(bounded);
  }

  void _scheduleFramePreview(double milliseconds) {
    final onSeekPreview = widget.onSeekPreview;
    if (!_interacting || onSeekPreview == null) return;
    _framePreviewTimer?.cancel();
    final target = Duration(milliseconds: milliseconds.round());
    // Seeking a network stream for every pointer or remote repeat event can
    // overwhelm both MPV and the origin. A short debounce still feels live,
    // while only the viewer's latest resting position decodes a preview frame.
    _framePreviewTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || !_interacting) return;
      onSeekPreview(target);
    });
  }

  void _commitPreview() {
    _keyboardCommitTimer?.cancel();
    _framePreviewTimer?.cancel();
    final value = _previewMilliseconds;
    if (!widget.enabled || value == null) return;
    final target = playerScrubTarget(
      target: Duration(milliseconds: value.round()),
      duration: _scrubDuration,
    );
    widget.onSeek(target);
    _previewSettleTimer?.cancel();
    _previewSettleTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _previewMilliseconds = null);
    });
  }

  void _scheduleKeyboardCommit() {
    _keyboardCommitTimer?.cancel();
    _keyboardCommitTimer = Timer(const Duration(milliseconds: 260), () {
      _heldSeekKey = null;
      _commitPreview();
      _setInteracting(false);
    });
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent && _heldSeekKey == key) {
      _heldSeekKey = null;
      _commitPreview();
      _setInteracting(false);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _commitPreview();
      _setInteracting(false);
      widget.returnFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _commitPreview();
      _setInteracting(false);
      widget.onDismiss();
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    if (!widget.enabled) return KeyEventResult.handled;
    _setInteracting(true);
    _heldSeekKey = key;
    final seconds = key == LogicalKeyboardKey.arrowLeft
        ? -widget.seekBackSeconds
        : widget.seekForwardSeconds;
    _setPreview(
      _displayMilliseconds + Duration(seconds: seconds).inMilliseconds,
    );
    _scheduleKeyboardCommit();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final durationAvailable = _scrubMaximumMilliseconds > 0;
    final enabled = widget.enabled && durationAvailable;
    final accessibleLayout = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final displayPosition = Duration(
      milliseconds: _displayMilliseconds.round(),
    );
    final seekLabel = formatPlayerChromeDuration(displayPosition);
    final seekBubbleHeight = _PlayerSeekTimeBubble.heightFor(
      context,
      label: seekLabel,
      compact: widget.compact,
    );
    final progressContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          hint: widget.showSupplementalRow
              ? null
              : context.tr(widget.footerHint),
          child: Focus(
            focusNode: _focusNode,
            onFocusChange: (focused) {
              if (_focused == focused) return;
              if (!focused) {
                _commitPreview();
                _setInteracting(false);
              }
              setState(() => _focused = focused);
            },
            onKeyEvent: _handleKey,
            child: AnimatedContainer(
              key: ValueKey('${widget.engineKey}-player-progress-focus'),
              duration: const Duration(milliseconds: 120),
              height: widget.compact ? 20 : 22,
              decoration: BoxDecoration(
                color: _focused
                    ? widget.palette.accent.withValues(alpha: .14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _focused
                      ? widget.palette.focusRing
                      : Colors.transparent,
                  width: _playerProgressFocusBorderWidth,
                ),
              ),
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: widget.compact ? 3 : 4,
                  activeTrackColor: widget.palette.accentBright,
                  inactiveTrackColor: _playerProgressTrackColor(widget.palette),
                  thumbColor: widget.palette.accentBright,
                  overlayColor: widget.palette.focusGlow.withValues(alpha: .28),
                  thumbShape: RoundSliderThumbShape(
                    enabledThumbRadius: _focused ? 6 : 4.5,
                    disabledThumbRadius: 3.5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 12,
                  ),
                  // The shared bubble above handles touch and D-pad scrubbing
                  // consistently, so suppress Slider's touch-only duplicate.
                  showValueIndicator: ShowValueIndicator.never,
                ),
                child: Slider(
                  key: ValueKey('${widget.engineKey}-player-progress-bar'),
                  focusNode: _sliderGestureFocus,
                  value: durationAvailable ? _displayMilliseconds : 0,
                  min: 0,
                  max: durationAvailable ? _scrubMaximumMilliseconds : 1,
                  label: formatPlayerChromeDuration(displayPosition),
                  activeColor: widget.palette.accentBright,
                  inactiveColor: _playerProgressTrackColor(widget.palette),
                  onChangeStart: enabled
                      ? (_) {
                          _keyboardCommitTimer?.cancel();
                          _previewSettleTimer?.cancel();
                          _setInteracting(true);
                        }
                      : null,
                  onChanged: enabled ? _setPreview : null,
                  onChangeEnd: enabled
                      ? (value) {
                          _setPreview(value);
                          _commitPreview();
                          _setInteracting(false);
                        }
                      : null,
                ),
              ),
            ),
          ),
        ),
        if (widget.showSupplementalRow) const SizedBox(height: 1),
        if (widget.showSupplementalRow && accessibleLayout && !widget.compact)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PlayerProgressTime(
                position: displayPosition,
                duration: widget.duration,
                compact: widget.compact,
                palette: widget.palette,
              ),
              const SizedBox(height: 3),
              Text(
                context.tr(widget.footerHint),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: widget.palette.mutedText, fontSize: 11),
              ),
            ],
          )
        else if (widget.showSupplementalRow)
          Row(
            children: [
              _PlayerProgressTime(
                position: displayPosition,
                duration: widget.duration,
                compact: widget.compact,
                palette: widget.palette,
              ),
              if (!widget.compact) ...[
                const Spacer(),
                Flexible(
                  child: Text(
                    context.tr(widget.footerHint),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: widget.palette.mutedText,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        progressContent,
        if (_interacting)
          Positioned(
            left: 0,
            right: 0,
            top: -seekBubbleHeight - 2,
            height: seekBubbleHeight,
            child: _PlayerSeekTimeBubble(
              engineKey: widget.engineKey,
              label: seekLabel,
              progress: durationAvailable
                  ? _displayMilliseconds / _scrubMaximumMilliseconds
                  : 0,
              compact: widget.compact,
              palette: widget.palette,
            ),
          ),
      ],
    );
  }
}

class _PlayerSeekTimeBubble extends StatelessWidget {
  const _PlayerSeekTimeBubble({
    required this.engineKey,
    required this.label,
    required this.progress,
    required this.compact,
    required this.palette,
  });

  final String engineKey;
  final String label;
  final double progress;
  final bool compact;
  final AppThemePalette palette;

  static double heightFor(
    BuildContext context, {
    required String label,
    required bool compact,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: compact
              ? _compactPlayerSeekBubbleFontSize
              : _regularPlayerSeekBubbleFontSize,
          height: 1.05,
          fontWeight: FontWeight.w800,
        ),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final verticalPadding = compact ? 5.0 : 6.0;
    final pointerHeight = compact ? 8.0 : 10.0;
    return textPainter.height + verticalPadding * 2 + pointerHeight;
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textStyle = TextStyle(
      color: contrastForeground(palette.accentBright),
      fontSize: compact
          ? _compactPlayerSeekBubbleFontSize
          : _regularPlayerSeekBubbleFontSize,
      height: 1.05,
      fontWeight: FontWeight.w800,
    );
    final textPainter = TextPainter(
      text: TextSpan(text: label, style: textStyle),
      maxLines: 1,
      textDirection: textDirection,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final horizontalPadding = compact ? 11.0 : 14.0;
    final verticalPadding = compact ? 5.0 : 6.0;
    final pointerHeight = compact ? 8.0 : 10.0;
    final pointerHalfWidth = compact ? 7.0 : 8.0;
    final naturalWidth = textPainter.width + horizontalPadding * 2;
    final bubbleHeight =
        textPainter.height + verticalPadding * 2 + pointerHeight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final sliderWidth =
            (availableWidth - _playerProgressFocusBorderWidth * 2).clamp(
              0.0,
              availableWidth,
            );
        final bubbleWidth = naturalWidth.clamp(0.0, sliderWidth).toDouble();
        final trackInset = sliderWidth < 24 ? sliderWidth / 2 : 12.0;
        final logicalProgress = progress.clamp(0.0, 1.0);
        final visualProgress = textDirection == TextDirection.rtl
            ? 1 - logicalProgress
            : logicalProgress;
        final thumbCenter =
            _playerProgressFocusBorderWidth +
            trackInset +
            (sliderWidth - trackInset * 2).clamp(0.0, sliderWidth) *
                visualProgress;
        final minimumLeft = _playerProgressFocusBorderWidth;
        final maximumLeft = minimumLeft + sliderWidth - bubbleWidth;
        final left = (thumbCenter - bubbleWidth / 2).clamp(
          minimumLeft,
          maximumLeft,
        );
        final pointerMargin = (pointerHalfWidth + 2).clamp(
          0.0,
          bubbleWidth / 2,
        );
        final pointerCenter = (thumbCenter - left).clamp(
          pointerMargin,
          bubbleWidth - pointerMargin,
        );

        return SizedBox(
          width: double.infinity,
          height: bubbleHeight,
          child: Stack(
            children: [
              Positioned(
                left: left,
                top: 0,
                child: IgnorePointer(
                  child: Semantics(
                    container: true,
                    label: context.tr("Seek {value1}", {'value1': label}),
                    excludeSemantics: true,
                    child: CustomPaint(
                      key: ValueKey('$engineKey-player-seek-time-bubble'),
                      painter: _PlayerSeekTimeBubblePainter(
                        color: palette.accentBright,
                        shadowColor: palette.background.withValues(alpha: .8),
                        pointerCenter: pointerCenter,
                        pointerHeight: pointerHeight,
                        pointerHalfWidth: pointerHalfWidth,
                      ),
                      child: SizedBox(
                        width: bubbleWidth,
                        height: bubbleHeight,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            verticalPadding,
                            horizontalPadding,
                            verticalPadding + pointerHeight,
                          ),
                          child: Text(
                            label,
                            key: ValueKey('$engineKey-player-seek-time-text'),
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: textStyle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PlayerSeekTimeBubblePainter extends CustomPainter {
  const _PlayerSeekTimeBubblePainter({
    required this.color,
    required this.shadowColor,
    required this.pointerCenter,
    required this.pointerHeight,
    required this.pointerHalfWidth,
  });

  final Color color;
  final Color shadowColor;
  final double pointerCenter;
  final double pointerHeight;
  final double pointerHalfWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final bodyBottom = size.height - pointerHeight;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, bodyBottom),
      Radius.circular(bodyBottom / 2),
    );
    final path = Path()
      ..addRRect(body)
      ..moveTo(pointerCenter - pointerHalfWidth, bodyBottom - 1)
      ..lineTo(pointerCenter, size.height)
      ..lineTo(pointerCenter + pointerHalfWidth, bodyBottom - 1)
      ..close();
    canvas.drawShadow(path, shadowColor, 5, false);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PlayerSeekTimeBubblePainter oldDelegate) =>
      color != oldDelegate.color ||
      shadowColor != oldDelegate.shadowColor ||
      pointerCenter != oldDelegate.pointerCenter ||
      pointerHeight != oldDelegate.pointerHeight ||
      pointerHalfWidth != oldDelegate.pointerHalfWidth;
}

class _PlayerProgressTime extends StatelessWidget {
  const _PlayerProgressTime({
    required this.position,
    required this.duration,
    required this.compact,
    required this.palette,
    super.key,
  });

  final Duration position;
  final Duration duration;
  final bool compact;
  final AppThemePalette palette;

  @override
  Widget build(BuildContext context) => Text(
    '${formatPlayerChromeDuration(position)}  /  '
    '${formatPlayerChromeDuration(duration)}',
    maxLines: 1,
    overflow: TextOverflow.fade,
    softWrap: false,
    style: TextStyle(
      color: _playerPrimaryTextColor(palette),
      fontSize: compact ? 11 : 12,
      fontWeight: FontWeight.w700,
    ),
  );
}

class TetoSkipSegmentOverlay extends StatefulWidget {
  const TetoSkipSegmentOverlay({
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.controlsVisible = true,
    this.hudInteractionVersion = 0,
    this.onHidden,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool controlsVisible;
  final int hudInteractionVersion;
  final VoidCallback? onHidden;

  @override
  State<TetoSkipSegmentOverlay> createState() => _TetoSkipSegmentOverlayState();
}

class _TetoSkipSegmentOverlayState extends State<TetoSkipSegmentOverlay> {
  Timer? _idleTimer;
  Timer? _hiddenTimer;
  double _opacity = 1;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _restartIdleTimer();
  }

  @override
  void didUpdateWidget(covariant TetoSkipSegmentOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label ||
        (!oldWidget.controlsVisible && widget.controlsVisible) ||
        oldWidget.hudInteractionVersion != widget.hudInteractionVersion) {
      _restoreAndRestartIdleTimer();
    }
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _hiddenTimer?.cancel();
    _idleTimer = Timer(playerSkipIdleTimeout, () {
      if (!mounted || _opacity == playerSkipIdleOpacity) return;
      setState(() => _opacity = playerSkipIdleOpacity);
      _hiddenTimer = Timer(
        playerSkipFadeDuration + playerSkipHiddenTimeout,
        () {
          if (!mounted || _hidden) return;
          if (widget.focusNode?.hasFocus == true) widget.onHidden?.call();
          setState(() {
            _hidden = true;
            _opacity = 0;
          });
        },
      );
    });
  }

  void _restoreAndRestartIdleTimer() {
    if ((_opacity != 1 || _hidden) && mounted) {
      setState(() {
        _hidden = false;
        _opacity = 1;
      });
    }
    _restartIdleTimer();
  }

  void _activate() {
    _restoreAndRestartIdleTimer();
    widget.onPressed();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _hiddenTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final maximumWidth = (MediaQuery.sizeOf(context).width - 36).clamp(
      160.0,
      520.0,
    );
    return MouseRegion(
      onEnter: (_) => _restoreAndRestartIdleTimer(),
      onHover: (_) => _restoreAndRestartIdleTimer(),
      child: Listener(
        onPointerDown: (_) => _restoreAndRestartIdleTimer(),
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: (_, _) {
            _restoreAndRestartIdleTimer();
            return KeyEventResult.ignored;
          },
          child: AnimatedOpacity(
            key: const ValueKey('player-skip-segment-opacity'),
            opacity: _opacity,
            duration: TetoUiMotion.duration(context, playerSkipFadeDuration),
            curve: Curves.easeOutCubic,
            child: ExcludeFocus(
              excluding: _hidden,
              child: IgnorePointer(
                ignoring: _hidden,
                child: TvFocusable(
                  key: const ValueKey('player-skip-segment-overlay'),
                  focusNode: widget.focusNode,
                  onFocusChanged: (focused) {
                    if (focused) _restoreAndRestartIdleTimer();
                  },
                  onPressed: _activate,
                  focusScale: 1.025,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: 44,
                      maxWidth: maximumWidth,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: _playerSkipSurfaceColor(palette),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: palette.accentBright.withValues(alpha: .82),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _playerSkipShadowColor(palette),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.skip_next_rounded,
                          color: palette.accentBright,
                          size: 21,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _playerPrimaryTextColor(palette),
                              fontWeight: FontWeight.w900,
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
      ),
    );
  }
}

class TetoPlayerControl extends StatelessWidget {
  const TetoPlayerControl({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.onLongPress,
    this.displayText,
    this.focusNode,
    this.moveLeftFocusNode,
    this.moveRightFocusNode,
    this.primary = false,
    this.iconOnly = false,
    this.revealScrollStart = false,
    this.revealScrollEnd = false,
    this.onMoveDown,
    this.onDismiss,
    this.onInteraction,
    this.enabled = true,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final String? displayText;
  final FocusNode? focusNode;
  final FocusNode? moveLeftFocusNode;
  final FocusNode? moveRightFocusNode;
  final bool primary;
  final bool iconOnly;
  final bool revealScrollStart;
  final bool revealScrollEnd;
  final VoidCallback? onMoveDown;
  final VoidCallback? onDismiss;
  final VoidCallback? onInteraction;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    // Keep the control identity independent of the translated visible label.
    final seek = RegExp(r'^(Back|Forward) (\d+)s$').firstMatch(label);
    final visibleLabel = seek == null
        ? context.tr(label)
        : context.tr(
            seek[1] == 'Back' ? 'Back {value1}s' : 'Forward {value1}s',
            {'value1': seek[2]!},
          );
    final foreground = primary
        ? _playerPrimaryControlTextColor(palette)
        : _playerPrimaryTextColor(palette);
    final shortcut = PlatformCapabilities.windows
        ? switch (label) {
            'Play' || 'Pause' => DesktopShortcutAction.playPause,
            'Previous Episode' => DesktopShortcutAction.previousEpisode,
            'Next Episode' => DesktopShortcutAction.nextEpisode,
            'Audio' => DesktopShortcutAction.audio,
            'CC' => DesktopShortcutAction.subtitles,
            'Picture' => DesktopShortcutAction.picture,
            'Options' => DesktopShortcutAction.playbackOptions,
            _ =>
              seek == null
                  ? null
                  : seek[1] == 'Back'
                  ? DesktopShortcutAction.seekBack
                  : DesktopShortcutAction.seekForward,
          }
        : null;
    final chord = shortcut == null
        ? null
        : DesktopShortcutScope.bindingsOf(context)[shortcut];
    final caption = chord == null
        ? visibleLabel
        : '$visibleLabel (${chord.label})';
    final tooltip = onLongPress == null
        ? caption
        : '$caption — ${context.tr('Hold to save captions for this series')}';
    final surface = Container(
      key: ValueKey('player-control-$label'),
      width: iconOnly ? 40 : null,
      height: iconOnly ? 40 : null,
      constraints: const BoxConstraints(minHeight: 40),
      padding: iconOnly
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: primary ? palette.accent : _playerControlSurfaceColor(palette),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: iconOnly
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          if (displayText case final text?)
            SizedBox(
              width: 30,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            )
          else
            Icon(icon, size: 18, color: foreground),
          if (!iconOnly) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                visibleLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    if (!enabled) {
      final disabled = Semantics(
        label: iconOnly ? visibleLabel : null,
        button: true,
        enabled: false,
        child: ExcludeFocus(
          child: IgnorePointer(child: Opacity(opacity: .38, child: surface)),
        ),
      );
      return iconOnly
          ? Tooltip(
              message: visibleLabel,
              excludeFromSemantics: true,
              child: disabled,
            )
          : disabled;
    }
    final control = TvFocusable(
      focusNode: focusNode,
      onPressed: () {
        onInteraction?.call();
        onPressed();
      },
      onLongPress: onLongPress == null
          ? null
          : () {
              onInteraction?.call();
              onLongPress!();
            },
      onFocusChanged: (focused) {
        if (!focused) return;
        onInteraction?.call();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          if (revealScrollStart) {
            final position = Scrollable.maybeOf(context)?.position;
            if (position != null) {
              position.animateTo(
                position.minScrollExtent,
                duration: const Duration(milliseconds: 100),
                curve: Curves.easeOutCubic,
              );
              return;
            }
          }
          if (revealScrollEnd) {
            final position = Scrollable.maybeOf(context)?.position;
            if (position != null) {
              position.animateTo(
                position.maxScrollExtent,
                duration: const Duration(milliseconds: 100),
                curve: Curves.easeOutCubic,
              );
              return;
            }
          }
          Scrollable.ensureVisible(
            context,
            alignment: 1,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: const Duration(milliseconds: 100),
            curve: Curves.easeOutCubic,
          );
        });
      },
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        onInteraction?.call();
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowLeft) {
          moveLeftFocusNode?.requestFocus();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowRight) {
          moveRightFocusNode?.requestFocus();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowDown && onDismiss != null) {
          (onMoveDown ?? onDismiss)!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      focusScale: 1.025,
      borderRadius: BorderRadius.circular(8),
      child: surface,
    );
    if (!iconOnly) return control;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(label: visibleLabel, button: true, child: control),
    );
  }
}

class _PlayerBadge extends StatelessWidget {
  const _PlayerBadge({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Container(
      constraints: const BoxConstraints(maxWidth: 190),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: .2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.accent.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.accentBright,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String formatPlayerChromeDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}
