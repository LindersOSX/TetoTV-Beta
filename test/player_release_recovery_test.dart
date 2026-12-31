import 'dart:async';

import 'package:anime_tv/features/player/presentation/player_control_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a synchronous native failure does not trap every later retry',
    () async {
      final coordinator = PlayerReleaseCoordinator(
        waitTimeout: const Duration(seconds: 12),
      );
      expect(
        await coordinator.release(
          () => throw StateError('native close failed'),
        ),
        isFalse,
      );
      expect(coordinator.lastFailure, isA<StateError>());
      expect(await coordinator.release(() async {}), isTrue);
      expect(coordinator.attemptCount, 2);
      expect(coordinator.lastFailure, isNull);
    },
  );

  testWidgets(
    'close deadline keeps ownership and retry joins pending release',
    (tester) async {
      final native = Completer<void>();
      final coordinator = PlayerReleaseCoordinator(
        waitTimeout: const Duration(seconds: 12),
      );
      var attempts = 0;
      Future<void> dispose() async {
        attempts++;
        await native.future;
      }

      final first = coordinator.release(dispose);
      await tester.pump();
      await tester.pump(const Duration(seconds: 12));
      expect(await first, isFalse);
      expect(coordinator.released, isFalse);
      expect(coordinator.lastFailure, isA<TimeoutException>());
      final retry = coordinator.release(dispose);
      await tester.pump();
      expect(
        attempts,
        1,
        reason: 'never dispose or detach twice while still pending',
      );
      native.complete();
      await tester.pump();
      expect(await retry, isTrue);
      expect(coordinator.released, isTrue);
      expect(coordinator.lastFailure, isNull);
      expect(await coordinator.release(dispose), isTrue);
      expect(attempts, 1);
    },
  );

  testWidgets(
    'late native failure remains observed and allows a safe new attempt',
    (tester) async {
      final native = Completer<void>();
      final coordinator = PlayerReleaseCoordinator(
        waitTimeout: const Duration(seconds: 12),
      );
      final first = coordinator.release(() => native.future);
      await tester.pump();
      await tester.pump(const Duration(seconds: 12));
      expect(await first, isFalse);
      native.completeError(StateError('release failed'));
      await tester.pump();
      expect(coordinator.released, isFalse);
      expect(coordinator.lastFailure, isA<StateError>());
      expect(await coordinator.release(() async {}), isTrue);
      expect(coordinator.attemptCount, 2);
    },
  );

  testWidgets('close recovery is remote selectable and does not auto exit', (
    tester,
  ) async {
    var retries = 0;
    final showRecovery = ValueNotifier(false);
    final playerRoot = FocusNode(debugLabel: 'closing-player-root');
    addTearDown(showRecovery.dispose);
    addTearDown(playerRoot.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            focusNode: playerRoot,
            autofocus: true,
            onKeyEvent: (_, event) =>
                handlePlayerReleaseRecoveryKey(event, onRetry: () => retries++),
            child: ValueListenableBuilder<bool>(
              valueListenable: showRecovery,
              builder: (_, visible, _) => visible
                  ? PlayerReleaseRecoveryPanel(onRetry: () => retries++)
                  : const Text('Closing player…'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, playerRoot);
    showRecovery.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(retries, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(retries, 1);
    await tester.sendKeyEvent(
      LogicalKeyboardKey.select,
      physicalKey: PhysicalKeyboardKey.select,
    );
    await tester.pump();
    expect(retries, 2);
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.pump();
    expect(retries, 2);
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.escape,
    );
    await tester.pump();
    expect(retries, 3);
    expect(tester.takeException(), isNull);
  });
}
