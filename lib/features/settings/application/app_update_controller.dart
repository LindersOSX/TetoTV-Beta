import 'dart:io';
import 'dart:async';
import 'package:anime_tv/core/diagnostics/anonymous_crash_reporter.dart';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/features/settings/data/windows_update_release_source.dart';
import 'package:anime_tv/features/settings/data/update_request_guard.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

const _legacyGithubUpdateTokenStorageKey = 'github_update_token';
const _legacyBetaUpdateAccessKeyStorageKey = 'beta_update_access_key';
const automaticUpdatesStorageKey = 'automatic_app_updates';
const lastAutomaticUpdateCheckStorageKey = 'last_automatic_update_check';
const lastAutomaticUpdateAttemptStorageKey = 'last_automatic_update_attempt';
const pendingReleaseNotesVersionStorageKey = 'pending_release_notes_version';
const pendingReleaseNotesStorageKey = 'pending_release_notes';
const updateChannelStorageKey = 'app_update_channel';
const developerModeStorageKey = 'settings_developer_mode';
const tetoTvPublicReleaseRepository = 'LindersOSX/TetoTV-Public';
const tetoTvBetaReleaseRepository = 'LindersOSX/TetoTV-Beta';
const maxPublicReleaseAssetBytes = 300 * 1024 * 1024;
const maxUpdateReleaseHistory = 20;
const maxAndroidVersionCode = 2100000000;

// Public releases restarted at 1.0.0 with a higher Android versionCode. The
// pre-Public builds reached a larger user-facing SemVer (for example,
// 1.11.33), so SemVer alone incorrectly treats the first Public APK as a
// downgrade. Keep this boundary fixed: it is a one-way migration marker, not
// a general license to install older APKs.
const firstPublicReleaseVersionCode = 410001;
// Visible Beta numbering changes from 2.x.y to 1.x.y at this signed build.
// Keep the Android code increasing; older three-part Public names remain
// distinguishable by their pre-migration build code.
const firstRenumberedBetaVersionCode = 410057;
// Temporary legacy-compatible release. Do not infer bridge behavior from an
// arbitrary 2.x display name or a release's revision suffix.
const temporaryBetaBridgeVersion = '2.0.80';
const temporaryBetaBridgeVersionCode = 410060;
const betaBridgeFollowupCheckStorageKey = 'beta_bridge_followup_checked_410060';

bool isTemporaryBetaBridgeBuild(String version) =>
    normalizeAppVersion(version).split('+').first ==
        temporaryBetaBridgeVersion &&
    appVersionCode(version) == temporaryBetaBridgeVersionCode;

final appUpdateControllerProvider =
    StateNotifierProvider<AppUpdateController, AppUpdateState>((ref) {
      final bridge = AndroidTvBridge.instance;
      final storage = ref.watch(secureStorageProvider);
      final github = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 15),
        ),
      );
      github.interceptors.add(
        UpdateRequestGuard(
          readCooldown: () =>
              storage.read(key: updateRequestCooldownStorageKey),
          writeCooldown: (value) =>
              storage.write(key: updateRequestCooldownStorageKey, value: value),
        ),
      );
      final controller = AppUpdateController(
        storage,
        PlatformCapabilities.windows
            ? WindowsUpdateReleaseSource(
                github,
                repository: tetoTvPublicReleaseRepository,
                channel: AppUpdateChannel.public,
              )
            : GitHubAppReleaseSource(
                github,
                repository: tetoTvPublicReleaseRepository,
                channel: AppUpdateChannel.public,
                channelName: 'Public',
              ),
        () async {
          final version = await bridge.getAppVersion();
          if (version.code <= 0 || version.name.contains('+')) {
            return version.name;
          }
          return '${version.name}+${version.code}';
        },
        () async => (await bridge.getDeviceProfile()).abis,
        PlatformCapabilities.windows
            ? getApplicationCacheDirectory
            : getTemporaryDirectory,
        bridge.installApk,
        betaReleaseSource: PlatformCapabilities.windows
            ? WindowsUpdateReleaseSource(
                github,
                repository: tetoTvBetaReleaseRepository,
                channel: AppUpdateChannel.beta,
              )
            : GitHubAppReleaseSource(
                github,
                repository: tetoTvBetaReleaseRepository,
                channel: AppUpdateChannel.beta,
                channelName: 'Beta',
                allowPrerelease: true,
              ),
        apkInspector: bridge.inspectApk,
        automaticCheckInterval: const Duration(minutes: 5),
      );
      Future.microtask(controller.load);
      return controller;
    });

/// Whether the installed APK belongs to the signed Beta family (1.x.y or 2.x.y).
/// This deliberately ignores the selected update channel: selecting Beta from
/// a Public APK must not activate Beta-only runtime behavior before install.
final isInstalledBetaBuildProvider = Provider<bool>(
  (ref) => installedBetaRuntimeFeaturesEnabled(
    ref.watch(appUpdateControllerProvider).currentVersion,
    isDebugBuild: kDebugMode,
  ),
);

bool installedBetaRuntimeFeaturesEnabled(
  String version, {
  required bool isDebugBuild,
}) =>
    !isDebugBuild &&
    installedAppUpdateChannel(version) == AppUpdateChannel.beta;

enum AppUpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  ready,
  installing,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.loaded = false,
    this.phase = AppUpdatePhase.idle,
    this.currentVersion = '…',
    this.latestVersion,
    this.release,
    this.downloadedPath,
    this.message,
    this.progress = 0,
    this.automaticUpdates = true,
    this.updateChannel = AppUpdateChannel.public,
    this.developerMode = false,
    this.releaseHistory = const [],
    this.releaseHistoryLoading = false,
    this.installWhenReady = false,
  });

  /// Whether the persisted update and Developer Mode preferences are ready.
  ///
  /// Runtime-only destinations must remain hidden until this becomes true so
  /// a fresh frame cannot briefly expose developer features while storage is
  /// still loading.
  final bool loaded;
  final AppUpdatePhase phase;
  final String currentVersion;
  final String? latestVersion;
  final AppReleaseInfo? release;
  final String? downloadedPath;
  final String? message;
  final double progress;
  final bool automaticUpdates;
  final AppUpdateChannel updateChannel;
  final bool developerMode;
  final List<AppReleaseInfo> releaseHistory;
  final bool releaseHistoryLoading;

  /// Session-only consent for this exact verified release, never a background
  /// download preference or a request that survives restart/channel changes.
  final bool installWhenReady;

  bool get isBusy =>
      phase == AppUpdatePhase.checking ||
      phase == AppUpdatePhase.downloading ||
      phase == AppUpdatePhase.installing;

  bool get publishedReleaseIsSuperseded =>
      release != null &&
      isSupersededAppRelease(
        currentVersion: currentVersion,
        releaseVersion: release!.version,
        releaseVersionCode: release!.androidVersionCode,
        channel: updateChannel,
      );

  AppUpdateState copyWith({
    bool? loaded,
    AppUpdatePhase? phase,
    String? currentVersion,
    Object? latestVersion = _notProvided,
    Object? release = _notProvided,
    Object? downloadedPath = _notProvided,
    Object? message = _notProvided,
    double? progress,
    bool? automaticUpdates,
    AppUpdateChannel? updateChannel,
    bool? developerMode,
    List<AppReleaseInfo>? releaseHistory,
    bool? releaseHistoryLoading,
    bool? installWhenReady,
  }) {
    return AppUpdateState(
      loaded: loaded ?? this.loaded,
      phase: phase ?? this.phase,
      currentVersion: currentVersion ?? this.currentVersion,
      latestVersion: identical(latestVersion, _notProvided)
          ? this.latestVersion
          : latestVersion as String?,
      release: identical(release, _notProvided)
          ? this.release
          : release as AppReleaseInfo?,
      downloadedPath: identical(downloadedPath, _notProvided)
          ? this.downloadedPath
          : downloadedPath as String?,
      message: identical(message, _notProvided)
          ? this.message
          : message as String?,
      progress: progress ?? this.progress,
      automaticUpdates: automaticUpdates ?? this.automaticUpdates,
      updateChannel: updateChannel ?? this.updateChannel,
      developerMode: developerMode ?? this.developerMode,
      releaseHistory: releaseHistory ?? this.releaseHistory,
      releaseHistoryLoading:
          releaseHistoryLoading ?? this.releaseHistoryLoading,
      installWhenReady: installWhenReady ?? this.installWhenReady,
    );
  }
}

enum AppUpdateChannel { public, beta }

// Pre-launch Public tests use two-part 0.x names (starting at 0.1).
// They are real Public variants, not arbitrary SemVer prereleases or Beta tags.
// In particular 0.0.1 must remain excluded: its shape cannot identify this app.
bool _isShortPublicAppVersion(String version) =>
    RegExp(
      r'^1\.\d+$',
    ).hasMatch(normalizeAppVersion(version).split('+').first) ||
    RegExp(r'^[vV]?0\.[1-9]\d*(?:\+[1-9]\d*)?$').hasMatch(version.trim());

extension AppUpdateChannelLabel on AppUpdateChannel {
  String get displayName => switch (this) {
    AppUpdateChannel.public => 'Public',
    AppUpdateChannel.beta => 'Beta',
  };

