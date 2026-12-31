import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/settings/data/test_apk_downloader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporary;
  setUp(
    () async =>
        temporary = await Directory.systemTemp.createTemp('tetotv-test-apk-'),
  );
  tearDown(() async => temporary.delete(recursive: true));
  TestApkResponse response(
    int status, {
    Map<String, String> headers = const {},
    List<int> bytes = const [],
  }) => TestApkResponse(status, headers, Stream.value(bytes));
  const driveId = '1cqAfk58VK-U_r-qZXE7_JYmVU7PGAWh4';
  test(
    'public Dropbox file link requests a direct download and follows HTTPS redirect',
    () async {
      final calls = <Uri>[];
      final downloader = TestApkDownloader(
        request: (uri) async {
          calls.add(uri);
          if (uri.host == 'aftv.news') {
            return response(
              302,
              headers: {
                'location':
                    'https://www.dropbox.com/scl/fi/exampleShare/test.apk?rlkey=publicFixture&dl=0&raw=1',
              },
            );
          }
          if (uri.host == 'www.dropbox.com') {
            expect(uri.queryParameters, {'rlkey': 'publicFixture', 'dl': '1'});
            return response(
              302,
              headers: {
                'location':
                    'https://dl.dropboxusercontent.com/s/dl/exampleShare/test.apk',
              },
            );
          }
          expect(uri.host, 'dl.dropboxusercontent.com');
          return response(200, bytes: [0x50, 0x4b, 3, 4, 5, 6]);
        },
      );
      final file = await downloader.download(
        code: '123',
        temporaryDirectory: temporary,
        onProgress: (_, _) {},
      );
      expect(await file.length(), 6);
      expect(calls, hasLength(3));
    },
  );

  test('only rewrites Dropbox file links, not folders or lookalike hosts', () {
    expect(
      testApkPublicUri(
        'https://dropbox.com/s/exampleShare/test.apk',
      ).queryParameters,
      {'dl': '1'},
    );
    for (final url in [
      'https://www.dropbox.com/scl/fo/exampleShare?dl=0',
      'https://dropbox.com.example.org/s/exampleShare/test.apk?dl=0',
    ]) {
      expect(testApkPublicUri(url), Uri.parse(url));
    }
  });

  test('downloads an APK through the marked AnonFiles share page', () async {
    final calls = <Uri>[];
    final downloader = TestApkDownloader(
      request: (uri) async {
        calls.add(uri);
        if (uri.host == 'aftv.news') {
          return response(
            302,
            headers: {'location': 'https://go.aftvnews.com/123'},
          );
        }
        if (uri.host == 'go.aftvnews.com') {
          return response(
            200,
            headers: {'content-type': 'text/html'},
            bytes: utf8.encode(
              '<div id="redirect_message"><a href="https://anonfilesnew.com/s/uploadFixture">APK</a></div>',
            ),
          );
        }
        expect(uri.host, 'anonfilesnew.com');
        if (uri.path == '/s/uploadFixture') {
          return response(
            302,
            headers: {'location': '/uploadFixture/test.apk'},
          );
        }
        if (uri.path == '/uploadFixture/test.apk') {
          return response(
            200,
            headers: {'content-type': 'text/html'},
            bytes: utf8.encode(
              '<a href="https://ads.example/">Ad</a>'
              '<a id="primary-base" data-tianji-event="https://anonfilesnew.com/s/uploadFixture" href="/content/v4?s=fixture-signature">Download</a>',
            ),
          );
        }
        expect(uri.path, '/content/v4');
        expect(uri.queryParameters['s'], 'fixture-signature');
        return response(
          200,
          headers: {'content-type': 'application/octet-stream'},
          bytes: [0x50, 0x4b, 3, 4, 5, 6],
        );
      },
    );
    final file = await downloader.download(
      code: '123',
      temporaryDirectory: temporary,
      onProgress: (_, _) {},
    );
    expect(await file.length(), 6);
    expect(calls, hasLength(5));
  });

  test('rejects AnonFiles download controls for another upload or host', () {
    final origin = Uri.parse('https://anonfilesnew.com/uploadFixture/test.apk');
    for (final (upload, href) in [
      ('differentUpload', '/content/v4?s=fixture'),
      ('uploadFixture', 'https://ads.example/content/v4?s=fixture'),
      ('uploadFixture', '/signin'),
    ]) {
      expect(
        () => testApkLandingDestination(
          origin,
          '<a id="primary-base" data-tianji-event="https://anonfilesnew.com/s/$upload" href="$href">Download</a>',
        ),
        throwsA(isA<TestApkDownloadException>()),
      );
    }
  });
  test(
    'example numeric code resolves marked AFTVnews destination and public Drive file',
    () async {
      final calls = <Uri>[];
      final downloader = TestApkDownloader(
        request: (uri) async {
          calls.add(uri);
          if (uri.host == 'aftv.news') {
            return response(
              301,
              headers: {'location': 'https://go.aftvnews.com/9743043'},
            );
          }
          if (uri.host == 'go.aftvnews.com') {
            return response(
              200,
              headers: {'content-type': 'text/html'},
              bytes: utf8.encode(
                '<a href="https://ad.example/">Ad</a><div id="redirect_message" class="redirect-message">Redirecting to <a href="https://drive.google.com/file/d/$driveId/view?usp=sharing">APK</a></div>',
              ),
            );
          }
          expect(uri.host, 'drive.usercontent.google.com');
          expect(uri.queryParameters['id'], driveId);
          return response(
            200,
            headers: {
              'content-type': 'application/octet-stream',
              'content-length': '8',
            },
            bytes: [0x50, 0x4b, 3, 4, 5, 6, 7, 8],
          );
        },
      );
      final file = await downloader.download(
        code: '9743043',
        temporaryDirectory: temporary,
        onProgress: (_, _) {},
      );
      expect(await file.length(), 8);
      expect(file.parent.path, endsWith('updates'));
      expect(calls.length, 3);
    },
  );
  test(
    'Google large-file confirmation accepts only marked form, same file, safe host',
    () {
      final origin = Uri.https('drive.usercontent.google.com', '/download', {
        'id': driveId,
        'export': 'download',
      });
      String page({
        String id = driveId,
        String host = 'drive.usercontent.google.com',
      }) =>
          '<form id="download-form" action="https://$host/download" method="get"><input type="submit" id="uc-download-link" value="Download anyway"/><input type="hidden" name="id" value="$id"><input type="hidden" name="export" value="download"><input type="hidden" name="confirm" value="t"><input type="hidden" name="uuid" value="test"></form>';
      expect(
        testApkLandingDestination(origin, page()).queryParameters['confirm'],
        't',
      );
      expect(
        () => testApkLandingDestination(origin, page(id: 'another-file')),
        throwsA(isA<TestApkDownloadException>()),
      );
      expect(
        () => testApkLandingDestination(origin, page(host: 'evil.example')),
        throwsA(isA<TestApkDownloadException>()),
      );
    },
  );
  test(
    'private addresses, insecure redirects, credentials and nonnumeric codes refused',
    () async {
      for (final url in [
        'http://example.com/test.apk',
        'https://127.0.0.1/test.apk',
        'https://192.168.1.2/test.apk',
        'https://localhost/test.apk',
        'https://user:password@example.com/test.apk',
        'https://example.com:8443/test.apk',
      ]) {
        expect(
          () => testApkPublicUri(url),
          throwsA(isA<TestApkDownloadException>()),
        );
      }
      final downloader = TestApkDownloader(
        request: (_) async => throw StateError('must not request'),
      );
      for (final code in [
        '',
        '0',
        '../file',
        'https://example.com/a.apk',
        '9743x',
        '12345678901',
      ]) {
        await expectLater(
          downloader.download(
            code: code,
            temporaryDirectory: temporary,
            onProgress: (_, _) {},
          ),
          throwsA(isA<TestApkDownloadException>()),
        );
      }
    },
  );
  test(
    'arbitrary HTML never executes or follows advertising/script links',
    () async {
      for (final page in [
        '<script>window.location="https://evil.example/a.apk"</script>',
        '<a href="https://evil.example/a.apk">download</a>',
        '<div id="redirect_message"><a href="http://example.com/a.apk">download</a></div>',
      ]) {
        expect(
          () => testApkLandingDestination(
            Uri.parse('https://go.aftvnews.com/123'),
            page,
          ),
          throwsA(isA<TestApkDownloadException>()),
        );
      }
    },
  );
  test(
    'damaged, truncated, oversized and failed downloads remove partial files',
    () async {
      for (final item in [
        response(200, bytes: [1, 2, 3, 4]),
        response(
          200,
          headers: {'content-length': '20'},
          bytes: [0x50, 0x4b, 3, 4],
        ),
        response(
          200,
          headers: {'content-length': '${TestApkDownloader.maximumBytes + 1}'},
        ),
        response(404),
      ]) {
        final downloader = TestApkDownloader(request: (_) async => item);
        await expectLater(
          downloader.download(
            code: '123',
            temporaryDirectory: temporary,
            onProgress: (_, _) {},
          ),
          throwsA(isA<TestApkDownloadException>()),
        );
        expect(temporary.listSync(recursive: true).whereType<File>(), isEmpty);
      }
    },
  );
  test(
    'redirect loops and cancellation are bounded and do not leave an APK',
    () async {
      final loop = TestApkDownloader(
        request: (_) async =>
            response(302, headers: {'location': 'https://aftv.news/123'}),
      );
      await expectLater(
        loop.download(
          code: '123',
          temporaryDirectory: temporary,
          onProgress: (_, _) {},
        ),
        throwsA(isA<TestApkDownloadException>()),
      );
      late TestApkDownloader cancelled;
      cancelled = TestApkDownloader(
        request: (_) async {
          cancelled.cancel();
          return response(200, bytes: [0x50, 0x4b, 3, 4]);
        },
      );
      await expectLater(
        cancelled.download(
          code: '123',
          temporaryDirectory: temporary,
          onProgress: (_, _) {},
        ),
        throwsA(isA<TestApkDownloadException>()),
      );
      expect(temporary.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );

  final liveCode = Platform.environment['TETOTV_TEST_APK_LIVE_CODE'];
  if (liveCode != null) {
    test(
      'opt-in live Downloader code saves an APK without installing',
      () async {
        final file = await TestApkDownloader().download(
          code: liveCode,
          temporaryDirectory: temporary,
          onProgress: (_, _) {},
        );
        expect(await file.length(), greaterThan(1024));
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
