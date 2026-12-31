import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Restart only after the pending import has been durably staged. Applying it
/// remains the responsibility of main(), before account/provider startup.
final settingsImportRestartProvider = Provider<Future<void> Function()>(
  (ref) => restartForSettingsImport,
);

Future<void> restartForSettingsImport() async {
  final MethodChannel channel;
  if (PlatformCapabilities.windows) {
    await WindowsWindowState().save();
    if (!await WindowsLifecycle.instance.prepareClose()) {
      throw StateError('Restart cleanup was not approved.');
    }
    channel = WindowsDesktopBridge.channel;
  } else if (PlatformCapabilities.android) {
    if (!await AndroidTvBridge.restartApplication()) {
      throw StateError('Restart was not accepted.');
    }
    return;
  } else {
    throw UnsupportedError('Automatic restart is unavailable.');
  }
  // Never fall back to closing the app: that would strand a staged import.
  final accepted = await channel
      .invokeMethod<bool>('restartApplication')
      .timeout(const Duration(seconds: 15));
  if (accepted != true) throw StateError('Restart was not accepted.');
}
