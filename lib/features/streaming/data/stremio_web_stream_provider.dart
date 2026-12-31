import 'dart:async';
import 'package:anime_tv/core/preferences/caption_language.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/data/stremio_torrent_release_source.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_addon.dart';
import 'package:anime_tv/features/streaming/domain/episode_identity_guard.dart';
import 'package:anime_tv/features/streaming/domain/http_stream_presentation.dart';
import 'package:anime_tv/features/streaming/domain/release_audio_language.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:dio/dio.dart';

typedef HttpAddonClientFactory =
    StremioTorrentReleaseSource Function(CancelToken token);

class StremioWebStreamProvider implements WebStreamingProvider {
  StremioWebStreamProvider(
    this.addon, {
    this.preferredSubtitleLanguage = 'eng',
    HttpAddonClientFactory? clientFactory,
  }) : _clientFactory =
           clientFactory ??
           ((token) => StremioTorrentReleaseSource(
             manifestUrl: addon.manifestUrl,
             cancelToken: token,
             strictIdentity: true,
           ));
  final HttpStreamAddon addon;
  final String preferredSubtitleLanguage;
  final HttpAddonClientFactory _clientFactory;
  @override
  String get id => addon.id;
  @override
  String get name => addon.name;

  Future<void> checkConnection({WebProviderCancellation? cancellation}) async {
    final owned = cancellation ?? WebProviderCancellation();
    try {
      await _request<void>(
        (client) => client.validateManifest(),
        owned,
      ).timeout(
        const Duration(seconds: 18),
        onTimeout: () {
          owned.cancel();
          throw const HttpAddonFailure(
            'The HTTP add-on took too long to respond. Please retry.',
            reason: 'timeout',
          );
        },
      );
    } finally {
      if (cancellation == null) owned.cancel();
    }
  }

  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) => _request(
    (client) => client.searchStreams<WebStreamResult>(
      episode,
      decode: (body, _, _) {
        try {
          return parseStreams(
            body,
            addon: addon,
            episode: episode,
            preferredSubtitleLanguage: preferredSubtitleLanguage,
          );
        } on FormatException {
          throw const StremioResponseException(StremioRequestStage.stream);
        }
      },
    ),
    cancellation,
  );

  Future<T> _request<T>(
    Future<T> Function(StremioTorrentReleaseSource client) run,
    WebProviderCancellation? cancellation,
  ) async {
    cancellation?.throwIfCancelled();
    final token = CancelToken();
    final remove = cancellation?.addListener(() => token.cancel());
    StremioTorrentReleaseSource? client;
    try {
      client = _clientFactory(token);
      final result = await run(client);
      cancellation?.throwIfCancelled();
      return result;
    } on StremioResponseException catch (error) {
      throw HttpAddonFailure(
        switch (error.stage) {
          StremioRequestStage.metadata =>
            'The title lookup service could not complete this request. Try again or use another source.',
          StremioRequestStage.stream =>
            'This add-on returned an invalid stream response. Try another source or retry later.',
          StremioRequestStage.manifest =>
            'This add-on needs a valid configured manifest or returned an unsupported response. Check its link in Manage sources.',
        },
        reason: error.reason,
        stage: _failureStage(error.stage),
      );
    } on StremioAddonHttpException catch (error) {
      throw HttpAddonFailure(
        switch (error.statusCode) {
          401 =>
            'The add-on link has expired or needs sign-in. Replace it in Manage sources.',
          403 =>
            'Access to this add-on is blocked. Check its account or access requirements.',
          429 =>
            'This add-on is receiving too many requests. Wait a moment and retry.',
          _ =>
            'The HTTP add-on is temporarily unavailable. Please retry later.',
        },
        reason: 'http_${error.statusCode}',
        stage: _failureStage(error.stage),
      );
    } on TimeoutException {
      cancellation?.throwIfCancelled();
      throw const HttpAddonFailure(
        'The HTTP add-on took too long to respond. Please retry.',
        reason: 'timeout',
      );
    } on DioException {
      cancellation?.throwIfCancelled();
      throw const HttpAddonFailure(
        'The HTTP add-on could not be reached. Check your connection and retry.',
        reason: 'network',
      );
    } on HttpAddonFailure {
      rethrow;
    } on WebProviderSearchCancelled {
      rethrow;
    } on StateError {
      throw const HttpAddonFailure(
        'The add-on could not verify this title and episode. Try another source.',
        reason: 'episode_identity_mismatch',
        stage: 'episode_lookup',
      );
    } catch (_) {
      cancellation?.throwIfCancelled();
      throw const HttpAddonFailure(
        'This add-on needs a valid configured manifest or returned an unsupported response. Check its link in Manage sources.',
        reason: 'invalid_response',
      );
    } finally {
      remove?.call();
      token.cancel();
      client?.close();
    }
  }

  static String _failureStage(StremioRequestStage stage) => switch (stage) {
    StremioRequestStage.manifest => 'search',
    StremioRequestStage.metadata => 'title_matching',
    StremioRequestStage.stream => 'stream_extraction',
  };

  /// Parses only supported direct media. Website links, torrents, unsafe URLs,
  /// framing headers and add-on authentication notices are not playable rows.
  static List<WebStreamResult> parseStreams(
    Map<String, dynamic> body, {
    required HttpStreamAddon addon,
    required EpisodeReference episode,
    String preferredSubtitleLanguage = 'eng',
  }) {
    final streams = body['streams'];
    if (streams is! List) {
      throw const FormatException('Invalid stream response.');
    }
    final results = <String, WebStreamResult>{};
    var mismatchedEpisode = false;
    for (final item in streams.take(256)) {
      if (item is! Map) continue;
      final uri = safePublicHttpsUri(item['url']);
      if (uri == null) continue;
      final hints = item['behaviorHints'];
      final proxy = hints is Map ? hints['proxyHeaders'] : null;
      final headers = sanitizeAddonHeaders({
        if (item['headers'] is Map) ...(item['headers'] as Map),
        if (proxy is Map && proxy['request'] is Map)
          ...(proxy['request'] as Map),
      });
      // Use only the user's chosen subtitle, never guess a translated audio
      // track from caption languages. The player retains its caption controls.
      Uri? subtitle;
      String? subtitleLanguage;
      final captions = item['subtitles'];
      if (captions is List) {
        for (final caption in captions.take(48)) {
          if (caption is! Map) continue;
          final language = canonicalCaptionLanguageCode(
            caption['lang']?.toString(),
          );
          final target = safePublicHttpsUri(caption['url']);
          if (target != null && language == preferredSubtitleLanguage) {
            subtitle = target;
            subtitleLanguage = language;
            break;
          }
        }
      }
      String label(Object? raw) {
        if (raw is! String) return '';
        return raw
            .substring(0, raw.length.clamp(0, 8192))
            .replaceAll(
              RegExp(
                r'https?://\S+|[\x00-\x08\x0b-\x1f\x7f]',
                caseSensitive: false,
              ),
              '',
            )
            .trim();
      }

      final name = label(item['name']);
      final description = label(item['description']);
      final alternateTitle = label(item['title']);
      final identity = providerEpisodeIdentityFromWire(item['episodeIdentity']);
      final fileNameHint = boundedEpisodeFileNameHint(
        hints is Map ? hints['filename'] : null,
      );
      final assessment = assessEpisodeCandidate(
        episode: episode,
        label: alternateTitle.isNotEmpty
            ? alternateTitle
            : (description.isNotEmpty ? description : name),
        identity: identity,
        fileNameHint: fileNameHint,
      );
      if (assessment.isMismatch) {
        mismatchedEpisode = true;
        continue;
      }
      final rawLabel = [
        name,
        description.isNotEmpty ? description : alternateTitle,
      ].where((value) => value.isNotEmpty).join(' · ');
      final title = rawLabel.isEmpty
          ? addon.name
          : rawLabel.substring(0, rawLabel.length.clamp(0, 220));

      // The compact UI title is not the source's complete audio metadata.
      // Long caption lists can push an explicit Audio field past 220 chars;
      // inspect each bounded source field before shortening the display text.
      final metadataLabels = [name, description, alternateTitle];
      final metadataText = metadataLabels.join('\n');
      final structuredLanguages = webStreamAudioLanguagesFromWire(item);
      final languages = structuredLanguages.isNotEmpty
          ? structuredLanguages
          : <String>{
              for (final value in metadataLabels)
                ...releaseAudioLanguagesFromLabel(value),
            }.take(24).toList(growable: false);
      final multi = RegExp(
        r'\b(?:dual|multi)[ -]?audio\b',
        caseSensitive: false,
      ).hasMatch(metadataText);
      final dub =
          languages.any((language) => language != 'jpn') ||
          RegExp(
            r'\bdub(?:bed)?\b',
            caseSensitive: false,
          ).hasMatch(metadataText);
      final sub =
          languages.contains('jpn') ||
          RegExp(
            r'\bsub(?:bed)?\b',
            caseSensitive: false,
          ).hasMatch(metadataText);
      var audioCapability = webStreamAudioCapabilityFromWire(item);
      if (structuredLanguages.isNotEmpty) {
        // A real language list is stronger than a loose filename or Dub hint.
        final original = structuredLanguages.contains('jpn');
        final translated = structuredLanguages.any((value) => value != 'jpn');
        audioCapability = original && translated
            ? WebStreamAudioCapability.subAndDub
            : translated
            ? WebStreamAudioCapability.dub
            : WebStreamAudioCapability.sub;
      } else if (audioCapability == WebStreamAudioCapability.unknown) {
        audioCapability = multi || (sub && dub)
            ? WebStreamAudioCapability.subAndDub
            : dub
            ? WebStreamAudioCapability.dub
            : sub
            ? WebStreamAudioCapability.sub
            : WebStreamAudioCapability.unknown;
      }
      final quality = RegExp(
        r'\b(2160p|4k|1440p|1080p|720p|480p)\b',
        caseSensitive: false,
      ).firstMatch(title)?.group(1);
      final presentation = httpStreamPresentation(
        name: name,
        description: description,
        alternateTitle: alternateTitle,
        provider: addon.name,
        fallback: '${episode.title} • Episode ${episode.episode}',
      );
      final result = WebStreamResult(
        providerId: addon.id,
        providerName: addon.name,
        title: cleanHttpStreamText(title),
        displayTitle: presentation.title,
        displayProvider: presentation.provider,
        displayDetails: presentation.detail,
        uri: uri,
        headers: headers,
        quality: quality,
        subtitleUri: subtitle,
        subtitleLanguage: subtitleLanguage,
        audioLanguages: languages,
        isDubbed: audioCapability.supportsDub,
        audioCapability: audioCapability,
        matchedEpisodeNumber: identity?.episodeNumber,
        matchedSeasonNumber: identity?.seasonNumber,
        matchedSeriesTitle: identity?.seriesTitle,
        matchedSeriesIds: identity?.seriesIds ?? const {},
        episodeFileNameHint: fileNameHint,
      );
      results.putIfAbsent(webStreamPlaybackVariantKey(result), () => result);
    }
    if (results.isEmpty && streams.isNotEmpty && !mismatchedEpisode) {
      throw const HttpAddonFailure(
        'This add-on returned no supported HTTPS streams. Check its configuration or try another source.',
        reason: 'empty_sources',
      );
    }
    return List.unmodifiable(results.values);
  }
}
