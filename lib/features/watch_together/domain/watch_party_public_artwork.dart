/// Only anonymous provider-owned artwork may be shared with room members.
String? watchPartyPublicCover(String? value) {
  if (value == null ||
      value.length > 1024 ||
      RegExp(r'[\s\x00-\x1f]').hasMatch(value)) {
    return null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.path.contains('\\') ||
      !const {
        's4.anilist.co',
        's.anilist.co',
        'img.anili.st',
        'cdn.myanimelist.net',
        'api-cdn.myanimelist.net',
        'media.kitsu.io',
        'media.kitsu.app',
      }.contains(uri.host.toLowerCase())) {
    return null;
  }
  return uri.toString();
}

String? watchPartyPublicTitle(String? value) {
  if (value == null) return null;
  final normalized = value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final result = StringBuffer();
  var length = 0;
  for (final rune in normalized.runes) {
    final units = rune > 0xffff ? 2 : 1;
    if (length + units > 160) break;
    result.writeCharCode(rune);
    length += units;
  }
  final text = result.toString().trim();
  return text.isEmpty ? null : text;
}
