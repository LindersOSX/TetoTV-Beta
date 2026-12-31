import 'dart:ffi';
import 'dart:isolate';

import 'package:flutter_js/quickjs/ffi.dart' as js;
import 'package:flutter_js/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native pointer callbacks fail safely on a real Dart worker', (
    _,
  ) async {
    final result = await Isolate.run(
      _exerciseNativeCallbacks,
      debugName: 'tetotv-quickjs-callback-regression',
    );
    expect(result['throwingMethod'], isTrue);
    expect(result['missingRegistration'], isTrue);
    expect(result['recoveryValue'], 42);
    expect(result['liveRuntimeCount'], 0);
  });

  testWidgets('callback error formatting failure is a recoverable JS error', (
    _,
  ) async {
    final result = await Isolate.run(() {
      final runtime = QuickJsRuntime2(
        timeout: 1000,
        memoryLimit: 48 * 1024 * 1024,
      );
      var callbackInvoked = false;
      try {
        runtime.onMessage('fixture', (_) {
          callbackInvoked = true;
          throw _UnsafeError();
        });
        final error = runtime.evaluate("sendMessage('fixture', '{}')");
        return {
          'callbackInvoked': callbackInvoked,
          'isError': error.isError,
          'message': error.stringResult,
          'recovered': runtime.evaluate('6 * 7').stringResult,
        };
      } finally {
        runtime.dispose();
      }
    }, debugName: 'tetotv-quickjs-serialization-regression');
    expect(result['callbackInvoked'], isTrue);
    expect(result['isError'], isTrue);
    // QuickJS may already have a pending engine error. The contract here is
    // a reported error and a still-usable runtime, not a specific error text.
    expect(result['message'], isNotEmpty);
    expect(result['recovered'], '42');
  });

  testWidgets('promise notification errors and repeated disposal stay safe', (
    _,
  ) async {
    final result = await Isolate.run(() {
      var callbackInvoked = false;
      final runtime = QuickJsRuntime2(
        timeout: 1000,
        hostPromiseRejectionHandler: (_) {
          callbackInvoked = true;
          throw _UnsafeError();
        },
      );
      try {
        runtime.evaluate("Promise.reject('synthetic rejection')");
        runtime.executePendingJob();
        return {
          'callbackInvoked': callbackInvoked,
          'recovered': runtime.evaluate('6 * 7').stringResult,
        };
      } finally {
        runtime.dispose();
        runtime.dispose();
      }
    }, debugName: 'tetotv-quickjs-finalization-regression');
    expect(result['callbackInvoked'], isTrue);
    expect(result['recovered'], '42');
  });
}

Map<String, Object> _exerciseNativeCallbacks() {
  final port = ReceivePort();
  var fail = true;
  final runtime = js.jsNewRuntime(
    (ctx, type, args) {
      if (type == js.JSChannelType.FREE_OBJECT) return nullptr;
      if (fail) throw StateError('Synthetic callback failure');
      return js.jsNewInt64(ctx, 42);
    },
    1000,
    port,
  );
  final context = js.jsNewContext(runtime);
  final data = js.jsUNDEFINED();
  final function = js.jsNewCFunction(context, data);
  final thisValue = js.jsUNDEFINED();
  js.jsFreeValue(context, data);
  final result = <String, Object>{};
  try {
    var value = js.jsCall(context, function, thisValue, const []);
    result['throwingMethod'] = js.jsIsException(value) != 0;
    js.jsFreeValue(context, value);

    final opaque = js.runtimeOpaques.remove(runtime)!;
    try {
      value = js.jsCall(context, function, thisValue, const []);
      result['missingRegistration'] = js.jsIsException(value) != 0;
      js.jsFreeValue(context, value);
    } finally {
      js.runtimeOpaques[runtime] = opaque;
    }

    fail = false;
    value = js.jsCall(context, function, thisValue, const []);
    result['recoveryValue'] = js.jsToInt64(context, value);
    js.jsFreeValue(context, value);
  } finally {
    js.jsFreeValue(context, function);
    js.jsFreeValue(context, thisValue);
    js.jsFreeContext(context);
    js.jsFreeRuntime(runtime);
    js.jsFreeRuntime(runtime);
    port.close();
  }
  result['liveRuntimeCount'] = js.runtimeOpaques.length;
  return result;
}

class _UnsafeError extends Error {
  @override
  String toString() => throw StateError('Synthetic error formatting failure');
}
