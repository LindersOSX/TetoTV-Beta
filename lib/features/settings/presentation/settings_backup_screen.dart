import 'dart:convert';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/discord/domain/discord_minimum_age_confirmation.dart';
import 'package:anime_tv/features/discord/presentation/discord_minimum_age_confirmation_dialog.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/settings_config_downloader.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:anime_tv/features/settings/application/settings_import_restart.dart';
import 'package:anime_tv/features/settings/presentation/settings_import_restart_panel.dart';
import 'package:anime_tv/features/settings/presentation/local_tools_scaffold.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_repository_review.dart';
import 'package:anime_tv/features/settings/presentation/settings_config_review_panel.dart';
import 'package:anime_tv/features/settings/presentation/local_settings_transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final settingsBackupServiceProvider = Provider<SettingsBackupService>(
  (ref) => SettingsBackupService(
    storage: ref.watch(secureStorageProvider),
    database: () => TetoTvDatabase.instance.database,
    extensions: FeatureAvailability.extensionCatalogs
        ? settingsExtensionBridgeForPlatform()
        : null,
    allowPluginTransfers: FeatureAvailability.extensionCatalogs,
  ),
);

final settingsConfigDownloaderFactoryProvider =
    Provider<SettingsConfigDownloader Function()>(
      (ref) => SettingsConfigDownloader.new,
    );

class SettingsBackupScreen extends ConsumerStatefulWidget {
  const SettingsBackupScreen({
    this.importOnly = false,
    this.initialDocument,
    super.key,
  });
  final bool importOnly;
  final String? initialDocument;
  static const routePath = '/settings/backup-transfer';
  @override
  ConsumerState<SettingsBackupScreen> createState() =>
      _SettingsBackupScreenState();
}

enum _BackupMode { menu, export, import, downloadCode, review, staged }