  String get description => switch (this) {
    AppUpdateChannel.public => 'Stable releases from the public release page',
    AppUpdateChannel.beta => '1.x.x preview builds from the Beta release page',
  };

  String versionLabel(String version) =>
      this == AppUpdateChannel.beta ? '$version Beta' : version;

  // Repository identity stays the authority for release metadata. Retain
  // historical three-part Public and 2.x Beta releases in their own feeds.
  bool acceptsReleaseVersion(String version, {int? androidVersionCode}) {
    final core = normalizeAppVersion(version).split('+').first;
    final code = androidVersionCode ?? appVersionCode(version);
    return switch (this) {
      AppUpdateChannel.public =>
        _isShortPublicAppVersion(version) ||
            (RegExp(r'^1\.\d+\.\d+$').hasMatch(core) &&
                (code == null || code < firstRenumberedBetaVersionCode)),
      AppUpdateChannel.beta =>
        RegExp(r'^2\.\d+\.\d+$').hasMatch(core) ||
            (RegExp(r'^1\.\d+\.\d+$').hasMatch(core) &&
                (code == null || code >= firstRenumberedBetaVersionCode)),
    };
  }
}

AppUpdateChannel? installedAppUpdateChannel(String version) {
  final core = normalizeAppVersion(version).split('+').first;
  if (RegExp(r'^2\.\d+\.\d+$').hasMatch(core)) {
    return AppUpdateChannel.beta;
  }
  if (_isShortPublicAppVersion(version)) return AppUpdateChannel.public;
  if (RegExp(r'^1\.\d+\.\d+$').hasMatch(core)) {
    final code = appVersionCode(version);
    return code != null && code < firstRenumberedBetaVersionCode
        ? AppUpdateChannel.public
        : AppUpdateChannel.beta;
  }
  return null;
}

String? appVersionNumberingNotice(String version) {
  final core = normalizeAppVersion(version).split('+').first;
  if (isTemporaryBetaBridgeBuild(version)) {
    return 'This compatibility update prepares automatic updates to 1.x.x Beta. '
        'Your accounts and settings are kept. Android may ask you to approve '
        'the next installation.';
  }
  if (core == '1.0.81' &&
      installedAppUpdateChannel(version) == AppUpdateChannel.beta) {
    return 'New version numbering: 1.x.x Beta replaces 2.x.x. This is a newer '
        'update, not an older release. Your accounts and settings are kept.';
  }
  if (core == '2.0.79') {
    return 'Version numbering is changing. This transition update prepares '
        'automatic updates to 1.0.80 Beta next. It will be a newer update, '
        'not an older release. Public versions use 1.x; Beta versions use 1.x.x.';
  }
  if (core != '1.0.80' ||
      installedAppUpdateChannel(version) != AppUpdateChannel.beta) {
    return null;
  }
  return 'New version numbering: 1.0.80 Beta follows the 2.0.79 transition update. '
      'This is the newer update, not an older release. '
      'Public versions use 1.x; Beta versions use 1.x.x.';
}

/// Restores an explicit channel choice, otherwise follows the family of the
/// installed APK. This matters for a newly installed Beta APK: secure storage
/// is empty on first launch, but checking Public would offer the lower-code
/// Public build and only fail after downloading it.
AppUpdateChannel resolveAppUpdateChannel({
  required String? storedValue,
  required String installedVersion,
}) {
  for (final channel in AppUpdateChannel.values) {
    if (storedValue == channel.name) return channel;
  }
  return installedAppUpdateChannel(installedVersion) ?? AppUpdateChannel.public;
}

const _notProvided = Object();

class AppReleaseAsset {
  const AppReleaseAsset({
    required this.name,
    required this.apiUrl,
    required this.publicUrl,
    required this.size,
    this.sha256Digest,
  });

  final String name;
  final String apiUrl;
  final String publicUrl;
  final int size;
  final String? sha256Digest;
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.asset,
    this.notes = '',
    this.releasedAtUtc,
    this.androidVersionCode,
  });

  final String tagName;
  final String version;
  final String name;
  final AppReleaseAsset asset;
  final String notes;

  /// Android's monotonic package build number when the release publishes it.
  ///
  /// This is optional for older GitHub releases. The downloaded APK remains
  /// the final authority and is always inspected before Android's installer is
  /// opened.
  final int? androidVersionCode;

  /// The date GitHub published this release, normalized to UTC.
  ///
  /// Older or malformed API payloads can omit a trustworthy date, so this is
  /// nullable instead of substituting an epoch that would mislead the user.
  final DateTime? releasedAtUtc;
}

abstract class AppReleaseSource {
  Future<AppReleaseInfo> latest({required List<String> deviceAbis});

  Future<List<AppReleaseInfo>> history({
    required List<String> deviceAbis,
  }) async => [await latest(deviceAbis: deviceAbis)];

  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  });
}

class GitHubAppReleaseSource implements AppReleaseSource {
  GitHubAppReleaseSource(
    this._dio, {
    this.repository = tetoTvPublicReleaseRepository,
    this.releaseMajor = 1,
    this.channel,
    this.channelName = 'Public',
    this.allowPrerelease = false,
  });

  final Dio _dio;
  final String repository;
  final int releaseMajor;
  final AppUpdateChannel? channel;
  final String channelName;
  final bool allowPrerelease;

  bool _acceptsTag(String tag, {int? androidVersionCode}) {
    final match = RegExp(
      r'^[vV](\d+\.\d+(?:\.\d+)?)(?:-r([1-9][0-9]*))?$',
    ).firstMatch(tag);
    if (match == null) return false;
    final version = match.group(1)!;
    final isBeta =
        channel == AppUpdateChannel.beta ||
        (channel == null && releaseMajor == 2);
    // Revision tags identify distinct GitHub releases, not Android versions.
    // Keep this narrowly Beta-only; arbitrary suffixes/companion tags remain
    // excluded, and the APK's increasing build code still decides precedence.
    if (match.group(2) != null &&
        (!isBeta || !RegExp(r'^[12]\.\d+\.\d+$').hasMatch(version))) {
      return false;
    }
    return channel?.acceptsReleaseVersion(
          version,
          androidVersionCode: androidVersionCode,
        ) ??
        appVersionMajor(version) == releaseMajor;
  }

  @override
  Future<AppReleaseInfo> latest({required List<String> deviceAbis}) async {
    final response = await _latestResponse();
    final data = response.data;
    if (data == null) throw StateError('GitHub returned an empty release.');
    final latest = _parseCompletedRelease(data, deviceAbis);
    if (channel != AppUpdateChannel.beta ||
        appVersionMajor(latest.version) != 2) {
      return latest;
    }
    // GitHub's auto-selected Latest can remain on 2.x after the visible reset.
    // Inspect a bounded page in the same repository, never an alternate feed.
    // Build codes outrank names; dates only discover an unverified candidate.
    var selected = latest;
    try {
      final response = await _dio.get<List<dynamic>>(
        'https://api.github.com/repos/$repository/releases',
        queryParameters: const {'per_page': maxUpdateReleaseHistory},
        options: Options(headers: _headers('application/vnd.github+json')),
      );
      final entries = response.data;
      if (entries == null || entries.length > maxUpdateReleaseHistory) {
        return latest;
      }
      for (final raw in entries.whereType<Map>()) {
        final item = raw.cast<String, dynamic>();
        final tag = _optionalString(item['tag_name']);
        if (item['draft'] == true ||
            (!allowPrerelease && item['prerelease'] == true) ||
            tag == null ||
            !_acceptsTag(tag) ||
            appVersionMajor(tag) != 1 ||
            compareAppVersions(tag, '1.0.80') < 0) {
          continue;
        }
        try {
          final candidate = _parseCompletedRelease(item, deviceAbis);
          final candidateCode = candidate.androidVersionCode;
          final selectedCode = selected.androidVersionCode;
          final newer = candidateCode != null && selectedCode != null
              ? candidateCode > selectedCode
              : (selectedCode == null ||
                        selectedCode < firstRenumberedBetaVersionCode) &&
                    candidate.releasedAtUtc != null &&
                    selected.releasedAtUtc != null &&
                    candidate.releasedAtUtc!.isAfter(selected.releasedAtUtc!) &&
                    (appVersionMajor(selected.version) == 2 ||
                        compareAppVersions(
                              candidate.version,
                              selected.version,
                            ) >
                            0);
          if (newer) selected = candidate;
        } catch (_) {
          // Companion, malformed, or incompatible entries cannot replace a
          // strictly validated Latest release or bypass asset URL checks.
        }
      }
    } catch (_) {
      // Supplemental discovery must not break an otherwise valid feed.
    }
    return selected;
  }

