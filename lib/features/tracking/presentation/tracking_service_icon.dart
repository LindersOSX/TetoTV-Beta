import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:flutter/material.dart';

/// Small local service wordmarks: no avatar/image request on TV focus changes.
/// The service name also remains available to screen readers and tooltips.
class TrackingServiceIcon extends StatelessWidget {
  const TrackingServiceIcon({
    required this.provider,
    this.size = 30,
    super.key,
  });
  final TrackingProvider provider;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: provider.displayName,
    child: Semantics(
      label: provider.displayName,
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: FittedBox(
          child: switch (provider) {
            TrackingProvider.anilist => const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'A',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'L',
                  style: TextStyle(
                    color: Color(0xff02a9ff),
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            TrackingProvider.myAnimeList => _mark(
              'MAL',
              const Color(0xff2e51a2),
            ),
            TrackingProvider.kitsu => _mark('K', const Color(0xfff75239)),
            TrackingProvider.simkl => _mark('S', const Color(0xff009bdb)),
          },
        ),
      ),
    ),
  );

  static Widget _mark(String text, Color color) => Container(
    width: 34,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.white,
        fontSize: text.length == 3 ? 12 : 23,
        height: 1,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}
