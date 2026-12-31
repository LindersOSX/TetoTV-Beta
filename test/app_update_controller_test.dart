import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/data/update_request_guard.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const storage = FlutterSecureStorage();

  tearDown(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'failed automatic checks are throttled across a restart, then retry later',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      var now = DateTime.utc(2026, 11, 15, 3);
      final source = _FailedReleaseSource();
      final first = _controller(
        storage: storage,
        publicSource: source,
        now: () => now,
      );
      await first.checkForUpdates(automatic: true, downloadAvailable: false);
      expect(first.state.phase, AppUpdatePhase.error);
      expect(first.state.message, updateRequestDeniedMessage);
      await first.checkForUpdates(automatic: true, downloadAvailable: false);
      expect(source.latestCalls, 1);
      first.dispose();
      final restarted = _controller(
        storage: storage,
        publicSource: source,
        now: () => now,
      );
      addTearDown(restarted.dispose);
      await restarted.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.latestCalls, 1);
      now = now.add(const Duration(hours: 13));
      await restarted.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.latestCalls, 2);
    },
  );

  test(
    'manual HTTP failures also prevent an immediate automatic retry',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final source = _FailedReleaseSource();
      final controller = _controller(storage: storage, publicSource: source);
      addTearDown(controller.dispose);
      await controller.checkForUpdates(downloadAvailable: false);
      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );
      expect(source.latestCalls, 1);
      expect(controller.state.message, updateRequestDeniedMessage);
    },
  );

  test('overlapping checks do not race before the request begins', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final source = _FailedReleaseSource();
    final controller = _controller(storage: storage, publicSource: source);
    addTearDown(controller.dispose);
    await Future.wait([
      controller.checkForUpdates(downloadAvailable: false),
      controller.checkForUpdates(downloadAvailable: false),
    ]);
    expect(source.latestCalls, 1);
  });

  for (final inspectedVersion in ['0.1', '1.0']) {
    test(
      'Public 0.1 only installs when inspected APK identifies $inspectedVersion',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          updateChannelStorageKey: 'public',
        });
        final directory = await Directory.systemTemp.createTemp(
          'prelaunch-apk-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource(
          '0.1',
          androidVersionCodes: const {'0.1': 410091},
        );
        var installs = 0;
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
          currentVersion: () async => '1.0.91+410091',
          inspector: (_) async => ApkCompatibilityInfo(
            compatible: true,
            issues: const [],
            signerMatches: true,
            packageName: 'dev.animetv.anime_tv',
            versionCode: 410091,
            versionName: inspectedVersion,
          ),
          installer: (_) async {
            installs++;
            return 'launched';
          },
        );
        addTearDown(controller.dispose);
        await controller.checkForUpdates(launchInstaller: true);
        expect(source.downloadedVersions, ['0.1']);
        expect(installs, inspectedVersion == '0.1' ? 1 : 0);
        expect(
          controller.state.phase,
          inspectedVersion == '0.1'
              ? AppUpdatePhase.ready
              : AppUpdatePhase.error,
        );
      },
    );
  }

  group('version and channel policy', () {
    test('two-part pre-launch versions belong only to Public', () {
      for (final version in ['0.1', '0.2', '0.10']) {
        expect(AppUpdateChannel.public.acceptsReleaseVersion(version), isTrue);
        expect(AppUpdateChannel.beta.acceptsReleaseVersion(version), isFalse);
        expect(
          installedAppUpdateChannel('$version+410091'),
          AppUpdateChannel.public,
        );
        expect(
          installedBetaRuntimeFeaturesEnabled(
            '$version+410091',
            isDebugBuild: false,
          ),
          isFalse,
        );
      }
      for (final version in [
        '0.0',
        '0.01',
        '0.0.1',
        '0.1.0',
        '0.1-r1',
        '0.1-test',
        '3.1',
      ]) {
        expect(
          AppUpdateChannel.public.acceptsReleaseVersion(version),
          isFalse,
          reason: version,
        );
        expect(
          AppUpdateChannel.beta.acceptsReleaseVersion(version),
          isFalse,
          reason: version,
        );
      }
    });

    test(
      'pre-launch counterparts switch both ways without allowing lower codes',
      () {
        for (final target in [
          (
            installed: '1.0.91+410091',
            version: '0.1',
            channel: AppUpdateChannel.public,
          ),
          (
            installed: '0.1+410091',
            version: '1.0.91',
            channel: AppUpdateChannel.beta,
          ),
        ]) {
          expect(
            shouldOfferAppRelease(
              currentVersion: target.installed,
              releaseVersion: target.version,
              releaseVersionCode: 410091,
              channel: target.channel,
            ),
            isTrue,
          );
          expect(
            shouldOfferAppRelease(
              currentVersion: target.installed,
              releaseVersion: target.version,
              releaseVersionCode: 410090,
              channel: target.channel,
            ),
            isFalse,
          );
        }
        expect(
          shouldOfferAppRelease(
            currentVersion: '0.1+410091',
            releaseVersion: '1.0',
            releaseVersionCode: 410092,
            channel: AppUpdateChannel.public,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0+410092',
            releaseVersion: '0.1',
            releaseVersionCode: 410091,
            channel: AppUpdateChannel.public,
          ),
          isFalse,
        );
      },
    );

    test(
      'Public Android discovers real 0.1 assets but not the old 0.0.1 tag',
      () async {
        final release = await GitHubAppReleaseSource(
          _metadataDio(
            (_) => _githubRelease(
              '0.1',
              repository: tetoTvPublicReleaseRepository,
              body: '<!-- tetotv-android-version-code: 410091 -->',
            ),
          ),
          channel: AppUpdateChannel.public,
        ).latest(deviceAbis: const ['armeabi-v7a']);
        expect(release.version, '0.1');
        expect(release.androidVersionCode, 410091);
        expect(release.asset.name, 'TetoTV-v0.1-universal.apk');
        for (final payload in [
          _githubRelease('0.0.1', repository: tetoTvPublicReleaseRepository),
          _githubRelease(
            '0.1',
            repository: tetoTvPublicReleaseRepository,
            draft: true,
          ),
          _githubRelease(
            '0.1',
            repository: tetoTvPublicReleaseRepository,
            prerelease: true,
          ),
        ]) {
          await expectLater(
            GitHubAppReleaseSource(
              _metadataDio((_) => payload),
              channel: AppUpdateChannel.public,
            ).latest(deviceAbis: const []),
            throwsFormatException,
          );
        }
      },
    );

    test(
      'current source is the next renumbered Beta with a higher Android code',
      () {
        final source = File('pubspec.yaml').readAsStringSync();
        final version = RegExp(
          r'^version:\s*(\S+)\s*$',
          multiLine: true,
        ).firstMatch(source)!.group(1)!;
        expect(version, matches(r'^1\.\d+\.\d+\+\d+$'));
        expect(
          appVersionCode(version),
          greaterThan(temporaryBetaBridgeVersionCode),
        );
        expect(installedAppUpdateChannel(version), AppUpdateChannel.beta);
        expect(
          installedBetaRuntimeFeaturesEnabled(version, isDebugBuild: false),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '2.0.79+410056',
            releaseVersion: normalizeAppVersion(version).split('+').first,
            releaseVersionCode: appVersionCode(version),
            channel: AppUpdateChannel.beta,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: version,
            releaseVersion: '2.0.79',
            releaseVersionCode: 410056,
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
        );
      },
    );

    test('renumbered Beta and Public installs remain distinguishable', () {
      for (final version in [
        '2.0.79+410056',
        '1.0.78+410057',
        '1.0.79+410058',
        '1.0.80+410059',
      ]) {
        expect(
          resolveAppUpdateChannel(storedValue: null, installedVersion: version),
          AppUpdateChannel.beta,
        );
      }
      for (final version in ['1.0+410057', '1.1+410059', '1.0.4+410001']) {
        expect(
          resolveAppUpdateChannel(storedValue: null, installedVersion: version),
          AppUpdateChannel.public,
        );
      }
      expect(
        appVersionNumberingNotice('2.0.79+410056'),
        contains('prepares automatic updates to 1.0.80 Beta next'),
      );
      expect(
        appVersionNumberingNotice('1.0.80+410057'),
        contains('not an older release'),
      );
      expect(appVersionNumberingNotice('1.0+410057'), isNull);
      expect(appVersionNumberingNotice('1.0.78+410057'), isNull);
      expect(appVersionNumberingNotice('1.0.80+410001'), isNull);
    });

    test('only the known transition build may probe metadata-free 1.0.80', () {
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.79+410056',
          releaseVersion: '1.0.80',
          channel: AppUpdateChannel.beta,
        ),
        isTrue,
      );
      for (final installed in [
        '2.0.78+410055',
        '2.0.79',
        '2.0.80+410058',
        '1.0+410056',
      ]) {
        expect(
          requiresBetaTransitionInspection(
            currentVersion: installed,
            releaseVersion: '1.0.80',
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
        );
      }
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.79+410056',
          releaseVersion: '1.0.80',
          releaseVersionCode: 410055,
          channel: AppUpdateChannel.beta,
        ),
        isFalse,
      );
      expect(
        requiresBetaTransitionInspection(
          currentVersion: '2.0.79+410056',
          releaseVersion: '1.0.80',
          releaseVersionCode: 410058,
          channel: AppUpdateChannel.beta,
        ),
        isFalse,
      );
    });

    test('legacy Beta without build metadata cannot undo renumbering', () {
      for (final version in ['2.0.77', '2.0.78', '2.0.79']) {
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.80+410057',
            releaseVersion: version,
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
        );
      }
      for (final target in [
        (version: '1.0.81', code: null),
        (version: '1.0.81', code: 410058),
        (version: '2.0.81', code: 410058),
        (version: '1.0', code: 410057),
      ]) {
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.80+410057',
            releaseVersion: target.version,
            releaseVersionCode: target.code,
            channel: target.version == '1.0'
                ? AppUpdateChannel.public
                : AppUpdateChannel.beta,
          ),
          isTrue,
          reason: 'Do not block newer builds or equal-code channel switches.',
        );
      }
    });

    test(
      'migration uses higher Android codes, never the lower display name',
      () {
        expect(
          shouldOfferAppRelease(
            currentVersion: '2.0.79+410056',
            releaseVersion: '1.0.78',
            releaseVersionCode: 410057,
            channel: AppUpdateChannel.beta,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '2.0.79+410056',
            releaseVersion: '1.0.78',
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
          reason: 'The reset requires authoritative increasing build metadata.',
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.78+410057',
            releaseVersion: '1.0.78',
            releaseVersionCode: 410057,
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.78+410057',
            releaseVersion: '2.0.79',
            releaseVersionCode: 410056,
            channel: AppUpdateChannel.beta,
          ),
          isFalse,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.78+410057',
            releaseVersion: '1.0.79',
            releaseVersionCode: 410058,
            channel: AppUpdateChannel.beta,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0.78+410057',
            releaseVersion: '1.0',
            releaseVersionCode: 410057,
            channel: AppUpdateChannel.public,
          ),
          isTrue,
        );
        expect(
          shouldOfferAppRelease(
            currentVersion: '1.0+410057',
            releaseVersion: '1.0.78',
            releaseVersionCode: 410057,
            channel: AppUpdateChannel.beta,
          ),
          isTrue,
        );
      },
    );

    test('compares release versions and Android build numbers numerically', () {
      expect(compareAppVersions('1.10.0', '1.9.9'), greaterThan(0));
      expect(compareAppVersions('v1.7.3', '1.7.3'), 0);
      expect(compareAppVersions('1.7.2', '1.7.3'), lessThan(0));
      expect(compareAppVersions('1.9.0+34901', '1.9.0+34900'), greaterThan(0));
      expect(appVersionCode('TetoTV v1.9.0+34901'), 34901);
      expect(normalizeAppVersion('TetoTV v1.9.0+34901'), '1.9.0+34901');
    });

    test('allows intentional Public and Beta family switching', () {
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.5+410001',
          releaseVersion: '1.0.2',
          channel: AppUpdateChannel.public,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.2+410001',
          releaseVersion: '2.0.5',
          channel: AppUpdateChannel.beta,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.2+410001',
          releaseVersion: '1.0.2',
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
    });

    test('known Android build metadata blocks impossible downgrades', () {
      expect(
        isKnownAndroidVersionDowngrade(
          currentVersion: '2.0.31+410008',
          releaseVersionCode: 410007,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.31+410008',
          releaseVersion: '1.0.4',
          releaseVersionCode: 410001,
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.31+410008',
          releaseVersion: '1.0.5',
          releaseVersionCode: 410008,
          channel: AppUpdateChannel.public,
        ),
        isTrue,
        reason: 'Equal-build signed channel counterparts remain eligible.',
      );
    });

    test('infers an unsaved update channel from the installed APK family', () {
      expect(
        resolveAppUpdateChannel(
          storedValue: null,
          installedVersion: '2.0.28+410005',
        ),
        AppUpdateChannel.beta,
      );
      expect(
        resolveAppUpdateChannel(
          storedValue: null,
          installedVersion: '1.0.4+410001',
        ),
        AppUpdateChannel.public,
      );
      expect(
        resolveAppUpdateChannel(storedValue: null, installedVersion: 'unknown'),
        AppUpdateChannel.public,
      );
    });

    test('keeps an explicitly stored channel across APK families', () {
      expect(
        resolveAppUpdateChannel(
          storedValue: AppUpdateChannel.public.name,
          installedVersion: '2.0.28+410005',
        ),
        AppUpdateChannel.public,
      );
      expect(
        resolveAppUpdateChannel(
          storedValue: AppUpdateChannel.beta.name,
          installedVersion: '1.0.4+410001',
        ),
        AppUpdateChannel.beta,
      );
    });

    test('offers Beta 2.0.22 over 2.0.21 at the same Android code', () {
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.21+410001',
          releaseVersion: '2.0.22',
          channel: AppUpdateChannel.beta,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.22+410001',
          releaseVersion: '2.0.22',
          channel: AppUpdateChannel.beta,
        ),
        isFalse,
      );
    });

    test('rejects a release from the wrong repository version family', () {
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.0.1+410001',
          releaseVersion: '2.0.5',
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '2.0.4+410001',
          releaseVersion: '1.0.2',
          releaseVersionCode: 410001,
          channel: AppUpdateChannel.beta,
        ),
        isFalse,
      );
    });

    test('legacy 1.x builds cross the Public version reset only once', () {
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.11.33+400001',
          releaseVersion: '1.0.2',
          channel: AppUpdateChannel.public,
        ),
        isTrue,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.11.33+410001',
          releaseVersion: '1.0.2',
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
      expect(
        shouldOfferAppRelease(
          currentVersion: '1.11.33',
          releaseVersion: '1.0.2',
          channel: AppUpdateChannel.public,
        ),
        isFalse,
      );
    });

    test('prefers a universal APK on every supported device ABI', () {
      const assets = [
        AppReleaseAsset(
          name: 'TetoTV-arm64-v8a.apk',
          apiUrl: 'arm64',
          publicUrl: 'arm64',
          size: 1,
        ),
        AppReleaseAsset(
          name: 'TetoTV-universal.apk',
          apiUrl: 'universal',
          publicUrl: 'universal',
          size: 1,
        ),
        AppReleaseAsset(
          name: 'TetoTV-fire-tv-32bit.apk',
          apiUrl: 'arm32',
          publicUrl: 'arm32',
          size: 1,
        ),
      ];
      for (final abis in [
        const ['arm64-v8a'],
        const ['armeabi-v7a'],
        const ['x86_64'],
        const <String>[],
      ]) {
        expect(selectApkAsset(assets, abis).apiUrl, 'universal');
      }
    });

    test('APK inspection retains package and version compatibility data', () {
      final inspection = ApkCompatibilityInfo.fromMap(const {
        'compatible': false,
        'issues': <String>['Target build is lower.'],
        'issueCodes': <String>['version_downgrade'],
        'packageName': 'dev.animetv.anime_tv',
        'versionCode': 410001,
        'versionName': '1.0.2',
        'installedVersionCode': 410008,
        'installedVersionName': '2.0.31',
      });
      expect(inspection.packageName, 'dev.animetv.anime_tv');
      expect(inspection.versionName, '1.0.2');
      expect(inspection.issueCodes, ['version_downgrade']);
      expect(inspection.installedVersionCode, 410008);
      expect(inspection.installedVersionName, '2.0.31');
      expect(inspection.compatible, isFalse);
    });
  });

  group('anonymous GitHub release source', () {
    for (final revision in [1, 2, 12]) {
      test(
        '1.0.81 accepts future r$revision updates with higher APK codes',
        () async {
          final payload = _githubRelease(
            '1.0.81-r$revision',
            repository: tetoTvBetaReleaseRepository,
            body: '<!-- tetotv-android-version-code: ${410061 + revision} -->',
          );
          final release = await GitHubAppReleaseSource(
            _metadataDio((_) => payload),
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
          ).latest(deviceAbis: const ['arm64-v8a']);
          expect(release.version, '1.0.81');
          expect(release.tagName, 'v1.0.81-r$revision');
          expect(
            shouldOfferAppRelease(
              currentVersion: '1.0.81+410061',
              releaseVersion: release.version,
              releaseVersionCode: release.androidVersionCode,
              channel: AppUpdateChannel.beta,
            ),
            isTrue,
          );
        },
      );
    }
    for (final revision in [1, 2]) {
      test(
        'Beta revision r$revision keeps the manifest version and exact asset tag',
        () async {
          final payload = _githubRelease(
            '1.0.80-r$revision',
            repository: tetoTvBetaReleaseRepository,
            body: '<!-- tetotv-android-version-code: ${410057 + revision} -->',
          );
          final result = await GitHubAppReleaseSource(
            _metadataDio((_) => payload),
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
          ).latest(deviceAbis: const ['armeabi-v7a']);
          expect(result.tagName, 'v1.0.80-r$revision');
          expect(result.version, '1.0.80');
          expect(result.androidVersionCode, 410057 + revision);
          expect(result.asset.name, 'TetoTV-v1.0.80-r$revision-universal.apk');
          expect(result.asset.publicUrl, contains('/v1.0.80-r$revision/'));
          expect(
            shouldOfferAppRelease(
              currentVersion: '1.0.80+410058',
              releaseVersion: result.version,
              releaseVersionCode: result.androidVersionCode,
              channel: AppUpdateChannel.beta,
            ),
            revision == 2,
          );
        },
      );
    }

    test(
      'Beta history orders same-name revisions by Android code, not suffix',
      () async {
        final history = await GitHubAppReleaseSource(
          _listMetadataDio(
            (_) => [
              _githubRelease(
                '1.0.80-r2',
                repository: tetoTvBetaReleaseRepository,
                body: '<!-- tetotv-android-version-code: 410059 -->',
              ),
              _githubRelease(
                '1.0.80-r1',
                repository: tetoTvBetaReleaseRepository,
                body: '<!-- tetotv-android-version-code: 410058 -->',
              ),
              _githubRelease(
                '1.0.80',
                repository: tetoTvBetaReleaseRepository,
                body: '<!-- tetotv-android-version-code: 410057 -->',
              ),
            ],
          ),
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).history(deviceAbis: const ['arm64-v8a']);
        expect(history.map((release) => release.tagName), [
          'v1.0.80-r2',
          'v1.0.80-r1',
          'v1.0.80',
        ]);
        expect(history.map((release) => release.version), [
          '1.0.80',
          '1.0.80',
          '1.0.80',
        ]);
      },
    );

    test(
      'revision suffix never outranks an equal or lower Android build',
      () async {
        final release = await GitHubAppReleaseSource(
          _metadataDio(
            (_) => _githubRelease(
              '1.0.80-r99',
              repository: tetoTvBetaReleaseRepository,
              body: '<!-- tetotv-android-version-code: 410058 -->',
            ),
          ),
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).latest(deviceAbis: const ['arm64-v8a']);
        for (final installedCode in [410058, 410059]) {
          expect(
            shouldOfferAppRelease(
              currentVersion: '1.0.80+$installedCode',
              releaseVersion: release.version,
              releaseVersionCode: release.androidVersionCode,
              channel: AppUpdateChannel.beta,
            ),
            isFalse,
          );
        }
      },
    );

    for (final tag in [
      '1.0.80-r0',
      '1.0.80-r01',
      '1.0.80-r-1',
      '1.0.80-r',
      '1.0.80-r2-extra',
      '1.0.80-compliance',
      '1.0.80-rc2',
      '1.0-r2',
    ]) {
      test('Beta rejects malformed or non-app revision tag $tag', () async {
        await expectLater(
          GitHubAppReleaseSource(
            _metadataDio(
              (_) =>
                  _githubRelease(tag, repository: tetoTvBetaReleaseRepository),
            ),
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
          ).latest(deviceAbis: const ['arm64-v8a']),
          throwsA(isA<FormatException>()),
        );
      });
    }

    test('revision tags cannot cross into the Public feed', () async {
      await expectLater(
        GitHubAppReleaseSource(
          _metadataDio(
            (_) => _githubRelease(
              '1.0.80-r2',
              repository: tetoTvPublicReleaseRepository,
            ),
          ),
          channel: AppUpdateChannel.public,
        ).latest(deviceAbis: const ['arm64-v8a']),
        throwsA(isA<FormatException>()),
      );
    });

    test(
      'revision asset URLs cannot silently point to another revision',
      () async {
        final payload = _githubRelease(
          '1.0.80-r2',
          repository: tetoTvBetaReleaseRepository,
        );
        final asset = (payload['assets'] as List).single as Map;
        asset['browser_download_url'] =
            (asset['browser_download_url'] as String).replaceFirst(
              '/v1.0.80-r2/',
              '/v1.0.80-r1/',
            );
        await expectLater(
          GitHubAppReleaseSource(
            _metadataDio((_) => payload),
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
          ).latest(deviceAbis: const ['arm64-v8a']),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'Beta discovery finds the newer build when GitHub Latest remains 2.x',
      () async {
        final latest = _githubRelease(
          '2.0.79',
          repository: tetoTvBetaReleaseRepository,
          body: '<!-- tetotv-android-version-code: 410056 -->',
        );
        final newer = _githubRelease(
          '1.0.80',
          repository: tetoTvBetaReleaseRepository,
          body: '<!-- tetotv-android-version-code: 410058 -->',
        );
        final requests = <RequestOptions>[];
        final dio = _releaseDiscoveryDio(latest, [newer, latest], requests);
        final result = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).latest(deviceAbis: const ['arm64-v8a']);
        expect(result.version, '1.0.80');
        expect(result.androidVersionCode, 410058);
        expect(
          requests.last.queryParameters['per_page'],
          maxUpdateReleaseHistory,
        );
        expect(
          requests.every((request) => request.uri.host == 'api.github.com'),
          isTrue,
        );
      },
    );

    test(
      'discovery can find a later metadata-free candidate, not an older one',
      () async {
        for (final later in [true, false]) {
          final latest = _githubRelease(
            '2.0.79',
            repository: tetoTvBetaReleaseRepository,
            publishedAt: '2026-10-03T12:00:00Z',
          );
          final newer = _githubRelease(
            '1.0.80',
            repository: tetoTvBetaReleaseRepository,
            publishedAt: later
                ? '2026-10-04T12:00:00Z'
                : '2026-10-02T12:00:00Z',
          );
          final result = await GitHubAppReleaseSource(
            _releaseDiscoveryDio(latest, [newer], []),
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
          ).latest(deviceAbis: const ['armeabi-v7a']);
          expect(result.version, later ? '1.0.80' : '2.0.79');
          expect(result.androidVersionCode, isNull);
        }
      },
    );

    test(
      'discovery ignores drafts, foreign assets, companions, and lower codes',
      () async {
        final latest = _githubRelease(
          '2.0.79',
          repository: tetoTvBetaReleaseRepository,
          body: '<!-- tetotv-android-version-code: 410058 -->',
        );
        final draft = _githubRelease(
          '1.0.82',
          repository: tetoTvBetaReleaseRepository,
          draft: true,
          body: '<!-- tetotv-android-version-code: 410060 -->',
        );
        final foreign = _githubRelease(
          '1.0.82',
          repository: 'other/forged',
          body: '<!-- tetotv-android-version-code: 410060 -->',
        );
        final companion = _githubRelease(
          '1.0.82-compliance',
          repository: tetoTvBetaReleaseRepository,
        );
        final lower = _githubRelease(
          '1.0.80',
          repository: tetoTvBetaReleaseRepository,
          body: '<!-- tetotv-android-version-code: 410057 -->',
        );
        final unknown = _githubRelease(
          '1.0.81',
          repository: tetoTvBetaReleaseRepository,
          publishedAt: '2026-10-04T12:00:00Z',
        );
        final result = await GitHubAppReleaseSource(
          _releaseDiscoveryDio(latest, [
            draft,
            foreign,
            companion,
            lower,
            unknown,
          ], []),
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).latest(deviceAbis: const ['arm64-v8a']);
        expect(result.version, '2.0.79');
        expect(result.androidVersionCode, 410058);
      },
    );

    test('capital V tags retain exact trusted URL identity', () async {
      final release = _githubRelease(
        '1.0.80',
        repository: tetoTvBetaReleaseRepository,
      );
      release['tag_name'] = 'V1.0.80';
      final asset = (release['assets'] as List).single as Map;
      asset['browser_download_url'] = (asset['browser_download_url'] as String)
          .replaceFirst('/v1.0.80/', '/V1.0.80/');
      final result = await GitHubAppReleaseSource(
        _metadataDio((_) => release),
        repository: tetoTvBetaReleaseRepository,
        channel: AppUpdateChannel.beta,
      ).latest(deviceAbis: const ['arm64-v8a']);
      expect(result.version, '1.0.80');
      expect(result.asset.publicUrl, contains('/V1.0.80/'));
    });
    for (final version in ['2.0.79', '1.0.78']) {
      test(
        'Beta feed accepts $version with its canonical APK identity',
        () async {
          final code = version == '2.0.79' ? 410056 : 410057;
          final dio = _metadataDio(
            (_) => _githubRelease(
              version,
              repository: tetoTvBetaReleaseRepository,
              body: '<!-- tetotv-android-version-code: $code -->',
            ),
          );
          final release = await GitHubAppReleaseSource(
            dio,
            repository: tetoTvBetaReleaseRepository,
            channel: AppUpdateChannel.beta,
            channelName: 'Beta',
          ).latest(deviceAbis: const ['armeabi-v7a']);
          expect(release.version, version);
          expect(release.androidVersionCode, code);
          expect(release.asset.name, 'TetoTV-v$version-universal.apk');
        },
      );
    }

    test('Public feed accepts the two-part Public version', () async {
      final dio = _metadataDio(
        (_) => _githubRelease(
          '1.0',
          repository: tetoTvPublicReleaseRepository,
          body: '<!-- tetotv-android-version-code: 410057 -->',
        ),
      );
      final release = await GitHubAppReleaseSource(
        dio,
        channel: AppUpdateChannel.public,
      ).latest(deviceAbis: const ['arm64-v8a']);
      expect(release.version, '1.0');
      expect(release.asset.name, 'TetoTV-v1.0-universal.apk');
    });

    test(
      'Beta history stays ordered across the visible version reset',
      () async {
        final dio = _listMetadataDio(
          (_) => [
            _githubRelease(
              '1.0.78',
              repository: tetoTvBetaReleaseRepository,
              body: '<!-- tetotv-android-version-code: 410057 -->',
            ),
            _githubRelease(
              '2.0.79',
              repository: tetoTvBetaReleaseRepository,
              body: '<!-- tetotv-android-version-code: 410056 -->',
            ),
            _githubRelease(
              '2.0.78',
              repository: tetoTvBetaReleaseRepository,
              body: '<!-- tetotv-android-version-code: 410055 -->',
            ),
          ],
        );
        final history = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
        ).history(deviceAbis: const ['armeabi-v7a']);
        expect(history.map((release) => release.version), [
          '1.0.78',
          '2.0.79',
          '2.0.78',
        ]);
      },
    );

    test('Public checks the exact public latest endpoint anonymously', () async {
      RequestOptions? request;
      final dio = _metadataDio((options) {
        request = options;
        return _githubRelease(
          '1.0.2',
          repository: tetoTvPublicReleaseRepository,
        );
      });

      final release = await GitHubAppReleaseSource(
        dio,
        repository: tetoTvPublicReleaseRepository,
        releaseMajor: 1,
        channelName: 'Public',
      ).latest(deviceAbis: const ['arm64-v8a']);

      expect(
        request?.uri.toString(),
        'https://api.github.com/repos/LindersOSX/TetoTV-Public/releases/latest',
      );
      expect(_authorization(request), isNull);
      expect(release.version, '1.0.2');
      expect(release.notes, 'Notes for 1.0.2');
      expect(release.releasedAtUtc, DateTime.utc(2026, 8, 16, 19, 24, 30));
      expect(release.asset.name, 'TetoTV-v1.0.2-universal.apk');
      expect(
        release.asset.publicUrl,
        'https://github.com/LindersOSX/TetoTV-Public/releases/download/'
        'v1.0.2/TetoTV-v1.0.2-universal.apk',
      );
    });

    test('release notes expose a validated Android build code', () async {
      final release = await GitHubAppReleaseSource(
        _metadataDio(
          (_) => _githubRelease(
            '1.0.5',
            repository: tetoTvPublicReleaseRepository,
            body:
                'Signed Public counterpart with Android build code `410008`.\n'
                '<!-- tetotv-android-version-code: 410008 -->',
          ),
        ),
      ).latest(deviceAbis: const []);

      expect(release.androidVersionCode, 410008);
    });

    test('conflicting Android build metadata is rejected', () async {
      await expectLater(
        GitHubAppReleaseSource(
          _metadataDio(
            (_) => _githubRelease(
              '1.0.5',
              repository: tetoTvPublicReleaseRepository,
              body:
                  'Android build code `410008`.\n'
                  '<!-- tetotv-android-version-code: 410009 -->',
            ),
          ),
        ).latest(deviceAbis: const []),
        throwsA(isA<FormatException>()),
      );
    });

    test('Beta checks the exact beta latest endpoint anonymously', () async {
      RequestOptions? request;
      final dio = _metadataDio((options) {
        request = options;
        return _githubRelease(
          '2.0.5',
          repository: tetoTvBetaReleaseRepository,
          prerelease: false,
        );
      });

      final release = await GitHubAppReleaseSource(
        dio,
        repository: tetoTvBetaReleaseRepository,
        releaseMajor: 2,
        channelName: 'Beta',
        allowPrerelease: true,
      ).latest(deviceAbis: const ['armeabi-v7a']);

      expect(
        request?.uri.toString(),
        'https://api.github.com/repos/LindersOSX/TetoTV-Beta/releases/latest',
      );
      expect(_authorization(request), isNull);
      expect(release.version, '2.0.5');
      expect(release.releasedAtUtc, DateTime.utc(2026, 8, 16, 19, 24, 30));
      expect(release.asset.name, endsWith('-universal.apk'));
    });

    test('Beta accepts the descriptive universal APK release name', () async {
      const assetName =
          'TetoTV-v2.0.28-AndroidTV-FireTV-ARM32-ARM64-universal.apk';
      final payload =
          _githubRelease(
              '2.0.28',
              repository: tetoTvBetaReleaseRepository,
              prerelease: false,
            )
            ..['assets'] = [
              _githubAsset(
                version: '2.0.28',
                repository: tetoTvBetaReleaseRepository,
                name: assetName,
                id: 28,
              ),
            ];

      final release = await GitHubAppReleaseSource(
        _metadataDio((_) => payload),
        repository: tetoTvBetaReleaseRepository,
        releaseMajor: 2,
        channelName: 'Beta',
        allowPrerelease: true,
      ).latest(deviceAbis: const ['arm64-v8a']);

      expect(release.asset.name, assetName);
      expect(
        release.asset.publicUrl,
        'https://github.com/LindersOSX/TetoTV-Beta/releases/download/'
        'v2.0.28/$assetName',
      );
    });

    test('release date prefers published_at and safely falls back', () async {
      final published = await GitHubAppReleaseSource(
        _metadataDio(
          (_) => _githubRelease(
            '1.0.2',
            repository: tetoTvPublicReleaseRepository,
            publishedAt: '2026-08-16T14:24:30-05:00',
            createdAt: '2026-08-14T01:02:03Z',
          ),
        ),
      ).latest(deviceAbis: const []);
      expect(published.releasedAtUtc, DateTime.utc(2026, 8, 16, 19, 24, 30));

      final created = await GitHubAppReleaseSource(
        _metadataDio(
          (_) => _githubRelease(
            '1.0.2',
            repository: tetoTvPublicReleaseRepository,
            publishedAt: 'not-a-date',
            createdAt: '2026-08-14T01:02:03Z',
          ),
        ),
      ).latest(deviceAbis: const []);
      expect(created.releasedAtUtc, DateTime.utc(2026, 8, 14, 1, 2, 3));

      final missing = await GitHubAppReleaseSource(
        _metadataDio(
          (_) => _githubRelease(
            '1.0.2',
            repository: tetoTvPublicReleaseRepository,
            publishedAt: null,
            createdAt: 'invalid',
          ),
        ),
      ).latest(deviceAbis: const []);
      expect(missing.releasedAtUtc, isNull);
    });

    test('Public and Beta version labels include a clear release date', () {
      final publicRelease = AppReleaseInfo(
        tagName: 'v1.0.2',
        version: '1.0.2',
        name: 'TetoTV 1.0.2',
        asset: _directRelease.asset,
        releasedAtUtc: DateTime.utc(2026, 8, 16, 23, 59),
      );
      final betaRelease = AppReleaseInfo(
        tagName: 'v2.0.10',
        version: '2.0.10',
        name: 'TetoTV 2.0.10',
        asset: _directRelease.asset,
        releasedAtUtc: DateTime.utc(2026, 8, 16, 23, 59),
      );

      expect(
        appReleaseDisplayLabel(publicRelease, AppUpdateChannel.public),
        '1.0.2 • Aug 16, 2026',
      );
      expect(
        appReleaseDisplayLabel(betaRelease, AppUpdateChannel.beta),
        '2.0.10 Beta • Aug 16, 2026',
      );
      expect(formatAppReleaseDate(null), isNull);
    });

    test('Beta does not require the GitHub prerelease flag', () async {
      for (final prerelease in [false, true]) {
        final dio = _metadataDio(
          (_) => _githubRelease(
            '2.0.5',
            repository: tetoTvBetaReleaseRepository,
            prerelease: prerelease,
          ),
        );
        final release = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          releaseMajor: 2,
          channelName: 'Beta',
          allowPrerelease: true,
        ).latest(deviceAbis: const []);
        expect(release.version, '2.0.5');
      }
    });

    test(
      'Public rejects draft, prerelease, and non-1.x latest metadata',
      () async {
        for (final payload in [
          _githubRelease(
            '1.0.2',
            repository: tetoTvPublicReleaseRepository,
            draft: true,
          ),
          _githubRelease(
            '1.0.2',
            repository: tetoTvPublicReleaseRepository,
            prerelease: true,
          ),
          _githubRelease('2.0.5', repository: tetoTvPublicReleaseRepository),
        ]) {
          await expectLater(
            GitHubAppReleaseSource(
              _metadataDio((_) => payload),
            ).latest(deviceAbis: const []),
            throwsA(isA<FormatException>()),
          );
        }
      },
    );

    test(
      'Public history uses GitHub directly and filters to completed 1.x',
      () async {
        RequestOptions? request;
        final dio = _listMetadataDio((options) {
          request = options;
          return [
            _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository),
            _githubRelease(
              '1.0.1',
              repository: tetoTvPublicReleaseRepository,
              prerelease: true,
            ),
            _githubRelease('1.0.1', repository: tetoTvPublicReleaseRepository),
            _githubRelease('2.0.5', repository: tetoTvPublicReleaseRepository),
            _githubRelease(
              '1.0.0',
              repository: tetoTvPublicReleaseRepository,
              draft: true,
            ),
          ];
        });

        final releases = await GitHubAppReleaseSource(
          dio,
        ).history(deviceAbis: const ['arm64-v8a']);

        expect(request?.uri.path, '/repos/LindersOSX/TetoTV-Public/releases');
        expect(request?.uri.queryParameters['per_page'], '20');
        expect(_authorization(request), isNull);
        expect(releases.map((item) => item.version), ['1.0.2', '1.0.1']);
        expect(
          releases.map((item) => item.releasedAtUtc),
          everyElement(DateTime.utc(2026, 8, 16, 19, 24, 30)),
        );
      },
    );

    test(
      'Beta history skips companion tags and accepts either release flag',
      () async {
        RequestOptions? request;
        final dio = _listMetadataDio((options) {
          request = options;
          return [
            _githubRelease(
              '2.0.5',
              repository: tetoTvBetaReleaseRepository,
              prerelease: false,
            ),
            _githubRelease(
              '2.0.4-compliance',
              repository: tetoTvBetaReleaseRepository,
              prerelease: true,
            ),
            _githubRelease(
              '2.0.4',
              repository: tetoTvBetaReleaseRepository,
              prerelease: true,
            ),
            _githubRelease('1.0.2', repository: tetoTvBetaReleaseRepository),
          ];
        });

        final releases = await GitHubAppReleaseSource(
          dio,
          repository: tetoTvBetaReleaseRepository,
          releaseMajor: 2,
          channelName: 'Beta',
          allowPrerelease: true,
        ).history(deviceAbis: const ['armeabi-v7a']);

        expect(request?.uri.path, '/repos/LindersOSX/TetoTV-Beta/releases');
        expect(_authorization(request), isNull);
        expect(releases.map((item) => item.version), ['2.0.5', '2.0.4']);
        expect(
          releases.map((item) => item.releasedAtUtc),
          everyElement(DateTime.utc(2026, 8, 16, 19, 24, 30)),
        );
      },
    );

    test(
      'history sorts unordered versions but rejects duplicate tags',
      () async {
        for (final versions in [
          const ['1.0.1', '1.0.2'],
          const ['1.0.2', '1.0.2'],
        ]) {
          final dio = _listMetadataDio(
            (_) => versions
                .map(
                  (version) => _githubRelease(
                    version,
                    repository: tetoTvPublicReleaseRepository,
                  ),
                )
                .toList(),
          );
          if (versions.toSet().length != versions.length) {
            await expectLater(
              GitHubAppReleaseSource(dio).history(deviceAbis: const []),
              throwsA(isA<FormatException>()),
            );
          } else {
            final releases = await GitHubAppReleaseSource(
              dio,
            ).history(deviceAbis: const []);
            expect(releases.map((release) => release.version), [
              '1.0.2',
              '1.0.1',
            ]);
          }
        }
      },
    );

    test(
      'Beta history handles the live mixed 1.x/2.x ordering and skips broken entries',
      () async {
        Map<String, dynamic> release(String version, String date, int? code) =>
            _githubRelease(version, repository: tetoTvBetaReleaseRepository)
              ..['published_at'] = date
              ..['body'] = code == null
                  ? ''
                  : '<!-- tetotv-android-version-code: $code -->';
        final releases = await GitHubAppReleaseSource(
          _listMetadataDio(
            (_) => [
              release('1.0.85', '2026-10-22T23:56:55Z', 410085),
              release('2.0.80', '2026-10-05T03:16:58Z', 410060),
              release('2.0.79', '2026-10-03T21:33:19Z', null),
              release('2.0.76', '2026-09-19T01:39:46Z', null)..['assets'] = [],
              release('1.0.84', '2026-10-19T04:39:41Z', 410084),
              release('1.0.83', '2026-10-15T02:42:46Z', 410073),
              release('1.0.81', '2026-10-05T03:17:27Z', 410061),
              release('1.0.82', '2026-10-10T20:49:44Z', 410062)
                ..['assets'] = [
                  _githubAsset(
                    version: '1.0.82',
                    repository: tetoTvBetaReleaseRepository,
                    name: 'TetoTV-v1.0.82.apk',
                    id: 82,
                  ),
                ],
            ],
          ),
          repository: tetoTvBetaReleaseRepository,
          channel: AppUpdateChannel.beta,
          channelName: 'Beta',
          allowPrerelease: true,
        ).history(deviceAbis: const ['arm64-v8a']);
        expect(releases.map((r) => r.version), [
          '1.0.85',
          '1.0.84',
          '1.0.83',
          '1.0.82',
          '1.0.81',
          '2.0.80',
          '2.0.79',
        ]);
      },
    );

    test('prefers the canonical release-named universal asset', () async {
      final exact = _githubAsset(
        version: '1.0.2',
        repository: tetoTvPublicReleaseRepository,
        name: 'TetoTV-v1.0.2-universal.apk',
        id: 2,
      );
      final payload =
          _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
            ..['assets'] = [
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'community-universal.apk',
                id: 1,
              ),
              exact,
            ];

      final release = await GitHubAppReleaseSource(
        _metadataDio((_) => payload),
      ).latest(deviceAbis: const []);

      expect(release.asset.name, exact['name']);
      expect(release.asset.apiUrl, exact['url']);
    });

    test('prefers a universal asset over ABI-specific APKs', () async {
      final universal = _githubAsset(
        version: '1.0.2',
        repository: tetoTvPublicReleaseRepository,
        name: 'community-universal.apk',
        id: 3,
      );
      final payload =
          _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
            ..['assets'] = [
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-arm64-v8a.apk',
                id: 1,
              ),
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-armeabi-v7a.apk',
                id: 2,
              ),
              universal,
            ];

      final release = await GitHubAppReleaseSource(
        _metadataDio((_) => payload),
      ).latest(deviceAbis: const ['arm64-v8a']);

      expect(release.asset.name, universal['name']);
    });

    test('falls back to the uniquely matching device APK', () async {
      final payload =
          _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
            ..['assets'] = [
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-arm64-v8a.apk',
                id: 1,
              ),
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-fire-tv-32bit.apk',
                id: 2,
              ),
            ];

      final arm64 = await GitHubAppReleaseSource(
        _metadataDio((_) => payload),
      ).latest(deviceAbis: const ['arm64-v8a']);
      final arm32 = await GitHubAppReleaseSource(
        _metadataDio((_) => payload),
      ).latest(deviceAbis: const ['armeabi-v7a']);

      expect(arm64.asset.name, 'TetoTV-v1.0.2-arm64-v8a.apk');
      expect(arm32.asset.name, 'TetoTV-v1.0.2-fire-tv-32bit.apk');
    });

    test('rejects ambiguous ABI-specific fallback assets', () async {
      final payload =
          _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
            ..['assets'] = [
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-arm64-v8a.apk',
                id: 1,
              ),
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'TetoTV-v1.0.2-arm64.apk',
                id: 2,
              ),
            ];

      await expectLater(
        GitHubAppReleaseSource(
          _metadataDio((_) => payload),
        ).latest(deviceAbis: const ['arm64-v8a']),
        throwsA(isA<FormatException>()),
      );
    });

    test(
      'a deceptive universal substring cannot override the ABI match',
      () async {
        final payload =
            _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
              ..['assets'] = [
                _githubAsset(
                  version: '1.0.2',
                  repository: tetoTvPublicReleaseRepository,
                  name: 'TetoTV-v1.0.2-universal-armeabi-v7a.apk',
                  id: 1,
                ),
                _githubAsset(
                  version: '1.0.2',
                  repository: tetoTvPublicReleaseRepository,
                  name: 'TetoTV-v1.0.2-arm64-v8a.apk',
                  id: 2,
                ),
              ];

        final release = await GitHubAppReleaseSource(
          _metadataDio((_) => payload),
        ).latest(deviceAbis: const ['arm64-v8a']);

        expect(release.asset.name, 'TetoTV-v1.0.2-arm64-v8a.apk');
      },
    );

    test('rejects ambiguous fallback universal assets', () async {
      final payload =
          _githubRelease('1.0.2', repository: tetoTvPublicReleaseRepository)
            ..['assets'] = [
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'first-universal.apk',
                id: 1,
              ),
              _githubAsset(
                version: '1.0.2',
                repository: tetoTvPublicReleaseRepository,
                name: 'second-universal.apk',
                id: 2,
              ),
            ];
      await expectLater(
        GitHubAppReleaseSource(
          _metadataDio((_) => payload),
        ).latest(deviceAbis: const []),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects off-repository, mutable, and non-HTTPS asset URLs', () async {
      final valid = _githubRelease(
        '1.0.2',
        repository: tetoTvPublicReleaseRepository,
      );
      final original =
          (valid['assets']! as List).single as Map<String, dynamic>;
      for (final badUrl in [
        'https://example.com/TetoTV-v1.0.2-universal.apk',
        'http://github.com/LindersOSX/TetoTV-Public/releases/download/'
            'v1.0.2/TetoTV-v1.0.2-universal.apk',
        'https://github.com/LindersOSX/TetoTV-Public/releases/latest/download/'
            'TetoTV-v1.0.2-universal.apk',
        'https://github.com/LindersOSX/TetoTV-Public/releases/download/'
            'v1.0.2/TetoTV-v1.0.2-universal.apk?token=leak',
        'https://user@github.com/LindersOSX/TetoTV-Public/releases/download/'
            'v1.0.2/TetoTV-v1.0.2-universal.apk',
      ]) {
        final payload = <String, dynamic>{
          ...valid,
          'assets': [
            <String, dynamic>{...original, 'browser_download_url': badUrl},
          ],
        };
        await expectLater(
          GitHubAppReleaseSource(
            _metadataDio((_) => payload),
          ).latest(deviceAbis: const []),
          throwsA(isA<FormatException>()),
          reason: badUrl,
        );
      }
    });

    test('rejects malformed content type, size, name, and digest', () async {
      final base = _githubRelease(
        '1.0.2',
        repository: tetoTvPublicReleaseRepository,
      );
      final asset = (base['assets']! as List).single as Map<String, dynamic>;
      final mutations = <Map<String, dynamic>>[
        {...asset, 'content_type': 'text/html'},
        {...asset, 'size': 100},
        {...asset, 'name': '../TetoTV-v1.0.2-universal.apk'},
        {...asset, 'digest': 'sha256:not-a-digest'},
      ];
      for (final mutation in mutations) {
        final payload = <String, dynamic>{
          ...base,
          'assets': [mutation],
        };
        await expectLater(
          GitHubAppReleaseSource(
            _metadataDio((_) => payload),
          ).latest(deviceAbis: const []),
          throwsA(anyOf(isA<FormatException>(), isA<StateError>())),
        );
      }
    });

    test(
      'downloads browser_download_url directly and reports progress',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'github-download-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final adapter = _DownloadAdapter();
        final dio = Dio()..httpClientAdapter = adapter;
        final destination =
            '${directory.path}${Platform.pathSeparator}update.apk';
        final progress = <(int, int)>[];

        await GitHubAppReleaseSource(dio).download(
          release: _directRelease,
          destination: destination,
          onProgress: (received, total) => progress.add((received, total)),
        );

        expect(adapter.uris.single, Uri.parse(_directRelease.asset.publicUrl));
        expect(adapter.authorizations, everyElement(isNull));
        expect(adapter.followRedirects, everyElement(isFalse));
        expect(await File(destination).readAsBytes(), adapter.payload);
        expect(progress, isNotEmpty);
      },
    );

    test('follows only trusted GitHub asset redirects anonymously', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-redirect-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final adapter = _DownloadAdapter(
        redirectLocation:
            'https://release-assets.githubusercontent.com/github-production-'
            'release-asset/123/update.apk?sp=r&sig=signed',
      );
      final destination =
          '${directory.path}${Platform.pathSeparator}update.apk';
      await GitHubAppReleaseSource(Dio()..httpClientAdapter = adapter).download(
        release: _directRelease,
        destination: destination,
        onProgress: (_, _) {},
      );

      expect(adapter.uris, hasLength(2));
      expect(adapter.uris.last.host, 'release-assets.githubusercontent.com');
      expect(adapter.authorizations, everyElement(isNull));
      expect(adapter.followRedirects, everyElement(isFalse));
    });

    test('rejects an untrusted redirect and removes partial output', () async {
      final directory = await Directory.systemTemp.createTemp(
        'github-bad-redirect-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final adapter = _DownloadAdapter(
        redirectLocation: 'https://downloads.example/update.apk',
      );
      final destination =
          '${directory.path}${Platform.pathSeparator}update.apk';

      await expectLater(
        GitHubAppReleaseSource(Dio()..httpClientAdapter = adapter).download(
          release: _directRelease,
          destination: destination,
          onProgress: (_, _) {},
        ),
        throwsA(isA<FormatException>()),
      );
      expect(File(destination).existsSync(), isFalse);
      expect(adapter.uris, hasLength(1));
    });

    test('revalidates release identity before any APK request', () async {
      final adapter = _DownloadAdapter();
      final forged = AppReleaseInfo(
        tagName: _directRelease.tagName,
        version: _directRelease.version,
        name: _directRelease.name,
        asset: AppReleaseAsset(
          name: _directRelease.asset.name,
          apiUrl: _directRelease.asset.apiUrl,
          publicUrl: 'https://example.com/update.apk',
          size: _directRelease.asset.size,
        ),
      );
      expect(
        () => GitHubAppReleaseSource(Dio()..httpClientAdapter = adapter).download(
          release: forged,
          destination:
              '${Directory.systemTemp.path}${Platform.pathSeparator}forged.apk',
          onProgress: (_, _) {},
        ),
        throwsFormatException,
      );
      expect(adapter.uris, isEmpty);
    });
  });

  group('update controller behavior', () {
    test(
      'metadata-free numbering reset offers Download and verifies the actual newer APK',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          automaticUpdatesStorageKey: 'false',
        });
        final directory = await Directory.systemTemp.createTemp('beta-reset-');
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource(
          '1.0.80',
          notes: 'New timing and numbering',
        );
        var installs = 0;
        final controller = _controller(
          storage: storage,
          publicSource: source,
          betaSource: source,
          currentVersion: () async => '2.0.79+410056',
          cache: directory,
          inspector: (_) async => const ApkCompatibilityInfo(
            compatible: true,
            issues: [],
            packageName: 'dev.animetv.anime_tv',
            versionCode: 410058,
            versionName: '1.0.80',
            installedVersionCode: 410056,
            signerMatches: true,
          ),
          installer: (_) async {
            installs++;
            return 'launched';
          },
        );
        await controller.checkForUpdates(downloadAvailable: false);
        expect(controller.state.phase, AppUpdatePhase.available);
        expect(source.downloadCalls, 0);
        await controller.downloadUpdate(launchInstaller: true);
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(installs, 1);
        expect(
          await storage.read(key: pendingReleaseNotesVersionStorageKey),
          '1.0.80+410058',
        );
      },
    );

    test(
      'metadata-free reset cannot install without inspection or with an equal/lower code',
      () async {
        for (final inspectedCode in [null, 410055, 410056]) {
          FlutterSecureStorage.setMockInitialValues({});
          final directory = await Directory.systemTemp.createTemp(
            'beta-reset-rejected-',
          );
          addTearDown(() => directory.delete(recursive: true));
          final source = _MemoryReleaseSource('1.0.80');
          var installs = 0;
          final controller = _controller(
            storage: storage,
            publicSource: source,
            currentVersion: () async => '2.0.79+410056',
            cache: directory,
            inspector: inspectedCode == null
                ? null
                : (_) async => ApkCompatibilityInfo(
                    compatible: true,
                    issues: const [],
                    packageName: 'dev.animetv.anime_tv',
                    versionCode: inspectedCode,
                    versionName: '1.0.80',
                    installedVersionCode: 410056,
                    signerMatches: true,
                  ),
            installer: (_) async {
              installs++;
              return 'launched';
            },
          );
          await controller.checkForUpdates(launchInstaller: true);
          expect(controller.state.phase, AppUpdatePhase.error);
          expect(controller.state.downloadedPath, isNull);
          expect(installs, 0);
          expect(
            File(
              '${directory.path}/updates/TetoTV-v1.0.80-universal.apk',
            ).existsSync(),
            isFalse,
          );
        }
      },
    );
    for (final automatic in [false, true]) {
      for (final code in <int?>[null, 410056]) {
        test(
          '1.0.80 ignores 2.0.79 (automatic=$automatic, build=$code)',
          () async {
            FlutterSecureStorage.setMockInitialValues({});
            final beta = _MemoryReleaseSource(
              '2.0.79',
              androidVersionCodes: {'2.0.79': ?code},
            );
            var installs = 0;
            var inspections = 0;
            final controller = _controller(
              storage: storage,
              publicSource: _MemoryReleaseSource('1.0'),
              betaSource: beta,
              currentVersion: () async => '1.0.80+410057',
              installer: (_) async {
                installs++;
                return 'launched';
              },
              inspector: (_) async {
                inspections++;
                throw StateError('No APK should be downloaded.');
              },
            );
            addTearDown(controller.dispose);

            await controller.checkForUpdates(
              automatic: automatic,
              launchInstaller: true,
            );

            expect(controller.state.phase, AppUpdatePhase.upToDate);
            expect(controller.state.publishedReleaseIsSuperseded, isTrue);
            expect(
              controller.state.message,
              contains('installed build is newer'),
            );
            expect(controller.state.downloadedPath, isNull);
            expect(beta.downloadCalls, 0);
            expect(installs, 0);
            expect(inspections, 0);
            if (automatic) {
              expect(
                await storage.read(
                  key: '${lastAutomaticUpdateCheckStorageKey}_beta',
                ),
                isNotNull,
              );
              await controller.checkForUpdates(automatic: true);
              expect(beta.latestCalls, 1);
            }

            await controller.downloadUpdate(
              release: beta._release('2.0.79'),
              launchInstaller: true,
            );
            expect(controller.state.phase, AppUpdatePhase.upToDate);
            expect(beta.downloadCalls, 0);
            expect(installs, 0);
          },
        );
      }
    }

    test('real GitHub payload without code cannot offer legacy Beta', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final beta = GitHubAppReleaseSource(
        _metadataDio(
          (_) =>
              _githubRelease('2.0.79', repository: tetoTvBetaReleaseRepository),
        ),
        repository: tetoTvBetaReleaseRepository,
        channel: AppUpdateChannel.beta,
        channelName: 'Beta',
        allowPrerelease: true,
      );
      final controller = _controller(
        storage: storage,
        publicSource: _MemoryReleaseSource('1.0'),
        betaSource: beta,
        currentVersion: () async => '1.0.80+410057',
      );
      addTearDown(controller.dispose);

      await controller.checkForUpdates();

      expect(controller.state.release!.androidVersionCode, isNull);
      expect(controller.state.phase, AppUpdatePhase.upToDate);
      expect(controller.state.downloadedPath, isNull);
      expect(controller.state.message, contains('installed build is newer'));
    });

    test('coalesces concurrent storage loads', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final version = Completer<String>();
      var loads = 0;
      final controller = _controller(
        storage: storage,
        publicSource: _MemoryReleaseSource('1.0.2'),
        currentVersion: () {
          loads++;
          return version.future;
        },
      );
      final first = controller.load();
      final second = controller.load();
      expect(controller.state.loaded, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(loads, 1);
      version.complete('1.0.1+410000');
      await Future.wait([first, second]);
      expect(controller.state.loaded, isTrue);
      expect(controller.state.currentVersion, '1.0.1+410000');
    });

    test(
      'defaults a Public install to Public and persists Beta selection without Developer Mode',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'github_update_token': 'legacy-token',
          'beta_update_access_key': 'legacy-beta-key',
        });
        final public = _MemoryReleaseSource('1.0.2');
        final beta = _MemoryReleaseSource('2.0.5');
        final controller = _controller(
          storage: storage,
          publicSource: public,
          betaSource: beta,
        );

        await controller.load();
        expect(controller.state.updateChannel, AppUpdateChannel.public);
        await controller.setUpdateChannel(AppUpdateChannel.beta);
        expect(controller.state.updateChannel, AppUpdateChannel.beta);
        expect(beta.latestCalls, 1);
        expect(beta.downloadCalls, 0);
        expect(controller.state.phase, AppUpdatePhase.available);
        expect(await storage.read(key: updateChannelStorageKey), 'beta');
        expect(await storage.read(key: 'github_update_token'), isNull);
        expect(await storage.read(key: 'beta_update_access_key'), isNull);

        final restored = _controller(
          storage: storage,
          publicSource: public,
          betaSource: beta,
        );
        await restored.load();
        expect(restored.state.developerMode, isFalse);
        expect(restored.state.updateChannel, AppUpdateChannel.beta);
      },
    );

    test(
      'transition update accepts and installs the renumbered Beta automatically',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'beta-renumbering-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final public = _MemoryReleaseSource(
          '1.0',
          androidVersionCodes: {'1.0': 410057},
        );
        final stages = [
          (installed: '2.0.78+410055', target: '2.0.79', code: 410056),
          (installed: '2.0.79+410056', target: '1.0.80', code: 410057),
          (installed: '1.0.80+410057', target: '1.0.81', code: 410058),
        ];
        var installerCalls = 0;
        for (final stage in stages) {
          final beta = _MemoryReleaseSource(
            stage.target,
            androidVersionCodes: {stage.target: stage.code},
            notes: 'Newer Beta release; numbering transition supported.',
          );
          final controller = _controller(
            storage: storage,
            publicSource: public,
            betaSource: beta,
            cache: directory,
            currentVersion: () async => stage.installed,
            inspector: (_) async => ApkCompatibilityInfo(
              compatible: true,
              issues: const [],
              versionName: stage.target,
              versionCode: stage.code,
            ),
            installer: (_) async {
              installerCalls++;
              return 'launched';
            },
          );
          await controller.checkForUpdates(
            automatic: true,
            launchInstaller: true,
          );
          expect(controller.state.updateChannel, AppUpdateChannel.beta);
          expect(controller.state.phase, AppUpdatePhase.ready);
          expect(controller.state.latestVersion, stage.target);
          expect(beta.downloadCalls, 1);
          expect(public.latestCalls, 0);
          expect(
            await storage.read(key: pendingReleaseNotesVersionStorageKey),
            '${stage.target}+${stage.code}',
          );
          await storage.delete(
            key: '${lastAutomaticUpdateCheckStorageKey}_beta',
          );
          controller.dispose();
        }
        expect(installerCalls, 3);
        final current = _MemoryReleaseSource(
          '1.0.80',
          androidVersionCodes: {'1.0.80': 410057},
        );
        final upToDate = _controller(
          storage: storage,
          publicSource: public,
          betaSource: current,
          currentVersion: () async => '1.0.80+410057',
        );
        await upToDate.checkForUpdates();
        expect(upToDate.state.phase, AppUpdatePhase.upToDate);
        expect(current.downloadCalls, 0);
        upToDate.dispose();
      },
    );

    test(
      'fresh 2.0.28 install checks Beta 2.0.29 instead of Public 1.0.4',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'beta-channel-inference-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final public = _MemoryReleaseSource('1.0.4');
        final beta = _MemoryReleaseSource('2.0.29');
        final controller = _controller(
          storage: storage,
          publicSource: public,
          betaSource: beta,
          cache: directory,
          currentVersion: () async => '2.0.28+410005',
        );

        await controller.checkForUpdates();

        expect(controller.state.updateChannel, AppUpdateChannel.beta);
        expect(public.latestCalls, 0);
        expect(public.downloadCalls, 0);
        expect(beta.latestCalls, 1);
        expect(beta.downloadCalls, 1);
        expect(controller.state.latestVersion, '2.0.29');
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(controller.state.message, contains('2.0.29 Beta'));
      },
    );

    test(
      'uses only the release source belonging to the selected channel',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          developerModeStorageKey: 'true',
          updateChannelStorageKey: AppUpdateChannel.beta.name,
        });
        final directory = await Directory.systemTemp.createTemp(
          'channel-source-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final public = _MemoryReleaseSource('1.0.2');
        final beta = _MemoryReleaseSource('2.0.5');
        final controller = _controller(
          storage: storage,
          publicSource: public,
          betaSource: beta,
          cache: directory,
          currentVersion: () async => '1.0.2+410001',
        );

        await controller.checkForUpdates();

        expect(public.latestCalls, 0);
        expect(public.downloadCalls, 0);
        expect(beta.latestCalls, 1);
        expect(beta.downloadCalls, 1);
        expect(controller.state.latestVersion, '2.0.5');
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(controller.state.message, contains('2.0.5 Beta'));
      },
    );

    test(
      'preserves download progress and opens the Android installer',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'controller-install-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource('1.0.2');
        String? installedPath;
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
          installer: (value) async {
            installedPath = value;
            return 'launched';
          },
        );

        await controller.checkForUpdates(launchInstaller: true);

        expect(source.progressEmitted, isTrue);
        expect(controller.state.progress, 1);
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(installedPath, controller.state.downloadedPath);
        expect(controller.state.message, contains('Android installer'));
      },
    );

    test(
      'installs an older release when it is an equal-build counterpart',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          developerModeStorageKey: 'true',
        });
        final directory = await Directory.systemTemp.createTemp(
          'history-install-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource(
          '1.0.2',
          historyVersions: const ['1.0.2', '1.0.1'],
          androidVersionCodes: const {'1.0.2': 410001, '1.0.1': 410001},
        );
        var installs = 0;
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
          currentVersion: () async => '1.0.2+410001',
          installer: (_) async {
            installs++;
            return 'launched';
          },
        );

        await controller.refreshReleaseHistory();
        expect(controller.state.releaseHistory.map((item) => item.version), [
          '1.0.2',
          '1.0.1',
        ]);
        await controller.installReleaseFromHistory(
          controller.state.releaseHistory.last,
        );

        expect(source.downloadedVersions, ['1.0.1']);
        expect(installs, 1);
        expect(controller.state.phase, AppUpdatePhase.ready);
      },
    );

    test(
      'does not download a history release with a known lower build code',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          developerModeStorageKey: 'true',
        });
        final source = _MemoryReleaseSource(
          '1.0.2',
          historyVersions: const ['1.0.2', '1.0.1'],
          androidVersionCodes: const {'1.0.2': 410008, '1.0.1': 410007},
        );
        var installs = 0;
        final controller = _controller(
          storage: storage,
          publicSource: source,
          currentVersion: () async => '1.0.2+410008',
          installer: (_) async {
            installs++;
            return 'launched';
          },
        );

        await controller.refreshReleaseHistory();
        await controller.installReleaseFromHistory(
          controller.state.releaseHistory.last,
        );

        expect(source.downloadCalls, 0);
        expect(installs, 0);
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.message, contains('target build 410007'));
        expect(controller.state.message, contains('installed build 410008'));
        expect(controller.state.message, contains('cannot bypass'));
      },
    );

    test(
      'does not download a known lower-build cross-channel release',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          updateChannelStorageKey: AppUpdateChannel.public.name,
        });
        final source = _MemoryReleaseSource(
          '1.0.4',
          androidVersionCodes: const {'1.0.4': 410001},
        );
        final controller = _controller(
          storage: storage,
          publicSource: source,
          currentVersion: () async => '2.0.31+410008',
        );

        await controller.checkForUpdates();

        expect(source.downloadCalls, 0);
        expect(controller.state.phase, AppUpdatePhase.upToDate);
        expect(controller.state.latestVersion, '1.0.4');
        expect(controller.state.message, contains('installed build is newer'));
      },
    );

    test('refuses a forged release that was not loaded in history', () async {
      FlutterSecureStorage.setMockInitialValues({
        developerModeStorageKey: 'true',
      });
      final source = _MemoryReleaseSource('1.0.2');
      final controller = _controller(storage: storage, publicSource: source);
      await controller.refreshReleaseHistory();
      final valid = controller.state.releaseHistory.single;
      final forged = AppReleaseInfo(
        tagName: valid.tagName,
        version: valid.version,
        name: valid.name,
        asset: AppReleaseAsset(
          name: valid.asset.name,
          apiUrl: valid.asset.apiUrl,
          publicUrl: 'https://example.com/forged.apk',
          size: valid.asset.size,
        ),
      );
      await controller.installReleaseFromHistory(forged);
      expect(controller.state.phase, AppUpdatePhase.error);
      expect(source.downloadCalls, 0);
    });

    test('deletes an APK rejected by compatibility inspection', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp('bad-compat-');
      addTearDown(() => directory.delete(recursive: true));
      final source = _MemoryReleaseSource('1.0.2');
      final controller = _controller(
        storage: storage,
        publicSource: source,
        cache: directory,
        inspector: (_) async => const ApkCompatibilityInfo(
          compatible: false,
          issues: ['Unsupported ABI.'],
          packageName: 'dev.animetv.anime_tv',
          versionCode: 410001,
          versionName: '1.0.2',
        ),
      );

      await controller.checkForUpdates();

      expect(controller.state.phase, AppUpdatePhase.error);
      expect(controller.state.message, contains('not compatible'));
      expect(
        File(
          '${directory.path}${Platform.pathSeparator}updates${Platform.pathSeparator}TetoTV-v1.0.2-universal.apk',
        ).existsSync(),
        isFalse,
      );
    });

    test(
      'shows structured Android downgrade details after APK inspection',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'inspected-downgrade-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource('1.0.2');
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
          inspector: (_) async => const ApkCompatibilityInfo(
            compatible: false,
            issues: ['Target build is lower.'],
            issueCodes: ['version_downgrade'],
            packageName: 'dev.animetv.anime_tv',
            versionCode: 410007,
            versionName: '1.0.2',
            installedVersionCode: 410008,
            installedVersionName: '2.0.31',
            signerMatches: true,
          ),
        );

        await controller.checkForUpdates();

        expect(source.downloadCalls, 1);
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.message, contains('target build 410007'));
        expect(controller.state.message, contains('installed build 410008'));
        expect(controller.state.message, contains('cannot bypass'));
        expect(
          File(
            '${directory.path}${Platform.pathSeparator}updates${Platform.pathSeparator}TetoTV-v1.0.2-universal.apk',
          ).existsSync(),
          isFalse,
        );
      },
    );

    test(
      'deletes an APK whose inspected version does not match the release',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'wrong-version-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final controller = _controller(
          storage: storage,
          publicSource: _MemoryReleaseSource('1.0.2'),
          cache: directory,
          inspector: (_) async => const ApkCompatibilityInfo(
            compatible: true,
            issues: [],
            packageName: 'dev.animetv.anime_tv',
            versionCode: 410001,
            versionName: '9.9.9',
          ),
        );
        await controller.checkForUpdates();
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.message, contains('selected release version'));
      },
    );

    test(
      'deletes an APK that fails the optional GitHub SHA-256 digest',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp('bad-digest-');
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource(
          '1.0.2',
          digest: List.filled(64, '0').join(),
        );
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
        );
        await controller.checkForUpdates();
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.message, contains('integrity check'));
        final file = File(
          '${directory.path}${Platform.pathSeparator}updates${Platform.pathSeparator}'
          'TetoTV-v1.0.2-universal.apk',
        );
        expect(file.existsSync(), isFalse);
      },
    );

    test(
      'rejects an APK with a different internal build than the release metadata',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'wrong-release-build-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final controller = _controller(
          storage: storage,
          publicSource: _MemoryReleaseSource(
            '1.0.2',
            androidVersionCodes: {'1.0.2': 410010},
          ),
          cache: directory,
          inspector: (_) async => const ApkCompatibilityInfo(
            compatible: true,
            issues: [],
            packageName: 'dev.animetv.anime_tv',
            versionCode: 410009,
            versionName: '1.0.2',
          ),
        );
        await controller.checkForUpdates();
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.message, contains('build code'));
        expect(controller.state.downloadedPath, isNull);
        expect(directory.listSync(recursive: true).whereType<File>(), isEmpty);
      },
    );

    test('accepts a matching SHA-256 digest', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp('good-digest-');
      addTearDown(() => directory.delete(recursive: true));
      final digest = sha256.convert(_MemoryReleaseSource.payload).toString();
      final controller = _controller(
        storage: storage,
        publicSource: _MemoryReleaseSource('1.0.2', digest: digest),
        cache: directory,
      );
      await controller.checkForUpdates();
      expect(controller.state.phase, AppUpdatePhase.ready);
    });

    test(
      'shows release notes only after the target version is installed',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final directory = await Directory.systemTemp.createTemp(
          'release-notes-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource('1.0.2', notes: 'Public notes');
        final downloading = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
        );
        await downloading.checkForUpdates();
        expect(await downloading.takeInstalledReleaseNotes(), isNull);

        final installed = _controller(
          storage: storage,
          publicSource: source,
          currentVersion: () async => '1.0.2+410001',
        );
        expect(await installed.takeInstalledReleaseNotes(), 'Public notes');
        expect(await installed.takeInstalledReleaseNotes(), isNull);
      },
    );

    test(
      'pending release notes follow installed build codes across renumbering',
      () async {
        for (final scenario in [
          (target: '2.0.79+410056', installed: '1.0.78+410057', show: true),
          (target: '1.0.78+410057', installed: '2.0.79+410056', show: false),
          (target: '1.0.78+410057', installed: '1.0.78+410057', show: true),
          (target: '1.0.78+410057', installed: '1.0+410057', show: false),
        ]) {
          FlutterSecureStorage.setMockInitialValues({
            pendingReleaseNotesVersionStorageKey: scenario.target,
            pendingReleaseNotesStorageKey: 'New version numbering',
          });
          final controller = _controller(
            storage: storage,
            publicSource: _MemoryReleaseSource('1.0'),
            currentVersion: () async => scenario.installed,
          );
          expect(
            await controller.takeInstalledReleaseNotes(),
            scenario.show ? 'New version numbering' : isNull,
          );
          if (scenario.show) {
            expect(await controller.takeInstalledReleaseNotes(), isNull);
          }
          controller.dispose();
        }
      },
    );

    test('automatic checks preserve throttling and do not install', () async {
      final now = DateTime.now().toUtc();
      FlutterSecureStorage.setMockInitialValues({
        lastAutomaticUpdateCheckStorageKey: now.toIso8601String(),
      });
      final source = _MemoryReleaseSource('1.0.2');
      var installs = 0;
      final controller = _controller(
        storage: storage,
        publicSource: source,
        installer: (_) async {
          installs++;
          return 'launched';
        },
      );
      await controller.checkForUpdates(automatic: true);
      expect(source.latestCalls, 0);
      expect(installs, 0);
    });

    test(
      'foreground polling discovers updates without downloading them',
      () async {
        final source = _MemoryReleaseSource('1.0.2');
        final controller = _controller(storage: storage, publicSource: source);

        await controller.checkForUpdates(
          automatic: true,
          downloadAvailable: false,
        );

        expect(source.latestCalls, 1);
        expect(source.downloadCalls, 0);
        expect(controller.state.phase, AppUpdatePhase.available);
        expect(controller.state.release?.version, '1.0.2');

        await controller.checkForUpdates(
          automatic: true,
          downloadAvailable: false,
        );
        expect(source.latestCalls, 1, reason: 'the automatic throttle is kept');
      },
    );

    test(
      'foreground polling still discovers updates when auto-download is off',
      () async {
        final source = _MemoryReleaseSource('1.0.2');
        final controller = _controller(storage: storage, publicSource: source);
        await controller.setAutomaticUpdates(false);

        await controller.checkForUpdates(automatic: true);

        expect(source.latestCalls, 1);
        expect(source.downloadCalls, 0);
        expect(controller.state.phase, AppUpdatePhase.available);
        expect(controller.state.release?.version, '1.0.2');
        expect(controller.state.automaticUpdates, isFalse);
      },
    );

    test('foreground polling downloads when auto-download is on', () async {
      final directory = await Directory.systemTemp.createTemp(
        'automatic-update-download-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final source = _MemoryReleaseSource('1.0.2');
      final controller = _controller(
        storage: storage,
        publicSource: source,
        cache: directory,
      );

      await controller.checkForUpdates(automatic: true);

      expect(source.latestCalls, 1);
      expect(source.downloadCalls, 1);
      expect(controller.state.phase, AppUpdatePhase.ready);
      expect(controller.state.downloadedPath, isNotNull);
    });

    test('automatic polling preserves an update already downloaded', () async {
      final directory = await Directory.systemTemp.createTemp(
        'ready-update-poll-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final source = _MemoryReleaseSource('1.0.2');
      final controller = _controller(
        storage: storage,
        publicSource: source,
        cache: directory,
      );
      await controller.checkForUpdates();
      final downloadedPath = controller.state.downloadedPath;
      expect(controller.state.phase, AppUpdatePhase.ready);
      expect(source.downloadCalls, 1);

      await controller.checkForUpdates(
        automatic: true,
        downloadAvailable: false,
      );

      expect(source.latestCalls, 2);
      expect(source.downloadCalls, 1);
      expect(controller.state.phase, AppUpdatePhase.ready);
      expect(controller.state.downloadedPath, downloadedPath);
    });

    test('a newer remote release supersedes an older ready update', () async {
      final directory = await Directory.systemTemp.createTemp(
        'newer-ready-update-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final source = _MemoryReleaseSource('1.0.2');
      final controller = _controller(
        storage: storage,
        publicSource: source,
        cache: directory,
      );
      await controller.checkForUpdates();
      final olderPath = controller.state.downloadedPath;
      expect(olderPath, contains('v1.0.2'));

      source.version = '1.0.3';
      await controller.checkForUpdates(automatic: true);

      expect(source.latestCalls, 2);
      expect(source.downloadCalls, 2);
      expect(source.downloadedVersions, ['1.0.2', '1.0.3']);
      expect(controller.state.phase, AppUpdatePhase.ready);
      expect(controller.state.release?.version, '1.0.3');
      expect(controller.state.downloadedPath, contains('v1.0.3'));
      expect(controller.state.downloadedPath, isNot(olderPath));
    });

    test(
      'polling preserves a matching downloaded APK after installer failure',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'installer-error-update-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final source = _MemoryReleaseSource('1.0.2');
        final controller = _controller(
          storage: storage,
          publicSource: source,
          cache: directory,
          installer: (_) async => throw StateError('installer unavailable'),
        );
        await controller.checkForUpdates();
        final downloadedPath = controller.state.downloadedPath;
        await controller.installDownloadedUpdate();
        expect(controller.state.phase, AppUpdatePhase.error);
        expect(controller.state.downloadedPath, downloadedPath);

        await controller.checkForUpdates(
          automatic: true,
          downloadAvailable: false,
        );

        expect(source.latestCalls, 2);
        expect(source.downloadCalls, 1);
        expect(controller.state.phase, AppUpdatePhase.ready);
        expect(controller.state.message, contains('ready to install'));
        expect(controller.state.downloadedPath, downloadedPath);
        expect(File(downloadedPath!).existsSync(), isTrue);
      },
    );

    test('future automatic-check timestamps do not suppress retries', () async {
      FlutterSecureStorage.setMockInitialValues({
        lastAutomaticUpdateCheckStorageKey: DateTime.now()
            .toUtc()
            .add(const Duration(days: 1))
            .toIso8601String(),
      });
      final source = _MemoryReleaseSource('1.0.1');
      final controller = _controller(
        storage: storage,
        publicSource: source,
        currentVersion: () async => '1.0.1+410001',
      );
      await controller.checkForUpdates(automatic: true);
      expect(source.latestCalls, 1);
      expect(controller.state.phase, AppUpdatePhase.upToDate);
    });
  });
}

