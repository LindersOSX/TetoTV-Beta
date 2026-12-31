import 'dart:async';
import 'package:anime_tv/core/diagnostics/diagnostic_incident_bus.dart';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/aniyomi_web_provider.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

const _episode = EpisodeReference(
  anilistMediaId: 1,
  title: 'Example Show',
  episode: 2,
);

class _Store extends AddonStore {
  _Store({this.installed = const [], this.health = const {}})
    : super(TetoTvDatabase.instance);
  final List<InstalledStreamingAddon> installed;
  final Map<String, ProviderHealth> health;
  final healthy = <String>[];
  final incidentFlags = <bool>[];
  final failures =
      <({String id, Object error, String? stage, String? reason})>[];

  @override
  Future<Map<String, ProviderHealth>> providerHealth() async => health;
  @override
  Future<List<InstalledStreamingAddon>> installedStreamingAddons() async =>
      installed;
  @override
  Future<void> recordProviderHealthyResponse(String id) async {
    healthy.add(id);
  }

  @override
  Future<ProviderHealth> recordProviderFailure(
    String id,
    Object error, {
    String? stage,
    String? reason,
    bool reportIncident = true,
  }) async {
    incidentFlags.add(reportIncident);
    failures.add((id: id, error: error, stage: stage, reason: reason));
    return ProviderHealth(providerId: id);
  }
}

class _Provider implements WebStreamingProvider {
  _Provider(this.id, {this.fail = false});
  @override
  final String id;
  @override
  String get name => id;
  final bool fail;
  int calls = 0;
  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) async {
    calls++;
    if (fail) throw StateError('Fixture unavailable.');
    return [
      WebStreamResult(
        providerId: id,
        providerName: name,
        title: '1080p',
        uri: Uri.parse('https://video.example/episode2.m3u8'),
        matchedEpisodeNumber: episode.episode,
        matchedSeriesTitle: episode.title,
        audioCapability: WebStreamAudioCapability.unknown,
      ),
    ];
  }
}

class _SlowProvider implements WebStreamingProvider {
  const _SlowProvider(this.id, this.delay);

  @override
  final String id;
  final Duration delay;

  @override
  String get name => id;

  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) async {
    await Future<void>.delayed(delay);
    cancellation?.throwIfCancelled();
    return [
      WebStreamResult(
        providerId: id,
        providerName: name,
        title: '1080p',
        uri: Uri.parse('https://video.example/slow-episode2.m3u8'),
        matchedEpisodeNumber: episode.episode,
        matchedSeriesTitle: episode.title,
        audioCapability: WebStreamAudioCapability.unknown,
      ),
    ];
  }
}

AniyomiWebProvider _native() => AniyomiWebProvider(
  extensionId: 'example-extension',
  sourceId: '9',
  name: 'Native fixture',
  validateResultTarget: (_) async {},
  request: (request) async => switch (request['operation']) {
    'search' => {
      'items': [
        {'url': '/show', 'title': _episode.title},
      ],
    },
    'details' => {
      'item': {'url': '/show', 'title': _episode.title},
    },
    'episodes' => {
      'chapters': [
        {'url': '/ep2', 'name': 'Episode 2', 'number': 2.0},
      ],
    },
    'videos' => {
      'videos': [
        {'url': 'https://video.example/episode2.m3u8', 'quality': '1080p'},
      ],
    },
    _ => throw StateError('Unexpected operation'),
  },
);

