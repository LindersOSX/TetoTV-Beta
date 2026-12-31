import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  test(
    'actual catalog accepts all release queries and optional preview capture',
    () async {
      final dio =
          Dio(
              BaseOptions(
                baseUrl: 'https://graphql.anilist.co',
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
              ),
            )
            ..interceptors.add(
              InterceptorsWrapper(
                onError: (error, handler) {
                  final data = error.response?.data;
                  final errors = data is Map ? data['errors'] : null;
                  debugPrint(
                    'Public catalog status ${error.response?.statusCode}; errors: ${errors is List ? jsonEncode(errors.take(3).toList()) : 'none'}',
                  );
                  handler.next(error);
                },
              ),
            );
      final client = AniListCatalogClient(dio: dio);
      final first = await client.latestReleases();
      expect(first.items, isNotEmpty);
      expect(
        first.items.every(
          (release) =>
              !release.anime.isAdult && !release.releasedAt.isAfter(first.asOf),
        ),
        true,
      );
      for (final kind in [
        LatestReleaseKind.episodes,
        LatestReleaseKind.movies,
        LatestReleaseKind.specials,
      ]) {
        final page = await client.latestReleases(kind: kind, asOf: first.asOf);
        expect(page.items.every((release) => release.kind == kind), true);
      }
      final ids = first.items
          .take(3)
          .map((release) => release.anime.id)
          .toSet();
      final own = await client.latestReleases(mediaIds: ids, asOf: first.asOf);
      expect(
        own.items.every((release) => ids.contains(release.anime.id)),
        true,
      );
      if (!const bool.fromEnvironment('CAPTURE_LATEST_RELEASES')) return;
      final directory = Directory('build/latest-release-visuals/fixtures');
      await directory.create(recursive: true);
      final rows = <Map<String, Object?>>[];
      final images = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 12),
          followRedirects: false,
        ),
      );
      for (final release in first.items.take(14)) {
        final anime = release.anime;
        rows.add({
          'id': anime.id,
          'title': anime.title,
          'episodes': anime.episodes,
          'score': anime.score,
          'format': anime.format,
          'status': anime.status,
          'releasedAt': release.releasedAt.toIso8601String(),
          'kind': release.kind.name,
          'episode': release.episode,
          'dateOnly': release.dateOnly,
        });
        final uri = Uri.tryParse(anime.coverImageUrl ?? '');
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host != 's4.anilist.co' ||
            uri.hasPort ||
            uri.userInfo.isNotEmpty) {
          continue;
        }
        final cancel = CancelToken();
        final response = await images.get<List<int>>(
          uri.toString(),
          cancelToken: cancel,
          options: Options(responseType: ResponseType.bytes),
          onReceiveProgress: (received, total) {
            if (received > 3 * 1024 * 1024 || total > 3 * 1024 * 1024) {
              cancel.cancel();
            }
          },
        );
        final bytes = response.data!;
        expect(bytes.length, lessThanOrEqualTo(3 * 1024 * 1024));
        await File('${directory.path}/${anime.id}.jpg').writeAsBytes(bytes);
      }
      await File(
        '${directory.path}/releases.json',
      ).writeAsString(jsonEncode(rows));
    },
    skip: !const bool.fromEnvironment('TETOTV_LIVE_LATEST_RELEASES'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
