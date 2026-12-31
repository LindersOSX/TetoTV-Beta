/// Dropbox documents `dl=1` for public file shares. Restrict the rewrite to
/// file-shaped links on Dropbox itself; folders and arbitrary web pages aren't
/// download targets. The caller must still validate every HTTPS destination.
Uri publicFileDownloadUrl(Uri uri) {
  if (uri.scheme != 'https' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      !const {'dropbox.com', 'www.dropbox.com'}.contains(uri.host)) {
    return uri;
  }
  final segments = uri.pathSegments;
  final shareToken = switch (segments) {
    ['s', final token, final name] when name.isNotEmpty => token,
    ['scl', 'fi', final token, final name] when name.isNotEmpty => token,
    _ => null,
  };
  if (shareToken == null ||
      !RegExp(r'^[A-Za-z0-9_-]{6,160}$').hasMatch(shareToken)) {
    return uri;
  }
  final parameters = uri.queryParametersAll;
  if (parameters['dl']?.length == 1 &&
      parameters['dl']!.single == '1' &&
      !parameters.containsKey('raw')) {
    return uri;
  }
  return uri.replace(
    queryParameters: {
      for (final entry in parameters.entries)
        if (entry.key != 'dl' && entry.key != 'raw') entry.key: entry.value,
      'dl': '1',
    },
  );
}
