import 'dart:async';
import 'package:anime_tv/core/desktop/desktop_window_controls.dart';
import 'package:anime_tv/features/player/presentation/player_resolution_badge.dart';
import 'package:anime_tv/features/player/presentation/teto_player_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopMiniPlayerChrome extends ConsumerWidget {
  const DesktopMiniPlayerChrome({
    required this.title,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onPlay,
    required this.onSeek,
    required this.onMute,
    required this.onBack,
    required this.locked,
    this.videoResolution,
    this.partyStatus,
    this.watchingCount,
    super.key,
  });
  final String title;
  final PlayerVideoResolution? videoResolution;
  final String? partyStatus;
  final int? watchingCount;
  final bool playing, locked;
  final Duration position, duration;
  final VoidCallback onPlay, onMute;
  final VoidCallback? onBack;
  final ValueChanged<Duration> onSeek;
  @override
  Widget build(BuildContext context, WidgetRef ref) => playerHudStatusOverlay(
    context: context,
    engineKey: 'mini-player',
    partyStatus: partyStatus,
    watchingCount: watchingCount,
    videoResolution: videoResolution,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: const Color(0xDF101010),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: playing ? 'Pause' : 'Play',
                      onPressed: locked ? null : onPlay,
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mute / unmute',
                      onPressed: onMute,
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Restore player window',
                      onPressed: () => unawaited(
                        ref.read(desktopMiniPlayerProvider.notifier).set(false),
                      ),
                      icon: const Icon(Icons.open_in_full_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Close video',
                      onPressed: onBack,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                if (duration > Duration.zero)
                  SizedBox(
                    height: 16,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      child: Slider(
                        value: position.inMilliseconds
                            .clamp(0, duration.inMilliseconds)
                            .toDouble(),
                        max: duration.inMilliseconds.toDouble(),
                        onChanged: locked
                            ? null
                            : (value) =>
                                  onSeek(Duration(milliseconds: value.round())),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
