import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_navigation.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart'
    show isDesktopLocalFileUri;
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/player/domain/library_playback_request.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

final desktopSubtitleDrops = StreamController<Uri>.broadcast();
bool isSupportedDesktopDropPath(String path) {
  if (!RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) ||
      path.length > 2048 ||
      p.windows.split(path).any((part) => part == '.' || part == '..')) {
    return false;
  }
  try {
    return isDesktopLocalFileUri(Uri.file(path, windows: true)) &&
        const [
          '.json',
          '.mkv',
          '.mp4',
          '.m4v',
          '.webm',
          '.avi',
          '.mov',
          '.srt',
          '.ass',
          '.ssa',
          '.vtt',
        ].contains(p.windows.extension(path).toLowerCase());
  } on ArgumentError {
    return false;
  } on FormatException {
    return false;
  }
}

class DesktopWorkflowScope extends ConsumerStatefulWidget {
  const DesktopWorkflowScope({
    required this.router,
    required this.child,
    super.key,
  });
  final GoRouter router;
  final Widget child;
  @override
  ConsumerState<DesktopWorkflowScope> createState() =>
      _DesktopWorkflowScopeState();
}

class _DesktopWorkflowScopeState extends ConsumerState<DesktopWorkflowScope> {
  StreamSubscription<MethodCall>? _events;
  Timer? _progressTimer;
  bool _dropBusy = false;
  DownloadManagerState? _downloads;
  @override
  void initState() {
    super.initState();
    if (!PlatformCapabilities.windows) return;
    _events = WindowsDesktopBridge.events.listen((event) {
      if (event.method == 'filesDropped' && event.arguments is List) {
        unawaited(
          _drop((event.arguments as List).whereType<String>().toList()),
        );
      }
    });
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      await WindowsDesktopBridge.channel.invokeMethod<void>(
        'enableDesktopWorkflow',
      );
      await ref.read(desktopPreferencesProvider.notifier).load();
      if (mounted) {
        await _tray(ref.read(desktopPreferencesProvider).closeToTray);
      }
    } catch (_) {
      /* Desktop extras do not block playback/startup. */
    }
  }

  Future<void> _tray(bool enabled) async {
    try {
      await WindowsDesktopBridge.channel.invokeMethod<void>('setCloseToTray', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  void _progress() {
    final jobs = _downloads?.jobs ?? const <DownloadJob>[];
    final pending = jobs
        .where((j) => j.status.canPause || j.status == DownloadJobStatus.paused)
        .toList();
    unawaited(
      WindowsDesktopBridge.channel
          .invokeMethod<void>('setTaskbarProgress', {
            'active': pending.any((j) => j.status.canPause),
            'paused':
                pending.isNotEmpty &&
                pending.every((j) => j.status == DownloadJobStatus.paused),
            'done': pending.fold<int>(0, (n, j) => n + j.receivedBytes),
            'total': pending.every((j) => (j.expectedBytes ?? 0) > 0)
                ? pending.fold<int>(0, (n, j) => n + (j.expectedBytes ?? 0))
                : 0,
          })
          .catchError((Object _) {}),
    );
  }

  Future<void> _drop(List<String> paths) async {
    if (_dropBusy ||
        paths.length != 1 ||
        !isSupportedDesktopDropPath(paths.single)) {
      _message('Drop one video, subtitle or config file.');
      return;
    }
    _dropBusy = true;
    try {
      final file = File(paths.single);
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw const FormatException();
      }
      final extension = p.extension(file.path).toLowerCase();
      final route = widget.router.routeInformationProvider.value.uri.path;
      if (const ['.srt', '.ass', '.ssa', '.vtt'].contains(extension)) {
        if (await file.length() > 8 * 1024 * 1024 ||
            !desktopSubtitleDrops.hasListener) {
          _message('Open a video before dropping subtitles.');
          return;
        }
        desktopSubtitleDrops.add(file.uri);
        return;
      }
      if (desktopSubtitleDrops.hasListener ||
          !DesktopNavigationHistory.accepts(Uri(path: route))) {
        _message('Go back to the library before opening another file.');
        return;
      }
      if (extension == '.json') {
        if (await file.length() > SettingsBackupCodec.maximumEnvelopeBytes) {
          throw const FormatException();
        }
        var size = 0;
        final bytes = <int>[];
        await for (final chunk in file.openRead()) {
          size += chunk.length;
          if (size > SettingsBackupCodec.maximumEnvelopeBytes) {
            throw const FormatException();
          }
          bytes.addAll(chunk);
        }
        final document = utf8.decode(bytes);
        if (mounted) {
          unawaited(
            widget.router.push(
              SettingsBackupScreen.routePath,
              extra: DesktopConfigDrop(document),
            ),
          );
        }
      } else {
        final title = p.basename(file.path);
        final identity = sha256
            .convert(utf8.encode(file.uri.toString()))
            .toString();
        final request = LibraryPlaybackRequest(
          source: file.uri,
          title: title,
          releaseName: title,
          streamLabel: 'Local device media',
          checkpointKey: 'desktop-file-$identity',
          timelineIdentity: 'desktop-file-$identity',
          sourceProviderId: 'library-device',
        );
        if (mounted) {
          unawaited(widget.router.push('/desktop/file-player', extra: request));
        }
      }
    } catch (_) {
      _message('This file could not be opened. No settings were changed.');
    } finally {
      _dropBusy = false;
    }
  }

  void _message(String text) {
    final context = widget.router.routerDelegate.navigatorKey.currentContext;
    if (context != null && context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformCapabilities.windows) {
      ref.listen(
        desktopPreferencesProvider.select((p) => p.closeToTray),
        (_, next) => unawaited(_tray(next)),
      );
      ref.listen(downloadManagerProvider, (_, next) {
        _downloads = next;
        _progressTimer ??= Timer(const Duration(milliseconds: 300), () {
          _progressTimer = null;
          if (mounted) _progress();
        });
      });
    }
    return widget.child;
  }
}

class DesktopConfigDrop {
  const DesktopConfigDrop(this.document);
  final String document;
}
