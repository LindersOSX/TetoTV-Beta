import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/trusted_local_artwork_registry.dart';
import 'package:anime_tv/features/catalog/application/catalog_providers.dart';
import 'package:anime_tv/features/catalog/application/latest_releases_provider.dart';
import 'package:anime_tv/features/catalog/data/anilist_catalog_client.dart';
import 'package:anime_tv/features/catalog/domain/anime_summary.dart';
import 'package:anime_tv/features/catalog/domain/latest_release.dart';
import 'package:anime_tv/features/catalog/presentation/catalog_grid.dart';
import 'package:anime_tv/features/catalog/presentation/latest_releases_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _capture = bool.fromEnvironment('CAPTURE_LATEST_RELEASES');

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final name in ['Roboto', 'TetoReleasePreview']) {
      await (FontLoader(
        name,
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    }
    await (FontLoader(
      'TetoDevanagari',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('View all from the Home My lists row keeps list filtering', (
    tester,
  ) async {
    final client = _FixtureClient();
    await _pump(
      tester,
      client: client,
      initialMyList: true,
      ids: const LatestReleaseListIds({235}, connected: true, partial: false),
    );
    expect(client.lastIds, {235});
    expect(find.text('Detective Conan'), findsOneWidget);
    expect(find.text('DAN DA DAN'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  for (final size in [
    const Size(1280, 720),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('release layout is clean and scrollable at $size', (
      tester,
    ) async {
      await _pump(
        tester,
        size: size,
        client: _FixtureClient(useCapture: _capture),
      );
      expect(find.text('Latest releases'), findsOneWidget);
      expect(find.byType(CatalogGrid), findsOneWidget);
      expect(find.textContaining('sources are checked'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _captureScreen(
        tester,
        size.width == 1280
            ? 'latest-releases-tv'
            : size.height > size.width
            ? 'latest-releases-phone'
            : 'latest-releases-phone-landscape',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final language in [
    AppLanguage.spanish,
    AppLanguage.german,
    AppLanguage.hindi,
  ]) {
    testWidgets(
      'localized large-text filters stay in bounds: ${language.code}',
      (tester) async {
        await _pump(
          tester,
          size: const Size(390, 844),
          language: language,
          scale: 1.4,
        );
        expect(find.byType(CatalogGrid), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'movie and My List filters query the selected scope, not a capped Home shelf',
    (tester) async {
      final client = _FixtureClient();
      await _pump(tester, client: client);
      await tester.tap(find.byKey(const ValueKey('release-kind-movies')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CatalogGrid>(find.byType(CatalogGrid))
            .items
            .single
            .format,
        'MOVIE',
      );
      await tester.tap(find.byKey(const ValueKey('release-kind-episodes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('release-scope-true')));
      await tester.pumpAndSettle();
      expect(client.lastIds, {235});
      expect(
        tester.widget<CatalogGrid>(find.byType(CatalogGrid)).items.single.id,
        235,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a release opens sources for that exact episode and returns focus',
    (tester) async {
      await _pump(tester);
      final first = find
          .descendant(
            of: find.byType(CatalogGrid),
            matching: find.byType(TvFocusable),
          )
          .first;
      tester.widget<TvFocusable>(first).focusNode!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Source check · 235 · episode 1200'), findsOneWidget);
      final context = tester.element(
        find.text('Source check · 235 · episode 1200'),
      );
      GoRouter.of(context).pop();
      await tester.pumpAndSettle();
      final restored = find
          .descendant(
            of: find.byType(CatalogGrid),
            matching: find.byType(TvFocusable),
          )
          .first;
      expect(tester.widget<TvFocusable>(restored).focusNode!.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'remote can move from Back to filters, cards and back without wrapping',
    (tester) async {
      await _pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TvFocusable>(find.byKey(const ValueKey('release-kind-all')))
            .focusNode!
            .hasFocus,
        true,
      );
      final first = tester
          .widget<TvFocusable>(
            find
                .descendant(
                  of: find.byType(CatalogGrid),
                  matching: find.byType(TvFocusable),
                )
                .first,
          )
          .focusNode!;
      first.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TvFocusable>(find.byKey(const ValueKey('release-kind-all')))
            .focusNode!
            .hasFocus,
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'disconnected My List has a useful connection action, not global results',
    (tester) async {
      await _pump(
        tester,
        ids: const LatestReleaseListIds({}, connected: false, partial: false),
      );
      await tester.tap(find.byKey(const ValueKey('release-scope-true')));
      await tester.pumpAndSettle();
      expect(find.text('Connect your tracker'), findsOneWidget);
      expect(find.text('Connect tracker'), findsOneWidget);
      expect(find.byType(CatalogGrid), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('catalog failure shows retry and refresh recovers', (
    tester,
  ) async {
    final client = _FixtureClient()..fail = true;
    await _pump(tester, client: client);
    expect(
      find.text('Latest releases are temporarily unavailable'),
      findsOneWidget,
    );
    client.fail = false;
    await tester.tap(find.byKey(const ValueKey('releases-refresh')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogGrid), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'failed refresh keeps readable cards with a stale-results explanation',
    (tester) async {
      final client = _FixtureClient();
      await _pump(tester, client: client);
      client.fail = true;
      await tester.tap(find.byKey(const ValueKey('releases-refresh')));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogGrid), findsOneWidget);
      expect(
        find.text('Could not refresh. Showing the previous releases.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'load more keeps existing cards and removes its action without lost focus',
    (tester) async {
      final client = _FixtureClient()..more = true;
      await _pump(tester, client: client);
      final more = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('releases-load-more')),
      );
      more.focusNode!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(client.lastPage, 2);
      expect(find.byKey(const ValueKey('releases-load-more')), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'releases.filter.all',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  _FixtureClient? client,
  LatestReleaseListIds? ids,
  AppLanguage language = AppLanguage.english,
  double scale = 1,
  bool initialMyList = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (_capture && client?.useCapture == true) {
    // Start file decoding in the real async zone, before widget-test fake
    // timers can leave the Image.file decode waiting at capture time.
    await tester.runAsync(() async {
      final directory = Directory('build/latest-release-visuals/fixtures');
      if (!directory.existsSync()) return;
      for (final file in directory.listSync().whereType<File>().where(
        (file) => file.path.endsWith('.jpg'),
      )) {
        final provider = ResizeImage.resizeIfNeeded(
          260,
          null,
          FileImage(File.fromUri(file.absolute.uri)),
        );
        final ready = Completer<void>();
        final stream = provider.resolve(const ImageConfiguration());
        final listener = ImageStreamListener(
          (_, _) => ready.complete(),
          onError: (Object error, StackTrace? stack) =>
              ready.completeError(error, stack),
        );
        stream.addListener(listener);
        try {
          await ready.future.timeout(const Duration(seconds: 10));
        } finally {
          stream.removeListener(listener);
        }
      }
    });
  }
  final router = GoRouter(
    initialLocation: '/latest-releases',
    routes: [
      GoRoute(
        path: '/latest-releases',
        builder: (_, _) => LatestReleasesScreen(initialMyList: initialMyList),
      ),
      GoRoute(
        path: '/resolve',
        builder: (_, state) => Scaffold(
          body: Text(
            'Source check · ${state.uri.queryParameters['anilistId']} · episode ${state.uri.queryParameters['episode']}',
          ),
        ),
      ),
      GoRoute(
        path: '/anime/:id',
        builder: (_, _) => const Scaffold(body: Text('Details')),
      ),
      GoRoute(
        path: '/settings/accounts',
        builder: (_, _) => const Scaffold(body: Text('Accounts')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogClientProvider.overrideWithValue(client ?? _FixtureClient()),
        latestReleaseListIdsProvider.overrideWith(
          (_) async =>
              ids ??
              const LatestReleaseListIds(
                {235},
                connected: true,
                partial: false,
              ),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.dark,
        locale: language.locale,
        supportedLocales: TetoLocalizations.supportedLocales,
        localizationsDelegates: const [
          TetoLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(
            key: const ValueKey('latest-releases-capture'),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FixtureClient extends AniListCatalogClient {
  _FixtureClient({this.useCapture = false});
  final bool useCapture;
  bool fail = false, more = false;
  Set<int>? lastIds;
  int lastPage = 0;
  @override
  Future<LatestReleasePage> latestReleases({
    int page = 1,
    DateTime? asOf,
    LatestReleaseKind kind = LatestReleaseKind.all,
    Set<int>? mediaIds,
  }) async {
    if (fail) throw StateError('Offline test');
    lastIds = mediaIds;
    lastPage = page;
    final now = asOf ?? DateTime.now();
    return LatestReleasePage(
      items: mergeLatestReleases(
        _samples(now, capture: useCapture).where(
          (entry) => mediaIds == null || mediaIds.contains(entry.anime.id),
        ),
        asOf: now,
        kind: kind,
      ),
      hasNextPage: more && page == 1,
      asOf: now,
    );
  }
}

List<LatestRelease> _samples(DateTime now, {bool capture = false}) {
  if (capture) {
    final file = File('build/latest-release-visuals/fixtures/releases.json');
    if (file.existsSync()) {
      final rows = jsonDecode(file.readAsStringSync()) as List;
      return [
        for (final row in rows)
          LatestRelease(
            anime: AnimeSummary(
              id: row['id'] as int,
              title: row['title'] as String,
              description: '',
              episodes: row['episodes'] as int?,
              score: (row['score'] as num?)?.toDouble(),
              format: row['format'] as String?,
              status: row['status'] as String?,
              coverImageUrl: _cover(row['id'] as int),
            ),
            releasedAt: DateTime.parse(row['releasedAt'] as String),
            kind: LatestReleaseKind.values.byName(row['kind'] as String),
            episode: row['episode'] as int?,
            dateOnly: row['dateOnly'] == true,
          ),
      ];
    }
  }
  const titles = [
    (235, 'Detective Conan', 'TV'),
    (171018, 'DAN DA DAN', 'TV'),
    (154587, 'Frieren: Beyond Journey’s End', 'TV'),
    (21, 'One Piece', 'TV'),
    (199, 'A new movie', 'MOVIE'),
    (9253, 'A new special', 'SPECIAL'),
    (16498, 'Attack on Titan', 'TV'),
    (40748, 'Jujutsu Kaisen', 'TV'),
  ];
  return [
    for (var i = 0; i < titles.length; i++)
      LatestRelease(
        anime: AnimeSummary(
          id: titles[i].$1,
          title: titles[i].$2,
          description: '',
          episodes: null,
          score: null,
          format: titles[i].$3,
        ),
        releasedAt: now.subtract(Duration(hours: i + 1)),
        kind: titles[i].$3 == 'MOVIE'
            ? LatestReleaseKind.movies
            : titles[i].$3 == 'SPECIAL'
            ? LatestReleaseKind.specials
            : LatestReleaseKind.episodes,
        episode: i == 0
            ? 1200
            : titles[i].$3 == 'TV'
            ? i + 1
            : null,
        dateOnly: titles[i].$3 != 'TV',
      ),
  ];
}

String? _cover(int id) {
  final file = File('build/latest-release-visuals/fixtures/$id.jpg');
  if (!file.existsSync()) return null;
  final uri = file.absolute.uri;
  TrustedLocalArtworkRegistry.instance.register(uri);
  return uri.toString();
}

Future<void> _captureScreen(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('latest-releases-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/latest-release-visuals');
    await directory.create(recursive: true);
    await File(
      '${directory.path}/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
