import 'dart:ffi';

/// A Dart exception must never escape a pointer-returning native callback.
///
/// Returning a real native null pointer is different from letting Dart return
/// a null object through the generated FFI return-value unboxer. The latter can
/// crash the process before the native caller gets a chance to handle failure.
Pointer<T> invokeNativePointerCallbackSafely<T extends NativeType>(
  Pointer<T> Function() callback, {
  required Pointer<T> exceptionalReturn,
}) {
  try {
    return callback();
  } catch (_) {
    // Do not stringify/log arbitrary extension exceptions or call JS again.
    // Error construction itself can fail while the runtime is unwinding.
    return exceptionalReturn;
  }
}