String? _authorization(RequestOptions? request) {
  if (request == null) return null;
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == HttpHeaders.authorizationHeader) {
      return entry.value?.toString();
    }
  }
  return null;
}

Dio _releaseDiscoveryDio(
  Map<String, dynamic> latest,
  List<Map<String, dynamic>> history,
  List<RequestOptions> requests,
) => Dio()
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: HttpStatus.ok,
            data: options.path.endsWith('/latest') ? latest : history,
          ),
        );
      },
    ),
  );

Dio _metadataDio(
  Map<String, dynamic> Function(RequestOptions options) response,
) => Dio()
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response<Map<String, dynamic>>(
          requestOptions: options,
          statusCode: HttpStatus.ok,
          data: response(options),
        ),
      ),
    ),
  );

Dio _listMetadataDio(
  List<Map<String, dynamic>> Function(RequestOptions options) response,
) => Dio()
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response<List<dynamic>>(
          requestOptions: options,
          statusCode: HttpStatus.ok,
          data: response(options),
        ),
      ),
    ),
  );

Map<String, dynamic> _githubRelease(
  String version, {
  required String repository,
  bool draft = false,
  bool prerelease = false,
  String? publishedAt = '2026-08-16T19:24:30Z',
  String? createdAt,
  String? body,
}) => <String, dynamic>{
  'tag_name': 'v$version',
  'name': 'TetoTV $version',
  'body': body ?? 'Notes for $version',
  'draft': draft,
  'prerelease': prerelease,
  'published_at': ?publishedAt,
  'created_at': ?createdAt,
  'assets': [
    _githubAsset(
      version: version,
      repository: repository,
      name: 'TetoTV-v$version-universal.apk',
      id: 1,
    ),
  ],
};

