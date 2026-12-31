/// Source availability for the current release. Resuming a paused feature
/// requires a source change and a new build. Saved preferences and data are kept.
abstract final class FeatureAvailability {
  static const webStreams = true;
  static const manga = false;
  static const seanime = false;

  static const aniyomi = false;
  static const seanimeSources = seanime && (webStreams || manga);
  static const extensionCatalogs = aniyomi || seanimeSources;
}
