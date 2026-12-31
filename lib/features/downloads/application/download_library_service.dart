import 'dart:convert';
import 'dart:async';

import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_episode_metadata.dart';
import 'package:anime_tv/features/downloads/domain/download_episode_match.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/streaming/application/debrid_account_history_provider.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final downloadLibraryEnabledProvider = Provider<bool>((ref) {
  final settings = ref.watch(settingsPreferencesProvider);
  return settings.loaded && settings.offlineDownloadsEnabled;
});

final downloadMatchStoreProvider = Provider<DownloadMatchStore>(
  (ref) => DownloadMatchStore(ref.watch(secureStorageProvider)),
);

class DownloadMatchStore {
  const DownloadMatchStore(this.storage);
  final FlutterSecureStorage storage;

  String _key(String profile, String fileKey) =>
      'download_match_v1_${downloadIdentityDigest('$profile\u001f$fileKey')}';

  Future<DownloadEpisodeMatch?> read(String profile, String fileKey) async {
    final encoded = await storage.read(key: _key(profile, fileKey));
    if (encoded == null || encoded.length > 4096) return null;
    try {
      return DownloadEpisodeMatch.fromJson(jsonDecode(encoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(
    String profile,
    String fileKey,
    DownloadEpisodeMatch match, {
    String? itemKey,
  }) async {
    // An item-level marker is only a routing hint, never an episode identity.
    // Write it first so a failed second write cannot hide an existing choice.
    if (itemKey != null) {
      await storage.write(key: _itemKey(profile, itemKey), value: '1');
    }
    await storage.write(
      key: _key(profile, fileKey),
      value: jsonEncode(match.toJson()),
    );
  }

  String _itemKey(String profile, String itemKey) =>
      'download_match_item_v1_${downloadIdentityDigest('$profile\u001f$itemKey')}';

  Future<bool> hasItemChoices(String profile, String itemKey) async =>
      await storage.read(key: _itemKey(profile, itemKey)) == '1';
}

String downloadIdentityDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

/// Device-flow client credentials are stable across Real-Debrid access-token
/// rotation, but are replaced on account authorization changes. Direct-key
/// services use their key digest. No credential is persisted in a match.
Future<String> downloadAccountDigest(
  FlutterSecureStorage storage,
  DebridService service,
  String usableToken,
) async {
  if (service == DebridService.realDebrid) {
    final client = await storage.read(key: realDebridClientIdStorageKey);
    final secret = await storage.read(key: realDebridClientSecretStorageKey);
    if (client?.isNotEmpty == true && secret?.isNotEmpty == true) {
      return downloadIdentityDigest('rd-device:$client\u001f$secret');
    }
  }
  return downloadIdentityDigest(usableToken);
}

class DebridDownloadEntry {
  const DebridDownloadEntry(this.item, this.accountDigest);
  final DebridAccountHistoryItem item;
  // In-memory guard only. No raw credentials enter state, persisted matches,
  // UI labels, diagnostics, or public tracker requests.
  final String accountDigest;

  String get itemKey => downloadIdentityDigest(
    '${item.service.slug}\u001f$accountDigest\u001f${item.id}\u001f${item.hash ?? ''}',
  );

  String fileKey(DebridAccountVideoFile file) => downloadIdentityDigest(
    '${item.service.slug}\u001f$accountDigest\u001f${item.id}\u001f${item.hash ?? ''}\u001f${file.id}\u001f${file.name}\u001f${file.size}',
  );
}

class DebridDownloadsSnapshot {
  const DebridDownloadsSnapshot({
    this.entries = const [],
    this.errors = const [],
    this.connected = 0,
  });
  final List<DebridDownloadEntry> entries;
  final List<String> errors;
  final int connected;
}

final debridDownloadsProvider = FutureProvider.autoDispose<DebridDownloadsSnapshot>((
  ref,
) async {
  if (!ref.watch(downloadLibraryEnabledProvider)) {
    return const DebridDownloadsSnapshot();
  }
  final cancel = CancelToken();
  ref.onDispose(() => cancel.cancel());
  final history = ref.watch(debridAccountHistoryProvider);
  final tokens = ref.watch(debridTokenServiceProvider);
  final storage = ref.watch(secureStorageProvider);
  final groups = await Future.wait(
    DebridService.values.map((service) async {
      try {
        final token = await tokens
            .accessToken(service)
            .timeout(const Duration(seconds: 20));
        if (cancel.isCancelled || token == null || token.trim().isEmpty) {
          return const DebridDownloadsSnapshot();
        }
        final digest = await downloadAccountDigest(storage, service, token);
        final requestCancel = CancelToken();
        unawaited(cancel.whenCancel.then((_) => requestCancel.cancel()));
        final items = await history
            .listAll(service, token, cancelToken: requestCancel)
            .timeout(
              const Duration(seconds: 30),
              onTimeout: () {
                requestCancel.cancel();
                throw TimeoutException('Download history timed out.');
              },
            );
        return DebridDownloadsSnapshot(
          connected: 1,
          entries: items
              .map((item) => DebridDownloadEntry(item, digest))
              .toList(),
        );
      } catch (_) {
        // Do not expose provider exception text: it may contain a signed URL.
        return DebridDownloadsSnapshot(
          errors: [
            '${service.displayName} could not be loaded. Reconnect it in Accounts or try Refresh.',
          ],
        );
      }
    }),
  );
  return DebridDownloadsSnapshot(
    entries: [for (final group in groups) ...group.entries],
    errors: [for (final group in groups) ...group.errors],
    connected: groups.fold(0, (count, group) => count + group.connected),
  );
});

final automaticDownloadMatchProvider = FutureProvider.autoDispose
    .family<DownloadEpisodeMatch?, ({String name, String container})>((
      ref,
      file,
    ) async {
      if (!ref.watch(downloadLibraryEnabledProvider)) return null;
      return ref.watch(automaticCachedDownloadMatchProvider(file).future);
    });

// Cached account playback is independent of the local Downloads preference.
// Both entry points share the exact same bounded, public-identity matcher.
final automaticCachedDownloadMatchProvider = FutureProvider.autoDispose
    .family<DownloadEpisodeMatch?, ({String name, String container})>((
      ref,
      file,
    ) async {
      final hint = DownloadFilenameHint.parse(
        file.name,
        container: file.container,
      );
      if (hint == null) return null;
      // Numbered seasons are often indexed under a different display title.
      // Merge both searches before deciding uniqueness; never accept the
      // first result or discard an ambiguity from the other query.
      final groups = await Future.wait(
        hint.searchQueries.map((query) async {
          try {
            return await ref
                .watch(searchAnimeProvider(query).future)
                .timeout(const Duration(seconds: 12));
          } catch (_) {
            // One catalog failure must not block manual or unmatched playback.
            return const <AnimeSummary>[];
          }
        }),
      );
      final candidates = <int, AnimeSummary>{
        for (final group in groups)
          for (final anime in group) anime.id: anime,
      };
      final episode = uniqueDownloadEpisodeMatch(hint, [
        for (final group in groups) ...group,
      ]);
      if (episode != null) return DownloadEpisodeMatch(episode);
      if (candidates.values
              .where(
                (anime) => uniqueDownloadEpisodeMatch(hint, [anime]) != null,
              )
              .length >
          1) {
        return null;
      }
      final numberingCandidates = candidates.values
          .where((anime) => isDownloadNumberingCandidate(hint, anime))
          .toList(growable: false);
      // Do not truncate a large ambiguous family and silently accept a match
      // because the conflicting candidate was outside the limit.
      if (numberingCandidates.isEmpty || numberingCandidates.length > 8) {
        return null;
      }
      final mapped = await Future.wait(
        numberingCandidates.map(
          (anime) async => (
            anime: anime,
            metadata: await ref.watch(
              downloadEpisodeMetadataProvider(anime.id).future,
            ),
          ),
        ),
      );
      final mappedEpisode = uniqueMappedDownloadEpisodeMatch(hint, mapped);
      return mappedEpisode == null ? null : DownloadEpisodeMatch(mappedEpisode);
    });

/// Uses the catalog's bounded, identity-checked and cached public crosswalk.
/// Only the public AniList ID leaves the device, never filenames or file keys.
final downloadEpisodeMetadataProvider = FutureProvider.autoDispose
    .family<Map<int, CatalogEpisodeMetadata>, int>((ref, id) async {
      try {
        return await ref
            .watch(catalogClientProvider)
            .episodeMetadata(id)
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        return const <int, CatalogEpisodeMetadata>{};
      }
    });
