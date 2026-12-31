/// Resolves a small, deterministic subset of HLS variable substitutions.
///
/// Each instance belongs to exactly one manifest. Definitions are literal,
/// relative path components declared before use. Nothing is inherited from
/// another playlist or taken from the request URL, headers, or environment.
/// The caller must still validate every expanded reference with the ordinary
/// public HTTPS resolver and network policy.
class HlsStaticUriVariables {
  static const int _maximumDefinitions = 32;
  static const int _maximumValueLength = 512;
  static const int _maximumUriLength = 2048;
  static final RegExp _declaration = RegExp(
    r'^#EXT-X-DEFINE:(?:NAME="([^"]*)",VALUE="([^"]*)"|VALUE="([^"]*)",NAME="([^"]*)")$',
  );
  static final RegExp _name = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final RegExp _path = RegExp(r'^[A-Za-z0-9._/-]+$');
  static final RegExp _reference = RegExp(r'\{\$([A-Za-z0-9_-]{1,64})\}');
  static final RegExp _controls = RegExp(r'[\x00-\x1f\x7f]');
  static final RegExp _queryOrFragment = RegExp(r'[?#]');

  final Map<String, String> _definitions = {};

  static bool hasVariableReference(String value) => value.contains(r'{$');

  void declare(String line) {
    // Keep parsing and storage bounded independently of the manifest budget.
    final match = line.length <= 640 ? _declaration.firstMatch(line) : null;
    if (match == null || match.end != line.length) {
      throw const FormatException(
        'The HLS variable declaration is unsupported.',
      );
    }
    final name = (match.group(1) ?? match.group(4))!;
    final value = (match.group(2) ?? match.group(3))!;
    if (!_name.hasMatch(name) ||
        _controls.hasMatch(name) ||
        value.length > _maximumValueLength ||
        !_path.hasMatch(value) ||
        _controls.hasMatch(value) ||
        value.split('/').any(_unsafeRelativeComponent) ||
        _definitions.containsKey(name) ||
        _definitions.length >= _maximumDefinitions) {
      throw const FormatException(
        'The HLS variable declaration is unsupported.',
      );
    }
    _definitions[name] = value;
  }

  String expandUri(String raw) {
    // Ordinary URI handling remains wholly owned by the proxy's existing
    // resolver. This helper does not reinterpret or normalize those inputs.
    if (!hasVariableReference(raw)) return raw;

    if (raw.length > _maximumUriLength ||
        raw != raw.trim() ||
        _controls.hasMatch(raw)) {
      throw const FormatException('The HLS variable URI is unsupported.');
    }
    final suffixStart = raw.indexOf(_queryOrFragment);
    final pathEnd = suffixStart < 0 ? raw.length : suffixStart;
    final suffix = raw.substring(pathEnd);
    if (hasVariableReference(suffix)) {
      throw const FormatException('The HLS variable URI is unsupported.');
    }

    final beforeSuffix = raw.substring(0, pathEnd);
    if (beforeSuffix.contains(r'\')) {
      throw const FormatException('The HLS variable URI is unsupported.');
    }
    var pathStart = 0;
    final authorityStart = beforeSuffix.startsWith('https://')
        ? 'https://'.length
        : beforeSuffix.startsWith('//')
        ? 2
        : 0;
    if (authorityStart > 0) {
      pathStart = beforeSuffix.indexOf('/', authorityStart);
      if (pathStart <= authorityStart ||
          hasVariableReference(beforeSuffix.substring(0, pathStart))) {
        throw const FormatException('The HLS variable URI is unsupported.');
      }
    } else {
      // Do not let substitutions form a scheme. For relative URI references,
      // a colon cannot occur in the first path segment.
      final slash = beforeSuffix.indexOf('/');
      final first = slash < 0 ? beforeSuffix : beforeSuffix.substring(0, slash);
      if (first.contains(':')) {
        throw const FormatException('The HLS variable URI is unsupported.');
      }
    }

    final path = beforeSuffix.substring(pathStart);
    // Ambiguous separators/percent escapes are deliberately outside this
    // subset: an expansion may not manufacture an encoded URI delimiter.
    if (path.contains('%')) {
      throw const FormatException('The HLS variable URI is unsupported.');
    }
    final output = StringBuffer(beforeSuffix.substring(0, pathStart));
    void append(String piece) {
      if (output.length + piece.length > _maximumUriLength) {
        throw const FormatException('The HLS variable URI is unsupported.');
      }
      output.write(piece);
    }

    var cursor = 0;
    for (final match in _reference.allMatches(path)) {
      append(path.substring(cursor, match.start));
      final value = _definitions[match.group(1)];
      if (value == null) {
        throw const FormatException('The HLS variable URI is unsupported.');
      }
      append(value);
      cursor = match.end;
    }
    append(path.substring(cursor));
    final expandedPath = output.toString().substring(pathStart);
    if (hasVariableReference(expandedPath) ||
        expandedPath.split('/').any((value) => value == '.' || value == '..')) {
      throw const FormatException('The HLS variable URI is unsupported.');
    }
    append(suffix);
    return output.toString();
  }

  static bool _unsafeRelativeComponent(String value) =>
      value.isEmpty || value == '.' || value == '..';
}
