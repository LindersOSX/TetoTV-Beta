import 'dart:convert';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WindowsDesktopBridge.channel, null);
  });

  test(
    'Windows calibration calls Windows channel, not the Android fallback',
    () async {
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(WindowsDesktopBridge.channel, (call) async {
            methods.add(call.method);
            return nativeProfile;
          });
      final profile = await AndroidTvBridge.instance.getDeviceProfile(
        refresh: true,
      );
      expect(methods, ['getDeviceProfile']);
      expect(profile.isWindows, isTrue);
      expect(profile.manufacturer, 'Windows');
      expect(profile.model, 'PC');
      expect(profile.key, 'windows/x86_64/gpu-1234-5678');
      expect(profile.calibrationAvailable, isTrue);
      expect(profile.hasHdr, isTrue);
      expect(profile.supportsCodec('hevc'), isTrue);
      final report = buildDeviceCalibrationReport(profile);
      expect(report.canSave, isTrue);
      expect(report.checks.where((check) => check.supported).length, 6);
      expect(report.checks.first.detail, contains('4K hardware configuration'));
      expect(
        report.checks.firstWhere((check) => check.label == 'HDR output').detail,
        contains('current display'),
      );
      expect(TvDeviceProfile.fromMap(profile.toJson()).key, profile.key);
      // Normal playback/automatic reporting reuses evidence without another scan.
      await AndroidTvBridge.instance.getDeviceProfile();
      expect(methods.length, 1);
    },
  );

  test(
    'a missing Windows bridge fails instead of reporting Android 0',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            WindowsDesktopBridge.channel,
            (_) async => null,
          );
      await expectLater(
        AndroidTvBridge.instance.getDeviceProfile(refresh: true),
        throwsA(isA<PlatformException>()),
      );
    },
  );

  test(
    'Windows diagnostic projection is bounded and contains no device identity',
    () {
      final result = windowsDeviceDiagnostics(
        operatingSystemVersion: 'Windows 10.0 Build 26200',
        architecture: 'x86_64',
        capabilityProfile: {
          ...nativeProfile,
          'manufacturer': 'private-host',
          'platformKey': 'private-hardware-id',
          'endpointName': 'private-speakers',
        },
      );
      expect(result['hardwareProbeStatus'], 'available');
      expect(
        result['decoderEvidence'],
        'driver_configurations_not_playback_verification',
      );
      expect(result['hdrActive'], isTrue);
      expect(result['audioChannelCounts'], [2]);
      expect(result.containsKey('sdk'), isFalse);
      expect(jsonEncode(result), isNot(contains('private')));
      expect(jsonEncode(result), isNot(contains('gpu-')));
      expect((result['codecs'] as List).length, 3);
    },
  );

  test(
    'a partial video probe does not treat missing codecs as unsupported',
    () {
      final profile = TvDeviceProfile.fromMap({
        ...nativeProfile,
        'videoProbeStatus': 'partial',
        'codecs': <Object>[],
      });
      final report = buildDeviceCalibrationReport(profile);
      expect(report.checks.first.verified, isFalse);
      expect(report.checks.first.detail, contains('could not check'));
    },
  );

  test(
    'Windows calibration key never accepts a host or arbitrary identifier',
    () {
      final profile = TvDeviceProfile.fromMap({
        ...nativeProfile,
        'platformKey': 'windows/private-host/user',
      });
      expect(profile.calibrationAvailable, isFalse);
    },
  );
}

const nativeProfile = <Object?, Object?>{
  'platform': 'windows',
  'platformKey': 'windows/x86_64/gpu-1234-5678',
  'manufacturer': 'Windows',
  'model': 'PC',
  'sdk': 0,
  'abis': ['x86_64'],
  'videoProbeStatus': 'available',
  'displayProbeStatus': 'available',
  'audioProbeStatus': 'available',
  'hdrTypes': [2],
  'codecs': [
    {
      'name': 'd3d11.h264',
      'mime': 'video/avc',
      'hardware': true,
      'maxWidth': 3840,
    },
    {
      'name': 'd3d11.hevc.main10',
      'mime': 'video/hevc',
      'hardware': true,
      'tenBit': true,
    },
    {'name': 'd3d11.av1.main', 'mime': 'video/av01', 'hardware': true},
  ],
  'audioOutputs': [
    {
      'type': 0,
      'hdmi': false,
      'channels': [2],
    },
  ],
};
