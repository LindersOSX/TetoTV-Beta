import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/teto_browse_status.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/data/watch_party_client.dart';
import 'package:anime_tv/features/player/presentation/watch_party_player_dialog.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_timeline.dart';
import 'package:anime_tv/features/watch_together/presentation/watch_party_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'support/setup_sources_capture.dart';

const _media = WatchPartyMedia(
  kind: 'anilist',
  title: 'Steins;Gate',
  titleEnglish: 'Steins;Gate',
  titleRomaji: 'STEINS;GATE',
  anilistId: 9253,
  episode: 3,
);

WatchPartyState _party({
  WatchPartyRole role = WatchPartyRole.host,
  WatchPartyConnection connection = WatchPartyConnection.connected,
  WatchPartySyncFeedback feedback = WatchPartySyncFeedback.idle,
  WatchPartyTimelineCompatibility compatibility =
      WatchPartyTimelineCompatibility.exact,
  bool attached = true,
  bool playing = true,
  int guests = 2,
  int ready = 1,
  WatchPartyMedia? media = _media,
}) {
  final now = DateTime.utc(2026, 10, 13);
  return WatchPartyState(
    connection: connection,
    syncFeedback: feedback,
    timelineCompatibility: compatibility,
    attachedMedia: attached ? media : null,
    session: WatchPartySession(
      roomCode: '23456789',
      token: 'fixture-only',
      role: role,
      expiresAt: now.add(const Duration(hours: 2)),
      watchUrl: Uri.parse('https://example.invalid/watch'),
    ),
    snapshot: WatchPartySnapshot(
      roomCode: '23456789',
      role: role,
      revision: 1,
      media: media,
      playing: playing,
      position: const Duration(minutes: 2),
      effectiveAt: now,
      serverTime: now,
      participantCount: guests,
      readyCount: ready,
      expiresAt: now.add(const Duration(hours: 2)),
    ),
  );
}

