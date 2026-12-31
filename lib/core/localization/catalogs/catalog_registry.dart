import 'advanced_diagnostics_strings.dart';
import 'aniyomi_strings.dart';
import 'catalog_credits_strings.dart';
import 'common_strings.dart';
import 'device_calibration_strings.dart';
import 'experimental_features_strings.dart';
import 'home_strings.dart';
import 'http_addon_strings.dart';
import 'interface_cleanup_strings.dart';
import 'latest_releases_strings.dart';
import 'library_strings.dart';
import 'local_tools_strings.dart';
import 'manga_backup_strings.dart';
import 'manga_library_strings.dart';
import 'manga_reader_strings.dart';
import 'manga_tracking_strings.dart';
import 'playback_strings.dart';
import 'service_health_strings.dart';
import 'settings_strings.dart';
import 'source_setup_strings.dart';
import 'windows_polish_strings.dart';
import 'windows_strings.dart';

/// One pure-Dart registry for both the runtime and the standalone coverage audit.
/// Preserve order: later catalogs have the same override priority as the UI.
final translationCatalogs =
    List<Map<String, Map<String, String>>>.unmodifiable([
      aniyomiTranslations,
      advancedDiagnosticsTranslations,
      commonTranslations,
      catalogCreditsTranslations,
      latestReleasesTranslations,
      httpAddonTranslations,
      windowsTranslations,
      deviceCalibrationTranslations,
      windowsPolishTranslations,
      experimentalFeaturesTranslations,
      homeTranslations,
      libraryTranslations,
      mangaReaderTranslations,
      mangaBackupTranslations,
      mangaLibraryTranslations,
      mangaTrackingTranslations,
      playbackTranslations,
      settingsTranslations,
      localToolsTranslations,
      sourceSetupTranslations,
      serviceHealthTranslations,
      interfaceCleanupTranslations,
    ]);
