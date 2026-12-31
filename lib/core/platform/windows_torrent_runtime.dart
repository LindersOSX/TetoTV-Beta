import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'windows_desktop_bridge.dart';

/// A fixed, bundled, trusted torrent worker. No APKs, extension code, command
/// strings, account credentials or general-purpose executable paths cross it.
/// A native kill-on-close Job Object owns the child before it can start peers.
class WindowsTorrentRuntime {
  static final instance = WindowsTorrentRuntime();
  Future<_TorrentConnection>? _connecting;
  // Conservatively retain this working tree while the worker may own files.
  // Stale sessions are cleaned by the shared core on the next explicit start.
  bool get mayOwnCache => _connecting != null;

  Future<_TorrentConnection> _connection() async {
    final pending = _connecting ??= _launch();
    try {
      final connection = await pending;
      if (connection.closed) {
        if (identical(_connecting, pending)) _connecting = null;
        return _connection();
      }
      return connection;
    } catch (_) {
      if (identical(_connecting, pending)) _connecting = null;
      rethrow;
    }
  }

  Future<_TorrentConnection> _launch() async {
    final root = p.join(
      p.dirname(Platform.resolvedExecutable),
      'runtime',
      'torrent',
    );
    final java = p.join(root, 'java', 'bin', 'java.exe');
    for (final path in [
      java,
      p.join(root, 'tetotv-torrent-host.jar'),
      p.join(root, 'lib', 'kotlin-stdlib.jar'),
      p.join(root, 'lib', 'libtorrent4j.jar'),
      p.join(root, 'lib', 'libtorrent4j.dll'),
    ]) {
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw _failure('DIRECT_TORRENT_UNSUPPORTED');
      }
    }
    final cache = Directory(
      p.join((await getApplicationCacheDirectory()).path, 'windows-torrent'),
    );
    final type = await FileSystemEntity.type(cache.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.directory) {
      throw _failure('DIRECT_TORRENT_UNSAFE_PATH');
    }
    await cache.create(recursive: true);
    final process = await Process.start(
      java,
      [
        '-Xms32m',
        '-Xmx192m',
        '-XX:-CreateCoredumpOnCrash',
        '-Djava.io.tmpdir=${cache.path}',
        '-XX:ErrorFile=NUL',
        '-Dlibtorrent4j.jni.path=${p.join(root, 'lib', 'libtorrent4j.dll')}',
        '-cp',
        [
          p.join(root, 'tetotv-torrent-host.jar'),
          p.join(root, 'lib', 'kotlin-stdlib.jar'),
          p.join(root, 'lib', 'libtorrent4j.jar'),
        ].join(';'),
        'dev.animetv.anime_tv.DesktopTorrentHost',
      ],
      workingDirectory: root,
      runInShell: false,
      includeParentEnvironment: false,
      environment: {
        // Never inherit JAVA_TOOL_OPTIONS/JDK_JAVA_OPTIONS/CLASSPATH, proxy
        // settings or a user-controlled PATH into the trusted helper.
        for (final key in ['SystemRoot', 'WINDIR'])
          key: ?Platform.environment[key],
        'TEMP': cache.path, 'TMP': cache.path,
      },
    );
    final connection = _TorrentConnection(process);
    try {
      final attached = await WindowsDesktopBridge.channel.invokeMethod<bool>(
        'attachTorrentWorker',
        {'pid': process.pid},
      );
      if (attached != true) throw _failure('DIRECT_TORRENT_UNSUPPORTED');
      final init = await connection.request(
        0,
        (body) => body.text(cache.path, 4096),
      );
      if (!init.boolean()) throw const FormatException();
      init.end();
      final probe = await connection.request(1, (_) {});
      if (probe.text(80) != '2.1.0-38') throw const FormatException();
      connection.supportsStoragePreview =
          probe.remaining > 0 && probe.boolean();
      probe.end();
      return connection;
    } catch (_) {
      connection.close();
      throw _failure('DIRECT_TORRENT_UNSUPPORTED');
    }
  }

  Future<Map<Object?, Object?>> capability() async {
    try {
      final connection = await _connection();
      Map<String, int> storage = const {};
      if (connection.supportsStoragePreview) {
        try {
          final snapshot = await connection.request(5, (_) {});
          final available = snapshot.longInteger();
          final reserve = snapshot.longInteger();
          snapshot.end();
          if (available >= 0 && reserve > 0) {
            storage = {
              'availableBytes': available,
              'reservedBytes': reserve,
              'minimumBufferBytes': 0,
            };
          }
        } catch (_) {
          // Storage guidance is advisory. Native startup still checks space.
        }
      }
      return {
        'supported': true,
        'engine': 'libtorrent4j-windows',
        'maximumFileBytes': 6 * 1024 * 1024 * 1024,
        'supportsSeeking': true,
        'temporaryStorage': true,
        ...storage,
      };
    } catch (_) {
      return const {'supported': false};
    }
  }

  Future<Map<Object?, Object?>> start({
    required String requestId,
    required String magnet,
    required int episode,
    int? season,
    int? absoluteEpisode,
    bool requestedSpecial = false,
    bool allowSeasonRelativeBare = false,
    bool requireNumberingSchemeEvidence = false,
    int? preferredFileIndex,
  }) async {
    // Validate before writing anything. Do not include the magnet in failures.
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(requestId) ||
        utf8.encode(magnet).length > 8192 ||
        !magnet.startsWith('magnet:?') ||
        episode < 1 ||
        episode > 100000 ||
        (season != null && (season < 0 || season > 999)) ||
        (absoluteEpisode != null &&
            (absoluteEpisode < 1 || absoluteEpisode > 100000)) ||
        (preferredFileIndex != null &&
            (preferredFileIndex < 0 || preferredFileIndex >= 5000))) {
      throw _failure('DIRECT_TORRENT_INVALID_REQUEST');
    }
    final connection = await _connection();
    final reply = await connection.request(2, (body) {
      body.text(requestId, 128);
      body.text(magnet, 8192);
      body.integer(episode);
      body.integer(season ?? -1);
      body.integer(absoluteEpisode ?? -1);
      body.byte(
        (requestedSpecial ? 1 : 0) |
            (allowSeasonRelativeBare ? 2 : 0) |
            (requireNumberingSchemeEvidence ? 4 : 0),
      );
      body.integer(preferredFileIndex ?? -1);
    }, timeout: const Duration(seconds: 70));
    try {
      final sessionId = reply.text(128);
      final url = reply.text(512);
      final size = reply.longInteger();
      final mime = reply.text(96);
      final basename = reply.text(2048);
      reply.end();
      final uri = Uri.tryParse(url);
      if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(sessionId) ||
          uri == null ||
          uri.scheme != 'http' ||
          uri.host != '127.0.0.1' ||
          !uri.hasPort ||
          uri.port <= 0 ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          !RegExp(r'^/[0-9a-f]{64}$').hasMatch(uri.path) ||
          size < 1 ||
          size > 6 * 1024 * 1024 * 1024 ||
          basename.isEmpty ||
          basename.length > 512 ||
          RegExp(r'[\\/\x00-\x1f\x7f]').hasMatch(basename) ||
          !RegExp(r'^[a-z0-9.+-]+/[a-z0-9.+-]+$').hasMatch(mime)) {
        throw const FormatException();
      }
      return {
        'sessionId': sessionId,
        'url': url,
        'size': size,
        'mimeType': mime,
        'selectedBasename': basename,
      };
    } catch (_) {
      connection.close();
      throw _failure('DIRECT_TORRENT_INVALID_SESSION');
    }
  }

  Future<bool> cancelStart(String requestId) => _stop(3, requestId);
  Future<bool> stop(String sessionId) => _stop(4, sessionId);
  Future<bool> _stop(int command, String key) async {
    if (_connecting == null || key.isEmpty || key.length > 128) return false;
    try {
      // A stop must never launch a fresh worker with a stale session ID.
      final connection = await _connecting!;
      if (connection.closed) return false;
      final reply = await connection.request(
        command,
        (body) => body.text(key, 128),
        timeout: const Duration(seconds: 15),
      );
      final stopped = reply.boolean();
      reply.end();
      return stopped;
    } catch (_) {
      return false;
    }
  }
}

