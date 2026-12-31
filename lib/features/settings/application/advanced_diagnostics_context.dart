import 'dart:io';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/features/aniyomi/application/aniyomi_controller.dart';
import 'package:anime_tv/features/manga/application/manga_extension_controller.dart';
import 'package:anime_tv/features/manga/application/manga_hub_controller.dart';
import 'package:anime_tv/features/manga/application/manga_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Allowlisted technical state only. Merely collecting a report must not
/// initialize dormant services, fetch catalogs, resume downloads or read vaults.
Map<String, Object?> captureAdvancedDiagnosticsContext(
  ProviderContainer container,
  BuildContext context,
) {
  return captureAdvancedDiagnosticsState(
    container,
    media: MediaQuery.of(context),
  );
}

/// Also usable after a recovered crash, without a mounted settings screen.
Map<String, Object?> captureAdvancedDiagnosticsState(
  ProviderContainer container, {
  required MediaQueryData media,
}) {
  final cache = PaintingBinding.instance.imageCache;
  final p = container.exists(settingsPreferencesProvider)
      ? container.read(settingsPreferencesProvider)
      : null;
  final r = container.exists(mangaReaderPreferencesProvider)
      ? container.read(mangaReaderPreferencesProvider)
      : null;
  final a =
      FeatureAvailability.aniyomi && container.exists(aniyomiControllerProvider)
      ? container.read(aniyomiControllerProvider)
      : null;
  final e =
      FeatureAvailability.manga &&
          container.exists(mangaExtensionControllerProvider)
      ? container.read(mangaExtensionControllerProvider)
      : null;
  final h =
      FeatureAvailability.manga && container.exists(mangaHubControllerProvider)
      ? container.read(mangaHubControllerProvider)
      : null;
  return {
    'schema': 'tetotv-advanced-context-v1',
    'coverage': {
      'historyHours': 48,
      'runtimeState': 'only-already-initialized-services',
      'rawNetworkBodiesIncluded': false,
      'credentialsIncluded': false,
      'mediaFilesIncluded': false,
      'fullFilesystemIncluded': false,
      'limits':
          'Bounded local history only; previously removed data cannot be recovered. Check reportCompleteness for size reductions.',
    },
    'runtime': {
      'dartVersion': Platform.version,
      'platform': Platform.operatingSystem,
      'logicalWidth': media.size.width,
      'logicalHeight': media.size.height,
      'pixelRatio': media.devicePixelRatio,
      'textScale': media.textScaler.scale(1),
      'orientation': media.orientation.name,
      'safeInsets': [
        media.padding.left,
        media.padding.top,
        media.padding.right,
        media.padding.bottom,
      ],
      'accessibleNavigation': media.accessibleNavigation,
      'disableAnimations': media.disableAnimations,
      'imageCacheBytes': cache.currentSizeBytes,
      'imageCacheMaximumBytes': cache.maximumSizeBytes,
      'imageCacheEntries': cache.currentSize,
      'imageCacheLiveEntries': cache.liveImageCount,
      'imageCachePendingEntries': cache.pendingImageCount,
    },
    'settingsAvailable': p != null,
    if (p != null)
      'settings': {
        'loaded': p.loaded,
        'interfaceLanguage': p.interfaceLanguage.name,
        'interfaceMode': p.interfaceMode.name,
        'thumbnailScale': p.thumbnailScale,
        'interfaceScale': p.interfaceScale,
        'contentDensity': p.effectiveContentDensityScale,
        'homeLayoutCompactness': p.effectiveHomeLayoutCompactness,
        'navigationChromeScale': p.effectiveNavigationChromeScale,
        'expandNavigationLabelsOnFocus': p.expandNavigationLabelsOnFocus,
        'reduceMotion': p.reduceMotion,
        'blurEffectsEnabled': p.blurEffectsEnabled,
        'useBuiltInKeyboard': p.useBuiltInKeyboard,
        'showCardSubtitles': p.showCardSubtitles,
        'showPosterMetadata': p.showPosterMetadata,
        'showHero': p.showHero,
        'topNavigationOrder': p.topNavigationOrder.map((v) => v.name).toList(),
        'mangaReaderEnabled': p.mangaReaderEnabled,
        'offlineDownloadsEnabled': p.offlineDownloadsEnabled,
        'debridStreamsEnabled': p.debridStreamsEnabled,
        'webStreamsEnabled': p.webStreamsEnabled,
        'directTorrentStreamingEnabled': p.directTorrentStreamingEnabled,
        'preferredPlayer': p.preferredPlayer.name,
        'media3SurfaceViewEnabled': p.media3SurfaceViewEnabled,
        'externalPlayerEnabled': p.externalPlayerEnabled,
        'seekBackSeconds': p.seekBackSeconds,
        'seekForwardSeconds': p.seekForwardSeconds,
        'autoSkipIntros': p.autoSkipIntros,
        'autoSkipOutros': p.autoSkipOutros,
        'preferredAudio': p.preferredAudio.name,
        'preferredAudioLanguage': p.preferredAudioLanguage,
        'preferredCaptionMode': p.preferredCaptionMode.name,
        'preferredCaptionLanguage': p.preferredCaptionLanguage,
        'captionTextSize': p.captionTextSize,
        'captionTextColor': p.captionTextColor,
        'captionBackgroundColor': p.captionBackgroundColor,
        'captionOutlineWidth': p.captionOutlineWidth,
        'captionOutlineColor': p.captionOutlineColor,
        'webStreamQuality': p.webStreamQuality.name,
        'streamSourcePriority': p.streamSourcePriority.name,
        'autoPickSourceEnabled': p.autoPickSourceEnabled,
        'autoPickSourcePriority': p.effectiveAutoPickSourcePriority
            .map((v) => v.name)
            .toList(),
        'autoPickQualityPriority': p.effectiveAutoPickQualityPriority
            .map((v) => v.name)
            .toList(),
        'trackerUpdateThreshold': p.trackerUpdateThreshold.name,
        'anonymousCrashReportingEnabled': p.anonymousCrashReportingEnabled,
        'anonymousUsageCountEnabled': p.anonymousUsageCountEnabled,
      },
    'readerPreferencesAvailable': r != null,
    if (r != null)
      'readerPreferences': {
        'loaded': r.loaded,
        'mode': r.mode.name,
        'direction': r.direction.name,
        'spreadMode': r.spreadMode.name,
        'pageFit': r.pageFit.name,
        'background': r.background.name,
        'pageGap': r.pageGap,
        'sidePadding': r.sidePadding,
        'webtoonGap': r.webtoonGap,
        'dimAmount': r.dimAmount,
        'warmth': r.warmth,
        'grayscale': r.grayscale,
        'invertColors': r.invertColors,
        'showPageNumber': r.showPageNumber,
        'doubleTapZoom': r.doubleTapZoom,
        'tapZoneLayout': r.tapZoneLayout.name,
        'invertTapZones': r.invertTapZones,
        'preloadPages': r.preloadPages,
        'coverStartsAlone': r.coverStartsAlone,
        'invertDoublePages': r.invertDoublePages,
        'tapZonesEnabled': r.tapZonesEnabled,
        'bookAnimationEnabled': r.bookAnimationEnabled,
        'keepScreenAwake': r.keepScreenAwake,
        'discordPresenceEnabled': r.showDiscordTitle,
      },
    'aniyomiStateAvailable': a != null,
    if (a != null)
      'aniyomi': {
        'available': a.available,
        'busy': a.busy,
        'discovering': a.discovering,
        'repositoryCount': a.repositories.length,
        'catalogCount': a.catalog.length,
        'approvedExtensionCount': a.approved.length,
        'sourceCount': a.sources.length,
        'omittedSources': (a.sources.length - 256).clamp(0, 0x7fffffff),
        'sources': [
          for (final s in a.sources.take(256))
            {
              'extension': s.extensionId,
              'name': s.name,
              'kind': s.kind.name,
              'language': s.language,
              'apiVersion': s.apiVersion,
              'extensionVersion': s.extensionVersion,
              'extensionVersionCode': s.extensionVersionCode,
            },
        ],
        'readiness': [
          for (final entry in a.readiness.entries.take(256))
            {
              'extension': entry.key,
              'stage': entry.value.stage.name,
              'sourceCount': entry.value.sourceCount,
              'reason': entry.value.failure?.code,
            },
        ],
      },
    'mangaSearchStateAvailable': e != null,
    if (e != null)
      'mangaSearch': {
        'searching': e.searching,
        'searchTextLength': e.query.length,
        'enabledSourceCount': e.enabledSources.length,
        'resultCount': e.results.length,
        'failureCount': e.failures.length,
        'failures': [
          for (final entry in e.failures.entries.take(256))
            {'source': entry.key, 'reason': entry.value},
        ],
      },
    'mangaHubStateAvailable': h != null,
    if (h != null)
      'mangaHub': {
        'loading': h.isLoading,
        'sourceCount': h.sources.length,
        'libraryEntryCount': h.library.length,
        'downloadCount': h.downloads.length,
        'visiblePublicationCount': h.visiblePublications.length,
        'hasError': h.error != null,
      },
  };
}
