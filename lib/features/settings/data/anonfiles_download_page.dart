import 'dart:convert';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';

/// AnonFiles exposes its same-origin /content/v4 URL as encoded *data* for the
/// primary Download control. Decode only that bounded format; do not evaluate
/// JavaScript, invoke the button, load ads, or interpret arbitrary expressions.
Uri? anonFilesPublicDownloadDestination(Uri origin, String html) {
  try {
    if (origin.scheme != 'https' ||
        origin.host != 'anonfilesnew.com' ||
        origin.port != 443 ||
        origin.userInfo.isNotEmpty ||
        !RegExp(r'^/[A-Za-z0-9_-]{6,64}/[^/]+$').hasMatch(origin.path)) {
      return null;
    }
    final buttons = RegExp(r'<a\b([^>]*)>', caseSensitive: false)
        .allMatches(html)
        .where((m) => _anonFilesHtmlAttribute(m[1]!, 'id') == 'primary-base')
        .toList();
    if (buttons.length != 1) return null;
    final attributes = buttons.single[1]!;
    // Bind the marked control to this upload, rather than another file or ad.
    final fileId = origin.pathSegments.first;
    final event = _anonFilesHtmlAttribute(attributes, 'data-tianji-event');
    if (event != 'https://anonfilesnew.com/s/$fileId') return null;
    final href = _anonFilesHtmlAttribute(attributes, 'href');
    if (href != null) return _anonFilesContentUri(origin, href);

    if (!html.contains('setAttribute(t[s],basePath)')) return null;
    final tables = RegExp(
      r''',u=(\{[^{}]{1,24576}\}),o=(\[\[[^;]{1,12288}?\]\]),l="",i=\[\];o\.sort\(function\(e,t\)\{return e\[1\]-t\[1\]\}\);for\(n=0;n<o\.length;n\+\+\)\{c=o\[n\]\[0\],a=d\[h\]\(u\[c\]\),i=\[\];for\(t=0;t<a\.length;t\+\+\)i\[t\]=a\.charCodeAt\(t\)\^(\d{1,3})\+t\+o\[n\]\[1\];l\+=String\.fromCharCode\.apply\(0,i\)\}''',
    ).allMatches(html).toList();
    if (tables.length != 1) return null;
    final table = tables.single;
    final mask = int.parse(table[3]!);
    if (mask > 255) return null;
    // These are JSON-compatible literals with unquoted identifier keys. Only
    // quote keys; jsonDecode rejects calls, expressions and escaped JS syntax.
    final pieces = jsonDecode(
      table[1]!.replaceAllMapped(
        RegExp(r'([,{])([A-Za-z_][A-Za-z0-9_]*):'),
        (m) => '${m[1]}"${m[2]}":',
      ),
    );
    final order = jsonDecode(table[2]!);
    if (pieces is! Map ||
        order is! List ||
        order.isEmpty ||
        order.length > 128 ||
        pieces.length != order.length) {
      return null;
    }
    final ordered = <int, String>{};
    final usedKeys = <String>{};
    for (final row in order) {
      if (row is! List ||
          row.length != 2 ||
          row[0] is! String ||
          row[1] is! int) {
        return null;
      }
      final key = row[0] as String;
      final index = row[1] as int;
      final encoded = pieces[key];
      if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(key) ||
          !usedKeys.add(key) ||
          index < 0 ||
          index >= order.length ||
          ordered.containsKey(index) ||
          encoded is! String ||
          encoded.length > 128 ||
          !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(encoded)) {
        return null;
      }
      ordered[index] = encoded;
    }
    final decoded = <int>[];
    for (var index = 0; index < order.length; index++) {
      final bytes = base64Decode(ordered[index]!);
      for (var offset = 0; offset < bytes.length; offset++) {
        final value = bytes[offset] ^ (mask + offset + index);
        if (value <= 32 || value > 126 || decoded.length >= 2048) return null;
        decoded.add(value);
      }
    }
    return _anonFilesContentUri(origin, String.fromCharCodes(decoded));
  } catch (_) {
    // Host format changes are unsupported, not a reason to run its scripts.
    return null;
  }
}

Uri? _anonFilesContentUri(Uri origin, String value) {
  final uri = safePublicHttpsUri(origin.resolve(value).toString());
  if (uri == null || uri.port != 443) return null;
  final query = uri.queryParametersAll;
  if (uri.host != 'anonfilesnew.com' ||
      uri.path != '/content/v4' ||
      query.length != 1 ||
      query['s']?.length != 1 ||
      query['s']!.single.isEmpty ||
      query['s']!.single.length > 1800) {
    return null;
  }
  return uri;
}

String? _anonFilesHtmlAttribute(String attributes, String name) =>
    RegExp(
          '(?:^|\\s)${RegExp.escape(name)}\\s*=\\s*["\x27]([^"\x27]*)["\x27]',
          caseSensitive: false,
        )
        .firstMatch(attributes)
        ?.group(1)
        ?.replaceAll('&amp;', '&')
        .replaceAll('&#38;', '&');
