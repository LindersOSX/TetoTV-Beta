import 'dart:async';
import 'dart:typed_data';

import 'package:anime_tv/features/player/application/caption_preview_capture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps the active frame without changing playback', () async {
    final frame = Uint8List.fromList([1, 2, 3]);
    expect(
      await captureCaptionPreviewFrame(
        capture: () async => frame,
        isCurrent: () => true,
      ),
      same(frame),
    );
  });
  test('does not capture stale or disposed playback', () async {
    var calls = 0;
    expect(
      await captureCaptionPreviewFrame(
        capture: () async {
          calls++;
          return Uint8List(1);
        },
        isCurrent: () => false,
      ),
      isNull,
    );
    expect(calls, 0);
  });
  test('drops frames when playback changes during capture', () async {
    var current = true;
    final pending = Completer<Uint8List?>();
    final result = captureCaptionPreviewFrame(
      capture: () => pending.future,
      isCurrent: () => current,
    );
    current = false;
    pending.complete(Uint8List(1));
    expect(await result, isNull);
  });
  test(
    'protected, empty, failed and oversized frames use the sample',
    () async {
      for (final frame in [
        null,
        Uint8List(0),
        Uint8List(8 * 1024 * 1024 + 1),
      ]) {
        expect(
          await captureCaptionPreviewFrame(
            capture: () async => frame,
            isCurrent: () => true,
          ),
          isNull,
        );
      }
      expect(
        await captureCaptionPreviewFrame(
          capture: () async => throw StateError('Protected surface'),
          isCurrent: () => true,
        ),
        isNull,
      );
    },
  );
  test('a capture timeout never blocks opening Studio', () async {
    final pending = Completer<Uint8List?>();
    expect(
      await captureCaptionPreviewFrame(
        capture: () => pending.future,
        isCurrent: () => true,
        timeout: const Duration(milliseconds: 5),
      ),
      isNull,
    );
    pending.completeError(StateError('Late capture failure'));
    await Future<void>.delayed(Duration.zero);
  });
}
