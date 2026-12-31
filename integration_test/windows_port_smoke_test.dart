import 'dart:io';

import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/diagnostics/report_operating_system.dart';
import 'package:anime_tv/core/platform/desktop_runtime.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/core/tv/windows_gamepad_input.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_js/quickjs/quickjs_runtime2.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'phone_setup_crypto_integration_test.dart' as pairing;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  pairing.main();

  testWidgets(
    'Windows bundled torrent JNI probe and process ownership (no peers)',
    (_) async {
      try {
        final capability = await AndroidTvBridge.instance
            .getDirectTorrentCapability();
        expect(capability.supported, isTrue);
        expect(capability.engine, 'libtorrent4j-windows');
        expect(capability.maximumFileBytes, 6 * 1024 * 1024 * 1024);
        expect(
          await AndroidTvBridge.instance.stopDirectTorrent('unknown-session'),
          isFalse,
        );
        expect(
          await WindowsDesktopBridge.channel.invokeMethod<bool>(
            'attachTorrentWorker',
            {'pid': pid},
          ),
          isFalse,
        );
      } finally {
        await WindowsDesktopBridge.channel.invokeMethod<void>(
          'closeTorrentWorker',
        );
      }
    },
  );

  testWidgets('Windows window geometry and optional system media controls', (
    _,
  ) async {
    final saved = await WindowsDesktopBridge.channel
        .invokeMapMethod<String, Object?>('getWindowPlacement');
    expect(validateWindowPlacement(saved), isNotNull);
    expect(
      await WindowsDesktopBridge.channel.invokeMethod<bool>(
        'restoreWindowPlacement',
        {'left': 0, 'top': 0, 'right': -1, 'bottom': 720, 'maximized': false},
      ),
      isFalse,
    );
    try {
      // Calls the real Windows SMTC adapter, but only with synthetic metadata.
      final available = await WindowsDesktopBridge.channel
          .invokeMethod<bool>('updateMediaSession', {
            'title': 'TetoTV synthetic media-control check',
            'episode': 1,
            'playing': false,
            'positionMs': 1000,
            'durationMs': 10000,
          });
      expect(available, isTrue);
    } finally {
      await WindowsDesktopBridge.channel.invokeMethod<void>(
        'clearMediaSession',
      );
    }
  });

  testWidgets(
    'Windows controller runtime initializes with bounded device data',
    (_) async {
      final result = await WindowsDesktopBridge.channel
          .invokeMapMethod<String, Object?>('pollGamepads');
      expect(result?['available'], isTrue);
      expect(result?['foreground'], isA<bool>());
      final controllers = result?['controllers'] as List;
      expect(controllers.length, lessThanOrEqualTo(8));
      for (final controller in controllers) {
        expect(GamepadSample.parse(controller), isNotNull);
      }
    },
  );

  testWidgets('Windows version and local encrypted credential round trip', (
    _,
  ) async {
    expect(Platform.isWindows, isTrue);
    final version = await AndroidTvBridge.instance.getAppVersion();
    expect(version.name, contains('1.0.84'));
    expect(version.code, 410084);
    final device = WindowsDesktopBridge.deviceDiagnostics();
    expect(device['platform'], 'windows');
    expect(device['architecture'], 'x86_64');
    expect(device['osMajor'], isA<int>());
    expect(device['osBuild'], isA<int>());
    expect(device['hardwareProbeStatus'], 'not_probed');
    final operatingSystem = ReportOperatingSystem.current(
      const TvDeviceProfile.unknown(),
    );
    expect(operatingSystem.name, 'windows');
    expect(operatingSystem.build, device['osBuild'].toString());
    for (final directory in [
      await getApplicationSupportDirectory(),
      await getApplicationCacheDirectory(),
    ]) {
      expect(path.basename(directory.path), 'TetoTV');
      expect(path.basename(directory.parent.path), 'TetoTV');
    }
    const storage = FlutterSecureStorage();
    final key = 'windows_port_smoke_${DateTime.now().microsecondsSinceEpoch}';
    try {
      await storage.write(key: key, value: 'synthetic-not-an-account');
      expect(await storage.read(key: key), 'synthetic-not-an-account');
    } finally {
      await storage.delete(key: key);
    }
    await WindowsDesktopBridge.channel.invokeMethod<void>('keepAwake', {
      'enabled': false,
    });
  });

  testWidgets('Windows SQLite transaction and portable JavaScript runtime', (
    _,
  ) async {
    await initializeDesktopDatabase();
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    try {
      await db.transaction((tx) async {
        await tx.execute('CREATE TABLE smoke (value TEXT NOT NULL)');
        await tx.insert('smoke', {'value': 'desktop'});
      });
      expect((await db.query('smoke')).single['value'], 'desktop');
    } finally {
      await db.close();
    }
    final runtime = QuickJsRuntime2(
      memoryLimit: 48 * 1024 * 1024,
      timeout: 1000,
    );
    try {
      final result = runtime.evaluate(
        'JSON.stringify({answer: 6 * 7, unicode: "漫画"})',
      );
      expect(result.isError, isFalse);
      expect(result.stringResult, contains('42'));
      expect(result.stringResult, contains('漫画'));
    } finally {
      runtime.dispose();
    }
  });

  testWidgets('Windows MPV renders, pauses, seeks and resumes with captions', (
    tester,
  ) async {
    MediaKit.ensureInitialized();
    final folder = await Directory.systemTemp.createTemp(
      'tetotv-windows-video-',
    );
    final video = File('${folder.path}/smoke.mp4');
    final bytes = await rootBundle.load('assets/videos/mpv_smoke.mp4');
    await video.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    final player = Player(
      configuration: const PlayerConfiguration(
        title: 'TetoTV Windows smoke',
        libass: true,
      ),
    );
    final controller = VideoController(
      player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
        hwdec: 'auto-safe',
      ),
    );
    final errors = <String>[];
    final errorSubscription = player.stream.error.listen(errors.add);
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Video(controller: controller, controls: NoVideoControls),
          ),
        ),
      );
      await player.open(Media(video.uri.toString()));
      final timeout = Stopwatch()..start();
      while ((player.state.width == null ||
              player.state.position < const Duration(milliseconds: 200)) &&
          timeout.elapsed < const Duration(seconds: 20)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(errors, isEmpty);
      expect(player.state.width, greaterThan(0));
      expect(player.state.height, greaterThan(0));
      expect(player.state.playing, isTrue);
      await player.pause();
      expect(player.state.playing, isFalse);
      await player.setSubtitleTrack(
        SubtitleTrack.data(
          '1\n00:00:00,000 --> 00:00:10,000\nWindows caption smoke\n',
          title: 'English',
          language: 'eng',
        ),
      );
      await player.seek(const Duration(milliseconds: 400));
      await player.play();
      await tester.pump(const Duration(milliseconds: 250));
      expect(player.state.playing, isTrue);
      expect(player.state.track.subtitle.id, isNot('no'));
    } finally {
      await player.pause();
      await tester.pumpWidget(const SizedBox.shrink());
      await errorSubscription.cancel();
      await player.dispose();
      await folder.delete(recursive: true);
    }
  });

  testWidgets(
    'Windows portable manga provider searches and returns chapters and pages',
    (_) async {
      final now = DateTime.utc(2026, 10, 17);
      final provider = SeanimeJavascriptMangaProvider(
        InstalledStreamingAddon(
          manifest: MarketplaceAddon(
            id: 'windows-smoke',
            name: 'Windows fixture',
            description: 'Synthetic local test',
            author: 'TetoTV',
            manifestUri: Uri.parse(
              'https://fixture.example.test/manifest.json',
            ),
            repositoryUrl: 'https://fixture.example.test/catalog.json',
            language: 'javascript',
            type: 'manga-provider',
            locale: 'en',
            version: '1.0.0',
            payloadUri: Uri.parse('https://fixture.example.test/provider.js'),
          ),
          payload: '''class Provider {
          async search(opts) { return [{ id: 'fixture', title: opts.query }]; }
          async findChapters(id) { return [{id: id + '-1', title: 'Chapter 1', chapter: '1', index: 0}]; }
          async findChapterPages(id) { return [{url: 'https://fixture.example.test/page.jpg', index: 0}]; }
        }''',
          enabled: true,
          installedAt: now,
          updatedAt: now,
        ),
        validateResultTarget: (_) async {},
      );
      final titles = await provider.search('Windows fixture');
      expect(titles.single.title, 'Windows fixture');
      final chapters = await provider.findChapters(titles.single.id);
      expect(chapters.single.chapterNumber, 1);
      final pages = await provider.findChapterPages(chapters.single.id);
      expect(pages.single.uri?.host, 'fixture.example.test');
    },
  );
}
