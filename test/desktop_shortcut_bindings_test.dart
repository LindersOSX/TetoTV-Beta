import 'dart:convert';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('every action has a unique, valid default chord', () {
    final values = DesktopShortcutAction.values
        .map((a) => a.defaultChord)
        .toList();
    expect(values.toSet().length, values.length);
    for (final a in DesktopShortcutAction.values) {
      expect(
        shortcutValidationProblem(a, a.defaultChord),
        isNull,
        reason: a.name,
      );
      expect(ShortcutChord.fromJson(a.defaultChord.toJson()), a.defaultChord);
    }
    expect(isPortableSettingsKey(desktopShortcutsStorageKey), isFalse);
  });
  test(
    'rebind, disable and reset persist without changing other device settings',
    () async {
      const storage = FlutterSecureStorage();
      final controller = DesktopShortcutsController(storage);
      addTearDown(controller.dispose);
      await controller.rebind(
        DesktopShortcutAction.playPause,
        const ShortcutChord(LogicalKeyboardKey.keyK),
      );
      await controller.rebind(DesktopShortcutAction.mute, null);
      final restored = DesktopShortcutsController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(
        restored.state[DesktopShortcutAction.playPause]?.key,
        LogicalKeyboardKey.keyK,
      );
      expect(restored.state[DesktopShortcutAction.mute], isNull);
      await restored.resetAll();
      expect(
        restored.state[DesktopShortcutAction.playPause],
        DesktopShortcutAction.playPause.defaultChord,
      );
      expect(
        restored.state[DesktopShortcutAction.mute],
        DesktopShortcutAction.mute.defaultChord,
      );
      expect((await storage.readAll()).keys, [desktopShortcutsStorageKey]);
    },
  );
  test(
    'reject conflicting and protected keys without losing a saved binding',
    () async {
      final controller = DesktopShortcutsController(
        const FlutterSecureStorage(),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await expectLater(
        controller.rebind(
          DesktopShortcutAction.mute,
          DesktopShortcutAction.playPause.defaultChord,
        ),
        throwsA(isA<ShortcutConflict>()),
      );
      for (final chord in [
        const ShortcutChord(LogicalKeyboardKey.escape),
        const ShortcutChord(LogicalKeyboardKey.enter),
        const ShortcutChord(LogicalKeyboardKey.tab),
        const ShortcutChord(LogicalKeyboardKey.f4, alt: true),
        const ShortcutChord(LogicalKeyboardKey.keyC, control: true),
      ]) {
        await expectLater(
          controller.rebind(DesktopShortcutAction.mute, chord),
          throwsArgumentError,
        );
      }
      await expectLater(
        controller.rebind(
          DesktopShortcutAction.search,
          const ShortcutChord(LogicalKeyboardKey.keyG),
        ),
        throwsArgumentError,
      );
      expect(
        controller.state[DesktopShortcutAction.mute],
        DesktopShortcutAction.mute.defaultChord,
      );
    },
  );
  test('rapid different changes retain both bindings', () async {
    final controller = DesktopShortcutsController(const FlutterSecureStorage());
    addTearDown(controller.dispose);
    await controller.load();
    await Future.wait([
      controller.rebind(
        DesktopShortcutAction.playPause,
        const ShortcutChord(LogicalKeyboardKey.keyK),
      ),
      controller.rebind(
        DesktopShortcutAction.mute,
        const ShortcutChord(LogicalKeyboardKey.keyU),
      ),
    ]);
    final reloaded = DesktopShortcutsController(const FlutterSecureStorage());
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(
      reloaded.state[DesktopShortcutAction.playPause]?.key,
      LogicalKeyboardKey.keyK,
    );
    expect(
      reloaded.state[DesktopShortcutAction.mute]?.key,
      LogicalKeyboardKey.keyU,
    );
  });
  for (final value in [
    'broken',
    '{"schema":5}',
    jsonEncode({
      'schema': 1,
      'bindings': {
        'mute': {'key': 999999999},
      },
    }),
    jsonEncode({
      'schema': 1,
      'bindings': {
        'mute': DesktopShortcutAction.playPause.defaultChord.toJson(),
      },
    }),
  ]) {
    test(
      'malformed or conflicting saved data safely uses defaults: $value',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          desktopShortcutsStorageKey: value,
        });
        final controller = DesktopShortcutsController(
          const FlutterSecureStorage(),
        );
        addTearDown(controller.dispose);
        await controller.load();
        expect(controller.state.loaded, isTrue);
        expect(
          controller.state[DesktopShortcutAction.mute],
          DesktopShortcutAction.mute.defaultChord,
        );
      },
    );
  }
  test(
    'main keyboard and numpad zoom aliases share the same conflict identity',
    () {
      expect(
        const ShortcutChord(
          LogicalKeyboardKey.numpadAdd,
          control: true,
        ).canonical,
        const ShortcutChord(LogicalKeyboardKey.equal, control: true),
      );
      expect(
        const ShortcutChord(
          LogicalKeyboardKey.equal,
          control: true,
          shift: true,
        ).canonical,
        const ShortcutChord(LogicalKeyboardKey.equal, control: true),
      );
    },
  );
}
