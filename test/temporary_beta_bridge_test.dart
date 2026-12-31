import 'dart:io';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const storage = FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => FlutterSecureStorage.setMockInitialValues({}));

  test('bridge identity is exact; notices explain both sides of the reset', () {
    expect(isTemporaryBetaBridgeBuild('2.0.80+410060'), isTrue);
    for (final version in [
      '2.0.80',
      '2.0.80+410059',
      '2.0.79+410060',
      '1.0.81+410061',
    ]) {
      expect(isTemporaryBetaBridgeBuild(version), isFalse, reason: version);
    }
    expect(
      appVersionNumberingNotice('2.0.80+410060'),
      contains('compatibility update'),
    );
    expect(appVersionNumberingNotice('2.0.80+410060'), contains('approve'));
    expect(
      appVersionNumberingNotice('1.0.81+410061'),
      contains('not an older release'),
    );
    expect(appVersionNumberingNotice('1.0.81+410001'), isNull);
    expect(firstRenumberedBetaVersionCode, 410057);
  });

  for (final target in [
    (name: '1.0.81', code: 410061),
    (name: '1.0.83', code: 410063),
    (name: '1.0.83-r2', code: 410065),
  ]) {
    test(
      'retained bridge finds ${target.name}; late adopters skip intermediates',
      () async {
        final bridge = _metadata('2.0.80', 410060);
        final targetMetadata = _metadata(target.name, target.code);
        var requests = 0;
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requests++;
                if (!options.path.endsWith('/latest')) {
                  expect(
                    options.queryParameters['per_page'],
                    maxUpdateReleaseHistory,
                  );
                }
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: HttpStatus.ok,
                    data: options.path.endsWith('/latest')
                        ? bridge
                        : [targetMetadata, bridge],
                  ),
                );
              },
            ),
          );
        final release = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
          allowPrerelease: true,
        ).latest(deviceAbis: ['armeabi-v7a']);
        expect(release.tagName, 'v${target.name}');
        expect(release.androidVersionCode, target.code);
        expect(requests, 2);
        expect(
          shouldOfferAppRelease(
            currentVersion: '2.0.80+410060',
            releaseVersion: release.version,
            releaseVersionCode: release.androidVersionCode,
            channel: AppUpdateChannel.beta,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '${release.version}+${target.code}',
            releaseVersion: '2.0.80',
            releaseVersionCode: 410060,
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
          reason: 'An installed 1.x build must not return to the bridge.',
        );
      },
    );
  }

  for (final code in <int?>[null, 410059, 410060]) {
    test(
      'retained bridge does not choose unknown/equal/lower target code $code',
      () async {
        final bridge = _metadata('2.0.80', 410060);
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) => handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: HttpStatus.ok,
                  data: options.path.endsWith('/latest')
                      ? bridge
                      : [_metadata('1.0.83', code)],
                ),
              ),
            ),
          );
        final release = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).latest(deviceAbis: ['arm64-v8a']);
        expect(release.version, '2.0.80');
        expect(release.androidVersionCode, 410060);
      },
    );
  }

  for (final automaticDownloads in [true, false]) {
    test(
      'first bridge check bypasses inherited timer, keeps download choice $automaticDownloads',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          '${lastAutomaticUpdateCheckStorageKey}_beta': DateTime.now()
              .toUtc()
              .toIso8601String(),
          automaticUpdatesStorageKey: automaticDownloads.toString(),
        });
        final directory = await Directory.systemTemp.createTemp(
          'bridge-followup-test-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _Source();
        var installs = 0;
        final controller = _controller(
          source,
          directory,
          installer: (_) async {
            installs++;
            return 'launched';
          },
        );
        addTearDown(controller.dispose);
        await controller.checkForUpdates(automatic: true);
        expect(source.checks, 1);
        expect(source.downloads, automaticDownloads ? 1 : 0);
        expect(
          controller.state.phase,
          automaticDownloads ? AppUpdatePhase.ready : AppUpdatePhase.available,
        );
        expect(controller.state.automaticUpdates, automaticDownloads);
        expect(
          await storage.read(key: automaticUpdatesStorageKey),
          automaticDownloads.toString(),
        );
        expect(
          await storage.read(key: betaBridgeFollowupCheckStorageKey),
          'true',
        );
        expect(
          installs,
          0,
          reason: 'Installation still requires the user/Android approval.',
        );
        await controller.checkForUpdates(automatic: true);
        expect(
          source.checks,
          1,
          reason: 'Normal throttling resumes after successful discovery.',
        );
      },
    );
  }

  test(
    'failed bridge check waits out retry throttle without consuming the followup',
    () async {
      var now = DateTime.utc(2026, 11, 23);
      FlutterSecureStorage.setMockInitialValues({
        // Still inside the inherited-check interval at the retry, so this
        // test also proves the one-time bridge bypass remains available.
        '${lastAutomaticUpdateCheckStorageKey}_beta': now
            .add(const Duration(minutes: 1))
            .toIso8601String(),
      });
      final directory = await Directory.systemTemp.createTemp(
        'bridge-retry-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final source = _Source()..failChecks = true;
      final controller = _controller(source, directory, now: () => now);
      addTearDown(controller.dispose);
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(controller.state.phase, AppUpdatePhase.error);
      expect(
        await storage.read(key: betaBridgeFollowupCheckStorageKey),
        isNull,
      );
      source.failChecks = false;
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.checks, 1);
      expect(
        await storage.read(key: betaBridgeFollowupCheckStorageKey),
        isNull,
      );

      now = now.add(controller.automaticCheckInterval);
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.checks, 2);
      expect(controller.state.phase, AppUpdatePhase.available);
      expect(
        await storage.read(key: betaBridgeFollowupCheckStorageKey),
        'true',
      );
    },
  );

  for (final version in ['2.0.80+410059', '2.0.79+410056', '1.0.81+410061']) {
    test('followup exception does not apply to $version', () async {
      FlutterSecureStorage.setMockInitialValues({
        '${lastAutomaticUpdateCheckStorageKey}_beta': DateTime.now()
            .toUtc()
            .toIso8601String(),
      });
      final source = _Source();
      final controller = _controller(
        source,
        Directory.systemTemp,
        currentVersion: version,
      );
      addTearDown(controller.dispose);
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.checks, 0);
      expect(
        await storage.read(key: betaBridgeFollowupCheckStorageKey),
        isNull,
      );
    });
  }

  test(
    'previously completed bridge follows the regular check interval',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        '${lastAutomaticUpdateCheckStorageKey}_beta': DateTime.now()
            .toUtc()
            .toIso8601String(),
        betaBridgeFollowupCheckStorageKey: 'true',
      });
      final source = _Source();
      final controller = _controller(source, Directory.systemTemp);
      addTearDown(controller.dispose);
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.checks, 0);
    },
  );
}

