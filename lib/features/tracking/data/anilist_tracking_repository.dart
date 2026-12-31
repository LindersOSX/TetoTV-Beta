import 'package:anime_tv/core/network/anilist_request_gate.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:dio/dio.dart';

class AniListTrackingRepository
    implements
        TrackingRepository,
        AutomaticCompletionTrackingRepository,
        AnimeTrackingEditorRepository {
  AniListTrackingRepository({
    required String accessToken,
    Dio? dio,
    AniListRequestGate? requestGate,
  }) : _dio = withAniListRequestGate(
         dio ??
             Dio(
               BaseOptions(
                 baseUrl: 'https://graphql.anilist.co',
                 headers: {
                   'Accept': 'application/json',
                   'Content-Type': 'application/json',
                   'Authorization': 'Bearer $accessToken',
                 },
                 connectTimeout: const Duration(seconds: 12),
                 receiveTimeout: const Duration(seconds: 20),
               ),
             ),
         gate:
             requestGate ??
             (dio == null ? AniListRequestGate.shared : AniListRequestGate()),
       );

  final Dio _dio;
  int? _cachedViewerId;
  Future<int>? _viewerInFlight;

  Future<({int userId, String format})> _editorAccount() async {
    final data = await _graphQl(
      'query { Viewer { id mediaListOptions { scoreFormat } } }',
      const {},
    );
    final viewer = data['Viewer'] as Map<String, dynamic>;
    final options = viewer['mediaListOptions'] as Map<String, dynamic>;
    return (
      userId: viewer['id'] as int,
      format: options['scoreFormat'] as String,
    );
  }

  int _editorId(TrackingMediaIds ids) {
    final id = ids.anilistId;
    if (id == null || id <= 0) {
      throw StateError('This show has no AniList catalog ID.');
    }
    return id;
  }

  @override
  Future<AnimeTrackingEditorState> readAnimeEditor(TrackingMediaIds ids) async {
    final id = _editorId(ids);
    final account = await _editorAccount();
    final scale = AnimeScoreScale.anilist(account.format);
    // Page returns an empty list for an absent entry, not a GraphQL 404.
    final data = await _graphQl(
      r'''
query ($mediaId: Int!, $userId: Int!, $format: ScoreFormat!) {
  Page(perPage: 1) {
    mediaList(mediaId: $mediaId, userId: $userId, type: ANIME) {
      status score(format: $format)
    }
  }
}
''',
      {'mediaId': id, 'userId': account.userId, 'format': account.format},
    );
    final entries = (data['Page'] as Map<String, dynamic>)['mediaList'] as List;
    final entry = entries.isEmpty ? null : entries.single as Map;
    final rawScore = (entry?['score'] as num?)?.toDouble();
    return AnimeTrackingEditorState(
      scale: scale,
      score: rawScore == null || rawScore == 0 ? null : rawScore,
      status: parseEditorStatus(entry?['status'], const {
        'CURRENT': TrackingListStatus.watching,
        'REPEATING': TrackingListStatus.watching,
        'PLANNING': TrackingListStatus.planToWatch,
        'COMPLETED': TrackingListStatus.completed,
        'DROPPED': TrackingListStatus.dropped,
        'PAUSED': TrackingListStatus.onHold,
      }),
    );
  }

  @override
  Future<void> updateAnimeScore({
    required TrackingMediaIds ids,
    required double? score,
    required AnimeScoreScale expectedScale,
  }) async {
    final account = await _editorAccount();
    final scale = AnimeScoreScale.anilist(account.format);
    if (scale.label != expectedScale.label) {
      throw StateError(
        'Your AniList score format changed. Reopen this editor.',
      );
    }
    scale.validate(score);
    await _graphQl(
      r'''
mutation ($mediaId: Int!, $score: Float!) {
  SaveMediaListEntry(mediaId: $mediaId, score: $score) { id }
}
''',
      {'mediaId': _editorId(ids), 'score': score ?? 0},
    );
  }

  @override
  Future<List<TrackedAnime>> list(TrackingListStatus status) async {
    final viewerId = await _viewerId();
    final result = <TrackedAnime>[];
    var page = 1;
    var hasNextPage = true;
    const maxPages = 20; // safety guard against runaway pagination
    while (hasNextPage && page <= maxPages) {
      final data = await _graphQl(
        r'''
query ($userId: Int!, $status: MediaListStatus!, $page: Int!) {
  Page(page: $page, perPage: 50) {
    pageInfo { hasNextPage }
    mediaList(userId: $userId, type: ANIME, status: $status) {
      mediaId
      progress
      status
      score(format: POINT_10_DECIMAL)
      updatedAt
      startedAt { year month day }
      media {
        episodes
        status
        title { userPreferred english romaji }
        coverImage { extraLarge }
      }
    }
  }
}
''',
        {'userId': viewerId, 'status': anilistStatus(status), 'page': page},
      );
      final pageData = data['Page'] as Map<String, dynamic>;
      final entries = (pageData['mediaList'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      for (final entry in entries) {
        final media = entry['media'] as Map<String, dynamic>;
        final title = media['title'] as Map<String, dynamic>;
        final titleEnglish = title['english'] as String?;
        final titleRomaji = title['romaji'] as String?;
        final fallbackTitle = title['userPreferred'] as String;
        final cover = media['coverImage'] as Map<String, dynamic>?;
        final startedAt = entry['startedAt'] as Map<String, dynamic>?;
        result.add(
          TrackedAnime(
            mediaId: entry['mediaId'] as int,
            title: titleEnglish?.trim().isNotEmpty == true
                ? titleEnglish!
                : titleRomaji?.trim().isNotEmpty == true
                ? titleRomaji!
                : fallbackTitle,
            titleEnglish: titleEnglish,
            titleRomaji: titleRomaji,
            status: status,
            progress: entry['progress'] as int? ?? 0,
            totalEpisodes: media['episodes'] as int?,
            coverImageUrl: cover?['extraLarge'] as String?,
            score: (entry['score'] as num?)?.toDouble(),
            updatedAt: switch (entry['updatedAt']) {
              final int timestamp when timestamp > 0 =>
                DateTime.fromMillisecondsSinceEpoch(
                  timestamp * 1000,
                  isUtc: true,
                ).toLocal(),
              _ => null,
            },
            startDate: _fuzzyDate(startedAt),
            airingStatus: media['status'] as String?,
          ),
        );
      }
      final pageInfo = pageData['pageInfo'] as Map<String, dynamic>;
      hasNextPage = pageInfo['hasNextPage'] as bool? ?? false;
      page++;
    }
    return result;
  }

  @override
  Future<int?> currentProgress(int mediaId) async {
    final viewerId = await _viewerId();
    final data = await _graphQl(
      r'''
query ($mediaId: Int!, $userId: Int!) {
  MediaList(mediaId: $mediaId, userId: $userId) {
    progress
  }
}
''',
      {'mediaId': mediaId, 'userId': viewerId},
    );
    final entry = data['MediaList'] as Map<String, dynamic>?;
    return entry?['progress'] as int?;
  }

  @override
  Future<void> updateProgress({
    required int mediaId,
    required int completedEpisodes,
  }) async {
    final existing = await currentProgress(mediaId) ?? 0;
    if (completedEpisodes <= existing) return;
    await _graphQl(
      r'''
mutation ($mediaId: Int!, $progress: Int!) {
  SaveMediaListEntry(mediaId: $mediaId, progress: $progress) {
    id
    progress
  }
}
''',
      {'mediaId': mediaId, 'progress': completedEpisodes},
    );
  }

  @override
  Future<void> updateProgressAndCompletion({
    required TrackingMediaIds ids,
    required int completedEpisodes,
  }) async {
    final mediaId = ids.anilistId;
    if (mediaId == null || mediaId <= 0 || completedEpisodes <= 0) {
      throw ArgumentError(
        'Automatic AniList progress needs a valid catalog ID.',
      );
    }
    final data = await _graphQl(
      r'''
query ($mediaId: Int!) {
  Media(id: $mediaId, type: ANIME) { id episodes status }
}
''',
      {'mediaId': mediaId},
    );
    final media = data['Media'];
    if (media is! Map || media['id'] != mediaId) {
      throw const FormatException('AniList completion metadata did not match.');
    }
    await updateProgress(
      mediaId: mediaId,
      completedEpisodes: completedEpisodes,
    );
    if (trackingSeriesIsComplete(
      completedEpisodes: completedEpisodes,
      totalEpisodes: media['episodes'] is int ? media['episodes'] as int : null,
      finishedAiring: media['status'] == 'FINISHED',
    )) {
      // A failed status write leaves the whole operation queued. On retry,
      // progress may already match; Completed must still be sent explicitly.
      await updateStatus(
        mediaId: mediaId,
        status: TrackingListStatus.completed,
      );
    }
  }

  @override
  Future<void> updateStatus({
    required int mediaId,
    required TrackingListStatus status,
  }) async {
    await _graphQl(
      r'''
mutation ($mediaId: Int!, $status: MediaListStatus!) {
  SaveMediaListEntry(mediaId: $mediaId, status: $status) {
    id
    status
  }
}
''',
      {'mediaId': mediaId, 'status': anilistStatus(status)},
    );
  }

  @override
  Future<void> removeFromList({required int mediaId}) async {
    final viewerId = await _viewerId();
    final lookup = await _graphQl(
      r'''
query ($mediaId: Int!, $userId: Int!) {
  MediaList(mediaId: $mediaId, userId: $userId) { id }
}
''',
      {'mediaId': mediaId, 'userId': viewerId},
    );
    final entry = lookup['MediaList'] as Map<String, dynamic>?;
    final entryId = entry?['id'] as int?;
    if (entryId == null) return;
    await _graphQl(
      r'''
mutation ($id: Int!) {
  DeleteMediaListEntry(id: $id) { deleted }
}
''',
      {'id': entryId},
    );
  }

  Future<int> _viewerId() async {
    if (_cachedViewerId case final id?) return id;
    final pending = _viewerInFlight;
    if (pending != null) return pending;
    final request = () async {
      final data = await _graphQl('query { Viewer { id } }', const {});
      final viewer = data['Viewer'] as Map<String, dynamic>;
      return _cachedViewerId = viewer['id'] as int;
    }();
    _viewerInFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_viewerInFlight, request)) _viewerInFlight = null;
    }
  }

  Future<Map<String, dynamic>> _graphQl(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '',
      data: {'query': query, 'variables': variables},
    );
    final body = response.data ?? const {};
    if (body['errors'] case final List<dynamic> errors when errors.isNotEmpty) {
      final first = errors.first;
      if (first is Map<String, dynamic>) {
        throw StateError(first['message'] as String? ?? 'AniList API error.');
      }
      throw StateError('AniList API error.');
    }
    return body['data'] as Map<String, dynamic>? ?? const {};
  }
}

DateTime? _fuzzyDate(Map<String, dynamic>? value) {
  final year = value?['year'] as int?;
  if (year == null || year <= 0) return null;
  final month = (value?['month'] as int? ?? 1).clamp(1, 12);
  final day = (value?['day'] as int? ?? 1).clamp(1, 31);
  return DateTime(year, month, day);
}

String anilistStatus(TrackingListStatus status) => switch (status) {
  TrackingListStatus.watching => 'CURRENT',
  TrackingListStatus.planToWatch => 'PLANNING',
  TrackingListStatus.completed => 'COMPLETED',
  TrackingListStatus.dropped => 'DROPPED',
  TrackingListStatus.onHold => 'PAUSED',
};
