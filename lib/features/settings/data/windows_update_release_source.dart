import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// Windows updates use GitHub's installer identity, byte size and digest.
/// Optional legacy manifests remain supported and must agree if advertised.
/// An APK, portable ZIP or arbitrary host can never become an update candidate.
class WindowsUpdateReleaseSource implements AppReleaseSource {
  WindowsUpdateReleaseSource(
    this.dio, {
    required this.repository,
    required this.channel,
  });
  final Dio dio;
  final String repository;
  final AppUpdateChannel channel;

  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async {
    final response = await dio.get<Object?>(
      'https://api.github.com/repos/$repository/releases'
      '?per_page=$maxUpdateReleaseHistory&page=1',
      options: Options(
        followRedirects: false,
        maxRedirects: 0,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ),
    );
    final entries = response.data;
    if (entries is! List || entries.length > maxUpdateReleaseHistory) {
      throw const FormatException('Invalid Windows release list.');
    }
    AppReleaseInfo? newest;
    for (final entry in entries) {
      // GitHub Latest may intentionally remain an Android migration bridge.
      // Accept installer-only releases as well as legacy JSON releases. Never
      // infer Windows support from notes or consider APKs/portable archives.
      if (entry is! Map ||
          entry['draft'] != false ||
          (entry['prerelease'] == true && channel != AppUpdateChannel.beta)) {
        continue;
      }
      final tag = entry['tag_name'];
      if (tag is! String || !RegExp(r'^v\d+\.\d+(?:\.\d+)?$').hasMatch(tag)) {
        continue;
      }
      if (!channel.acceptsReleaseVersion(tag.substring(1))) continue;
      final assets = entry['assets'];
      if (assets is! List ||
          !assets.whereType<Map>().any(
            (asset) =>
                asset['name'] == 'TetoTV-$tag-windows-x64-update.json' ||
                _advertisesWindowsInstaller(asset['name']),
          )) {
        continue;
      }
      // An advertised but invalid Windows package fails closed, rather than
      // silently offering an older installer after an integrity failure.
      final release = await _parseRelease(entry);
      final build = release.androidVersionCode!;
      if (newest == null || build > newest.androidVersionCode!) {
        newest = release;
      } else if (build == newest.androidVersionCode!) {
        throw const FormatException('The Windows update build is ambiguous.');
      }
    }
    if (newest == null) {
      throw StateError(
        'No compatible Windows update is published in the recent releases yet.',
      );
    }
    return newest;
  }

  @override
  Future<List<AppReleaseInfo>> history({
    required List<String> deviceAbis,
  }) async {
    // Test builds deliberately do not offer old unsigned installers. Reuse
    // the newest verified Windows release; no downgrade or alternate-feed path.
    return [await latest(deviceAbis: deviceAbis)];
  }