Map<String, dynamic> _githubAsset({
  required String version,
  required String repository,
  required String name,
  required int id,
}) => <String, dynamic>{
  'name': name,
  'url': 'https://api.github.com/repos/$repository/releases/assets/$id',
  'browser_download_url':
      'https://github.com/$repository/releases/download/v$version/$name',
  'size': 2 * 1024 * 1024,
  'content_type': 'application/vnd.android.package-archive',
};

const _directRelease = AppReleaseInfo(
  tagName: 'v1.0.2',
  version: '1.0.2',
  name: 'TetoTV 1.0.2',
  asset: AppReleaseAsset(
    name: 'TetoTV-v1.0.2-universal.apk',
    apiUrl:
        'https://api.github.com/repos/LindersOSX/TetoTV-Public/releases/assets/1',
    publicUrl:
        'https://github.com/LindersOSX/TetoTV-Public/releases/download/'
        'v1.0.2/TetoTV-v1.0.2-universal.apk',
    size: 4,
  ),
);

class _DownloadAdapter implements HttpClientAdapter {
  _DownloadAdapter({this.redirectLocation});

  final String? redirectLocation;
  final payload = const [1, 2, 3, 4];
  final uris = <Uri>[];
  final authorizations = <String?>[];
  final followRedirects = <bool>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    uris.add(options.uri);
    authorizations.add(_authorization(options));
    followRedirects.add(options.followRedirects);
    if (redirectLocation != null && uris.length == 1) {
      return ResponseBody.fromBytes(
        const [],
        HttpStatus.found,
        headers: {
          HttpHeaders.locationHeader: [redirectLocation!],
          Headers.contentLengthHeader: ['0'],
        },
      );
    }
    return ResponseBody.fromBytes(
      payload,
      HttpStatus.ok,
      headers: {
        Headers.contentLengthHeader: [payload.length.toString()],
        Headers.contentTypeHeader: ['application/vnd.android.package-archive'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _MemoryReleaseSource implements AppReleaseSource {
  _MemoryReleaseSource(
    this.version, {
    this.historyVersions,
    this.androidVersionCodes = const {},
    this.digest,
    this.notes = '',
  });

  static final List<int> payload = List<int>.filled(1024 * 1024, 7);

  String version;
  final List<String>? historyVersions;
  final Map<String, int> androidVersionCodes;
  final String? digest;
  final String notes;
  int latestCalls = 0;
  int downloadCalls = 0;
  bool progressEmitted = false;
  final downloadedVersions = <String>[];

  AppReleaseInfo _release(String value) => AppReleaseInfo(
    tagName: 'v$value',
    version: value,
    name: 'TetoTV $value',
    notes: notes,
    androidVersionCode: androidVersionCodes[value],
    asset: AppReleaseAsset(
      name: 'TetoTV-v$value-universal.apk',
      apiUrl: 'https://api.github.com/assets/$value',
      publicUrl: 'https://example.com/TetoTV-v$value-universal.apk',
      size: payload.length,
      sha256Digest: digest,
    ),
  );

  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async {
    latestCalls++;
    return _release(version);
  }

  @override
  Future<List<AppReleaseInfo>> history({
    required List<String> deviceAbis,
  }) async {
    return (historyVersions ?? [version]).map(_release).toList(growable: false);
  }

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) async {
    downloadCalls++;
    downloadedVersions.add(release.version);
    await File(destination).writeAsBytes(payload, flush: true);
    onProgress(payload.length ~/ 2, payload.length);
    onProgress(payload.length, payload.length);
    progressEmitted = true;
  }
}

AppUpdateController _controller({
  required FlutterSecureStorage storage,
  required AppReleaseSource publicSource,
  AppReleaseSource? betaSource,
  Future<String> Function()? currentVersion,
  Directory? cache,
  Future<String> Function(String path)? installer,
  Future<ApkCompatibilityInfo> Function(String path)? inspector,
  DateTime Function()? now,
}) => AppUpdateController(
  storage,
  publicSource,
  currentVersion ?? () async => '1.0.1+410000',
  () async => const ['arm64-v8a', 'armeabi-v7a'],
  () async => cache ?? Directory.systemTemp,
  installer ?? (_) async => 'launched',
  betaReleaseSource: betaSource,
  apkInspector: inspector,
  now: now,
);

class _FailedReleaseSource extends _MemoryReleaseSource {
  _FailedReleaseSource() : super('1.0.2');
  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async {
    latestCalls++;
    final options = RequestOptions(
      path:
          'https://api.github.com/repos/LindersOSX/TetoTV-Public/releases/latest',
    );
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<Object?>(requestOptions: options, statusCode: 403),
    );
  }
}
