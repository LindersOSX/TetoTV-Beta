/// A retryable outage affecting the airing calendar after both its primary
/// catalog and read-only backup were unavailable.
///
/// This error deliberately carries no request URL, query, media identifier,
/// account data, or provider response. It is safe to show in the UI and retain
/// in the on-device diagnostic history.
final class AiringCalendarUnavailableException implements Exception {
  const AiringCalendarUnavailableException();

  static const message =
      'The airing calendar and its read-only backup are temporarily '
      'unavailable. Please try again shortly.';

  @override
  String toString() => message;
}

/// A recoverable details lookup failure after the primary catalog and both
/// identity-checked, read-only backups failed. No private provider data is kept.
final class AnimeDetailsUnavailableException implements Exception {
  const AnimeDetailsUnavailableException();

  static const message =
      'Show information is temporarily unavailable. Check your connection '
      'and try again shortly.';

  @override
  String toString() => message;
}

/// Only known operational catalog failures may opt out of handled-crash
/// delivery. Unexpected StateError/TypeError failures remain reportable.
abstract interface class RecoverableCatalogFailure implements Exception {
  bool get isExpectedServiceFailure;
}

enum CatalogCollectionSurface {
  trending,
  seasonal,
  search,
  discover,
  studio,
  staff,
}

/// Exhausted read-only collection lookups, carrying no provider payloads.
final class CatalogCollectionUnavailableException
    implements RecoverableCatalogFailure {
  const CatalogCollectionUnavailableException(this.surface);

  final CatalogCollectionSurface surface;

  @override
  bool get isExpectedServiceFailure => true;

  @override
  String toString() => switch (surface) {
    CatalogCollectionSurface.staff =>
      'Staff titles and their read-only backup are temporarily unavailable. '
          'Please try again shortly.',
    CatalogCollectionSurface.studio =>
      'Studio titles and their read-only backup are temporarily unavailable. '
          'Please try again shortly.',
    _ =>
      'The catalog and its read-only backups are temporarily unavailable. '
          'Please try again shortly.',
  };
}
