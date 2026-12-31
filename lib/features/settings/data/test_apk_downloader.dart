import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'anonfiles_download_page.dart';
import 'public_file_download_url.dart';

class TestApkDownloadException implements Exception {
  const TestApkDownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class TestApkResponse {
  const TestApkResponse(this.status, this.headers, this.body);
  final int status;
  final Map<String, String> headers;
  final Stream<List<int>> body;
}

typedef TestApkRequest = Future<TestApkResponse> Function(Uri uri);

/// No browser, script execution, cookies, login headers, or arbitrary URL input.
/// Each connection is DNS-validated and pinned by the shared public TLS client.
class TestApkDownloader {
  TestApkDownloader({this.request});
  static const maximumBytes = 300 * 1024 * 1024;
  static const maximumPageBytes = 128 * 1024;
  final TestApkRequest? request;
  HttpClient? _client;
  bool _cancelled = false;
  bool _running = false;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<File> download({
    required String code,
    required Directory temporaryDirectory,
    required void Function(int received, int? total) onProgress,
  }) async {
    if (_running) {
      throw const TestApkDownloadException('A download is already running.');
    }
    if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(code.trim())) {
      throw const TestApkDownloadException('Enter a numeric Downloader code.');
    }
    _running = true;
    _cancelled = false;
    File? file;
    IOSink? sink;
    try {
      _client = createPinnedPublicHttpsClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..idleTimeout = const Duration(seconds: 30);
      var uri = Uri.https('aftv.news', '/${code.trim()}');
      final visited = <String>{};
      for (var hop = 0; hop < 9; hop++) {
        _checkCancelled();
        uri = testApkPublicUri(uri.toString());
        if (!visited.add(uri.toString())) {
          throw const TestApkDownloadException(
            'The download link contains a redirect loop.',
          );
        }
        final response = await (request ?? _get)(
          uri,
        ).timeout(const Duration(seconds: 30));
        _checkCancelled();
        if (const [301, 302, 303, 307, 308].contains(response.status)) {
          // Do not download redirect bodies; abandoning cancels their stream.
          await response.body.take(0).drain<void>();
          final location = response.headers['location'];
          if (location == null || location.length > 8192) {
            throw const TestApkDownloadException(
              'The download redirect is invalid.',
            );
          }
          uri = uri.resolve(location);
          continue;
        }
        if (response.status != 200) {
          await response.body.take(0).drain<void>();
          throw const TestApkDownloadException(
            'The code or APK is unavailable. Check sharing permissions and try again.',
          );
        }
        final type = response.headers['content-type']?.toLowerCase() ?? '';
        if (type.contains('text/html')) {
          final page = await _readPage(response.body);
          uri = testApkLandingDestination(uri, page);
          continue;
        }
        final total = int.tryParse(response.headers['content-length'] ?? '');
        if (total != null && (total < 4 || total > maximumBytes)) {
          throw const TestApkDownloadException(
            'The APK exceeds the download size limit.',
          );
        }
        final folder = Directory(
          '${temporaryDirectory.path}${Platform.pathSeparator}updates',
        );
        await folder.create(recursive: true);
        final name = List.generate(
          16,
          (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        file = File('${folder.path}${Platform.pathSeparator}test-$name.apk');
        sink = file.openWrite();
        var received = 0;
        final signature = <int>[];
        await for (final chunk in response.body.timeout(
          const Duration(seconds: 30),
        )) {
          _checkCancelled();
          received += chunk.length;
          if (received > maximumBytes) {
            throw const TestApkDownloadException(
              'The APK exceeds the download size limit.',
            );
          }
          signature.addAll(chunk.take(4 - signature.length));
          if (signature.length == 4 && !_zipSignature(signature)) {
            throw const TestApkDownloadException(
              'This code does not point to an APK. Use a publicly shared APK file.',
            );
          }
          sink.add(chunk);
          onProgress(received, total);
        }
        await sink.flush();
        await sink.close();
        sink = null;
        _checkCancelled();
        if (!_zipSignature(signature) || (total != null && received != total)) {
          throw const TestApkDownloadException(
            'The APK download is incomplete. Try again.',
          );
        }
        return file;
      }
      throw const TestApkDownloadException(
        'The download has too many redirects. Use a direct APK link for the code.',
      );
    } catch (error) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
      if (_cancelled) {
        throw const TestApkDownloadException('Download cancelled.');
      }
      if (error is TestApkDownloadException) rethrow;
      throw const TestApkDownloadException(
        'The APK could not be downloaded securely. Check the code and connection, then retry.',
      );
    } finally {
      _client?.close(force: true);
      _client = null;
      _running = false;
    }
  }

  Future<TestApkResponse> _get(Uri uri) async {
    final request = await _client!.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'TetoTV-TestInstaller/1.0',
    );
    final response = await request.close();
    return TestApkResponse(response.statusCode, {
      for (final key in ['location', 'content-type', 'content-length'])
        if (!(key == 'content-length' &&
            response.compressionState ==
                HttpClientResponseCompressionState.decompressed))
          if (response.headers.value(key) case final String value) key: value,
    }, response);
  }

