/// Closed diagnostic vocabulary shared by the bridge and persisted reports.
/// Never accept provider exception text, URLs or arbitrary method signatures.
const aniyomiBrokerDiagnosticReasons = {
  'client_configuration',
  'client_websocket',
  'client_chain',
  'client_network_interceptor',
  'client_proxy',
  'client_cache',
  'credential_header',
  'request_method',
  'request_headers',
  'request_body',
  'transport_mutation',
  'direct_network',
  'request_envelope',
  'http_method_unsupported',
  'get_body_unsupported',
  'http_request_too_large',
  'http_headers_too_large',
  'http_header_not_permitted',
  'unsupported_http_field',
  'http_request_limit',
  'invalid_http_option',
  'http_redirect_unsupported',
  'http_redirect_limit',
  'http_response_too_large',
  'network_dns',
  'network_tls',
  'network_timeout',
  'network_connect',
  'network_io',
  'network_cancelled_or_deadline',
};

const aniyomiDiagnosticCapabilityCodes = {
  'catalog_only',
  'anime_video_parse',
  'anime_hoster_parse',
  'anime_hoster_video_parse',
  'anime_video_url_parse',
  'anime_episode_parse',
  'anime_season_parse',
  'anime_search_request',
  'anime_search_parse',
  'anime_details_parse',
  'runtime_subset',
  'media_native_arguments',
  'media_header',
  'media_rows_rejected',
  'provider_cookies',
  'javascript_input_limit',
  'javascript_result_limit',
  'javascript_result_type',
  'local_streaming_proxy',
};

int? aniyomiDiagnosticHttpStatus(Object? value, Object? statusClass) =>
    value is int &&
        value >= 100 &&
        value <= 599 &&
        statusClass == '${value ~/ 100}xx'
    ? value
    : null;

/// Actionable fixed text, not a claim that an upstream fault is app-fixable.
/// Mark app-authored messages for the coverage audit without changing the
/// locale-independent report copy. The source picker translates the complete
/// message at rendering time. Never mark external provider text as a UI key.
String aniyomiFailureMessageKey(String source) => source;

/// Fixed app-authored hints, translated only at the UI boundary.
String? aniyomiProviderFailureHint({
  int? statusCode,
  String? networkReason,
  String? capabilityCode,
}) {
  if (capabilityCode == 'catalog_only') {
    return aniyomiFailureMessageKey(
      'This extension provides catalog/tracking information, not playable '
      'streams. Choose a streaming extension. Your linked tracking account '
      'is separate and does not need to be removed.',
    );
  }
  if (capabilityCode == 'media_native_arguments') {
    return aniyomiFailureMessageKey(
      'This extension returned streams with player options TetoTV does not '
      'support. Try another source or check for an extension update.',
    );
  }
  if (capabilityCode == 'media_header' ||
      capabilityCode == 'media_rows_rejected') {
    return aniyomiFailureMessageKey(
      'This extension returned streams that TetoTV could not pass to the '
      'player. Try another source or check for an extension update.',
    );
  }
  if (statusCode == 429) {
    return aniyomiFailureMessageKey(
      'This source is limiting requests. Wait before trying it again, '
      'or choose another source.',
    );
  }
  if (const {401, 403, 451}.contains(statusCode)) {
    return aniyomiFailureMessageKey(
      'This source refused the request. Try another source or check for '
      'an extension update.',
    );
  }
  if (statusCode == 404 || statusCode == 410) {
    return aniyomiFailureMessageKey(
      'The source endpoint is unavailable. Check for an extension update '
      'or choose another source.',
    );
  }
  if (statusCode != null && statusCode >= 500 && statusCode <= 599) {
    return aniyomiFailureMessageKey(
      'The source server returned an error. Try again later or choose '
      'another source.',
    );
  }
  return switch (networkReason) {
    'network_dns' => aniyomiFailureMessageKey(
      'The source address could not be resolved. Check your '
      'connection or try another source.',
    ),
    'network_tls' => aniyomiFailureMessageKey(
      'A secure connection to this source could not be '
      'established. Check the device date/time or try another source.',
    ),
    'network_timeout' => aniyomiFailureMessageKey(
      'The source request timed out. Try again later or '
      'choose another source.',
    ),
    'network_connect' => aniyomiFailureMessageKey(
      'Could not connect to this source. Check your '
      'connection or try another source.',
    ),
    _ => null,
  };
}
