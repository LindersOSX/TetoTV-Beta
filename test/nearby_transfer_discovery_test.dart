import 'dart:async';

import 'package:anime_tv/features/settings/data/nearby_transfer_discovery.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.tetotv/android_tv');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  const session = 'abcdefghijklmnopqrstuv';
  setUp(() => calls.clear());
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'receiver advertises only public session/port metadata, never a PIN or key',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      final discovery = AndroidNearbyTransferDiscovery();
      await discovery.advertise(session: session, port: 34567);
      expect(calls.single.method, 'advertiseSettingsTransfer');
      expect(calls.single.arguments, {'session': session, 'port': 34567});
      await discovery.stop();
      expect(calls.last.method, 'stopSettingsTransferNearby');
    },
  );

  test(
    'nearby search filters invalid locations, deduplicates and stops after cancellation',
    () async {
      final good = {
        'version': 2,
        'host': '192.168.1.3',
        'port': 34567,
        'session': session,
        'name': 'TetoTV TV abcd',
      };
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'listSettingsTransferDevices') {
          return [
            good,
            good,
            {...good, 'host': '8.8.8.8'},
          ];
        }
        return null;
      });
      final discovery = AndroidNearbyTransferDiscovery();
      final found = await discovery.discover().first;
      expect(found.length, 1);
      expect(found.single.session, session);
      await discovery.stop();
      expect(calls.first.method, 'startSettingsTransferDiscovery');
      expect(
        calls.any((c) => c.method == 'stopSettingsTransferNearby'),
        isTrue,
      );
      expect(
        calls.any((c) => c.method.toLowerCase().contains('clipboard')),
        isFalse,
      );
    },
  );

  test('cancelled lookup cannot deliver a late nearby-device result', () async {
    final pending = Completer<Object?>();
    final requested = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listSettingsTransferDevices') {
        requested.complete();
        return pending.future;
      }
      return null;
    });
    final discovery = AndroidNearbyTransferDiscovery();
    final values = <List<NearbyTransferDevice>>[];
    final completed = Completer<void>();
    discovery.discover().listen(values.add, onDone: completed.complete);
    await requested.future;
    await discovery.stop();
    pending.complete([
      {
        'version': 2,
        'host': '192.168.1.3',
        'port': 34567,
        'session': session,
        'name': 'TetoTV TV abcd',
      },
    ]);
    await completed.future;
    expect(values, isEmpty);
  });

  test(
    'native registration failure is surfaced rather than silently waiting',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'unavailable'),
      );
      await expectLater(
        AndroidNearbyTransferDiscovery().advertise(
          session: session,
          port: 34567,
        ),
        throwsA(isA<PlatformException>()),
      );
    },
  );
}
