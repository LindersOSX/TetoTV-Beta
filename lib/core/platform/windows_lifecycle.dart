import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Active media registers its own bounded cleanup; no global route popping,
/// process killing, or "resume means autoplay" assumptions.
class WindowsLifecycle {
  static final instance = WindowsLifecycle();
  final Set<Future<bool> Function()> _close = {};
  final Set<Future<void> Function()> _suspend = {};

  void Function() register({
    required Future<bool> Function() onClose,
    required Future<void> Function() onSuspend,
  }) {
    _close.add(onClose);
    _suspend.add(onSuspend);
    return () {
      _close.remove(onClose);
      _suspend.remove(onSuspend);
    };
  }

  Future<bool> prepareClose() async {
    try {
      for (final callback in List.of(_close)) {
        if (!await callback().timeout(const Duration(seconds: 25))) {
          return false;
        }
      }
      if (FeatureAvailability.aniyomi) {
        await WindowsAniyomiRuntime.instance.close();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> suspend() async {
    for (final callback in List.of(_suspend)) {
      try {
        await callback().timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }
}

Map<String, Object?>? validateWindowPlacement(Object? data) {
  if (data is! Map) return null;
  final values = <String, int>{};
  for (final key in ['left', 'top', 'right', 'bottom']) {
    final n = data[key];
    if (n is! int || n < -100000 || n > 100000) return null;
    values[key] = n;
  }
  final width = values['right']! - values['left']!;
  final height = values['bottom']! - values['top']!;
  if (width < 320 ||
      width > 32768 ||
      height < 240 ||
      height > 32768 ||
      data['maximized'] is! bool) {
    return null;
  }
  return {...values, 'maximized': data['maximized']};
}

class WindowsWindowState {
  WindowsWindowState({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _directory;
  Future<void> _saveTail = Future<void>.value();
  Future<File> _file() async =>
      File(p.join((await _directory()).path, 'window-placement.json'));

  Future<void> restore() async {
    try {
      final file = await _file();
      if (!await file.exists() ||
          await file.length() > 2048 ||
          await FileSystemEntity.type(file.path, followLinks: false) !=
              FileSystemEntityType.file) {
        return;
      }
      final placement = validateWindowPlacement(
        jsonDecode(await file.readAsString()),
      );
      if (placement != null) {
        await WindowsDesktopBridge.channel.invokeMethod<void>(
          'restoreWindowPlacement',
          placement,
        );
      }
    } catch (_) {
      /* Bad placement must never prevent startup. */
    }
  }

  Future<void> save() {
    final operation = _saveTail.then((_) => _save());
    _saveTail = operation;
    return operation;
  }

  Future<void> _save() async {
    try {
      final placement = validateWindowPlacement(
        await WindowsDesktopBridge.channel.invokeMethod<Object?>(
          'getWindowPlacement',
        ),
      );
      if (placement == null) return;
      final file = await _file();
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.pending');
      for (final target in [file, temp]) {
        final type = await FileSystemEntity.type(
          target.path,
          followLinks: false,
        );
        if (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.file) {
          return;
        }
      }
      await temp.writeAsString(jsonEncode(placement), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      /* Layout persistence is optional, never a close blocker. */
    }
  }
}

class WindowsLifecycleScope extends StatefulWidget {
  const WindowsLifecycleScope({required this.child, super.key});
  final Widget child;
  @override
  State<WindowsLifecycleScope> createState() => _WindowsLifecycleScopeState();
}

class _WindowsLifecycleScopeState extends State<WindowsLifecycleScope> {
  StreamSubscription<dynamic>? _events;
  final _placement = WindowsWindowState();
  Timer? _saveTimer;
  bool _closing = false;
  @override
  void initState() {
    super.initState();
    if (!PlatformCapabilities.windows) return;
    _events = WindowsDesktopBridge.events.listen((event) async {
      if (event.method == 'closeRequested' && !_closing) {
        _closing = true;
        _saveTimer?.cancel();
        await _placement.save();
        final approved = await WindowsLifecycle.instance.prepareClose();
        try {
          await WindowsDesktopBridge.channel.invokeMethod<void>(
            'completeClose',
            {'approved': approved},
          );
        } finally {
          _closing = false;
        }
      } else if (event.method == 'systemSuspend') {
        await WindowsLifecycle.instance.suspend();
        await _placement.save();
      } else if (event.method == 'windowPlacementChanged') {
        _saveTimer?.cancel();
        _saveTimer = Timer(
          const Duration(milliseconds: 400),
          () => unawaited(_placement.save()),
        );
      }
    });
    unawaited(
      WindowsDesktopBridge.channel.invokeMethod<void>('enableDesktopLifecycle'),
    );
  }

  @override
  void dispose() {
    _events?.cancel();
    _saveTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
