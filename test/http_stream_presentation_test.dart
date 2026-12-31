import 'package:anime_tv/features/streaming/data/stremio_web_stream_provider.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_presentation.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('removes decorative emoji without deleting international titles', () {
    expect(
      cleanHttpStreamText('🐧 🧊 📡 🎞️ 📝 🇯🇵 日本語 • Lucky☆Star'),
      '日本語 • Lucky☆Star',
    );
  });
  test('formats HTTPS streams as a title, provider and technical detail', () {
    final result = httpStreamPresentation(
      name: '🐧 PenguPlay 🧊 1080p • VAPlayer',
      description:
          '📡 Example Show S01E16 • 🎞️ 1080p • H.264 • MKV • ~5.1 Mbps • 🛰️ Source: VAPlayer • 💾 836 MB • 📝 Subtitles: American-English, German',
      alternateTitle: '',
      provider: 'PenguPlay',
      fallback: 'Example Show • Episode 16',
    );
    expect(result.title, 'Example Show S01E16');
    expect(result.provider, 'PenguPlay • VAPlayer');
    expect(result.detail, 'H.264 • MKV • 836 MB • ~5.1 Mbps');
  });
  test('subtitle metadata is not used as a primary title', () {
    final result = httpStreamPresentation(
      name: '🐧 PenguPlay 1080p',
      description: 'Subtitles: English, German',
      alternateTitle: '',
      provider: 'PenguPlay',
      fallback: 'Example Show • Episode 16',
    );
    expect(result.title, 'Example Show • Episode 16');
  });
  test('flags inform language ranking before decoration is removed', () {
    final stream = StremioWebStreamProvider.parseStreams(
      {
        'streams': [
          {
            'url': 'https://video.example/episode.mp4',
            'name': '🐧 1080p 🇪🇸',
            'description': '📡 Example Show S01E16 • 🛰️ Source: Fixture',
          },
        ],
      },
      addon: const HttpStreamAddon(
        manifestUrl: 'https://addon.example/manifest.json',
      ),
      episode: const EpisodeReference(
        anilistMediaId: 1,
        title: 'Example Show',
        episode: 16,
      ),
    ).single;
    expect(stream.title, isNot(contains('🐧')));
    expect(stream.audioLanguages, contains('spa'));
    expect(stream.displayTitle, 'Example Show S01E16');
    final copy = stream.withAudioCapability(WebStreamAudioCapability.dub);
    expect(copy.displayTitle, stream.displayTitle);
    expect(copy.displayProvider, stream.displayProvider);
  });
}
