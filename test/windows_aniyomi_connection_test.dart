import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _frame(Map<String, dynamic> value) {
  final bytes = utf8.encode(jsonEncode(value));
  return [
    ...(ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List(),
    ...bytes,
  ];
}

/// Real IOSink semantics, including its asynchronous flush binding. No JVM,
/// provider, account store or network access is involved in these tests.
class _PipeProcess extends Fake implements Process {
  _PipeProcess() {
    _input = IOSink(_InputConsumer(_receive, _finish));
  }
  late final IOSink _input;
  final output = StreamController<List<int>>();
  final _exited = Completer<int>();
  final methods = <String>[];
  bool enabled = false;
  bool _finished = false;
  @override
  IOSink get stdin => _input;
  @override
  Stream<List<int>> get stdout => output.stream;
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode => _exited.future;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    _finish();
    return true;
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    unawaited(output.close());
    _exited.complete(0);
  }

  void _receive(Map<String, dynamic> request) {
    final method = request['method'] as String;
    methods.add(method);
    if (method == 'configure') {
      enabled = (request['args'] as Map)['enabled'] == true;
    }
    final response = {
      'id': request['id'],
      'ok': method == 'configure' || enabled,
      if (method != 'configure' && !enabled) 'error': 'disabled',
      'data': {'maxConcurrentRequests': 2, 'echo': request['args']},
    };
    // Reply independently of subsequent requests, just like the real host.
    scheduleMicrotask(() {
      if (!_finished) output.add(_frame(response));
    });
  }
}

class _InputConsumer implements StreamConsumer<List<int>> {
  _InputConsumer(this.receive, this.onClose);
  final void Function(Map<String, dynamic>) receive;
  final void Function() onClose;
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final frame in decodeWindowsAniyomiFrames(stream)) {
      receive(frame);
    }
  }

  @override
  Future<void> close() async => onClose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('simultaneous source requests do not close the shared pipe', () async {
    final process = _PipeProcess()..enabled = true;
    final connection = WindowsAniyomiConnection(process);
    addTearDown(connection.close);
    final results = await Future.wait([
      for (var index = 0; index < 14; index++)
        connection.call('request', {'extension': index}),
    ]);
    expect(results, hasLength(14));
    expect(results.every((result) => result['ok'] == true), isTrue);
    expect(connection.closed, isFalse);
    expect(process.methods, hasLength(14));
  });

  test(
    'a restarted controller restores enablement without revoking approvals',
    () async {
      final processes = <_PipeProcess>[];
      final runtime = WindowsAniyomiRuntime.forTesting(() async {
        final process = _PipeProcess();
        processes.add(process);
        return WindowsAniyomiConnection(process);
      });
      addTearDown(runtime.close);
      expect(
        (await runtime.invoke('configure', {
          'enabled': true,
          'revokeApprovals': false,
        }))['ok'],
        isTrue,
      );
      expect(
        (await runtime.invoke('request', {'source': 'first'}))['ok'],
        isTrue,
      );
      processes.single.kill();
      await Future<void>.delayed(Duration.zero);
      final results = await Future.wait([
        for (var index = 0; index < 14; index++)
          runtime.invoke('request', {'source': index}),
      ]);
      expect(processes, hasLength(2));
      expect(results.every((result) => result['ok'] == true), isTrue);
      expect(processes.last.methods.first, 'configure');
      final echo = (results.first['data'] as Map)['echo'] as Map;
      expect(echo['source'], 0);
    },
  );

  test(
    'closing during a batch completes failures and does not relaunch for cancel',
    () async {
      final process = _PipeProcess()..enabled = true;
      final connection = WindowsAniyomiConnection(process);
      final failures = Future.wait([
        for (var index = 0; index < 5; index++)
          expectLater(
            connection.call('request', {'source': index}),
            throwsFormatException,
          ),
      ]);
      connection.close();
      await failures;
      await process.exitCode;

      var launches = 0;
      final runtime = WindowsAniyomiRuntime.forTesting(() async {
        launches++;
        return WindowsAniyomiConnection(_PipeProcess());
      });
      await runtime.close();
      expect((await runtime.invoke('cancel', {'requestId': 1}))['ok'], isTrue);
      expect(
        (await runtime.invoke('configure', {
          'enabled': false,
          'revokeApprovals': false,
        }))['ok'],
        isTrue,
      );
      expect(launches, 0);
    },
  );
}
