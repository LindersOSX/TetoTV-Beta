import 'package:anime_tv/core/diagnostics/crash_diagnostic_attachment.dart';
import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/storage/storage_providers.dart';
import 'package:anime_tv/features/settings/application/advanced_diagnostics_context.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// No service refresh, source search, account vault or network probes. A fatal
/// process cannot run Dart; on restart we combine durable history with clearly
/// labeled current runtime state instead of pretending it is a crash-time dump.
final crashDiagnosticsCollectorProvider = Provider<CrashDiagnosticsCollector>((
  ref,
) {
  return (trigger) async {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final runtime = captureAdvancedDiagnosticsState(
      ref.container,
      media: views.isEmpty
          ? const MediaQueryData()
          : MediaQueryData.fromView(views.first),
    );
    final database = ref.read(tetoTvDatabaseProvider);
    final bridge = AndroidTvBridge.instance;
    final values = await Future.wait<Object>([
      database.diagnosticsSnapshot(),
      (() async => loadAdvancedMangaDiagnostics(
        await database.database,
      ))().catchError(
        (_) => <String, Object?>{
          'available': false,
          'reason': 'collection_failed',
        },
      ),
      bridge.getRecentLocalCrashSummaries().catchError(
        (_) => const LocalCrashSummaryHistory.empty(),
      ),
      bridge.getAppVersion(),
      bridge.getDeviceProfile(),
      bridge.isTelevision(),
    ]);
    final crashes = values[2] as LocalCrashSummaryHistory;
    return buildRedactedDiagnosticsText(
      version: values[3] as AppVersionInfo,
      profile: values[4] as TvDeviceProfile,
      isTelevision: values[5] as bool,
      generatedAt: DateTime.now(),
      diagnostics: attachRecentCrashSummaries(
        values[0] as Map<String, Object?>,
        crashes.summaries,
        sourceDroppedOutsideWindow: crashes.droppedOutsideWindow,
        sourceDroppedForCapacity: crashes.droppedForCapacity,
        sourceExitHistory: crashes.exitHistory,
      ),
      advancedContext: {...runtime, 'mangaStorage': values[1]},
      automaticCrashContext: trigger.toJson(),
    );
  };
});