  @override
  Future<List<AppReleaseInfo>> history({
    required List<String> deviceAbis,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      'https://api.github.com/repos/$repository/releases',
      queryParameters: const {'per_page': maxUpdateReleaseHistory},
      options: Options(headers: _headers('application/vnd.github+json')),
    );
    final data = response.data;
    if (data == null || data.length > maxUpdateReleaseHistory) {
      throw FormatException('GitHub returned invalid release history.');
    }
    final releases = <AppReleaseInfo>[];
    for (final raw in data.whereType<Map>()) {
      final item = raw.cast<String, dynamic>();
      if (item['draft'] == true ||
          (!allowPrerelease && item['prerelease'] == true)) {
        continue;
      }
      final tag = _optionalString(item['tag_name']);
      // A repository can also publish companion artifacts under tags such as
      // `v2.0.54-compliance`. Those are valid GitHub releases, but they are not
      // installable app versions. Filter them before strict release parsing so
      // one companion entry cannot make the complete history picker disappear.
      if (tag == null || !_acceptsTag(tag)) {
        continue;
      }
      try {
        releases.add(_parseCompletedRelease(item, deviceAbis));
      } on FormatException {
        // One retired, malformed or incompatible release must not hide the
        // other releases. Latest/download validation remains strict.
      } on StateError {
        // Releases without a usable APK are not Android history entries.
      }
    }
    _sortReleaseHistory(releases);
    return releases;
  }

  AppReleaseInfo _parseCompletedRelease(
    Map<String, dynamic> data,
    List<String> deviceAbis,
  ) {
    if (data['draft'] == true ||
        (!allowPrerelease && data['prerelease'] == true)) {
      throw FormatException('$channelName update is not a completed release.');
    }
    final tag = _requiredString(data['tag_name'], 'release tag');
    if (!_acceptsTag(
      tag,
      androidVersionCode: _parseAndroidVersionCodeMetadata(
        data['body'] as String? ?? '',
      ),
    )) {
      throw FormatException('$channelName update has an invalid release tag.');
    }
    final expectedAssetName = 'TetoTV-$tag-universal.apk';
    final candidates = (data['assets'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => item.cast<String, dynamic>())
        .where((item) => _isSafeApkName(item['name']))
        .toList(growable: false);
    final exact = candidates
        .where((item) => item['name'] == expectedAssetName)
        .toList(growable: false);
    if (exact.length > 1) {
      throw FormatException(
        'The latest $channelName release has duplicate canonical APKs.',
      );
    }
    final universal = candidates
        .where((item) => _isUniversalApkName(item['name']))
        .toList(growable: false);
    if (exact.isEmpty && universal.length > 1) {
      throw FormatException(
        'The latest $channelName release has ambiguous universal APKs.',
      );
    }
    final selected = exact.isNotEmpty
        ? exact
        : universal.isNotEmpty
        ? universal
        : candidates;
    final assets = selected
        .map((item) {
          final assetName = item['name'] as String? ?? '';
          final contentType = (item['content_type'] as String? ?? '')
              .toLowerCase();
          if (contentType != 'application/vnd.android.package-archive' &&
              contentType != 'application/octet-stream') {
            throw FormatException(
              '$channelName update returned an invalid APK content type.',
            );
          }
          return AppReleaseAsset(
            name: assetName,
            apiUrl: item['url'] as String? ?? '',
            publicUrl: _trustedReleaseAssetUri(
              item['browser_download_url'] as String? ?? '',
              tag,
              assetName,
            ).toString(),
            size: (item['size'] as num?)?.toInt() ?? 0,
            sha256Digest: _parseSha256Digest(item['digest']),
          );
        })
        .where(
          (asset) =>
              asset.name.isNotEmpty &&
              asset.apiUrl.isNotEmpty &&
              asset.publicUrl.isNotEmpty &&
              asset.size >= 1024 * 1024 &&
              asset.size <= maxPublicReleaseAssetBytes,
        )
        .toList(growable: false);
    if (assets.isEmpty) {
      throw StateError(
        'The latest $channelName release has no compatible signed APK attached.',
      );
    }
    if (universal.isNotEmpty && assets.length != 1) {
      throw FormatException(
        'The latest $channelName release has ambiguous universal APKs.',
      );
    }
    if (universal.isEmpty && !_hasUnambiguousAbiFallback(assets, deviceAbis)) {
      throw FormatException(
        'The latest $channelName release has ambiguous device APKs.',
      );
    }
    final asset = selectApkAsset(assets, deviceAbis);
    final notes = data['body'] as String? ?? '';
    return AppReleaseInfo(
      tagName: tag,
      version: normalizeAppVersion(tag),
      name: data['name'] as String? ?? tag,
      asset: asset,
      notes: notes,
      releasedAtUtc: _parseGitHubReleaseDate(data),
      androidVersionCode: _parseAndroidVersionCodeMetadata(notes),
    );
  }

  @override
  Future<void> download({
    required AppReleaseInfo release,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) => _download(
    url: _trustedReleaseAssetUri(
      release.asset.publicUrl,
      release.tagName,
      release.asset.name,
    ).toString(),
    destination: destination,
    onProgress: onProgress,
  );

  Future<Response<Map<String, dynamic>>> _latestResponse() =>
      _dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/$repository/releases/latest',
        options: Options(headers: _headers('application/vnd.github+json')),
      );

  Uri _trustedReleaseAssetUri(String value, String tag, String assetName) {
    final repositoryParts = repository.split('/');
    if (repositoryParts.length != 2 ||
        repositoryParts.any(
          (part) => !RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(part),
        )) {
      throw FormatException('$channelName update repository is invalid.');
    }
    if (!_isSafeApkName(assetName) || !_acceptsTag(tag)) {
      throw FormatException('$channelName update asset identity is invalid.');
    }
    final uri = Uri.tryParse(value);
    final expectedPath =
        '/${repositoryParts[0]}/${repositoryParts[1]}/releases/download/'
        '$tag/$assetName';
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.path != expectedPath ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw FormatException(
        '$channelName update returned an untrusted APK download URL.',
      );
    }
    return uri;
  }

  bool _isUniversalApkName(Object? value) {
    return value is String &&
        _isSafeApkName(value) &&
        value.toLowerCase().endsWith('-universal.apk');
  }

  bool _isSafeApkName(Object? value) {
    return value is String &&
        value.length <= 160 &&
        path.basename(value) == value &&
        RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(value) &&
        value.toLowerCase().endsWith('.apk');
  }

  bool _hasUnambiguousAbiFallback(
    List<AppReleaseAsset> assets,
    List<String> deviceAbis,
  ) {
    if (assets.length == 1) return true;
    final normalizedAbis = deviceAbis.map((abi) => abi.toLowerCase());
    final markers = normalizedAbis.any((abi) => abi.contains('arm64'))
        ? const ['arm64-v8a', 'arm64']
        : normalizedAbis.any((abi) => abi.contains('armeabi'))
        ? const ['armeabi-v7a', 'fire-tv-32bit', 'arm32']
        : normalizedAbis.any((abi) => abi.contains('x86_64'))
        ? const ['x86_64']
        : const <String>[];
    if (markers.isEmpty) return false;
    return assets
            .where(
              (asset) => markers.any(
                (marker) => asset.name.toLowerCase().contains(marker),
              ),
            )
            .length ==
        1;
  }

  Future<void> _download({
    required String url,
    required String destination,
    required void Function(int received, int total) onProgress,
  }) async {
    var currentUri = Uri.parse(url);
    try {
      for (var redirectCount = 0; redirectCount <= 3; redirectCount++) {
        final response = await _dio.download(
          currentUri.toString(),
          destination,
          options: Options(
            headers: _headers('application/octet-stream'),
            followRedirects: false,
            maxRedirects: 0,
            validateStatus: (status) =>
                status == HttpStatus.ok || _isRedirectStatus(status),
            receiveTimeout: const Duration(minutes: 20),
          ),
          onReceiveProgress: onProgress,
          deleteOnError: true,
        );
        if (response.statusCode == HttpStatus.ok) return;
        if (redirectCount >= 3) {
          throw FormatException(
            '$channelName update download redirected too many times.',
          );
        }
        currentUri = _trustedGitHubAssetRedirectUri(
          response.headers.value(HttpHeaders.locationHeader),
        );
      }
      throw FormatException(
        '$channelName update download did not return an APK.',
      );
    } catch (_) {
      await _deleteUpdateFile(File(destination));
      rethrow;
    }
  }

  static bool _isRedirectStatus(int? status) =>
      status == HttpStatus.movedPermanently ||
      status == HttpStatus.found ||
      status == HttpStatus.seeOther ||
      status == HttpStatus.temporaryRedirect ||
      status == HttpStatus.permanentRedirect;

  Uri _trustedGitHubAssetRedirectUri(String? value) {
    final uri = value == null ? null : Uri.tryParse(value.trim());
    const trustedHosts = {
      'objects.githubusercontent.com',
      'release-assets.githubusercontent.com',
    };
    if (uri == null ||
        !uri.isAbsolute ||
        uri.scheme != 'https' ||
        !trustedHosts.contains(uri.host.toLowerCase()) ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.path.isEmpty ||
        uri.hasFragment) {
      throw FormatException(
        '$channelName update returned an untrusted download redirect.',
      );
    }
    return uri;
  }

  static Map<String, String> _headers(String accept) => {
    'Accept': accept,
    'X-GitHub-Api-Version': '2022-11-28',
    'User-Agent': 'TetoTV-AndroidTV-Updater',
  };
}

String _requiredString(Object? value, String field) {
  final result = _optionalString(value);
  if (result == null) throw FormatException('Missing update $field.');
  return result;
}