void main() {
  test(
    'a six-plugin cold-start search includes providers that finish discovery after search starts',
    () async {
      AniyomiWebProvider apk(
        String id, {
        bool blocked = false,
        bool catalog = false,
        bool empty = false,
      }) => AniyomiWebProvider(
        extensionId: 'fixture-$id',
        sourceId: id,
        name: 'Fixture $id',
        requiresLocalProxy: blocked,
        validateResultTarget: (_) async {},
        request: (args) async {
          if (catalog && args['operation'] == 'videos') {
            throw const AniyomiFailure(
              'unsupported_extension_capability',
              capabilityCode: 'catalog_only',
            );
          }
          if (empty && args['operation'] == 'search') {
            return {'items': <Object>[]};
          }
          return _native().request(args);
        },
      );
      final initial = [
        apk('1', empty: true),
        apk('2', blocked: true),
        apk('3', catalog: true),
      ];
      final settled = Completer<List<WebStreamingProvider>>();
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () => initial,
        settledAdditionalProvidersLoader: () => settled.future,
      );
      WebStreamSearchProgress? last;
      await for (final progress in aggregator.searchIncrementally(_episode)) {
        last = progress;
        if (!settled.isCompleted && progress.completedProviders == 3) {
          expect(progress.isComplete, isFalse);
          settled.complete([
            ...initial,
            apk('4', blocked: true),
            apk('5', empty: true),
            apk('6'),
          ]);
        }
      }
      expect(last?.isComplete, isTrue);
      expect(last?.totalProviders, 6);
      expect(
        last?.aggregation.streams.single.providerId,
        'aniyomi:anime:source:6',
      );
    },
  );

  test(
    'cancelling a search does not wait for pending discovery or dispatch late sources',
    () async {
      final pending = Completer<List<WebStreamingProvider>>();
      final late = _Provider('late');
      final initialProgress = Completer<void>();
      final subscription =
          aggregateWebStreamingProvidersIncrementally(
            [],
            _episode,
            lateProviders: pending.future,
          ).listen((_) {
            if (!initialProgress.isCompleted) initialProgress.complete();
          });
      await initialProgress.future;
      await subscription.cancel().timeout(const Duration(seconds: 1));
      pending.complete([late]);
      await Future<void>.delayed(Duration.zero);
      expect(late.calls, 0);
    },
  );

  test(
    'active search joins late approved sources without declaring an incomplete snapshot final',
    () async {
      final settled = Completer<List<WebStreamingProvider>>();
      final ready = _Provider('aniyomi:anime:source:1');
      final late = _native();
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () => [ready],
        settledAdditionalProvidersLoader: () => settled.future,
      );
      final snapshots = <WebStreamSearchProgress>[];
      await for (final progress in aggregator.searchIncrementally(_episode)) {
        snapshots.add(progress);
        if (progress.aggregation.streams.isNotEmpty && !settled.isCompleted) {
          expect(progress.awaitingProviders, isTrue);
          expect(progress.isComplete, isFalse);
          settled.complete([ready, late, late]);
        }
      }
      expect(ready.calls, 1);
      expect(snapshots.last.isComplete, isTrue);
      expect(snapshots.last.totalProviders, 2);
      expect(snapshots.last.completedProviders, 2);
      expect(
        snapshots.last.aggregation.streams.map((stream) => stream.providerId),
        contains(late.id),
      );
    },
  );

  test(
    'a cold empty initial snapshot waits for the first late provider',
    () async {
      final settled = Completer<List<WebStreamingProvider>>();
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () => [],
        settledAdditionalProvidersLoader: () => settled.future,
      );
      final progress = <WebStreamSearchProgress>[];
      await for (final snapshot in aggregator.searchIncrementally(_episode)) {
        progress.add(snapshot);
        if (!settled.isCompleted) {
          expect(snapshot.isComplete, isFalse);
          settled.complete([_native()]);
        }
      }
      expect(progress.last.totalProviders, 1);
      expect(progress.last.isComplete, isTrue);
      expect(progress.last.aggregation.streams, hasLength(1));
    },
  );

  test(
    'additional APK worker wave has time to finish without increasing concurrency',
    () {
      expect(
        webProviderBackgroundBudgetForNativeWave(
          configuredBudget: defaultWebProviderBackgroundBudget,
          playableNativeProviders: 4,
          maxConcurrentProviders: 3,
        ),
        const Duration(seconds: 85),
      );
      expect(
        webProviderBackgroundBudgetForNativeWave(
          configuredBudget: defaultWebProviderBackgroundBudget,
          playableNativeProviders: 2,
          maxConcurrentProviders: 3,
        ),
        defaultWebProviderBackgroundBudget,
      );
      expect(
        webProviderBackgroundBudgetForNativeWave(
          configuredBudget: const Duration(milliseconds: 20),
          playableNativeProviders: 4,
          maxConcurrentProviders: 3,
        ),
        const Duration(milliseconds: 20),
      );
      expect(
        webProviderBackgroundBudgetForNativeWave(
          configuredBudget: defaultWebProviderBackgroundBudget,
          playableNativeProviders: 128,
          maxConcurrentProviders: 3,
        ),
        const Duration(seconds: 85),
      );
    },
  );

  test(
    'catalog-only capability skips further searches only for the exact approved APK',
    () async {
      final store = _Store();
      var hash = List.filled(64, 'a').join();
      var requests = 0;
      var catalogOnly = true;
      final aggregator = WebStreamAggregator(
        store,
        additionalProvidersLoader: () => [
          AniyomiWebProvider(
            extensionId: 'example-extension',
            sourceId: '9',
            name: 'Catalog fixture',
            apkSha256: hash,
            validateResultTarget: (_) async {},
            request: (request) async {
              requests++;
              if (catalogOnly && request['operation'] == 'videos') {
                throw const AniyomiFailure(
                  'unsupported_extension_capability',
                  capabilityCode: 'catalog_only',
                );
              }
              return _native().request(request);
            },
          ),
        ],
      );
      final first = await aggregator.search(_episode);
      expect(first.failures.single.reason, 'catalog_only');
      expect(requests, 4);
      final second = await aggregator.search(_episode);
      expect(second.failures.single.reason, 'catalog_only');
      expect(requests, 4);
      hash = List.filled(64, 'b').join();
      catalogOnly = false;
      final third = await aggregator.search(_episode);
      expect(third.streams, hasLength(1));
      expect(requests, 8);
      expect(store.failures, isEmpty);
    },
  );

  test(
    'known playback capability failures are unavailable and do not report provider incidents',
    () async {
      final store = _Store();
      var requests = 0;
      final blocked = AniyomiWebProvider(
        extensionId: 'example-extension',
        sourceId: '11',
        name: 'Local server fixture',
        requiresLocalProxy: true,
        request: (_) async {
          requests++;
          throw StateError('Must not dispatch');
        },
      );
      final aggregator = WebStreamAggregator(
        store,
        additionalProvidersLoader: () => [blocked, _native()],
      );
      final result = await aggregator.search(_episode);
      expect(result.streams, hasLength(1));
      expect(
        result.failures.single.status,
        WebProviderFailureStatus.unavailable,
      );
      expect(result.failures.single.reason, 'local_streaming_proxy');
      expect(requests, 0);
      expect(store.failures, isEmpty);
    },
  );
  test(
    'known blocked APKs do not occupy discovery slots, including late sources',
    () async {
      final store = _Store();
      final incidents = <DiagnosticIncident>[];
      diagnosticIncidentListener = incidents.add;
      addTearDown(() => diagnosticIncidentListener = null);
      var blockedCalls = 0;
      var playableCalls = 0;
      var blockedAttemptDiagnostics = 0;
      AniyomiWebProvider provider(String id, {required bool blocked}) =>
          AniyomiWebProvider(
            extensionId: 'fixture-$id',
            sourceId: id,
            name: 'Fixture $id',
            requiresLocalProxy: blocked,
            validateResultTarget: (_) async {},
            onDiagnostic: (_) {
              if (blocked) blockedAttemptDiagnostics++;
            },
            request: (args) async {
              if (blocked) {
                blockedCalls++;
                throw StateError('Blocked APK must not be dispatched');
              }
              playableCalls++;
              return _native().request(args);
            },
          );
      final first = provider('21', blocked: true);
      final second = provider('22', blocked: false);
      final third = provider('23', blocked: true);
      final fourth = provider('24', blocked: false);
      final settled = Completer<List<WebStreamingProvider>>();
      final aggregator = WebStreamAggregator(
        store,
        additionalProvidersLoader: () => [first, second],
        settledAdditionalProvidersLoader: () => settled.future,
      );
      WebStreamSearchProgress? last;
      await for (final progress in aggregator.searchIncrementally(_episode)) {
        last = progress;
        expect(progress.pendingProviderNames, isNot(contains(first.name)));
        expect(progress.pendingProviderNames, isNot(contains(third.name)));
        if (progress.completedProviders == 2 && !settled.isCompleted) {
          settled.complete([first, second, third, fourth]);
        }
      }
      expect(last!.isComplete, isTrue);
      expect(last.totalProviders, 4);
      expect(last.completedProviders, 4);
      expect(
        last.aggregation.streams.map((stream) => stream.providerId).toSet(),
        {second.id, fourth.id},
      );
      expect(last.aggregation.failures.map((failure) => failure.reason), [
        'local_streaming_proxy',
        'local_streaming_proxy',
      ]);
      expect(blockedCalls, 0);
      // The earlier code emitted an attempt diagnostic despite having an APK
      // preflight exclusion. The new path never invokes blocked providers.
      expect(blockedAttemptDiagnostics, 0);
      expect(playableCalls, 8);
      expect(store.failures, isEmpty);
      expect(incidents, isEmpty);
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default constructor retains the empty Seanime-only path', () async {
    final progress = await WebStreamAggregator(
      _Store(),
    ).searchIncrementally(_episode).last;
    expect(progress.totalProviders, 0);
    expect(progress.aggregation.streams, isEmpty);
    expect(progress.aggregation.failures, isEmpty);
    expect(progress.isComplete, isTrue);
  });

  test(
    'ready native source invalidates a shared cold-start empty snapshot',
    () async {
      var generation = 0;
      var loaderCalls = 0;
      var providers = <WebStreamingProvider>[];
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () {
          loaderCalls++;
          return providers;
        },
        additionalProviderSnapshotGeneration: () => generation,
      );

      final cold = await aggregator.watchSearchIncrementally(_episode).last;
      expect(cold.aggregation.streams, isEmpty);
      expect(loaderCalls, 1);

      final replay = await aggregator.watchSearchIncrementally(_episode).last;
      expect(replay.aggregation.streams, isEmpty);
      expect(loaderCalls, 1, reason: 'An unchanged snapshot remains cached.');

      final ready = _Provider('aniyomi:anime:source:9');
      providers = [ready];
      generation++;
      final refreshed = await aggregator
          .watchSearchIncrementally(_episode)
          .last;

      expect(loaderCalls, 2);
      expect(ready.calls, 1);
      expect(refreshed.aggregation.streams.single.providerId, ready.id);
    },
  );

  test(
    'native source joins the existing pool and gets correct progress counts',
    () async {
      final store = _Store();
      final progress = await WebStreamAggregator(
        store,
        additionalProvidersLoader: () async => [_native()],
      ).searchIncrementally(_episode).last;
      expect(progress.totalProviders, 1);
      expect(progress.completedProviders, 1);
      expect(progress.isComplete, isTrue);
      expect(
        progress.aggregation.streams.single.providerId,
        'aniyomi:anime:source:9',
      );
      expect(progress.aggregation.failures, isEmpty);
      expect(store.healthy, contains('aniyomi:anime:source:9'));
    },
  );

  test(
    'additional provider outlives the normal deadline and foreground budget',
    () async {
      final provider = _SlowProvider(
        'aniyomi:anime:source:10',
        const Duration(milliseconds: 25),
      );
      final updates = await WebStreamAggregator(
        _Store(),
        providerDeadline: const Duration(milliseconds: 5),
        interactiveBudget: const Duration(milliseconds: 8),
        backgroundBudget: const Duration(milliseconds: 100),
        additionalProvidersLoader: () async => [provider],
      ).searchIncrementally(_episode).toList();

      expect(defaultWebProviderDeadline, const Duration(seconds: 12));
      expect(
        updates,
        contains(
          isA<WebStreamSearchProgress>()
              .having((item) => item.isForegroundComplete, 'foreground', true)
              .having((item) => item.isComplete, 'complete', false),
        ),
      );
      expect(updates.last.aggregation.failures, isEmpty);
      expect(updates.last.aggregation.streams.single.providerId, provider.id);
    },
  );

  test(
    'failed native peer never suppresses a successful source result',
    () async {
      final failed = _Provider('aniyomi:anime:source:8', fail: true);
      final progress = await WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => [failed, _native()],
      ).searchIncrementally(_episode).last;
      expect(progress.totalProviders, 2);
      expect(progress.completedProviders, 2);
      expect(
        progress.aggregation.streams.single.providerId,
        'aniyomi:anime:source:9',
      );
      expect(progress.aggregation.failures.single.providerId, failed.id);
    },
  );

  test('a paused provider yields its slot to a ready source', () async {
    final paused = _Provider('aniyomi:anime:source:8', fail: true);
    final ready = _Provider('aniyomi:anime:source:9');
    final store = _Store(
      health: {
        paused.id: ProviderHealth(
          providerId: paused.id,
          consecutiveFailures: 5,
          quarantinedUntil: DateTime.now().add(const Duration(minutes: 5)),
        ),
      },
    );
    final results = await WebStreamAggregator(
      store,
      maxConcurrentProviders: 1,
      additionalProvidersLoader: () async => [paused, ready],
    ).searchIncrementally(_episode).toList();
    final first = results.firstWhere((item) => item.completedProviders == 1);
    expect(first.aggregation.streams.single.providerId, ready.id);
    expect(results.last.isComplete, isTrue);
    expect(paused.calls, 1);
  });

  test('partial results retain failed peers without a crash report', () async {
    final incidents = <DiagnosticIncident>[];
    diagnosticIncidentListener = incidents.add;
    addTearDown(() => diagnosticIncidentListener = null);
    final store = _Store();
    final providers = [
      for (final id in ['8', '10'])
        AniyomiWebProvider(
          extensionId: 'aniyomi:anime:example-extension',
          sourceId: id,
          name: 'Native fixture $id',
          request: (_) async => throw const AniyomiFailure('invalid_request'),
        ),
      _native(),
    ];
    final progress = await WebStreamAggregator(
      store,
      additionalProvidersLoader: () async => providers,
    ).searchIncrementally(_episode).last;
    expect(progress.aggregation.streams, hasLength(1));
    expect(progress.aggregation.failures, hasLength(2));
    expect(store.failures, hasLength(2));
    expect(store.incidentFlags, [false, false]);
    expect(incidents, isEmpty);
  });

  test(
    'a failed retry retains other streams without reporting an outage',
    () async {
      final incidents = <DiagnosticIncident>[];
      diagnosticIncidentListener = incidents.add;
      addTearDown(() => diagnosticIncidentListener = null);
      final failed = _Provider('aniyomi:anime:source:8', fail: true);
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => [failed, _native()],
      );
      await aggregator.watchSearchIncrementally(_episode).last;
      final retry = await aggregator.retryProvidersIncrementally(_episode, [
        failed.id,
      ]).last;
      expect(failed.calls, 2);
      expect(retry.aggregation.streams, hasLength(1));
      expect(retry.aggregation.failures.single.providerId, failed.id);
      expect(incidents, isEmpty);
    },
  );

  test(
    'native request rejection retains its safe operation stage in aggregation',
    () async {
      final incidents = <DiagnosticIncident>[];
      diagnosticIncidentListener = incidents.add;
      addTearDown(() => diagnosticIncidentListener = null);
      final store = _Store();
      final provider = AniyomiWebProvider(
        extensionId: 'aniyomi:anime:example-extension',
        sourceId: '9',
        name: 'Native fixture',
        request: (_) async => throw const AniyomiFailure('invalid_request'),
      );

      final progress = await WebStreamAggregator(
        store,
        additionalProvidersLoader: () async => [provider],
      ).searchIncrementally(_episode).last;

      final failure = progress.aggregation.failures.single;
      expect(failure.status, WebProviderFailureStatus.failed);
      expect(failure.stage, 'search');
      expect(failure.reason, 'invalid_payload');
      expect(store.failures.single.stage, 'search');
      expect(store.failures.single.reason, 'invalid_payload');
      expect(store.incidentFlags, [false]);
      expect(
        incidents.where((item) => item.component == 'provider-search'),
        hasLength(1),
      );
      final context = incidents.single.context as Map;
      expect(context['failed_count'], 1);
      expect(context['state'], [
        {'kind': 'returned_results', 'count': 0},
      ]);
      expect(context['stage'], 'search');
      expect(context['reason_code'], 'invalid_payload');
      expect(context['status'], 'failed');
      expect(context['count'], 0);
      expect(context['elapsed_ms'], isNonNegative);
      expect(context['queue_ms'], isNonNegative);
      expect(store.failures.single.error, isNot(contains('invalid_request')));
    },
  );

  test(
    'provider outcome fields are closed, bounded and retain HTTP status',
    () {
      final details = webProviderSearchOutcomeDiagnosticDetails(
        'invalid-private-session',
        stage: 'stream_extraction',
        reason: 'http_403',
        status: 'failed',
        count: -1,
        elapsedMs: 999999999,
        queueMs: -1,
      );
      expect(details['http_status'], 403);
      expect(details['stage'], 'stream_extraction');
      expect(details['count'], 0);
      expect(details['elapsed_ms'], 3600000);
      expect(details['queue_ms'], 0);
      expect(details['session_id'], 'provider-search-unknown');
      final invalid = webProviderSearchOutcomeDiagnosticDetails(
        'private',
        stage: 'private-user-title',
        reason: 'https://private.example',
        status: 'private',
      );
      expect(invalid['stage'], 'unknown');
      expect(invalid['status'], 'unknown');
      expect(invalid['reason_code'], 'other');
      final success = webProviderSearchOutcomeDiagnosticDetails(
        'private',
        status: 'success',
        reason: 'streams_returned',
      );
      expect(success['reason_code'], 'streams_returned');
      final noMatch = webProviderSearchOutcomeDiagnosticDetails(
        'private',
        status: 'noMatch',
        reason: 'empty_result',
      );
      expect(noMatch['status'], 'noMatch');
    },
  );

  test('native diagnostic identity is stable without becoming a URI', () {
    final message = webProviderSearchDiagnosticMessage(
      _Provider('aniyomi:anime:source:-8123456789012345678'),
      status: 'failed',
      count: 0,
      stage: 'search',
      reason: 'invalid_payload',
    );
    final malformed = webProviderSearchDiagnosticMessage(
      _Provider('aniyomi:anime:source:https://private.example/secret'),
      status: 'failed',
      count: 0,
      stage: 'runtime',
      reason: 'provider_error',
    );

    expect(
      message,
      contains('provider=aniyomi_anime_source_-8123456789012345678'),
    );
    expect(
      redactDiagnosticValue(message),
      contains('provider=aniyomi_anime_source_-8123456789012345678'),
    );
    expect(redactDiagnosticValue(message), isNot(contains('[URI]')));
    expect(message, isNot(contains('provider=aniyomi:')));
    expect(malformed, contains('provider=unknown'));
    expect(malformed, isNot(contains('private.example')));
    expect(malformed, isNot(contains('secret')));
  });

  test(
    'native loader failure is reported without aborting aggregation',
    () async {
      final progress = await WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => throw StateError('No worker'),
      ).searchIncrementally(_episode).last;
      expect(progress.isComplete, isTrue);
      expect(progress.totalProviders, 1);
      expect(progress.completedProviders, 1);
      expect(progress.aggregation.failures.single.providerId, 'aniyomi:loader');
      expect(
        progress.aggregation.failures.single.status,
        WebProviderFailureStatus.unavailable,
      );
    },
  );

  test(
    'additional providers participate in source-specific retries only',
    () async {
      final one = _Provider('aniyomi:anime:source:1');
      final two = _Provider('aniyomi:anime:source:2');
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => [one, two],
      );
      final progress = await aggregator.retryProvidersIncrementally(_episode, [
        two.id,
      ]).last;
      expect(one.calls, 0);
      expect(two.calls, 1);
      expect(progress.totalProviders, 1);
      expect(progress.aggregation.streams.single.providerId, two.id);
    },
  );

  test(
    'Seanime-only retry never invokes or reports the native loader',
    () async {
      var loaderCalls = 0;
      final aggregator = WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () {
          loaderCalls++;
          throw StateError('Native loader must stay out of this retry.');
        },
      );

      final progress = await aggregator.retryProvidersIncrementally(_episode, [
        'seanime-only-provider',
      ]).last;

      expect(loaderCalls, 0);
      expect(progress.aggregation.failures, isEmpty);
      expect(progress.isComplete, isTrue);
    },
  );

  testWidgets(
    'hung native discovery releases Seanime after its short optional budget',
    (tester) async {
      final pending = Completer<List<WebStreamingProvider>>();
      final addon = InstalledStreamingAddon(
        manifest: MarketplaceAddon.tryParse({
          'id': 'seanime-fixture',
          'name': 'Seanime fixture',
          'manifestURI': 'https://catalog.example/manifest.json',
          'type': 'onlinestream-provider',
          'language': 'javascript',
        }, repositoryUrl: 'https://catalog.example/index.json')!,
        payload: 'class Provider {}',
        enabled: true,
        installedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final updates = <WebStreamSearchProgress>[];
      final subscription = WebStreamAggregator(
        _Store(installed: [addon]),
        additionalProvidersLoader: () => pending.future,
        // Exercise pool admission without loading a platform QuickJS bridge.
        backgroundBudget: Duration.zero,
      ).searchIncrementally(_episode).listen(updates.add);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 249));
      expect(updates, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(updates, isNotEmpty);
      expect(updates.first.totalProviders, 2);
      expect(updates.first.pendingProviderNames, contains('Seanime fixture'));
      expect(updates.last.isComplete, isTrue);
      expect(
        updates.last.aggregation.failures.map((failure) => failure.providerId),
        containsAll(['aniyomi:loader', 'seanime-fixture']),
      );
      final lateProvider = _Provider('aniyomi:anime:source:99');
      pending.complete([lateProvider]);
      await tester.pump();
      expect(lateProvider.calls, 0);
      unawaited(subscription.cancel());
      await tester.pump();
    },
  );

  test(
    'duplicate injected IDs do not double-dispatch a native source',
    () async {
      final one = _Provider('aniyomi:anime:source:1');
      final duplicate = _Provider(one.id);
      final progress = await WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => [one, duplicate],
      ).searchIncrementally(_episode).last;
      expect(progress.totalProviders, 1);
      expect(one.calls, 1);
      expect(duplicate.calls, 0);
    },
  );

  test(
    'runtime additions cannot take over an existing Seanime identity',
    () async {
      final addon = InstalledStreamingAddon(
        manifest: MarketplaceAddon.tryParse({
          'id': 'seanime-fixture',
          'name': 'Seanime fixture',
          'manifestURI': 'https://catalog.example/manifest.json',
          'type': 'onlinestream-provider',
          'language': 'javascript',
        }, repositoryUrl: 'https://catalog.example/index.json')!,
        payload: 'class Provider {}',
        enabled: false,
        installedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final takeover = _Provider('SEANIME-FIXTURE');
      final progress = await WebStreamAggregator(
        _Store(installed: [addon]),
        additionalProvidersLoader: () async => [takeover, _native()],
      ).searchIncrementally(_episode).last;
      expect(takeover.calls, 0);
      expect(progress.totalProviders, 1);
      expect(
        progress.aggregation.streams.single.providerId,
        'aniyomi:anime:source:9',
      );
    },
  );

  test(
    'oversized native loader list fails closed with a bounded diagnostic',
    () async {
      final provider = _Provider('aniyomi:anime:source:1');
      final progress = await WebStreamAggregator(
        _Store(),
        additionalProvidersLoader: () async => List.filled(129, provider),
      ).searchIncrementally(_episode).last;
      expect(provider.calls, 0);
      expect(progress.isComplete, isTrue);
      expect(
        progress.aggregation.failures.single.reason,
        'native_provider_loader_unavailable',
      );
    },
  );
}
