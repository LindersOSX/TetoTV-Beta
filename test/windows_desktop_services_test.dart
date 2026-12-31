import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_external_players.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Known players are discovered without PATH or imported executable paths',
    () async {
      final checked = <String>[];
      final launches = <(String, List<String>)>[];
      final players = WindowsExternalPlayers(
        environment: {
          'ProgramFiles': r'C:\Program Files',
          'PATH': r'Z:\untrusted',
        },
        fileExists: (path) async {
          checked.add(path);
          return path.endsWith(r'VLC\vlc.exe');
        },
        launch: (exe, args) async => launches.add((exe, args)),
      );
      expect(await players.installed(), {'windows.vlc': 'VLC media player'});
      expect(
        checked.every((path) => path.startsWith(r'C:\Program Files\')),
        isTrue,
      );
      expect(
        await players.open(
          playerId: 'windows.vlc',
          uri: Uri.parse('https://video.test/movie.mkv?part=1'),
        ),
        isTrue,
      );
      expect(launches.single.$2, [
        '--play-and-exit',
        '--no-video-title-show',
        '--',
        'https://video.test/movie.mkv?part=1',
      ]);
      expect(
        await players.open(
          playerId: r'C:\evil.exe',
          uri: Uri.parse('https://video.test/movie'),
        ),
        isFalse,
      );
      expect(
        await players.open(
          playerId: 'org.videolan.vlc',
          uri: Uri.parse('https://video.test/movie'),
        ),
        isFalse,
      );
      expect(
        await players.open(
          playerId: 'windows.mpv',
          uri: Uri.parse('https://video.test/movie'),
        ),
        isFalse,
      );
      expect(launches, hasLength(1));
      await players.open(
        playerId: 'windows.vlc',
        uri: Uri.parse('https://video.test/movie.mkv'),
        position: const Duration(seconds: 125),
      );
      expect(launches.last.$2, contains('--start-time=125.000'));
    },
  );
  test('External handoff rejects shell/UNC/device/credential targets', () {
    for (final value in [
      r'\\server\video.mkv',
      r'\\?\C:\video.mkv',
      r'C:\video.mkv:secret',
      '--script=evil',
      'relative.mkv',
    ]) {
      expect(
        () => windowsExternalMediaTarget(localPath: value),
        throwsArgumentError,
      );
    }
    for (final value in [
      'file:///C:/video.mkv',
      'https://user:pass@video.test/movie',
      'javascript:run()',
      'http://video.test/movie#script',
    ]) {
      expect(
        () => windowsExternalMediaTarget(uri: Uri.parse(value)),
        throwsArgumentError,
      );
    }
    expect(
      windowsExternalMediaTarget(localPath: r'D:\Videos\Episode one.mkv'),
      r'D:\Videos\Episode one.mkv',
    );
  });
  test(
    'Window placement validates geometry without dropping negative monitor coordinates',
    () {
      final good = {
        'left': -1280,
        'top': 0,
        'right': 0,
        'bottom': 720,
        'maximized': true,
      };
      expect(validateWindowPlacement(good), good);
      for (final change in [
        {'left': 1.5},
        {'right': -2000},
        {'bottom': 200000},
        {'maximized': 'yes'},
      ]) {
        expect(validateWindowPlacement({...good, ...change}), isNull);
      }
    },
  );
  test(
    'Window state atomically saves and restores only validated placement',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-window-test-',
      );
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final good = {
        'left': 20,
        'top': 30,
        'right': 1300,
        'bottom': 750,
        'maximized': false,
      };
      messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'getWindowPlacement' ? good : null;
      });
      try {
        final state = WindowsWindowState(directory: () async => directory);
        await state.save();
        await state.save();
        await state.restore();
        expect(calls.last.method, 'restoreWindowPlacement');
        expect(calls.last.arguments, good);
        final file = File('${directory.path}/window-placement.json');
        await file.writeAsString(jsonEncode({'left': 'bad'}));
        final before = calls.length;
        await state.restore();
        expect(calls.length, before);
      } finally {
        messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, null);
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'Close waits for cleanup, failure cancels close, and unregister removes stale media',
    () async {
      final lifecycle = WindowsLifecycle();
      final order = <String>[];
      final remove = lifecycle.register(
        onClose: () async {
          order.add('close');
          return false;
        },
        onSuspend: () async {
          order.add('suspend');
        },
      );
      await lifecycle.suspend();
      expect(await lifecycle.prepareClose(), isFalse);
      expect(order, ['suspend', 'close']);
      remove();
      expect(await lifecycle.prepareClose(), isTrue);
      await lifecycle.suspend();
      expect(order, ['suspend', 'close']);
    },
  );
}
