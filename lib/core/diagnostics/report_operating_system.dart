import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';

/// Software release identifiers only; never a fingerprint, serial or host name.
class ReportOperatingSystem {
  const ReportOperatingSystem({
    required this.name,
    required this.version,
    required this.build,
  });

  final String name;
  final String version;
  final String build;

  factory ReportOperatingSystem.current(TvDeviceProfile profile) {
    if (PlatformCapabilities.windows) {
      final device = WindowsDesktopBridge.deviceDiagnostics();
      return ReportOperatingSystem(
        name: 'windows',
        version: device['osMajor'] == null
            ? 'unknown'
            : '${device['osMajor']}.${device['osMinor']}',
        build: device['osBuild']?.toString() ?? 'unknown',
      );
    }
    return ReportOperatingSystem.fromStored({
      'os_name': PlatformCapabilities.android ? 'android' : 'unknown',
      'os_version': profile.osVersion,
      'os_build': profile.osBuild,
    });
  }

  factory ReportOperatingSystem.fromStored(Map<String, Object?> value) =>
      ReportOperatingSystem(
        name:
            const {
              'android',
              'windows',
              'macos',
              'linux',
              'ios',
            }.contains(value['os_name'])
            ? value['os_name']! as String
            : 'unknown',
        version: _technical(value['os_version']),
        build: _technical(value['os_build']),
      );

  Map<String, Object?> toJson() => {
    'name': name,
    'version': version,
    'build': build,
  };

  Map<String, Object?> toStoredJson() => {
    'os_name': name,
    'os_version': version,
    'os_build': build,
  };

  String get summary =>
      'operating_system=$name os_version=$version os_build=$build';

  static String _technical(Object? value) {
    if (value is! String ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+() -]{0,95}$').hasMatch(value)) {
      return 'unknown';
    }
    return value;
  }
}