  Future<AppReleaseInfo> _parseRelease(Object? raw) async {
    if (raw is! Map ||
        raw['draft'] != false ||
        (raw['prerelease'] == true && channel != AppUpdateChannel.beta)) {
      throw const FormatException('The Windows release is not complete.');
    }
    final tag = raw['tag_name'];
    if (tag is! String || !RegExp(r'^v\d+\.\d+(?:\.\d+)?$').hasMatch(tag)) {
      throw const FormatException('The Windows release tag is invalid.');
    }
    final version = tag.substring(1);
    final assets = raw['assets'];
    if (assets is! List || assets.length > 80) {
      throw const FormatException('Invalid Windows release assets.');
    }
    final manifests = assets
        .whereType<Map>()
        .where(
          (asset) => asset['name'] == 'TetoTV-$tag-windows-x64-update.json',
        )
        .toList();
    final installers = assets
        .whereType<Map>()
        .where((asset) => _advertisesWindowsInstaller(asset['name']))
        .toList();
    if (installers.length != 1) {
      throw const FormatException(
        'The Windows installer asset is ambiguous or missing.',
      );
    }
    final installer = installers.single;
    final identity = _windowsInstallerIdentity(installer['name'], version);
    final size = installer['size'];
    final digest = windowsGitHubDigest(installer['digest']);
    if (identity == null ||
        installer['state'] != 'uploaded' ||
        size is! int ||
        size < 1024 * 1024 ||
        size > maxPublicReleaseAssetBytes ||
        digest == null) {
      throw const FormatException(
        'The Windows installer has no trustworthy identity/size/digest.',
      );
    }
    final url = windowsReleaseAssetUri(
      repository: repository,
      tag: tag,
      name: identity.name,
      url: installer['browser_download_url'],
    );
    if (!channel.acceptsReleaseVersion(
      version,
      androidVersionCode: identity.build,
    )) {
      throw const FormatException(
        'The Windows release belongs to another update channel.',
      );
    }
    // The JSON is optional, not an alternate trust source. When present,
    // authenticate it and cross-check every identity field. A corrupt or
    // conflicting legacy file must not silently fall back to the EXE path.
    if (manifests.isNotEmpty) {
      if (manifests.length != 1) {
        throw const FormatException(
          'The Windows update manifest is ambiguous.',
        );
      }
      final manifestAsset = manifests.single;
      final manifestSize = manifestAsset['size'];
      final manifestDigest = windowsGitHubDigest(manifestAsset['digest']);
      if (manifestAsset['state'] != 'uploaded' ||
          manifestSize is! int ||
          manifestSize < 100 ||
          manifestSize > 8192 ||
          manifestDigest == null) {
        throw const FormatException(
          'The Windows manifest has no trustworthy size/digest.',
        );
      }
      final manifestUrl = windowsReleaseAssetUri(
        repository: repository,
        tag: tag,
        name: manifestAsset['name'],
        url: manifestAsset['browser_download_url'],
      );
      final bytes = await _bytes(manifestUrl, manifestSize);
      if (sha256.convert(bytes).toString() != manifestDigest) {
        throw const FormatException(
          'The Windows manifest failed its integrity check.',
        );
      }
      final manifest = WindowsUpdateManifest.parse(
        jsonDecode(utf8.decode(bytes)),
        expectedVersion: version,
      );
      if (manifest.installer != identity.name ||
          manifest.build != identity.build ||
          manifest.size != size ||
          manifest.sha256 != digest) {
        throw const FormatException(
          'Windows installer metadata does not match its manifest.',
        );
      }
    }
    return AppReleaseInfo(
      tagName: tag,
      version: version,
      name: 'TetoTV $version for Windows',
      asset: AppReleaseAsset(
        name: identity.name,
        apiUrl: '',
        publicUrl: url.toString(),
        size: size,
        sha256Digest: digest,
      ),
      androidVersionCode: identity.build,
      notes: raw['body'] is String
          ? (raw['body'] as String).substring(
              0,
              (raw['body'] as String).length.clamp(0, 30000),
            )
          : '',
      releasedAtUtc: DateTime.tryParse(raw['published_at']?.toString() ?? ''),
    );
  }

  Future<ResponseBody> _body(Uri original) async {
    var uri = original;
    for (var count = 0; count <= 3; count++) {
      final response = await dio.get<ResponseBody>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          maxRedirects: 0,
          receiveTimeout: const Duration(minutes: 10),
          headers: const {'Accept': 'application/octet-stream'},
          validateStatus: (status) =>
              status == 200 || const {301, 302, 303, 307, 308}.contains(status),
        ),
      );
      final body = response.data;
      if (body == null) {
        throw const FormatException('Empty Windows update response.');
      }
      if (response.statusCode == 200) return body;
      // Cancel rather than draining an unbounded redirect/error body.
      await body.stream.listen((_) {}).cancel();
      uri = windowsUpdateRedirect(response.headers.value('location'));
    }
    throw const FormatException('Too many Windows update redirects.');
  }

  Future<Uint8List> _bytes(Uri uri, int expected) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in (await _body(uri)).stream) {
      if (builder.length + chunk.length > expected) {
        throw const FormatException(
          'The Windows update exceeded its advertised size.',
        );
      }
      builder.add(chunk);
    }
    if (builder.length != expected) {
      throw const FormatException('The Windows update was incomplete.');
    }
    return builder.takeBytes();
  }

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) async {
    final uri = windowsReleaseAssetUri(
      repository: repository,
      tag: release.tagName,
      name: release.asset.name,
      url: release.asset.publicUrl,
    );
    final size = release.asset.size;
    if (size < 1024 * 1024 ||
        size > maxPublicReleaseAssetBytes ||
        release.asset.sha256Digest == null) {
      throw const FormatException('Invalid Windows installer bounds.');
    }
    final file = File(destination);
    final type = await FileSystemEntity.type(destination, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw const FormatException('The Windows update cache is redirected.');
    }
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in (await _body(uri)).stream) {
        received += chunk.length;
        if (received > size) {
          throw const FormatException(
            'The Windows update exceeded its advertised size.',
          );
        }
        sink.add(chunk);
        // Backpressure prevents a fast connection from buffering the entire EXE.
        await sink.flush();
        onProgress(received, size);
      }
      await sink.close();
      if (received != size) {
        throw const FormatException('The Windows update was incomplete.');
      }
      await verifyWindowsInstaller(file, release.asset);
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }
}

bool _advertisesWindowsInstaller(Object? name) =>
    name is String &&
    name.startsWith('TetoTV-v') &&
    name.contains('-windows-x64-') &&
    name.endsWith('-setup.exe');

