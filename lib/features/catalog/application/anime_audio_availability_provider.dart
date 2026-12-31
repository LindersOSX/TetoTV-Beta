import 'package:anime_tv/features/catalog/data/anime_dub_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_audio_availability.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final animeDubCatalogClientProvider = Provider<AnimeDubCatalogClient>((ref) {
  final client = AnimeDubCatalogClient();
  ref.onDispose(client.dispose);
  return client;
});

/// All visible cards share one lookup. Reopening a screen reuses the client's
/// daily cache (or its outage backoff), rather than issuing per-card requests.
final animeDubCatalogProvider = FutureProvider.autoDispose<AnimeDubCatalog?>(
  (ref) => ref.watch(animeDubCatalogClientProvider).load(),
);
