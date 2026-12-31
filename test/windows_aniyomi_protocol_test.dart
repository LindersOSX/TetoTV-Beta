import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> frame(String text) {
  final payload = utf8.encode(text);
  return [
    ...(ByteData(4)..setUint32(0, payload.length)).buffer.asUint8List(),
    ...payload,
  ];
}

void main() {
  test(
    'fragmented and concatenated private frames preserve RPC identity',
    () async {
      final bytes = [
        ...frame('{"id":1,"ok":true}'),
        ...frame('{"id":2,"ok":false}'),
      ];
      final values = await decodeWindowsAniyomiFrames(
        Stream.fromIterable(bytes.map((value) => [value])),
      ).toList();
      expect(values.map((value) => value['id']), [1, 2]);
    },
  );

  test('rejects oversized and incomplete frames before decoding', () async {
    for (final bytes in [
      (ByteData(4)..setUint32(0, 1000)).buffer.asUint8List(),
      frame('{"id":1}').sublist(0, 7),
      [0, 0],
    ]) {
      await expectLater(
        decodeWindowsAniyomiFrames(
          Stream.value(bytes),
          maximumBytes: 100,
        ).toList(),
        throwsFormatException,
      );
    }
  });

  test('rejects deeply nested JSON and invalid UTF-8', () async {
    final deep =
        '${List.filled(17, '[').join()}0${List.filled(17, ']').join()}';
    for (final bytes in [
      frame(deep),
      [0, 0, 0, 2, 0xff, 0xff],
    ]) {
      await expectLater(
        decodeWindowsAniyomiFrames(Stream.value(bytes)).toList(),
        throwsFormatException,
      );
    }
  });

  test('quoted brackets do not count as nesting', () async {
    final values = await decodeWindowsAniyomiFrames(
      Stream.value(frame(jsonEncode({'id': 1, 'data': '[{\\"value\\"}]'}))),
    ).toList();
    expect(values.single['id'], 1);
  });
}