PlatformException _failure(String code, {Object? details}) => PlatformException(
  code: code,
  details: details,
  message:
      'The Windows torrent session could not be opened. Retry or choose another source.',
);

class _TorrentConnection {
  _TorrentConnection(this.process) {
    process.stdout.listen(_receive, onError: (_) => close(), onDone: close);
    process.stderr.drain<void>(); // Never log media data or JVM error strings.
    process.exitCode.then((_) => close());
  }
  final Process process;
  final _pending = <int, Completer<WindowsTorrentReader>>{};
  final _frames = WindowsTorrentFrames();
  int _sequence = 0;
  bool closed = false;
  bool supportsStoragePreview = false;

  Future<WindowsTorrentReader> request(
    int command,
    void Function(WindowsTorrentWriter) write, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (closed || _pending.length >= 32) {
      throw _failure('DIRECT_TORRENT_UNAVAILABLE');
    }
    final sequence = ++_sequence;
    final body = WindowsTorrentWriter()
      ..integer(sequence)
      ..byte(command);
    write(body);
    final completer = Completer<WindowsTorrentReader>();
    _pending[sequence] = completer;
    try {
      try {
        process.stdin.add(body.frame());
      } catch (_) {
        _pending.remove(sequence);
        close();
        throw _failure('DIRECT_TORRENT_UNAVAILABLE');
      }
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      close();
      throw _failure('DIRECT_TORRENT_TIMEOUT');
    } finally {
      _pending.remove(sequence);
    }
  }

