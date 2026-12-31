import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/features/downloads/data/offline_download_locations.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_torrent_runtime.dart';
import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Destructive operations are limited to this product's two known app-data
/// directories. Never use Windows' shared temporary directory as a target.
class WindowsAppStorage {
  WindowsAppStorage({
    Future<Directory> Function()? support,
    Future<Directory> Function()? cache,
    Future<void> Function()? clearCredentials,
    Future<void> Function()? clearNativeState,
    bool Function()? torrentMayOwnCache,
    OfflineDownloadLocations? locations,
  }) : _support = support ?? getApplicationSupportDirectory,
       _cache = cache ?? getApplicationCacheDirectory,
       _clearCredentials =
           clearCredentials ?? (() => const FlutterSecureStorage().deleteAll()),
       _clearNativeState = clearNativeState ?? _clearDesktopNativeState,
       _torrentMayOwnCache =
           torrentMayOwnCache ??
           (() => WindowsTorrentRuntime.instance.mayOwnCache),
       _locations = locations ?? OfflineDownloadLocations.instance;

  static const resetMarker = '.tetotv-desktop-reset.pending';
  final Future<Directory> Function() _support;
  final Future<Directory> Function() _cache;
  final Future<void> Function() _clearCredentials;
  final Future<void> Function() _clearNativeState;
  final bool Function() _torrentMayOwnCache;

  static Future<void> _clearDesktopNativeState() async {
    if (!PlatformCapabilities.windows) return;
    if (FeatureAvailability.aniyomi) {
      await WindowsAniyomiRuntime.instance.close();
    }
    await WindowsDesktopBridge.channel.invokeMethod<bool>(
      'setNativeCrashCapture',
      {'enabled': false},
    );
    await WindowsDesktopBridge.channel.invokeMethod<void>(
      'clearScheduledNotifications',
    );
  }

  final OfflineDownloadLocations _locations;

  Future<Directory> _owned(Future<Directory> Function() resolver) async {
    final directory = await resolver();
    final absolute = path.normalize(directory.absolute.path);
    if (!path.isAbsolute(directory.path) ||
        path.basename(absolute).toLowerCase() != 'tetotv' ||
        path.basename(path.dirname(absolute)).toLowerCase() != 'tetotv' ||
        await FileSystemEntity.type(absolute, followLinks: false) ==
            FileSystemEntityType.link) {
      throw PlatformException(
        code: 'APP_STORAGE_UNSAFE',
        message:
            'TetoTV could not verify its private storage folder. No files were removed.',
      );
    }
    // Also reject a redirected company directory instead of following a junction.
    if (await FileSystemEntity.type(
          directory.parent.path,
          followLinks: false,
        ) ==
        FileSystemEntityType.link) {
      throw PlatformException(
        code: 'APP_STORAGE_UNSAFE',
        message: 'TetoTV private storage cannot be a redirected folder.',
      );
    }
    await directory.create(recursive: true);
    return directory;
  }

  Future<Set<String>> _protected() async {
    await _locations.load();
    return _locations.roots.values.map(path.normalize).toSet();
  }

  Future<int> clearCache() async {
    final root = await _owned(_cache);
    return _empty(
      root,
      protected: {
        ...await _protected(),
        if (_torrentMayOwnCache()) path.join(root.path, 'windows-torrent'),
      },
    );
  }

  Future<void> scheduleReset() async {
    final root = await _owned(_support);
    final marker = File(path.join(root.path, resetMarker));
    if (await FileSystemEntity.type(marker.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw PlatformException(
        code: 'APP_STORAGE_UNSAFE',
        message: 'The reset marker is invalid.',
      );
    }
    await _writeJournal(marker, await _protected());
  }

  Future<void> cancelReset() async {
    final root = await _owned(_support);
    final marker = File(path.join(root.path, resetMarker));
    if (await marker.exists()) await marker.delete();
  }

  /// Must run before the database, pending imports or any account providers.
  /// The marker remains until cleanup succeeds, making interrupted reset retryable.
  Future<bool> applyPendingReset() async {
    final root = await _owned(_support);
    final marker = File(path.join(root.path, resetMarker));
    if (!await marker.exists()) return false;
    if (await FileSystemEntity.type(marker.path, followLinks: false) !=
            FileSystemEntityType.file ||
        await marker.length() > 65536) {
      throw PlatformException(
        code: 'APP_STORAGE_UNSAFE',
        message: 'The reset marker is invalid.',
      );
    }
    final contents = await marker.readAsString();
    final protected = await _protected();
    if (contents != 'tetotv-reset-v1') {
      final journal = jsonDecode(contents);
      if (journal is! Map ||
          journal['format'] != 'tetotv-reset-v1' ||
          journal['protected'] is! List ||
          (journal['protected'] as List).length > 128) {
        throw const FormatException('The reset journal is invalid.');
      }
      for (final item in journal['protected'] as List) {
        if (item is! String ||
            !RegExp(r'^[a-f0-9]{32}$').hasMatch(path.basename(item)) ||
            !OfflineDownloadLocations.validManagedRoot(
              item,
              path.basename(item),
            )) {
          throw const FormatException(
            'A protected download folder is invalid.',
          );
        }
        protected.add(path.normalize(item));
      }
    }
    // Persist protections before erasing the credential store that normally
    // owns them. A process death after deleteAll must not lose these exclusions.
    await _writeJournal(marker, protected);
    // Release the native capture handle and cancel OS-owned reminders before
    // removing this app's files/credentials. The journal remains if this fails.
    await _clearNativeState();
    await _empty(root, protected: {...protected, marker.path});
    await _empty(await _owned(_cache), protected: {...protected, marker.path});
    await _clearCredentials();
    await marker.delete();
    return true;
  }

  Future<void> _writeJournal(File marker, Set<String> protected) async {
    final json = jsonEncode({
      'format': 'tetotv-reset-v1',
      'protected': protected.toList(),
    });
    if (utf8.encode(json).length > 65536) {
      throw const FormatException('The reset journal is too large.');
    }
    final temporary = File(
      '${marker.path}.${Random.secure().nextInt(0xffffffff).toRadixString(16)}.tmp',
    );
    if (await FileSystemEntity.type(temporary.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw const FileSystemException(
        'A reset journal staging path already exists.',
      );
    }
    try {
      await temporary.writeAsString(json, flush: true);
      await temporary.rename(marker.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<int> _empty(Directory root, {required Set<String> protected}) async {
    var bytes = 0;
    await for (final entity in root.list(followLinks: false)) {
      final target = path.normalize(entity.absolute.path);
      if (!path.isWithin(root.absolute.path, target)) {
        throw PlatformException(
          code: 'APP_STORAGE_UNSAFE',
          message: 'A cleanup target left TetoTV private storage.',
        );
      }
      if (protected.any(
        (item) => path.equals(item, target) || path.isWithin(item, target),
      )) {
        continue;
      }
      final hasProtectedChild = protected.any(
        (item) => path.isWithin(target, item),
      );
      final type = await FileSystemEntity.type(target, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        bytes += await _empty(Directory(target), protected: protected);
        if (!hasProtectedChild &&
            await Directory(target).list(followLinks: false).isEmpty) {
          await Directory(target).delete();
        }
      } else if (type == FileSystemEntityType.file) {
        bytes += await File(target).length();
        await File(target).delete();
      } else if (type == FileSystemEntityType.link) {
        // Delete the link itself, never traverse its target.
        await Link(target).delete();
      }
    }
    return bytes;
  }
}
