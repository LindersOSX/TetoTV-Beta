import 'dart:async';

import 'package:anime_tv/features/settings/data/nearby_transfer_discovery.dart';
import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BonsoirPlatformInterface previous;
  late _Platform platform;
  setUp(() {
    previous = BonsoirPlatformInterface.instance;
    platform = _Platform();
    BonsoirPlatformInterface.instance = platform;
  });
  tearDown(() async {
    BonsoirPlatformInterface.instance = previous;
    await platform.broadcast.events.close();
    await platform.discovery.events.close();
  });

  test(
    'Windows advertises the same Android protocol without pairing secrets',
    () async {
      final discovery = DesktopNearbyTransferDiscovery();
      await discovery.advertise(session: 'abcdefghijklmnopqrstuv', port: 34567);
      final service = platform.service!;
      expect(service.type, '_tetotv-xfer._tcp');
      expect(service.attributes, {
        'v': '2',
        'session': 'abcdefghijklmnopqrstuv',
        'name': 'TetoTV PC',
      });
      expect(service.port, 34567);
      expect(service.attributes.keys, isNot(contains('code')));
      expect(platform.broadcast.starts, 1);
      await discovery.stop();
      expect(platform.broadcast.isStopped, isTrue);
    },
  );

  test(
    'cancelling Windows advertisement while initializing cannot start late',
    () async {
      platform.broadcast.pending = Completer<void>();
      final discovery = DesktopNearbyTransferDiscovery();
      final advertise = discovery.advertise(
        session: 'abcdefghijklmnopqrstuv',
        port: 34567,
      );
      await platform.broadcast.initializing.future;
      await discovery.stop();
      platform.broadcast.pending!.complete();
      await advertise;
      expect(platform.broadcast.starts, 0);
    },
  );
  test(
    'cancelling while an old advertisement stops cannot restart broadcasting',
    () async {
      final discovery = DesktopNearbyTransferDiscovery();
      await discovery.advertise(session: 'abcdefghijklmnopqrstuv', port: 34567);
      platform.broadcast.stopPending = Completer<void>();
      final replacement = discovery.advertise(
        session: 'abcdefghijklmnopqrstuw',
        port: 34568,
      );
      await platform.broadcast.stopping.future;
      await discovery.stop();
      platform.broadcast.stopPending!.complete();
      await replacement;
      expect(platform.broadcast.starts, 1);
    },
  );

  test(
    'cancelling Windows discovery while initializing cannot restart it',
    () async {
      platform.discovery.pending = Completer<void>();
      final discovery = DesktopNearbyTransferDiscovery();
      final completed = Completer<void>();
      final values = <List<NearbyTransferDevice>>[];
      discovery.discover().listen(values.add, onDone: completed.complete);
      await platform.discovery.initializing.future;
      await discovery.stop();
      platform.discovery.pending!.complete();
      await completed.future;
      expect(platform.discovery.starts, 0);
      expect(values, isEmpty);
    },
  );

  test(
    'Windows search bounds untrusted resolves and accepts Android private IP metadata',
    () async {
      final discovery = DesktopNearbyTransferDiscovery();
      final values = <List<NearbyTransferDevice>>[];
      final subscription = discovery.discover().listen(values.add);
      await platform.discovery.started.future;
      for (var i = 0; i < 80; i++) {
        platform.discovery.events.add(
          BonsoirDiscoveryServiceFoundEvent(
            service: BonsoirService(
              name: 'device$i',
              type: '_tetotv-xfer._tcp',
              port: 34567,
            ),
          ),
        );
      }
      expect(platform.discovery.resolves, 32);
      platform.discovery.events.add(
        BonsoirDiscoveryServiceResolvedEvent(
          service: BonsoirService(
            name: 'Android TV',
            type: '_tetotv-xfer._tcp',
            port: 34567,
            hostAddresses: ['8.8.8.8', '192.168.1.2'],
            attributes: {
              'v': '2',
              'session': 'abcdefghijklmnopqrstuv',
              'name': 'TetoTV TV',
            },
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(values.last.single.address.address, '192.168.1.2');
      expect(values.last.single.session, 'abcdefghijklmnopqrstuv');
      await discovery.stop();
      await subscription.cancel();
    },
  );
}

class _Action<T extends BonsoirEvent> extends BonsoirAction<T> {
  final events = StreamController<T>.broadcast(sync: true);
  final initializing = Completer<void>();
  final started = Completer<void>();
  final stopping = Completer<void>();
  Completer<void>? pending;
  Completer<void>? stopPending;
  int starts = 0;
  bool ready = false;
  bool stopped = false;
  @override
  Stream<T> get eventStream => events.stream;
  @override
  bool get isReady => ready;
  @override
  bool get isStopped => stopped;
  @override
  Future<void> initialize() async {
    if (!initializing.isCompleted) initializing.complete();
    await pending?.future;
    ready = true;
  }

  @override
  Future<void> start() async {
    starts++;
    if (!started.isCompleted) started.complete();
  }

  @override
  Future<void> stop() async {
    if (!stopping.isCompleted) stopping.complete();
    await stopPending?.future;
    stopped = true;
  }
}

class _Discovery extends _Action<BonsoirDiscoveryEvent> with ServiceResolver {
  int resolves = 0;
  @override
  Future<void> resolveService(BonsoirService service) async {
    resolves++;
  }

  @override
  bool supportsMdnsHostname() => false;
}

class _Platform extends BonsoirPlatformInterface {
  final broadcast = _Action<BonsoirBroadcastEvent>();
  final discovery = _Discovery();
  BonsoirService? service;
  @override
  BonsoirAction<BonsoirBroadcastEvent> createBroadcastAction(
    BonsoirService service, {
    bool printLogs = false,
  }) {
    this.service = service;
    return broadcast;
  }

  @override
  BonsoirAction<BonsoirDiscoveryEvent> createDiscoveryAction(
    String type, {
    bool printLogs = false,
  }) => discovery;
}
