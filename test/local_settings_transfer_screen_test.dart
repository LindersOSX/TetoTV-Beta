import 'dart:async';
import 'dart:io';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/data/local_settings_transfer.dart';
import 'package:anime_tv/features/settings/data/nearby_transfer_discovery.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:anime_tv/features/settings/presentation/local_settings_transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/setup_sources_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadSetupCaptureFonts);
  late _Discovery discovery;
  late _Receiver receiver;
  var sends = 0;
  Future<void> Function()? sendAction;
  final device = NearbyTransferDevice(
    name: 'TetoTV TV abcd',
    address: InternetAddress('192.168.1.2'),
    port: 34567,
    session: 'abcdefghijklmnopqrstuv',
  );
  final service = SettingsBackupService(
    storage: const FlutterSecureStorage(),
    database: () =>
        throw StateError('navigation must not capture saved accounts'),
  );
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    receiver = _Receiver();
    discovery = _Discovery([device]);
    sends = 0;
    sendAction = null;
  });

  Widget screen({Future<NearbySettingsReceiver> Function()? factory}) =>
      LocalSettingsTransferScreen(
        service: service,
        discovery: discovery,
        receiverFactory: factory ?? () async => receiver,
        send: (selected, code, _) async {
          expect(selected.session, device.session);
          expect(code, '012345');
          sends++;
          await sendAction?.call();
        },
      );
  Widget app({double scale = 1, Widget? child}) => ProviderScope(
    child: MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: child ?? screen(),
    ),
  );
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> enterCode(WidgetTester tester, [String code = '012345']) async {
    await tap(tester, 'Send');
    await tap(tester, device.name);
    expect(
      find.byKey(const ValueKey('transfer-code')),
      findsOneWidget,
      reason:
          'stops=${discovery.stops}: ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).join(' / ')}',
    );
    tester
            .widget<TvTextInput>(find.byKey(const ValueKey('transfer-code')))
            .controller
            .text =
        code;
  }

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(1280, 720),
  ]) {
    testWidgets('camera-free receive and code entry fit $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(scale: size.width == 320 ? 1.4 : 1));
      await tester.pumpAndSettle();
      expect(find.text('Send'), findsOneWidget);
      expect(find.text('Receive'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      await tap(tester, 'Receive');
      expect(find.text('012 345'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Cancel');
      await enterCode(tester);
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('transfer-code')),
      );
      expect(input.numericOnly, isTrue);
      expect(input.maxLength, 6);
      expect(find.byKey(const ValueKey('transfer-link')), findsNothing);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Send setup');
      expect(sends, 1);
      expect(
        find.text(
          'Your setup was received. Review and approve the import on your new device.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
  testWidgets(
    'TV up/down focus and six digits require no clipboard or camera',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await enterCode(tester);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'transfer.code');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'transfer.action');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'transfer.code');
      await tap(tester, 'Cancel');
      expect(find.text('Send'), findsOneWidget);
    },
  );
  testWidgets('received setup returns to import review without applying it', (
    tester,
  ) async {
    SettingsBackupPreview? reviewed;
    await tester.pumpWidget(
      app(
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                reviewed = await Navigator.of(context)
                    .push<SettingsBackupPreview>(
                      MaterialPageRoute(builder: (_) => screen()),
                    );
              },
              child: const Text('Open transfer'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Open transfer');
    await tap(tester, 'Receive');
    final preview = SettingsBackupCodec.decodeLocal(
      SettingsBackupCodec.encodeLocal({
        'version': 1,
        'createdAt': 1720000000000,
        'settings': {'anilist_access_token': 'private-test-token'},
        'series': [],
        'mangaPreferences': [],
        'sources': [],
        'repositories': [],
        'addons': [],
      }),
    );
    receiver.result.complete(preview);
    await tester.pumpAndSettle();
    expect(identical(reviewed, preview), isTrue);
    expect(find.text('Open transfer'), findsOneWidget);
    expect(receiver.closed, isTrue);
    expect(sends, 0);
    // The injected service throws if the transfer screen tries to apply or
    // capture accounts. Only the parent's existing review handles the payload.
    expect(tester.takeException(), isNull);
  });
  testWidgets('system Back clears code entry and returns to transfer choices', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await enterCode(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-code')), findsNothing);
    expect(find.text('Receive'), findsOneWidget);
    expect(sends, 0);
  });
  testWidgets('short code cannot start a transfer', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await enterCode(tester, '123');
    await tap(tester, 'Send setup');
    expect(sends, 0);
    expect(
      find.text('Enter the six-digit code shown on the receiving device.'),
      findsOneWidget,
    );
  });
  testWidgets('incorrect code leaves input clear, focused and retryable', (
    tester,
  ) async {
    sendAction = () async => throw const SettingsBackupException(
      'That code did not match. Check the six digits on the receiving device.',
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await enterCode(tester);
    await tap(tester, 'Send setup');
    final input = tester.widget<TvTextInput>(
      find.byKey(const ValueKey('transfer-code')),
    );
    expect(input.controller.text, isEmpty);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'transfer.code');
    expect(find.byKey(const ValueKey('transfer-status')), findsOneWidget);
  });
  testWidgets(
    'empty nearby list has an obvious retry without IP or QR instructions',
    (tester) async {
      discovery = _Discovery([]);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tap(tester, 'Send');
      expect(find.text('Search again'), findsOneWidget);
      expect(
        find.text(
          'No nearby devices found. Check Wi-Fi on both devices, then search again.',
        ),
        findsOneWidget,
      );
      expect(find.byType(QrImageView), findsNothing);
      discovery.found = [device];
      await tap(tester, 'Search again');
      expect(find.text(device.name), findsOneWidget);
    },
  );
  testWidgets('expired receiver removes its code and permits a fresh Receive', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap(tester, 'Receive');
    receiver.result.completeError(
      const SettingsBackupException(
        'This code expired. Choose Receive for a new code.',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-receive-code')), findsNothing);
    expect(find.text('Receive'), findsOneWidget);
  });
  testWidgets('backgrounding closes receiver/discovery and removes its code', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap(tester, 'Receive');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(receiver.closed, isTrue);
    expect(discovery.stops, greaterThan(0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-receive-code')), findsNothing);
  });
  testWidgets(
    'receiver arriving after cancel cannot advertise or resurrect its screen',
    (tester) async {
      final starting = Completer<NearbySettingsReceiver>();
      await tester.pumpWidget(
        app(child: screen(factory: () => starting.future)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Receive'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      starting.complete(receiver);
      await tester.pumpAndSettle();
      expect(receiver.closed, isTrue);
      expect(discovery.advertisements, 0);
      expect(find.text('Receive'), findsOneWidget);
    },
  );
}

class _Discovery implements NearbyTransferDiscovery {
  _Discovery(this.found);
  List<NearbyTransferDevice> found;
  int advertisements = 0;
  int stops = 0;
  @override
  Future<void> advertise({required String session, required int port}) async {
    advertisements++;
  }

  @override
  Stream<List<NearbyTransferDevice>> discover() => Stream.value(found);
  @override
  Future<void> stop() async {
    stops++;
  }
}

class _Receiver implements NearbySettingsReceiver {
  Completer<SettingsBackupPreview>? _result;
  Completer<SettingsBackupPreview> get result =>
      _result ??= Completer<SettingsBackupPreview>();
  bool closed = false;
  @override
  String get code => '012345';
  @override
  String get session => 'abcdefghijklmnopqrstuv';
  @override
  int get port => 34567;
  @override
  Future<SettingsBackupPreview> get received => result.future;
  @override
  Future<void> close() async {
    closed = true;
    if (!result.isCompleted) {
      result.completeError(const SettingsBackupException('Pairing ended.'));
    }
  }
}
