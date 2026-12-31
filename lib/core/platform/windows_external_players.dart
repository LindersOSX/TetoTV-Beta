import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:anime_tv/features/downloads/data/offline_download_locations.dart';

typedef DesktopPlayerLaunch =
    Future<void> Function(String executable, List<String> arguments);

/// Only known native executables are eligible. Imported preferences contain a
/// stable player ID, never an executable path or a shell command.
class WindowsExternalPlayers {
  WindowsExternalPlayers({
    Map<String, String>? environment,
    Future<bool> Function(String)? fileExists,
    DesktopPlayerLaunch? launch,
  }) : _environment = environment ?? Platform.environment,
       _fileExists = fileExists ?? ((path) => File(path).exists()),
       _launch = launch ?? _start;

  static final instance = WindowsExternalPlayers();
  final Map<String, String> _environment;
  final Future<bool> Function(String) _fileExists;
  final DesktopPlayerLaunch _launch;

  static const labels = {
    'windows.vlc': 'VLC media player',
    'windows.mpv': 'MPV (external)',
    'windows.mpvnet': 'mpv.net',
  };

  Future<Map<String, String>> installed() async {
    final found = <String, String>{};
    for (final id in labels.keys) {
      if (await _executable(id) != null) found[id] = labels[id]!;
    }
    return found;
  }

  Future<String?> _executable(String id) async {
    final relative = switch (id) {
      'windows.vlc' => r'VideoLAN\VLC\vlc.exe',
      'windows.mpv' => r'mpv\mpv.exe',
      'windows.mpvnet' => r'mpv.net\mpvnet.exe',
      _ => null,
    };
    if (relative == null) return null;
    final roots = <String>{
      for (final key in ['ProgramFiles', 'ProgramFiles(x86)'])
        if (_environment[key] case final String root) root,
      if (_environment['LOCALAPPDATA'] case final String root)
        p.windows.join(root, 'Programs'),
    };
    for (final root in roots) {
      if (!isLocalAbsoluteWindowsPath(root)) continue;
      final executable = p.windows.join(root, relative);
      if (await _fileExists(executable)) return executable;
    }
    return null;
  }

  Future<bool> open({String? playerId, Uri? uri, String? localPath, Duration? position}) async {
    // An Android player preference is not a Windows executable. Never silently
    // substitute another application when a saved player is unavailable.
    if (!labels.containsKey(playerId)) return false;
    final executable = await _executable(playerId!);
    if (executable == null) return false;
    final target = windowsExternalMediaTarget(uri: uri, localPath: localPath);
    if (localPath != null) await _verifyOwnedDownload(target);
    final start = (position?.inMilliseconds ?? 0).clamp(0, 7 * 86400000);
    final seconds = (start / 1000).toStringAsFixed(3);
    final arguments = switch (playerId) {
      'windows.vlc' => [
        '--play-and-exit',
        '--no-video-title-show',
        if (start > 0) '--start-time=$seconds',
        '--',
        target,
      ],
      _ => ['--title=TetoTV external playback', if (start > 0) '--start=$seconds', '--', target],
    };
    await _launch(executable, List.unmodifiable(arguments));
    return true;
  }

  static Future<void> _start(String executable, List<String> arguments) async {
    await Process.start(
      executable,
      arguments,
      runInShell: false,
      mode: ProcessStartMode.detached,
    );
  }

  static Future<void> _verifyOwnedDownload(String target) async {
    final locations = OfflineDownloadLocations.instance;
    await locations.load();
    final support = await getApplicationSupportDirectory();
    final roots = [
      p.windows.join(support.path, 'offline_downloads'),
      ...locations.roots.values,
    ];
    final root = roots
        .where((root) => p.windows.isWithin(root, target))
        .firstOrNull;
    if (root == null || !await File(target).exists()) {
      throw ArgumentError('A completed TetoTV download is required.');
    }
    var current = root;
    for (final segment in [
      '',
      ...p.windows.split(p.windows.relative(target, from: root)),
    ]) {
      if (segment.isNotEmpty) current = p.windows.join(current, segment);
      if (await FileSystemEntity.type(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw ArgumentError('Redirected download paths cannot be shared.');
      }
    }
  }
}

bool isLocalAbsoluteWindowsPath(String path) =>
    RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) &&
    !path.contains(RegExp(r'[\x00-\x1f]')) &&
    !path.substring(2).contains(':');

String windowsExternalMediaTarget({Uri? uri, String? localPath}) {
  if (uri != null && localPath != null) {
    throw ArgumentError('Choose one media target.');
  }
  if (localPath != null) {
    if (!isLocalAbsoluteWindowsPath(localPath)) {
      throw ArgumentError('A local absolute video path is required.');
    }
    return p.windows.normalize(localPath);
  }
  if (uri == null ||
      !const {'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.toString().length > 16384 ||
      uri.toString().contains(RegExp(r'[\x00-\x20]'))) {
    throw ArgumentError('A resolved public video URL is required.');
  }
  return uri.toString();
}
