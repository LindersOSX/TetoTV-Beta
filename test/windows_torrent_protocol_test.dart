
import 'package:anime_tv/core/platform/windows_torrent_runtime.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('private frames survive byte-at-a-time and coalesced delivery', () {
    final frame =
        (WindowsTorrentWriter()
              ..integer(7)
              ..byte(0)
              ..text('2.1.0-38', 80))
            .frame();
    final parser = WindowsTorrentFrames();
    final results = <Uint8List>[];
    for (final byte in frame) {
      results.addAll(parser.add([byte]));
    }
    expect(results.length, 1);
    final reader = WindowsTorrentReader(results.single);
    expect(reader.integer(), 7);
    expect(reader.byte(), 0);
    expect(reader.text(80), '2.1.0-38');
    reader.end();
    expect(WindowsTorrentFrames().add([...frame, ...frame]).length, 2);
  });
  test('frames reject oversized / underlength / excessive chunks', () {
    for (final size in [0, 4, 8193, 0xffffffff]) {
      expect(
        () => WindowsTorrentFrames().add(
          (ByteData(4)..setUint32(0, size)).buffer.asUint8List(),
        ),
        throwsFormatException,
      );
    }
    expect(
      () => WindowsTorrentFrames().add(List.filled(262145, 0)),
      throwsFormatException,
    );
  });
  test(
    'typed replies reject truncation, malformed UTF-8 and trailing data',
    () {
      expect(
        () => WindowsTorrentReader(Uint8List(3)).integer(),
        throwsFormatException,
      );
      expect(
        () =>
            WindowsTorrentReader(Uint8List.fromList([0, 0, 0, 1, 255])).text(8),
        throwsFormatException,
      );
      expect(
        () => WindowsTorrentReader(Uint8List.fromList([0, 0, 0, 20])).text(8),
        throwsFormatException,
      );
      expect(
        () => WindowsTorrentReader(Uint8List.fromList([2])).boolean(),
        throwsFormatException,
      );
      expect(
        () => WindowsTorrentReader(Uint8List(1)).end(),
        throwsFormatException,
      );
    },
  );
  test(
    'invalid start input fails before launching and never exposes magnet',
    () async {
      const secret = 'magnet:?xt=urn:btih:synthetic-private-fixture';
      await expectLater(
        WindowsTorrentRuntime().start(
          requestId: '../bad',
          magnet: secret,
          episode: 1,
        ),
        throwsA(
          isA<PlatformException>()
              .having((e) => e.code, 'code', 'DIRECT_TORRENT_INVALID_REQUEST')
              .having(
                (e) => e.toString(),
                'no source details',
                isNot(contains(secret)),
              ),
        ),
      );
      expect(await WindowsTorrentRuntime().cancelStart('unknown'), isFalse);
      expect(await WindowsTorrentRuntime().stop('unknown'), isFalse);
    },
  );
}
