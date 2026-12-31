import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/discord/manga_presence_artwork.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';

/// Local, opt-in Discord desktop RPC. Never authenticates or reads an account
/// token. The native adapter talks only to Discord's fixed local named pipes.
class WindowsDiscordPresence {
  WindowsDiscordPresence._();
  static final instance = WindowsDiscordPresence._();
  final _events = StreamController<Map<String, Object?>>.broadcast();
  Stream<Map<String, Object?>> get events => _events.stream;
  Timer? _timer;
  bool _enabled = false;
  bool _polling = false;
  bool _ready = false;
  int _generation = 0;
  int _nonce = 0;
  String _status = 'disconnected';
  String? _lastError;
  Map<String, Object?>? _pendingActivity;
  String? _lastIdentity;
  DateTime? _lastSent;

  Future<void> setEnabled(bool enabled) async {
    // Re-entering Settings/retrying must not discard READY while the same
    // native pipe remains connected: Discord only sends it once per session.
    if (enabled && _enabled) {
      await _poll();
      return;
    }
    final generation = ++_generation;
    _enabled = enabled;
    _ready = false;
    _timer?.cancel();
    _timer = null;
    _pendingActivity = null;
    _lastIdentity = null;
    _lastSent = null;
    await WindowsDesktopBridge.channel.invokeMethod<void>('discordEnable', {
      'enabled': enabled,
    });
    if (generation != _generation) return;
    _emit(enabled ? 'waiting_for_discord' : 'disconnected');
    if (enabled) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_poll()),
      );
      await _poll();
    }
  }

  void _emit(String status, {String? error}) {
    if (_status == status && _lastError == error) return;
    _status = status;
    _lastError = error;
    _events.add({'status': status, 'error': ?error});
  }

  Future<void> _poll() async {
    if (!_enabled || _polling) return;
    _polling = true;
    final generation = _generation;
    try {
      final result = await WindowsDesktopBridge.channel
          .invokeMapMethod<String, Object?>('discordPoll');
      if (generation != _generation) return;
      if (result?['connected'] != true) {
        _ready = false;
        _lastIdentity = null;
        _emit('waiting_for_discord');
        return;
      }
      for (final text in result?['frames'] as List? ?? const []) {
        if (text is! String || text.length > 64 * 1024) continue;
        Object? frame;
        try {
          frame = jsonDecode(text);
        } on FormatException {
          continue;
        }
        if (frame is! Map) continue;
        if (frame['cmd'] == 'DISPATCH' && frame['evt'] == 'READY') {
          _ready = true;
          await WindowsDesktopBridge.channel.invokeMethod<void>('discordReady');
          if (generation != _generation) return;
          _emit('ready');
        } else if (frame['evt'] == 'ERROR') {
          // Never surface the raw client response, account object or payload.
          _emit(
            _ready ? 'activity_error' : 'waiting_for_discord',
            error:
                'Discord rejected the activity. Check Discord activity privacy settings.',
          );
        } else if (_ready &&
            frame['cmd'] == 'SET_ACTIVITY' &&
            frame['evt'] == null) {
          _emit('ready');
        }
      }
      if (_ready) await _sendPending();
    } catch (_) {
      if (generation == _generation) _emit('waiting_for_discord');
    } finally {
      _polling = false;
    }
  }

  Future<void> playback({
    required String title,
    required int episode,
    required Duration position,
    required Duration duration,
    required bool playing,
    required bool share,
    String? artworkUrl,
    double rate = 1,
  }) async {
    if (!share) return clear();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final speed = rate.clamp(.5, 2);
    final elapsed =
        (position.inSeconds.clamp(0, duration.inSeconds.clamp(0, 1 << 31)) /
                speed)
            .round();
    final remaining =
        ((duration.inSeconds - position.inSeconds).clamp(0, 1 << 31) / speed)
            .round();
    await _queue({
      'type': 3,
      // Discord otherwise uses the registered app name (TetoTV) in member-list
      // status, even though the profile card already shows these details.
      // Details=2 selects the public title without renaming the application.
      'status_display_type': 2,
      'details': _text(title),
      'state':
          '${episode > 0 ? 'Episode $episode · ' : ''}${playing ? 'Playing' : 'Paused'}',
      'assets': _assets(artworkUrl, title),
      if (playing && duration > Duration.zero)
        'timestamps': {'start': now - elapsed, 'end': now + remaining},
      'instance': false,
    });
  }

  Future<void> reading({
    required String title,
    required String chapterLabel,
    required int page,
    required int pageCount,
    String? artworkUrl,
  }) => _queue({
    'type': 0,
    'status_display_type': 2,
    'details': _text(title),
    'state': _text(
      '$chapterLabel${pageCount > 0 ? ' · Page $page of $pageCount' : ''}',
    ),
    'assets': _assets(artworkUrl, title),
    'instance': false,
  });

  Map<String, Object?> _assets(String? cover, String title) => {
    'large_image': safeMangaPresenceArtworkUrl(cover) ?? 'tetotv_app_icon',
    'large_text': _text(title),
    'small_image': 'tetotv_app_icon',
    'small_text': 'TetoTV',
  };

  Future<void> clear() async {
    if (!_enabled) return;
    _pendingActivity = null;
    _lastIdentity = null;
    // Clear immediately, including when readiness was lost: it supersedes any
    // stale queued title and will be the only command replayed on reconnect.
    await _send(null);
  }

  Future<void> _queue(Map<String, Object?> activity) async {
    if (!_enabled) return;
    _pendingActivity = activity;
    if (_ready) await _sendPending();
  }

  Future<void> _sendPending() async {
    final activity = _pendingActivity;
    if (activity == null) return;
    // Timers change every second; only a playback/title/state/artwork change
    // should bypass the normal 15-second activity update interval.
    final identity = jsonEncode({...activity}..remove('timestamps'));
    if (_lastIdentity == identity &&
        _lastSent != null &&
        DateTime.now().difference(_lastSent!) < const Duration(seconds: 15)) {
      return;
    }
    await _send(activity);
    _lastIdentity = identity;
    _lastSent = DateTime.now();
  }

  Future<void> _send(Map<String, Object?>? activity) =>
      WindowsDesktopBridge.channel.invokeMethod<void>('discordSetActivity', {
        'json': jsonEncode({
          'cmd': 'SET_ACTIVITY',
          'args': {'pid': pid, 'activity': activity},
          'nonce': 'teto-${++_nonce}',
        }),
      });

  static String _text(String value) {
    final result = StringBuffer();
    var bytes = 0;
    for (final rune in value.trim().runes) {
      if (rune < 32 || rune == 127) continue;
      final text = String.fromCharCode(rune);
      bytes += utf8.encode(text).length;
      if (bytes > 128) break;
      result.write(text);
    }
    return result.isEmpty ? 'TetoTV' : result.toString();
  }
}