String? _optionalString(Object? value) {
  if (value is! String) return null;
  final result = value.trim();
  return result.isEmpty ? null : result;
}

DateTime? _parseGitHubReleaseDate(Map<String, dynamic> data) {
  for (final field in const ['published_at', 'created_at']) {
    final raw = _optionalString(data[field]);
    if (raw == null) continue;
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed.toUtc();
  }
  return null;
}

int? _parseAndroidVersionCodeMetadata(String notes) {
  final values = <int>{};
  final patterns = [
    RegExp(
      r'<!--\s*tetotv-android-version-code\s*:\s*([0-9]+)\s*-->',
      caseSensitive: false,
    ),
    RegExp(r'\bAndroid build code\s+`([0-9]+)`', caseSensitive: false),
  ];
  for (final pattern in patterns) {
    for (final match in pattern.allMatches(notes)) {
      final value = int.tryParse(match.group(1) ?? '');
      if (value == null || value <= 0 || value > maxAndroidVersionCode) {
        throw const FormatException(
          'The update service returned an invalid Android build code.',
        );
      }
      values.add(value);
    }
  }
  if (values.length > 1) {
    throw const FormatException(
      'The update service returned conflicting Android build codes.',
    );
  }
  return values.isEmpty ? null : values.first;
}

/// Formats an updater release date without relying on the device locale data
/// bundle, which is not guaranteed to be installed on every Android TV.
String? formatAppReleaseDate(DateTime? releasedAtUtc) {
  if (releasedAtUtc == null) return null;
  final date = releasedAtUtc.toUtc();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

/// The version/date label shared by the latest-release and history UI.
String appReleaseDisplayLabel(
  AppReleaseInfo release,
  AppUpdateChannel channel,
) {
  final version = channel.versionLabel(release.version);
  final date = formatAppReleaseDate(release.releasedAtUtc);
  return date == null ? version : '$version • $date';
}

void _sortReleaseHistory(List<AppReleaseInfo> releases) {
  final tags = <String>{};
  for (var index = 0; index < releases.length; index++) {
    final release = releases[index];
    if (!tags.add(release.tagName)) {
      throw FormatException(
        'The update service returned duplicate release history.',
      );
    }
  }
  // GitHub's list order is not an Android build-code order, especially after
  // the 2.x -> 1.x reset. Present a deterministic publication history rather
  // than rejecting a valid feed. Dates here are display order only; signed
  // APK metadata and versionCode still control every installation.
  releases.sort((left, right) {
    final date = (right.releasedAtUtc?.millisecondsSinceEpoch ?? 0).compareTo(
      left.releasedAtUtc?.millisecondsSinceEpoch ?? 0,
    );
    if (date != 0) return date;
    final code = (right.androidVersionCode ?? -1).compareTo(
      left.androidVersionCode ?? -1,
    );
    if (code != 0) return code;
    final version = compareAppVersions(right.version, left.version);
    return version != 0 ? version : left.tagName.compareTo(right.tagName);
  });
}

String? _parseSha256Digest(Object? value) {
  if (value == null) return null;
  final raw = _requiredString(value, 'asset digest').toLowerCase();
  final match = RegExp(r'^sha256:([0-9a-f]{64})$').firstMatch(raw);
  if (match == null) {
    throw FormatException('The update service returned an invalid APK digest.');
  }
  return match.group(1);
}

AppReleaseAsset selectApkAsset(
  List<AppReleaseAsset> assets,
  List<String> deviceAbis,
) {
  // Prefer one cross-device artifact for in-app updates. Besides avoiding
  // inaccurate ABI reports on vendor TV firmware, this lets a device move
  // safely between an older split APK and the newer universal APK.
  for (final asset in assets) {
    if (asset.name.toLowerCase().endsWith('-universal.apk')) return asset;
  }
  final normalizedAbis = deviceAbis.map((abi) => abi.toLowerCase()).toList();
  final preferredMarker = normalizedAbis.any((abi) => abi.contains('arm64'))
      ? 'arm64-v8a'
      : normalizedAbis.any((abi) => abi.contains('armeabi'))
      ? 'armeabi-v7a'
      : normalizedAbis.any((abi) => abi.contains('x86_64'))
      ? 'x86_64'
      : null;
  if (preferredMarker != null) {
    for (final asset in assets) {
      if (asset.name.toLowerCase().contains(preferredMarker)) return asset;
    }
    final aliases = switch (preferredMarker) {
      'arm64-v8a' => const ['arm64'],
      'armeabi-v7a' => const ['fire-tv-32bit', 'arm32'],
      _ => const <String>[],
    };
    for (final alias in aliases) {
      for (final asset in assets) {
        if (asset.name.toLowerCase().contains(alias)) return asset;
      }
    }
  }
  return assets.first;
}

String normalizeAppVersion(String value) {
  final match = RegExp(
    r'\d+(?:\.\d+){0,3}(?:\+[0-9A-Za-z.-]+)?',
  ).firstMatch(value);
  return match?.group(0) ?? value.trim().replaceFirst(RegExp(r'^[vV]'), '');
}

int compareAppVersions(String left, String right) {
  ({List<int> core, List<int> build}) parts(String value) {
    final normalized = normalizeAppVersion(value);
    final split = normalized.split('+');
    final core = split.first
        .split('.')
        .map((item) => int.tryParse(item) ?? 0)
        .toList(growable: false);
    final build = split.length < 2
        ? const <int>[]
        : split[1]
              .split(RegExp(r'[^0-9]+'))
              .where((item) => item.isNotEmpty)
              .map((item) => int.tryParse(item) ?? 0)
              .toList(growable: false);
    return (core: core, build: build);
  }

  int compareParts(List<int> a, List<int> b) {
    final length = a.length > b.length ? a.length : b.length;
    for (var index = 0; index < length; index++) {
      final leftPart = index < a.length ? a[index] : 0;
      final rightPart = index < b.length ? b[index] : 0;
      if (leftPart != rightPart) return leftPart.compareTo(rightPart);
    }
    return 0;
  }

  final a = parts(left);
  final b = parts(right);
  final coreResult = compareParts(a.core, b.core);
  if (coreResult != 0) return coreResult;

  // TetoTV tags may append the Android versionCode as SemVer build metadata.
  // SemVer normally ignores this suffix for precedence, but the updater must
  // distinguish two APK builds that share the same user-facing version name.
  return compareParts(a.build, b.build);
}

int? appVersionMajor(String value) {
  final normalized = normalizeAppVersion(value);
  return int.tryParse(normalized.split('.').first);
}

int? appVersionCode(String value) {
  final normalized = normalizeAppVersion(value);
  final split = normalized.split('+');
  if (split.length != 2 || !RegExp(r'^[1-9][0-9]*$').hasMatch(split[1])) {
    return null;
  }
  return int.tryParse(split[1]);
}

bool isKnownAndroidVersionDowngrade({
  required String currentVersion,
  required int? releaseVersionCode,
}) {
  final installedVersionCode = appVersionCode(currentVersion);
  return installedVersionCode != null &&
      releaseVersionCode != null &&
      releaseVersionCode > 0 &&
      releaseVersionCode < installedVersionCode;
}

String androidVersionDowngradeMessage({
  required int installedVersionCode,
  required int releaseVersionCode,
}) =>
    'Android blocks in-place downgrades: target build $releaseVersionCode is '
    'lower than installed build $installedVersionCode. Experimental options cannot '
    'bypass this rule. Use a signed channel build $installedVersionCode or '
    'newer. Uninstalling first erases TetoTV\'s local data.';

/// A legacy 2.x Beta without build metadata must not outrank the installed
/// renumbered 1.x Beta merely because its display major is larger. Explicit
/// Android build metadata remains authoritative, including channel switches.
bool isSupersededAppRelease({
  required String currentVersion,
  required String releaseVersion,
  required AppUpdateChannel channel,
  int? releaseVersionCode,
}) {
  final currentCode = appVersionCode(currentVersion);
  final releaseCode = releaseVersionCode ?? appVersionCode(releaseVersion);
  if (currentCode != null && releaseCode != null) {
    return releaseCode < currentCode;
  }
  return releaseCode == null &&
      currentCode != null &&
      currentCode >= firstRenumberedBetaVersionCode &&
      channel == AppUpdateChannel.beta &&
      installedAppUpdateChannel(currentVersion) == AppUpdateChannel.beta &&
      appVersionMajor(currentVersion) == 1 &&
      appVersionMajor(releaseVersion) == 2;
}

/// A metadata-free 1.x Beta is a download candidate for the 2.0.79 transition,
/// not proof of a newer package. Its signed APK must confirm an increasing
/// Android build code before it can become ready to install.
bool requiresBetaTransitionInspection({
  required String currentVersion,
  required String releaseVersion,
  required AppUpdateChannel channel,
  int? releaseVersionCode,
}) {
  final currentCode = appVersionCode(currentVersion);
  return channel == AppUpdateChannel.beta &&
      (releaseVersionCode ?? appVersionCode(releaseVersion)) == null &&
      installedAppUpdateChannel(currentVersion) == AppUpdateChannel.beta &&
      appVersionMajor(currentVersion) == 2 &&
      currentCode == firstRenumberedBetaVersionCode - 1 &&
      compareAppVersions(currentVersion, '2.0.79') >= 0 &&
      RegExp(r'^1\.\d+\.\d+$').hasMatch(normalizeAppVersion(releaseVersion)) &&
      compareAppVersions(releaseVersion, '1.0.80') >= 0;
}

/// Decides whether the selected channel's release should be offered.
///
/// Public and Beta are two installable variants of the same signed app. Their
/// user-facing versions use Public 1.x and Beta 1.x.x (historically 2.x.x).
/// Android build codes take priority when known, including the numbering reset.
/// Equal-code channel counterparts remain eligible for an explicit switch.
///
/// The one exception is a signed pre-Public 1.x build whose Android
/// versionCode predates [firstPublicReleaseVersionCode]. Public versioning was
/// reset from 1.11.x to 1.0.0 while the Android code increased, so those builds
/// must use the monotonic Android code as the migration boundary. Requiring an
/// explicit numeric build suffix prevents an unknown or malformed version from
/// being treated as a migration candidate.
bool shouldOfferAppRelease({
  required String currentVersion,
  required String releaseVersion,
  required AppUpdateChannel channel,
  int? releaseVersionCode,
}) {
  final releaseCode = releaseVersionCode ?? appVersionCode(releaseVersion);
  if (!channel.acceptsReleaseVersion(
    releaseVersion,
    androidVersionCode: releaseCode,
  )) {
    return false;
  }
  if (isSupersededAppRelease(
    currentVersion: currentVersion,
    releaseVersion: releaseVersion,
    releaseVersionCode: releaseCode,
    channel: channel,
  )) {
    return false;
  }
  final currentCode = appVersionCode(currentVersion);
  if (currentCode != null &&
      releaseCode != null &&
      currentCode != releaseCode) {
    return releaseCode > currentCode;
  }
  if (requiresBetaTransitionInspection(
    currentVersion: currentVersion,
    releaseVersion: releaseVersion,
    releaseVersionCode: releaseCode,
    channel: channel,
  )) {
    return true;
  }
  // A three-part 1.x name without its Android build code is ambiguous:
  // historical Public releases used that shape too. Do not infer a channel
  // switch (and offer a numerically older release) from that name alone.
  final ambiguousLegacyName =
      currentCode == null &&
      RegExp(
        r'^1\.\d+\.\d+$',
      ).hasMatch(normalizeAppVersion(currentVersion).split('+').first);
  final currentChannel = ambiguousLegacyName
      ? null
      : installedAppUpdateChannel(currentVersion);
  if (currentChannel != null && currentChannel != channel) return true;
  if (channel == AppUpdateChannel.public &&
      appVersionMajor(currentVersion) == 1) {
    if (currentCode != null && currentCode < firstPublicReleaseVersionCode) {
      return true;
    }
  }
  return compareAppVersions(releaseVersion, currentVersion) > 0;
}

/// Whether a previously verified APK still represents the exact release asset
/// currently advertised by the update service. Release-note edits do not
/// invalidate the package, but replacing the asset, digest, or build identity
/// does so the updater can fetch and verify the new bytes.
bool _sameDownloadArtifact(AppReleaseInfo previous, AppReleaseInfo current) =>
    previous.tagName == current.tagName &&
    normalizeAppVersion(previous.version) ==
        normalizeAppVersion(current.version) &&
    previous.androidVersionCode == current.androidVersionCode &&
    previous.asset.name == current.asset.name &&
    previous.asset.publicUrl == current.asset.publicUrl &&
    previous.asset.size == current.asset.size &&
    previous.asset.sha256Digest?.toLowerCase() ==
        current.asset.sha256Digest?.toLowerCase();

typedef CurrentVersionLoader = Future<String> Function();
typedef DeviceAbisLoader = Future<List<String>> Function();
typedef CacheDirectoryLoader = Future<Directory> Function();
typedef ApkInstaller = Future<String> Function(String path);
typedef ApkInspector = Future<ApkCompatibilityInfo> Function(String path);

class AppUpdateController extends StateNotifier<AppUpdateState> {
  AppUpdateController(
    this._storage,
    this._releaseSource,
    this._currentVersionLoader,
    this._deviceAbisLoader,
    this._cacheDirectoryLoader,
    this._apkInstaller, {
    AppReleaseSource? betaReleaseSource,
    this.automaticCheckInterval = const Duration(hours: 12),
    this.apkInspector,
    DateTime Function()? now,
  }) : _betaReleaseSource = betaReleaseSource ?? _releaseSource,
       _now = now ?? DateTime.now,
       super(const AppUpdateState());

  final FlutterSecureStorage _storage;
  final AppReleaseSource _releaseSource;
  final AppReleaseSource _betaReleaseSource;
  final CurrentVersionLoader _currentVersionLoader;
  final DeviceAbisLoader _deviceAbisLoader;
  final CacheDirectoryLoader _cacheDirectoryLoader;
  final ApkInstaller _apkInstaller;
  final Duration automaticCheckInterval;
  final ApkInspector? apkInspector;
  final DateTime Function() _now;
  final Map<AppUpdateChannel, DateTime> _lastAttempts = {};
  bool _metadataCheckInFlight = false;

  bool _loaded = false;
  Future<void>? _loadRequest;
  AppReleaseInfo? _queuedInstall;
  AppUpdateChannel? _queuedInstallChannel;

  bool _sameInstaller(AppReleaseInfo a, AppReleaseInfo b) =>
      a.tagName == b.tagName &&
      a.androidVersionCode == b.androidVersionCode &&
      a.asset.name == b.asset.name &&
      a.asset.size == b.asset.size &&
      a.asset.publicUrl == b.asset.publicUrl &&
      a.asset.sha256Digest == b.asset.sha256Digest;

  bool _installIsQueuedFor(AppReleaseInfo release) =>
      _queuedInstall != null &&
      _queuedInstallChannel == state.updateChannel &&
      _sameInstaller(_queuedInstall!, release);

  void cancelQueuedInstall() {
    _queuedInstall = null;
    _queuedInstallChannel = null;
    if (mounted && state.installWhenReady) {
      state = state.copyWith(installWhenReady: false);
    }
  }

  /// An explicit Install click may arrive during the existing transfer. Bind
  /// consent to its identity; do not create another download or persist consent.
  Future<void> requestInstallWhenReady({
    AppReleaseInfo? expectedRelease,
  }) async {
    await load();
    if (!mounted ||
        state.phase == AppUpdatePhase.checking ||
        state.phase == AppUpdatePhase.installing) {
      return;
    }
    final release = state.release;
    if (release == null ||
        (expectedRelease != null &&
            !_sameInstaller(release, expectedRelease))) {
      return;
    }
    if (!shouldOfferAppRelease(
      currentVersion: state.currentVersion,
      releaseVersion: release.version,
      releaseVersionCode: release.androidVersionCode,
      channel: state.updateChannel,
    )) {
      return;
    }
    _queuedInstall = release;
    _queuedInstallChannel = state.updateChannel;
    state = state.copyWith(installWhenReady: true);
    if (state.phase == AppUpdatePhase.downloading) return;
    if (state.phase == AppUpdatePhase.ready && state.downloadedPath != null) {
      await _finishQueuedInstall(release);
    } else {
      await downloadUpdate(launchInstaller: false);
    }
  }

  Future<void> _finishQueuedInstall(AppReleaseInfo release) async {
    if (!mounted ||
        !_installIsQueuedFor(release) ||
        state.phase != AppUpdatePhase.ready ||
        state.release == null ||
        !_sameInstaller(state.release!, release)) {
      return;
    }
    cancelQueuedInstall();
    await installDownloadedUpdate();
  }

  Future<void> load() {
    if (_loaded) return Future.value();
    final active = _loadRequest;
    if (active != null) return active;
    final request = _performLoad();
    _loadRequest = request;
    return request.whenComplete(() {
      if (identical(_loadRequest, request)) _loadRequest = null;
    });
  }

  @override
  void dispose() {
    _queuedInstall = null;
    _queuedInstallChannel = null;
    super.dispose();
  }

  Future<void> _performLoad() async {
    final values = await Future.wait([
      _safeStorageRead(_legacyGithubUpdateTokenStorageKey),
      _safeStorageRead(automaticUpdatesStorageKey),
      _safeStorageRead(updateChannelStorageKey),
      _safeStorageRead(developerModeStorageKey),
      _currentVersionLoader(),
    ]);
    // Older builds could store update credentials on the device. GitHub update
    // checks are anonymous now, so both legacy secrets are removed on load.
    if (values[0] != null) {
      await _safeStorageDelete(_legacyGithubUpdateTokenStorageKey);
    }
    await _safeStorageDelete(_legacyBetaUpdateAccessKeyStorageKey);
    final developerMode = values[3] == 'true';
    // Beta access is a normal user preference. Developer mode only unlocks
    // release history so testers can deliberately move between older and
    // newer signed builds.
    final installedVersion = values[4] ?? 'unknown';
    final updateChannel = resolveAppUpdateChannel(
      storedValue: values[2],
      installedVersion: installedVersion,
    );
    _loaded = true;
    if (!mounted) return;
    state = state.copyWith(
      loaded: true,
      currentVersion: installedVersion,
      automaticUpdates: values[1] != 'false',
      developerMode: developerMode,
      updateChannel: updateChannel,
    );
  }

  /// Update/navigation availability must fail closed when secure storage is
  /// unavailable (for example, before the Android plugin is attached or in a
  /// desktop widget host). A storage failure must not crash every screen that
  /// renders the shared navigation bar or briefly expose Developer Mode.
  Future<String?> _safeStorageRead(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _safeStorageDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Legacy update secrets are deleted again on a later successful load.
    }
  }

  Future<void> enableDeveloperMode() async {
    await setDeveloperMode(true);
  }

  Future<void> disableDeveloperMode() async {
    await setDeveloperMode(false);
  }

  Future<void> setDeveloperMode(bool enabled) async {
    await load();
    if (state.developerMode == enabled) return;
    if (enabled) {
      await _storage.write(key: developerModeStorageKey, value: 'true');
    } else {
      await _storage.delete(key: developerModeStorageKey);
    }
    state = state.copyWith(
      developerMode: enabled,
      releaseHistory: enabled ? state.releaseHistory : const [],
      releaseHistoryLoading: false,
      message: enabled
          ? 'Experimental options enabled. Release history is now available.'
          : 'Experimental options disabled. Standard update controls remain available.',
    );
  }

  Future<void> setUpdateChannel(AppUpdateChannel channel) async {
    await load();
    if (state.isBusy || state.updateChannel == channel) return;
    cancelQueuedInstall();
    await _storage.write(key: updateChannelStorageKey, value: channel.name);
    state = state.copyWith(
      updateChannel: channel,
      phase: AppUpdatePhase.idle,
      latestVersion: null,
      release: null,
      releaseHistory: const [],
      releaseHistoryLoading: false,
      downloadedPath: null,
      progress: 0,
      message: '${channel.displayName} update channel selected.',
    );
    await _refreshReleaseHistory();
    // Changing the feed is a request to check it, not permission to download
    // or install. Keep that next step explicit on both Android and Windows.
    await checkForUpdates(downloadAvailable: false);
  }

  Future<void> refreshReleaseHistory() async {
    await load();
    await _refreshReleaseHistory();
  }

  Future<void> _refreshReleaseHistory() async {
    if (!mounted || !state.developerMode || state.releaseHistoryLoading) return;
    state = state.copyWith(releaseHistoryLoading: true);
    try {
      final releases = await _sourceFor(
        state.updateChannel,
      ).history(deviceAbis: await _deviceAbisLoader());
      if (!mounted) return;
      if (releases.any(
        (release) => !state.updateChannel.acceptsReleaseVersion(
          release.version,
          androidVersionCode: release.androidVersionCode,
        ),
      )) {
        throw FormatException(
          'The ${state.updateChannel.displayName} update service returned a '
          'release from the wrong version family.',
        );
      }
      state = state.copyWith(
        releaseHistory: releases,
        releaseHistoryLoading: false,
        message: releases.isEmpty
            ? 'No completed ${state.updateChannel.displayName} releases are available.'
            : '${releases.length} completed ${state.updateChannel.displayName} '
                  '${releases.length == 1 ? 'release' : 'releases'} available.',
      );
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        releaseHistory: const [],
        releaseHistoryLoading: false,
        message: _updateErrorMessage(error, 'Could not load release history: '),
      );
      _reportUpdateError(error);
    }
  }

  Future<void> installReleaseFromHistory(AppReleaseInfo release) async {
    await load();
    if (!state.developerMode || state.isBusy) return;
    AppReleaseInfo? selected;
    for (final candidate in state.releaseHistory) {
      if (candidate.tagName == release.tagName &&
          candidate.version == release.version &&
          candidate.asset.publicUrl == release.asset.publicUrl) {
        selected = candidate;
        break;
      }
    }
    if (selected == null ||
        !state.updateChannel.acceptsReleaseVersion(
          selected.version,
          androidVersionCode: selected.androidVersionCode,
        )) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message:
            'That release is not part of the selected update channel. Refresh the list and try again.',
      );
      return;
    }
    final downgradeMessage = _knownDowngradeMessage(selected);
    if (downgradeMessage != null) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        latestVersion: selected.version,
        release: selected,
        downloadedPath: null,
        progress: 0,
        message: downgradeMessage,
      );
      return;
    }
    final installedVersionName = normalizeAppVersion(
      state.currentVersion,
    ).split('+').first;
    final selectedVersionName = normalizeAppVersion(
      selected.version,
    ).split('+').first;
    if (selectedVersionName == installedVersionName &&
        (selected.androidVersionCode == null ||
            selected.androidVersionCode ==
                appVersionCode(state.currentVersion))) {
      state = state.copyWith(
        phase: AppUpdatePhase.upToDate,
        message:
            'TetoTV ${state.updateChannel.versionLabel(selected.version)} is already installed.',
      );
      return;
    }
    await downloadUpdate(
      release: selected,
      releaseSource: _sourceFor(state.updateChannel),
      launchInstaller: true,
    );
  }

  Future<void> setAutomaticUpdates(bool enabled) async {
    await load();
    await _storage.write(
      key: automaticUpdatesStorageKey,
      value: enabled.toString(),
    );
    state = state.copyWith(
      automaticUpdates: enabled,
      message: enabled
          ? 'Automatic update checks are on.'
          : 'Automatic update checks are off.',
    );
  }

  /// Returns release notes once, after Android has successfully installed the
  /// version they belong to. Merely downloading an APK never triggers them.
  Future<String?> takeInstalledReleaseNotes() async {
    await load();
    final values = await Future.wait([
      _storage.read(key: pendingReleaseNotesVersionStorageKey),
      _storage.read(key: pendingReleaseNotesStorageKey),
    ]);
    final targetVersion = (values[0] ?? '').trim();
    final notes = (values[1] ?? '').trim();
    if (targetVersion.isEmpty || notes.isEmpty) return null;
    // A Public/Beta channel switch may intentionally target a lower SemVer
    // while keeping the same Android versionCode. Do not mistake the currently
    // installed opposite channel for a successful install of that target.
    final targetName = normalizeAppVersion(targetVersion).split('+').first;
    final currentName = normalizeAppVersion(
      state.currentVersion,
    ).split('+').first;
    final currentCode = appVersionCode(state.currentVersion);
    // Legacy pending notes did not include a code. Consume those only for the
    // exact installed name, or within the pre-renumbering version family.
    final legacyFamily =
        appVersionCode(targetVersion) == null &&
        currentCode != null &&
        currentCode < firstRenumberedBetaVersionCode &&
        appVersionMajor(state.currentVersion) == appVersionMajor(targetVersion);
    if (targetName != currentName &&
        !legacyFamily &&
        installedAppUpdateChannel(state.currentVersion) !=
            installedAppUpdateChannel(targetVersion)) {
      return null;
    }
    final targetCode = appVersionCode(targetVersion);
    if (currentCode != null && targetCode != null
        ? currentCode < targetCode
        : compareAppVersions(state.currentVersion, targetVersion) < 0) {
      return null;
    }
    await Future.wait([
      _storage.delete(key: pendingReleaseNotesVersionStorageKey),
      _storage.delete(key: pendingReleaseNotesStorageKey),
    ]);
    return notes;
  }

  Future<void> checkForUpdates({
    bool automatic = false,
    bool launchInstaller = false,
    bool downloadAvailable = true,
  }) async {
    if (_metadataCheckInFlight) return;
    _metadataCheckInFlight = true;
    try {
      await _checkForUpdates(
        automatic: automatic,
        launchInstaller: launchInstaller,
        downloadAvailable: downloadAvailable,
      );
    } finally {
      _metadataCheckInFlight = false;
    }
  }

  Future<void> _checkForUpdates({
    required bool automatic,
    required bool launchInstaller,
    required bool downloadAvailable,
  }) async {
    await load();
    if (!mounted || state.isBusy) return;
    final stateBeforeCheck = state;
    if (automatic) {
      final bridgeFollowup =
          state.updateChannel == AppUpdateChannel.beta &&
          isTemporaryBetaBridgeBuild(state.currentVersion) &&
          await _safeStorageRead(betaBridgeFollowupCheckStorageKey) != 'true';
      final savedAttempt = await _safeStorageRead(_automaticAttemptStorageKey);
      final lastAttempt =
          _lastAttempts[state.updateChannel] ??
          DateTime.tryParse(savedAttempt ?? '')?.toUtc();
      if (lastAttempt != null) {
        final elapsed = _now().toUtc().difference(lastAttempt);
        if (!elapsed.isNegative && elapsed < automaticCheckInterval) return;
      }
      final saved = await _safeStorageRead(_automaticCheckStorageKey);
      final lastCheck = DateTime.tryParse(saved ?? '');
      if (lastCheck != null) {
        final elapsed = _now().toUtc().difference(lastCheck.toUtc());
        if (!bridgeFollowup &&
            !elapsed.isNegative &&
            elapsed < automaticCheckInterval) {
          return;
        }
      }
    }
    if (!mounted) return;
    state = state.copyWith(
      phase: AppUpdatePhase.checking,
      progress: 0,
      message: automatic ? null : 'Checking GitHub for updates…',
    );
    try {
      if (automatic) await _recordUpdateAttempt();
      if (!mounted) return;
      final releaseSource = _sourceFor(state.updateChannel);
      final release = await releaseSource.latest(
        deviceAbis: await _deviceAbisLoader(),
      );
      if (!state.updateChannel.acceptsReleaseVersion(
        release.version,
        androidVersionCode: release.androidVersionCode,
      )) {
        throw FormatException(
          'The ${state.updateChannel.displayName} update service returned a '
          'release from the wrong version family.',
        );
      }
      if (!shouldOfferAppRelease(
        currentVersion: state.currentVersion,
        releaseVersion: release.version,
        channel: state.updateChannel,
        releaseVersionCode: release.androidVersionCode,
      )) {
        _markReleaseNotNewer(release);
        await _recordSuccessfulAutomaticCheck(automatic);
        return;
      }
      final preservedDownloadPath = stateBeforeCheck.downloadedPath;
      final canPreserveDownloadedRelease =
          preservedDownloadPath != null &&
          stateBeforeCheck.release != null &&
          _sameDownloadArtifact(stateBeforeCheck.release!, release) &&
          await _downloadedUpdateStillExists(
            preservedDownloadPath,
            release.asset.size,
          );
      if (canPreserveDownloadedRelease) {
        state = state.copyWith(
          phase: AppUpdatePhase.ready,
          latestVersion: release.version,
          release: release,
          downloadedPath: preservedDownloadPath,
          progress: 1,
          message:
              'TetoTV ${state.updateChannel.versionLabel(release.version)} '
              'is ready to install.',
        );
        await _recordSuccessfulAutomaticCheck(automatic);
        if (launchInstaller) await installDownloadedUpdate();
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.available,
        latestVersion: release.version,
        release: release,
        downloadedPath: null,
        message:
            'TetoTV ${state.updateChannel.versionLabel(release.version)} '
            'is available on the '
            '${state.updateChannel.displayName} channel.',
      );
      // A background metadata check is always allowed. Only downloading is
      // governed by the Automatic updates preference; an explicit user check
      // may still download while that preference is disabled.
      final shouldDownload =
          downloadAvailable && (!automatic || state.automaticUpdates);
      if (!shouldDownload) {
        await _recordSuccessfulAutomaticCheck(automatic);
        return;
      }
      await downloadUpdate(
        release: release,
        releaseSource: releaseSource,
        launchInstaller: launchInstaller,
      );
      if (state.phase == AppUpdatePhase.ready) {
        await _recordSuccessfulAutomaticCheck(automatic);
      }
    } on DioException catch (error) {
      if (!automatic) await _recordUpdateAttempt();
      if (!mounted) return;
      final status = error.response?.statusCode;
      if (status != 404) {
        _reportUpdateError(error);
      }
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message: status == 404
            ? 'No TetoTV update is available right now.'
            : _updateErrorMessage(error, 'Update check failed: '),
      );
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message: 'Update check failed: ${_safeUpdateError(error)}',
      );
      _reportUpdateError(error);
    }
  }

  String get _automaticAttemptStorageKey =>
      '${lastAutomaticUpdateAttemptStorageKey}_${state.updateChannel.name}_'
      '${normalizeAppVersion(state.currentVersion)}';

  Future<void> _recordUpdateAttempt() async {
    final attempted = _now().toUtc();
    _lastAttempts[state.updateChannel] = attempted;
    try {
      await _storage.write(
        key: _automaticAttemptStorageKey,
        value: attempted.toIso8601String(),
      );
    } catch (_) {
      /* The in-memory attempt still prevents repeat polling. */
    }
  }

  String _updateErrorMessage(Object error, String prefix) {
    final failure = error is DioException
        ? UpdateRequestFailure.fromDio(error, now: _now().toUtc())
        : null;
    return failure?.userMessage ?? '$prefix${_safeUpdateError(error)}';
  }

  void _reportUpdateError(Object error) {
    final safe = error is DioException
        ? UpdateRequestFailure.fromDio(error, now: _now().toUtc())
        : error;
    // A locally suppressed request is not a fresh upstream incident.
    if (safe is UpdateRequestFailure && safe.suppressed) return;
    unawaited(
      recordAnonymousHandledError(
        area: AnonymousErrorArea.updates,
        error: safe,
      ),
    );
  }

  Future<void> _recordSuccessfulAutomaticCheck(bool automatic) async {
    if (!automatic) return;
    try {
      await _storage.write(
        key: _automaticCheckStorageKey,
        value: _now().toUtc().toIso8601String(),
      );
      if (state.updateChannel == AppUpdateChannel.beta &&
          isTemporaryBetaBridgeBuild(state.currentVersion)) {
        await _storage.write(
          key: betaBridgeFollowupCheckStorageKey,
          value: 'true',
        );
      }
    } catch (_) {
      // A failed bookkeeping write must not turn a valid update check into an
      // error. The next launch may simply check GitHub again.
    }
  }

  void _markReleaseNotNewer(AppReleaseInfo release) {
    cancelQueuedInstall();
    final superseded = isSupersededAppRelease(
      currentVersion: state.currentVersion,
      releaseVersion: release.version,
      releaseVersionCode: release.androidVersionCode,
      channel: state.updateChannel,
    );
    state = state.copyWith(
      phase: AppUpdatePhase.upToDate,
      latestVersion: release.version,
      release: release,
      downloadedPath: null,
      progress: 0,
      message:
          'TetoTV ${state.currentVersion} is up to date.'
          '${superseded ? ' Your installed build is newer than the latest published ${state.updateChannel.displayName} release.' : ''}',
    );
  }

  Future<bool> _downloadedUpdateStillExists(
    String downloadedPath,
    int expectedSize,
  ) async {
    try {
      final file = File(downloadedPath);
      if (!await file.exists()) return false;
      return expectedSize <= 0 || await file.length() == expectedSize;
    } catch (_) {
      return false;
    }
  }

  Future<void> downloadUpdate({
    AppReleaseInfo? release,
    AppReleaseSource? releaseSource,
    bool launchInstaller = false,
  }) async {
    await load();
    if (PlatformCapabilities.windows) {
      return _downloadWindowsUpdate(
        release: release,
        source: releaseSource,
        launchInstaller: launchInstaller,
      );
    }
    final selected = release ?? state.release;
    if (selected == null || state.isBusy) return;
    if (!_installIsQueuedFor(selected)) cancelQueuedInstall();
    // Also guard direct download/retry calls, not only automatic checks. Do
    // this before creating a cache file, fetching bytes, or opening Android.
    if (isSupersededAppRelease(
      currentVersion: state.currentVersion,
      releaseVersion: selected.version,
      releaseVersionCode: selected.androidVersionCode,
      channel: state.updateChannel,
    )) {
      _markReleaseNotNewer(selected);
      return;
    }
    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      release: selected,
      downloadedPath: null,
      progress: 0,
      message:
          'Downloading TetoTV '
          '${state.updateChannel.versionLabel(selected.version)}…',
    );
    try {
      final needsTransitionInspection = requiresBetaTransitionInspection(
        currentVersion: state.currentVersion,
        releaseVersion: selected.version,
        releaseVersionCode: selected.androidVersionCode,
        channel: state.updateChannel,
      );
      if (needsTransitionInspection && apkInspector == null) {
        throw StateError(
          'The numbering transition requires Android APK verification.',
        );
      }
      final cache = await _cacheDirectoryLoader();
      final directory = Directory(path.join(cache.path, 'updates'));
      await directory.create(recursive: true);
      final destination = path.join(
        directory.path,
        path.basename(selected.asset.name),
      );
      var lastPercent = -1;
      await (releaseSource ?? _sourceFor(state.updateChannel)).download(
        release: selected,
        destination: destination,
        onProgress: (received, total) {
          if (total <= 0 || !mounted) return;
          final percent = ((received / total) * 100).floor().clamp(0, 100);
          if (percent == lastPercent) return;
          lastPercent = percent;
          state = state.copyWith(
            phase: AppUpdatePhase.downloading,
            progress: percent / 100,
            message:
                'Downloading TetoTV '
                '${state.updateChannel.versionLabel(selected.version)}… '
                '$percent%',
          );
        },
      );
      final file = File(destination);
      if (!mounted) return;
      final size = await file.length();
      final expected = selected.asset.size;
      if (size < 1024 * 1024 || (expected > 0 && size != expected)) {
        await _deleteUpdateFile(file);
        throw StateError('The downloaded APK was incomplete.');
      }
      final expectedDigest = selected.asset.sha256Digest;
      if (expectedDigest != null) {
        final actualDigest = (await sha256.bind(file.openRead()).first)
            .toString()
            .toLowerCase();
        if (actualDigest != expectedDigest.toLowerCase()) {
          await _deleteUpdateFile(file);
          throw StateError('The downloaded APK failed its integrity check.');
        }
      }
      final inspection = await apkInspector?.call(destination);
      if (!mounted) return;
      if (inspection != null) {
        if (!inspection.compatible) {
          await _deleteUpdateFile(file);
          throw StateError(_apkCompatibilityError(inspection));
        }
        if (inspection.versionName != selected.version ||
            (selected.androidVersionCode != null &&
                inspection.versionCode != selected.androidVersionCode)) {
          await _deleteUpdateFile(file);
          throw StateError(
            'The downloaded APK did not match the selected release version or build code.',
          );
        }
        if (needsTransitionInspection &&
            (inspection.versionCode < firstRenumberedBetaVersionCode ||
                inspection.versionCode <=
                    appVersionCode(state.currentVersion)! ||
                inspection.versionCode <= inspection.installedVersionCode)) {
          await _deleteUpdateFile(file);
          throw StateError(
            'The numbering transition APK must have a newer Android build code.',
          );
        }
      }
      if (selected.notes.trim().isNotEmpty) {
        final notesVersionCode =
            inspection?.versionCode ?? selected.androidVersionCode;
        try {
          await Future.wait([
            _storage.write(
              key: pendingReleaseNotesVersionStorageKey,
              value: notesVersionCode == null
                  ? selected.version
                  : '${selected.version}+$notesVersionCode',
            ),
            _storage.write(
              key: pendingReleaseNotesStorageKey,
              value: selected.notes.trim(),
            ),
          ]);
        } catch (_) {
          // Release-note bookkeeping must never block a valid app update.
        }
      }
      if (!mounted) return;
      state = state.copyWith(
        phase: AppUpdatePhase.ready,
        progress: 1,
        downloadedPath: destination,
        message:
            'TetoTV ${state.updateChannel.versionLabel(selected.version)} '
            'is ready to install.',
      );
      if (_installIsQueuedFor(selected)) {
        await _finishQueuedInstall(selected);
      } else if (launchInstaller) {
        await installDownloadedUpdate();
      }
    } catch (error) {
      if (!mounted) return;
      cancelQueuedInstall();
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message: _updateErrorMessage(error, 'Update download failed: '),
      );
      _reportUpdateError(error);
    }
  }

  AppReleaseSource _sourceFor(AppUpdateChannel channel) =>
      channel == AppUpdateChannel.beta ? _betaReleaseSource : _releaseSource;

  Future<void> _downloadWindowsUpdate({
    AppReleaseInfo? release,
    AppReleaseSource? source,
    required bool launchInstaller,
  }) async {
    final selected = release ?? state.release;
    if (selected == null || state.isBusy) return;
    if (!_installIsQueuedFor(selected)) cancelQueuedInstall();
    // Only the independently verified Windows feed may download an executable.
    final selectedSource = source ?? _sourceFor(state.updateChannel);
    if (selectedSource is! WindowsUpdateReleaseSource ||
        selected.androidVersionCode == null ||
        !selected.asset.name.endsWith('-setup.exe') ||
        selected.asset.sha256Digest == null ||
        isSupersededAppRelease(
          currentVersion: state.currentVersion,
          releaseVersion: selected.version,
          channel: state.updateChannel,
          releaseVersionCode: selected.androidVersionCode,
        )) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message:
            'This is not a verified newer Windows installer. Android APKs and downgrades cannot be installed here.',
      );
      cancelQueuedInstall();
      return;
    }
    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      release: selected,
      latestVersion: selected.version,
      downloadedPath: null,
      progress: 0,
      message: 'Downloading Windows update…',
    );
    try {
      final directory = Directory(
        path.join((await _cacheDirectoryLoader()).path, 'updates'),
      );
      await directory.create(recursive: true);
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw const FormatException(
          'The Windows update directory is redirected.',
        );
      }
      final destination = path.join(
        directory.path,
        path.basename(selected.asset.name),
      );
      await selectedSource.download(
        release: selected,
        destination: destination,
        onProgress: (received, total) {
          if (mounted && total > 0) {
            state = state.copyWith(progress: (received / total).clamp(0, 1));
          }
        },
      );
      if (!mounted) return;
      state = state.copyWith(
        phase: AppUpdatePhase.ready,
        downloadedPath: destination,
        progress: 1,
        message:
            'Windows test update ready. This installer is unsigned; Windows may show a publisher warning. Install only if you trust this TetoTV release. Your settings and downloads are kept.',
      );
      // Only an explicit, release-bound Install click may queue execution.
      // Automatic-download preferences/launchInstaller flags still cannot.
      if (_installIsQueuedFor(selected)) await _finishQueuedInstall(selected);
    } catch (error) {
      if (mounted) {
        cancelQueuedInstall();
        state = state.copyWith(
          phase: AppUpdatePhase.error,
          message: _updateErrorMessage(error, 'Windows update failed: '),
        );
        _reportUpdateError(error);
      }
    }
  }

  String? _knownDowngradeMessage(AppReleaseInfo release) {
    final installedVersionCode = appVersionCode(state.currentVersion);
    final releaseVersionCode = release.androidVersionCode;
    if (installedVersionCode == null ||
        releaseVersionCode == null ||
        !isKnownAndroidVersionDowngrade(
          currentVersion: state.currentVersion,
          releaseVersionCode: releaseVersionCode,
        )) {
      return null;
    }
    return androidVersionDowngradeMessage(
      installedVersionCode: installedVersionCode,
      releaseVersionCode: releaseVersionCode,
    );
  }

  String get _automaticCheckStorageKey =>
      state.updateChannel == AppUpdateChannel.public
      ? lastAutomaticUpdateCheckStorageKey
      : '${lastAutomaticUpdateCheckStorageKey}_${state.updateChannel.name}';

  Future<void> installDownloadedUpdate() async {
    if (state.phase == AppUpdatePhase.downloading) {
      await requestInstallWhenReady();
      return;
    }
    final apkPath = state.downloadedPath;
    if (apkPath == null || state.isBusy) return;
    if (PlatformCapabilities.windows) {
      final release = state.release;
      if (release == null) return;
      state = state.copyWith(
        phase: AppUpdatePhase.installing,
        message: 'Preparing to open the unsigned Windows test installer…',
      );
      try {
        final expected = path.normalize(
          path.join(
            (await _cacheDirectoryLoader()).path,
            'updates',
            release.asset.name,
          ),
        );
        if (path.normalize(apkPath) != expected ||
            !release.asset.name.endsWith('-setup.exe')) {
          throw const FormatException(
            'The Windows update location is invalid.',
          );
        }
        // Verify again at the moment of execution, not only after download.
        await verifyWindowsInstaller(File(apkPath), release.asset);
        if (!await WindowsLifecycle.instance.prepareClose()) {
          throw StateError(
            'Playback cleanup did not finish. Close the video and retry the update.',
          );
        }
        await Process.start(
          apkPath,
          ['/UPGRADEPID=$pid'],
          runInShell: false,
          mode: ProcessStartMode.detached,
        );
        await WindowsDesktopBridge.channel.invokeMethod<void>(
          'closeApplication',
        );
      } catch (error) {
        if (mounted) {
          state = state.copyWith(
            phase: AppUpdatePhase.error,
            message:
                'Could not open the Windows installer: ${_safeUpdateError(error)}',
          );
          unawaited(
            recordAnonymousHandledError(
              area: AnonymousErrorArea.updates,
              error: error,
            ),
          );
        }
      }
      return;
    }
    state = state.copyWith(
      phase: AppUpdatePhase.installing,
      message: 'Opening the Android installer…',
    );
    try {
      await _apkInstaller(apkPath);
      state = state.copyWith(
        phase: AppUpdatePhase.ready,
        message: 'Approve the TetoTV update in the Android installer.',
      );
    } catch (error) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        message: 'Could not open the Android installer: $error',
      );
      unawaited(
        recordAnonymousHandledError(
          area: AnonymousErrorArea.updates,
          error: error,
        ),
      );
    }
  }
}

