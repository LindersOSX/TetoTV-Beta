import 'dart:io';

import 'package:anime_tv/core/diagnostics/aniyomi_failure_details.dart';
import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_web_provider.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'every fixed Aniyomi hint survives formatting and is translated at display time only',
    () {
      final cases = <AniyomiFailure>[
        const AniyomiFailure('extension_local_proxy_required'),
        const AniyomiFailure('extension_execution_failed'),
        const AniyomiFailure(
          'unsupported_extension_capability',
          capabilityCode: 'catalog_only',
        ),
        for (final capability in [
          'media_native_arguments',
          'media_header',
          'media_rows_rejected',
        ])
          AniyomiFailure(
            'unsupported_extension_capability',
            brokerStatusCode: 200,
            brokerStatusClass: '2xx',
            capabilityCode: capability,
          ),
        for (final status in [401, 403, 451, 429, 404, 410, 500, 503, 599])
          AniyomiFailure(
            'extension_execution_failed',
            brokerStatusCode: status,
            brokerStatusClass: '${status ~/ 100}xx',
          ),
        for (final reason in [
          'network_dns',
          'network_tls',
          'network_timeout',
          'network_connect',
        ])
          AniyomiFailure(
            'extension_execution_failed',
            brokerFailure: 'network',
            brokerReason: reason,
          ),
      ];
      for (final native in cases) {
        final failure = AniyomiWebProviderFailure.fromNative(
          operation: 'videos',
          failure: native,
        );
        final source = failure.toString().split(' [stage=').first;
        final formatted = seanimeProviderFailureMessage(failure);
        expect(
          source.length,
          lessThanOrEqualTo(180),
          reason: 'Fixed UI keys must not be truncated before translation.',
        );
        expect(formatted, source);
        for (final language in AppLanguage.values) {
          final translated = TetoLocalizations(language).text(formatted);
          if (language == AppLanguage.english) {
            expect(translated, source);
          } else {
            expect(
              TetoLocalizations.catalogs.any(
                (catalog) =>
                    catalog[language.code]?.containsKey(source) ?? false,
              ),
              isTrue,
            );
            expect(
              translated,
              isNot(source),
              reason: '${language.code}: $source',
            );
          }
        }
        expect(
          seanimeProviderFailureMessage(failure),
          source,
          reason: 'Locale selection must not rewrite the report/error source.',
        );
      }
    },
  );
  test(
    'unsupported player options are distinct from a source returning none',
    () {
      final hint = aniyomiProviderFailureHint(
        statusCode: 200,
        capabilityCode: 'media_native_arguments',
      );
      expect(hint, contains('player options TetoTV does not support'));
    },
  );
  test(
    'external provider wording remains unchanged by the localization catalog',
    () {
      const source = 'External provider text Ω 日本語';
      final formatted = seanimeProviderFailureMessage(StateError(source));
      expect(formatted, source);
      for (final language in AppLanguage.values) {
        expect(TetoLocalizations(language).text(formatted), source);
      }
    },
  );
  test(
    'exact statuses and fixed capabilities survive native and persisted boundaries',
    () {
      final failure = AniyomiFailure.fromNative({
        'error': 'extension_execution_failed',
        'stage': 'source_videos',
        'cause': 'io',
        'broker_failure': 'network',
        'broker_reason': 'network_tls',
        'broker_status_class': '4xx',
        'broker_status_code': 429,
        'capability_code': 'anime_hoster_video_parse',
        'message': 'PRIVATE_PROVIDER_TOKEN',
      });
      final saved =
          sanitizeDiagnosticContext(
                failure.diagnosticFields,
                component: 'aniyomi-runtime',
              )
              as Map;
      expect(saved['broker_status_code'], 429);
      expect(saved['broker_reason'], 'network_tls');
      expect(saved['capability_code'], 'anime_hoster_video_parse');
      expect(saved.toString(), isNot(contains('PRIVATE_PROVIDER_TOKEN')));
    },
  );

  test(
    'invalid or inconsistent native status and capability details are discarded',
    () {
      for (final value in <Object?>[
        null,
        '403',
        'PRIVATE_TOKEN',
        403.5,
        99,
        600,
        999999,
      ]) {
        final failure = AniyomiFailure.fromNative({
          'error': 'extension_execution_failed',
          'broker_status_class': '4xx',
          'broker_status_code': value,
          'capability_code': 'PRIVATE_TOKEN',
          'broker_reason': 'PRIVATE_REASON',
        });
        expect(failure.brokerStatusCode, isNull);
        expect(failure.capabilityCode, isNull);
        expect(failure.brokerReason, isNull);
        expect(failure.diagnosticFields.toString(), isNot(contains('PRIVATE')));
      }
      expect(
        AniyomiFailure.fromNative({
          'error': 'extension_execution_failed',
          'broker_status_class': '2xx',
          'broker_status_code': 403,
        }).brokerStatusCode,
        isNull,
      );
    },
  );

  test(
    'persistence independently rejects arbitrary status and capability values',
    () {
      final saved =
          sanitizeDiagnosticContext({
                'broker_status_code': 'PRIVATE_STATUS',
                'broker_reason': 'PRIVATE_REASON',
                'capability_code': 'PRIVATE_CAPABILITY',
                'url': 'https://private.invalid',
              }, component: 'aniyomi-runtime')
              as Map;
      expect(saved.keys, isNot(contains('broker_status_code')));
      expect(saved.keys, isNot(contains('broker_reason')));
      expect(saved.keys, isNot(contains('capability_code')));
      expect(saved.toString(), isNot(contains('PRIVATE')));
      expect(saved.toString(), isNot(contains('private.invalid')));
    },
  );

  test(
    'tracker-only extensions explain the limitation without unlinking account advice',
    () {
      final failure = AniyomiWebProviderFailure.fromNative(
        operation: 'videos',
        failure: AniyomiFailure.fromNative({
          'error': 'unsupported_extension_capability',
          'cause': 'unsupported_capability',
          'stage': 'source_hosters',
          'capability_code': 'catalog_only',
          'message': 'PRIVATE_TOKEN',
        }),
      );
      expect(failure.reason, 'runtime_api');
      expect(
        seanimeProviderFailureMessage(failure),
        contains('not playable streams'),
      );
      expect(
        seanimeProviderFailureMessage(failure),
        contains('does not need to be removed'),
      );
      expect(failure.toString(), isNot(contains('PRIVATE_TOKEN')));
    },
  );

  for (final fixture in <({int code, String phrase})>[
    (code: 429, phrase: 'limiting requests'),
    (code: 401, phrase: 'refused the request'),
    (code: 403, phrase: 'refused the request'),
    (code: 451, phrase: 'refused the request'),
    (code: 404, phrase: 'endpoint is unavailable'),
    (code: 410, phrase: 'endpoint is unavailable'),
    (code: 503, phrase: 'server returned an error'),
  ]) {
    test('HTTP ${fixture.code} gets actionable fixed source-picker text', () {
      final failure = AniyomiWebProviderFailure.fromNative(
        operation: 'search',
        failure: AniyomiFailure.fromNative({
          'error': 'extension_execution_failed',
          'cause': 'io',
          'broker_status_class': '${fixture.code ~/ 100}xx',
          'broker_status_code': fixture.code,
        }),
      );
      expect(seanimeProviderFailureMessage(failure), contains(fixture.phrase));
    });
  }

  for (final fixture in <({String reason, String phrase})>[
    (reason: 'network_dns', phrase: 'could not be resolved'),
    (reason: 'network_tls', phrase: 'secure connection'),
    (reason: 'network_timeout', phrase: 'timed out'),
    (reason: 'network_connect', phrase: 'Could not connect'),
  ]) {
    test('${fixture.reason} survives the UI and report boundaries', () {
      final native = AniyomiFailure.fromNative({
        'error': 'extension_execution_failed',
        'cause': 'io',
        'broker_failure': 'network',
        'broker_reason': fixture.reason,
      });
      expect(
        seanimeProviderFailureMessage(
          AniyomiWebProviderFailure.fromNative(
            operation: 'episodes',
            failure: native,
          ),
        ),
        contains(fixture.phrase),
      );
      expect(
        (sanitizeDiagnosticContext(
              native.diagnosticFields,
              component: 'aniyomi-runtime',
            )
            as Map)['broker_reason'],
        fixture.reason,
      );
    });
  }

  test(
    'new capability and reason vocabularies match the native closed schema',
    () {
      final kotlin = File(
        'android/aniyomi-compat/src/main/kotlin/dev/animetv/anime_tv/aniyomi/compat/AniyomiRuntimeFailure.kt',
      ).readAsStringSync();
      final videoRowEnum = RegExp(
        r'enum class AniyomiVideoRowCapability[^{}]*\{([^}]+)\}',
      ).firstMatch(kotlin)!.group(1)!;
      final mappedCodes =
          RegExp(
              r' to "([a-z_]+)"',
            ).allMatches(kotlin).map((match) => match.group(1)!).toSet()
            ..addAll(
              RegExp(
                r'\("([a-z_]+)"\)',
              ).allMatches(videoRowEnum).map((match) => match.group(1)!),
            )
            ..add(
              RegExp(
                r'const val VIDEO_ROWS_REJECTED = "([a-z_]+)"',
              ).firstMatch(kotlin)!.group(1)!,
            );
      expect(mappedCodes, aniyomiDiagnosticCapabilityCodes);
      for (final reason in aniyomiBrokerDiagnosticReasons) {
        expect(kotlin, contains('"$reason"'));
      }
    },
  );

  test('native video row classification survives report boundaries', () {
    final native = AniyomiFailure.fromNative({
      'error': 'unsupported_extension_capability',
      'stage': 'source_videos',
      'cause': 'unsupported_capability',
      'capability_code': 'media_rows_rejected',
    });
    expect(native.capabilityCode, 'media_rows_rejected');
    expect(
      (sanitizeDiagnosticContext(
            native.diagnosticFields,
            component: 'aniyomi-runtime',
          )
          as Map)['capability_code'],
      'media_rows_rejected',
    );
  });
}
