// Runs only synthetic QuickJS input in a disposable process; no app state,
// providers, network requests or device data are opened.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_js/quickjs/ffi.dart' as js;
import 'package:anime_tv/features/marketplace/data/native_provider_worker_policy.dart';

Future<void> main(List<String> arguments) async {
  final mode = arguments.single;
  if (mode != 'immediate' && mode != 'event-boundary') {
    throw ArgumentError('Expected immediate or event-boundary');
  }
  if (mode == 'immediate' && Platform.environment['TETOTV_REPRODUCE_UNSAFE_CALLBACK_KILL'] != '1') {
    throw StateError('Unsafe mode deliberately crashes this disposable process. Explicit opt-in is required.');
  }
  final messages = ReceivePort();
  final errors = ReceivePort();
  final stopped = Completer<void>();
  final events = <String>[];
  final worker = await Isolate.spawn(
    _worker,
    messages.sendPort,
    onExit: messages.sendPort,
    onError: errors.sendPort,
    paused: true,
  );
  final errorSubscription = errors.listen((error) {
    if (!stopped.isCompleted) stopped.completeError(StateError('$error'));
  });
  final subscription = messages.listen((message) {
    if (message == null) {
      if (!stopped.isCompleted) stopped.complete();
    } else {
      events.add('$message');
      if (message == 'entered') {
        worker.kill(
          priority: mode == 'immediate'
              ? Isolate.immediate
              : nativeProviderWorkerShutdownPriority,
        );
      }
    }
  });
  worker.resume(worker.pauseCapability!);
  try {
    await stopped.future.timeout(const Duration(seconds: 5));
    if (!events.contains('entered')) {
      throw StateError('Native callback never entered');
    }
    if (mode == 'event-boundary' &&
        (!events.contains('returned') || !events.contains('disposed'))) {
      throw StateError('Callback or native cleanup was interrupted: $events');
    }
    stdout.writeln('PASS $mode: $events');
  } finally {
    await subscription.cancel();
    await errorSubscription.cancel();
    messages.close();
    errors.close();
  }
}

void _worker(SendPort parent) {
  final port = ReceivePort();
  final runtime = js.jsNewRuntime(
    (ctx, type, args) {
      if (type != js.JSChannelType.METHON) return nullptr;
      parent.send('entered');
      final clock = Stopwatch()..start();
      while (clock.elapsedMilliseconds < 400) {
        // A synchronous Dart callback, not a JS bytecode loop. A native engine's
        // bytecode interrupt cannot preempt or finish this host callback.
      }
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
  try {
    final result = js.jsCall(context, function, thisValue, const []);
    try {
      if (js.jsToInt64(context, result) != 42) {
        throw StateError('Wrong callback return');
      }
    } finally {
      js.jsFreeValue(context, result);
    }
    parent.send('returned');
  } finally {
    js.jsFreeValue(context, function);
    js.jsFreeValue(context, thisValue);
    js.jsFreeContext(context);
    js.jsFreeRuntime(runtime);
    port.close();
    parent.send('disposed');
  }
}
