import 'dart:async';

import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a truly fresh install requires setup', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = SetupProgressController(const FlutterSecureStorage());
    await controller.load();
    expect(controller.state.loaded, isTrue);
    expect(controller.state.completed, isFalse);
  });

  test('an upgrade with existing preferences skips forced setup', () async {
    FlutterSecureStorage.setMockInitialValues({
      'settings_selected_debrid_provider': 'real-debrid',
    });
    const storage = FlutterSecureStorage();
    final controller = SetupProgressController(storage);
    await controller.load();
    expect(controller.state.completed, isTrue);
    expect(await storage.read(key: initialSetupCompletedStorageKey), 'true');
  });

  test('skip or finish persists completion', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SetupProgressController(storage);
    await controller.complete();
    expect(controller.state.completed, isTrue);

    final restored = SetupProgressController(storage);
    await restored.load();
    expect(restored.state.completed, isTrue);
  });

  test('phone setup resumes extension installation after a restart', () async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupStartedStorageKey: 'true',
      'player_preferred_engine': 'mpv',
      'anilist_access_token': 'existing-account',
    });
    const storage = FlutterSecureStorage();
    final controller = SetupProgressController(storage);
    addTearDown(controller.dispose);
    await controller.complete(installExtensions: true);
    expect(controller.state.completed, isTrue);
    expect(controller.state.extensionInstallPending, isTrue);
    expect(
      await storage.read(key: phoneSetupExtensionsPendingStorageKey),
      'true',
    );
    expect(await storage.read(key: initialSetupStartedStorageKey), isNull);

    final restored = SetupProgressController(storage);
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.state.completed, isTrue);
    expect(restored.state.extensionInstallPending, isTrue);
    await restored.complete();
    expect(restored.state.extensionInstallPending, isFalse);
    expect(
      await storage.read(key: phoneSetupExtensionsPendingStorageKey),
      isNull,
    );
    expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
    expect(await storage.read(key: 'anilist_access_token'), 'existing-account');
    final finished = SetupProgressController(storage);
    addTearDown(finished.dispose);
    await finished.load();
    expect(finished.state.extensionInstallPending, isFalse);
  });

  test('pending extension checkpoint alone is not a legacy install', () async {
    FlutterSecureStorage.setMockInitialValues({
      phoneSetupExtensionsPendingStorageKey: 'true',
    });
    final controller = SetupProgressController(const FlutterSecureStorage());
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.state.completed, isFalse);
    expect(controller.state.extensionInstallPending, isTrue);
  });

  test(
    'failed install checkpoint never completes setup or loses retry',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = _ProgressStorageProbe()
        ..failedWriteKey = phoneSetupExtensionsPendingStorageKey;
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await expectLater(
        controller.complete(installExtensions: true),
        throwsStateError,
      );
      expect(controller.state.completed, isFalse);
      expect(await storage.read(key: initialSetupCompletedStorageKey), isNull);
      storage.failedWriteKey = null;
      await controller.complete(installExtensions: true);
      expect(controller.state.extensionInstallPending, isTrue);
    },
  );

  test(
    'an interrupted fresh setup resumes instead of looking migrated',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final started = SetupProgressController(storage);
      await started.start();
      await storage.write(key: 'input_use_built_in_keyboard', value: 'false');

      final restored = SetupProgressController(storage);
      await restored.load();

      expect(restored.state.loaded, isTrue);
      expect(restored.state.completed, isFalse);
    },
  );

  test('completion clears the interrupted-setup marker', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SetupProgressController(storage);
    await controller.start();
    await controller.complete();

    expect(await storage.read(key: initialSetupStartedStorageKey), isNull);
    expect(await storage.read(key: initialSetupCompletedStorageKey), 'true');
  });

  for (final step in OnDeviceSetupStep.values) {
    test('unfinished setup restores the named ${step.name} step', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.saveStep(step);
      expect(await storage.read(key: initialSetupStepStorageKey), step.name);
      final restored = SetupProgressController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.completed, isFalse);
      expect(restored.state.step, step);
    });
  }

  test(
    'invalid checkpoint is not mistaken for a legacy installation',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupStepStorageKey: 'obsolete-page',
      });
      final controller = SetupProgressController(const FlutterSecureStorage());
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state.completed, isFalse);
      expect(controller.state.step, OnDeviceSetupStep.streaming);
    },
  );

  test(
    'completed rerun does not persist a forced-onboarding checkpoint',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
        initialSetupStepStorageKey: 'privacy',
        'player_preferred_engine': 'mpv',
      });
      const storage = FlutterSecureStorage();
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state.step, OnDeviceSetupStep.streaming);
      final before = await storage.readAll();
      await controller.start();
      await controller.saveStep(OnDeviceSetupStep.accounts);
      expect(await storage.readAll(), before);
    },
  );

  test(
    'completion wins over queued step saves and keeps unrelated preferences',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'player_preferred_engine': 'mpv',
      });
      const storage = FlutterSecureStorage();
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await Future.wait([
        controller.saveStep(OnDeviceSetupStep.accounts),
        controller.complete(),
        controller.saveStep(OnDeviceSetupStep.privacy),
      ]);
      expect(controller.state.completed, isTrue);
      expect(await storage.read(key: initialSetupStepStorageKey), isNull);
      expect(await storage.read(key: initialSetupStartedStorageKey), isNull);
      expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
    },
  );

  test(
    'concurrent loads share one storage read and tolerate disposal',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupStartedStorageKey: 'true',
      });
      final storage = _ProgressStorageProbe()..readGate = Completer<void>();
      final controller = SetupProgressController(storage);
      final first = controller.load();
      final second = controller.load();
      expect(storage.readCalls, 1);
      controller.dispose();
      storage.readGate!.complete();
      await Future.wait([first, second]);
    },
  );

  test(
    'failed checkpoint writes do not block later saves or completion',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = _ProgressStorageProbe()
        ..failedWriteKey = initialSetupStepStorageKey;
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.saveStep(OnDeviceSetupStep.accounts);
      expect(controller.state.step, OnDeviceSetupStep.streaming);
      storage.failedWriteKey = null;
      await controller.saveStep(OnDeviceSetupStep.privacy);
      expect(controller.state.step, OnDeviceSetupStep.privacy);
      await controller.complete();
      expect(await storage.read(key: initialSetupStepStorageKey), isNull);
    },
  );

  test(
    'completion failure reaches phone import callers and can be retried',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupStartedStorageKey: 'true',
      });
      final storage = _ProgressStorageProbe()
        ..failedWriteKey = initialSetupCompletedStorageKey;
      final controller = SetupProgressController(storage);
      addTearDown(controller.dispose);
      await expectLater(controller.complete(), throwsStateError);
      expect(await storage.read(key: initialSetupCompletedStorageKey), isNull);
      storage.failedWriteKey = null;
      await controller.complete();
      expect(await storage.read(key: initialSetupCompletedStorageKey), 'true');
    },
  );
}

class _ProgressStorageProbe extends FlutterSecureStorage {
  int readCalls = 0;
  Completer<void>? readGate;
  String? failedWriteKey;

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    readCalls++;
    if (readGate case final gate?) await gate.future;
    return super.readAll();
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == failedWriteKey) throw StateError('Fixture storage unavailable');
    await super.write(key: key, value: value);
  }
}
