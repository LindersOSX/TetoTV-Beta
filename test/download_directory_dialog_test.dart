import 'dart:io';

import 'package:anime_tv/core/tv/tv_shortcuts.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/downloads/data/offline_download_storage.dart';
import 'package:anime_tv/features/downloads/presentation/download_directory_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  for (final size in [const Size(390, 844), const Size(960, 540)]) {
    testWidgets(
      'folder dialog fits $size and changes only the active directory',
      (tester) async {
        final original = Directory(path.absolute('test-default-downloads'));
        final selected = Directory(path.absolute('test-selected-downloads'));
        final storage = _DirectoryStorage(original.path);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              offlineDownloadStorageProvider.overrideWithValue(storage),
              downloadDirectoryPickerProvider.overrideWithValue(
                () async => selected.path,
              ),
            ],
            child: MaterialApp(
              builder: (_, child) => TvShortcuts(child: child!),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showDownloadDirectoryDialog(context),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Download folder'), findsOneWidget);
        expect(find.text(original.path), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('download-directory-choose')),
        );
        await tester.pumpAndSettle();
        expect(
          path.isWithin(selected.path, await storage.currentDirectory()),
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('download-directory-current')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('download-directory-default')),
        );
        await tester.pumpAndSettle();
        expect(await storage.currentDirectory(), original.path);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Download folder'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

class _DirectoryStorage extends OfflineDownloadStorage {
  _DirectoryStorage(this.original) : current = original;
  final String original;
  String current;

  @override
  Future<String> currentDirectory() async => current;
  @override
  Future<void> chooseDirectory(Directory directory) async {
    current = path.join(directory.path, 'TetoTV Downloads', 'test-location');
  }

  @override
  Future<void> useDefaultDirectory() async {
    current = original;
  }
}
