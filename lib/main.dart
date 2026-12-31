import 'dart:async';
import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/app/app.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';
import 'package:anime_tv/core/diagnostics/diagnostic_stack.dart';
import 'package:anime_tv/core/legal/bundled_licenses.dart';
import 'package:anime_tv/core/performance/performance_monitor.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/desktop_runtime.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/core/platform/startup_device_classification.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/windows_app_storage.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:anime_tv/features/settings/application/theme_studio_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Resolve an imported setup before loading themes, account sessions or any
  // reporting/network provider. A failed recovery never boots mixed accounts.
  try {
    if (PlatformCapabilities.windows) {
      await WindowsAppStorage().applyPendingReset();
      await WindowsWindowState().restore();
    }
    await initializeDesktopDatabase();
    await SettingsBackupService(
      storage: const FlutterSecureStorage(),
      database: () => TetoTvDatabase.instance.database,
      extensions: FeatureAvailability.extensionCatalogs
          ? settingsExtensionBridgeForPlatform()
          : null,
      allowPluginTransfers: FeatureAvailability.extensionCatalogs,
    ).applyPendingAtStartup();
  } catch (_) {
    runApp(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 44,
                        color: AppColors.accentBright,
                      ),
                      const SizedBox(height: 16),
                      const LocalizedText(
                        'TetoTV settings recovery',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const LocalizedText(
                        'TetoTV could not finish restoring your local settings. Your recovery data is kept on this device. Retry, or close the app and try again. Accounts will not connect until recovery finishes.',
                      ),
                      const SizedBox(height: 20),
                      TetoPanelButton(
                        autofocus: true,
                        action: TetoPanelAction(
                          label: 'Retry recovery',
                          icon: Icons.refresh_rounded,
                          onPressed: main,
                          primary: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TetoPanelButton(
                        action: TetoPanelAction(
                          label: 'Close TetoTV',
                          icon: Icons.close_rounded,
                          onPressed: () => PlatformCapabilities.windows
                              ? WindowsDesktopBridge.channel.invokeMethod<void>(
                                  'closeApplication',
                                )
                              : SystemNavigator.pop(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  registerBundledThirdPartyLicenses();
  FlutterError.onError = (details) {
    // Full framework exceptions can contain signed media URLs supplied by a
    // decoder or network stack. Keep rich console output for development, but
    // rely on the redacted on-device diagnostics store in release builds.
    if (kDebugMode) FlutterError.presentError(details);
    unawaited(
      TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'flutter',
        severity: diagnosticSeverityForGlobalError(details.exception),
        message: details.exceptionAsString(),
        details: redactDiagnosticStack(
          '${diagnosticErrorCategory(details.exception, frameworkLibrary: details.library)}\n'
          '${details.stack ?? ''}',
        ),
      ),
    );
    unawaited(
      recordAnonymousCrash(
        kind: 'flutter',
        error: details.exception,
        stack: details.stack,
        frameworkLibrary: details.library,
      ),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(
      TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'platform',
        severity: diagnosticSeverityForGlobalError(error),
        message: error,
        details: redactDiagnosticStack(
          '${diagnosticErrorCategory(error)}\n$stack',
        ),
      ),
    );
    unawaited(
      recordAnonymousCrash(kind: 'platform', error: error, stack: stack),
    );
    return true;
  };
  MediaKit.ensureInitialized();
  PerformanceMonitor.instance.start();
  final themeControllerFuture = preloadThemeStudioController();
  final startupView = PlatformDispatcher.instance.implicitView;
  final fallbackTelevision = inferStartupTelevisionFromViewport(
    platform: defaultTargetPlatform,
    physicalSize: startupView?.physicalSize ?? Size.zero,
    devicePixelRatio: startupView?.devicePixelRatio ?? 0,
  );
  final deviceClassification = PlatformCapabilities.windows
      ? StartupDeviceClassification(initialCategory: _windowsDeviceCategory())
      : await startDeviceClassification(
          loadDeviceCategory: ({required refresh}) =>
              AndroidTvBridge.instance.getDeviceCategory(refresh: refresh),
        );
  final themeController = await themeControllerFuture;
  runApp(
    ProviderScope(
      observers: [AnonymousHandledErrorObserver()],
      overrides: [
        startupDeviceCategoryProvider.overrideWith(
          (_) => deviceClassification.initialCategory,
        ),
        startupTelevisionFallbackProvider.overrideWithValue(fallbackTelevision),
        themeStudioControllerProvider.overrideWith((_) => themeController),
      ],
      child: _StartupDeviceCategoryCorrection(
        lateCategory: deviceClassification.lateCategory,
        child: const TetoTvApp(),
      ),
    ),
  );
}

class _StartupDeviceCategoryCorrection extends ConsumerStatefulWidget {
  const _StartupDeviceCategoryCorrection({
    required this.lateCategory,
    required this.child,
  });

  final Future<AndroidDeviceCategory>? lateCategory;
  final Widget child;

  @override
  ConsumerState<_StartupDeviceCategoryCorrection> createState() =>
      _StartupDeviceCategoryCorrectionState();
}

class _StartupDeviceCategoryCorrectionState
    extends ConsumerState<_StartupDeviceCategoryCorrection>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    if (PlatformCapabilities.windows) WidgetsBinding.instance.addObserver(this);
    unawaited(_applyLateCategory());
  }

  @override
  void didChangeMetrics() {
    if (!PlatformCapabilities.windows) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(startupDeviceCategoryProvider.notifier).state =
            _windowsDeviceCategory();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _applyLateCategory() async {
    final category =
        await (widget.lateCategory ??
            Future.value(AndroidDeviceCategory.unknown));
    if (!mounted || category == AndroidDeviceCategory.unknown) return;
    ref.read(startupDeviceCategoryProvider.notifier).state = category;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

AndroidDeviceCategory _windowsDeviceCategory() {
  final view = PlatformDispatcher.instance.implicitView;
  final size = view == null
      ? const Size(1280, 720)
      : view.physicalSize / view.devicePixelRatio;
  return size.width >= 900 && size.height >= 450
      ? AndroidDeviceCategory.television
      : AndroidDeviceCategory.mobile;
}
