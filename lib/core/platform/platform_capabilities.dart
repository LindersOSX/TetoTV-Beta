import 'package:flutter/foundation.dart';

/// Native capabilities, separate from the viewer's chosen TV/compact layout.
/// Future ports must opt in after implementing and testing their adapters.
abstract final class PlatformCapabilities {
  static bool get windows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get localFiles => windows || android;
  static bool get androidExtensions => android;
  static bool get aniyomiExtensions => android || windows;
  static bool get media3 => android;
  static bool get apkInstallation => android;
}
