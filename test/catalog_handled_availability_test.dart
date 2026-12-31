import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/catalog_availability_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final status in [401, 403]) {
    test(
      'bare public HTTP $status denial is a known handled failure',
      () async {
        final client = AniListCatalogClient(dio: _failure(status));
        await expectLater(
          client.trending(),
          throwsA(
            isA<AniListCatalogException>()
                .having(
                  (e) => e.isExpectedServiceFailure,
                  'operational failure',
                  true,
                )
                .having(
                  (e) => e.httpStatus,
                  'status retained without payload',
                  status,
                )
                .having(
                  (e) => e.toString(),
                  'safe message',
                  'AniList rejected this request.',
                ),
          ),
        );
      },
    );
  }

  for (final status in [400, 403, 422]) {
    test('structured GraphQL error $status stays reportable', () async {
      final client = AniListCatalogClient(
        dio: _failure(status, message: 'Cannot query field invalidField.'),
      );
      await expectLater(
        client.trending(),
        throwsA(
          isA<AniListCatalogException>().having(
            (e) => e.isExpectedServiceFailure,
            'unexpected query error',
            false,
          ),
        ),
      );
    });
  }

  for (final surface in [
    CatalogCollectionSurface.staff,
    CatalogCollectionSurface.studio,
  ]) {
    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.connectionError,
      DioExceptionType.badResponse,
    ]) {
      test('$surface $type fallback outage is typed and safe', () async {
        final client = AniListCatalogClient(
          dio: _primaryDetailsThenFailure(),
          jikanDio: _failure(503, type: type),
        );
        await client.details(100);
        final operation = surface == CatalogCollectionSurface.staff
            ? client.staffAnime(81)
            : client.studioAnime(71);
        await expectLater(
          operation,
          throwsA(
            isA<CatalogCollectionUnavailableException>()
                .having((e) => e.surface, 'surface', surface)
                .having(
                  (e) => e.toString(),
                  'no provider URL',
                  isNot(contains('private.example')),
                )
                .having(
                  (e) => e.toString(),
                  'no secret',
                  isNot(contains('secret')),
                ),
          ),
        );
      });
    }

    test('$surface unexpected backup code failure stays reportable', () async {
      final client = AniListCatalogClient(
        dio: _primaryDetailsThenFailure(),
        jikanDio: _failure(503, type: DioExceptionType.unknown),
      );
      await client.details(100);
      await expectLater(
        surface == CatalogCollectionSurface.staff
            ? client.staffAnime(81)
            : client.studioAnime(71),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'unexpected',
            DioExceptionType.unknown,
          ),
        ),
      );
    });
  }

  for (final surface in [
    CatalogCollectionSurface.trending,
    CatalogCollectionSurface.seasonal,
    CatalogCollectionSurface.search,
    CatalogCollectionSurface.discover,
  ]) {
    test(
      '$surface exhausted network backups produce a recoverable Retry state',
      () async {
        final client = AniListCatalogClient(
          dio: _failure(503),
          jikanDio: _failure(503),
          kitsuDio: _failure(503),
        );
        final request = switch (surface) {
          CatalogCollectionSurface.trending => client.trending(),
          CatalogCollectionSurface.seasonal => client.seasonal(),
          CatalogCollectionSurface.search => client.search('test'),
          _ => client.discover(const CatalogFilters()),
        };
        await expectLater(
          request,
          throwsA(
            isA<CatalogCollectionUnavailableException>().having(
              (e) => e.surface,
              'surface',
              surface,
            ),
          ),
        );
      },
    );
  }
}

Dio _failure(
  int status, {
  String? message,
  DioExceptionType type = DioExceptionType.badResponse,
}) => Dio(BaseOptions(baseUrl: 'https://private.example/'))
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.reject(
        DioException(
          requestOptions: options,
          type: type,
          error: StateError('secret'),
          response: Response<Object?>(
            requestOptions: options,
            statusCode: status,
            data: message == null
                ? null
                : {
                    'errors': [
                      {'message': message, 'status': status},
                    ],
                  },
          ),
        ),
      ),
    ),
  );

Dio _primaryDetailsThenFailure() =>
    Dio(BaseOptions(baseUrl: 'https://graphql.anilist.co'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final query = (options.data as Map)['query'] as String;
            if (query.contains('query AnimeDetails')) {
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': {
                      'Media': {
                        'id': 100,
                        'title': {'english': 'Test'},
                        'studios': {
                          'nodes': [
                            {'id': 71, 'name': 'Studio Test'},
                          ],
                        },
                        'staff': {
                          'nodes': [
                            {
                              'id': 81,
                              'name': {'full': 'Staff Test'},
                            },
                          ],
                        },
                      },
                    },
                  },
                ),
              );
            } else {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response<Object?>(
                    requestOptions: options,
                    statusCode: 503,
                  ),
                ),
              );
            }
          },
        ),
      );
