import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Windows reminders and calendar use the desktop scheduler, not Android intents', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, (call) async {
      calls.add(call);
      return call.method == 'scheduleReminder' ? true : 1;
    });
    addTearDown(() { debugDefaultTargetPlatformOverride = null; messenger.setMockMethodCallHandler(WindowsDesktopBridge.channel, null); });
    final at = DateTime.now().add(const Duration(hours: 1));
    expect(await AndroidTvBridge.instance.scheduleReminder(mediaId: 1, episode: 2, title: 'Synthetic show', airingAt: at), isTrue);
    expect((calls.single.arguments as Map)['atMillis'], at.subtract(const Duration(minutes: 10)).millisecondsSinceEpoch);
    expect(await AndroidTvBridge.instance.syncEpisodeReleaseNotifications([
      EpisodeReleaseNotification(mediaId: 1, episode: 2, title: 'Synthetic show', releaseAt: at, kind: EpisodeReleaseNotificationKind.simulcast),
    ]), 1);
    expect(calls.last.method, 'syncEpisodeReleaseNotifications');
    await AndroidTvBridge.instance.syncEpisodeReleaseNotifications([]);
    expect(calls.last.arguments, {'notifications': []});
  });

  test('episode notification bridge sends typed release alarms', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('dev.tetotv/android_tv');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    MethodCall? observed;
    messenger.setMockMethodCallHandler(channel, (call) async {
      observed = call;
      return 1;
    });
    final releaseAt = DateTime.utc(2026, 8, 25, 4, 30);

    final count = await AndroidTvBridge.instance
        .syncEpisodeReleaseNotifications([
          EpisodeReleaseNotification(
            mediaId: 42,
            episode: 3,
            title: 'A show',
            releaseAt: releaseAt,
            kind: EpisodeReleaseNotificationKind.simulcast,
          ),
        ]);

    expect(count, 1);
    expect(observed?.method, 'syncEpisodeReleaseNotifications');
    expect(observed?.arguments, {
      'notifications': [
        {
          'mediaId': 42,
          'episode': 3,
          'title': 'A show',
          'atMillis': releaseAt.millisecondsSinceEpoch,
          'kind': 'simulcast',
        },
      ],
    });
  });
}