Map<String, dynamic> _metadata(String version, int? code) => {
  'tag_name': 'v$version',
  'name': 'TetoTV $version',
  'draft': false,
  'prerelease': false,
  'published_at': '2026-10-04T12:00:00Z',
  'body': code == null ? '' : '<!-- tetotv-android-version-code: $code -->',
  'assets': [
    {
      'name': 'TetoTV-v$version-universal.apk',
      'url':
          'https://api.github.com/repos/LindersOSX/TetoTV-Beta/releases/assets/1',
      'browser_download_url':
          'https://github.com/LindersOSX/TetoTV-Beta/releases/download/v$version/TetoTV-v$version-universal.apk',
      'size': 1024 * 1024,
      'content_type': 'application/vnd.android.package-archive',
    },
  ],
};

AppUpdateController _controller(
  _Source source,
  Directory directory, {
  String currentVersion = '2.0.80+410060',
  Future<String> Function(String)? installer,
  DateTime Function()? now,
}) => AppUpdateController(
  const FlutterSecureStorage(),
  source,
  () async => currentVersion,
  () async => ['arm64-v8a', 'armeabi-v7a'],
  () async => directory,
  installer ?? (_) async => 'launched',
  betaReleaseSource: source,
  now: now,
  apkInspector: (_) async => const ApkCompatibilityInfo(
    compatible: true,
    issues: [],
    packageName: 'dev.animetv.anime_tv',
    versionName: '1.0.83',
    versionCode: 410063,
    installedVersionName: '2.0.80',
    installedVersionCode: 410060,
    signerMatches: true,
  ),
);

class _Source extends AppReleaseSource {
  static final payload = List<int>.filled(1024 * 1024, 7);
  var checks = 0;
  var downloads = 0;
  var failChecks = false;
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async {
    checks++;
    if (failChecks) throw StateError('Test network failure');
    return AppReleaseInfo(
      tagName: 'v1.0.83',
      version: '1.0.83',
      name: 'TetoTV 1.0.83',
      androidVersionCode: 410063,
      asset: AppReleaseAsset(
        name: 'TetoTV-v1.0.83-universal.apk',
        apiUrl: 'https://example.test/1',
        publicUrl: 'https://example.test/1.apk',
        size: payload.length,
      ),
    );
  }

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int, int) onProgress,
  }) async {
    downloads++;
    await File(destination).writeAsBytes(payload);
    onProgress(payload.length, payload.length);
  }
}
