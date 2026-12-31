import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;

/// Device-local routing, deliberately excluded from portable settings backups.
/// Jobs retain an opaque location ID, not a transferable absolute drive path.
class OfflineDownloadLocations {
  OfflineDownloadLocations({
    Future<String?> Function()? read,
    Future<void> Function(String)? write,
  }) : _read =
           read ?? (() => const FlutterSecureStorage().read(key: storageKey)),
       _write =
           write ??
           ((value) => const FlutterSecureStorage().write(
             key: storageKey,
             value: value,
           ));

  static final instance = OfflineDownloadLocations();
  static const storageKey = 'windows_download_locations_v1';
  final Future<String?> Function() _read;
  final Future<void> Function(String) _write;
  Future<void>? _loading;
  bool _loaded = false;
  String? _active;
  Map<String, String> _roots = {};
  Future<void> _mutationTail = Future<void>.value();

  String? get active => _active;
  Map<String, String> get roots => Map.unmodifiable(_roots);

  Future<void> load() async {
    if (_loaded) return;
    final pending = _loading;
    if (pending != null) return pending;
    final operation = _load();
    _loading = operation;
    try {
      await operation;
    } finally {
      _loading = null;
    }
  }

  Future<void> _load() async {
    final raw = await _read();
    if (raw != null) {
      if (raw.length > 64000) {
        throw const FormatException('Download folder settings are invalid.');
      }
      final data = jsonDecode(raw);
      if (data is! Map || data['version'] != 1 || data['roots'] is! Map) {
        throw const FormatException('Download folder settings are invalid.');
      }
      final roots = data['roots'] as Map;
      if (roots.length > 64) {
        throw const FormatException('Too many download folders.');
      }
      final parsed = <String, String>{};
      for (final entry in roots.entries) {
        final id = entry.key;
        final root = entry.value;
        if (id is! String ||
            !RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
            root is! String ||
            !validManagedRoot(root, id)) {
          throw const FormatException('A saved download folder is invalid.');
        }
        parsed[id] = path.normalize(root);
      }
      final active = data['active'];
      if (active != null &&
          (active is! String || !parsed.containsKey(active))) {
        throw const FormatException('The selected download folder is missing.');
      }
      _roots = parsed;
      _active = active as String?;
    }
    _loaded = true;
  }

  static bool validManagedRoot(String value, String id) =>
      value.length <= 4096 &&
      path.isAbsolute(value) &&
      !value.startsWith('\\\\') &&
      !value.startsWith('//') &&
      !value.contains('\x00') &&
      path.basename(value) == id &&
      path.basename(path.dirname(value)) == 'TetoTV Downloads';

  Future<String> choose(Directory selected) =>
      _serialize(() => _choose(selected));

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _mutationTail.then((_) => operation());
    _mutationTail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<String> _choose(Directory selected) async {
    await load();
    if (!path.isAbsolute(selected.path) || !await selected.exists()) {
      throw const FileSystemException('Choose an existing local folder.');
    }
    final parent = await selected.resolveSymbolicLinks();
    if (parent.startsWith('\\\\') || parent.startsWith('//')) {
      throw const FileSystemException(
        'Choose a local drive or USB folder, not a network share.',
      );
    }
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final root = Directory(path.join(parent, 'TetoTV Downloads', id));
    if (!validManagedRoot(root.path, id)) {
      throw const FormatException('The selected folder is invalid.');
    }
    if (_roots.length >= 64) {
      throw StateError('The download folder limit has been reached.');
    }
    // Only create our new dedicated subtree. Never adopt or move user files.
    final container = root.parent;
    if (await FileSystemEntity.type(container.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException(
        'The download folder cannot be a symbolic link.',
      );
    }
    await root.create(recursive: true);
    final probe = File(path.join(root.path, '.write-test'));
    await probe.writeAsString('TetoTV', flush: true);
    await probe.delete();
    final next = {..._roots, id: root.path};
    await _save(next, id);
    return root.path;
  }

  Future<void> useDefault() => _serialize(_useDefault);

  Future<void> _useDefault() async {
    await load();
    await _save(_roots, null);
  }

  Future<void> _save(Map<String, String> roots, String? active) async {
    final json = jsonEncode({'version': 1, 'active': active, 'roots': roots});
    if (json.length > 64000) {
      throw const FormatException('Download folder settings are too large.');
    }
    await _write(json);
    // Publish only after storage succeeds; old jobs/active transfers never move.
    _roots = roots;
    _active = active;
  }
}
