import 'package:anime_tv/features/player/presentation/watch_party_player_dialog.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_public_identity_provider.dart';
import 'package:anime_tv/features/watch_together/data/watch_party_client.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);
  for (final size in [const Size(640, 400), const Size(1280, 720)]) {
    testWidgets(
      'Windows party panel has copy/close and preserves its room at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = _HudWatchPartyClient()..extraGuests = 12;
        final controller = WatchPartyController(client);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              watchPartyControllerProvider.overrideWith((_) => controller),
              watchPartyClientProvider.overrideWithValue(client),
              watchPartyPublicIdentityProvider.overrideWithValue(
                WatchPartyPublicIdentity.tryCreate(displayName: 'Teto Fan'),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showWatchPartyPlayerDialog(context),
                    child: const Text('Open party'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open party'));
        await tester.pumpAndSettle();
        final panel = tester.getRect(
          find.byKey(const ValueKey('player-watch-party-panel')),
        );
        expect(panel.width, lessThanOrEqualTo(360));
        expect(
          find.byKey(const ValueKey('windows-watch-party-close')),
          findsOneWidget,
        );
        expect(find.byTooltip('Copy code'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('player-watch-party-room-code-action')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('windows-watch-party-close')),
        );
        await tester.pumpAndSettle();
        expect(controller.state.isActive, isTrue);
        expect(client.leaveCalls, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
  test('player HUD labels total participant count as people watching', () {
    expect(watchPartyViewerCountLabel(-1), '0 people watching');
    expect(watchPartyViewerCountLabel(0), '0 people watching');
    expect(watchPartyViewerCountLabel(1), '1 person watching');
    expect(watchPartyViewerCountLabel(2), '2 people watching');
  });

  testWidgets(
    'player HUD creates a room, shows only code and users, and Back keeps it active',
    (tester) async {
      final client = _HudWatchPartyClient();
      final controller = WatchPartyController(client);
      final identity = WatchPartyPublicIdentity.tryCreate(
        displayName: 'Teto Fan',
        avatarUrl:
            'https://s4.anilist.co/file/anilistcdn/user/avatar/large/x.jpg',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            watchPartyControllerProvider.overrideWith((_) => controller),
            watchPartyClientProvider.overrideWithValue(client),
            watchPartyPublicIdentityProvider.overrideWithValue(identity),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showWatchPartyPlayerDialog(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump();

      expect(client.createCalls, 1);
      expect(client.publicIdentity?.displayName, 'Teto Fan');
      expect(
        find.byKey(const ValueKey('player-watch-party-dialog')),
        findsOneWidget,
      );
      expect(find.text('Watch Party room'), findsNothing);
      expect(find.textContaining('Watch Together'), findsNothing);
      expect(find.text('23456789'), findsOneWidget);
      expect(find.byKey(const ValueKey('player-watch-party-qr')), findsNothing);
      expect(
        find.textContaining('Closing this panel does not end'),
        findsNothing,
      );
      expect(find.textContaining('Stream URLs, tokens, headers'), findsNothing);
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'player.watch-party.copy',
      );

      expect(find.text('Host profile'), findsOneWidget);
      expect(find.text('Guest profile'), findsOneWidget);
      expect(find.textContaining('people watching'), findsNothing);
      expect(find.textContaining('guest ready'), findsNothing);
      for (final key in [
        'watch-party-media-card',
        'watch-party-sync-summary',
        'player-watch-party-timeline-status',
        'player-watch-party-resync',
        'player-watch-party-copy',
        'player-watch-party-close',
        'player-watch-party-leave',
        'player-watch-party-sync-earlier',
        'player-watch-party-sync-later',
      ]) {
        expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
      }
      await tester.tap(find.text('Guest profile'));
      await tester.pumpAndSettle();
      expect(find.text('Manage Guest profile'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('player-watch-party-transfer-host')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('player-watch-party-kick')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('player-watch-party-manage-cancel')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manage Guest profile'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('player-watch-party-dialog')),
        findsNothing,
      );
      expect(controller.state.isActive, isTrue);
      expect(client.leaveCalls, 0);

      // Dispose the overridden provider before its recurring room poll is due.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'the room code itself copies without creating or leaving a room',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final client = _HudWatchPartyClient();
      final controller = WatchPartyController(client);
      await _openPlayerWatchPartyDialog(tester, client, controller);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(copied, '23456789');
      expect(client.createCalls, 1);
      expect(client.leaveCalls, 0);
      expect(controller.state.isActive, isTrue);
      expect(
        find.byKey(const ValueKey('player-watch-party-message')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  for (final size in const [
    Size(320, 568),
    Size(800, 360),
    Size(960, 540),
    Size(1920, 1080),
  ]) {
    testWidgets('compact room fits code and users without scrolling at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _HudWatchPartyClient();
      final controller = WatchPartyController(client);
      await _openPlayerWatchPartyDialog(
        tester,
        client,
        controller,
        textScale: size.width < 960 ? 1.4 : 1,
      );
      final panel = tester.getRect(
        find.byKey(const ValueKey('player-watch-party-panel')),
      );
      final code = tester.getRect(find.text('23456789'));
      expect(panel.left, greaterThanOrEqualTo(14));
      expect(panel.right, lessThanOrEqualTo(size.width - 14));
      expect(panel.top, greaterThanOrEqualTo(14));
      expect(panel.bottom, lessThanOrEqualTo(size.height - 14));
      expect(code.left, greaterThanOrEqualTo(panel.left));
      expect(code.right, lessThanOrEqualTo(panel.right));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scroll.position.maxScrollExtent, 0);
      expect(panel.height, lessThan(size.height * .65));
      expect(find.text('Host profile'), findsOneWidget);
      expect(find.text('Guest profile'), findsOneWidget);
      for (final key in [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player.watch-party.copy',
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'player.watch-party.participant.abcdefghijklmnop',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'player.watch-party.copy',
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('compact-party-capture')),
        'player-party-minimal-${size.width.round()}',
      );
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('player-watch-party-dialog')),
        findsNothing,
      );
      expect(controller.state.isActive, isTrue);
      expect(client.leaveCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('large guest roster scrolls while the code stays visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _HudWatchPartyClient()
      ..snapshotRole = WatchPartyRole.guest
      ..extraGuests = 24;
    final controller = WatchPartyController(client);
    await _openPlayerWatchPartyDialog(
      tester,
      client,
      controller,
      textScale: 1.4,
    );
    final codeBefore = tester.getRect(find.text('23456789'));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'player.watch-party.details',
    );
    for (var i = 0; i < 30; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    expect(scroll.position.pixels, scroll.position.maxScrollExtent);
    expect(tester.getRect(find.text('23456789')), codeBefore);
    for (var i = 0; i < 30; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
    }
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'player.watch-party.copy',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('tap outside dismisses the panel without ending the party', (
    tester,
  ) async {
    final client = _HudWatchPartyClient();
    final controller = WatchPartyController(client);
    await _openPlayerWatchPartyDialog(tester, client, controller);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('player-watch-party-dialog')),
      findsNothing,
    );
    expect(controller.state.isActive, isTrue);
    expect(client.leaveCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'host can reach the end of a large roster without moving the code',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _HudWatchPartyClient()..extraGuests = 24;
      final controller = WatchPartyController(client);
      await _openPlayerWatchPartyDialog(
        tester,
        client,
        controller,
        textScale: 1.4,
      );
      final codeBefore = tester.getRect(find.text('23456789'));
      for (var i = 0; i < 35; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'player.watch-party.participant.guest-profile-0000000000000023',
      );
      final lastUser = tester.getRect(find.text('Additional guest profile 23'));
      final pane = tester.getRect(
        find.byKey(const ValueKey('player-watch-party-details-viewport')),
      );
      expect(lastUser.top, greaterThanOrEqualTo(pane.top));
      expect(lastUser.bottom, lessThanOrEqualTo(pane.bottom));
      expect(tester.getRect(find.text('23456789')), codeBefore);
      expect(client.leaveCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  for (final size in const [Size(320, 568), Size(800, 360)]) {
    testWidgets(
      'room creation failure keeps retry and dismissal usable at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = _HudWatchPartyClient()..failCreate = true;
        final controller = WatchPartyController(client);
        await _openPlayerWatchPartyDialog(
          tester,
          client,
          controller,
          textScale: 1.4,
          expectedFocus: 'player.watch-party.retry',
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-error')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-close')),
          findsOneWidget,
        );
        expect(client.createCalls, 1);
        client.failCreate = false;
        await tester.sendKeyEvent(
          size.width < 720
              ? LogicalKeyboardKey.arrowDown
              : LogicalKeyboardKey.arrowRight,
        );
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player.watch-party.close',
        );
        await tester.sendKeyEvent(
          size.width < 720
              ? LogicalKeyboardKey.arrowUp
              : LogicalKeyboardKey.arrowLeft,
        );
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player.watch-party.retry',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('23456789'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('player-watch-party-close')),
          findsNothing,
        );
        expect(controller.state.isActive, isTrue);
        expect(client.createCalls, 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  for (final action in const <String, String>{
    'player-watch-party-kick': 'kick',
    'player-watch-party-transfer-host': 'transfer',
  }.entries) {
    testWidgets('${action.value} restores participant focus to Copy code', (
      tester,
    ) async {
      final client = _HudWatchPartyClient();
      final controller = WatchPartyController(client);
      await _openPlayerWatchPartyDialog(tester, client, controller);

      final participant = find.byKey(
        const ValueKey('player-watch-party-participant-abcdefghijklmnop'),
      );
      expect(participant, findsOneWidget);
      await tester.tap(participant);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(action.key)));
      await tester.pumpAndSettle();

      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'player.watch-party.copy',
      );
      if (action.value == 'kick') {
        expect(participant, findsNothing);
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('focused participant leaving restores focus to Copy code', (
    tester,
  ) async {
    final client = _HudWatchPartyClient();
    final controller = WatchPartyController(client);
    await _openPlayerWatchPartyDialog(tester, client, controller);

    final participant = find.byKey(
      const ValueKey('player-watch-party-participant-abcdefghijklmnop'),
    );
    final focusable = find.descendant(
      of: participant,
      matching: find.byType(FocusableActionDetector),
    );
    final focusNode = tester
        .widget<FocusableActionDetector>(focusable)
        .focusNode!;
    focusNode.requestFocus();
    await tester.pump();
    expect(focusNode.hasPrimaryFocus, isTrue);

    client
      ..includeGuest = false
      ..revision += 1;
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump();
    await tester.pump();

    expect(participant, findsNothing);
    expect(
      tester.binding.focusManager.primaryFocus?.debugLabel,
      'player.watch-party.copy',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

Future<void> _openPlayerWatchPartyDialog(
  WidgetTester tester,
  _HudWatchPartyClient client,
  WatchPartyController controller, {
  double textScale = 1,
  String expectedFocus = 'player.watch-party.copy',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        watchPartyControllerProvider.overrideWith((_) => controller),
        watchPartyClientProvider.overrideWithValue(client),
        watchPartyPublicIdentityProvider.overrideWithValue(null),
      ],
      child: RepaintBoundary(
        key: const ValueKey('compact-party-capture'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showWatchPartyPlayerDialog(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pump();
  await tester.pump();
  await tester.pumpAndSettle();
  expect(tester.binding.focusManager.primaryFocus?.debugLabel, expectedFocus);
}

class _HudWatchPartyClient extends WatchPartyClient {
  _HudWatchPartyClient() : super(baseUrl: 'https://tetotv-bot.wisp.uno');

  var createCalls = 0;
  var leaveCalls = 0;
  var includeGuest = true;
  var extraGuests = 0;
  var failCreate = false;
  var snapshotRole = WatchPartyRole.host;
  var revision = 0;
  @override
  WatchPartyPublicIdentity? publicIdentity;

  @override
  void setPublicIdentity(WatchPartyPublicIdentity? identity) {
    super.setPublicIdentity(identity);
    publicIdentity = identity;
  }

  WatchPartySession get session => WatchPartySession(
    roomCode: '23456789',
    token: List.filled(48, 'a').join(),
    role: snapshotRole,
    expiresAt: DateTime.utc(2030),
    watchUrl: Uri.parse('https://tetotv-bot.wisp.uno/watch?room=23456789'),
  );

  @override
  Future<WatchPartyCreated> create() async {
    createCalls += 1;
    if (failCreate) throw const WatchPartyClientException('network_error');
    return WatchPartyCreated(session: session);
  }

  @override
  Future<WatchPartySnapshot> snapshot(WatchPartySession session) async =>
      _snapshot();

  WatchPartySnapshot _snapshot() => WatchPartySnapshot(
    roomCode: session.roomCode,
    role: snapshotRole,
    revision: revision,
    playing: false,
    position: Duration.zero,
    effectiveAt: DateTime.utc(2026),
    serverTime: DateTime.utc(2026),
    participantCount: 1 + (includeGuest ? 1 : 0) + extraGuests,
    readyCount: 1,
    rosterRevision: revision,
    participants: [
      WatchPartyParticipant(
        displayName: 'Host profile',
        role: snapshotRole == WatchPartyRole.host
            ? WatchPartyRole.host
            : WatchPartyRole.guest,
        ready: true,
      ),
      if (includeGuest)
        WatchPartyParticipant(
          displayName: 'Guest profile',
          participantId: 'abcdefghijklmnop',
          role: snapshotRole == WatchPartyRole.host
              ? WatchPartyRole.guest
              : WatchPartyRole.host,
          ready: false,
        ),
      for (var i = 0; i < extraGuests; i++)
        WatchPartyParticipant(
          displayName: 'Additional guest profile $i',
          participantId: 'guest-profile-${i.toString().padLeft(16, '0')}',
          role: WatchPartyRole.guest,
          ready: false,
        ),
    ],
    media: const WatchPartyMedia(
      kind: 'anilist',
      title: 'Synthetic episode title',
      anilistId: 9253,
      episode: 19,
    ),
    expiresAt: DateTime.utc(2030),
  );

  @override
  Future<WatchPartySnapshot> kick({
    required WatchPartySession session,
    required String participantId,
    required int baseRosterRevision,
  }) async {
    includeGuest = false;
    revision += 1;
    return _snapshot();
  }

  @override
  Future<WatchPartySnapshot> transferHost({
    required WatchPartySession session,
    required String participantId,
    required int baseRosterRevision,
  }) async {
    snapshotRole = WatchPartyRole.guest;
    revision += 1;
    return _snapshot();
  }

  @override
  Future<void> leave(WatchPartySession session) async {
    leaveCalls += 1;
  }
}