  Future<String> _readPage(Stream<List<int>> stream) async {
    final bytes = <int>[];
    await for (final chunk in stream.timeout(const Duration(seconds: 30))) {
      _checkCancelled();
      if (bytes.length + chunk.length > maximumPageBytes) {
        throw const TestApkDownloadException(
          'The code opens an unsupported download page. Use a direct APK file.',
        );
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes, allowMalformed: false);
  }

  void _checkCancelled() {
    if (_cancelled) throw const TestApkDownloadException('Download cancelled.');
  }

  static bool _zipSignature(List<int> value) =>
      value.length == 4 &&
      value[0] == 0x50 &&
      value[1] == 0x4b &&
      value[2] == 3 &&
      value[3] == 4;
}

Uri testApkPublicUri(String value) {
  final uri = safePublicHttpsUri(value);
  if (uri == null || uri.port != 443 || value.length > 8192) {
    throw const TestApkDownloadException(
      'Only public HTTPS APK downloads are supported.',
    );
  }
  if (uri.host == 'drive.google.com' &&
      RegExp(r'^/file/d/[A-Za-z0-9_-]{10,200}/view/?$').hasMatch(uri.path)) {
    return Uri.https('drive.usercontent.google.com', '/download', {
      'id': uri.pathSegments[2],
      'export': 'download',
      if (uri.queryParameters['resourcekey'] case final String key)
        'resourcekey': key,
    });
  }
  return publicFileDownloadUrl(uri);
}

/// Accept only the service's marked destination, never an ad or arbitrary JS.
Uri testApkLandingDestination(Uri origin, String html) {
  if (html.length > TestApkDownloader.maximumPageBytes) {
    throw const TestApkDownloadException('The download page is too large.');
  }
  if (origin.host == 'anonfilesnew.com') {
    final download = anonFilesPublicDownloadDestination(origin, html);
    if (download != null) return download;
  }
  if (origin.host == 'go.aftvnews.com' || origin.host == 'aftv.news') {
    final panel = RegExp(
      r'''<div\b[^>]*\bid=["']redirect_message["'][^>]*>([\s\S]*?)</div>''',
      caseSensitive: false,
    ).firstMatch(html)?.group(1);
    final link = panel == null
        ? null
        : RegExp(
            r'''<a\b[^>]*\bhref=["']([^"']+)["']''',
            caseSensitive: false,
          ).firstMatch(panel)?.group(1);
    if (link != null) return testApkPublicUri(_entities(link));
  }
  // Google Drive's public, large-file virus-scan confirmation. Only the marked
  // GET form and its same file ID are accepted; no sign-in or consent browser.
  if (origin.host == 'drive.usercontent.google.com' &&
      origin.path == '/download') {
    final form =
        RegExp(r'''<form\b([^>]*)>([\s\S]*?)</form>''', caseSensitive: false)
            .allMatches(html)
            .where((m) => _attribute(m.group(1)!, 'id') == 'download-form')
            .firstOrNull;
    if (form != null) {
      final action = Uri.tryParse(
        _entities(_attribute(form.group(1)!, 'action') ?? ''),
      );
      final method =
          _attribute(form.group(1)!, 'method')?.toLowerCase() ?? 'get';
      if (action?.scheme == 'https' &&
          action?.host == 'drive.usercontent.google.com' &&
          action?.path == '/download' &&
          action?.port == 443 &&
          action?.userInfo == '' &&
          method == 'get') {
        final fields = <String, String>{};
        for (final input in RegExp(
          r'<input\b([^>]*)>',
          caseSensitive: false,
        ).allMatches(form.group(2)!)) {
          final name = _attribute(input.group(1)!, 'name');
          final value = _attribute(input.group(1)!, 'value');
          // Google's real form includes an unnamed submit control before its
          // hidden fields. It is presentation, never a download parameter.
          if (name == null &&
              _attribute(input.group(1)!, 'type')?.toLowerCase() == 'submit') {
            continue;
          }
          if (!const [
                'id',
                'export',
                'confirm',
                'uuid',
                'resourcekey',
              ].contains(name) ||
              value == null ||
              value.length > 512 ||
              fields.containsKey(name)) {
            throw const TestApkDownloadException(
              'The Drive download confirmation is invalid.',
            );
          }
          fields[name!] = _entities(value);
        }
        if (fields['id'] == origin.queryParameters['id'] &&
            fields['export'] == 'download' &&
            fields['confirm'] != null) {
          return testApkPublicUri(
            action!.replace(queryParameters: fields).toString(),
          );
        }
      }
    }
  }
  throw const TestApkDownloadException(
    'This code opens a website or private file. Use a public APK link; sign-in and browser-only download pages are not supported.',
  );
}

String? _attribute(String tag, String name) => RegExp(
  '\\b$name\\s*=\\s*["\x27]([^"\x27]*)["\x27]',
  caseSensitive: false,
).firstMatch(tag)?.group(1);
String _entities(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&#38;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'");
