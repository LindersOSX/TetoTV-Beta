import 'dart:convert';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/data/manga_uri_policy.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

String mangaCoverIdentity(
  String title, {
  String language = 'unknown',
  int? year,
}) => jsonEncode([
  title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '),
  language.trim().toLowerCase(),
  year,
]);

class MangaCoverPreferenceStore {
  const MangaCoverPreferenceStore(this.storage);
  final FlutterSecureStorage storage;
  String _key(String owner, String identity) =>
      'manga_cover_choice_v1_${sha256.convert(utf8.encode('$owner\n$identity'))}';
  Future<Uri?> read(String owner, String identity) async {
    final raw = await storage.read(key: _key(owner, identity));
    if (raw == null) return null;
    try {
      return validate(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> write(String owner, String identity, Uri? uri) => uri == null
      ? storage.delete(key: _key(owner, identity))
      : storage.write(
          key: _key(owner, identity),
          value: validate(uri.toString()).toString(),
        );
  static Uri validate(String text) {
    final uri = requireMangaPersistablePublicHttpsUri(
      text,
      field: 'Manga cover choice',
    );
    if (uri.host != 's4.anilist.co' ||
        uri.port != 443 ||
        uri.hasQuery ||
        !uri.path.startsWith('/file/anilistcdn/media/manga/cover/')) {
      throw const FormatException('Invalid manga cover choice.');
    }
    return uri;
  }
}

final mangaCoverPreferenceStoreProvider = Provider(
  (ref) => MangaCoverPreferenceStore(ref.watch(secureStorageProvider)),
);
final mangaCoverOverrideProvider = FutureProvider.autoDispose
    .family<Uri?, String>((ref, identity) async {
      final store = ref.watch(mangaCoverPreferenceStoreProvider);
      final owner = await ref.watch(mangaOwnerKeyProvider.future);
      return store.read(owner, identity);
    });