void main() {
  setUpAll(loadSetupCaptureFonts);

  test('room cover only accepts credential-free provider-owned HTTPS URLs', () {
    const good =
        'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx9253.jpg';
    expect(watchPartyPublicCover(good), good);
    for (final bad in [
      'http://s4.anilist.co/image.jpg',
      'https://127.0.0.1/image.jpg',
      'file:///private/image.jpg',
      'https://private.invalid/image.jpg',
      '$good?token=secret',
      '$good#secret',
      'https://user:secret@s4.anilist.co/image.jpg',
      'https://s4.anilist.co:8443/image.jpg',
      'https://s4.anilist.co.private.invalid/image.jpg',
    ]) {
      expect(watchPartyPublicCover(bad), isNull, reason: bad);
    }
  });

  test('source agreement alone never claims successful synchronization', () {
    expect(
      watchPartySyncPresentation(_party(role: WatchPartyRole.guest)).title,
      'Checking synchronization',
    );
    expect(
      watchPartySyncPresentation(
        _party(
          role: WatchPartyRole.guest,
          feedback: WatchPartySyncFeedback.following,
        ),
      ).title,
      'Following host',
    );
    expect(
      watchPartySyncPresentation(
        _party(
          role: WatchPartyRole.guest,
          feedback: WatchPartySyncFeedback.correcting,
        ),
      ).title,
      'Aligning playback',
    );
    expect(
      watchPartySyncPresentation(
        _party(
          role: WatchPartyRole.guest,
          feedback: WatchPartySyncFeedback.retrying,
        ),
      ).title,
      'Retrying synchronization',
    );
    expect(
      watchPartySyncPresentation(
        _party(
          role: WatchPartyRole.guest,
          feedback: WatchPartySyncFeedback.following,
          compatibility: WatchPartyTimelineCompatibility.differentCut,
        ),
      ).title,
      'Check scene timing',
    );
    expect(
      watchPartySyncPresentation(
        _party(role: WatchPartyRole.guest, attached: false),
      ).title,
      'Open a matching stream',
    );
    expect(
      watchPartySyncPresentation(_party(media: null)).title,
      'Waiting for an episode',
    );
  });

  test('connection, guest readiness and pause remain distinct', () {
    expect(
      watchPartySyncPresentation(
        _party(connection: WatchPartyConnection.reconnecting),
      ).title,
      'Waiting for connection',
    );
    expect(watchPartySyncPresentation(_party()).title, 'Waiting for guests');
    expect(watchPartySyncPresentation(_party(ready: 2)).title, 'Party playing');
    expect(
      watchPartySyncPresentation(_party(ready: 2, playing: false)).title,
      'Host paused',
    );
    expect(
      watchPartySyncPresentation(_party(guests: 0, ready: 0)).title,
      'Party playing',
    );
  });

  test(
    'all synchronization explanations are localized in every app language',
    () {
      final states = [
        _party(),
        _party(ready: 2),
        _party(ready: 2, playing: false),
        _party(media: null),
        _party(connection: WatchPartyConnection.reconnecting),
        for (final phase in WatchPartySyncFeedback.values)
          _party(role: WatchPartyRole.guest, feedback: phase),
        _party(role: WatchPartyRole.guest, attached: false),
        _party(
          role: WatchPartyRole.guest,
          feedback: WatchPartySyncFeedback.following,
          compatibility: WatchPartyTimelineCompatibility.unverified,
        ),
      ];
      for (final state in states) {
        final copy = watchPartySyncPresentation(state);
        for (final language in AppLanguage.values.where(
          (language) => language != AppLanguage.english,
        )) {
          final localizations = TetoLocalizations(language);
          expect(
            localizations.text(copy.title),
            isNot(copy.title),
            reason: '${language.name}: ${copy.title}',
          );
          expect(
            localizations.text(copy.detail),
            isNot(copy.detail),
            reason: '${language.name}: ${copy.detail}',
          );
        }
      }
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(1280, 720),
  ]) {
    testWidgets(
      'compact player party shows only its code until profiles arrive at $size',
      (tester) async {
        final controller = _PreviewPartyController(_party());
        await _mount(
          tester,
          size,
          ProviderScope(
            overrides: [
              watchPartyControllerProvider.overrideWith((_) => controller),
            ],
            child: const WatchPartyPlayerDialog(),
          ),
          textScale: size.width == 320 ? 1.4 : 1,
        );
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player.watch-party.copy',
        );
        final code = find.byKey(const ValueKey('player-watch-party-room-code'));
        expect(code, findsOneWidget);
        expect(tester.getRect(code).bottom, lessThanOrEqualTo(size.height));
        expect(find.text('Watch Party room'), findsNothing);
        expect(
          find.byKey(const ValueKey('watch-party-media-card')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('watch-party-sync-summary')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-copy')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-close')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-leave')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-resync')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('player-watch-party-participants-empty')),
          findsNothing,
        );
        expect(find.byType(Scrollable), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'player.watch-party.copy',
        );
        if (size.width == 360 || size.width == 1280) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('party-status-capture')),
            'party-player-${size.width.round()}',
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'artwork and room health fit $size without focusable decoration',
      (tester) async {
        final state = _party();
        await _mount(
          tester,
          size,
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                WatchPartyMediaCard(
                  media: _media,
                  titlePreference: TitleLanguagePreference.romaji,
                ),
                const SizedBox(height: 20),
                WatchPartyHealthPanel(state: state),
              ],
            ),
          ),
          textScale: size.width == 320 ? 1.4 : 1,
        );
        expect(find.text('STEINS;GATE'), findsOneWidget);
        expect(find.text('Episode 3'), findsOneWidget);
        expect(
          find.text('1 of 2 guests ready'),
          findsOneWidget,
          reason: 'broker count excludes host',
        );
        expect(find.text('Connected'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('watch-party-show-artwork')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        if (size.width == 360 || size.width == 1280) {
          await captureSetupSourcesWidget(
            tester,
            find.byKey(const ValueKey('party-status-capture')),
            'party-summary-${size.width.round()}',
          );
        }
      },
    );

    testWidgets('shared error provides focused retry and back at $size', (
      tester,
    ) async {
      final calls = <String>[];
      await _mount(
        tester,
        size,
        TetoBrowseError(
          title: 'Could not load schedule',
          message: 'The catalog could not be reached. Please try again.',
          onRetry: () => calls.add('retry'),
          onBack: () => calls.add('back'),
        ),
        textScale: size.width == 320 ? 1.4 : 1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, ['retry']);
      final nextKey =
          tester.getRect(find.text('Go back')).top >
              tester.getRect(find.text('Retry')).top + 4
          ? LogicalKeyboardKey.arrowDown
          : LogicalKeyboardKey.arrowRight;
      await tester.sendKeyEvent(nextKey);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, ['retry', 'back']);
      expect(tester.takeException(), isNull);
      if (size.width == 360 || size.width == 1280) {
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('party-status-capture')),
          'shared-error-${size.width.round()}',
        );
      }
    });
  }

  testWidgets('private artwork stays generic even if a URL is supplied', (
    tester,
  ) async {
    await _mount(
      tester,
      const Size(360, 740),
      const WatchPartyMediaCard(
        media: WatchPartyMedia(
          kind: 'private',
          title: 'Private video',
          coverUrl: 'https://s4.anilist.co/image.jpg',
        ),
        titlePreference: TitleLanguagePreference.english,
      ),
    );
    expect(
      tester.widget<NetworkArtwork>(find.byType(NetworkArtwork)).url,
      isNull,
    );
    expect(
      find.text('Private video • media stays on each device'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'loading retains a usable back action without pretending failure',
    (tester) async {
      var backs = 0;
      await _mount(
        tester,
        const Size(360, 740),
        TetoBrowseLoading(
          title: 'Preparing your video',
          actions: TetoRetryButton(
            label: 'Go back',
            icon: Icons.arrow_back_rounded,
            autofocus: true,
            onPressed: () => backs++,
          ),
        ),
        settle: false,
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(backs, 1);
      expect(find.byType(TetoBrowseError), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _PreviewPartyController extends WatchPartyController {
  _PreviewPartyController(WatchPartyState initial)
    : super(WatchPartyClient(baseUrl: 'https://example.invalid')) {
    state = initial;
  }
}

Future<void> _mount(
  WidgetTester tester,
  Size size,
  Widget child, {
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('party-status-capture'),
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}
