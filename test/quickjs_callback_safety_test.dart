import 'dart:ffi';

import 'package:flutter_js/quickjs/callback_safety.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final result = Pointer<Uint8>.fromAddress(0x1234);
  final failure = Pointer<Uint8>.fromAddress(0x5678);

  test('native callback forwards a successful pointer unchanged', () {
    expect(
      invokeNativePointerCallbackSafely(
        () => result,
        exceptionalReturn: failure,
      ),
      result,
    );
  });
  test('native callback forwards a real native null pointer unchanged', () {
    expect(
      invokeNativePointerCallbackSafely<Uint8>(
        () => nullptr,
        exceptionalReturn: failure,
      ),
      nullptr,
    );
  });
  for (final error in [
    StateError('runtime closed'),
    ArgumentError('callback'),
    _UnsafeError(),
  ]) {
    test(
      'native callback traps ${error.runtimeType} without formatting it',
      () {
        expect(
          invokeNativePointerCallbackSafely<Uint8>(
            () => throw error,
            exceptionalReturn: failure,
          ),
          failure,
        );
      },
    );
  }
  test('native notification failures return a native null pointer', () {
    expect(
      invokeNativePointerCallbackSafely<Uint8>(
        () => throw StateError('closed'),
        exceptionalReturn: nullptr,
      ),
      nullptr,
    );
  });
  test('bad dynamic callback return cannot escape the native boundary', () {
    dynamic broken() => null;
    expect(
      invokeNativePointerCallbackSafely<Uint8>(
        () => broken(),
        exceptionalReturn: failure,
      ),
      failure,
    );
  });
}

class _UnsafeError extends Error {
  @override
  String toString() => throw StateError('Error formatting must not be called');
}
