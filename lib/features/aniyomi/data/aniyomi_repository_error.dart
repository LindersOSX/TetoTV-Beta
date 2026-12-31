import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';
import 'package:dio/dio.dart';

/// Fixed classifications only. Repository URLs and arbitrary exception text
/// can contain credentials and must never be shown or added to diagnostics.
String aniyomiRepositoryErrorCode(Object error) {
  if (error is AniyomiRepositoryParseException) return error.code.name;
  if (error is DioException) return 'network_failed';
  if (error is AniyomiFailure) {
    return switch (error.code) {
      'download_failed' || 'download_timeout' => 'network_failed',
      'unsafe_resource' => 'unsafeResource',
      'download_limit_exceeded' => 'limitExceeded',
      'unsupported_anime_api' || 'unsupported_manga_api' => 'unsupported_api',
      _ => 'repository_failed',
    };
  }
  return 'repository_failed';
}

String aniyomiRepositoryErrorMessage(
  Object error,
) => switch (aniyomiRepositoryErrorCode(error)) {
  'invalidDocument' =>
    'This repository catalog is malformed or incomplete. Check that the URL points to a JSON or Protobuf catalog.',
  'unsafeResource' =>
    'This repository contains an unsafe address. Only public HTTPS addresses are supported.',
  'limitExceeded' =>
    'This repository exceeds the supported size or complexity limits.',
  'unsupportedFormat' =>
    'This repository format is not supported. Use a JSON or Protobuf extension catalog.',
  'delegatedIndex' =>
    'This repository links to another catalog. Add the direct catalog URL instead.',
  'obsoleteCatalog' =>
    'This old catalog has moved. Use the repository’s current index.pb URL.',
  'network_failed' =>
    'The repository could not be reached. Check your connection and the catalog URL, then try again.',
  'unsupported_api' =>
    'This extension requires an unsupported source API. TetoTV supports anime APIs 14, 16 and 17, and manga APIs 1.4, 1.5 and 1.6.',
  _ =>
    'The repository could not be added. Check the catalog URL and try again.',
};
