import 'dart:convert';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:crypto/crypto.dart';

const userHttpStreamAddonsStorageKey = 'user_http_stream_addons_private_v1';

/// A user-entered credential-bearing manifest, never a bundled media source.
class HttpStreamAddon {
  const HttpStreamAddon({required this.manifestUrl, this.enabled = true});
  final String manifestUrl;
  final bool enabled;
  Uri get uri => Uri.parse(manifestUrl);
  String get id => 'http-addon:${sha256.convert(utf8.encode(manifestUrl))}';
  String get name => uri.host == 'pengu.uk' || uri.host.endsWith('.pengu.uk')
      ? 'PenguPlay'
      : 'HTTP stream add-on';
  String get displayAddress => '${uri.scheme}://${uri.host}/…/manifest.json';
  Map<String, Object> toJson() => {'url': manifestUrl, 'enabled': enabled};
}

String? normalizeHttpStreamAddonUrl(String raw) {
  var text = raw.trim();
  if (text.startsWith('stremio://')) text = 'https://${text.substring(10)}';
  if (Uri.tryParse(text)?.hasFragment == true) return null;
  final uri = safePublicHttpsUri(text);
  if (uri == null ||
      uri.toString().length > 2048 ||
      uri.hasFragment ||
      !uri.path.toLowerCase().endsWith('/manifest.json')) {
    return null;
  }
  return uri.toString();
}

List<HttpStreamAddon> decodeHttpStreamAddons(String? raw) {
  if (raw == null) return const [];
  if (raw.length > 65536) {
    throw const FormatException('Invalid HTTP add-on settings.');
  }
  final entries = jsonDecode(raw);
  if (entries is! List || entries.length > 16) {
    throw const FormatException('Invalid HTTP add-on settings.');
  }
  final result = <String, HttpStreamAddon>{};
  for (final entry in entries) {
    if (entry is! Map ||
        entry['url'] is! String ||
        entry.keys.any((key) => key != 'url' && key != 'enabled') ||
        (entry['enabled'] != null && entry['enabled'] is! bool)) {
      throw const FormatException('Invalid HTTP add-on settings.');
    }
    final url = normalizeHttpStreamAddonUrl(entry['url'] as String);
    if (url == null) {
      throw const FormatException('Invalid HTTP add-on settings.');
    }
    result[url] = HttpStreamAddon(
      manifestUrl: url,
      enabled: entry['enabled'] != false,
    );
  }
  return List.unmodifiable(result.values);
}

/// Only fixed, app-authored messages and bounded reason codes cross this API.
class HttpAddonFailure implements Exception {
  const HttpAddonFailure(
    this.message, {
    required this.reason,
    this.stage = 'search',
  });
  final String message;
  final String reason;
  final String stage;
  @override
  String toString() => message;
}
