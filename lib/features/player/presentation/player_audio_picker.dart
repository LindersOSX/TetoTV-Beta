import 'dart:async';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/player/application/audio_track_selector.dart';
import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

enum PlayerAudioMenuAction { chooseStream, close }

List<AudioTrack> availablePlayerAudioTracks(
  List<AudioTrack> tracks,
  AudioTrack current,
) {
  final seen = {'auto', 'no'};
  return [
    for (final track in tracks.take(128))
      if (seen.add(track.id)) track,
    if (seen.add(current.id)) current,
  ];
}

/// Like CC, Audio opens immediately and incorporates late demuxed tracks.
/// Discovery changes the choices, never the selected track or saved language.
Future<Object?> showPlayerAudioPicker({
  required BuildContext context,
  required List<AudioTrack> initialTracks,
  required Stream<List<AudioTrack>> tracks,
  required AudioTrack Function() currentTrack,
  required bool expectsMultipleAudio,
  required bool canChooseStream,
}) => showTetoDialog<Object>(
  context: context,
  builder: (_) => _PlayerAudioPicker(
    initialTracks: initialTracks,
    tracks: tracks,
    currentTrack: currentTrack,
    discoveryWindow: Duration(seconds: expectsMultipleAudio ? 5 : 2),
    canChooseStream: canChooseStream,
  ),
);

class _PlayerAudioPicker extends StatefulWidget {
  const _PlayerAudioPicker({
    required this.initialTracks,
    required this.tracks,
    required this.currentTrack,
    required this.discoveryWindow,
    required this.canChooseStream,
  });

  final List<AudioTrack> initialTracks;
  final Stream<List<AudioTrack>> tracks;
  final AudioTrack Function() currentTrack;
  final Duration discoveryWindow;
  final bool canChooseStream;

  @override
  State<_PlayerAudioPicker> createState() => _PlayerAudioPickerState();
}

class _PlayerAudioPickerState extends State<_PlayerAudioPicker> {
  late final Timer _discoveryTimer;
  bool _discovering = true;

  @override
  void initState() {
    super.initState();
    _discoveryTimer = Timer(widget.discoveryWindow, () {
      if (mounted) setState(() => _discovering = false);
    });
  }

  @override
  void dispose() {
    _discoveryTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<AudioTrack>>(
    stream: widget.tracks,
    initialData: widget.initialTracks,
    builder: (context, snapshot) {
      final current = widget.currentTrack();
      final available = availablePlayerAudioTracks(
        snapshot.data ?? [],
        current,
      );
      return PlayerTrackPicker<Object>(
        title: context.tr('Audio tracks ({value1} found)', {
          'value1': available.length,
        }),
        icon: Icons.audiotrack_rounded,
        selectedValue: current.id,
        description: available.length >= 2
            ? null
            : _discovering
            ? context.tr('Checking for more audio tracks…')
            : context.tr(
                'Only tracks provided by this file can be selected. Try another stream for a different language.',
              ),
        options: [
          for (final track in available)
            PlayerTrackOption<Object>(
              value: track.id,
              label:
                  track.title ??
                  track.language ??
                  context.tr('Track {value1}', {'value1': track.id}),
              detail: mediaKitAudioTrackDetail(track),
              icon: Icons.surround_sound_rounded,
            ),
          if (widget.canChooseStream)
            PlayerTrackOption<Object>(
              value: PlayerAudioMenuAction.chooseStream,
              label: context.tr('Choose another stream'),
              icon: Icons.video_library_outlined,
            ),
          PlayerTrackOption<Object>(
            value: PlayerAudioMenuAction.close,
            label: context.tr('Close'),
            icon: Icons.close_rounded,
          ),
        ],
      );
    },
  );
}