String _apkCompatibilityError(ApkCompatibilityInfo inspection) {
  if (inspection.issueCodes.contains('version_downgrade')) {
    final target = inspection.versionCode;
    final installed = inspection.installedVersionCode;
    if (target > 0 && installed > 0) {
      return androidVersionDowngradeMessage(
        installedVersionCode: installed,
        releaseVersionCode: target,
      );
    }
    return 'Android blocks in-place downgrades. Experimental options can browse '
        'older releases but cannot bypass this device security rule.';
  }
  return 'This APK is not compatible: ${inspection.issues.join(' ')}';
}

String _safeUpdateError(Object error) {
  if (error is DioException) {
    final status = error.response?.statusCode;
    return status == null
        ? 'network error'
        : 'update service returned HTTP $status';
  }
  if (error is StateError || error is FormatException) {
    var message = error.toString();
    message = message
        .replaceFirst(RegExp(r'^(Bad state|FormatException):\s*'), '')
        .replaceAll(RegExp(r'github_pat_[A-Za-z0-9_]+'), '[redacted]')
        .replaceAll(
          RegExp(
            r'(authorization|token)\s*[:=]\s*[^\s,;]+',
            caseSensitive: false,
          ),
          r'$1=[redacted]',
        );
    return message.length <= 240 ? message : '${message.substring(0, 240)}…';
  }
  return 'unexpected error';
}

Future<void> _deleteUpdateFile(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Best effort: Android's installer is never opened after validation fails.
  }
}
