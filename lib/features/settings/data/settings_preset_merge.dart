import 'dart:convert';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';

import 'settings_extension_bundle.dart';

/// Presets combine only source configuration. Credentials/profile identities
/// are filtered by SettingsBackupPreview before this helper is called.
Map<String, String> mergePresetSettings(
  Map<String, String> incoming,
  Map<String, String> current, {
  required bool keepExistingPreferences,
}) {
  final output = {
    for (final entry in incoming.entries)
      if (!keepExistingPreferences || !current.containsKey(entry.key))
        entry.key: entry.value,
  };
  for (final key in const [
    'aniyomi_experimental_repositories_v1',
    'user_torrent_source_manifest_urls',
  ]) {
    if (!incoming.containsKey(key)) continue;
    final native = key == 'aniyomi_experimental_repositories_v1';
    final limit = native ? 20 : 32;
    final merged = <String, Object>{};
    for (final text in [current[key], incoming[key]]) {
      if (text == null) continue;
      final raw = jsonDecode(text);
      if (raw is! List || raw.length > limit) throw const FormatException();
      for (final value in raw) {
        final url = native && value is Map ? value['url'] : value;
        final uri = safePublicHttpsUri(url);
        if (uri == null) throw const FormatException();
        if (native) {
          if (value is! Map ||
              !const {'anime', 'manga'}.contains(value['kind']) ||
              (value['enabled'] != null && value['enabled'] is! bool)) {
            throw const FormatException();
          }
          merged.putIfAbsent(
            '${value['kind']}:$uri',
            () => {
              'url': uri.toString(),
              'kind': value['kind'],
              'enabled': value['enabled'] != false,
            },
          );
        } else {
          if (!uri.path.toLowerCase().endsWith('/manifest.json')) {
            throw const FormatException();
          }
          merged.putIfAbsent(uri.toString(), () => uri.toString());
        }
      }
    }
    final encoded = jsonEncode(merged.values.toList());
    // Never silently truncate a user's existing or newly imported sources.
    if (merged.length > limit || encoded.length > 65536) {
      throw const FormatException();
    }
    output[key] = encoded;
  }
  return output;
}

/// Keep existing trust/signers and same/newer versions. Missing extensions and
/// strictly newer versions from the already trusted signer still pass native
/// verification during staging and again at commit. No trust is copied here.
List<dynamic> nativePresetAdditions(
  List<dynamic> incoming,
  List<dynamic> installed,
) {
  PortableExtensionBundle.validate({'native': incoming, 'marketplace': []});
  PortableExtensionBundle.validate({'native': installed, 'marketplace': []});
  final current = {
    for (final entry in installed)
      (entry as Map)['identity']['extensionId']: entry['identity'] as Map,
  };
  return [
    for (final entry in incoming)
      if (_nativeNeedsImport((entry as Map)['identity'] as Map, current)) entry,
  ];
}

bool _nativeNeedsImport(Map incoming, Map<Object?, Map> current) {
  final previous = current[incoming['extensionId']];
  return previous == null ||
      (previous['certificateSha256'] == incoming['certificateSha256'] &&
          (incoming['versionCode'] as int) > (previous['versionCode'] as int));
}

/// Existing executables are never replaced by another repository, ambiguous
/// versions or an older/equal snapshot. Use Manage sources for explicit repairs
/// or same-version reinstalls instead of silently replacing personal setup.
bool marketplacePresetIsUpgrade(
  Map<String, Object?> current,
  Map<String, Object?> incoming,
) {
  try {
    final before = InstalledStreamingAddon.fromRow(current);
    final after = InstalledStreamingAddon.fromRow(incoming);
    if (!marketplaceAddonIdsMatch(before.manifest.id, after.manifest.id) ||
        before.manifest.repositoryUrl != after.manifest.repositoryUrl ||
        before.manifest.manifestUri != after.manifest.manifestUri) {
      return false;
    }
    List<int>? version(String? value) =>
        value != null && RegExp(r'^\d+(?:\.\d+){0,7}$').hasMatch(value)
        ? value.split('.').map(int.parse).toList()
        : null;
    final a = version(before.manifest.version);
    final b = version(after.manifest.version);
    if (a == null || b == null) return false;
    for (var i = 0; i < 8; i++) {
      final previous = i < a.length ? a[i] : 0;
      final next = i < b.length ? b[i] : 0;
      if (next != previous) return next > previous;
    }
    return false;
  } catch (_) {
    return false;
  }
}
