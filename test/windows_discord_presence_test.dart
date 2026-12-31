import 'dart:async';
import 'dart:convert';

import 'package:anime_tv/core/discord/windows_discord_presence.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final service = WindowsDiscordPresence.instance;
  final calls = <MethodCall>[];
  var connected = true;
  var frames = <String>[];
  final statuses = <Map<String, Object?>>[];
  StreamSubscription<Map<String, Object?>>? subscription;
  setUp(() async {
    calls.clear();
    statuses.clear();
    connected = true;
    frames = [
      jsonEncode({'cmd': 'DISPATCH', 'evt': 'READY'}),
    ];
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (
      call,
    ) async {
      calls.add(call);
      if (call.method == 'discordPoll') {
        final result = {'connected': connected, 'frames': frames};
        frames = [];
        return result;
      }
      return null;
    });
    subscription = service.events.listen(statuses.add);
  });
  tearDown(() async {
    await service.setEnabled(false);
    await subscription?.cancel();
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, null);
  });
  Map activity() =>
      (jsonDecode(
                (calls
                            .lastWhere(
                              (call) => call.method == 'discordSetActivity',
                            )
                            .arguments
                        as Map)['json']
                    as String,
              )
              as Map)['args']
          as Map;

  test(
    'retrying enabled Discord retains READY and sends the next title',
    () async {
      await service.setEnabled(true);
      await service.playback(
        title: 'Full title Part 2',
        episode: 7,
        position: const Duration(seconds: 10),
        duration: const Duration(minutes: 24),
        playing: true,
        share: true,
        artworkUrl: 'https://s4.anilist.co/cover.jpg',
      );
      final playing = activity()['activity'] as Map;
      expect(playing['type'], 3);
      expect(playing['status_display_type'], 2);
      expect(playing['details'], 'Full title Part 2');
      expect(
        playing['assets']['large_image'],
        'https://s4.anilist.co/cover.jpg',
      );
      expect(playing['assets']['large_text'], 'Full title Part 2');
      expect(playing['assets']['small_image'], 'tetotv_app_icon');
      await service.setEnabled(true); // Same pipe, no second READY event.
      await service.playback(
        title: 'Another full title',
        episode: 8,
        position: Duration.zero,
        duration: const Duration(minutes: 24),
        playing: false,
        share: true,
      );
      expect(calls.where((call) => call.method == 'discordEnable').length, 1);
      expect(activity()['activity']['details'], 'Another full title');
      expect(activity()['activity']['state'], 'Episode 8 · Paused');
      expect(activity()['activity']['status_display_type'], 2);
      expect(activity()['activity'].containsKey('timestamps'), isFalse);
    },
  );

  test(
    'reading and playback artwork omit private URLs and bound UTF-8 titles',
    () async {
      frames.insert(0, 'not valid JSON');
      await service.setEnabled(true);
      await service.reading(
        title: '漫画' * 100,
        chapterLabel: 'Chapter 3',
        page: 4,
        pageCount: 20,
        artworkUrl: 'http://192.168.1.1/private.jpg?token=secret',
      );
      final value = activity()['activity'] as Map;
      expect(
        utf8.encode(value['details'] as String).length,
        lessThanOrEqualTo(128),
      );
      expect(value['state'], 'Chapter 3 · Page 4 of 20');
      expect(value['status_display_type'], 2);
      expect(value['assets']['large_image'], 'tetotv_app_icon');
      expect(jsonEncode(value), isNot(contains('secret')));
      await service.clear();
      expect(activity()['activity'], isNull);
    },
  );

  test(
    'reading uses the manga title in compact status and keeps its profile cover',
    () async {
      await service.setEnabled(true);
      await service.reading(
        title: 'Steins;Gate - Hiyoku Renri no Sweets Honey',
        chapterLabel: 'Chapter 3',
        page: 4,
        pageCount: 20,
        artworkUrl: 'https://s4.anilist.co/manga-cover.jpg',
      );
      final reading = activity()['activity'] as Map;
      expect(reading['status_display_type'], 2);
      expect(reading['details'], 'Steins;Gate - Hiyoku Renri no Sweets Honey');
      expect(reading['state'], 'Chapter 3 · Page 4 of 20');
      expect(
        reading['assets']['large_image'],
        'https://s4.anilist.co/manga-cover.jpg',
      );
      expect(reading['assets']['small_text'], 'TetoTV');
    },
  );

  test(
    'private playback clears instead of exposing a compact title or cover',
    () async {
      await service.setEnabled(true);
      await service.playback(
        title: 'Private media',
        episode: 0,
        position: Duration.zero,
        duration: const Duration(minutes: 24),
        playing: true,
        share: false,
        artworkUrl: 'https://private.example/video.jpg?token=secret',
      );
      expect(activity()['activity'], isNull);
      expect(
        jsonEncode(
          calls
              .where((call) => call.method == 'discordSetActivity')
              .map((call) => call.arguments)
              .toList(),
        ),
        isNot(contains('secret')),
      );
    },
  );

  test(
    'reconnect sends current presence and an acknowledged activity clears errors',
    () async {
      await service.setEnabled(true);
      connected = false;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await service.reading(
        title: 'Latest manga',
        chapterLabel: 'Chapter 9',
        page: 3,
        pageCount: 10,
      );
      connected = true;
      frames = [
        jsonEncode({'cmd': 'DISPATCH', 'evt': 'READY'}),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(activity()['activity']['details'], 'Latest manga');
      frames = [
        jsonEncode({
          'cmd': 'SET_ACTIVITY',
          'evt': 'ERROR',
          'data': {'message': 'private-token-do-not-copy'},
        }),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(statuses.last['status'], 'activity_error');
      expect(
        jsonEncode(statuses),
        isNot(contains('private-token-do-not-copy')),
      );
      frames = [
        jsonEncode({'cmd': 'SET_ACTIVITY', 'evt': null}),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(statuses.last['status'], 'ready');
      expect(statuses.last.containsKey('error'), isFalse);
    },
  );
}
