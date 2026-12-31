import 'dart:convert';
import 'package:anime_tv/core/config/feature_availability.dart';

import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/marketplace/application/marketplace_controller.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Check saved repository preferences, not network catalog results. An offline
/// repository still needs its install step; a torrent/HTTP manifest does not.
/// Reading disk also covers cold startup before native discovery has finished.
final setupExtensionsAvailableProvider = FutureProvider<bool>((ref) async {
  if (!FeatureAvailability.extensionCatalogs) return false;
  final repositories = FeatureAvailability.seanimeSources
      ? ref.watch(
          marketplaceControllerProvider.select((state) => state.repositories),
        )
      : const <AddonRepository>[];
  final aniyomi = ref.watch(aniyomiEnabledProvider);
  final nativeRepositories = aniyomi
      ? ref.watch(
          aniyomiControllerProvider.select((state) => state.repositories),
        )
      : const <AniyomiRepositoryEntry>[];
  if (repositories.any((repo) => repo.enabled) ||
      nativeRepositories.any((repo) => repo.enabled)) {
    return true;
  }
  final store = ref.watch(addonStoreProvider);
  final storage = ref.watch(secureStorageProvider);
  // A failed database read must not hide independently saved APK repositories
  // or invent an extension step when there are no configured repositories.
  var savedRepositories = const <AddonRepository>[];
  try {
    if (FeatureAvailability.seanimeSources) {
      savedRepositories = await store.repositories();
    }
  } catch (_) {
    // The live repository snapshot above remains authoritative when present.
  }
  if (savedRepositories.any((repo) => repo.enabled)) return true;
  if (!aniyomi) return false;
  final stored = await storage.read(key: aniyomiRepositoriesStorageKey);
  if (stored == null) return false;
  final Object? decoded;
  try {
    decoded = jsonDecode(stored);
  } on FormatException {
    return false;
  }
  return decoded is List &&
      decoded.length <= 20 &&
      decoded.any(
        (item) =>
            item is Map &&
            item['enabled'] != false &&
            safePublicHttpsUri(item['url']) != null &&
            AniyomiMediaKind.values.any((kind) => kind.name == item['kind']),
      );
});
