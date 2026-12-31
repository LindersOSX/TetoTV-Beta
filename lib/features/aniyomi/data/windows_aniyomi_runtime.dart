import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';

/// The trusted controller never loads APK code. It owns approvals and the
/// network broker; every provider call uses a disposable native AppContainer.
class WindowsAniyomiRuntime {
  static final instance = WindowsAniyomiRuntime();
  WindowsAniyomiRuntime() : _controllerFactory = null;

  /// An initialized private pipe, for deterministic transport/lifecycle tests.
  WindowsAniyomiRuntime.forTesting(this._controllerFactory);
  final Future<WindowsAniyomiConnection> Function()? _controllerFactory;
  Future<WindowsAniyomiConnection>? _connecting;
  bool _desiredEnabled = false;
  bool _closing = false;
  int _imageSlots = 0;
  int _epoch = 0;
  final List<Completer<bool>> _imageWaiting = [];

  Future<void> _acquireImage() async {
    if (_imageSlots < 2) {
      _imageSlots++;
      return;
    }
    if (_imageWaiting.length >= 64) throw const FormatException();
    final permit = Completer<bool>();
    _imageWaiting.add(permit);
    if (!await permit.future) throw const FormatException();
  }

  void _releaseImage() {
    if (_imageWaiting.isEmpty) {
      _imageSlots--;
    } else {
      _imageWaiting.removeAt(0).complete(true);
    }
  }

