import 'dart:io';

import 'package:anime_tv/features/downloads/data/offline_download_locations.dart';
import 'package:anime_tv/features/settings/data/windows_app_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  late Directory temporary;
  late Directory support;
  late Directory cache;
  late OfflineDownloadLocations locations;
  late WindowsAppStorage service;
  var clearedCredentials = false;
  setUp(() async {
    clearedCredentials = false;
    temporary = await Directory.systemTemp.createTemp('tetotv-maintenance-');
    support = await Directory(
      path.join(temporary.path, 'roaming', 'TetoTV', 'TetoTV'),
    ).create(recursive: true);
    cache = await Directory(
      path.join(temporary.path, 'local', 'TetoTV', 'TetoTV'),
    ).create(recursive: true);
    locations = OfflineDownloadLocations(
      read: () async => null,
      write: (_) async {},
    );
    service = WindowsAppStorage(
      support: () async => support,
      cache: () async => cache,
      locations: locations,
      clearCredentials: () async => clearedCredentials = true,
    );
  });
  tearDown(() async => temporary.delete(recursive: true));

  test(
    'cache cleanup is app-scoped and preserves credentials and custom media',
    () async {
      final account = File(path.join(support.path, 'saved-account'));
      await account.writeAsString('synthetic');
      final disposable = File(path.join(cache.path, 'image-cache'));
      await disposable.writeAsBytes([1, 2, 3]);
      final outside = File(path.join(temporary.path, 'user-file'));
      await outside.writeAsString('keep');
      final custom = await locations.choose(cache);
      final media = File(path.join(custom, 'episode.mp4'));
      await media.writeAsBytes([1, 2, 3, 4]);
      expect(await service.clearCache(), 3);
      expect(await account.exists(), isTrue);
      expect(await outside.readAsString(), 'keep');
      expect(await media.length(), 4);
      expect(clearedCredentials, isFalse);
    },
  );

  test(
    'reset waits for restart and preserves custom download subtrees',
    () async {
      final state = File(path.join(support.path, 'database'));
      await state.writeAsString('app data');
      final custom = await locations.choose(support);
      final media = File(path.join(custom, 'episode.mp4'));
      await media.writeAsBytes([1, 2]);
      await service.scheduleReset();
      expect(await state.exists(), isTrue);
      expect(await service.applyPendingReset(), isTrue);
      expect(await state.exists(), isFalse);
      expect(await media.length(), 2);
      expect(clearedCredentials, isTrue);
      expect(await service.applyPendingReset(), isFalse);
    },
  );

  test(
    'cache cleanup does not remove a native torrent worker working tree',
    () async {
      final worker = File(
        path.join(cache.path, 'windows-torrent', 'session', 'episode.part'),
      );
      await worker.parent.create(recursive: true);
      await worker.writeAsBytes([1, 2, 3]);
      final image = File(path.join(cache.path, 'disposable-image'));
      await image.writeAsBytes([1]);
      final active = WindowsAppStorage(
        support: () async => support,
        cache: () async => cache,
        locations: locations,
        clearCredentials: () async {},
        torrentMayOwnCache: () => true,
      );
      expect(await active.clearCache(), 1);
      expect(await worker.length(), 3);
      expect(await image.exists(), isFalse);
    },
  );

  test('an interrupted reset retains its journal and can retry', () async {
    final failing = WindowsAppStorage(
      support: () async => support,
      cache: () async => cache,
      locations: locations,
      clearCredentials: () async => throw StateError('interrupted'),
    );
    await failing.scheduleReset();
    await expectLater(failing.applyPendingReset(), throwsStateError);
    expect(
      await File(
        path.join(support.path, WindowsAppStorage.resetMarker),
      ).exists(),
      isTrue,
    );
    expect(await service.applyPendingReset(), isTrue);
  });

  test(
    'native cleanup failure preserves reset journal and local data',
    () async {
      final state = File(path.join(support.path, 'database'));
      await state.writeAsString('keep until native handles are closed');
      final failing = WindowsAppStorage(
        support: () async => support,
        cache: () async => cache,
        locations: locations,
        clearCredentials: () async => clearedCredentials = true,
        clearNativeState: () async => throw StateError('native handle busy'),
      );
      await failing.scheduleReset();
      await expectLater(failing.applyPendingReset(), throwsStateError);
      expect(await state.exists(), isTrue);
      expect(clearedCredentials, isFalse);
      expect(
        await File(
          path.join(support.path, WindowsAppStorage.resetMarker),
        ).exists(),
        isTrue,
      );
      expect(await service.applyPendingReset(), isTrue);
    },
  );

  test(
    'restart after credential deletion retains journaled custom media exclusions',
    () async {
      final custom = await locations.choose(support);
      final media = File(path.join(custom, 'episode.mp4'));
      await media.writeAsBytes([1, 2, 3]);
      final interrupted = WindowsAppStorage(
        support: () async => support,
        cache: () async => cache,
        locations: locations,
        clearCredentials: () async =>
            throw StateError('process died after clearing credential files'),
      );
      await interrupted.scheduleReset();
      await expectLater(interrupted.applyPendingReset(), throwsStateError);
      final restarted = WindowsAppStorage(
        support: () async => support,
        cache: () async => cache,
        locations: OfflineDownloadLocations(
          read: () async => null,
          write: (_) async {},
        ),
        clearCredentials: () async {},
      );
      expect(await restarted.applyPendingReset(), isTrue);
      expect(await media.readAsBytes(), [1, 2, 3]);
    },
  );

  test('invalid reset journals leave files unchanged', () async {
    final account = File(path.join(support.path, 'saved-account'));
    await account.writeAsString('synthetic');
    await File(
      path.join(support.path, WindowsAppStorage.resetMarker),
    ).writeAsString('{"format":"tetotv-reset-v1","protected":["C:/"]}');
    await expectLater(service.applyPendingReset(), throwsFormatException);
    expect(await account.readAsString(), 'synthetic');
    expect(clearedCredentials, isFalse);
  });

  test('cleanup refuses a broad or unrelated directory', () async {
    final userFile = File(path.join(temporary.path, 'must-keep.txt'));
    await userFile.writeAsString('keep');
    final invalid = WindowsAppStorage(
      support: () async => temporary,
      cache: () async => temporary,
      locations: locations,
      clearCredentials: () async {},
    );
    await expectLater(invalid.clearCache(), throwsA(isA<PlatformException>()));
    await expectLater(
      invalid.scheduleReset(),
      throwsA(isA<PlatformException>()),
    );
    expect(await userFile.readAsString(), 'keep');
  });

  test(
    'overlapping cache and support keep the reset journal until success',
    () async {
      final overlapping = WindowsAppStorage(
        support: () async => support,
        cache: () async => support,
        locations: locations,
        clearCredentials: () async => throw StateError('interrupted'),
      );
      await overlapping.scheduleReset();
      await expectLater(overlapping.applyPendingReset(), throwsStateError);
      expect(
        await File(
          path.join(support.path, WindowsAppStorage.resetMarker),
        ).exists(),
        isTrue,
      );
    },
  );
}
