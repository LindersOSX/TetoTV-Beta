import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/settings/application/device_setup_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('calibration reports modern hardware capabilities', () {
    const profile = TvDeviceProfile(
      manufacturer: 'Example',
      model: 'TV',
      sdk: 35,
      abis: ['arm64-v8a'],
      displayModes: [],
      hdrTypes: [2],
      codecs: [
        TvCodecCapability(
          name: 'hardware.avc',
          mime: 'video/avc',
          hardware: true,
          maxWidth: 4096,
          maxHeight: 2160,
        ),
        TvCodecCapability(
          name: 'hardware.hevc',
          mime: 'video/hevc',
          hardware: true,
          tenBit: true,
          maxWidth: 4096,
          maxHeight: 2160,
        ),
        TvCodecCapability(
          name: 'hardware.av1',
          mime: 'video/av01',
          hardware: true,
          tenBit: true,
        ),
      ],
      audioOutputs: [
        {
          'name': 'HDMI',
          'hdmi': true,
          'channels': [2, 6, 8],
        },
      ],
    );

    final report = buildDeviceCalibrationReport(profile);
    expect(report.checks.where((item) => item.supported), hasLength(7));
    expect(report.recommendation, contains('modern AV1/HEVC'));
  });

  test('calibration recommends compatibility for missing hardware AVC', () {
    const profile = TvDeviceProfile.unknown();
    final report = buildDeviceCalibrationReport(profile);
    expect(
      report.checks.firstWhere((item) => item.label == 'H.264 / AVC').supported,
      isFalse,
    );
    expect(report.recommendation, contains('MPV'));
  });

  test(
    'unknown profiles are never persisted as an MPV recommendation',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final controller = _DeviceSetupControllerFixture();

      await controller.markCompleted();

      expect(controller.state.previouslyCompleted, isFalse);
    },
  );

  test(
    'Windows calibration persists a real GPU profile despite Android SDK 0',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final saved = <String>[];
      final controller = DeviceSetupController(
        const FlutterSecureStorage(),
        loadProfile: () async => windowsProfile(),
        savePlayer: (key, player) async => saved.add('$key:$player'),
      );
      addTearDown(controller.dispose);
      await controller.scan();
      expect(controller.state.report!.canSave, isTrue);
      expect(controller.state.report!.profile.sdk, 0);
      await controller.markCompleted();
      expect(controller.state.previouslyCompleted, isTrue);
      expect(saved, ['windows/x86_64/gpu-1234-5678:mpv']);
      final storage = await const FlutterSecureStorage().readAll();
      expect(
        storage['device_calibration_profile_v1'],
        'windows/x86_64/gpu-1234-5678',
      );
      expect(storage['device_calibration_date_v1'], isNotNull);
      await controller.scan();
      expect(controller.state.previouslyCompleted, isTrue);
    },
  );

  test('Windows unavailable probes are unknown, not absent hardware', () {
    final report = buildDeviceCalibrationReport(windowsProfile(probed: false));
    expect(report.canSave, isFalse);
    for (final check in report.checks.take(6)) {
      expect(check.verified, isFalse, reason: check.label);
      expect(check.supported, isFalse);
      expect(check.detail, contains('could not check'));
    }
    expect(report.recommendation, isNot(contains('1080p')));
    expect(report.profile.displayName, 'Windows PC');
    expect(report.profile.systemDescription, isNot(contains('Android')));
  });

  test('Windows stereo does not imply HDMI surround or passthrough', () {
    final report = buildDeviceCalibrationReport(windowsProfile());
    final audio = report.checks.firstWhere(
      (check) => check.label == 'Surround audio',
    );
    expect(audio.supported, isFalse);
    expect(audio.verified, isTrue);
    expect(audio.detail, contains('one or two'));
  });

  test('failed recommendation save does not report completion', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = DeviceSetupController(
      const FlutterSecureStorage(),
      loadProfile: () async => windowsProfile(),
      savePlayer: (_, _) async => throw StateError('storage unavailable'),
    );
    addTearDown(controller.dispose);
    await controller.scan();
    await expectLater(controller.markCompleted(), throwsStateError);
    expect(controller.state.previouslyCompleted, isFalse);
    expect(
      await const FlutterSecureStorage().read(
        key: 'device_calibration_profile_v1',
      ),
      isNull,
    );
  });
}

TvDeviceProfile windowsProfile({bool probed = true}) => TvDeviceProfile(
  platform: 'windows',
  platformKey: probed ? 'windows/x86_64/gpu-1234-5678' : null,
  manufacturer: 'Windows',
  model: 'PC',
  sdk: 0,
  osVersion: '10.0',
  osBuild: '26200',
  abis: const ['x86_64'],
  displayModes: const [],
  hdrTypes: const [],
  codecs: const [],
  audioOutputs: probed
      ? const [
          {
            'channels': [2],
            'hdmi': false,
          },
        ]
      : const [],
  videoProbeStatus: probed ? 'available' : 'unavailable',
  displayProbeStatus: probed ? 'available' : 'unavailable',
  audioProbeStatus: probed ? 'available' : 'unavailable',
);

class _DeviceSetupControllerFixture extends DeviceSetupController {
  _DeviceSetupControllerFixture() : super(const FlutterSecureStorage()) {
    state = DeviceSetupState(
      report: buildDeviceCalibrationReport(const TvDeviceProfile.unknown()),
    );
  }
}
