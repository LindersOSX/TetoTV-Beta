import 'dart:async';
import 'dart:io';

import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/data/windows_update_release_source.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final windows in [false, true]) {
    test(
      'explicit Install joins an existing verified transfer once: windows=$windows',
      () async {
        final fixture = await _fixture(windows: windows);
        final download = fixture.controller.downloadUpdate(
          launchInstaller: false,
        );
        await fixture.source.started.future;
        final expected = fixture.controller.state.release!;
        await fixture.controller.requestInstallWhenReady(
          expectedRelease: expected,
        );
        await fixture.controller.requestInstallWhenReady(
          expectedRelease: expected,
        );
        expect(fixture.controller.state.installWhenReady, isTrue);
        expect(fixture.source.downloads, 1);
        expect(fixture.installs(), 0);
        fixture.source.finish.complete();
        await download;
        expect(fixture.installs(), 1);
        expect(fixture.controller.state.installWhenReady, isFalse);
      },
    );

    test(
      'canceling queued Install keeps the transfer but never installs: windows=$windows',
      () async {
        final fixture = await _fixture(windows: windows);
        final download = fixture.controller.downloadUpdate();
        await fixture.source.started.future;
        await fixture.controller.requestInstallWhenReady();
        fixture.controller.cancelQueuedInstall();
        fixture.source.finish.complete();
        await download;
        expect(fixture.installs(), 0);
        expect(fixture.controller.state.phase, AppUpdatePhase.ready);
        expect(fixture.controller.state.installWhenReady, isFalse);
        expect(fixture.source.downloads, 1);
      },
    );

    test(
      'background download is not consent to install: windows=$windows',
      () async {
        final fixture = await _fixture(windows: windows);
        final download = fixture.controller.downloadUpdate(
          launchInstaller: windows,
        );
        await fixture.source.started.future;
        fixture.source.finish.complete();
        await download;
        expect(fixture.installs(), 0);
        expect(fixture.controller.state.phase, AppUpdatePhase.ready);
      },
    );

    for (final corrupt in [false, true]) {
      test(
        'failed download/verification consumes no installer consent: windows=$windows corrupt=$corrupt',
        () async {
          final fixture = await _fixture(windows: windows, corrupt: corrupt);
          fixture.source.fail = !corrupt;
          final download = fixture.controller.downloadUpdate();
          await fixture.source.started.future;
          await fixture.controller.requestInstallWhenReady();
          fixture.source.finish.complete();
          await download;
          expect(fixture.installs(), 0);
          expect(fixture.controller.state.phase, AppUpdatePhase.error);
          expect(fixture.controller.state.installWhenReady, isFalse);
        },
      );
    }
  }

  test('a stale notification cannot queue another release', () async {
    final fixture = await _fixture();
    final download = fixture.controller.downloadUpdate();
    await fixture.source.started.future;
    final other = AppReleaseInfo(
      tagName: 'v1.0.3',
      version: '1.0.3',
      name: 'Other',
      androidVersionCode: 410003,
      asset: fixture.source.release.asset,
    );
    await fixture.controller.requestInstallWhenReady(expectedRelease: other);
    expect(fixture.controller.state.installWhenReady, isFalse);
    fixture.source.finish.complete();
    await download;
    expect(fixture.installs(), 0);
  });

  test(
    'controller disposal revokes queued consent without an installation',
    () async {
      final fixture = await _fixture();
      final download = fixture.controller.downloadUpdate();
      await fixture.source.started.future;
      await fixture.controller.requestInstallWhenReady();
      fixture.disposeController();
      fixture.source.finish.complete();
      await download;
      expect(fixture.installs(), 0);
    },
  );

  test(
    'Install before a transfer starts downloads and verifies once',
    () async {
      final fixture = await _fixture();
      final request = fixture.controller.requestInstallWhenReady();
      await fixture.source.started.future;
      expect(fixture.controller.state.installWhenReady, isTrue);
      fixture.source.finish.complete();
      await request;
      expect(fixture.installs(), 1);
      expect(fixture.source.downloads, 1);
      expect(
        (await const FlutterSecureStorage().readAll()).keys,
        isNot(contains('install_when_ready')),
      );
    },
  );
}

