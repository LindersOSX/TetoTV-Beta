import 'dart:isolate';

// An immediate kill can interrupt Dart while it is returning through a native
// pointer callback. Shutdown must wait until that native call/event has unwound.
const nativeProviderWorkerShutdownPriority = Isolate.beforeNextEvent;

/// Shared by searches in the discovery host isolate, including workers whose
/// caller has timed out. Do not recycle a slot until the OS/Dart exit arrives.
/// A genuinely wedged native call must not create an unbounded wave of heaps.
class NativeProviderWorkerPool {
  NativeProviderWorkerPool({this.capacity = 6}) {
    if (capacity < 1) throw ArgumentError.value(capacity, 'capacity');
  }

  final int capacity;
  int _active = 0;

  int get active => _active;

  NativeProviderWorkerLease? tryAcquire() {
    if (_active >= capacity) return null;
    _active++;
    return NativeProviderWorkerLease._(() => _active--);
  }
}

class NativeProviderWorkerLease {
  NativeProviderWorkerLease._(this._release);

  void Function()? _release;

  void release() {
    final callback = _release;
    _release = null;
    callback?.call();
  }
}
