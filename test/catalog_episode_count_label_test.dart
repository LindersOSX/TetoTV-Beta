import 'package:anime_tv/features/catalog/presentation/catalog_episode_count_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('count and average duration share one compact line', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Column(
            children: [
              for (final duration in <int?>[24, null, 0, -1])
                Text(
                  catalogEpisodeCountLabel(
                    context,
                    episodes: 12,
                    durationMinutes: duration,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('12 episodes • 24m'), findsOneWidget);
    expect(find.text('12 episodes'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
