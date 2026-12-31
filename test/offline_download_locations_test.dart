import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/downloads/data/offline_download_locations.dart';
import 'package:anime_tv/features/downloads/data/offline_download_storage.dart';
import 'package:anime_tv/features/downloads/domain/download_job.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  late Directory temporary;
  late Directory original;
  late Directory selected;
  late OfflineDownloadLocations locations;
  late OfflineDownloadStorage storage;
  String? saved;

  setUp(() async {
    saved = null;
    temporary = await Directory.systemTemp.createTemp('tetotv-folder-tests-');
    original = await Directory(path.join(temporary.path, 'original')).create();
    selected = await Directory(path.join(temporary.path, 'selected')).create();
    locations = OfflineDownloadLocations(
      read: () async => saved,
      write: (value) async => saved = value,
    );
    storage = OfflineDownloadStorage(
      resolveRoot: () async => original,
      locations: locations,
    );
  });
  tearDown(() async => temporary.delete(recursive: true));

  test(
    'new locations do not move old or partial downloads and survive restart',
    () async {
      await storage.initializeLocation();
      final old = _job(storage.allocateRelativePath(_request, 'old'), 'old');
      final oldPartial = await storage.preparePartFile(old);
      await oldPartial.writeAsBytes([1, 2, 3]);
      await storage.chooseDirectory(selected);
      final firstLocation = await storage.currentDirectory();
      expect(path.isWithin(selected.path, firstLocation), isTrue);
      final fresh = _job(
        storage.allocateRelativePath(_request, 'fresh'),
        'fresh',
      );
      expect(fresh.relativePath, startsWith('locations/'));
      final partial = await storage.preparePartFile(fresh);
      await partial.writeAsBytes([1, 2, 3, 4]);
      await storage.finalize(fresh, expectedBytes: 4);
      expect(await oldPartial.readAsBytes(), [1, 2, 3]);
      expect(await storage.usedBytes(), 7);

      final restarted = OfflineDownloadStorage(
        resolveRoot: () async => original,
        locations: OfflineDownloadLocations(
          read: () async => saved,
          write: (value) async => saved = value,
        ),
      );
      expect(await restarted.currentDirectory(), firstLocation);
      expect(await restarted.completedArtifactIsValid(fresh), isTrue);
      expect(await restarted.partLength(old), 3);
      await restarted.useDefaultDirectory();
      expect(
        restarted.allocateRelativePath(_request, 'next'),
        isNot(startsWith('locations/')),
      );
      expect(await restarted.completedArtifactIsValid(fresh), isTrue);

      final unrelated = File(path.join(selected.path, 'keep.txt'));
      await unrelated.writeAsString('user file');
      await restarted.deleteJobFiles(fresh);
      expect(await unrelated.readAsString(), 'user file');
      expect(await oldPartial.readAsBytes(), [1, 2, 3]);
      expect(await Directory(firstLocation).exists(), isTrue);
    },
  );

  test(
    'missing drives and unknown IDs never fall back to another folder',
    () async {
      await storage.chooseDirectory(selected);
      final relative = storage.allocateRelativePath(_request, 'offline');
      final folder = Directory(await storage.currentDirectory());
      final disconnected = '${folder.path}-disconnected';
      await folder.rename(disconnected);
      expect(await storage.locationAvailable(relative), isFalse);
      expect(await storage.usedBytes(), 0);
      await expectLater(
        storage.resolveFile(relative),
        throwsA(isA<OfflineDownloadStorageException>()),
      );
      await Directory(disconnected).rename(folder.path);
      expect(await storage.locationAvailable(relative), isTrue);
      await expectLater(
        storage.resolveFile('locations/${'0' * 32}/file.mp4'),
        throwsA(isA<OfflineDownloadStorageException>()),
      );
    },
  );

  test(
    'changing location is serialized and failed saves retain the old choice',
    () async {
      final gate = Completer<void>();
      var writes = 0;
      final store = OfflineDownloadLocations(
        read: () async => null,
        write: (value) async {
          writes++;
          if (writes == 1) await gate.future;
          saved = value;
        },
      );
      final first = store.choose(selected);
      final second = store.useDefault();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(writes, 1);
      gate.complete();
      await first;
      await second;
      expect(store.roots, hasLength(1));
      expect(store.active, isNull);
      expect((jsonDecode(saved!) as Map)['active'], isNull);
      final failing = OfflineDownloadLocations(
        read: () async => saved,
        write: (_) async => throw StateError('storage failed'),
      );
      await failing.load();
      await expectLater(failing.choose(selected), throwsStateError);
      expect(failing.active, isNull);
      expect(failing.roots, hasLength(1));
    },
  );

  test(
    'device-local folders and unsafe aliases cannot enter portable config',
    () async {
      expect(
        isPortableSettingsKey(OfflineDownloadLocations.storageKey),
        isFalse,
      );
      for (final invalid in [
        '../outside',
        'shows/../file',
        'shows/./file',
        'shows/file:stream',
        'locations/../../file',
      ]) {
        await expectLater(
          storage.resolveFile(invalid),
          throwsA(isA<OfflineDownloadStorageException>()),
        );
      }
      final store = OfflineDownloadLocations(
        read: () async => jsonEncode({
          'version': 1,
          'active': 'bad',
          'roots': {'bad': temporary.path},
        }),
      );
      await expectLater(store.load(), throwsFormatException);
    },
  );
}

final _request = OfflineDownloadRequest(
  anilistMediaId: 42,
  episode: 1,
  seriesTitle: 'Example',
  sourceLabel: 'Test',
  transport: DownloadTransport.https,
  sourceUri: Uri.parse('https://example.test/video.mp4'),
);
DownloadJob _job(String relativePath, String id) => DownloadJob(
  id: id,
  anilistMediaId: 42,
  episode: 1,
  seriesTitle: 'Example',
  sourceLabel: 'Test',
  transport: DownloadTransport.https,
  status: DownloadJobStatus.paused,
  relativePath: relativePath,
  queuePosition: 0,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
