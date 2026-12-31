import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'anonfiles_download_page.dart';
import 'public_file_download_url.dart';
import 'settings_backup_service.dart';

class SettingsConfigDownloadException implements Exception {
  const SettingsConfigDownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SettingsConfigResponse {
  const SettingsConfigResponse(this.status, this.headers, this.body);
  final int status;
  final Map<String, String> headers;
  final Stream<List<int>> body;
}

typedef SettingsConfigRequest = Future<SettingsConfigResponse> Function(Uri);

/// Public HTTPS only, pinned DNS, bounded redirects and payloads. No cookies,
/// account headers, browser scripts, automatic imports, or plaintext temp files.
class SettingsConfigDownloader {
  SettingsConfigDownloader({this.request});
  static const maximumBytes = SettingsBackupCodec.maximumEnvelopeBytes;
  static const maximumPageBytes = 128 * 1024;
  final SettingsConfigRequest? request;
  HttpClient? _client;
  Completer<void>? _cancellation;
  bool _running = false;

  void cancel() {
    final cancellation = _cancellation;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
    _client?.close(force: true);
  }

  Future<T> _wait<T>(Future<T> operation) => Future.any([
    operation,
    _cancellation!.future.then<T>(
      (_) => throw const SettingsConfigDownloadException('Download cancelled.'),
    ),
  ]);

  Future<String> download({
    required String code,
    required void Function(int received, int? total) onProgress,
    void Function(Uri uri)? onLink,
  }) async {
    if (_running) {
      throw const SettingsConfigDownloadException(
        'A download is already running.',
      );
    }
    if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(code.trim())) {
      throw const SettingsConfigDownloadException(
        'Enter a numeric Downloader code.',
      );
    }
    _running = true;
    _cancellation = Completer<void>();
    final timer = Timer(const Duration(minutes: 3), cancel);
    try {
      _client = createPinnedPublicHttpsClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..idleTimeout = const Duration(seconds: 30);
      var uri = Uri.https('aftv.news', '/${code.trim()}');
      final visited = <String>{};
      for (var hop = 0; hop < 9; hop++) {
        uri = settingsConfigPublicUri(uri.toString());
        if (!visited.add(uri.toString())) {
          throw const SettingsConfigDownloadException(
            'The download link contains a redirect loop.',
          );
        }
        onLink?.call(uri);
        final response = await _wait(
          (request ?? _get)(uri).timeout(const Duration(seconds: 30)),
        );
        if (const [301, 302, 303, 307, 308].contains(response.status)) {
          await response.body.take(0).drain<void>();
          final location = response.headers['location'];
          if (location == null || location.length > 2048) {
            throw const SettingsConfigDownloadException(
              'The download redirect is invalid.',
            );
          }
          uri = uri.resolve(location);
          continue;
        }
        if (response.status != 200) {
          await response.body.take(0).drain<void>();
          throw const SettingsConfigDownloadException(
            'The config is unavailable or access is blocked. Check the code and file sharing, then retry.',
          );
        }
        final html = (response.headers['content-type'] ?? '')
            .toLowerCase()
            .contains('text/html');
        final total = int.tryParse(response.headers['content-length'] ?? '');
        final limit = html ? maximumPageBytes : maximumBytes;
        if (total != null && (total < 1 || total > limit)) {
          await response.body.take(0).drain<void>();
          throw const SettingsConfigDownloadException(
            'The config download exceeds the size limit.',
          );
        }
        final bytes = BytesBuilder(copy: false);
        final iterator = StreamIterator(response.body);
        try {
          while (await _wait(
            iterator.moveNext().timeout(const Duration(seconds: 30)),
          )) {
            if (bytes.length + iterator.current.length > limit) {
              throw const SettingsConfigDownloadException(
                'The config download exceeds the size limit.',
              );
            }
            bytes.add(iterator.current);
            if (!html) onProgress(bytes.length, total);
          }
        } finally {
          unawaited(iterator.cancel().catchError((Object _) {}));
        }
        if (total != null && bytes.length != total) {
          throw const SettingsConfigDownloadException(
            'The config download is incomplete. Try again.',
          );
        }
        var text = utf8.decode(bytes.takeBytes());
        if (text.startsWith('\uFEFF')) text = text.substring(1);
        if (html || text.trimLeft().startsWith('<')) {
          uri = settingsConfigLandingDestination(uri, text);
          continue;
        }
        final envelope = jsonDecode(text);
        if (envelope is! Map ||
            envelope['format'] != SettingsBackupCodec.format ||
            !const [1, 2].contains(envelope['version'])) {
          throw const FormatException();
        }
        // Full schema / executable-bundle checks run before a plain file reaches
        // review. Protected backups are checked again by the password decoder.
        if (SettingsBackupCodec.isUnprotected(text)) {
          SettingsBackupCodec.decodeLocal(text);
        }
        return text;
      }
      throw const SettingsConfigDownloadException(
        'The config link has too many redirects. Use a direct JSON file link.',
      );
    } catch (error) {
      if (error is SettingsConfigDownloadException) rethrow;
      if (error is SettingsBackupException) rethrow;
      if (error is FormatException) {
        throw const SettingsConfigDownloadException(
          'This code does not point to a valid TetoTV settings file.',
        );
      }
      throw const SettingsConfigDownloadException(
        'The config could not be downloaded securely. Check the code and connection, then retry.',
      );
    } finally {
      timer.cancel();
      _client?.close(force: true);
      _client = null;
      _running = false;
    }
  }

  Future<SettingsConfigResponse> _get(Uri uri) async {
    final request = await _client!.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'TetoTV-SettingsImport/1.0',
    );
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/json, text/html;q=0.5',
    );
    final response = await request.close();
    return SettingsConfigResponse(response.statusCode, {
      for (final key in ['location', 'content-type', 'content-length'])
        if (!(key == 'content-length' &&
            response.compressionState ==
                HttpClientResponseCompressionState.decompressed))
          if (response.headers.value(key) case final String value) key: value,
    }, response);
  }
}

Uri settingsConfigPublicUri(String value) {
  final uri = safePublicHttpsUri(value);
  if (uri == null || uri.port != 443) {
    throw const SettingsConfigDownloadException(
      'Only public HTTPS config downloads are supported.',
    );
  }
  return publicFileDownloadUrl(uri);
}

Uri settingsConfigLandingDestination(Uri origin, String html) {
  if (origin.host == 'anonfilesnew.com' &&
      html.length <= SettingsConfigDownloader.maximumPageBytes) {
    final download = anonFilesPublicDownloadDestination(origin, html);
    if (download != null) return download;
  }
  if (html.length <= SettingsConfigDownloader.maximumPageBytes &&
      const ['aftv.news', 'go.aftvnews.com'].contains(origin.host)) {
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
    if (link != null) {
      return settingsConfigPublicUri(
        link.replaceAll('&amp;', '&').replaceAll('&#38;', '&'),
      );
    }
  }
  throw const SettingsConfigDownloadException(
    'This code opens a website, not a settings file. Create a Downloader code for a direct public JSON download. Sign-in, ads and browser-only pages are not supported.',
  );
}
