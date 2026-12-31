import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/data/test_apk_downloader.dart';
import 'package:anime_tv/features/settings/presentation/local_tools_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

final testApkDownloaderFactoryProvider = Provider<TestApkDownloader Function()>(
  (_) => TestApkDownloader.new,
);

class TestApkScreen extends ConsumerStatefulWidget {
  const TestApkScreen({super.key});
  static const routePath = '/settings/test-apk';
  @override
  ConsumerState<TestApkScreen> createState() => _TestApkScreenState();
}

class _TestApkScreenState extends ConsumerState<TestApkScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode(debugLabel: 'test-apk.code');
  final _backFocus = FocusNode(debugLabel: 'test-apk.back');
  final _actionFocus = FocusNode(debugLabel: 'test-apk.action');
  TestApkDownloader? _downloader;
  File? _readyFile;
  ApkCompatibilityInfo? _info;
  bool _busy = false;
  bool _installing = false;
  Timer? _installStatusTimer;
  bool _installStatusPollInFlight = false;
  int _installStatusPolls = 0;
  int _received = 0;
  int? _total;
  String? _message;

  bool get _enabled =>
      PlatformCapabilities.apkInstallation &&
      ref.read(appUpdateControllerProvider).loaded &&
      ref.read(appUpdateControllerProvider).developerMode;
  @override
  void dispose() {
    _downloader?.cancel();
    _installStatusTimer?.cancel();
    _code.dispose();
    _codeFocus.dispose();
    _backFocus.dispose();
    _actionFocus.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    if (_busy || !_enabled) return;
    final code = _code.text.trim();
    if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(code)) {
      setState(() => _message = 'Enter a numeric Downloader code.');
      _codeFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _received = 0;
      _total = null;
      _info = null;
    });
    final downloader = ref.read(testApkDownloaderFactoryProvider)();
    _downloader = downloader;
    File? downloaded;
    try {
      if (_readyFile != null && await _readyFile!.exists()) {
        await _readyFile!.delete();
      }
      _readyFile = null;
      downloaded = await downloader.download(
        code: code,
        temporaryDirectory: await getTemporaryDirectory(),
        onProgress: (received, total) {
          if (mounted) {
            setState(() {
              _received = received;
              _total = total;
            });
          }
        },
      );
      if (!mounted || !_enabled) {
        await downloaded.delete();
        return;
      }
      final info = await AndroidTvBridge.instance.inspectApk(downloaded.path);
      if (!info.compatible ||
          !info.signerMatches ||
          info.versionCode < info.installedVersionCode ||
          info.versionCode <= 0) {
        await downloaded.delete();
        throw const TestApkDownloadException(
          'This APK is damaged, incompatible, signed differently, or older than the installed TetoTV build. Ask for a newer signed test APK.',
        );
      }
      if (!mounted || !_enabled) {
        await downloaded.delete();
        return;
      }
      setState(() {
        _readyFile = downloaded;
        _info = info;
        _message = 'APK verified. Starting installation…';
        _busy = false;
      });
      await _install();
    } catch (error) {
      if (downloaded != null && downloaded != _readyFile) {
        try {
          await downloaded.delete();
        } catch (_) {}
      }
      if (mounted) {
        setState(
          () => _message = error is TestApkDownloadException
              ? error.message
              : 'Android could not verify the APK. Nothing was installed.',
        );
      }
    } finally {
      _downloader = null;
      if (mounted) {
        if (!_installing) setState(() => _busy = false);
        if (_actionFocus.context != null) _actionFocus.requestFocus();
        if (_installing) _backFocus.requestFocus();
      }
    }
  }

  Future<void> _install() async {
    if (_busy || !_enabled || _readyFile == null || _info == null) return;
    setState(() {
      _busy = true;
      _installing = true;
    });
    var committed = false;
    try {
      final result = await AndroidTvBridge.instance.installTestApk(
        _readyFile!.path,
      );
      committed = result == 'committed';
      if (mounted) {
        setState(
          () => _message = result == 'committed'
              ? 'Installing verified APK. Android may ask for permission.'
              : 'Installer opened. Complete or cancel the installation in Android.',
        );
        if (committed) {
          _installStatusPolls = 0;
          _installStatusTimer?.cancel();
          _installStatusTimer = Timer.periodic(
            const Duration(seconds: 2),
            (_) => unawaited(_checkInstallStatus()),
          );
          unawaited(_checkInstallStatus());
        }
      }
    } catch (_) {
      if (mounted && !committed) {
        setState(
          () => _message =
              'Installation could not start. Allow TetoTV to install unknown apps in Android settings, then retry.',
        );
      }
    } finally {
      if (mounted && !committed) {
        setState(() {
          _busy = false;
          _installing = false;
        });
      }
    }
  }

  Future<void> _checkInstallStatus() async {
    if (!mounted || _installStatusPollInFlight) return;
    _installStatusPollInFlight = true;
    _installStatusPolls++;
    try {
      final status = await AndroidTvBridge.instance.getTestApkInstallStatus();
      if (!mounted) return;
      if (status == 'installed' ||
          status == 'failed' ||
          _installStatusPolls >= 90) {
        _finishInstallStatus(status);
      }
    } catch (_) {
      // The OS may be replacing this process. Keep the result honest; never
      // infer that opening or committing a session means the update succeeded.
      if (mounted && _installStatusPolls >= 90) _finishInstallStatus('pending');
    } finally {
      _installStatusPollInFlight = false;
    }
  }

  void _finishInstallStatus(String status) {
    _installStatusTimer?.cancel();
    setState(() {
      _busy = false;
      _installing = false;
      _message = status == 'installed'
          ? 'Installation completed.'
          : status == 'failed'
          ? 'Android did not install the APK. Retry or check installation permissions.'
          : 'Installation is still pending in Android. Check the system installer before retrying.';
    });
    _actionFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateControllerProvider);
    ref.listen(appUpdateControllerProvider, (_, next) {
      if (!next.developerMode) _downloader?.cancel();
    });
    return LocalToolsScaffold(
      title: 'Install test APK',
      icon: Icons.science_outlined,
      backFocusNode: _backFocus,
      onBackDown: () {
        final target = !_busy ? _codeFocus : _actionFocus;
        if (target.context != null) requestTvFocusAndReveal(target);
      },
      onKeyEvent: (_, event) {
        if (_actionFocus.hasPrimaryFocus &&
            event.logicalKey == LogicalKeyboardKey.arrowUp) {
          if (event is KeyDownEvent || event is KeyRepeatEvent) {
            requestTvFocusAndReveal(!_busy ? _codeFocus : _backFocus);
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      children: [
        if (!PlatformCapabilities.apkInstallation)
          const LocalToolPanel(
            children: [
              LocalizedText(
                'APK installation is only available on Android. Use a Windows TetoTV release on this PC.',
              ),
            ],
          )
        else if (!update.loaded || !update.developerMode)
          const LocalToolPanel(
            children: [
              LocalizedText(
                'Enable Experimental options in Settings → System to use this tool.',
              ),
            ],
          )
        else
          LocalToolPanel(
            children: [
              const LocalizedText(
                'Enter an AFTVnews Downloader code for a public APK. Direct HTTPS, Google Drive, Dropbox and AnonFiles links are supported. No TetoTV account details are sent.',
              ),
              const SizedBox(height: 16),
              const LocalizedText(
                'Submit a code to download, verify, and install automatically. Test builds may be unstable. Android may still require permission or installation approval.',
              ),
              const SizedBox(height: 16),
              if (!_busy)
                TvTextInput(
                  key: const ValueKey('test-apk-code'),
                  controller: _code,
                  focusNode: _codeFocus,
                  labelText: 'Downloader code',
                  hintText: '9743043',
                  numericOnly: true,
                  maxLength: 10,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onExitDown: _actionFocus.requestFocus,
                  onExitUp: _backFocus.requestFocus,
                  restoreFocusAfterSubmit: false,
                  onChanged: (_) {
                    if (_info != null) {
                      setState(() {
                        _info = null;
                        _message = null;
                      });
                    }
                  },
                  onSubmitted: (_) => _download(),
                ),
              if (_busy && !_installing) ...[
                LinearProgressIndicator(
                  value: _total == null || _total! <= 0
                      ? null
                      : (_received / _total!).clamp(0, 1),
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr('Downloading APK: {size} MB', {
                    'size': (_received / 1048576).toStringAsFixed(1),
                  }),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Text(
                  context.tr(_message!),
                  key: const ValueKey('test-apk-status'),
                ),
              ],
              if (_info != null) ...[
                const SizedBox(height: 12),
                Text(
                  context.tr('Signed TetoTV APK • build {build} • {size} MB', {
                    'build': _info!.versionCode,
                    'size': (_received / 1048576).toStringAsFixed(1),
                  }),
                ),
              ],
              const SizedBox(height: 18),
              if (_installing)
                const LinearProgressIndicator()
              else
                TetoPanelButton(
                  focusNode: _actionFocus,
                  action: TetoPanelAction(
                    label: _busy
                        ? 'Cancel download'
                        : _info == null
                        ? 'Download & install'
                        : 'Install APK',
                    icon: _busy
                        ? Icons.close_rounded
                        : _info == null
                        ? Icons.download_rounded
                        : Icons.install_mobile_rounded,
                    primary: !_busy,
                    onPressed: _busy
                        ? () => _downloader?.cancel()
                        : _info == null
                        ? _download
                        : _install,
                  ),
                ),
              const SizedBox(height: 14),
              const LocalizedText(
                'Only APKs with the installed TetoTV signing key, matching device support, and the same or a higher Android build number can be installed. This does not publish a release or change your update channel.',
              ),
            ],
          ),
      ],
    );
  }
}
