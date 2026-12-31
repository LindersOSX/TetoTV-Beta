/// Expected cancellation when a viewer leaves or supersedes a web search.
class WebProviderSearchCancelled implements Exception {
  const WebProviderSearchCancelled();

  @override
  String toString() => 'Web provider search cancelled.';
}