  Future<WindowsAniyomiConnection> _connection() async {
    if (_closing) throw const FormatException();
    final epoch = _epoch;
    final pending = _connecting ??= _connectController();
    try {
      final connection = await pending;
      if (_closing || epoch != _epoch) {
        connection.close();
        throw const FormatException();
      }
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

  Future<WindowsAniyomiConnection> _connectController() async {
    final connection = await (_controllerFactory?.call() ?? _launch());
    try {
      // A fresh controller starts disabled. Restore only execution enablement,
      // never replay trust revocations or a provider request with side effects.
      if (_desiredEnabled) {
        final reply = await connection.call('configure', {
          'enabled': true,
          'revokeApprovals': false,
        });
        if (reply['ok'] != true) throw const FormatException();
      }
      return connection;
    } catch (_) {
      connection.close();
      rethrow;
    }
  }

  Future<WindowsAniyomiConnection> _launch() async {
    final runtime = p.join(
      p.dirname(Platform.resolvedExecutable),
      'runtime',
      'aniyomi',
    );
    final java = p.join(runtime, 'java', 'bin', 'java.exe');
    for (final file in [
      java,
      p.join(runtime, 'tetotv-extension-host.jar'),
      p.join(runtime, 'TetoAniyomiSandbox.exe'),
      p.join(runtime, 'native', 'quickjs.dll'),
      p.join(runtime, 'runtime-manifest.json'),
    ]) {
      if (await FileSystemEntity.type(file, followLinks: false) !=
          FileSystemEntityType.file) {
        throw const FileSystemException('Extension runtime unavailable');
      }
    }
    final root = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'windows-aniyomi'),
    );
    final type = await FileSystemEntity.type(root.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.directory) {
      throw const FileSystemException('Extension storage unavailable');
    }
    await root.create(recursive: true);
    final process = await Process.start(
      java,
      [
        '-Xms16m',
        '-Xmx384m',
        '-XX:+DisableAttachMechanism',
        '-XX:-UsePerfData',
        '-XX:-CreateCoredumpOnCrash',
        '-XX:ErrorFile=NUL',
        '-Djava.awt.headless=true',
        '-Djava.io.tmpdir=${root.path}',
        '-cp',
        '${p.join(runtime, 'tetotv-extension-host.jar')};${p.join(runtime, 'lib', '*')}',
        'dev.animetv.anime_tv.aniyomi.WindowsControlHost',
      ],
      workingDirectory: runtime,
      runInShell: false,
      includeParentEnvironment: false,
      environment: {
        for (final key in ['SystemRoot', 'WINDIR'])
          key: ?Platform.environment[key],
        'TEMP': root.path,
        'TMP': root.path,
      },
    );
    final connection = WindowsAniyomiConnection(process);
    try {
      final attached = await WindowsDesktopBridge.channel.invokeMethod<bool>(
        'attachExtensionController',
        {'pid': process.pid},
      );
      if (attached != true) throw const FormatException();
      final result = await connection.call('initialize', {'root': root.path});
      if (result['ok'] != true) throw const FormatException();
      return connection;
    } catch (_) {
      connection.close();
      process.kill();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> invoke(
    String method,
    Map<String, dynamic> arguments,
  ) async {
    if (method == 'configure') {
      _desiredEnabled = arguments['enabled'] == true;
    }
    // Disposal/cancellation must not start a JVM. An explicit approval revoke
    // still reaches the store even when no controller is currently running.
    if ((method == 'configure' &&
                arguments['enabled'] != true &&
                arguments['revokeApprovals'] == false ||
            method == 'cancel') &&
        _connecting == null) {
      return const {'ok': true, 'data': <String, dynamic>{}};
    }
    var imageAcquired = false;
    final epoch = _epoch;
    try {
      if (method == 'fetchImage') {
        await _acquireImage();
        imageAcquired = true;
        if (epoch != _epoch) throw const FormatException();
      }
      // A late cancellation belongs to its original process. It must not start
      // a new controller or cancel a similarly numbered request after restart.
      final pending = _connecting;
      final connection = method == 'cancel'
          ? pending == null
                ? null
                : await pending
          : await _connection();
      if (connection == null || method == 'cancel' && connection.closed) {
        return const {'ok': true, 'data': <String, dynamic>{}};
      }
      final result = await connection.call(method, arguments);
      if (method == 'fetchImage' && result['ok'] == true) {
        final data = result['data'];
        if (data is! Map || data['imageBase64'] is! String) {
          throw const FormatException();
        }
        final encoded = data['imageBase64'] as String;
        if (encoded.length > 28 * 1024 * 1024) {
          throw const FormatException();
        }
        final bytes = base64Decode(encoded);
        if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
          throw const FormatException();
        }
        return {'ok': true, 'data': bytes};
      }
      return result;
    } catch (_) {
      // Do not expose JVM messages, file paths, source URLs or image tokens.
      return const {'ok': false, 'error': 'worker_unavailable'};
    } finally {
      if (imageAcquired) _releaseImage();
    }
  }

  Future<void> close() async {
    _desiredEnabled = false;
    _epoch++;
    for (final waiting in _imageWaiting) {
      waiting.complete(false);
    }
    _imageWaiting.clear();
    final pending = _connecting;
    _connecting = null;
    if (pending == null) return;
    _closing = true;
    try {
      final connection = await pending;
      connection.close();
      try {
        await connection.process.exitCode.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        connection.process.kill();
        await connection.process.exitCode;
      }
    } catch (_) {
      // The native job is the final backstop, including descendants.
    } finally {
      try {
        await WindowsDesktopBridge.channel.invokeMethod<void>(
          'closeExtensionController',
        );
      } catch (_) {}
      _closing = false;
    }
  }
}

/// Bounded private RPC transport, exposed to test the actual pipe behavior
/// rather than replacing concurrent calls with an in-memory method stub.
class WindowsAniyomiConnection {
  WindowsAniyomiConnection(this.process) {
    unawaited(_read());
    process.stderr.listen((_) {}, onError: (Object _) {});
    unawaited(
      process.stdin.done.then<void>(
        (_) => close(),
        onError: (Object _) => close(),
      ),
    );
    unawaited(process.exitCode.then((_) => close()));
  }
  final Process process;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  Future<void> _writeTail = Future<void>.value();
  var _sequence = 0;
  bool closed = false;

