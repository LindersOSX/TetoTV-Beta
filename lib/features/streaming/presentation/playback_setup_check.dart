import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/local_media/application/library_episode_source_service.dart';
import 'package:anime_tv/features/streaming/application/http_stream_addons_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/streaming/application/debrid_token_service.dart';
import 'package:anime_tv/features/streaming/application/episode_release_search_cache.dart';
import 'package:anime_tv/features/streaming/application/user_torrent_sources_controller.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PlaybackSetupSnapshot = ({
  bool debridEnabled,
  bool directEnabled,
  bool? savedDebrid,
  bool? hasManifest,
  bool webEnabled,
  bool? hasEnabledHttpAddon,
  bool? hasLocalMedia,
});

/// No provider search, torrent peer session, account refresh, or report upload.
final playbackSetupSnapshotProvider =
    FutureProvider.autoDispose<PlaybackSetupSnapshot>((ref) async {
      final settings = ref.read(settingsPreferencesProvider.notifier);
      final torrents = ref.read(userTorrentSourcesControllerProvider.notifier);
      final library = ref.read(libraryEpisodeSourceServiceProvider);
      final debrid = ref.read(debridTokenServiceProvider);
      Future<bool?> read(Future<bool> Function() operation) async {
        try {
          return await operation().timeout(const Duration(seconds: 3));
        } catch (_) {
          return null;
        }
      }

      // Keep each check independent if another service has an unreadable store.
      final results = await Future.wait([
        read(() async {
          await torrents.load();
          return ref.read(configuredReleaseSourceProvider) != null;
        }),
        read(() async {
          final stored = await Future.wait(
            DebridService.values.map(debrid.hasStoredToken),
          );
          return stored.any((value) => value);
        }),
        FeatureAvailability.webStreams
            ? read(() async {
                final controller = ref.read(httpStreamAddonsProvider.notifier);
                return (await controller.availableAddons()).isNotEmpty;
              })
            : Future<bool?>.value(false),
        read(() async {
          await library.loadConnections();
          return library.hasConnectedServer;
        }),
        read(() async {
          await settings.load();
          return true;
        }),
      ]);
      final preferences = ref.read(settingsPreferencesProvider);
      return (
        debridEnabled: preferences.debridStreamsEnabled,
        directEnabled: preferences.directTorrentStreamingEnabled,
        savedDebrid: results[1],
        hasManifest: results[0],
        webEnabled: preferences.webStreamsEnabled,
        hasEnabledHttpAddon: results[2],
        hasLocalMedia: results[3],
      );
    });

enum WebSetupObservation {
  returnedStreams,
  failedProviders,
  noProviders,
  noMatch,
}

Future<String?> showPlaybackSetupCheck(
  BuildContext context, {
  WebSetupObservation? webObservation,
  bool? directSupported,
}) => showTetoDialog<String>(
  context: context,
  builder: (dialogContext) => Consumer(
    builder: (context, ref, _) {
      final snapshot = ref.watch(playbackSetupSnapshotProvider);
      return TetoDialogPanel(
        title: 'Check my setup',
        icon: Icons.fact_check_outlined,
        message:
            'Shows saved setup and recent search results. It does not test playback or change your settings.',
        content: snapshot.when(
          data: (value) => _SetupStatus(
            snapshot: value,
            webObservation: webObservation,
            directSupported: directSupported,
          ),
          error: (_, _) =>
              const LocalizedText('Could not read the saved setup.'),
          loading: () => const Center(child: CircularProgressIndicator()),
        ),
        actions: [
          TetoPanelAction(
            label: 'Close',
            icon: Icons.close_rounded,
            primary: true,
            onPressed: () => Navigator.pop(dialogContext),
          ),
          TetoPanelAction(
            label: 'Open accounts',
            icon: Icons.person_outline_rounded,
            onPressed: () => Navigator.pop(
              dialogContext,
              '/settings/accounts?section=accounts',
            ),
          ),
          TetoPanelAction(
            label: 'Manage sources',
            icon: Icons.extension_outlined,
            onPressed: () =>
                Navigator.pop(dialogContext, '/settings/marketplace'),
          ),
          TetoPanelAction(
            label: 'Manage media sources',
            icon: Icons.video_library_outlined,
            onPressed: () =>
                Navigator.pop(dialogContext, '/settings/local-media'),
          ),
        ],
      );
    },
  ),
);

class _SetupStatus extends StatelessWidget {
  const _SetupStatus({
    required this.snapshot,
    this.webObservation,
    this.directSupported,
  });

  final PlaybackSetupSnapshot snapshot;
  final WebSetupObservation? webObservation;
  final bool? directSupported;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SetupStatusRow('Debrid streaming', switch ((
        snapshot.debridEnabled,
        snapshot.savedDebrid,
        snapshot.hasManifest,
      )) {
        (false, _, _) => 'Disabled in Settings',
        (_, false, _) => 'Link a debrid account.',
        (_, _, false) => 'Add a torrent manifest.',
        (_, true, true) => 'Account and manifest saved.',
        _ => 'Not checked',
      }),
      _SetupStatusRow('Direct torrent', switch ((
        snapshot.directEnabled,
        directSupported,
        snapshot.hasManifest,
      )) {
        (false, _, _) => 'Disabled in Settings',
        (_, false, _) => 'Unavailable on this device',
        (_, _, false) => 'Add a torrent manifest.',
        _ => 'Enabled; playback not tested.',
      }),
      if (FeatureAvailability.webStreams)
        _SetupStatusRow(
          'HTTP stream add-ons',
          !snapshot.webEnabled
              ? 'Disabled in Settings'
              : switch (webObservation) {
                  WebSetupObservation.returnedStreams =>
                    'Sources returned results for this episode.',
                  WebSetupObservation.failedProviders =>
                    'Some providers reported errors. Check source health.',
                  WebSetupObservation.noProviders =>
                    'No enabled web providers were found.',
                  WebSetupObservation.noMatch =>
                    'No web results for this episode.',
                  null when snapshot.hasEnabledHttpAddon == true =>
                    'HTTPS stream add-ons are enabled.',
                  null => 'Connect an HTTPS stream add-on in Manage sources.',
                },
        ),
      _SetupStatusRow('Local playback', switch (snapshot.hasLocalMedia) {
        true => 'A local file or personal library is saved.',
        false => 'No saved library. You can still open a local file.',
        null => 'Not checked',
      }),
    ],
  );
}

class _SetupStatusRow extends StatelessWidget {
  const _SetupStatusRow(this.title, this.message);
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocalizedText(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        LocalizedText(message),
      ],
    ),
  );
}