class _SettingsBackupScreenState extends ConsumerState<SettingsBackupScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode(debugLabel: 'backup.config-code');
  final _backFocus = FocusNode(debugLabel: 'backup.back');
  final _downloadCancelFocus = FocusNode(debugLabel: 'backup.cancel-download');
  final _passwordFocus = FocusNode(debugLabel: 'backup.password');
  final _confirmFocus = FocusNode(debugLabel: 'backup.confirm-password');
  final _actionFocus = FocusNode(debugLabel: 'backup.action');
  final _configDetailsFocus = FocusNode(debugLabel: 'backup.config-details');
  final _presetFocus = FocusNode(debugLabel: 'backup.preset-preferences');
  final _reviewCancelFocus = FocusNode(debugLabel: 'backup.review-cancel');
  _BackupMode _mode = _BackupMode.menu;
  bool _busy = false;
  bool _staging = false;
  bool _protectFile = false;
  String? _envelope;
  String? _message;
  SettingsBackupPreview? _preview;
  SettingsBackupPreview? _reviewOriginal;
  bool _applyPresetPreferences = true;
  List<String> _savedExtensions = const [];
  bool _extensionsRestored = false;
  bool _configurationImport = false;
  SettingsConfigDownloader? _downloader;
  int _downloadRun = 0;
  double? _downloadProgress;
  final _downloadLinks = <Uri>[];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final service = ref.read(settingsBackupServiceProvider);
      try {
        final pending = await service.storage.read(
          key: SettingsBackupService.pendingKey,
        );
        final result = await service.storage.read(
          key: SettingsBackupService.resultKey,
        );
        final configurationRestored =
            await service.storage.read(
              key: SettingsBackupService.configurationResultKey,
            ) ==
            'true';
        final hints = await service.storage.read(
          key: SettingsBackupService.reinstallKey,
        );
        final extensionsRestored =
            await service.storage.read(
              key: SettingsBackupService.extensionsRestoredKey,
            ) ==
            'true';
        final hintData = hints == null ? null : jsonDecode(hints);
        final savedExtensions = hintData is List && hintData.length <= 4000
            ? [
                for (final row in hintData)
                  if (row is Map &&
                      row['id'] is String &&
                      (row['id'] as String).length <= 128)
                    row['id'] as String,
              ]
            : <String>[];
        if (mounted) {
          setState(() {
            _savedExtensions = savedExtensions;
            _extensionsRestored = extensionsRestored;
            if (pending != null) _mode = _BackupMode.staged;
            _message = result == 'restored'
                ? configurationRestored
                      ? 'Config merged. Your accounts, profiles and existing sources were kept. Missing extensions were added and newer installed plugins were preserved.'
                      : extensionsRestored
                      ? 'Settings, saved account links and included extensions were restored. Some providers may need a fresh sign-in. Android permissions stay on each device.'
                      : 'Settings and saved account links were restored. Review Manage sources to reinstall extensions. Some providers may need a fresh sign-in.'
                : result == 'rolledBack'
                ? 'The previous import was interrupted. Your original settings were recovered. You can try importing again.'
                : hints != null
                ? 'Previously imported extensions may need to be reinstalled in Manage sources.'
                : null;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(
            () =>
                _message = 'Saved backup status could not be read. Try again.',
          );
        }
      }
      if (mounted && widget.initialDocument != null) {
        await _chooseFile(initialDocument: widget.initialDocument);
      }
    });
  }

  @override
  void dispose() {
    _downloadRun++;
    _downloader?.cancel();
    _code.dispose();
    _codeFocus.dispose();
    _backFocus.dispose();
    _downloadCancelFocus.dispose();
    _password.dispose();
    _confirm.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    _actionFocus.dispose();
    _configDetailsFocus.dispose();
    _presetFocus.dispose();
    _reviewCancelFocus.dispose();
    super.dispose();
  }

  void _clearPasswords() {
    _password.clear();
    _confirm.clear();
  }

  Future<void> _showDetails() => showTetoDialog<void>(
    context: context,
    builder: (_) => TetoDialogPanel(
      title: 'Backup details',
      icon: Icons.privacy_tip_outlined,
      content: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LocalizedText(
            'Choose Receive on your new device, then Send on your old device. Select the nearby device and enter its six-digit code. No camera, link or password is needed. Transfers stay encrypted on your private network. Saved login tokens, profiles, appearance, shelves, playback, captions, manga preferences and source configuration are included.',
          ),
          SizedBox(height: 12),
          LocalizedText(
            'Local files are also available, with optional password protection. An unprotected file contains readable login tokens: anyone with the file may access your accounts. Keep it on your own devices or USB drive and delete it after transfer. TetoTV never uploads backups or sends them to Discord. Optional file passwords cannot be recovered.',
          ),
          SizedBox(height: 12),
          LocalizedText(
            FeatureAvailability.extensionCatalogs
                ? 'New backups include installed TetoTV extension code and its verified trust identities. Restore them only from your own trusted backup. Downloaded media, watch/read history, caches, logs, device calibration and Android/local-file permissions do not transfer. Some saved logins may require sign-in again.'
                : 'Backups transfer supported preferences and account links. Downloaded media, history, and device permissions stay on this device. Some saved logins may require sign-in again.',
          ),
        ],
      ),
      actions: [
        TetoPanelAction(
          label: 'Close',
          icon: Icons.close_rounded,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );

  Future<void> _showSavedExtensions() => showTetoDialog<void>(
    context: context,
    builder: (_) => TetoDialogPanel(
      title: 'Saved extensions',
      icon: Icons.extension_outlined,
      message: _extensionsRestored
          ? 'Included extension code and TetoTV trust approvals were restored after verification. Android permissions are not copied. Older backups may still require missing plugins to be reinstalled.'
          : 'Repositories were restored. Reinstall missing extensions in Manage sources. This older backup did not include extension code or trust approvals.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final id in _savedExtensions)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(id)),
        ],
      ),
      actions: [
        TetoPanelAction(
          label: 'Close',
          icon: Icons.close_rounded,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );

  Future<void> _showReviewDetails({
    required String title,
    required IconData icon,
    required Widget content,
    required FocusNode returnFocus,
    String? message,
  }) async {
    await showTetoDialog<void>(
      context: context,
      builder: (dialogContext) => TetoDialogPanel(
        title: title,
        icon: icon,
        message: message,
        content: content,
        maxWidth: 760,
        actions: [
          TetoPanelAction(
            label: 'Close',
            icon: Icons.close_rounded,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    );
    if (mounted && returnFocus.context != null) returnFocus.requestFocus();
  }

  Future<void> _showConfigDetails(
    SettingsBackupPreview? preview,
  ) => _showReviewDetails(
    title: 'Config details',
    icon: Icons.description_outlined,
    returnFocus: _configDetailsFocus,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview != null) ...[
          Text(
            context.tr(
              preview.preservesExistingAccounts
                  ? 'Config from {date}: {settings} settings, {series} series preferences, {sources} source/repository records, and {addons} extensions. Existing accounts and profiles will be kept.'
                  : preview.hasExecutables
                  ? 'Backup from {date}: {settings} saved settings and account fields, {series} series preferences, {sources} source/repository records, and {addons} included extensions.'
                  : 'Backup from {date}: {settings} saved settings and account fields, {series} series preferences, {sources} source/repository records, and {addons} extension reinstall hints.',
              {
                'date': TetoLocalizations.of(context).date(preview.createdAt),
                'settings': preview.settingsCount,
                'series': preview.seriesCount,
                'sources': preview.sourceCount,
                'addons': preview.hasExecutables
                    ? preview.extensionCount
                    : preview.reinstallCount,
              },
            ),
          ),
          const SizedBox(height: 12),
          LocalizedText(
            preview.preservesExistingAccounts
                ? 'Merge adds missing sources and extensions without removing your existing setup or downgrading plugins. Linked accounts and profiles stay on this device.'
                : 'Only import your own backup. This replaces portable preferences and saved account links on this device. Source and per-series records are merged. The change applies when you close and reopen TetoTV. Keep a current backup if you may want to undo it.',
          ),
          if (preview.preservesExistingAccounts) ...[
            const SizedBox(height: 12),
            LocalizedText(
              _applyPresetPreferences
                  ? 'The preset replaces only the preferences it includes. Your other preferences stay unchanged.'
                  : 'Your existing preferences stay unchanged. Missing preferences and new source configuration are added.',
            ),
          ],
          for (final warning in _reviewWarnings(preview)) ...[
            const SizedBox(height: 12),
            LocalizedText(warning),
          ],
          if (PlatformCapabilities.windows) ...[
            const SizedBox(height: 12),
            const LocalizedText(
              'Android and Windows share settings, tracker/debrid accounts, repository lists and verified extensions. Windows uses MPV and an isolated APK compatibility runtime. Android-only permissions and player options are not applied. Discord uses this PC’s desktop app and stays separately opt-in.',
            ),
          ],
        ],
        if (_downloadLinks.isNotEmpty) ...[
          const SizedBox(height: 20),
          _detailHeading('Download links used'),
          const SizedBox(height: 8),
          const LocalizedText(
            'These are the code service, file page and download addresses used for this config. Temporary access parameters are hidden. Links are not saved.',
          ),
          const SizedBox(height: 8),
        ],
        for (var i = 0; i < _downloadLinks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SelectableText(
              '${i + 1}. ${_downloadLinks[i].toString().split(RegExp(r'[?#]')).first}${_downloadLinks[i].hasQuery ? '?…' : ''}',
              key: ValueKey('config-download-link-$i'),
              textDirection: TextDirection.ltr,
            ),
          ),
        if (preview != null && preview.hasExecutables) ...[
          const SizedBox(height: 20),
          _detailHeading('Included extensions'),
          const SizedBox(height: 8),
          LocalizedText(
            PlatformCapabilities.windows
                ? 'APK signatures and file hashes are checked again before restoring extension approvals on Windows. Only restore executable plugins from your own trusted device or backup.'
                : 'These extensions contain executable code. Only restore plugins from your own trusted device or backup. APK signatures and file hashes are checked again on this device.',
          ),
          const SizedBox(height: 8),
          if (PlatformCapabilities.windows && preview.androidExtensionCount > 0)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LocalizedText(
                'Extension APKs run in an isolated Windows runtime. Sources that require unsupported Android-only features may be unavailable.',
              ),
            ),
          for (final (i, name) in preview.extensionNames.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(name, key: ValueKey('backup-included-extension-$i')),
            ),
        ],
        if (preview != null && preview.repositoryLinks.isNotEmpty) ...[
          const SizedBox(height: 20),
          _detailHeading('Repositories & sources'),
          const SizedBox(height: 8),
          SettingsBackupRepositoryReview(links: preview.repositoryLinks),
        ],
      ],
    ),
  );

  Widget _detailHeading(String label) => Text(
    context.tr(label),
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
  );

  List<String> _reviewWarnings(SettingsBackupPreview preview) => [
    if (preview.enablesDirectPeers)
      'This backup enables direct peer torrent streaming. Public peers can see your IP address, and torrent participation may upload pieces to other peers. Import only if you accept this.',
    if (preview.enablesReporting)
      'This backup enables optional anonymous crash reporting or usage counting. Those choices will also be restored.',
    if (preview.hasHttpServers)
      'This backup includes an unencrypted HTTP media server. Playback and account credentials may be visible on its network. Use only a trusted private network.',
    if (preview.hasAccountServerOverride)
      'This backup overrides the account-linking server address. Import only your own trusted backup; future linking requests will use that server.',
  ];

  void _menu() {
    if (_busy) return;
    _clearPasswords();
    setState(() {
      _mode = _BackupMode.menu;
      _envelope = null;
      _preview = null;
      _reviewOriginal = null;
      _applyPresetPreferences = true;
      _message = null;
      _configurationImport = false;
      _downloadLinks.clear();
    });
  }

  void _codeMode() {
    _clearPasswords();
    _code.clear();
    setState(() {
      _mode = _BackupMode.downloadCode;
      _message = null;
      _configurationImport = true;
      _downloadLinks.clear();
      _preview = null;
      _reviewOriginal = null;
      _applyPresetPreferences = true;
      _envelope = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  void _cancelDownload() {
    _downloadRun++;
    _downloader?.cancel();
    setState(() {
      _downloader = null;
      _busy = false;
      _downloadProgress = null;
      _message = 'Download cancelled.';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  Future<void> _downloadConfiguration() async {
    if (_busy) return;
    final run = ++_downloadRun;
    final downloader = ref.read(settingsConfigDownloaderFactoryProvider)();
    setState(() {
      _busy = true;
      _downloader = downloader;
      _downloadLinks.clear();
      _downloadProgress = null;
      _message = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && run == _downloadRun) _downloadCancelFocus.requestFocus();
    });
    try {
      var lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);
      final envelope = await downloader.download(
        code: _code.text,
        onLink: (uri) {
          if (!mounted || run != _downloadRun) return;
          setState(() => _downloadLinks.add(uri));
        },
        onProgress: (received, total) {
          if (!mounted ||
              run != _downloadRun ||
              DateTime.now().difference(lastUpdate).inMilliseconds < 150) {
            return;
          }
          lastUpdate = DateTime.now();
          setState(
            () => _downloadProgress = total == null
                ? null
                : (received / total).clamp(0, 1),
          );
        },
      );
      if (!mounted || run != _downloadRun) return;
      final unprotected = SettingsBackupCodec.isUnprotected(envelope);
      final preview = unprotected
          ? ref
                .read(settingsBackupServiceProvider)
                .reviewPreview(SettingsBackupCodec.decodeLocal(envelope))
                .asConfiguration()
          : null;
      _code.clear();
      setState(() {
        _configurationImport = true;
        _mode = unprotected ? _BackupMode.review : _BackupMode.import;
        _preview = preview;
        _reviewOriginal = preview;
        _envelope = unprotected ? null : envelope;
      });
    } catch (error) {
      if (mounted && run == _downloadRun) {
        setState(
          () => _message = switch (error) {
            SettingsConfigDownloadException() => error.message,
            SettingsBackupException() => error.message,
            _ =>
              'The config could not be downloaded securely. Check the code and connection, then retry.',
          },
        );
      }
    } finally {
      if (mounted && run == _downloadRun) {
        setState(() {
          _busy = false;
          _downloader = null;
          _downloadProgress = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || run != _downloadRun) return;
          (_mode == _BackupMode.import ? _passwordFocus : _actionFocus)
              .requestFocus();
        });
      }
    }
  }

  void _exportMode() {
    _clearPasswords();
    setState(() {
      _mode = _BackupMode.export;
      _protectFile = false;
      _message = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actionFocus.requestFocus();
    });
  }

  Future<void> _transfer() async {
    final preview = await Navigator.of(context).push<SettingsBackupPreview>(
      MaterialPageRoute(
        builder: (_) => LocalSettingsTransferScreen(
          service: ref.read(settingsBackupServiceProvider),
          receiveOnOpen: widget.importOnly,
        ),
      ),
    );
    if (!mounted || preview == null) return;
    setState(() {
      final review = ref.read(settingsBackupServiceProvider).reviewPreview(preview);
      _preview = review;
      _reviewOriginal = review;
      _configurationImport = false;
      _mode = _BackupMode.review;
      _message =
          'Encrypted transfer received. Review before importing. Nothing has changed yet.';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actionFocus.requestFocus();
    });
  }

  Future<void> _chooseFile({String? initialDocument}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final envelope =
          initialDocument ??
          await AndroidTvBridge.instance.importSettingsBackup();
      if (!mounted || envelope == null) return;
      _clearPasswords();
      final unprotected = SettingsBackupCodec.isUnprotected(envelope);
      final original = unprotected
          ? ref
                .read(settingsBackupServiceProvider)
                .reviewPreview(SettingsBackupCodec.decodeLocal(envelope))
          : null;
      setState(() {
        _configurationImport = false;
        _applyPresetPreferences = true;
        _reviewOriginal = original;
        _mode = unprotected ? _BackupMode.review : _BackupMode.import;
        _envelope = unprotected ? null : envelope;
        _preview = original?.asConfiguration();
        _message = unprotected
            ? 'This file is not encrypted. Merge preset keeps your current accounts. Choose Restore backup only if you want to replace saved account links. Use only a trusted file.'
            : null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          (unprotected ? _actionFocus : _passwordFocus).requestFocus();
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'The local backup file could not be opened. Choose a valid TetoTV JSON backup from a local folder or USB drive.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _process() async {
    if (_busy) return;
    if (_mode == _BackupMode.export &&
        _protectFile &&
        _password.text != _confirm.text) {
      setState(() => _message = 'The backup passwords do not match.');
      return;
    }
    if (_mode == _BackupMode.export && _protectFile && _password.text.isEmpty) {
      setState(
        () => _message =
            'Enter a file password, or turn password protection off.',
      );
      return;
    }
    if (_mode == _BackupMode.export && !_protectFile) {
      final confirmed = await showTetoDialog<bool>(
        context: context,
        builder: (_) => const TetoConfirmationDialog(
          title: 'Save without password protection?',
          icon: Icons.warning_amber_rounded,
          message:
              'This file will contain readable saved login tokens and settings. Anyone who gets it may access your accounts. Keep it only on your own device or USB drive and delete it after transfer. For encrypted password-free transfer, use Transfer over Wi-Fi instead.',
          confirmLabel: 'Save unprotected file',
          confirmIcon: Icons.save_alt_rounded,
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final password = _mode == _BackupMode.export && !_protectFile
        ? ''
        : _password.text;
    _clearPasswords();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_mode == _BackupMode.export) {
        final document = await ref
            .read(settingsBackupServiceProvider)
            .exportLocal(password: password);
        if (!mounted) return;
        final saved = await AndroidTvBridge.instance.exportSettingsBackup(
          encryptedJson: document,
          suggestedName:
              'TetoTV-Settings-${DateTime.now().toUtc().toIso8601String().substring(0, 10)}.json',
        );
        if (mounted) {
          setState(() {
            _mode = _BackupMode.menu;
            _message = saved
                ? password.isEmpty
                      ? 'Unprotected backup saved locally. Keep it private and delete it after transfer. TetoTV did not upload it.'
                      : 'Encrypted backup saved. Move the file manually and keep its password separately. TetoTV did not upload it.'
                : 'Export cancelled. No backup was saved by TetoTV.';
          });
        }
      } else {
        final decoded = await SettingsBackupCodec.decrypt(_envelope!, password);
        if (mounted) {
          final preview = ref.read(settingsBackupServiceProvider).reviewPreview(decoded);
          setState(() {
            _reviewOriginal = _configurationImport
                ? preview.asConfiguration()
                : preview;
            _applyPresetPreferences = true;
            _preview = _reviewOriginal!.asConfiguration();
            _envelope = null;
            _mode = _BackupMode.review;
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is SettingsBackupException
              ? error.message
              : 'The backup operation failed. Nothing was imported. Check local file access and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _actionFocus.requestFocus();
      }
    }
  }

  Future<void> _stage() async {
    final preview = _preview;
    if (_busy || _staging || preview == null) return;
    // Import settings is the approval action on the config review. Only a full
    // backup restore needs an additional account-replacement confirmation.
    _staging = true;
    try {
      if (!preview.preservesExistingAccounts) {
        final confirmed = await showTetoDialog<bool>(
          context: context,
          builder: (_) => TetoConfirmationDialog(
            title: 'Replace settings and saved accounts?',
            icon: Icons.restore_rounded,
            message: [
              context.tr(
                PlatformCapabilities.windows
                    ? 'This replaces preferences and saved tracker/debrid account links on this PC. Source and per-series records are merged. Executable extensions require your approval, signature and hash verification. Android permissions and Discord account-link tokens are not applied. Desktop Discord sharing remains separately opt-in. Only import your own trusted backup. Reopen TetoTV to apply.'
                    : preview.hasExecutables
                    ? 'This backup includes executable extensions. Importing restores and enables the listed plugin code and TetoTV trust approvals after file and signature verification. Only import from your own trusted device or backup. Android permissions are not transferred. Settings and account links will also be replaced when you reopen TetoTV.'
                    : 'Only import your own backup. This replaces portable preferences and saved account links on this device. Source and per-series records are merged. The change applies when you close and reopen TetoTV. Keep a current backup if you may want to undo it.',
              ),
              for (final warning in _reviewWarnings(preview))
                context.tr(warning),
            ].join('\n\n'),
            confirmLabel: 'Import settings',
            confirmIcon: Icons.restore_rounded,
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      DiscordMinimumAgeConfirmation? discord;
      if (preview.hasDiscord && !PlatformCapabilities.windows) {
        discord = await showDiscordMinimumAgeConfirmationDialog(context);
        if (discord == null || !mounted) return;
      }
      setState(() => _busy = true);
      await ref
          .read(settingsBackupServiceProvider)
          .stage(
            PlatformCapabilities.windows ? preview.forWindowsImport() : preview,
            discordConfirmation: discord,
            approveExtensions: preview.hasExecutables,
          );
      if (mounted) {
        setState(() {
          _mode = _BackupMode.staged;
          _preview = null;
          _reviewOriginal = null;
          _message = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is SettingsBackupException
              ? error.message
              : 'The import could not be prepared. Nothing was changed.',
        );
      }
    } finally {
      _staging = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reviewMode(bool merge) {
    final original = _reviewOriginal;
    if (_busy || original == null) return;
    setState(
      () => _preview = merge
          ? original.asConfiguration(
              keepExistingPreferences: !_applyPresetPreferences,
            )
          : original,
    );
  }

  Future<bool> _cancelPending() async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await ref.read(settingsBackupServiceProvider).cancelPending();
      if (mounted) {
        setState(() {
          _mode = _BackupMode.menu;
          _message =
              'Pending import cancelled. Your current settings are unchanged.';
        });
      }
      return true;
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'The pending import could not be cancelled. Close and reopen TetoTV to recover safely.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _button(
    String label,
    IconData icon,
    VoidCallback onPressed, {
    bool primary = false,
    bool retainedFocus = false,
    FocusNode? focusNode,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TetoPanelButton(
      focusNode: focusNode ?? (retainedFocus ? _actionFocus : null),
      action: TetoPanelAction(
        label: label,
        icon: icon,
        onPressed: onPressed,
        primary: primary,
      ),
    ),
  );

  KeyEventResult _handleConfigReviewKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    FocusNode? target;
    if (key == LogicalKeyboardKey.arrowUp) {
      target = _presetFocus.hasPrimaryFocus
          ? _backFocus
          : _configDetailsFocus.hasPrimaryFocus
          ? _presetFocus
          : (_actionFocus.hasPrimaryFocus || _reviewCancelFocus.hasPrimaryFocus)
          ? _configDetailsFocus
          : null;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      target = _presetFocus.hasPrimaryFocus
          ? _configDetailsFocus
          : _configDetailsFocus.hasPrimaryFocus
          ? _actionFocus
          : _actionFocus.hasPrimaryFocus
          ? _reviewCancelFocus
          : _reviewCancelFocus.hasPrimaryFocus
          ? _reviewCancelFocus
          : null;
    } else if (key == LogicalKeyboardKey.arrowRight &&
        _actionFocus.hasPrimaryFocus) {
      target = _reviewCancelFocus;
    } else if (key == LogicalKeyboardKey.arrowLeft &&
        _reviewCancelFocus.hasPrimaryFocus) {
      target = _actionFocus;
    }
    if (target == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent || event is KeyRepeatEvent) target.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (_configurationImport &&
        _mode == _BackupMode.review &&
        preview != null &&
        !_busy) {
      return LocalToolsScaffold(
        title: 'Review config',
        icon: Icons.description_outlined,
        compact: true,
        backFocusNode: _backFocus,
        onBack: () => Navigator.of(context).pop(),
        onBackDown: _presetFocus.requestFocus,
        onKeyEvent: _handleConfigReviewKey,
        children: [
          SettingsConfigReviewPanel(
            preview: preview,
            applyPreferences: _applyPresetPreferences,
            message: _message,
            preferencesFocus: _presetFocus,
            detailsFocus: _configDetailsFocus,
            importFocus: _actionFocus,
            cancelFocus: _reviewCancelFocus,
            onTogglePreferences: () {
              _applyPresetPreferences = !_applyPresetPreferences;
              _reviewMode(true);
            },
            onDetails: () => _showConfigDetails(preview),
            onImport: _stage,
            onCancel: _menu,
          ),
        ],
      );
    }
    return PopScope(
      canPop:
          !_busy &&
          _mode != _BackupMode.staged &&
          _mode != _BackupMode.downloadCode,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_downloader != null) {
          _cancelDownload();
        } else if (!_busy && _mode == _BackupMode.downloadCode) {
          _menu();
        }
      },
      child: LocalToolsScaffold(
        title: _configurationImport
            ? 'Import with Downloader code'
            : 'Backup & transfer',
        icon: Icons.inventory_2_outlined,
        backFocusNode: _backFocus,
        onBackDown: () =>
            (_downloader != null
                    ? _downloadCancelFocus
                    : _mode == _BackupMode.downloadCode
                    ? _codeFocus
                    : _actionFocus)
                .requestFocus(),
        onKeyEvent: (_, event) {
          if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
              ((_mode == _BackupMode.downloadCode &&
                      _actionFocus.hasPrimaryFocus) ||
                  (_downloader != null &&
                      _downloadCancelFocus.hasPrimaryFocus))) {
            if (event is KeyDownEvent || event is KeyRepeatEvent) {
              (_downloader != null ? _backFocus : _codeFocus).requestFocus();
            }
            return KeyEventResult.handled;
          }
          if (!_busy &&
              _actionFocus.hasPrimaryFocus &&
              ((_mode == _BackupMode.export && _protectFile) ||
                  _mode == _BackupMode.import) &&
              event.logicalKey == LogicalKeyboardKey.arrowUp) {
            if (event is KeyDownEvent || event is KeyRepeatEvent) {
              (_mode == _BackupMode.export ? _confirmFocus : _passwordFocus)
                  .requestFocus();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        onBack: () {
          if (_downloader != null) {
            _cancelDownload();
          } else if (!_busy && _mode == _BackupMode.downloadCode) {
            _menu();
          } else if (!_busy && _mode != _BackupMode.staged) {
            Navigator.of(context).pop();
          }
        },
        children: [
          LocalToolPanel(
            children: [
              if (!_configurationImport) ...[
                const LocalizedText(
                  'Move your settings and saved logins directly over your private Wi-Fi, without a password. Or use a local backup file with optional password protection. Nothing is uploaded to a TetoTV server.',
                ),
                const SizedBox(height: 12),
                const LocalizedText(
                  'Includes profiles, appearance, shelves, playback, captions, manga preferences and source configuration. Downloads and device permissions stay on the original device.',
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 14),
                Text(
                  context.tr(_message!),
                  key: const ValueKey('backup-status'),
                ),
              ],
              if (_configurationImport &&
                  _downloadLinks.isNotEmpty &&
                  _mode != _BackupMode.review &&
                  _mode != _BackupMode.staged)
                _button(
                  'View config details',
                  Icons.description_outlined,
                  () => _showConfigDetails(preview),
                  focusNode: _configDetailsFocus,
                ),
              if (_busy) ...[
                const SizedBox(height: 18),
                LinearProgressIndicator(value: _downloadProgress),
                const SizedBox(height: 10),
                LocalizedText(
                  _downloader != null
                      ? 'Downloading config…'
                      : 'Protecting or checking your backup…',
                ),
                if (_downloader != null)
                  _button(
                    'Cancel download',
                    Icons.close_rounded,
                    _cancelDownload,
                    focusNode: _downloadCancelFocus,
                  ),
              ] else ...[
                if (_mode == _BackupMode.menu) ...[
                  _button(
                    'Transfer over Wi-Fi',
                    Icons.phonelink_rounded,
                    _transfer,
                    primary: true,
                    retainedFocus: true,
                  ),
                  if (!widget.importOnly)
                    _button(
                      'Export settings & accounts',
                      Icons.save_alt_rounded,
                      _exportMode,
                    ),
                  _button(
                    'Import local backup',
                    Icons.restore_rounded,
                    _chooseFile,
                  ),
                  _button(
                    'Import with Downloader code',
                    Icons.pin_outlined,
                    _codeMode,
                  ),
                  if (FeatureAvailability.extensionCatalogs &&
                      _savedExtensions.isNotEmpty)
                    _button(
                      'Saved extensions',
                      Icons.extension_outlined,
                      _showSavedExtensions,
                    ),
                ],
                if (_mode == _BackupMode.downloadCode) ...[
                  const SizedBox(height: 18),
                  const LocalizedText(
                    'Enter a Downloader code for a public TetoTV settings JSON. Downloaded configs keep your linked accounts and profiles. No camera or file manager is needed.',
                  ),
                  const SizedBox(height: 18),
                  TvTextInput(
                    key: const ValueKey('backup-config-code'),
                    controller: _code,
                    focusNode: _codeFocus,
                    labelText: 'Downloader code',
                    numericOnly: true,
                    maxLength: 10,
                    keyboardType: TextInputType.number,
                    onExitUp: _backFocus.requestFocus,
                    onExitDown: _actionFocus.requestFocus,
                    onSubmitted: (_) => _downloadConfiguration(),
                    restoreFocusAfterSubmit: false,
                  ),
                  _button(
                    'Download & review config',
                    Icons.download_rounded,
                    _downloadConfiguration,
                    primary: true,
                    retainedFocus: true,
                  ),
                  _button('Cancel', Icons.close_rounded, _menu),
                  const SizedBox(height: 18),
                  const LocalizedText(
                    'Use only a trusted config publisher. Downloads are checked before review; included extensions still need your approval. Never publish a backup containing login tokens.',
                  ),
                ],
                if (_mode == _BackupMode.export ||
                    _mode == _BackupMode.import) ...[
                  const SizedBox(height: 18),
                  if (_mode == _BackupMode.export) ...[
                    _button(
                      _protectFile
                          ? 'Password protection: On'
                          : 'Password protection: Off',
                      _protectFile
                          ? Icons.lock_outline_rounded
                          : Icons.lock_open_rounded,
                      () {
                        _clearPasswords();
                        setState(() {
                          _protectFile = !_protectFile;
                          _message = null;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    const LocalizedText(
                      'A file password is optional, with no minimum length. Longer passwords provide better protection. Without one, the file contains readable account access.',
                    ),
                  ],
                  if (_mode == _BackupMode.import || _protectFile)
                    TvTextInput(
                      key: const ValueKey('backup-password'),
                      controller: _password,
                      focusNode: _passwordFocus,
                      labelText: 'Backup password',
                      obscureText: true,
                      maxLength: 1024,
                      helperText:
                          'No minimum length. This password is never saved.',
                      onExitDown: () =>
                          (_mode == _BackupMode.export
                                  ? _confirmFocus
                                  : _actionFocus)
                              .requestFocus(),
                    ),
                  if (_mode == _BackupMode.export && _protectFile) ...[
                    const SizedBox(height: 12),
                    TvTextInput(
                      key: const ValueKey('backup-confirm-password'),
                      controller: _confirm,
                      focusNode: _confirmFocus,
                      labelText: 'Confirm backup password',
                      obscureText: true,
                      maxLength: 1024,
                      onExitUp: _passwordFocus.requestFocus,
                      onExitDown: _actionFocus.requestFocus,
                    ),
                  ],
                  _button(
                    _mode == _BackupMode.export
                        ? _protectFile
                              ? 'Save encrypted backup'
                              : 'Save local backup'
                        : 'Unlock & review backup',
                    Icons.lock_outline_rounded,
                    _process,
                    primary: true,
                    retainedFocus: true,
                  ),
                  _button('Cancel', Icons.close_rounded, _menu),
                ],
                if (_mode == _BackupMode.review && preview != null) ...[
                  const SizedBox(height: 18),
                  if (!_configurationImport)
                    _button(
                      preview.preservesExistingAccounts
                          ? 'Import mode: Merge preset'
                          : 'Import mode: Restore backup',
                      preview.preservesExistingAccounts
                          ? Icons.merge_rounded
                          : Icons.restore_rounded,
                      () => _reviewMode(!preview.preservesExistingAccounts),
                    )
                  else
                    const LocalizedText('Import mode: Merge preset'),
                  if (preview.preservesExistingAccounts) ...[
                    const LocalizedText(
                      'Merge adds missing sources and extensions without removing your existing setup or downgrading plugins. Linked accounts and profiles stay on this device.',
                    ),
                    _button(
                      _applyPresetPreferences
                          ? 'Preset preferences: Apply'
                          : 'Preset preferences: Keep current',
                      Icons.tune_rounded,
                      () {
                        _applyPresetPreferences = !_applyPresetPreferences;
                        _reviewMode(true);
                      },
                    ),
                    LocalizedText(
                      _applyPresetPreferences
                          ? 'The preset replaces only the preferences it includes. Your other preferences stay unchanged.'
                          : 'Your existing preferences stay unchanged. Missing preferences and new source configuration are added.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (PlatformCapabilities.windows) ...[
                    const LocalizedText(
                      'Android and Windows share settings, tracker/debrid accounts, repository lists and verified extensions. Windows uses MPV and an isolated APK compatibility runtime. Android-only permissions and player options are not applied. Discord uses this PC’s desktop app and stays separately opt-in.',
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    context.tr(
                      preview.preservesExistingAccounts
                          ? 'Config from {date}: {settings} settings, {series} series preferences, {sources} source/repository records, and {addons} extensions. Existing accounts and profiles will be kept.'
                          : preview.hasExecutables
                          ? 'Backup from {date}: {settings} saved settings and account fields, {series} series preferences, {sources} source/repository records, and {addons} included extensions.'
                          : 'Backup from {date}: {settings} saved settings and account fields, {series} series preferences, {sources} source/repository records, and {addons} extension reinstall hints.',
                      {
                        'date': TetoLocalizations.of(
                          context,
                        ).date(preview.createdAt),
                        'settings': preview.settingsCount,
                        'series': preview.seriesCount,
                        'sources': preview.sourceCount,
                        'addons': preview.hasExecutables
                            ? preview.extensionCount
                            : preview.reinstallCount,
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  const LocalizedText(
                    'Review these choices before importing. No accounts have been changed yet.',
                  ),
                  _button(
                    'View config details',
                    Icons.description_outlined,
                    () => _showConfigDetails(preview),
                    focusNode: _configDetailsFocus,
                  ),
                  if (preview.enablesDirectPeers)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: LocalizedText(
                        'This backup enables direct peer torrent streaming. Public peers can see your IP address, and torrent participation may upload pieces to other peers. Import only if you accept this.',
                      ),
                    ),
                  if (preview.enablesReporting)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: LocalizedText(
                        'This backup enables optional anonymous crash reporting or usage counting. Those choices will also be restored.',
                      ),
                    ),
                  if (preview.hasHttpServers)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: LocalizedText(
                        'This backup includes an unencrypted HTTP media server. Playback and account credentials may be visible on its network. Use only a trusted private network.',
                      ),
                    ),
                  if (preview.hasAccountServerOverride)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: LocalizedText(
                        'This backup overrides the account-linking server address. Import only your own trusted backup; future linking requests will use that server.',
                      ),
                    ),
                  _button(
                    'Import settings',
                    Icons.restore_rounded,
                    _stage,
                    primary: true,
                    retainedFocus: true,
                  ),
                  _button('Cancel', Icons.close_rounded, _menu),
                ],
                if (_mode == _BackupMode.staged) ...[
                  SettingsImportRestartPanel(
                    restart: ref.read(settingsImportRestartProvider),
                    cancel: _cancelPending,
                    restartFocusNode: _actionFocus,
                  ),
                ],
                if (_mode != _BackupMode.staged)
                  _button(
                    'What transfers & privacy',
                    Icons.info_outline_rounded,
                    _showDetails,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
