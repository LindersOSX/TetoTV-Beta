import 'package:anime_tv/core/preferences/caption_position.dart';
import 'package:anime_tv/features/player/application/player_caption_style.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/data/settings_backup_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Original is the migration-safe default and does not change old show positions',
    () {
      const position = CaptionPosition();
      expect(position.enabled, isFalse);
      expect(position.preset, CaptionPositionPreset.original);
      final style = _style(position, fallback: 80);
      expect(style.mpvProperties['sub-pos'], '80');
      expect(style.mpvProperties['sub-align-y'], 'bottom');
      expect(style.mpvProperties['sub-margin-y'], '34');
      expect(style.mpvProperties['sub-ass-override'], 'scale');
      expect(style.media3Options['subtitlePosition'], 80);
      expect(style.media3Options['subtitleOverridePosition'], isFalse);
    },
  );

  for (final preset in CaptionPositionPreset.values.where(
    (v) => v != CaptionPositionPreset.custom,
  )) {
    test('preset $preset persists and reaches both engines', () {
      final position = CaptionPosition.fromPreset(preset);
      expect(CaptionPosition.decode(position.encode()), position);
      expect(position.preset, preset);
      final style = _style(position);
      expect(style.media3Options['subtitleOverridePosition'], position.enabled);
      expect(
        style.media3Options['subtitleVerticalAnchor'],
        position.anchor.name,
      );
      if (position.enabled) {
        expect(style.mpvProperties['sub-ass-override'], 'strip');
        expect(style.mpvProperties['sub-align-y'], position.anchor.name);
      }
    });
  }

  test('custom height clamps and malformed saved values preserve defaults', () {
    const custom = CaptionPosition(enabled: true, percent: 73);
    expect(custom.preset, CaptionPositionPreset.custom);
    expect(CaptionPosition.decode(custom.encode()), custom);
    expect(
      CaptionPosition.decode(
        const CaptionPosition(enabled: true, percent: -10).encode(),
      ).percent,
      20,
    );
    for (final raw in [
      null,
      '',
      'broken',
      '{}',
      '{"enabled":true,"anchor":"secret","percent":70}',
      '{"enabled":true,"anchor":"top","percent":"NaN"}',
    ]) {
      expect(CaptionPosition.decode(raw), const CaptionPosition());
    }
  });

  test('MPV maps anchored heights without double-applying the position', () {
    for (final entry in [
      (CaptionPositionPreset.top, 'top', 36.0),
      (CaptionPositionPreset.bottom, 'bottom', 36.0),
      (CaptionPositionPreset.raised, 'bottom', 129.6),
    ]) {
      final properties = _style(
        CaptionPosition.fromPreset(entry.$1),
      ).mpvProperties;
      expect(properties['sub-align-y'], entry.$2);
      expect(
        double.parse(properties['sub-margin-y']!),
        closeTo(entry.$3, .001),
      );
      expect(properties['sub-pos'], '100');
    }
    final centered = _style(
      const CaptionPosition(
        enabled: true,
        anchor: CaptionPositionAnchor.center,
        percent: 64,
      ),
    );
    expect(centered.mpvProperties['sub-pos'], '114.0');
    expect(centered.media3Options['subtitlePosition'], 64);
    final original = _style(const CaptionPosition());
    expect(original.mpvProperties['sub-align-y'], 'bottom');
    expect(original.mpvProperties['sub-margin-y'], '34');
    expect(original.mpvProperties['sub-ass-override'], 'scale');
  });

  test(
    'position restores, transfers, and resets with the rest of Caption Studio',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state.captionPosition, const CaptionPosition());
      final position = CaptionPosition.fromPreset(CaptionPositionPreset.top);
      await controller.setCaptionPosition(position);
      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.captionPosition, position);
      expect(isPortableSettingsKey('appearance_caption_position_v1'), isTrue);
      await restored.resetAppearance();
      expect(restored.state.captionPosition, const CaptionPosition());
      expect(await storage.read(key: 'appearance_caption_position_v1'), isNull);
    },
  );
}

PlayerCaptionStyle _style(CaptionPosition position, {int fallback = 100}) =>
    PlayerCaptionStyle(
      textSize: 34,
      textColor: 0xFFFFFFFF,
      backgroundColor: 0,
      outlineColor: 0xFF000000,
      outlineWidth: 2.5,
      position: position,
      fallbackPosition: fallback,
    );