Future<_Fixture> _fixture({bool windows = false, bool corrupt = false}) async {
  if (windows) {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
  final directory = await Directory.systemTemp.createTemp(
    'tetotv-update-queue-',
  );
  addTearDown(() => directory.delete(recursive: true));
  final source = _GateSource(windows: windows, corrupt: corrupt);
  final releaseSource = windows ? _WindowsSource(source) : source;
  var installs = 0;
  final controller = windows
      ? _WindowsRecorder(releaseSource, directory)
      : AppUpdateController(
          const FlutterSecureStorage(),
          releaseSource,
          () async => '1.0.1+410001',
          () async => ['arm64-v8a'],
          () async => directory,
          (_) async {
            installs++;
            return 'launched';
          },
        );
  var disposed = false;
  void dispose() {
    if (!disposed) {
      disposed = true;
      controller.dispose();
    }
  }

  addTearDown(dispose);
  await controller.checkForUpdates(downloadAvailable: false);
  expect(controller.state.phase, AppUpdatePhase.available);
  return _Fixture(
    controller,
    source,
    () => windows ? (controller as _WindowsRecorder).installs : installs,
    dispose,
  );
}

class _Fixture {
  _Fixture(this.controller, this.source, this.installs, this.disposeController);
  final AppUpdateController controller;
  final _GateSource source;
  final int Function() installs;
  final VoidCallback disposeController;
}

class _GateSource extends AppReleaseSource {
  _GateSource({required bool windows, required bool corrupt}) {
    final name = windows
        ? 'TetoTV-v1.0.2-build410002-windows-x64-release-setup.exe'
        : 'TetoTV-v1.0.2-universal.apk';
    release = AppReleaseInfo(
      tagName: 'v1.0.2',
      version: '1.0.2',
      name: 'Test update',
      androidVersionCode: 410002,
      asset: AppReleaseAsset(
        name: name,
        apiUrl: '',
        publicUrl:
            'https://github.com/LindersOSX/TetoTV-Public/releases/download/v1.0.2/$name',
        size: payload.length,
        sha256Digest: corrupt ? '0' * 64 : sha256.convert(payload).toString(),
      ),
    );
  }
  static final payload = Uint8List(1024 * 1024)
    ..[0] = 0x4d
    ..[1] = 0x5a
    ..[0x3c] = 0x80
    ..[0x80] = 0x50
    ..[0x81] = 0x45
    ..[0x84] = 0x4c
    ..[0x85] = 0x01;
  late final AppReleaseInfo release;
  final started = Completer<void>();
  final finish = Completer<void>();
  int downloads = 0;
  bool fail = false;
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async =>
      release;
  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) async {
    downloads++;
    if (!started.isCompleted) started.complete();
    onProgress(payload.length ~/ 2, payload.length);
    await finish.future;
    if (fail) throw StateError('Synthetic offline fixture');
    await File(destination).writeAsBytes(payload, flush: true);
    onProgress(payload.length, payload.length);
  }
}

class _WindowsSource extends WindowsUpdateReleaseSource {
  _WindowsSource(this.source)
    : super(
        Dio(),
        repository: 'LindersOSX/TetoTV-Public',
        channel: AppUpdateChannel.public,
      );
  final _GateSource source;
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async =>
      source.release;
  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) async {
    await source.download(
      release: release,
      destination: destination,
      onProgress: onProgress,
    );
    await verifyWindowsInstaller(File(destination), release.asset);
  }
}

class _WindowsRecorder extends AppUpdateController {
  _WindowsRecorder(AppReleaseSource source, Directory directory)
    : super(
        const FlutterSecureStorage(),
        source,
        () async => '1.0.1+410001',
        () async => [],
        () async => directory,
        (_) async => throw StateError('APK path is forbidden'),
      );
  int installs = 0;
  @override
  Future<void> installDownloadedUpdate() async {
    installs++;
  }
}
