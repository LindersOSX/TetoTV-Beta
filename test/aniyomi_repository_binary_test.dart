import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_binary.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_error.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_parser.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:flutter_test/flutter_test.dart';

// Public catalog data, fetched 2026-10-07. No extension APK/code is bundled.
const secozziCatalogFixture =
    'H4sIAAAAAAACA7WTMWjUUBzGybXUEJyyKIHC0alC815eermXczooOtzicO7ykrxcXpu8F/Jy7bUuDm516OQgxclB3HXpoJuDQ0HctBahgkjRQaiDFIyX3HFDhR608/f//t+f3/eeNt+hcbwZMr5U7+YZTZhYqhMe1O+KzBMDfbZ7a+WO0W64Fm1ZnuU0bEQbYcsOPey2SGhj3LQwcnGrSR3sudhHBJGg2fQdJyQotIhrB+EyXYCaGeV5Km9C2GN51PeALxLYpb7Y2mKQcLYpEmbSQU65ZILLF3O7qvZoRlNH5+mQ9sEa4SSgICd+NDSAwpjQsQuQOAarlcH4omh8qkyY0ZgSSSUMxAaPBQkgxghbDhoPTwaY6wgD26xMgKRruhjl+QEHqzKgMVvPAKc57EVQ/je4nRCZ0wzKzIdFAhwlFAdJmLA0Iak5iIKUQebfi0mf+xHNQMp7CzWEF78/VOzZf6e4SmdePX11/P7l3p8f9/WrI3T1RXTDmCkWF/LnB8+f7u9/eMYnZXssvz75tLuz/eT49qS8XMra25p2pXojOjhnG7KcNw4VLbmMMqr9Z3TBL6aLKmDaKmptpXNdPd37+e3rwePfuT4CV5J8U9Pmqg9mnhNkPhw3DhQtvgyO5fozMCYXg7HcP/2DvqYe7Ry9Ozn89XGgV8iGCP8CdZDNj7gEAAA=';
final _uri = Uri.parse(
  'https://github.com/Secozzi/aniyomi-extensions/raw/repo/index.pb',
);
AniyomiRepositoryDocument _parse(List<int> bytes) =>
    parseAniyomiRepositoryBytes(
      Uint8List.fromList(bytes),
      repositoryUri: _uri,
      kind: AniyomiMediaKind.anime,
    );
Matcher _error(AniyomiRepositoryParseError code) => throwsA(
  isA<AniyomiRepositoryParseException>().having((e) => e.code, 'code', code),
);
List<int> _varint(BigInt value) {
  if (value.isNegative) value += BigInt.one << 64;
  final result = <int>[];
  do {
    var byte = (value & BigInt.from(127)).toInt();
    value >>= 7;
    if (value != BigInt.zero) byte |= 128;
    result.add(byte);
  } while (value != BigInt.zero);
  return result;
}

List<int> _block(int number, List<int> value) => [
  ..._varint(BigInt.from((number << 3) | 2)),
  ..._varint(BigInt.from(value.length)),
  ...value,
];
List<int> _text(int number, String value) => _block(number, utf8.encode(value));
List<int> _integer(int number, String value) => [
  ..._varint(BigInt.from(number << 3)),
  ..._varint(BigInt.parse(value)),
];
List<int> _catalog({
  String name = 'Fixture',
  String id = '9223372036854775807',
  String apk = 'https://public.example/extension.apk',
  List<int> extra = const [],
}) => [
  ..._text(1, name),
  ..._text(2, 'FX'),
  ..._text(3, 'a' * 64),
  ..._block(4, _text(1, 'https://public.example')),
  ..._block(
    101,
    _block(1, [
      ..._text(1, 'Fixture'),
      ..._text(2, 'org.example.fixture'),
      ..._block(3, [
        ..._text(1, apk),
        ..._text(2, 'https://public.example/icon.png'),
      ]),
      ..._text(4, '17'),
      ..._integer(5, '17002'),
      ..._text(6, '17.2'),
      ..._integer(7, '1'),
      ..._block(9, [
        ..._integer(1, id),
        ..._text(2, 'Fixture'),
        ..._text(3, 'en'),
      ]),
    ]),
  ),
  ...extra,
];

