import 'dart:convert';

import 'package:anime_tv/core/discord/windows_discord_presence.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/local_media/domain/library_episode_source.dart';
import 'package:anime_tv/features/player/presentation/tv_player_screen.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    FlutterSecureStorage.setMockInitialValues({
      'discord_rich_presence_access_token': 'android-token-must-stay-private',
    });
    calls.clear();
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (
      call,
    ) async {
      calls.add(call);
      if (call.method == 'discordPoll') {
        return {
          'connected': true,
          'frames': [
            jsonEncode({'cmd': 'DISPATCH', 'evt': 'READY'}),
          ],
        };
      }
      return null;
    });
  });
  tearDown(() async {
    await WindowsDiscordPresence.instance.setEnabled(false);
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  test(
    'Windows keeps Android engines separate and exposes isolated APK compatibility',
    () async {
      expect(PlatformCapabilities.windows, isTrue);
      expect(PlatformCapabilities.media3, isFalse);
      expect(PlatformCapabilities.androidExtensions, isFalse);
      expect(PlatformCapabilities.aniyomiExtensions, isTrue);
      expect(
        useBuiltInMedia3(
          preference: PreferredPlayer.media3,
          platform: TargetPlatform.windows,
          isWeb: false,
        ),
        isFalse,
      );
      expect(
        hwdecForPlaybackMode(PlaybackDecoderMode.hardwareSafe),
        'auto-safe',
      );
      expect(hwdecForPlaybackMode(PlaybackDecoderMode.hardwareDirect), 'auto');
      expect(hwdecForPlaybackMode(PlaybackDecoderMode.software), 'no');
      expect(
        settingsExtensionBridgeForPlatform(),
        isA<WindowsSettingsExtensionBridge>(),
      );
    },
  );
  test(
    'Windows file documents accept selected local drives, not UNC or device paths',
    () {
      final document = LocalMediaDocument.fromMap({
        'uri': 'file:///C:/Videos/episode%201.mkv',
        'name': 'episode 1.mkv',
        'persistedReadPermission': true,
      });
      expect(
        isSafeLocalVideoDocument(document, requirePersistedPermission: true),
        isTrue,
      );
      for (final value in [
        'file://server/share/video.mkv',
        'file:///C:/video.mkv:secret',
        'file:///C:/video.mkv?token=secret',
        'file:///dev/video.mkv',
        'https://example.test/video.mkv',
      ]) {
        expect(
          () => LocalMediaDocument.fromMap({'uri': value}),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'Desktop Discord is opt-in, uses READY, and never reads or forwards Android OAuth',
    () async {
      const storage = FlutterSecureStorage();
      final controller = DiscordPresenceController(
        storage,
        DesktopDiscordPresencePlatform(),
      );
      try {
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.desktopClient, isTrue);
        expect(controller.state.enabled, isFalse);
        expect(calls, isEmpty);
        await controller.setEnabled(true);
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.connected, isTrue);
        await AndroidTvBridge.instance.updateMediaSession(
          title: 'Series part 2',
          episode: 3,
          position: const Duration(seconds: 20),
          duration: const Duration(minutes: 24),
          playing: true,
          artworkUrl: 'https://example.test/cover.jpg',
        );
        final payload =
            jsonDecode(
                  (calls
                              .lastWhere(
                                (call) => call.method == 'discordSetActivity',
                              )
                              .arguments
                          as Map)['json']
                      as String,
                )
                as Map;
        expect(payload['cmd'], 'SET_ACTIVITY');
        expect(payload['args']['activity']['details'], 'Series part 2');
        expect(payload['args']['activity']['state'], contains('Episode 3'));
        expect(
          jsonEncode(calls.map((call) => call.arguments).toList()),
          isNot(contains('android-token-must-stay-private')),
        );
        expect(
          await storage.read(key: 'discord_rich_presence_access_token'),
          'android-token-must-stay-private',
        );
        await controller.setEnabled(false);
        expect(controller.state.enabled, isFalse);
      } finally {
        controller.dispose();
        await Future<void>.delayed(Duration.zero);
      }
    },
  );
}
