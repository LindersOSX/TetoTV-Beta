import 'package:anime_tv/features/marketplace/data/hls_static_uri_variables.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'expands only local literal path components, in both attribute orders',
    () {
      final variables = HlsStaticUriVariables()
        ..declare('#EXT-X-DEFINE:NAME="folder",VALUE="media/720p"')
        ..declare('#EXT-X-DEFINE:VALUE="track-01",NAME="track"');

      expect(
        variables.expandUri(r'{$folder}/{$track}.ts?static=1#fragment'),
        'media/720p/track-01.ts?static=1#fragment',
      );
      expect(
        variables.expandUri(r'https://cdn.example/{$folder}/master.m3u8'),
        'https://cdn.example/media/720p/master.m3u8',
      );
      expect(
        variables.expandUri(r'//cdn.example/{$folder}/chunk.ts'),
        '//cdn.example/media/720p/chunk.ts',
      );
      expect(
        variables.expandUri(r'/stream/{$track}.mp4'),
        '/stream/track-01.mp4',
      );
      expect(
        variables.expandUri('unchanged%20uri.ts?value=signed'),
        'unchanged%20uri.ts?value=signed',
      );
    },
  );

  test('definitions are scoped, ordered and not reusable across manifests', () {
    final variables = HlsStaticUriVariables();
    expect(
      () => variables.expandUri(r'{$folder}/seg.ts'),
      throwsFormatException,
    );
    variables.declare('#EXT-X-DEFINE:NAME="folder",VALUE="media"');
    expect(variables.expandUri(r'{$folder}/seg.ts'), 'media/seg.ts');
    expect(
      () => HlsStaticUriVariables().expandUri(r'{$folder}/seg.ts'),
      throwsFormatException,
    );
    expect(
      () => variables.declare('#EXT-X-DEFINE:NAME="folder",VALUE="other"'),
      throwsFormatException,
    );
  });

  test('rejects unsupported or ambiguous declarations', () {
    final rejected = <String>[
      '#EXT-X-DEFINE:IMPORT="folder"',
      '#EXT-X-DEFINE:QUERYPARAM="token"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media",IMPORT="other"',
      '#EXT-X-DEFINE:NAME="folder",NAME="duplicate",VALUE="media"',
      '#EXT-X-DEFINE:NAME="",VALUE="media"',
      '#EXT-X-DEFINE:NAME="folder.name",VALUE="media"',
      '#EXT-X-DEFINE:NAME="folder",VALUE=""',
      '#EXT-X-DEFINE:NAME="folder",VALUE="/media"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media/"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media//720p"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="."',
      '#EXT-X-DEFINE:NAME="folder",VALUE=".."',
      '#EXT-X-DEFINE:NAME="folder",VALUE="a/../b"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="https://cdn.example"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media?token=secret"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="%2fmedia"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media#fragment"',
      r'#EXT-X-DEFINE:NAME="folder",VALUE="media\folder"',
      r'#EXT-X-DEFINE:NAME="folder",VALUE="{$other}"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media\r\nother"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="media"\n',
      '#EXT-X-DEFINE:NAME="${'a' * 65}",VALUE="media"',
      '#EXT-X-DEFINE:NAME="folder",VALUE="${'a' * 513}"',
    ];
    for (final declaration in rejected) {
      expect(
        () => HlsStaticUriVariables().declare(declaration),
        throwsFormatException,
        reason: 'All unsupported declarations must fail closed.',
      );
    }
  });

  test(
    'rejects unresolved, malformed, or authority/query/fragment variables',
    () {
      final variables = HlsStaticUriVariables()
        ..declare('#EXT-X-DEFINE:NAME="folder",VALUE="media"');
      const rejected = <String>[
        r'{$missing}/seg.ts',
        r'{$folder/seg.ts',
        r'{$folder}/{$missing}.ts',
        r'https://{$folder}.example/seg.ts',
        r'https://cdn.example:{$folder}/seg.ts',
        r'https://cdn.example{$folder}',
        r'//{$folder}.example/seg.ts',
        r'  //{$folder}.example/seg.ts',
        r'///{$folder}.example/seg.ts',
        r'https:///{$folder}.example/seg.ts',
        r'{$folder}://cdn.example/seg.ts',
        r'htt{$folder}://cdn.example/seg.ts',
        r'https:{$folder}/seg.ts',
        r'/stream.ts?name={$folder}',
        r'/{$folder}/stream.ts#{$folder}',
        r'/{$folder}/../stream.ts',
        r'/{$folder}/./stream.ts',
        r'/{$folder}\stream.ts',
        r'/%{$folder}.ts',
        '/\r\n'
            r'{$folder}.ts',
      ];
      for (final uri in rejected) {
        expect(() => variables.expandUri(uri), throwsFormatException);
      }
    },
  );

  test('bounds the number of definitions and the expansion size', () {
    final variables = HlsStaticUriVariables()
      ..declare('#EXT-X-DEFINE:NAME="large",VALUE="${'a' * 512}"');
    for (var index = 1; index < 32; index++) {
      variables.declare('#EXT-X-DEFINE:NAME="var$index",VALUE="value"');
    }
    expect(
      () => variables.declare('#EXT-X-DEFINE:NAME="overflow",VALUE="value"'),
      throwsFormatException,
    );
    expect(variables.expandUri(r'{$large}').length, 512);
    expect(
      () => variables.expandUri(r'{$large}/{$large}/{$large}/{$large}'),
      throwsFormatException,
    );
    expect(
      () => variables.expandUri(
        '${'a' * 2048}'
        r'{$large}',
      ),
      throwsFormatException,
    );
  });
}
