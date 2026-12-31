import 'dart:convert';
import 'dart:io';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/data/windows_update_release_source.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final version in [
    '0.1',
    '0.2',
    '0.10',
    '1.0',
    '1.2',
    '1.3',
    '1.4',
    '1.10',
  ]) {
    test(
      'Public Windows accepts short release $version with a modern build code',
      () async {
        const repository = 'LindersOSX/TetoTV-Public';
        final assets = _Assets(
          version: version,
          build: 410089,
          repository: repository,
        );
        final result = await _source(
          assets,
          channel: AppUpdateChannel.public,
          repository: repository,
        ).latest(deviceAbis: []);
        expect(result.version, version);
        expect(
          installedAppUpdateChannel('$version+410089'),
          AppUpdateChannel.public,
        );
      },
    );
  }
  test(
    'Public Windows discovers installer-only pre-launch tests and ignores 0.0.1',
    () async {
      const repository = 'LindersOSX/TetoTV-Public';
      final prelaunch = _Assets(
        version: '0.1',
        build: 410091,
        repository: repository,
        broken: 'no_manifest',
      );
      final invalid = _Assets(
        version: '0.0.1',
        build: 410092,
        repository: repository,
      );
      final release = await _source(
        _Feed([invalid.release, prelaunch.release], [invalid, prelaunch]),
        channel: AppUpdateChannel.public,
        repository: repository,
      ).latest(deviceAbis: []);
      expect(release.version, '0.1');
      expect(release.androidVersionCode, 410091);
      expect(
        release.asset.publicUrl,
        contains('/TetoTV-Public/releases/download/v0.1/'),
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.91+410091',
          releaseVersion: release.version,
          releaseVersionCode: release.androidVersionCode,
          channel: AppUpdateChannel.public,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '0.1+410091',
          releaseVersion: '1.0.91',
          releaseVersionCode: 410091,
          channel: AppUpdateChannel.beta,
        ),
        isTrue,
      );
    },
  );
  test(
    'Public 1.x Windows feed uses only the Public repository and exact matching manifest',
    () async {
      const publicRepo = 'LindersOSX/TetoTV-Public';
      final public = _Assets(
        version: '1.89',
        build: 410089,
        repository: publicRepo,
      );
      final feed = _Feed([public.release], [public]);
      final release = await _source(
        feed,
        channel: AppUpdateChannel.public,
        repository: publicRepo,
      ).latest(deviceAbis: []);
      expect(release.version, '1.89');
      expect(release.androidVersionCode, 410089);
      expect(
        release.asset.publicUrl,
        contains('/TetoTV-Public/releases/download/v1.89/'),
      );
      expect(feed.requests.first.path, '/repos/$publicRepo/releases');
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.88+410088',
          releaseVersion: release.version,
          releaseVersionCode: release.androidVersionCode,
          channel: AppUpdateChannel.public,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.90+410090',
          releaseVersion: release.version,
          releaseVersionCode: release.androidVersionCode,
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.89+410089',
          releaseVersion: '1.0.90',
          releaseVersionCode: 410090,
          channel: AppUpdateChannel.beta,
        ),
        isTrue,
      );
      final wrongRepo = _Assets(version: '1.89', build: 410089);
      await expectLater(
        _source(
          wrongRepo,
          channel: AppUpdateChannel.public,
          repository: publicRepo,
        ).latest(deviceAbis: []),
        throwsFormatException,
      );
      await expectLater(
        _source(_Feed([public.release], [public])).latest(deviceAbis: []),
        throwsA(isA<StateError>()),
      );
    },
  );
  test(
    'Windows release uses exact manifest + installer, never Android APK',
    () async {
      final adapter = _Assets();
      final source = _source(adapter);
      final release = await source.latest(deviceAbis: []);
      expect(release.androidVersionCode, 410085);
      expect(release.asset.name, adapter.name);
      expect(
        release.asset.sha256Digest,
        sha256.convert(adapter.installer).toString(),
      );
      expect(adapter.requests.any((uri) => uri.path.endsWith('.apk')), isFalse);
      expect(adapter.requests.first.path, endsWith('/releases'));
      expect(adapter.requests.first.queryParameters, {
        'per_page': '20',
        'page': '1',
      });
    },
  );
  test(
    'Windows discovers an installer without downloading a JSON file',
    () async {
      final adapter = _Assets(broken: 'no_manifest');
      final release = await _source(adapter).latest(deviceAbis: []);
      expect(release.androidVersionCode, adapter.build);
      expect(release.asset.name, adapter.name);
      expect(release.asset.size, adapter.installer.length);
      expect(
        release.asset.sha256Digest,
        sha256.convert(adapter.installer).toString(),
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.host, 'api.github.com');
    },
  );
  test(
    'Public installer-only releases keep their own repository and numbering',
    () async {
      const repository = 'LindersOSX/TetoTV-Public';
      final adapter = _Assets(
        broken: 'no_manifest',
        version: '1.2',
        build: 410090,
        repository: repository,
      );
      final result = await _source(
        adapter,
        repository: repository,
        channel: AppUpdateChannel.public,
      ).latest(deviceAbis: []);
      expect(result.version, '1.2');
      expect(result.androidVersionCode, 410090);
      expect(
        result.asset.publicUrl,
        contains('/TetoTV-Public/releases/download/v1.2/'),
      );
    },
  );
  test(
    'mixed direct and legacy releases rank by build, not display name',
    () async {
      final legacy = _Assets(version: '1.0.99', build: 410085);
      final direct = _Assets(
        version: '1.0.89',
        build: 410089,
        broken: 'no_manifest',
      );
      final feed = _Feed([legacy.release, direct.release], [legacy, direct]);
      final result = await _source(feed).latest(deviceAbis: []);
      expect(result.androidVersionCode, 410089);
      expect(result.tagName, 'v1.0.89');
      expect(
        feed.requests.where((uri) => uri.path.endsWith('.json')),
        hasLength(1),
      );
    },
  );
  test(
    'an invalid direct candidate cannot silently fall back to an older legacy release',
    () async {
      final legacy = _Assets(version: '1.0.88', build: 410088);
      final direct = _Assets(
        version: '1.0.89',
        build: 410089,
        broken: 'no_manifest',
      );
      for (final change in <Map<String, Object?>>[
        {'digest': null},
        {'digest': 'sha256:bad'},
        {'size': 0},
        {'size': maxPublicReleaseAssetBytes + 1},
        {'size': '1048576'},
        {'state': 'starter'},
        {'state': null},
        {'browser_download_url': 'https://example.com/${direct.name}'},
        {'browser_download_url': '${direct.url(direct.name)}?token=private'},
        {
          'browser_download_url': direct
              .url(direct.name)
              .replaceFirst('/v1.0.89/', '/v1.0.88/'),
        },
      ]) {
        final candidate = direct.release;
        (candidate['assets']! as List)[0] = {
          ...direct.asset(direct.name, direct.installer),
          ...change,
        };
        await expectLater(
          _source(
            _Feed([legacy.release, candidate], [legacy, direct]),
          ).latest(deviceAbis: []),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'direct installer names bind version build platform and unambiguous identity',
    () async {
      final adapter = _Assets(broken: 'no_manifest');
      for (final name in [
        adapter.name.replaceFirst('1.0.85', '1.0.86'),
        adapter.name.replaceFirst('build410085', 'build0'),
        adapter.name.replaceFirst('build410085', 'build0410085'),
        adapter.name.replaceFirst('build410085', 'build1000000000'),
        adapter.name.replaceFirst('-test-', '-Test-'),
        '../${adapter.name}',
      ]) {
        final release = adapter.release;
        (release['assets']! as List)[0] = adapter.asset(
          name,
          adapter.installer,
        );
        await expectLater(
          _source(_Feed([release], [adapter])).latest(deviceAbis: []),
          throwsA(anyOf(isA<FormatException>(), isA<StateError>())),
        );
      }
      for (final name in [
        adapter.name,
        adapter.name.replaceFirst('-test-', '-release-'),
      ]) {
        final release = adapter.release;
        (release['assets']! as List).add(
          adapter.asset(name, adapter.installer),
        );
        await expectLater(
          _source(_Feed([release], [adapter])).latest(deviceAbis: []),
          throwsFormatException,
        );
      }
      final other = _Assets(
        version: '1.0.86',
        build: adapter.build,
        broken: 'no_manifest',
      );
      await expectLater(
        _source(
          _Feed([adapter.release, other.release], [adapter, other]),
        ).latest(deviceAbis: []),
        throwsFormatException,
      );
    },
  );
  test(
    'portable archives APKs and arbitrary installers never qualify by themselves',
    () async {
      final adapter = _Assets();
      for (final name in [
        'TetoTV-v1.0.85-windows-x64-release.zip',
        'TetoTV-v1.0.85-universal.apk',
        'setup.exe',
        'OtherProduct-windows-x64-setup.exe',
        adapter.name.replaceFirst('x64', 'arm64'),
      ]) {
        final entry = {
          ...adapter.release,
          'assets': [adapter.asset(name, adapter.installer)],
        };
        await expectLater(
          _source(_Feed([entry], [adapter])).latest(deviceAbis: []),
          throwsA(isA<StateError>()),
        );
      }
    },
  );
  test('legacy metadata remains mandatory to verify when advertised', () async {
    final adapter = _Assets();
    for (final change in <Map<String, Object?>>[
      {'state': 'starter'},
      {'digest': null},
      {'size': 8193},
    ]) {
      final entry = adapter.release;
      (entry['assets']! as List)[0] = {
        ...adapter.asset(adapter.manifestName, adapter.manifestBytes),
        ...change,
      };
      await expectLater(
        _source(_Feed([entry], [adapter])).latest(deviceAbis: []),
        throwsFormatException,
      );
    }
  });
  test(
    'Windows ignores Android bridge Latest and ranks verified builds',
    () async {
      final lower = _Assets(version: '1.0.99', build: 410083);
      final newest = _Assets(version: '1.0.84', build: 410084);
      final feed = _Feed(
        [
          {
            'tag_name': 'v2.0.80',
            'draft': false,
            'prerelease': false,
            'assets': [
              {'name': 'TetoTV-v2.0.80-universal.apk'},
            ],
          },
          lower.release,
          newest.release,
        ],
        [lower, newest],
      );
      final release = await _source(feed).latest(deviceAbis: []);
      expect(release.tagName, 'v1.0.84');
      expect(release.androidVersionCode, 410084);
      expect(feed.requests.any((uri) => uri.path.endsWith('/latest')), isFalse);
      expect(feed.requests.any((uri) => uri.path.contains('v2.0.80')), isFalse);
      expect(feed.requests.any((uri) => uri.path.endsWith('.exe')), isFalse);
      expect(feed.requests.any((uri) => uri.path.endsWith('.apk')), isFalse);
    },
  );
  test('Windows filters drafts, prereleases and unrelated assets', () async {
    final stable = _Assets(version: '1.0.1', build: 410001);
    final preview = _Assets(version: '1.0.2', build: 410002);
    final draft = _Assets(version: '1.0.3', build: 410003);
    final feed = _Feed(
      [
        {...draft.release, 'draft': true},
        {...preview.release, 'prerelease': true},
        {...draft.release, 'tag_name': 'not-a-version'},
        {
          ...draft.release,
          'assets': [
            {'name': 'other-windows-update.json'},
          ],
        },
        stable.release,
      ],
      [stable, preview, draft],
    );
    final release = await _source(
      feed,
      channel: AppUpdateChannel.public,
    ).latest(deviceAbis: []);
    expect(release.androidVersionCode, 410001);
    expect(feed.requests.where((uri) => uri.host == 'github.com').length, 1);
    final betaPreview = _Assets();
    expect(
      (await _source(
        _Feed(
          [
            {...betaPreview.release, 'prerelease': true},
          ],
          [betaPreview],
        ),
      ).latest(deviceAbis: [])).androidVersionCode,
      410085,
    );
  });
  test(
    'Windows fails closed for corrupt candidates and ambiguous builds',
    () async {
      final good = _Assets(version: '1.0.84', build: 410084);
      final corrupt = _Assets(broken: 'manifest_digest');
      await expectLater(
        _source(
          _Feed([good.release, corrupt.release], [good, corrupt]),
        ).latest(deviceAbis: []),
        throwsFormatException,
      );
      final duplicate = _Assets(version: '1.0.86', build: 410084);
      await expectLater(
        _source(
          _Feed([good.release, duplicate.release], [good, duplicate]),
        ).latest(deviceAbis: []),
        throwsFormatException,
      );
      for (final entries in <Object?>[{}, List.filled(21, good.release)]) {
        await expectLater(
          _source(_Feed(entries, [good])).latest(deviceAbis: []),
          throwsFormatException,
        );
      }
      await expectLater(
        _source(_Feed([], [])).latest(deviceAbis: []),
        throwsA(isA<StateError>()),
      );
    },
  );
  test(
    'Windows feed rejects missing/duplicate assets and digest mismatches',
    () async {
      for (final broken in [
        'duplicate',
        'manifest_digest',
        'installer_digest',
        'wrong_build',
        'windows_url',
      ]) {
        await expectLater(
          _source(_Assets(broken: broken)).latest(deviceAbis: []),
          throwsA(anyOf(isA<StateError>(), isA<FormatException>())),
        );
      }
    },
  );
  test(
    'Downloaded installer is bounded, verified, and never executed by download',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-update-test-',
      );
      try {
        for (final broken in [
          '',
          'no_manifest',
          'too_long',
          'corrupt_pe',
          'corrupt_data',
          'redirect_evil',
        ]) {
          final adapter = _Assets(broken: broken);
          final source = _source(adapter);
          final release = await source.latest(deviceAbis: []);
          final destination = '${directory.path}/${adapter.name}';
          final operation = source.download(
            release: release,
            destination: destination,
            onProgress: (_, _) {},
          );
          if (broken.isEmpty || broken == 'no_manifest') {
            await operation;
            expect(await File(destination).length(), adapter.installer.length);
            await File(destination).delete();
          } else {
            await expectLater(operation, throwsFormatException);
            expect(await File(destination).exists(), isFalse);
          }
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'Windows update integrates with shared updater without invoking Android installer',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      FlutterSecureStorage.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-win-update-controller-',
      );
      var apkCalls = 0;
      final source = _source(_Assets(broken: 'no_manifest'));
      final controller = AppUpdateController(
        const FlutterSecureStorage(),
        source,
        () async => '1.0.84+410084',
        () async => [],
        () async => directory,
        (_) async {
          apkCalls++;
          return 'not-allowed';
        },
        betaReleaseSource: source,
      );
      try {
        await controller.checkForUpdates(
          downloadAvailable: true,
          launchInstaller: true,
        );
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(controller.state.message, contains('unsigned'));
        expect(apkCalls, 0);
      } finally {
        controller.dispose();
        debugDefaultTargetPlatformOverride = null;
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'Manifest rejects unknown fields, alternate architectures and arbitrary executables',
    () {
      final manifest = _Assets().manifest;
      for (final change in [
        {'platform': 'android'},
        {'architecture': 'arm64'},
        {'installer': 'evil.exe'},
        {'installer': '../TetoTV-setup.exe'},
        {'sha256': 'bad'},
        {'build': -1},
        {'token': 'private'},
      ]) {
        expect(
          () => WindowsUpdateManifest.parse({
            ...manifest,
            ...change,
          }, expectedVersion: '1.0.85'),
          throwsFormatException,
        );
      }
      for (final url in [
        'http://github.com/o/r/releases/download/v1.0.85/a.exe',
        'https://evil.test/o/r/releases/download/v1.0.85/a.exe',
        'https://github.com/o/r/releases/download/v1.0.85/a.exe?token=secret',
      ]) {
        expect(
          () => windowsReleaseAssetUri(
            repository: 'o/r',
            tag: 'v1.0.85',
            name: 'a.exe',
            url: url,
          ),
          throwsFormatException,
        );
      }
      expect(
        () => windowsUpdateRedirect(
          'http://release-assets.githubusercontent.com/file',
        ),
        throwsFormatException,
      );
      expect(
        windowsUpdateRedirect(
          'https://release-assets.githubusercontent.com/file?sig=public-capability',
        ).host,
        'release-assets.githubusercontent.com',
      );
    },
  );
}

WindowsUpdateReleaseSource _source(
  HttpClientAdapter adapter, {
  AppUpdateChannel channel = AppUpdateChannel.beta,
  String repository = 'LindersOSX/TetoTV-Beta',
}) => WindowsUpdateReleaseSource(
  Dio()..httpClientAdapter = adapter,
  repository: repository,
  channel: channel,
);

class _Assets implements HttpClientAdapter {
  _Assets({
    this.broken = '',
    this.version = '1.0.85',
    this.build = 410085,
    this.repository = 'LindersOSX/TetoTV-Beta',
  });
  final String repository;
  final String broken;
  final String version;
  final int build;
  String get name => 'TetoTV-v$version-build$build-windows-x64-test-setup.exe';
  String get manifestName => 'TetoTV-v$version-windows-x64-update.json';
  List<int> get manifestBytes => utf8.encode(jsonEncode(manifest));
  final requests = <Uri>[];
  Uint8List get installer {
    final bytes = Uint8List(1024 * 1024);
    bytes[0] = 0x4d;
    bytes[1] = 0x5a;
    ByteData.sublistView(bytes).setUint32(0x3c, 128, Endian.little);
    bytes[128] = broken == 'corrupt_pe' ? 0 : 0x50;
    bytes[129] = 0x45;
    ByteData.sublistView(bytes).setUint16(132, 0x014c, Endian.little);
    return bytes;
  }

  Map<String, Object?> get manifest => {
    'schema': 1,
    'product': 'TetoTV',
    'platform': 'windows',
    'architecture': 'x64',
    'version': version,
    'build': broken == 'wrong_build' ? build + 1 : build,
    'installer': name,
    'size': installer.length,
    'sha256': sha256.convert(installer).toString(),
    'signed': false,
  };
  String url(String name) =>
      'https://github.com/$repository/releases/download/v$version/$name';
  Map<String, Object?> asset(String name, List<int> bytes) => {
    'name': name,
    'state': 'uploaded',
    'size': bytes.length,
    'browser_download_url': broken == 'windows_url'
        ? 'https://evil.test/$name'
        : url(name),
    'digest': 'sha256:${sha256.convert(bytes)}',
  };
  Map<String, Object?> get release {
    final manifestAsset = asset(manifestName, manifestBytes);
    final exeAsset = asset(name, installer);
    if (broken == 'manifest_digest') {
      manifestAsset['digest'] = 'sha256:${'0' * 64}';
    }
    if (broken == 'installer_digest') {
      exeAsset['digest'] = 'sha256:${'0' * 64}';
    }
    return {
      'tag_name': 'v$version',
      'draft': false,
      'prerelease': false,
      'body': '',
      'assets': [
        if (broken != 'no_manifest') manifestAsset,
        if (broken == 'duplicate') manifestAsset,
        exeAsset,
        {'name': 'TetoTV-v$version-universal.apk', 'size': 5000000},
      ],
    };
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    if (options.uri.host == 'api.github.com') {
      return ResponseBody.fromString(
        jsonEncode([release]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.uri.path.endsWith('.json')) {
      return ResponseBody.fromBytes(manifestBytes, 200);
    }
    if (broken == 'redirect_evil') {
      return ResponseBody.fromBytes(
        [],
        302,
        headers: {
          'location': ['https://evil.test/installer.exe'],
        },
      );
    }
    final bytes = [...installer, if (broken == 'too_long') 1];
    if (broken == 'corrupt_data') bytes[1000] = 123;
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

class _Feed implements HttpClientAdapter {
  _Feed(this.entries, this.assets);
  final Object? entries;
  final List<_Assets> assets;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    if (options.uri.host == 'api.github.com') {
      expect(options.uri.path, endsWith('/releases'));
      return ResponseBody.fromString(
        jsonEncode(entries),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    final matching = assets.where(
      (asset) => options.uri.path.contains('/v${asset.version}/'),
    );
    expect(matching.length, 1);
    return matching.single.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}
