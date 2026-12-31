import 'dart:isolate';
import 'dart:io';

import 'package:anime_tv/features/marketplace/data/native_provider_worker_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('native provider shutdown never interrupts an active callback', () {
    expect(nativeProviderWorkerShutdownPriority, Isolate.beforeNextEvent);
    expect(nativeProviderWorkerShutdownPriority, isNot(Isolate.immediate));
  });

  test('all searches share a bounded number of live native worker leases', () {
    final pool = NativeProviderWorkerPool(capacity: 2);
    final first = pool.tryAcquire()!;
    final second = pool.tryAcquire()!;
    expect(pool.active, 2);
    // A timed-out caller cannot release a worker still executing native code.
    expect(pool.tryAcquire(), isNull);
    first.release();
    expect(pool.active, 1);
    final replacement = pool.tryAcquire()!;
    expect(pool.active, 2);
    expect(pool.tryAcquire(), isNull);
    first.release();
    expect(pool.active, 2);
    second.release();
    replacement.release();
    expect(pool.active, 0);
  });

  test('an invalid native worker capacity is rejected', () {
    expect(() => NativeProviderWorkerPool(capacity: 0), throwsArgumentError);
  });

  test('native exit tracking is independent from the result port lifetime', () {
    final source = File(
      'lib/features/marketplace/data/seanime_javascript_provider.dart',
    ).readAsStringSync();
    expect(source, contains('onExit: responses.sendPort'));
    expect(source, contains('isolate.addOnExitListener(exits.sendPort)'));
    expect(
      source,
      contains('isolate.kill(priority: nativeProviderWorkerShutdownPriority)'),
    );
    expect(
      source,
      isNot(contains('isolate.kill(priority: Isolate.immediate)')),
    );
    final exitListener = source.substring(
      source.indexOf('final exitSubscription = exits.listen'),
      source.indexOf('isolate = await Isolate.spawn'),
    );
    expect(exitListener, contains('workerLease.release()'));
    expect(exitListener, isNot(contains('completed.completeError')));
    final finalCleanup = source.substring(
      source.indexOf('await responseSubscription?.cancel()'),
      source.indexOf('void _providerIsolateEntry'),
    );
    expect(finalCleanup, contains('if (isolate == null)'));
    expect(finalCleanup, contains('workerLease.release()'));
  });
}