  void _receive(List<int> bytes) {
    try {
      for (final frame in _frames.add(bytes)) {
        final reply = WindowsTorrentReader(frame);
        final sequence = reply.integer();
        final completer = _pending[sequence];
        if (completer == null) throw const FormatException();
        final status = reply.byte();
        if (status == 0) {
          _pending.remove(sequence);
          completer.complete(reply);
        } else if (status == 1) {
          final code = reply.text(96);
          if (!RegExp(r'^DIRECT_TORRENT_[A-Z0-9_]{1,64}$').hasMatch(code)) {
            throw const FormatException();
          }
          Map<String, int>? details;
          if (supportsStoragePreview &&
              code == 'DIRECT_TORRENT_STORAGE_LOW' &&
              reply.remaining == 16) {
            final available = reply.longInteger();
            final required = reply.longInteger();
            if (available >= 0 && required > available) {
              details = {
                'availableBytes': available,
                'requiredBytes': required,
              };
            }
          }
          reply.end();
          _pending.remove(sequence);
          completer.completeError(_failure(code, details: details));
        } else {
          throw const FormatException();
        }
      }
    } catch (_) {
      close();
    }
  }

  void close() {
    if (closed) return;
    closed = true;
    for (final completer in _pending.values) {
      completer.completeError(_failure('DIRECT_TORRENT_UNAVAILABLE'));
    }
    _pending.clear();
    unawaited(process.stdin.close().catchError((_) {}));
    process.kill();
  }
}

/// Bounded framing/parsing is public only for pure tests; it cannot start a
/// native session. Reject oversized, truncated and unrecognized replies.
class WindowsTorrentFrames {
  final _buffer = <int>[];
  List<Uint8List> add(List<int> bytes) {
    // stdout normally arrives in small chunks; even coalesced frames are bounded.
    if (bytes.length > 262144 || _buffer.length + bytes.length > 270336) {
      throw const FormatException();
    }
    _buffer.addAll(bytes);
    final frames = <Uint8List>[];
    while (_buffer.length >= 4) {
      final size = ByteData.sublistView(
        Uint8List.fromList(_buffer.take(4).toList()),
      ).getUint32(0);
      if (size < 5 || size > 8192) throw const FormatException();
      if (_buffer.length < size + 4) break;
      frames.add(Uint8List.fromList(_buffer.sublist(4, size + 4)));
      _buffer.removeRange(0, size + 4);
    }
    return frames;
  }
}

class WindowsTorrentReader {
  WindowsTorrentReader(this.bytes);
  final Uint8List bytes;
  int _offset = 0;
  int get remaining => bytes.length - _offset;
  Uint8List _take(int count) {
    if (count < 0 || count > bytes.length - _offset) {
      throw const FormatException();
    }
    final result = Uint8List.sublistView(bytes, _offset, _offset + count);
    _offset += count;
    return result;
  }

  int byte() => _take(1).single;
  int integer() => ByteData.sublistView(_take(4)).getInt32(0);
  int longInteger() => ByteData.sublistView(_take(8)).getInt64(0);
  bool boolean() {
    final value = byte();
    if (value > 1) throw const FormatException();
    return value == 1;
  }

  String text(int maximum) {
    final count = integer();
    if (count < 0 || count > maximum) throw const FormatException();
    return utf8.decode(_take(count));
  }

  void end() {
    if (_offset != bytes.length) throw const FormatException();
  }
}

class WindowsTorrentWriter {
  final _bytes = BytesBuilder(copy: false);
  void integer(int value) {
    final bytes = ByteData(4)..setInt32(0, value);
    _bytes.add(bytes.buffer.asUint8List());
  }

  void byte(int value) => _bytes.addByte(value);
  void text(String value, int maximum) {
    final bytes = utf8.encode(value);
    if (bytes.length > maximum) throw const FormatException();
    integer(bytes.length);
    _bytes.add(bytes);
  }

  Uint8List frame() {
    final bytes = _bytes.takeBytes();
    if (bytes.length < 5 || bytes.length > 24576) throw const FormatException();
    return (BytesBuilder(copy: false)
          ..add((ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List())
          ..add(bytes))
        .takeBytes();
  }
}
