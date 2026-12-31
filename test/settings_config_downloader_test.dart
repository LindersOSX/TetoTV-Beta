import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/data/settings_config_downloader.dart';
import 'package:flutter_test/flutter_test.dart';

String fixture() => SettingsBackupCodec.encodeLocal({
  'version': 1,
  'createdAt': 1720000000000,
  'settings': {'appearance_caption_text_size': '12'},
  'series': [],
  'mangaPreferences': [],
  'sources': [],
  'repositories': [],
  'addons': [],
});

SettingsConfigResponse response(
  String text, {
  String type = 'application/json',
  int? length,
}) => SettingsConfigResponse(200, {
  'content-type': type,
  'content-length': (length ?? utf8.encode(text).length).toString(),
}, Stream.value(utf8.encode(text)));

String anonFilesPage({
  String target = 'https://anonfilesnew.com/content/v4?s=fixture-signature',
  int mask = 89,
  bool reverse = true,
}) {
  final pieces = <String, String>{};
  final order = <List<Object>>[];
  final chars = target.codeUnits;
  for (var offset = 0; offset < chars.length; offset += 6) {
    final index = order.length;
    final key = '_part$index';
    final length = (chars.length - offset).clamp(0, 6);
    pieces[key] = base64Encode(
      List.generate(length, (i) => chars[offset + i] ^ (mask + i + index)),
    );
    order.add([key, index]);
  }
  final object =
      '{${pieces.entries.map((e) => '${e.key}:${jsonEncode(e.value)}').join(',')}}';
  return '''<a href="https://ads.example/offer">Ad</a>
<a id="primary-base" data-tianji-event="https://anonfilesnew.com/s/u_TrenXyyHP">Download</a>
<script>window.adMustNeverRun=true;var ignored=0,u=$object,o=${jsonEncode(reverse ? order.reversed.toList() : order)},l="",i=[];o.sort(function(e,t){return e[1]-t[1]});for(n=0;n<o.length;n++){c=o[n][0],a=d[h](u[c]),i=[];for(t=0;t<a.length;t++)i[t]=a.charCodeAt(t)^$mask+t+o[n][1];l+=String.fromCharCode.apply(0,i)}
</script><script>o.setAttribute(t[s],basePath)</script>''';
}

