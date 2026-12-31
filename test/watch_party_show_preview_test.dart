import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/data/watch_party_client.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/presentation/watch_party_summary.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _show = WatchPartyMedia(
  kind: 'anilist',
  title: 'Steins;Gate',
  titleRomaji: 'STEINS;GATE',
  titleEnglish: 'Steins;Gate',
  anilistId: 9253,
  year: 2011,
  coverUrl:
      'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx9253.jpg',
);
const _otherShow = WatchPartyMedia(
  kind: 'anilist',
  title: 'Other show',
  anilistId: 27,
);

void main() {
  Future<WatchPartyController> start(_PreviewClient client) async {
    final controller = WatchPartyController(client);
    addTearDown(controller.dispose);
    expect(await controller.create(), isTrue);
    return controller;
  }

  test(
    'catalog previews strip episode and source capabilities and bound public text',
    () {
      final input = WatchPartyMedia(
        kind: 'anilist',
        title: '  ${'😀' * 100}  ',
        anilistId: 9253,
        episode: 99,
        timelineFingerprint: 'a' * 64,
        coverUrl: 'https://s4.anilist.co/cover.jpg?token=secret',
      );
      final preview = input.asCatalogPreview()!;
      expect(preview.title.length, 160);
      expect(preview.title.runes, everyElement(0x1f600));
      expect(preview.episode, isNull);
      expect(preview.timelineFingerprint, isNull);
      expect(preview.timelineProfile, isNull);
      expect(preview.sourceDescriptor, isNull);
      expect(preview.coverUrl, isNull);
      expect(
        const WatchPartyMedia(
          kind: 'private',
          title: 'Private file',
        ).asCatalogPreview(),
        isNull,
      );
      expect(
        const WatchPartyMedia(
          kind: 'anilist',
          title: 'Invalid',
          anilistId: 0,
        ).asCatalogPreview(),
        isNull,
      );
    },
  );

  test(
    'host preview updates only public browsing state, not playback or readiness',
    () async {
      final client = _PreviewClient();
      final controller = await start(client);
      final before = controller.state.snapshot!;
      await controller.previewShow(_show);
      final after = controller.state.snapshot!;
      expect(controller.state.roomDisplayMedia, _show);
      expect(after.previewMedia, _show);
      expect(after.media, isNull);
      expect(after.revision, before.revision);
      expect(after.playing, before.playing);
      expect(after.position, before.position);
      expect(after.readyCount, before.readyCount);
      expect(after.resyncRevision, before.resyncRevision);
      expect(client.stateUpdates, 0);
      expect(client.readinessUpdates, 0);
      expect(client.previewRequests, [_show]);
      await controller.previewShow(_show);
      expect(client.previewRequests, hasLength(1));
    },
  );

  test(
    'guests and inactive rooms cannot publish the host browsing preview',
    () async {
      final client = _PreviewClient(role: WatchPartyRole.guest);
      final controller = await start(client);
      await controller.previewShow(_show);
      expect(client.previewRequests, isEmpty);
      expect(controller.state.browsingMedia, isNull);
      await controller.leave();
      await controller.previewShow(_show);
      expect(client.previewRequests, isEmpty);
    },
  );

  test(
    'a late first selection is followed by the latest show in a serialized queue',
    () async {
      final client = _PreviewClient()..previewGate = Completer<void>();
      final controller = await start(client);
      final first = controller.previewShow(_show);
      await Future<void>.value();
      await controller.previewShow(_otherShow);
      expect(client.previewRequests, [_show]);
      expect(controller.state.roomDisplayMedia, _otherShow);
      client.previewGate!.complete();
      await first;
      expect(client.previewRequests, [_show, _otherShow]);
      expect(controller.state.snapshot!.previewMedia, _otherShow);
      expect(controller.state.snapshot!.previewRevision, 2);
      expect(client.stateUpdates, 0);
    },
  );

  test('late preview replies cannot resurrect a left room', () async {
    final client = _PreviewClient()..previewGate = Completer<void>();
    final controller = await start(client);
    final pending = controller.previewShow(_show);
    await controller.leave();
    client.previewGate!.complete();
    await pending;
    expect(controller.state.isActive, isFalse);
    expect(controller.state.roomDisplayMedia, isNull);
  });

  test(
    'an attached player takes precedence over a delayed browsing response',
    () async {
      final client = _PreviewClient()..previewGate = Completer<void>();
      final controller = await start(client);
      final pending = controller.previewShow(_show);
      final port = _PreviewPort();
      addTearDown(port.stream.close);
      await controller.attachPlayback(port: port, media: _otherShow);
      client.previewGate!.complete();
      await pending;
      expect(controller.state.browsingMedia, isNull);
      expect(controller.state.snapshot!.previewMedia, isNull);
      expect(controller.state.attachedMedia, _otherShow);
      expect(port.commands, isEmpty);
      expect(client.stateUpdates, 0);
    },
  );

  test(
    'browsing while an episode is published never replaces that playback target',
    () async {
      const playing = WatchPartyMedia(
        kind: 'anilist',
        title: 'Playing show',
        anilistId: 27,
        episode: 2,
      );
      final client = _PreviewClient()..media = playing;
      final controller = await start(client);
      await controller.previewShow(_show);
      expect(controller.state.roomDisplayMedia, playing);
      expect(client.previewRequests, isEmpty);
      expect(client.stateUpdates, 0);
      expect(controller.state.snapshot!.media, playing);
    },
  );

  testWidgets(
    'old servers keep the room connected, warn once, and are not hammered',
    (tester) async {
      final client = _PreviewClient()
        ..previewError = const WatchPartyClientException('not_found');
      final controller = await start(client);
      await controller.previewShow(_show);
      expect(controller.state.connection, WatchPartyConnection.connected);
      expect(controller.state.roomDisplayMedia, _show);
      expect(
        controller.state.message,
        contains('Update the Watch Party server'),
      );
      await controller.previewShow(_otherShow);
      await tester.pump(const Duration(seconds: 4));
      expect(client.previewRequests, hasLength(1));
      expect(controller.state.isActive, isTrue);
      await controller.leave();
    },
  );

  testWidgets(
    'transient failures retry via normal polling and stale previews cannot roll back artwork',
    (tester) async {
      final client = _PreviewClient()
        ..previewError = const WatchPartyClientException('network_unavailable');
      final controller = await start(client);
      await controller.previewShow(_show);
      expect(controller.state.connection, WatchPartyConnection.connected);
      client.previewError = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(controller.state.snapshot!.previewMedia, _show);
      expect(client.previewRequests, hasLength(2));
      client.snapshotOverride = client.makeSnapshot(
        client.session,
        previewOverride: _otherShow,
        previewRevisionOverride: 0,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(controller.state.snapshot!.previewMedia, _show);
      await controller.leave();
    },
  );

  test(
    'snapshot parsing retains a non-playable preview and remains compatible with v5',
    () {
      final value = _snapshotJson();
      final snapshot = WatchPartySnapshot.fromJson({
        ...value,
        'preview_media': _show.toJson(),
        'preview_revision': 3,
      });
      expect(snapshot.previewMedia, _show);
      expect(snapshot.previewRevision, 3);
      expect(snapshot.media, isNull);
      expect(snapshot.previewMedia!.isCatalogEpisode, isFalse);
      expect(WatchPartySnapshot.fromJson(value).previewMedia, isNull);
      expect(WatchPartySnapshot.fromJson(value).previewRevision, 0);
      expect(
        WatchPartySnapshot.fromJson({
          ...value,
          'preview_media': {'kind': 'private', 'title': 'Private file'},
        }).previewMedia,
        isNull,
      );
    },
  );

  test(
    'preview HTTP requests use the separate authenticated public-only endpoint',
    () async {
      final adapter = _PreviewAdapter();
      final client = WatchPartyClient(
        baseUrl: 'https://tetotv.example',
        dio: Dio()..httpClientAdapter = adapter,
      );
      final session = _PreviewClient().session;
      await client.updatePreview(
        session: session,
        media: const WatchPartyMedia(
          kind: 'anilist',
          title: 'Steins;Gate',
          anilistId: 9253,
          episode: 3,
          timelineFingerprint: '0123456789abcdef',
        ),
      );
      final request = adapter.request!;
      expect(request.method, 'PUT');
      expect(request.uri.path, '/v1/watch-parties/23456789/preview');
      expect(request.headers['Authorization'], 'Bearer ${session.token}');
      expect(request.data, {
        'media': {
          'kind': 'anilist',
          'title': 'Steins;Gate',
          'anilist_id': 9253,
        },
      });
      expect(request.uri.hasQuery, isFalse);
    },
  );

  for (final role in WatchPartyRole.values) {
    testWidgets(
      'room card shows browsing artwork and title without a fake episode for $role',
      (tester) async {
        final snapshot = _PreviewClient(role: role).makeSnapshot(
          _PreviewClient(role: role).session,
          previewOverride: _show,
          previewRevisionOverride: 1,
        );
        final state = WatchPartyState(
          session: _PreviewClient(role: role).session,
          connection: WatchPartyConnection.connected,
          snapshot: snapshot,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: WatchPartyMediaCard(
                media: state.roomDisplayMedia,
                titlePreference: TitleLanguagePreference.romaji,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('STEINS;GATE'), findsOneWidget);
        expect(find.text('Browsing for the next episode'), findsOneWidget);
        expect(find.text('Episode 1'), findsNothing);
        expect(
          tester
              .widget<NetworkArtwork>(
                find.byKey(const ValueKey('watch-party-show-artwork')),
              )
              .url,
          _show.coverUrl,
        );
        expect(watchPartySyncPresentation(state).title, 'Choosing an episode');
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Map<String, Object?> _snapshotJson() => {
  'room_code': '23456789',
  'role': 'host',
  'revision': 0,
  'playing': false,
  'position_ms': 0,
  'effective_at_ms': 0,
  'server_time_ms': 0,
  'participant_count': 1,
  'ready_count': 0,
  'expires_at': '2030-01-01T00:00:00Z',
};

class _PreviewClient extends WatchPartyClient {
  _PreviewClient({this.role = WatchPartyRole.host})
    : super(baseUrl: 'https://tetotv.example');
  final WatchPartyRole role;
  late final session = WatchPartySession(
    roomCode: '23456789',
    token: 'a' * 43,
    role: role,
    expiresAt: DateTime.utc(2030),
    watchUrl: Uri.parse('https://tetotv.example/watch?room=23456789'),
  );
  WatchPartyMedia? media;
  WatchPartyMedia? preview;
  int previewRevision = 0;
  int stateUpdates = 0;
  int readinessUpdates = 0;
  Completer<void>? previewGate;
  WatchPartyClientException? previewError;
  WatchPartySnapshot? snapshotOverride;
  final previewRequests = <WatchPartyMedia>[];

  WatchPartySnapshot makeSnapshot(
    WatchPartySession session, {
    WatchPartyMedia? previewOverride,
    int? previewRevisionOverride,
  }) => WatchPartySnapshot(
    roomCode: session.roomCode,
    role: session.role,
    revision: 0,
    playing: false,
    position: Duration.zero,
    effectiveAt: DateTime.utc(2026),
    serverTime: DateTime.utc(2026),
    participantCount: 1,
    readyCount: 0,
    expiresAt: session.expiresAt,
    media: media,
    previewMedia: previewOverride ?? preview,
    previewRevision: previewRevisionOverride ?? previewRevision,
  );
  @override
  Future<WatchPartyCreated> create() async =>
      WatchPartyCreated(session: session);
  @override
  Future<WatchPartySnapshot> snapshot(WatchPartySession session) async =>
      snapshotOverride ?? makeSnapshot(session);
  @override
  Future<WatchPartySnapshot> updatePreview({
    required WatchPartySession session,
    required WatchPartyMedia media,
  }) async {
    previewRequests.add(media);
    await previewGate?.future;
    if (previewError case final error?) throw error;
    preview = media;
    previewRevision++;
    return makeSnapshot(session);
  }

  @override
  Future<void> leave(WatchPartySession session) async {}

  @override
  Future<WatchPartySnapshot> updateState({
    required WatchPartySession session,
    required int baseRevision,
    required WatchPartyMedia? media,
    required bool playing,
    required Duration position,
    bool forceResync = false,
  }) async {
    stateUpdates++;
    this.media = media;
    if (media != null && preview != null) {
      preview = null;
      previewRevision++;
    }
    return makeSnapshot(session);
  }

  @override
  Future<WatchPartySnapshot> setReady({
    required WatchPartySession session,
    required bool ready,
  }) async {
    readinessUpdates++;
    return makeSnapshot(session);
  }
}

class _PreviewPort implements WatchPartyPlaybackPort {
  final stream = StreamController<WatchPartyPlaybackSample>.broadcast();
  final commands = <String>[];
  @override
  Stream<WatchPartyPlaybackSample> get snapshots => stream.stream;
  @override
  Future<void> play() async {
    commands.add('play');
  }

  @override
  Future<void> pause() async {
    commands.add('pause');
  }

  @override
  Future<void> seekTo(Duration position) async {
    commands.add('seek');
  }
}

class _PreviewAdapter implements HttpClientAdapter {
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      jsonEncode(_snapshotJson()),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
