import 'aniyomi_repository_models.dart';
import 'package:anime_tv/core/preferences/source_audio_support.dart';

enum AniyomiCatalogInstallFilter { all, notInstalled, installed }

SourceAudioSupport aniyomiCatalogAudioSupport(
  AniyomiRepositoryExtension extension,
  Map<String, SourceAudioSupport> inspected,
) => mergeSourceAudioSupport([
  extension.audioSupport,
  inspected[extension.identityKey] ?? SourceAudioSupport.notReported,
]);

/// View filters never change source approvals or execution permissions.
class AniyomiCatalogFilters {
  const AniyomiCatalogFilters({
    this.installState = AniyomiCatalogInstallFilter.all,
    this.hideAdult = false,
    this.hideUnavailable = false,
  });

  final AniyomiCatalogInstallFilter installState;
  final bool hideAdult;
  final bool hideUnavailable;
  int get activeCount =>
      (installState == AniyomiCatalogInstallFilter.all ? 0 : 1) +
      (hideAdult ? 1 : 0) +
      (hideUnavailable ? 1 : 0);

  AniyomiCatalogFilters copyWith({
    AniyomiCatalogInstallFilter? installState,
    bool? hideAdult,
    bool? hideUnavailable,
  }) => AniyomiCatalogFilters(
    installState: installState ?? this.installState,
    hideAdult: hideAdult ?? this.hideAdult,
    hideUnavailable: hideUnavailable ?? this.hideUnavailable,
  );
}

bool aniyomiCatalogEntryAvailable(AniyomiRepositoryExtension extension) =>
    !extension.isTorrent &&
    (extension.kind == AniyomiMediaKind.anime
            ? const {'14', '16', '17'}
            : const {'1.4', '1.5', '1.6'})
        .contains(extension.extensionLib);

/// Catalog-only language grouping. Regional tags such as pt-BR/pt-PT share
/// one picker option; the original repository metadata remains untouched.
String aniyomiCatalogLanguageCode(String value) {
  final normalized = value.trim().toLowerCase().replaceAll('_', '-');
  if (normalized.isEmpty || normalized == 'unknown') return 'unknown';
  if (normalized == 'all' || normalized == 'multi') return 'all';
  return normalized.split('-').first;
}

/// A multilingual APK can declare individual source languages. Include those
/// without assuming that an unspecified `all` source supports every language.
Set<String> aniyomiCatalogExtensionLanguages(
  AniyomiRepositoryExtension extension,
) => {
  aniyomiCatalogLanguageCode(extension.language),
  for (final source in extension.sources)
    aniyomiCatalogLanguageCode(source.language),
};

List<String> aniyomiCatalogLanguages(
  Iterable<AniyomiRepositoryExtension> catalog, {
  required bool mangaEnabled,
}) =>
    catalog
        .where(
          (extension) =>
              mangaEnabled || extension.kind != AniyomiMediaKind.manga,
        )
        .expand(aniyomiCatalogExtensionLanguages)
        .toSet()
        .toList()
      ..sort();

/// Filtering is a local view only: no installation, approval, source discovery,
/// playback language, or persisted preference is changed here.
List<AniyomiRepositoryExtension> filterAniyomiCatalog(
  Iterable<AniyomiRepositoryExtension> catalog, {
  required bool mangaEnabled,
  String? language,
  String query = '',
  AniyomiCatalogFilters filters = const AniyomiCatalogFilters(),
  Set<String> installedIds = const {},
  SourceAudioFilter audioFilter = SourceAudioFilter.all,
  Map<String, SourceAudioSupport> inspectedAudioSupport = const {},
}) {
  final selected = language == null
      ? null
      : aniyomiCatalogLanguageCode(language);
  final searchTerms = query.trim().toLowerCase().split(RegExp(r'\s+'));
  return catalog
      .where((extension) {
        if (audioFilter != SourceAudioFilter.all &&
            (extension.kind != AniyomiMediaKind.anime ||
                !audioFilter.matches(
                  aniyomiCatalogAudioSupport(extension, inspectedAudioSupport),
                ))) {
          return false;
        }
        if (!mangaEnabled && extension.kind == AniyomiMediaKind.manga) {
          return false;
        }
        final installed = installedIds.contains(extension.identityKey);
        if (filters.installState == AniyomiCatalogInstallFilter.installed &&
            !installed) {
          return false;
        }
        if (filters.installState == AniyomiCatalogInstallFilter.notInstalled &&
            installed) {
          return false;
        }
        if (filters.hideAdult && extension.isNsfw) return false;
        if (filters.hideUnavailable &&
            !aniyomiCatalogEntryAvailable(extension)) {
          return false;
        }
        if (selected != null &&
            !aniyomiCatalogExtensionLanguages(extension).contains(selected)) {
          return false;
        }
        final searchable =
            '${extension.name} ${extension.packageName} ${extension.language} ${extension.sources.map((source) => '${source.name} ${source.language}').join(' ')}'
                .toLowerCase();
        return searchTerms.every(searchable.contains);
      })
      .toList(growable: false);
}
