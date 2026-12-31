import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum HomeReleaseMode { all, myLists, suggestions }

extension HomeReleaseModeLabel on HomeReleaseMode {
  String get label => switch (this) {
    HomeReleaseMode.all => 'All releases',
    HomeReleaseMode.myLists => 'My lists',
    HomeReleaseMode.suggestions => 'Suggestions',
  };

  String get description => switch (this) {
    HomeReleaseMode.all =>
      'Latest episodes, movies and specials from all shows.',
    HomeReleaseMode.myLists =>
      'Recent releases from your linked anime lists, including AniList and MAL.',
    HomeReleaseMode.suggestions =>
      'Similar recent releases based on your lists and watch history.',
  };
}

const homeReleaseModeStorageKey = 'home_release_mode_v1';

final homeReleaseModeProvider =
    StateNotifierProvider<HomeReleaseModeController, HomeReleaseMode>((ref) {
      final controller = HomeReleaseModeController(
        ref.watch(secureStorageProvider),
      );
      Future.microtask(controller.load);
      return controller;
    });

class HomeReleaseModeController extends StateNotifier<HomeReleaseMode> {
  HomeReleaseModeController(this._storage, {this.readValue})
    : super(HomeReleaseMode.all);
  final FlutterSecureStorage _storage;
  final Future<String?> Function(String key)? readValue;
  int _revision = 0;
  Future<void>? _loading;
  Future<void> _writes = Future.value();

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    final revision = _revision;
    try {
      final saved =
          await (readValue?.call(homeReleaseModeStorageKey) ??
              _storage.read(key: homeReleaseModeStorageKey));
      if (!mounted || revision != _revision) return;
      state = HomeReleaseMode.values.firstWhere(
        (mode) => mode.name == saved,
        orElse: () => HomeReleaseMode.all,
      );
    } catch (_) {
      /* Keep the usable default if local storage is unavailable. */
    }
  }

  Future<void> setMode(HomeReleaseMode mode) {
    _revision++;
    state = mode;
    return _writes = _writes.then((_) async {
      try {
        await _storage.write(key: homeReleaseModeStorageKey, value: mode.name);
      } catch (_) {
        // The in-session choice still applies. Keep later writes usable.
      }
    });
  }
}
