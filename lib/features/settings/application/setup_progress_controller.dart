import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/settings/domain/settings_config_import_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const initialSetupCompletedStorageKey = 'initial_setup_completed_v1';
const initialSetupStartedStorageKey = 'initial_setup_started_v1';
const initialSetupStepStorageKey = 'initial_setup_step_v1';
const phoneSetupExtensionsPendingStorageKey =
    'phone_setup_extensions_pending_v1';

/// Local setup state, not a preference supplied by a preset publisher.
final setupConfigImportedProvider = FutureProvider<bool>((ref) async {
  final storage = ref.watch(secureStorageProvider);
  return await storage.read(key: configurationSetupPendingStorageKey) == 'true';
});

// Persist names, not page numbers, so future layout changes cannot restore
// an interrupted setup to the wrong screen.
enum OnDeviceSetupStep {
  streaming,
  extensions,
  accounts,
  playback,
  customize,
  privacy,
}

final setupProgressProvider =
    StateNotifierProvider<SetupProgressController, SetupProgressState>((ref) {
      return SetupProgressController(ref.watch(secureStorageProvider));
    });

class SetupProgressState {
  const SetupProgressState({
    this.loaded = false,
    this.completed = false,
    this.step = OnDeviceSetupStep.streaming,
    this.extensionInstallPending = false,
  });

  final bool loaded;
  final bool completed;
  final OnDeviceSetupStep step;
  final bool extensionInstallPending;
}

class SetupProgressController extends StateNotifier<SetupProgressState> {
  SetupProgressController(this._storage) : super(const SetupProgressState());

  final FlutterSecureStorage _storage;
  Future<void> _writes = Future.value();
  Future<void>? _loading;

  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    if (state.loaded) return;
    try {
      final values = await _storage.readAll();
      final value = values[initialSetupCompletedStorageKey];
      final started = values[initialSetupStartedStorageKey] == 'true';
      // The setup flag was introduced after TetoTV already had users. Any
      // existing encrypted preference/account means this is an upgrade, not a
      // fresh install, so do not interrupt that user with onboarding.
      final existingInstallation =
          !started &&
          values.keys.any(
            (key) =>
                key != initialSetupCompletedStorageKey &&
                key != initialSetupStartedStorageKey &&
                key != initialSetupStepStorageKey &&
                key != phoneSetupExtensionsPendingStorageKey,
          );
      final completed = value == 'true' || existingInstallation;
      if (completed && value != 'true') {
        await _storage.write(
          key: initialSetupCompletedStorageKey,
          value: 'true',
        );
      }
      if (!mounted) return;
      final step = OnDeviceSetupStep.values.firstWhere(
        (step) => step.name == values[initialSetupStepStorageKey],
        orElse: () => OnDeviceSetupStep.streaming,
      );
      state = SetupProgressState(
        loaded: true,
        completed: completed,
        step: completed ? OnDeviceSetupStep.streaming : step,
        extensionInstallPending:
            values[phoneSetupExtensionsPendingStorageKey] == 'true',
      );
    } catch (_) {
      if (mounted) state = const SetupProgressState(loaded: true);
    }
  }

  Future<void> start() => _enqueue(() async {
    if (!state.completed) {
      await _storage.write(key: initialSetupStartedStorageKey, value: 'true');
    }
  });

  Future<void> saveStep(OnDeviceSetupStep step) => _enqueue(() async {
    // A voluntary rerun must not force a returning user back into onboarding.
    if (!mounted || state.completed) return;
    await _storage.write(key: initialSetupStartedStorageKey, value: 'true');
    await _storage.write(key: initialSetupStepStorageKey, value: step.name);
    if (mounted) {
      state = SetupProgressState(loaded: true, step: step);
    }
  });

  Future<void> complete({bool installExtensions = false}) => _enqueue(() async {
    // Save this before completing first-time setup. A restart after phone
    // approval must resume the install page instead of going straight Home.
    if (installExtensions) {
      await _storage.write(
        key: phoneSetupExtensionsPendingStorageKey,
        value: 'true',
      );
    }
    await Future.wait([
      _storage.write(key: initialSetupCompletedStorageKey, value: 'true'),
      _storage.delete(key: initialSetupStartedStorageKey),
      _storage.delete(key: initialSetupStepStorageKey),
      _storage.delete(key: configurationSetupPendingStorageKey),
    ]);
    // Do not discard the resume checkpoint if a completion write fails.
    if (!installExtensions) {
      await _storage.delete(key: phoneSetupExtensionsPendingStorageKey);
    }
    if (mounted) {
      state = SetupProgressState(
        loaded: true,
        completed: true,
        extensionInstallPending: installExtensions,
      );
    }
  }, ignoreErrors: false);

  Future<void> _enqueue(
    Future<void> Function() operation, {
    bool ignoreErrors = true,
  }) {
    final queued = _writes.then((_) => operation());
    _writes = queued.catchError((Object _) {
      // Setup stays usable if encrypted storage is temporarily unavailable.
      // A failed write must not poison subsequent saves or completion.
    });
    return ignoreErrors ? _writes : queued;
  }
}
