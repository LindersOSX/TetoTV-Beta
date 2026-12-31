/// Filters already-loaded library metadata only. Queries are never persisted,
/// sent to a provider, or matched against playback URLs or credentials.
class DownloadLibrarySearch {
  DownloadLibrarySearch(String query)
    : _terms = _normalize(
        query,
      ).split(' ').where((term) => term.isNotEmpty).toList();

  final List<String> _terms;

  bool get isEmpty => _terms.isEmpty;

  bool matches(Iterable<String?> labels) {
    if (isEmpty) return true;
    final text = _normalize(labels.whereType<String>().join(' '));
    return _terms.every(text.contains);
  }

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[\s._\-\[\]()]+'), ' ').trim();
}