void main() {
  test(
    'Dropbox config shares keep their file key and request the JSON download',
    () {
      final uri = settingsConfigPublicUri(
        'https://www.dropbox.com/scl/fi/exampleShare/config.json?rlkey=fixture&dl=0',
      );
      expect(uri.queryParameters, {'rlkey': 'fixture', 'dl': '1'});
    },
  );

  final anonOrigin = Uri.parse(
    'https://anonfilesnew.com/u_TrenXyyHP/config.json',
  );
  test(
    'AnonFiles primary button data decodes without evaluating scripts or ads',
    () {
      for (final mask in [31, 89, 154]) {
        for (final reverse in [true, false]) {
          final destination = settingsConfigLandingDestination(
            anonOrigin,
            anonFilesPage(mask: mask, reverse: reverse),
          );
          expect(
            destination.toString(),
            'https://anonfilesnew.com/content/v4?s=fixture-signature',
          );
        }
      }
    },
  );
  test(
    'AnonFiles short URL, marked button and JSON form one bounded download',
    () async {
      final requested = <Uri>[];
      final displayed = <Uri>[];
      final downloader = SettingsConfigDownloader(
        request: (uri) async {
          requested.add(uri);
          if (uri.host == 'aftv.news') {
            return SettingsConfigResponse(302, {
              'location': 'https://anonfilesnew.com/s/u_TrenXyyHP',
            }, const Stream.empty());
          }
          if (uri.path.startsWith('/s/')) {
            return SettingsConfigResponse(302, {
              'location': '/u_TrenXyyHP/config.json',
            }, const Stream.empty());
          }
          if (uri.path == '/content/v4') return response(fixture());
          return response(anonFilesPage(), type: 'text/html');
        },
      );
      expect(
        SettingsBackupCodec.decodeLocal(
          await downloader.download(
            code: '123',
            onProgress: (_, _) {},
            onLink: displayed.add,
          ),
        ).settingsCount,
        1,
      );
      expect(requested.length, 4);
      expect(displayed, requested);
      expect(requested.any((u) => u.host == 'ads.example'), isFalse);
    },
  );
  test(
    'AnonFiles ordinary href is accepted only for its marked same-origin content endpoint',
    () {
      final html =
          '<a id="primary-base" data-tianji-event="https://anonfilesnew.com/s/u_TrenXyyHP" href="/content/v4?s=direct-signature">Download</a>';
      expect(
        settingsConfigLandingDestination(anonOrigin, html).path,
        '/content/v4',
      );
      for (final target in [
        'https://ads.example/content/v4?s=bad',
        'https://127.0.0.1/content/v4?s=bad',
        'http://anonfilesnew.com/content/v4?s=bad',
        'https://anonfilesnew.com/other?s=bad',
        'https://anonfilesnew.com/content/v4?s=one&s=two',
      ]) {
        expect(
          () => settingsConfigLandingDestination(
            anonOrigin,
            html.replaceAll('/content/v4?s=direct-signature', target),
          ),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
      }
    },
  );
  test(
    'AnonFiles rejects ambiguous, malformed, cross-file and out-of-bounds encoded data',
    () {
      final good = anonFilesPage();
      for (final html in [
        good.replaceAll('u_TrenXyyHP', 'different-file'),
        good.replaceAll('id="primary-base"', 'id="ad-button"'),
        good.replaceAll('^89+t+', '^900+t+'),
        good.replaceAll('setAttribute(t[s],basePath)', 'evaluateAnything()'),
        good.replaceAll('["_part1",1]', '["_part1",0]'),
        good.replaceAll('["_part1",1]', '["_missing",1]'),
        '$good$good',
        anonFilesPage(target: 'https://ads.example/content/v4?s=ad'),
        anonFilesPage(
          target: 'https://anonfilesnew.com/content/v4?s=one&extra=bad',
        ),
        '<a id="primary-base">Download</a><script>eval("run me")</script>',
      ]) {
        expect(
          () => settingsConfigLandingDestination(anonOrigin, html),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
      }
      expect(
        () => settingsConfigLandingDestination(
          Uri.parse('https://another.example/u_TrenXyyHP/config.json'),
          good,
        ),
        throwsA(isA<SettingsConfigDownloadException>()),
      );
    },
  );
  test(
    'numeric code follows only the marked AFTV destination and validates JSON',
    () async {
      final requested = <Uri>[];
      final progress = <int>[];
      final downloader = SettingsConfigDownloader(
        request: (uri) async {
          requested.add(uri);
          if (uri.host == 'aftv.news') {
            return SettingsConfigResponse(301, {
              'location': 'https://go.aftvnews.com/5082676',
            }, const Stream.empty());
          }
          if (uri.host == 'go.aftvnews.com') {
            return response(
              '<a href="https://ads.example/offer">Ad</a><div id="redirect_message"><a href="https://files.example/config.json?file=1&amp;download=1">Continue</a></div>',
              type: 'text/html',
            );
          }
          return response(fixture());
        },
      );
      final text = await downloader.download(
        code: ' 5082676 ',
        onProgress: (n, _) => progress.add(n),
      );
      expect(SettingsBackupCodec.decodeLocal(text).settingsCount, 1);
      expect(requested.map((u) => u.host), [
        'aftv.news',
        'go.aftvnews.com',
        'files.example',
      ]);
      expect(requested.last.queryParameters['download'], '1');
      expect(progress.last, utf8.encode(text).length);
    },
  );
  test(
    'public HTTPS gate rejects local addresses, credentials, ports and protocols',
    () {
      for (final uri in [
        'http://files.example/config.json',
        'https://localhost/file',
        'https://10.0.0.1/config',
        'https://127.0.0.1/file',
        'https://[::1]/file',
        'https://user:password@files.example/file',
        'https://files.example:444/file',
        'https://device.local/file',
        'file:///config.json',
      ]) {
        expect(
          () => settingsConfigPublicUri(uri),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
      }
    },
  );
  test(
    'no network request for a URL, punctuation or invalid numeric code',
    () async {
      var requests = 0;
      final downloader = SettingsConfigDownloader(
        request: (_) async {
          requests++;
          return response(fixture());
        },
      );
      for (final code in [
        '',
        '0',
        '12x',
        '-123',
        '12345678901',
        'https://files.example/config',
      ]) {
        await expectLater(
          downloader.download(code: code, onProgress: (_, _) {}),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
      }
      expect(requests, 0);
    },
  );
  test(
    'redirects cannot target a private network and loops are bounded',
    () async {
      for (final target in [
        'https://127.0.0.1/config',
        'https://aftv.news/123',
      ]) {
        var requests = 0;
        final downloader = SettingsConfigDownloader(
          request: (_) async {
            requests++;
            return SettingsConfigResponse(302, {
              'location': target,
            }, const Stream.empty());
          },
        );
        await expectLater(
          downloader.download(code: '123', onProgress: (_, _) {}),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
        expect(requests, 1);
      }
    },
  );
  test(
    'browser pages, ads, scripts and hosting landing pages do not execute or import',
    () async {
      for (final page in [
        '<html><script>location="https://files.example/config.json"</script></html>',
        '<a id="primary-base" data-tianji-event="https://anonfilesnew.com/s/abc">Download</a>',
        '<a href="https://ads.example/file.json">Continue</a>',
      ]) {
        final downloader = SettingsConfigDownloader(
          request: (_) async => response(page, type: 'text/html'),
        );
        await expectLater(
          downloader.download(code: '123', onProgress: (_, _) {}),
          throwsA(isA<SettingsConfigDownloadException>()),
        );
      }
    },
  );
  test(
    'invalid, truncated, unsupported and oversized bodies fail closed',
    () async {
      for (final body in [
        response('{"unexpected":"private-test-value"}'),
        response(fixture().substring(0, 20)),
        response(fixture(), length: utf8.encode(fixture()).length + 1),
        response(fixture(), length: SettingsConfigDownloader.maximumBytes + 1),
        response(
          'x' * (SettingsConfigDownloader.maximumPageBytes + 1),
          type: 'text/html',
        ),
        SettingsConfigResponse(403, {}, const Stream.empty()),
      ]) {
        final downloader = SettingsConfigDownloader(request: (_) async => body);
        await expectLater(
          downloader.download(code: '123', onProgress: (_, _) {}),
          throwsA(isA<Exception>()),
        );
      }
    },
  );
  test(
    'chunked responses enforce size limit without a content length',
    () async {
      final chunk = List.filled(1024 * 1024, 32);
      final downloader = SettingsConfigDownloader(
        request: (_) async => SettingsConfigResponse(
          200,
          {},
          Stream.fromIterable(List.filled(25, chunk)),
        ),
      );
      await expectLater(
        downloader.download(code: '123', onProgress: (_, _) {}),
        throwsA(isA<SettingsConfigDownloadException>()),
      );
    },
  );
  test(
    'UTF-8 BOM is accepted but binary content and malformed UTF-8 are rejected',
    () async {
      final bom = SettingsConfigDownloader(
        request: (_) async => response('\uFEFF${fixture()}'),
      );
      expect(
        SettingsBackupCodec.decodeLocal(
          await bom.download(code: '123', onProgress: (_, _) {}),
        ).settingsCount,
        1,
      );
      final binary = SettingsConfigDownloader(
        request: (_) async =>
            SettingsConfigResponse(200, {}, Stream.value([255, 255, 0])),
      );
      await expectLater(
        binary.download(code: '123', onProgress: (_, _) {}),
        throwsA(isA<SettingsConfigDownloadException>()),
      );
    },
  );
  test(
    'cancel interrupts a pending connection without waiting for the response',
    () async {
      final request = Completer<SettingsConfigResponse>();
      final downloader = SettingsConfigDownloader(
        request: (_) => request.future,
      );
      final result = downloader.download(code: '123', onProgress: (_, _) {});
      final assertion = expectLater(
        result,
        throwsA(
          isA<SettingsConfigDownloadException>().having(
            (e) => e.message,
            'message',
            'Download cancelled.',
          ),
        ),
      );
      downloader.cancel();
      await assertion;
      request.complete(response(fixture()));
    },
  );
  test('cancel interrupts a stalled body and cancels its stream', () async {
    var cancelled = false;
    final body = StreamController<List<int>>(onCancel: () => cancelled = true);
    final ready = Completer<void>();
    final downloader = SettingsConfigDownloader(
      request: (_) async {
        ready.complete();
        return SettingsConfigResponse(200, {}, body.stream);
      },
    );
    final result = downloader.download(code: '123', onProgress: (_, _) {});
    final assertion = expectLater(
      result,
      throwsA(isA<SettingsConfigDownloadException>()),
    );
    await ready.future;
    await Future<void>.delayed(Duration.zero);
    downloader.cancel();
    await assertion;
    expect(cancelled, isTrue);
    await body.close();
  });
  final localExample = Platform.environment['TETOTV_CONFIG_TEST_FILE'];
  if (localExample != null) {
    test(
      'opt-in local example validates without importing or exposing values',
      () async {
        final preview = SettingsBackupCodec.decodeLocal(
          await File(localExample).readAsString(),
        );
        expect(preview.hasDiscord, isFalse);
        expect(preview.asConfiguration().preservesExistingAccounts, isTrue);
        expect(preview.extensionCount, greaterThan(0));
      },
    );
  }
  final livePage = Platform.environment['TETOTV_CONFIG_LIVE_ANONFILES_URL'];
  if (livePage != null) {
    test(
      'opt-in live AnonFiles page downloads and validates config without importing',
      () async {
        final client = createPinnedPublicHttpsClient()
          ..connectionTimeout = const Duration(seconds: 15);
        addTearDown(() => client.close(force: true));
        final downloader = SettingsConfigDownloader(
          request: (uri) async {
            // Exercise the real host without claiming the external short-code
            // service is reachable from this test environment.
            if (uri.host == 'aftv.news') {
              return SettingsConfigResponse(302, {
                'location': livePage,
              }, const Stream.empty());
            }
            final request = await client.getUrl(
              settingsConfigPublicUri(uri.toString()),
            );
            request.followRedirects = false;
            request.headers.set(
              HttpHeaders.userAgentHeader,
              'TetoTV-SettingsImport/1.0',
            );
            final response = await request.close();
            return SettingsConfigResponse(response.statusCode, {
              for (final key in ['location', 'content-type', 'content-length'])
                if (!(key == 'content-length' &&
                    response.compressionState ==
                        HttpClientResponseCompressionState.decompressed))
                  if (response.headers.value(key) case final String value)
                    key: value,
            }, response);
          },
        );
        final document = await downloader.download(
          code: '123',
          onProgress: (_, _) {},
        );
        final preview = SettingsBackupCodec.decodeLocal(document);
        expect(preview.settingsCount, 17);
        expect(preview.hasDiscord, isFalse);
        if (localExample != null) {
          expect(
            document == await File(localExample).readAsString(),
            isTrue,
            reason:
                'Downloaded config differs from the local example; contents are never printed.',
          );
        }
      },
    );
  }
}