({String name, int build})? _windowsInstallerIdentity(
  Object? name,
  String version,
) {
  if (name is! String || name.length > 180) return null;
  final match = RegExp(
    '^TetoTV-v${RegExp.escape(version)}-build([1-9][0-9]{0,8})-windows-x64-[a-z0-9-]{1,48}-setup\\.exe\$',
  ).firstMatch(name);
  if (match == null) return null;
  return (name: name, build: int.parse(match.group(1)!));
}

class WindowsUpdateManifest {
  const WindowsUpdateManifest(
    this.version,
    this.build,
    this.installer,
    this.size,
    this.sha256,
  );
  final String version, installer, sha256;
  final int build, size;
  static WindowsUpdateManifest parse(
    Object? raw, {
    required String expectedVersion,
  }) {
    const keys = {
      'schema',
      'product',
      'platform',
      'architecture',
      'version',
      'build',
      'installer',
      'size',
      'sha256',
      'signed',
    };
    if (raw is! Map ||
        raw.keys.any((key) => !keys.contains(key)) ||
        raw.length != keys.length ||
        raw['schema'] != 1 ||
        raw['product'] != 'TetoTV' ||
        raw['platform'] != 'windows' ||
        raw['architecture'] != 'x64' ||
        raw['version'] != expectedVersion ||
        raw['build'] is! int ||
        (raw['build'] as int) < 1 ||
        (raw['build'] as int) > 999999999 ||
        raw['size'] is! int ||
        (raw['size'] as int) < 1024 * 1024 ||
        (raw['size'] as int) > maxPublicReleaseAssetBytes ||
        raw['signed'] is! bool ||
        raw['sha256'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['sha256'] as String) ||
        _windowsInstallerIdentity(raw['installer'], expectedVersion)?.build !=
            raw['build']) {
      throw const FormatException('The Windows update manifest is invalid.');
    }
    return WindowsUpdateManifest(
      expectedVersion,
      raw['build'] as int,
      raw['installer'] as String,
      raw['size'] as int,
      raw['sha256'] as String,
    );
  }
}

String? windowsGitHubDigest(Object? digest) =>
    digest is String && RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)
    ? digest.substring(7)
    : null;

Uri windowsReleaseAssetUri({
  required String repository,
  required String tag,
  required Object? name,
  required Object? url,
}) {
  if (!RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$').hasMatch(repository) ||
      !RegExp(r'^v\d+\.\d+(?:\.\d+)?$').hasMatch(tag) ||
      name is! String ||
      name.length > 180 ||
      !RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(name)) {
    throw const FormatException('Invalid Windows release identity.');
  }
  final uri = url is String ? Uri.tryParse(url) : null;
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'github.com' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.path != '/$repository/releases/download/$tag/$name') {
    throw const FormatException('Untrusted Windows release URL.');
  }
  return uri;
}

Uri windowsUpdateRedirect(String? value) {
  final uri = value == null ? null : Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      !const {
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
      }.contains(uri.host)) {
    throw const FormatException('Untrusted Windows update redirect.');
  }
  return uri;
}

Future<void> verifyWindowsInstaller(File file, AppReleaseAsset asset) async {
  if (!file.path.toLowerCase().endsWith('-setup.exe') ||
      asset.sha256Digest == null ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(asset.sha256Digest!) ||
      await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file ||
      await file.length() != asset.size ||
      (await sha256.bind(file.openRead()).first).toString() !=
          asset.sha256Digest) {
    throw const FormatException(
      'The Windows installer failed its integrity check.',
    );
  }
  final handle = await file.open();
  try {
    final header = await handle.read(64);
    if (header.length != 64 || header[0] != 0x4d || header[1] != 0x5a) {
      throw const FormatException(
        'The Windows installer is not an executable.',
      );
    }
    final offset = ByteData.sublistView(header).getUint32(0x3c, Endian.little);
    if (offset < 64 || offset > asset.size - 6) {
      throw const FormatException('Invalid Windows executable header.');
    }
    await handle.setPosition(offset);
    final pe = await handle.read(6);
    if (pe.length != 6 ||
        pe[0] != 0x50 ||
        pe[1] != 0x45 ||
        pe[2] != 0 ||
        pe[3] != 0 ||
        !const {
          0x014c,
          0x8664,
        }.contains(ByteData.sublistView(pe).getUint16(4, Endian.little))) {
      throw const FormatException('Invalid Windows installer architecture.');
    }
    // NSIS uses an x86 setup stub for an x64 payload. The canonical installer
    // identity binds the architecture; packaging validates each native file.
  } finally {
    await handle.close();
  }
}