  Future<void> _read() async {
    try {
      await for (final result in decodeWindowsAniyomiFrames(process.stdout)) {
        final id = result['id'];
        if (id is! int || !_pending.containsKey(id)) {
          throw const FormatException();
        }
        _pending.remove(id)!.complete(result);
      }
    } catch (_) {
      // Broken or excessive frames terminate the connection, not just one RPC.
    } finally {
      close();
    }
  }

  Future<Map<String, dynamic>> call(
    String method,
    Map<String, dynamic> arguments,
  ) async {
    if (closed || _pending.length >= 32) throw const FormatException();
    final id = ++_sequence;
    final bytes = utf8.encode(
      jsonEncode({'id': id, 'method': method, 'args': arguments}),
    );
    if (bytes.length > 15 * 1024 * 1024) throw const FormatException();
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    final header = ByteData(4)..setUint32(0, bytes.length);
    // Serialize frame writes AND flushes, not entire RPC responses. IOSink
    // temporarily binds its stream while flushing; another add/close during
    // that interval throws and used to take down every source in a batch.
    final write = _writeTail.then<void>((_) async {
      if (closed) return;
      process.stdin.add(header.buffer.asUint8List());
      process.stdin.add(bytes);
      await process.stdin.flush();
    });
    _writeTail = write.catchError((Object _) => close());
    try {
      return await completer.future.timeout(const Duration(minutes: 2));
    } catch (_) {
      close();
      rethrow;
    }
  }

  void close() {
    if (closed) return;
    closed = true;
    // EOF shuts down the trusted controller and its sandbox jobs. No detached
    // process, listening control port or extension-owned player is left behind.
    // Wait for any flush to finish before closing the sink. This future never
    // holds up failure delivery; the owning runtime/job bounds process cleanup.
    unawaited(
      _writeTail.then((_) async {
        try {
          await process.stdin.close();
        } catch (_) {}
      }),
    );
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(const FormatException('Worker closed'));
      }
    }
    _pending.clear();
  }
}

/// Strict, bounded, length-prefixed JSON. A split or hostile frame cannot turn
/// into unbounded buffering or overflow Flutter's JSON parser recursion.
Stream<Map<String, dynamic>> decodeWindowsAniyomiFrames(
  Stream<List<int>> stream, {
  int maximumBytes = 29 * 1024 * 1024,
}) async* {
  final iterator = StreamIterator(stream);
  var current = <int>[];
  var offset = 0;
  Future<Uint8List?> read(int count, {bool eofAllowed = false}) async {
    final result = Uint8List(count);
    var copied = 0;
    while (copied < count) {
      if (offset == current.length) {
        if (!await iterator.moveNext()) {
          if (eofAllowed && copied == 0) return null;
          throw const FormatException('Incomplete frame');
        }
        current = iterator.current;
        offset = 0;
        if (current.isEmpty) continue;
      }
      final available = (current.length - offset).clamp(0, count - copied);
      result.setRange(copied, copied + available, current, offset);
      copied += available;
      offset += available;
    }
    return result;
  }

  try {
    while (true) {
      final header = await read(4, eofAllowed: true);
      if (header == null) return;
      final size = ByteData.sublistView(header).getUint32(0);
      if (size < 2 || size > maximumBytes) throw const FormatException();
      final bytes = (await read(size))!;
      final text = utf8.decode(bytes, allowMalformed: false);
      var quoted = false;
      var escaped = false;
      var depth = 0;
      for (final code in text.codeUnits) {
        if (quoted) {
          if (escaped) {
            escaped = false;
          } else if (code == 92) {
            escaped = true;
          } else if (code == 34) {
            quoted = false;
          }
        } else if (code == 34) {
          quoted = true;
        } else if (code == 123 || code == 91) {
          if (++depth > 16) throw const FormatException();
        } else if (code == 125 || code == 93) {
          if (--depth < 0) throw const FormatException();
        }
      }
      if (quoted || depth != 0) throw const FormatException();
      final value = jsonDecode(text);
      if (value is! Map<String, dynamic>) throw const FormatException();
      yield value;
    }
  } finally {
    await iterator.cancel();
  }
}
