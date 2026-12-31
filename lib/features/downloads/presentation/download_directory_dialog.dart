import 'dart:io';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final downloadDirectoryPickerProvider = Provider<Future<String?> Function()>(
  (_) => WindowsDesktopBridge.pickDownloadFolder,
);

Future<void> showDownloadDirectoryDialog(BuildContext context) =>
    showTetoDialog<void>(
      context: context,
      builder: (_) => const _DownloadDirectoryDialog(),
    );

class _DownloadDirectoryDialog extends ConsumerStatefulWidget {
  const _DownloadDirectoryDialog();

  @override
  ConsumerState<_DownloadDirectoryDialog> createState() =>
      _DownloadDirectoryDialogState();
}

class _DownloadDirectoryDialogState
    extends ConsumerState<_DownloadDirectoryDialog> {
  String? _directory;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final directory = await ref
          .read(offlineDownloadStorageProvider)
          .currentDirectory();
      if (mounted) setState(() => _directory = directory);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The download folder could not be read.');
      }
    }
  }

  Future<void> _change({bool useDefault = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final storage = ref.read(offlineDownloadStorageProvider);
      if (useDefault) {
        await storage.useDefaultDirectory();
      } else {
        final selected = await ref.read(downloadDirectoryPickerProvider)();
        if (!mounted || selected == null) return;
        await storage.chooseDirectory(Directory(selected));
      }
      await _load();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'This folder is unavailable or cannot be written to. Choose a writable local drive or USB folder.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Dialog(
      backgroundColor: Colors.transparent,
      child: TetoDialogPanel(
        title: 'Download folder',
        icon: Icons.folder_outlined,
        message:
            'New downloads use this folder. Existing and paused downloads stay in their original folders. No files are moved or deleted.',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_directory != null)
              SelectableText(
                _directory!,
                key: const ValueKey('download-directory-current'),
              ),
            if (_directory == null && _error == null)
              const LinearProgressIndicator(),
            const SizedBox(height: 12),
            const LocalizedText(
              'TetoTV creates its own download subfolder. Keep external drives connected to read or resume their downloads. Folder choices stay on this device and are not imported from another device.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              LocalizedText(_error!),
            ],
          ],
        ),
        actions: [
          TetoPanelAction(
            key: const ValueKey('download-directory-choose'),
            label: _busy ? 'Working…' : 'Choose folder',
            icon: Icons.create_new_folder_outlined,
            primary: true,
            onPressed: () => _change(),
          ),
          TetoPanelAction(
            key: const ValueKey('download-directory-default'),
            label: 'Use default',
            icon: Icons.restore_rounded,
            onPressed: () => _change(useDefault: true),
          ),
          TetoPanelAction(
            label: 'Done',
            icon: Icons.check_rounded,
            onPressed: () {
              if (!_busy) Navigator.of(context).pop();
            },
          ),
        ],
      ),
    ),
  );
}