void main() {
  test(
    'Mihon manga protobuf field 8 decodes even with an anime menu selection',
    () {
      final bytes = <int>[
        ..._text(1, 'Manga fixture'),
        ..._text(2, 'MF'),
        ..._text(3, 'a' * 64),
        ..._block(4, _text(1, 'https://public.example')),
        ..._block(
          101,
          _block(1, [
            ..._text(1, 'Manga fixture'),
            ..._text(2, 'eu.kanade.tachiyomi.extension.en.fixture'),
            ..._block(3, [
              ..._text(1, 'https://public.example/fixture.apk'),
              ..._text(2, 'https://public.example/fixture.png'),
            ]),
            ..._text(4, '1.4'),
            ..._integer(5, '7'),
            ..._text(6, '1.4.7'),
            ..._integer(7, '1'),
            ..._block(8, [
              ..._integer(1, '-9223372036854775808'),
              ..._text(2, 'Manga'),
              ..._text(3, 'en'),
              ..._text(7, 'Catalog note'),
            ]),
          ]),
        ),
      ];
      for (final input in [bytes, gzip.encode(bytes)]) {
        final result = parseAniyomiRepositoryBytes(
          Uint8List.fromList(input),
          repositoryUri: _uri,
          kind: AniyomiMediaKind.anime,
          detectMediaKind: true,
        );
        expect(result.kind, AniyomiMediaKind.manga);
        expect(result.extensions.single.extensionLib, '1.4');
        expect(
          result.extensions.single.sources.single.id,
          '-9223372036854775808',
        );
        expect(result.extensions.single.isTorrent, isFalse);
      }
    },
  );
  test('binary names resembling JSON do not confuse format detection', () {
    for (final name in ['[123456789', '{123456789']) {
      expect(_parse(_catalog(name: name)).metadata!.name, name);
    }
  });
  test('exact Secozzi gzip Protobuf catalog loads all current extensions', () {
    final doc = _parse(base64Decode(secozziCatalogFixture));
    expect(doc.repositoryUri, _uri);
    expect(doc.format, AniyomiRepositoryFormat.protobufStore);
    expect(doc.metadata!.name, 'Jellyfin, Stremio, and Torbox');
    expect(doc.extensions.map((e) => e.name), [
      'Jellyfin',
      'Stremio',
      'Torbox',
    ]);
    expect(doc.extensions.map((e) => e.extensionLib), everyElement('17'));
    expect(doc.extensions.last.sources.single.id, '8698648801670924388');
    expect(doc.extensions[1].isTorrent, isTrue);
  });
  test('raw and gzip protobuf preserve signed int64 IDs exactly', () {
    for (final id in ['9223372036854775807', '-9223372036854775808', '-1']) {
      for (final bytes in [_catalog(id: id), gzip.encode(_catalog(id: id))]) {
        expect(_parse(bytes).extensions.single.sources.single.id, id);
      }
    }
  });
  test('JSON and gzip JSON retain legacy parsing even at a pb URL', () {
    for (final bytes in [
      utf8.encode('[]'),
      utf8.encode('\n\r []'),
      gzip.encode(utf8.encode('[]')),
    ]) {
      expect(_parse(bytes).format, AniyomiRepositoryFormat.legacyIndex);
      expect(_parse(bytes).extensions, isEmpty);
    }
  });
  test('unknown scalar fields are skipped without changing known identity', () {
    expect(
      _parse(
        _catalog(extra: _text(120, 'future field')),
      ).extensions.single.name,
      'Fixture',
    );
  });
  test('duplicate identity-bearing fields fail closed', () {
    expect(
      () => _parse(_catalog(extra: _text(1, 'Imposter'))),
      _error(AniyomiRepositoryParseError.invalidDocument),
    );
  });
  test('binary decoding retains resource and delegated-catalog checks', () {
    expect(
      () => _parse(_catalog(apk: 'https://127.0.0.1/extension.apk')),
      _error(AniyomiRepositoryParseError.unsafeResource),
    );
    expect(
      () => _parse(
        _catalog(extra: _text(102, 'https://public.example/other.pb')),
      ),
      _error(AniyomiRepositoryParseError.delegatedIndex),
    );
  });
  test(
    'truncated gzip, invalid wire types, overlong varints and UTF8 are rejected',
    () {
      final bytes = base64Decode(secozziCatalogFixture);
      for (final invalid in [
        bytes.sublist(0, 20),
        [0],
        [0x0b],
        [0x0a, 10, 1],
        [0x0a, 1, 0xff],
        List<int>.filled(11, 0xff),
      ]) {
        expect(
          () => _parse(invalid),
          _error(AniyomiRepositoryParseError.invalidDocument),
        );
      }
    },
  );
  test('compressed and inflated catalog sizes are independently bounded', () {
    final oversized = Uint8List(AniyomiRepositoryLimits.maxPayloadBytes + 1);
    expect(
      () => _parse(oversized),
      _error(AniyomiRepositoryParseError.limitExceeded),
    );
    expect(
      () => _parse(gzip.encode(oversized)),
      _error(AniyomiRepositoryParseError.limitExceeded),
    );
  });
  test(
    'error messages and diagnostic codes never include exception payload',
    () {
      const error = AniyomiRepositoryParseException(
        AniyomiRepositoryParseError.invalidDocument,
        'secret token https://private.example',
      );
      expect(aniyomiRepositoryErrorCode(error), 'invalidDocument');
      expect(aniyomiRepositoryErrorMessage(error), isNot(contains('secret')));
      expect(
        aniyomiRepositoryErrorMessage(error),
        isNot(contains('private.example')),
      );
    },
  );
}
