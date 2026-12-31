import 'dart:convert';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/data/stremio_web_stream_provider.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final httpStreamAddonsProvider =
    StateNotifierProvider<HttpStreamAddonsController, HttpStreamAddonsState>((
      ref,
    ) {
      final controller = HttpStreamAddonsController(
        ref.watch(secureStorageProvider),
        enabled: FeatureAvailability.webStreams,
      );
      if (FeatureAvailability.webStreams) Future.microtask(controller.load);
      return controller;
    });

class HttpStreamAddonsState {
  const HttpStreamAddonsState({
    this.addons = const [],
    this.loaded = false,
    this.busy = false,
    this.message,
    this.failed = false,
  });
  final List<HttpStreamAddon> addons;
  final bool loaded, busy, failed;
  final String? message;
}

class HttpStreamAddonsController extends StateNotifier<HttpStreamAddonsState> {
  HttpStreamAddonsController(
    this.storage, {
    Future<void> Function(HttpStreamAddon)? check,
    Future<void> Function(Uri)? validateTarget,
    this.enabled = true,
  }) : _check =
           check ??
           ((addon) => StremioWebStreamProvider(addon).checkConnection()),
       _validateTarget = validateTarget ?? validatePublicNetworkTarget,
       super(const HttpStreamAddonsState());
  final FlutterSecureStorage storage;
  final bool enabled;
  final Future<void> Function(HttpStreamAddon) _check;
  final Future<void> Function(Uri) _validateTarget;
  Future<void>? _loading;
  bool _storageReadable = true;
  int _revision = 0;

  int get snapshotGeneration => mounted
      ? Object.hash(
          _revision,
          Object.hashAll(
            state.addons.map((addon) => Object.hash(addon.id, addon.enabled)),
          ),
        )
      : 0;

  Future<List<HttpStreamAddon>> availableAddons() async {
    if (!enabled) return const [];
    await load();
    if (!mounted) return const [];
    if (!_storageReadable) {
      throw const HttpAddonFailure(
        'Saved HTTP add-ons could not be loaded. Your other sources are unchanged.',
        reason: 'unavailable',
      );
    }
    return state.addons.where((addon) => addon.enabled).toList(growable: false);
  }

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      final addons = decodeHttpStreamAddons(
        await storage.read(key: userHttpStreamAddonsStorageKey),
      );
      if (mounted) state = HttpStreamAddonsState(addons: addons, loaded: true);
    } catch (_) {
      _storageReadable = false;
      if (mounted) {
        state = const HttpStreamAddonsState(
          loaded: true,
          failed: true,
          message:
              'Saved HTTP add-ons could not be loaded. Your other sources are unchanged.',
        );
      }
    }
  }

  Future<String?> addPaired(String raw) async {
    if (!enabled) return 'Web streams are temporarily unavailable.';
    await load();
    if (!mounted || state.busy) return 'HTTP add-on is busy. Try again.';
    await add(raw);
    final url = normalizeHttpStreamAddonUrl(raw);
    return mounted &&
            !state.failed &&
            state.addons.any((entry) => entry.manifestUrl == url)
        ? null
        : 'HTTP add-on could not be verified or saved.';
  }

  Future<void> add(String raw, {HttpStreamAddon? replace}) async {
    if (!enabled) {
      return _message('Web streams are temporarily unavailable.', failed: true);
    }
    await load();
    if (!mounted || state.busy) return;
    if (!_storageReadable) {
      return _message(
        'Saved HTTP add-ons could not be loaded. Your other sources are unchanged.',
        failed: true,
      );
    }
    final url = normalizeHttpStreamAddonUrl(raw);
    if (url == null) {
      return _message(
        'Enter a public HTTPS add-on link ending in /manifest.json.',
        failed: true,
      );
    }
    if (state.addons.any(
      (addon) => addon.manifestUrl == url && addon.id != replace?.id,
    )) {
      return _message('This HTTP add-on is already added.');
    }
    if (replace == null && state.addons.length >= 16) {
      return _message(
        'Remove an HTTP add-on before adding another (maximum 16).',
        failed: true,
      );
    }
    final addon = HttpStreamAddon(
      manifestUrl: url,
      enabled: replace?.enabled ?? true,
    );
    state = HttpStreamAddonsState(
      addons: state.addons,
      loaded: true,
      busy: true,
    );
    try {
      await _validateTarget(addon.uri);
      await _check(addon).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      await _save([
        for (final entry in state.addons)
          if (entry.id != replace?.id) entry,
        addon,
      ]);
      _message('HTTP add-on connected. It is available in Web Streams.');
    } on HttpAddonFailure catch (error) {
      _message(error.message, failed: true);
    } catch (_) {
      _message(
        'The HTTP add-on could not be saved or verified. Check the link and retry.',
        failed: true,
      );
    }
  }

  Future<void> setEnabled(HttpStreamAddon addon, bool enabled) => _change([
    for (final entry in state.addons)
      entry.id == addon.id
          ? HttpStreamAddon(manifestUrl: entry.manifestUrl, enabled: enabled)
          : entry,
  ]);
  Future<void> remove(HttpStreamAddon addon) =>
      _change(state.addons.where((entry) => entry.id != addon.id).toList());
  Future<void> _change(List<HttpStreamAddon> next) async {
    if (state.busy) return;
    state = HttpStreamAddonsState(
      addons: state.addons,
      loaded: true,
      busy: true,
    );
    try {
      await _save(next);
    } catch (_) {
      _message(
        'The HTTP add-on settings could not be saved. Please retry.',
        failed: true,
      );
    }
  }

  Future<void> _save(List<HttpStreamAddon> addons) async {
    final encoded = jsonEncode(addons.map((addon) => addon.toJson()).toList());
    decodeHttpStreamAddons(encoded);
    await storage.write(key: userHttpStreamAddonsStorageKey, value: encoded);
    _revision++;
    if (mounted) {
      state = HttpStreamAddonsState(
        addons: List.unmodifiable(addons),
        loaded: true,
      );
    }
  }

  void _message(String message, {bool failed = false}) {
    if (mounted) {
      state = HttpStreamAddonsState(
        addons: state.addons,
        loaded: true,
        message: message,
        failed: failed,
      );
    }
  }
}
