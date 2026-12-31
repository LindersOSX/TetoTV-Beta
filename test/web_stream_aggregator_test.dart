import 'dart:async';

import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/features/marketplace/application/web_stream_aggregator.dart';
import 'package:anime_tv/features/marketplace/data/addon_store.dart';
import 'package:anime_tv/features/marketplace/data/seanime_javascript_provider.dart';
import 'package:anime_tv/features/marketplace/domain/addon_models.dart';
import 'package:anime_tv/features/streaming/domain/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a failed provider does not hide another provider result', () async {
    const episode = EpisodeReference(
      anilistMediaId: 1,
      title: 'Test',
      episode: 2,
    );
    final result = await aggregateWebStreamingProviders([
      _FakeProvider('broken', 'Broken', () => throw StateError('offline')),
      _FakeProvider(
        'working',
        'Working',
        () async => [
          WebStreamResult(
            providerId: 'working',
            providerName: 'Working',
            title: '1080p',
            uri: Uri.parse('https://cdn.example.com/video.m3u8'),
          ),
        ],
      ),
    ], episode);

    expect(result.streams, hasLength(1));
    expect(result.streams.single.providerName, 'Working');
    expect(result.failures, hasLength(1));
    expect(result.failures.single.providerName, 'Broken');
    expect(result.failures.single.message, 'offline');
    expect(result.failures.single.message, isNot(contains('Bad state')));
  });

  test('same stream URL stays visible once per provider', () async {
    final sharedUri = Uri.parse('https://cdn.example.com/video.m3u8');
    final result = await aggregateWebStreamingProviders([
      _FakeProvider(
        'one',
        'One',
        () async => [
          WebStreamResult(
            providerId: 'one',
            providerName: 'One',
            title: 'Auto',
            uri: sharedUri,
          ),
        ],
      ),
      _FakeProvider(
        'two',
        'Two',
        () async => [
          WebStreamResult(
            providerId: 'two',
            providerName: 'Two',
            title: 'Auto',
            uri: sharedUri,
          ),
        ],
      ),
    ], const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1));

    expect(result.streams, hasLength(2));
    expect(result.streams.map((item) => item.providerId), ['one', 'two']);
  });

  test('selective retry replaces only the requested provider outcome', () {
    final retained = WebStreamResult(
      providerId: 'working',
      providerName: 'Working',
      title: 'Working 1080p',
      uri: Uri.parse('https://working.example/stream.m3u8'),
    );
    final recovered = WebStreamResult(
      providerId: 'failed',
      providerName: 'Recovered',
      title: 'Recovered 720p',
      uri: Uri.parse('https://recovered.example/stream.m3u8'),
    );
    final merged = mergeRetriedWebProviderAggregation(
      current: WebStreamAggregation(
        streams: [retained],
        failures: const [
          WebProviderFailure(
            providerName: 'Failed',
            providerId: 'failed',
            message: 'Timed out.',
          ),
          WebProviderFailure(
            providerName: 'No match',
            providerId: 'no-match',
            status: WebProviderFailureStatus.noMatch,
            message: 'No match.',
          ),
        ],
      ),
      retry: WebStreamAggregation(streams: [recovered]),
      retriedProviderIds: const {'FAILED'},
    );

    expect(merged.streams.map((stream) => stream.providerId), [
      'failed',
      'working',
    ]);
    expect(merged.failures.single.providerId, 'no-match');
  });

  test('provider name isolates shared URLs when provider ids are empty', () {
    final sharedUri = Uri.parse('https://cdn.example.com/shared.m3u8');
    final result = mergeWebProviderOutcomes([
      (
        streams: [
          WebStreamResult(
            providerId: '',
            providerName: 'Provider One',
            title: '1080p',
            uri: sharedUri,
          ),
        ],
        failure: null,
      ),
      (
        streams: [
          WebStreamResult(
            providerId: '',
            providerName: 'Provider Two',
            title: '1080p',
            uri: sharedUri,
          ),
        ],
        failure: null,
      ),
    ]);

    expect(result.streams, hasLength(2));
    expect(result.streams.map((item) => item.providerName), [
      'Provider One',
      'Provider Two',
    ]);
  });

  test('provider-fair ordering interleaves deterministic quality buckets', () {
    WebStreamResult stream(String id, String provider, String quality) =>
        WebStreamResult(
          providerId: id,
          providerName: provider,
          title: '$provider $quality',
          quality: quality,
          uri: Uri.parse('https://$id.example/$quality.m3u8'),
        );
    final providerA = [
      stream('provider-a', 'Example Provider A', '720p'),
      stream('provider-a', 'Example Provider A', '2160p'),
      stream('provider-a', 'Example Provider A', '1080p'),
    ];
    final providerB = [
      stream('provider-b', 'Example Provider B', '720p'),
      stream('provider-b', 'Example Provider B', '1080p'),
    ];
    final other = [stream('other', 'Other', '480p')];

    final result = mergeWebProviderOutcomes([
      (streams: providerA, failure: null),
      (streams: providerB, failure: null),
      (streams: other, failure: null),
    ]);

    expect(result.streams.map((item) => item.providerId), [
      'provider-a',
      'provider-b',
      'other',
      'provider-a',
      'provider-b',
      'provider-a',
    ]);
    expect(
      result.streams
          .where((item) => item.providerId == 'provider-a')
          .map((item) => item.quality),
      ['2160p', '1080p', '720p'],
    );
    final reversed = mergeWebProviderOutcomes([
      (streams: other, failure: null),
      (streams: providerB.reversed.toList(), failure: null),
      (streams: providerA.reversed.toList(), failure: null),
    ]);
    expect(
      reversed.streams.map((item) => item.uri),
      result.streams.map((item) => item.uri),
    );
  });

  test(
    'empty results and runtime failures have distinct typed states',
    () async {
      const episode = EpisodeReference(
        anilistMediaId: 2,
        title: 'Classification fixture',
        episode: 1,
      );
      final result = await aggregateWebStreamingProviders([
        _FakeProvider('empty', 'Empty', () async => const []),
        _FakeProvider(
          'failed',
          'Failed',
          () => throw StateError(
            'NO_MATCH: upstream failed [stage=search; reason=network]',
          ),
        ),
      ], episode);

      expect(result.failures, hasLength(2));
      expect(
        result.failures
            .singleWhere((item) => item.providerId == 'empty')
            .status,
        WebProviderFailureStatus.noMatch,
      );
      expect(
        result.failures
            .singleWhere((item) => item.providerId == 'failed')
            .status,
        WebProviderFailureStatus.failed,
      );
    },
  );

  test('empty source responses are neutral no-matches', () async {
    var noMatch = false;
    final progress = await aggregateWebStreamingProvidersIncrementally(
      [
        _FakeProvider(
          'empty-sources',
          'Empty Sources',
          () => throw StateError(
            'NO_STREAM: no server sources '
            '[stage=server_lookup; reason=empty_sources]',
          ),
        ),
      ],
      const EpisodeReference(
        anilistMediaId: 2,
        title: 'Classification fixture',
        episode: 1,
      ),
      onFailure: (_, _, value) => noMatch = value,
    ).last;

    expect(noMatch, isTrue);
    expect(
      progress.aggregation.failures.single.status,
      WebProviderFailureStatus.noMatch,
    );
    expect(progress.aggregation.failures.single.reason, 'empty_sources');
  });

  test('stream extraction empties remain actionable failures', () async {
    var noMatch = true;
    final progress = await aggregateWebStreamingProvidersIncrementally(
      [
        _FakeProvider(
          'broken-extraction',
          'Broken Extraction',
          () => throw StateError(
            'NO_STREAM: selected episode produced no playable stream '
            '[stage=stream_extraction; reason=empty_sources]',
          ),
        ),
      ],
      const EpisodeReference(
        anilistMediaId: 2,
        title: 'Classification fixture',
        episode: 1,
      ),
      onFailure: (_, _, value) => noMatch = value,
    ).last;

    expect(noMatch, isFalse);
    expect(
      progress.aggregation.failures.single.status,
      WebProviderFailureStatus.failed,
    );
    expect(progress.aggregation.failures.single.stage, 'stream_extraction');
    expect(progress.aggregation.failures.single.reason, 'empty_sources');
  });

  test(
    'episode mismatches are a no-match and never record provider success',
    () async {
      var successCalls = 0;
      var noMatchCalls = 0;
      final progress = await aggregateWebStreamingProvidersIncrementally(
        [
          _FakeProvider(
            'wrong-episode',
            'Wrong Episode',
            () async => [
              WebStreamResult(
                providerId: 'wrong-episode',
                providerName: 'Wrong Episode',
                title: '1080p',
                uri: Uri.parse('https://cdn.example.com/wrong.m3u8'),
                matchedEpisodeNumber: 3,
              ),
            ],
          ),
        ],
        const EpisodeReference(
          anilistMediaId: 2,
          title: 'Classification fixture',
          episode: 2,
        ),
        onSuccess: (_, _) => successCalls++,
        onFailure: (_, _, noMatch) {
          if (noMatch) noMatchCalls++;
        },
      ).last;

      expect(successCalls, 0);
      expect(noMatchCalls, 1);
      expect(progress.aggregation.streams, isEmpty);
      expect(progress.aggregation.failures, hasLength(1));
      expect(
        progress.aggregation.failures.single,
        isA<WebProviderFailure>()
            .having(
              (failure) => failure.status,
              'status',
              WebProviderFailureStatus.noMatch,
            )
            .having((failure) => failure.stage, 'stage', 'episode_lookup')
            .having(
              (failure) => failure.reason,
              'reason',
              'episode_identity_mismatch',
            ),
      );
    },
  );

  test(
    'success bookkeeping receives only episode-compatible streams',
    () async {
      List<WebStreamResult>? recorded;
      final progress = await aggregateWebStreamingProvidersIncrementally(
        [
          _FakeProvider(
            'mixed',
            'Mixed',
            () async => [
              WebStreamResult(
                providerId: 'mixed',
                providerName: 'Mixed',
                title: 'Wrong 1080p',
                uri: Uri.parse('https://cdn.example.com/wrong.m3u8'),
                matchedEpisodeNumber: 3,
              ),
              WebStreamResult(
                providerId: 'mixed',
                providerName: 'Mixed',
                title: 'Right 1080p',
                uri: Uri.parse('https://cdn.example.com/right.m3u8'),
                matchedEpisodeNumber: 2,
              ),
            ],
          ),
        ],
        const EpisodeReference(
          anilistMediaId: 2,
          title: 'Classification fixture',
          episode: 2,
        ),
        onSuccess: (_, streams) => recorded = streams,
      ).last;

      expect(recorded, hasLength(1));
      expect(recorded!.single.matchedEpisodeNumber, 2);
      expect(progress.aggregation.streams, hasLength(1));
      expect(progress.aggregation.streams.single.matchedEpisodeNumber, 2);
      expect(progress.aggregation.failures, isEmpty);
    },
  );

  test('explicit episode match wins over a misleading server label', () async {
    final progress = await aggregateWebStreamingProvidersIncrementally(
      [
        _FakeProvider(
          'server-number',
          'Server Number',
          () async => [
            WebStreamResult(
              providerId: 'server-number',
              providerName: 'Server Number',
              title: 'Server - 1',
              uri: Uri.parse('https://cdn.example.com/episode-18.m3u8'),
              matchedEpisodeNumber: 18,
            ),
          ],
        ),
      ],
      const EpisodeReference(
        anilistMediaId: 18,
        title: 'Classification fixture',
        episode: 18,
      ),
    ).last;

    expect(progress.aggregation.streams, hasLength(1));
    expect(progress.aggregation.failures, isEmpty);
  });

  test('title and season metadata do not hide a wrong episode label', () async {
    final progress = await aggregateWebStreamingProvidersIncrementally(
      [
        _FakeProvider(
          'title-only',
          'Title Only',
          () async => [
            WebStreamResult(
              providerId: 'title-only',
              providerName: 'Title Only',
              title: 'Server - 1',
              uri: Uri.parse('https://cdn.example.com/unknown.m3u8'),
              matchedSeriesTitle: 'Classification fixture',
              matchedSeasonNumber: 1,
            ),
          ],
        ),
      ],
      const EpisodeReference(
        anilistMediaId: 18,
        title: 'Classification fixture Season 1',
        alternativeTitles: ['Classification fixture'],
        episode: 18,
      ),
    ).last;

    expect(progress.aggregation.streams, isEmpty);
    expect(progress.aggregation.failures, hasLength(1));
  });

  test('duplicate metadata and ordering are independent of arrival order', () {
    final duplicateUri = Uri.parse('https://cdn.example.com/video.m3u8');
    final sparse = WebStreamResult(
      providerId: 'a-provider',
      providerName: 'A Provider',
      title: 'Auto',
      uri: duplicateUri,
    );
    final richer = WebStreamResult(
      providerId: 'a-provider',
      providerName: 'A Provider',
      title: '1080p',
      uri: duplicateUri,
      quality: '1080p',
      headers: const {'Referer': 'https://provider.example/'},
    );
    final other = WebStreamResult(
      providerId: 'b-provider',
      providerName: 'B Provider',
      title: '720p',
      uri: Uri.parse('https://cdn.example.com/other.m3u8'),
    );

    final forward = mergeWebProviderOutcomes([
      (streams: [sparse, other], failure: null),
      (streams: [richer], failure: null),
    ]);
    final reversed = mergeWebProviderOutcomes([
      (streams: [richer], failure: null),
      (streams: [other, sparse], failure: null),
    ]);

    expect(forward.streams.map((stream) => stream.providerId), [
      'a-provider',
      'b-provider',
      'a-provider',
    ]);
    expect(
      reversed.streams.map((stream) => stream.providerId),
      forward.streams.map((stream) => stream.providerId),
    );
    expect(forward.streams.first.headers, isNotEmpty);
  });

  test(
    'same provider URI keeps header-specific Sub and Dub sources separate',
    () {
      final uri = Uri.parse('https://cdn.example.com/multi-audio.m3u8');
      final sub = WebStreamResult(
        providerId: 'provider',
        providerName: 'Provider',
        title: '1080p',
        uri: uri,
        audioCapability: WebStreamAudioCapability.sub,
      );
      final dub = WebStreamResult(
        providerId: 'provider',
        providerName: 'Provider',
        title: '1080p',
        uri: uri,
        headers: const {'Referer': 'https://provider.example/'},
        audioCapability: WebStreamAudioCapability.dub,
      );

      final forward = mergeWebProviderOutcomes([
        (streams: [sub], failure: null),
        (streams: [dub], failure: null),
      ]);
      final reversed = mergeWebProviderOutcomes([
        (streams: [dub], failure: null),
        (streams: [sub], failure: null),
      ]);

      for (final result in [forward, reversed]) {
        expect(result.streams, hasLength(2));
        expect(
          result.streams
              .map((stream) => stream.effectiveAudioCapability)
              .toSet(),
          {WebStreamAudioCapability.sub, WebStreamAudioCapability.dub},
        );
        expect(
          result.streams.where((stream) => stream.headers.isNotEmpty),
          hasLength(1),
        );
      }
    },
  );

  test('playback variant keys are stable, opaque, and header-aware', () {
    final uri = Uri.parse('https://cdn.example.com/master.m3u8?token=secret');
    WebStreamResult stream(Map<String, String> headers) => WebStreamResult(
      providerId: 'Provider',
      providerName: 'Provider',
      title: '1080p',
      uri: uri,
      headers: headers,
      audioCapability: WebStreamAudioCapability.sub,
    );

    final first = webStreamPlaybackVariantKey(
      stream(const {'Referer': 'https://example.com/', 'X-Key': 'sensitive'}),
    );
    final reordered = webStreamPlaybackVariantKey(
      stream(const {'x-key': 'sensitive', 'referer': 'https://example.com/'}),
    );
    final changed = webStreamPlaybackVariantKey(
      stream(const {'Referer': 'https://other.example/'}),
    );

    expect(first, reordered);
    expect(first, isNot(changed));
    expect(first, isNot(contains('secret')));
    expect(first, isNot(contains('sensitive')));
    expect(first, hasLength(64));
  });

  test('explicit dual-audio duplicates merge and union language metadata', () {
    final uri = Uri.parse('https://cdn.example.com/multi-audio.m3u8');
    final first = WebStreamResult(
      providerId: 'provider',
      providerName: 'Provider',
      title: 'Auto',
      uri: uri,
      audioCapability: WebStreamAudioCapability.subAndDub,
      audioLanguages: const ['jpn'],
    );
    final second = WebStreamResult(
      providerId: 'provider',
      providerName: 'Provider',
      title: '1080p',
      uri: uri,
      quality: '1080p',
      audioCapability: WebStreamAudioCapability.subAndDub,
      audioLanguages: const ['eng'],
    );

    final result = mergeWebProviderOutcomes([
      (streams: [first], failure: null),
      (streams: [second], failure: null),
    ]);

    expect(result.streams, hasLength(1));
    expect(result.streams.single.audioLanguages, containsAll(['jpn', 'eng']));
    expect(result.streams.single.quality, '1080p');
  });

  test('emits a working provider before a slower provider completes', () async {
    final slow = Completer<List<WebStreamResult>>();
    final progress = aggregateWebStreamingProvidersIncrementally([
      _FakeProvider('slow', 'Slow', () => slow.future),
      _FakeProvider(
        'fast',
        'Fast',
        () async => [
          WebStreamResult(
            providerId: 'fast',
            providerName: 'Fast',
            title: '1080p',
            uri: Uri.parse('https://cdn.example.com/fast.m3u8'),
          ),
        ],
      ),
    ], const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1));
    final iterator = StreamIterator(progress);

    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current.completedProviders, 0);
    expect(
      iterator.current.pendingProviderNames,
      containsAll(['Slow', 'Fast']),
    );
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current.aggregation.streams.single.providerName, 'Fast');
    expect(iterator.current.pendingProviderNames, ['Slow']);

    slow.complete(const []);
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current.isComplete, isTrue);
    await iterator.cancel();
  });

  test(
    'foreground budget completes without cancelling background providers',
    () async {
      final slow = Completer<List<WebStreamResult>>();
      final progress = aggregateWebStreamingProvidersIncrementally(
        [
          _FakeProvider(
            'fast',
            'Fast',
            () async => [
              WebStreamResult(
                providerId: 'fast',
                providerName: 'Fast',
                title: '1080p',
                uri: Uri.parse('https://cdn.example.com/fast.m3u8'),
              ),
            ],
          ),
          _FakeProvider('slow', 'Slow', () => slow.future),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(seconds: 1),
        interactiveBudget: const Duration(milliseconds: 20),
      );
      final iterator = StreamIterator(progress);

      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.isForegroundComplete, isFalse);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.aggregation.streams.single.providerId, 'fast');
      expect(iterator.current.isForegroundComplete, isFalse);
      final firstResult = iterator.current.aggregation;
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.isComplete, isFalse);
      expect(iterator.current.isForegroundComplete, isTrue);
      expect(iterator.current.pendingProviderNames, ['Slow']);
      expect(iterator.current.aggregation, same(firstResult));

      slow.complete(const []);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.isComplete, isTrue);
      expect(iterator.current.isForegroundComplete, isTrue);
      expect(iterator.current.aggregation.streams, same(firstResult.streams));
      expect(firstResult.failures, isEmpty);
      await iterator.cancel();
    },
  );

  test('times out a stalled provider without losing a valid result', () async {
    final result = await aggregateWebStreamingProviders(
      [
        _FakeProvider(
          'stalled',
          'Stalled',
          () => Completer<List<WebStreamResult>>().future,
        ),
        _FakeProvider(
          'working',
          'Working',
          () async => [
            WebStreamResult(
              providerId: 'working',
              providerName: 'Working',
              title: '720p',
              uri: Uri.parse('https://cdn.example.com/working.m3u8'),
            ),
          ],
        ),
      ],
      const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
      deadline: const Duration(milliseconds: 10),
      cleanupBudget: const Duration(milliseconds: 10),
    );

    expect(result.streams.single.providerName, 'Working');
    expect(result.failures.single.providerName, 'Stalled');
    expect(result.failures.single.message, contains('Timed out'));
  });

  test(
    'a provider deadline cancels only that provider and starts queued work',
    () async {
      final stalledStarted = Completer<void>();
      final stalledCancelled = Completer<void>();
      var workingStarted = false;

      final result = await aggregateWebStreamingProviders(
        [
          _CancellableProvider(
            'stalled',
            'Stalled',
            onStarted: stalledStarted.complete,
            onCancelled: stalledCancelled.complete,
          ),
          _FakeProvider('working', 'Working', () async {
            workingStarted = true;
            return [
              WebStreamResult(
                providerId: 'working',
                providerName: 'Working',
                title: '1080p',
                uri: Uri.parse('https://cdn.example.com/working.m3u8'),
              ),
            ];
          }),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(milliseconds: 10),
        maxConcurrentProviders: 1,
      );

      await stalledStarted.future.timeout(const Duration(seconds: 1));
      await stalledCancelled.future.timeout(const Duration(seconds: 1));
      expect(workingStarted, isTrue);
      expect(result.streams.single.providerId, 'working');
      expect(result.failures.single.providerId, 'stalled');
    },
  );

  test(
    'global background budget overrides a selected provider deadline',
    () async {
      final cancelled = Completer<void>();
      final provider = _CancellableProvider(
        'selected',
        'Selected',
        onStarted: () {},
        onCancelled: cancelled.complete,
      );

      final result = await aggregateWebStreamingProviders(
        [provider],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(milliseconds: 5),
        providerDeadlineSelector: (candidate) => identical(candidate, provider)
            ? const Duration(minutes: 1)
            : const Duration(milliseconds: 5),
        backgroundBudget: const Duration(milliseconds: 20),
      );

      await cancelled.future.timeout(const Duration(seconds: 1));
      expect(result.streams, isEmpty);
      expect(result.failures.single.reason, 'session_deadline');
      expect(result.failures.single.stage, 'scheduler');
    },
  );

  test('slow failure bookkeeping does not occupy a provider worker', () async {
    final bookkeepingRelease = Completer<void>();
    final workingStarted = Completer<void>();
    final resultFuture = aggregateWebStreamingProvidersIncrementally(
      [
        _FakeProvider(
          'failed',
          'Failed',
          () => throw StateError('provider failed'),
        ),
        _FakeProvider('working', 'Working', () async {
          workingStarted.complete();
          return [
            WebStreamResult(
              providerId: 'working',
              providerName: 'Working',
              title: '720p',
              uri: Uri.parse('https://cdn.example.com/working.m3u8'),
            ),
          ];
        }),
      ],
      const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
      maxConcurrentProviders: 1,
      onFailure: (_, _, _) => bookkeepingRelease.future,
    ).last;

    try {
      await workingStarted.future.timeout(const Duration(seconds: 1));
    } finally {
      if (!bookkeepingRelease.isCompleted) bookkeepingRelease.complete();
    }
    final result = await resultFuture;
    expect(result.aggregation.streams.single.providerId, 'working');
  });

  test('never runs more providers than the configured worker limit', () async {
    var active = 0;
    var maximumActive = 0;
    final providers = [
      for (var index = 0; index < 7; index++)
        _FakeProvider('provider-$index', 'Provider $index', () async {
          active++;
          if (active > maximumActive) maximumActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          active--;
          return const [];
        }),
    ];

    await aggregateWebStreamingProviders(
      providers,
      const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
      maxConcurrentProviders: 2,
    );

    expect(maximumActive, 2);
  });

  test('listener cancellation waits for active provider cleanup', () async {
    final started = Completer<void>();
    final cancellationObserved = Completer<void>();
    final cleanupRelease = Completer<void>();
    final settled = Completer<void>();
    final progress = aggregateWebStreamingProvidersIncrementally(
      [
        _DelayedCleanupProvider(
          'cleanup',
          'Cleanup',
          cleanupRelease.future,
          onStarted: started.complete,
          onCancelled: cancellationObserved.complete,
          onSettled: settled.complete,
        ),
      ],
      const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
      deadline: const Duration(minutes: 1),
    );
    final subscription = progress.listen((_) {});

    await started.future.timeout(const Duration(seconds: 1));
    var cancellationCompleted = false;
    final cancellation = subscription.cancel().whenComplete(
      () => cancellationCompleted = true,
    );
    await cancellationObserved.future.timeout(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(cancellationCompleted, isFalse);
    expect(settled.isCompleted, isFalse);

    cleanupRelease.complete();
    await cancellation.timeout(const Duration(seconds: 1));
    expect(settled.isCompleted, isTrue);
  });

  test(
    'broken provider cleanup cannot deadlock cancellation forever',
    () async {
      final started = Completer<void>();
      final progress = aggregateWebStreamingProvidersIncrementally(
        [
          _FakeProvider('never-settles', 'Never settles', () {
            started.complete();
            return Completer<List<WebStreamResult>>().future;
          }),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(minutes: 1),
        cleanupBudget: const Duration(milliseconds: 20),
      );
      final subscription = progress.listen((_) {});

      await started.future.timeout(const Duration(seconds: 1));
      await subscription.cancel().timeout(const Duration(seconds: 1));
    },
  );

  test('provider timeout does not reuse its slot before cleanup', () async {
    final cancellationObserved = Completer<void>();
    final cleanupRelease = Completer<void>();
    var queuedStarted = false;
    final resultFuture = aggregateWebStreamingProviders(
      [
        _DelayedCleanupProvider(
          'slow-cleanup',
          'Slow cleanup',
          cleanupRelease.future,
          onStarted: () {},
          onCancelled: cancellationObserved.complete,
          onSettled: () {},
        ),
        _FakeProvider('queued', 'Queued', () async {
          queuedStarted = true;
          return const [];
        }),
      ],
      const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
      deadline: const Duration(milliseconds: 10),
      maxConcurrentProviders: 1,
    );

    await cancellationObserved.future.timeout(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(queuedStarted, isFalse);

    cleanupRelease.complete();
    final result = await resultFuture.timeout(const Duration(seconds: 1));
    expect(queuedStarted, isTrue);
    expect(result.failures.first.providerId, 'slow-cleanup');
    expect(result.failures.first.message, contains('Timed out'));
    expect(result.failures.first.stage, 'runtime');
    expect(result.failures.first.reason, 'timeout');
  });

  test(
    'background deadline reports promptly but closes after cleanup',
    () async {
      final cancellationObserved = Completer<void>();
      final cleanupRelease = Completer<void>();
      final terminalProgress = Completer<WebStreamSearchProgress>();
      final streamDone = Completer<void>();
      final progress = aggregateWebStreamingProvidersIncrementally(
        [
          _DelayedCleanupProvider(
            'background-cleanup',
            'Background cleanup',
            cleanupRelease.future,
            onStarted: () {},
            onCancelled: cancellationObserved.complete,
            onSettled: () {},
          ),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(minutes: 1),
        backgroundBudget: const Duration(milliseconds: 10),
      );
      progress.listen((event) {
        if (event.isComplete && !terminalProgress.isCompleted) {
          terminalProgress.complete(event);
        }
      }, onDone: streamDone.complete);

      await cancellationObserved.future.timeout(const Duration(seconds: 1));
      final terminal = await terminalProgress.future.timeout(
        const Duration(seconds: 1),
      );
      expect(terminal.aggregation.failures.single.reason, 'session_deadline');
      expect(streamDone.isCompleted, isFalse);

      cleanupRelease.complete();
      await streamDone.future.timeout(const Duration(seconds: 1));
    },
  );

  test(
    'cancelling discovery stops active work and never starts queued jobs',
    () async {
      final activeStarted = Completer<void>();
      final activeCancelled = Completer<void>();
      var queuedStarts = 0;
      var recordedFailures = 0;
      final progress = aggregateWebStreamingProvidersIncrementally(
        [
          _CancellableProvider(
            'active',
            'Active',
            onStarted: activeStarted.complete,
            onCancelled: activeCancelled.complete,
          ),
          _FakeProvider('queued-1', 'Queued 1', () async {
            queuedStarts++;
            return const [];
          }),
          _FakeProvider('queued-2', 'Queued 2', () async {
            queuedStarts++;
            return const [];
          }),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(minutes: 1),
        maxConcurrentProviders: 1,
        onFailure: (_, _, _) => recordedFailures++,
      );
      final subscription = progress.listen((_) {});

      await activeStarted.future.timeout(const Duration(seconds: 1));
      await subscription.cancel().timeout(const Duration(seconds: 1));
      await activeCancelled.future.timeout(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(queuedStarts, 0);
      expect(
        recordedFailures,
        0,
        reason: 'cancellation is not a provider failure',
      );
    },
  );

  test(
    'background deadline cancels active work and leaves retryable states',
    () async {
      final activeStarted = Completer<void>();
      final activeCancelled = Completer<void>();
      var queuedStarts = 0;
      var recordedFailures = 0;
      final recordedOutcomes = <String, WebProviderExecutionOutcome>{};

      final finalProgress = await aggregateWebStreamingProvidersIncrementally(
        [
          _CancellableProvider(
            'active',
            'Active',
            onStarted: activeStarted.complete,
            onCancelled: activeCancelled.complete,
          ),
          _FakeProvider('queued', 'Queued', () async {
            queuedStarts++;
            return const [];
          }),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        deadline: const Duration(minutes: 1),
        backgroundBudget: const Duration(milliseconds: 20),
        maxConcurrentProviders: 1,
        onFailure: (_, _, _) => recordedFailures++,
        onOutcome: (provider, outcome) {
          recordedOutcomes[provider.id] = outcome;
        },
      ).last;

      await activeStarted.future.timeout(const Duration(seconds: 1));
      await activeCancelled.future.timeout(const Duration(seconds: 1));
      expect(queuedStarts, 0);
      expect(
        recordedFailures,
        0,
        reason: 'the scheduler deadline is not provider-health failure',
      );
      expect(recordedOutcomes.keys, containsAll(<String>{'active', 'queued'}));
      expect(
        recordedOutcomes.values.map((outcome) => outcome.reason),
        everyElement('session_deadline'),
      );
      expect(
        recordedOutcomes.values.map((outcome) => outcome.stage),
        everyElement('scheduler'),
      );
      expect(recordedOutcomes['active']!.elapsed, greaterThan(Duration.zero));
      expect(recordedOutcomes['queued']!.elapsed, Duration.zero);
      expect(recordedOutcomes['queued']!.queuedFor, greaterThan(Duration.zero));
      expect(finalProgress.isComplete, isTrue);
      expect(finalProgress.isForegroundComplete, isTrue);
      expect(finalProgress.activeProviders, 0);
      expect(finalProgress.queuedProviders, 0);
      expect(finalProgress.pendingProviderNames, isEmpty);
      expect(finalProgress.aggregation.failures, hasLength(2));
      expect(
        finalProgress.aggregation.failures.map((failure) => failure.reason),
        everyElement('session_deadline'),
      );
      expect(
        finalProgress.aggregation.failures.first.message,
        contains('Retry this provider'),
      );
    },
  );

  test(
    'provider outcome timing contains only bounded execution metadata',
    () async {
      WebProviderExecutionOutcome? recorded;
      await aggregateWebStreamingProvidersIncrementally(
        [_FakeProvider('timed', 'Timed', () async => const [])],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        onOutcome: (_, outcome) => recorded = outcome,
      ).last;

      expect(recorded, isNotNull);
      expect(recorded!.status, WebProviderFailureStatus.noMatch.name);
      expect(recorded!.stage, 'complete');
      expect(recorded!.reason, 'empty_result');
      expect(recorded!.resultCount, 0);
      expect(recorded!.queuedFor, isA<Duration>());
      expect(recorded!.elapsed, isA<Duration>());
    },
  );

  test(
    'generic provider failures use failure-only diagnostic labels',
    () async {
      WebProviderExecutionOutcome? recorded;
      await aggregateWebStreamingProvidersIncrementally(
        [
          _FakeProvider(
            'generic-failure',
            'Generic failure',
            () => throw StateError('offline'),
          ),
        ],
        const EpisodeReference(anilistMediaId: 1, title: 'Test', episode: 1),
        onOutcome: (_, outcome) => recorded = outcome,
      ).last;

      expect(recorded, isNotNull);
      expect(recorded!.status, WebProviderFailureStatus.failed.name);
      expect(recorded!.stage, 'runtime');
      expect(recorded!.reason, 'provider_error');
      expect(recorded!.resultCount, 0);
      expect(recorded!.reason, isNot('streams_returned'));
    },
  );

  test('healthy providers are queued ahead of repeatedly failing ones', () {
    final addons = [
      _installedAddon('never-used'),
      _installedAddon('failing'),
      _installedAddon('successful'),
    ];
    final ordered = orderInstalledProvidersByHealth(addons, {
      'failing': const ProviderHealth(
        providerId: 'failing',
        consecutiveFailures: 3,
      ),
      'successful': ProviderHealth(
        providerId: 'successful',
        lastSuccessAt: DateTime.utc(2026, 8, 1),
      ),
    });

    expect(ordered.map((addon) => addon.manifest.id), [
      'successful',
      'never-used',
      'failing',
    ]);
  });

  test('the most recently successful provider is queued first', () {
    final addons = [
      _installedAddon('older-success'),
      _installedAddon('latest-success'),
      _installedAddon('never-used'),
    ];
    final ordered = orderInstalledProvidersByHealth(addons, {
      'older-success': ProviderHealth(
        providerId: 'older-success',
        lastSuccessAt: DateTime.utc(2026, 8, 1),
      ),
      'latest-success': ProviderHealth(
        providerId: 'latest-success',
        lastSuccessAt: DateTime.utc(2026, 8, 31),
      ),
    });

    expect(ordered.map((addon) => addon.manifest.id), [
      'latest-success',
      'older-success',
      'never-used',
    ]);
  });

  test('priority is case-insensitive and keeps last-good after one miss', () {
    final addons = [_installedAddon('unknown'), _installedAddon('Last-Good')];
    final ordered = orderInstalledProvidersByHealth(addons, {
      'last-good': ProviderHealth(
        providerId: 'last-good',
        consecutiveFailures: 1,
        lastSuccessAt: DateTime.utc(2026, 9, 1),
      ),
    });

    expect(ordered.first.manifest.id, 'Last-Good');
  });

  test('reported broken and deprecated providers run after normal peers', () {
    final ordered = orderInstalledProvidersByHealth([
      _installedAddon('broken', reportedBroken: true),
      _installedAddon('deprecated', isDeprecated: true),
      _installedAddon('normal'),
    ], const {});

    expect(ordered.map((addon) => addon.manifest.id), [
      'normal',
      'deprecated',
      'broken',
    ]);
  });

  test('installed provider availability distinguishes advisory and paused', () {
    final broken = installedWebProviderAvailabilityFailure(
      _installedAddon('reported-broken', reportedBroken: true),
      null,
    );
    final paused = installedWebProviderAvailabilityFailure(
      _installedAddon('paused'),
      ProviderHealth(
        providerId: 'paused',
        consecutiveFailures: 3,
        quarantinedUntil: DateTime.now().add(const Duration(minutes: 5)),
      ),
    );

    expect(broken?.status, WebProviderFailureStatus.advisory);
    expect(broken?.reason, 'reported_broken');
    expect(paused?.status, WebProviderFailureStatus.paused);
    expect(paused?.reason, 'health_quarantine');
    expect(paused?.message, contains('still try it in the background'));
    expect(webProviderAvailabilityAllowsBackgroundSearch(paused!), isTrue);
    final brokenAndPaused = installedWebProviderAvailabilityFailure(
      _installedAddon('broken-paused', reportedBroken: true),
      ProviderHealth(
        providerId: 'broken-paused',
        quarantinedUntil: DateTime.now().add(const Duration(minutes: 5)),
      ),
    );
    expect(brokenAndPaused?.status, WebProviderFailureStatus.paused);
    expect(
      webProviderAvailabilityAllowsBackgroundSearch(brokenAndPaused!),
      isTrue,
    );
    expect(
      installedWebProviderAvailabilityFailure(_installedAddon('ready'), null),
      isNull,
    );
  });

  test('only a compatibility test permanently marks runtime API failure', () {
    final discoveryFailure = installedWebProviderAvailabilityFailure(
      _installedAddon('runtime-discovery-provider'),
      const ProviderHealth(
        providerId: 'runtime-discovery-provider',
        consecutiveFailures: 1,
        lastFailureStage: 'search',
        lastFailureReason: 'runtime_api',
      ),
    );
    expect(
      discoveryFailure,
      isNull,
      reason: 'one ordinary runtime failure must not hide a provider',
    );

    final testedFailure = installedWebProviderAvailabilityFailure(
      _installedAddon('runtime-tested-provider'),
      const ProviderHealth(
        providerId: 'runtime-tested-provider',
        consecutiveFailures: 1,
        lastFailureStage: 'search',
        lastFailureReason: 'runtime_api',
        lastTestStage: 'search',
        lastTestReason: 'runtime_api',
      ),
    );
    expect(testedFailure?.status, WebProviderFailureStatus.unavailable);
    expect(testedFailure?.reason, 'runtime_api');
    expect(testedFailure?.message, contains('Incompatible'));
    expect(
      webProviderAvailabilityAllowsBackgroundSearch(testedFailure!),
      isFalse,
    );

    final unsafeFailure = installedWebProviderAvailabilityFailure(
      _installedAddon('unsafe-provider'),
      const ProviderHealth(
        providerId: 'unsafe-provider',
        consecutiveFailures: 1,
        lastFailureStage: 'stream_extraction',
        lastFailureReason: 'unsafe_target',
      ),
    );
    expect(unsafeFailure?.status, WebProviderFailureStatus.unavailable);
    expect(unsafeFailure?.reason, 'unsafe_target');
    expect(unsafeFailure?.message, contains('safety checks'));
  });

  test('real provider failures sort ahead of neutral no-match notices', () {
    const noMatch = WebProviderFailure(
      providerName: 'A no match',
      status: WebProviderFailureStatus.noMatch,
      message: 'No match.',
    );
    const failed = WebProviderFailure(
      providerName: 'Z failed',
      status: WebProviderFailureStatus.failed,
      message: 'Failed.',
    );
    final result = mergeWebProviderOutcomes([
      (streams: const <WebStreamResult>[], failure: noMatch),
      (streams: const <WebStreamResult>[], failure: failed),
    ]);

    expect(result.failures.map((failure) => failure.status), [
      WebProviderFailureStatus.failed,
      WebProviderFailureStatus.noMatch,
    ]);
  });

  test(
    'provider outcome diagnostics are bounded and contain no media data',
    () {
      final provider = SeanimeJavascriptProvider(
        _installedAddon(
          'diagnostic-provider',
          version: '1.2.3',
          repositoryUrl:
              'https://catalog.example/marketplace.json?token=private',
          payloadUrl: 'https://runtime.example/provider.js?token=private',
        ),
      );
      final message = webProviderSearchDiagnosticMessage(
        provider,
        status: 'success',
        count: 7,
        stage: 'complete',
        reason: 'streams_returned',
      );

      expect(message, contains('provider=diagnostic-provider'));
      expect(message, contains('version=1.2.3'));
      expect(message, contains('repositoryHost=catalog.example'));
      expect(message, contains('executableHost=runtime.example'));
      expect(message, contains('stage=complete'));
      expect(message, contains('status=success'));
      expect(message, contains('count=7'));
      expect(message, isNot(contains('token')));
      expect(message, isNot(contains('private')));
      expect(message, isNot(contains('Classification fixture')));
    },
  );

  test('provider search correlation ids are boot-scoped and sequential', () {
    final first = nextWebProviderSearchDiagnosticSessionId();
    final second = nextWebProviderSearchDiagnosticSessionId();
    final pattern = RegExp(r'^provider-search-[0-9a-f]{12}-[0-9]+$');

    expect(first, matches(pattern));
    expect(second, matches(pattern));
    expect(second, isNot(first));
    expect(
      first.substring(0, first.lastIndexOf('-')),
      second.substring(0, second.lastIndexOf('-')),
    );
  });

  test('provider search summaries contain only aggregate safe fields', () {
    final details = webProviderSearchSummaryDiagnosticDetails(
      phase: 'final',
      diagnosticSessionId:
          'https://private.example/episode/7?token=do-not-record',
      installedProviders: 14,
      enabledProviders: 12,
      searchableProviders: 10,
      blockedProviders: 2,
      completedProviders: 12,
      returnedProviders: 3,
      returnedResults: 20,
      failureReasonCounts: const {
        'timeout': 2,
        'https://private.example/episode/7?token=do-not-record': 4,
      },
    );
    final states = (details['state']! as List<Object?>)
        .cast<Map<String, Object>>();
    int countFor(String kind) =>
        states.singleWhere((entry) => entry['kind'] == kind)['count']! as int;
    final reasons = (details['reason']! as List<Object?>)
        .cast<Map<String, Object>>();

    expect(details['session_id'], 'provider-search-unknown');
    expect(details['phase'], 'final');
    expect(countFor('installed_providers'), 14);
    expect(countFor('enabled_providers'), 12);
    expect(countFor('searchable_providers'), 10);
    expect(countFor('blocked_providers'), 2);
    expect(countFor('completed_providers'), 12);
    expect(countFor('returned_providers'), 3);
    expect(countFor('returned_results'), 20);
    expect(
      reasons,
      containsAll(<Map<String, Object>>[
        {'reason_code': 'timeout', 'count': 2},
        {'reason_code': 'other', 'count': 4},
      ]),
    );
    expect(details.toString(), isNot(contains('private.example')));
    expect(details.toString(), isNot(contains('episode/7')));
    expect(details.toString(), isNot(contains('do-not-record')));
    final sanitized = sanitizeDiagnosticContext(details)! as Map;
    expect(sanitized['state'], hasLength(7));
    expect(sanitized['reason'], hasLength(2));
    expect(sanitized, isNot(contains('_redactedFieldCount')));
  });

  test('post-filter diagnostics expose counts and active safe filters', () {
    final details = webProviderVisibilityDiagnosticDetails(
      phase: 'filter_changed',
      diagnosticSessionId: 'provider-search-a1b2c3d4e5f6-42',
      rawProviders: 3,
      rawResults: 20,
      visibleProviders: 2,
      visibleResults: 8,
      audioFilter: 'dub',
      qualityFilter: 'p1080',
      rawUnknownAudioResults: -4,
      rawSubAudioResults: 6,
      rawDubAudioResults: 5,
      rawDualAudioResults: 3,
      strictAudioMatches: 7,
      unknownAudioFallbacks: 100000,
    );
    final states = (details['state']! as List<Object?>)
        .cast<Map<String, Object>>();
    int countFor(String kind) =>
        states.singleWhere((entry) => entry['kind'] == kind)['count']! as int;

    expect(details['session_id'], 'provider-search-a1b2c3d4e5f6-42');
    expect(details['phase'], 'filter_changed');
    expect(details['audio_mode'], 'dub');
    expect(details['quality'], 'p1080');
    expect(countFor('raw_providers'), 3);
    expect(countFor('raw_results'), 20);
    expect(countFor('visible_providers'), 2);
    expect(countFor('visible_results'), 8);
    expect(countFor('raw_audio_unknown_results'), 0);
    expect(countFor('raw_audio_sub_results'), 6);
    expect(countFor('raw_audio_dub_results'), 5);
    expect(countFor('raw_audio_dual_results'), 3);
    expect(countFor('strict_audio_matches'), 7);
    expect(countFor('unknown_audio_fallbacks'), 99999);
    final sanitized = sanitizeDiagnosticContext(details)! as Map;
    expect(sanitized['state'], hasLength(10));
    expect(sanitized['audio_mode'], 'dub');
    expect(sanitized['quality'], 'p1080');
    expect(sanitized, isNot(contains('_redactedFieldCount')));

    final unsafe = webProviderVisibilityDiagnosticDetails(
      phase: 'https://private.example/title',
      diagnosticSessionId: 'private-token',
      rawProviders: 0,
      rawResults: 0,
      visibleProviders: 0,
      visibleResults: 0,
      audioFilter: 'episode-title',
      qualityFilter: 'https://private.example/video.m3u8',
    );
    expect(unsafe['phase'], 'unknown');
    expect(unsafe['session_id'], 'provider-search-unknown');
    expect(unsafe['audio_mode'], 'unknown');
    expect(unsafe['quality'], 'unknown');
    expect(unsafe.toString(), isNot(contains('private.example')));
    expect(unsafe.toString(), isNot(contains('episode-title')));
  });

  test('provider summaries expose bounded scheduler timing and counts', () {
    final details = webProviderSearchSummaryDiagnosticDetails(
      phase: 'progress',
      diagnosticSessionId: 'provider-search-a1b2c3d4e5f6-42',
      installedProviders: 200,
      enabledProviders: 180,
      searchableProviders: 170,
      blockedProviders: 10,
      completedProviders: 20,
      returnedProviders: 2,
      returnedResults: 5,
      elapsedMs: 5000000,
      activeProviders: 3,
      queuedProviders: 147,
      pendingProviders: 150,
    );
    final states = (details['state']! as List<Object?>)
        .cast<Map<String, Object>>();
    int countFor(String kind) =>
        states.singleWhere((entry) => entry['kind'] == kind)['count']! as int;

    expect(details['elapsed_ms'], 3600000);
    expect(countFor('active_providers'), 3);
    expect(countFor('queued_providers'), 147);
    expect(countFor('pending_providers'), 150);
    expect(sanitizeDiagnosticContext(details), isNotNull);
  });

  test(
    'provider outcome diagnostics retain only their safe correlation id',
    () {
      expect(
        webProviderSearchOutcomeDiagnosticDetails(
          'provider-search-a1b2c3d4e5f6-42',
        ),
        {'session_id': 'provider-search-a1b2c3d4e5f6-42'},
      );
      expect(
        webProviderSearchOutcomeDiagnosticDetails(
          'provider-search-a1b2c3d4e5f6-42',
          elapsedMs: 1234,
          queueMs: 567,
        ),
        {
          'session_id': 'provider-search-a1b2c3d4e5f6-42',
          'elapsed_ms': 1234,
          'queue_ms': 567,
        },
      );
      final unsafe = webProviderSearchOutcomeDiagnosticDetails(
        'https://private.example/episode/7?token=do-not-record',
      );
      expect(unsafe, {'session_id': 'provider-search-unknown'});
      expect(unsafe.toString(), isNot(contains('private.example')));
      expect(unsafe.toString(), isNot(contains('do-not-record')));

      for (final phase in const ['retry_final', 'canceled', 'error']) {
        expect(
          webProviderSearchSummaryDiagnosticDetails(
            phase: phase,
            diagnosticSessionId: 'provider-search-a1b2c3d4e5f6-42',
            installedProviders: 14,
            enabledProviders: 12,
            searchableProviders: 10,
            blockedProviders: 2,
            completedProviders: 4,
            returnedProviders: 1,
            returnedResults: 3,
          )['phase'],
          phase,
        );
      }
    },
  );

  test('resolver and player share one episode discovery session', () async {
    final release = Completer<void>();
    final aggregator = _CountingSharedAggregator(release.future);
    const episode = EpisodeReference(
      anilistMediaId: 77,
      title: 'Shared Search',
      episode: 4,
    );
    final resolver = StreamIterator(
      aggregator.watchSearchIncrementally(episode),
    );
    expect(await resolver.moveNext(), isTrue);
    expect(aggregator.searchCalls, 1);

    final player = StreamIterator(aggregator.watchSearchIncrementally(episode));
    expect(await player.moveNext(), isTrue);
    expect(aggregator.searchCalls, 1);
    expect(player.current.pendingProviderNames, ['Shared provider']);

    release.complete();
    expect(await resolver.moveNext(), isTrue);
    expect(await player.moveNext(), isTrue);
    expect(resolver.current.isComplete, isTrue);
    expect(player.current.isComplete, isTrue);
    await resolver.cancel();
    await player.cancel();
  });

  test(
    'retry initialization failure preserves the replayable base snapshot',
    () async {
      final working = WebStreamResult(
        providerId: 'working',
        providerName: 'Working',
        title: 'Working 1080p',
        uri: Uri.parse('https://working.example/stream.m3u8'),
      );
      final aggregator = _RetryInitializationFailureAggregator(working);
      const episode = EpisodeReference(
        anilistMediaId: 76,
        title: 'Retry snapshot fixture',
        episode: 1,
      );

      final initial = await aggregator
          .watchSearchIncrementally(episode)
          .toList();
      expect(initial.last.aggregation.streams.single, working);

      final retryEvents = <WebStreamSearchProgress>[];
      final retryDone = Completer<void>();
      aggregator
          .retryProvidersIncrementally(episode, const {'failed'})
          .listen(
            retryEvents.add,
            onError: (_, _) {},
            onDone: retryDone.complete,
          );
      await retryDone.future.timeout(const Duration(seconds: 1));

      expect(retryEvents, isNotEmpty);
      expect(retryEvents.first.aggregation.streams.single, working);
      final reattached = await aggregator
          .watchSearchIncrementally(episode)
          .first;
      expect(reattached.aggregation.streams.single, working);
      expect(reattached.aggregation.failures.single.providerId, 'failed');
    },
  );

  test(
    'same catalog episode shares discovery despite metadata differences',
    () async {
      final release = Completer<void>();
      final aggregator = _CountingSharedAggregator(release.future);
      const resolverEpisode = EpisodeReference(
        anilistMediaId: 77,
        malMediaId: 770,
        title: 'English title',
        year: 2025,
        episode: 4,
      );
      const playerEpisode = EpisodeReference(
        anilistMediaId: 77,
        malMediaId: 771,
        title: 'Romaji title',
        year: 2026,
        episode: 4,
      );
      final resolver = StreamIterator(
        aggregator.watchSearchIncrementally(resolverEpisode),
      );
      expect(await resolver.moveNext(), isTrue);

      final player = StreamIterator(
        aggregator.watchSearchIncrementally(playerEpisode),
      );
      expect(await player.moveNext(), isTrue);
      expect(aggregator.searchCalls, 1);

      release.complete();
      expect(await resolver.moveNext(), isTrue);
      expect(await player.moveNext(), isTrue);
      await resolver.cancel();
      await player.cancel();
    },
  );

  test(
    'shared discovery survives route handoff then cancels when abandoned',
    () async {
      final cancelled = Completer<void>();
      final source = StreamController<WebStreamSearchProgress>(
        onCancel: () {
          if (!cancelled.isCompleted) cancelled.complete();
        },
      );
      addTearDown(source.close);
      final aggregator = _CancellableSharedAggregator(source.stream);
      const episode = EpisodeReference(
        anilistMediaId: 78,
        title: 'Graceful Handoff',
        episode: 2,
      );
      final resolver = StreamIterator(
        aggregator.watchSearchIncrementally(episode),
      );
      final firstProgress = resolver.moveNext();
      source.add(
        const WebStreamSearchProgress(
          totalProviders: 1,
          pendingProviderNames: ['Slow provider'],
        ),
      );
      expect(await firstProgress, isTrue);
      await resolver.cancel();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final player = StreamIterator(
        aggregator.watchSearchIncrementally(episode),
      );
      expect(await player.moveNext(), isTrue);
      expect(aggregator.searchCalls, 1);
      expect(cancelled.isCompleted, isFalse);

      await player.cancel();
      await cancelled.future.timeout(const Duration(seconds: 1));
    },
  );

  test(
    'a new episode cancels stale discovery before its provider wave',
    () async {
      final aggregator = _SupersedingSharedAggregator();
      final first = StreamIterator(
        aggregator.watchSearchIncrementally(
          const EpisodeReference(
            anilistMediaId: 90,
            title: 'Series',
            episode: 1,
          ),
        ),
      );
      expect(await first.moveNext(), isTrue);

      final second = StreamIterator(
        aggregator.watchSearchIncrementally(
          const EpisodeReference(
            anilistMediaId: 90,
            title: 'Series',
            episode: 2,
          ),
        ),
      );
      expect(await second.moveNext(), isTrue);
      expect(aggregator.searchCalls, 2);
      expect(aggregator.maximumActiveSearches, 1);

      await first.cancel();
      await second.cancel();
    },
  );

  test(
    'replacement episode waits for stale provider runtime cleanup',
    () async {
      final aggregator = _CleanupAwareSupersedingAggregator();
      final first = StreamIterator(
        aggregator.watchSearchIncrementally(
          const EpisodeReference(
            anilistMediaId: 91,
            title: 'Series',
            episode: 1,
          ),
        ),
      );
      expect(await first.moveNext(), isTrue);
      await aggregator.firstStarted.future.timeout(const Duration(seconds: 1));

      final second = StreamIterator(
        aggregator.watchSearchIncrementally(
          const EpisodeReference(
            anilistMediaId: 91,
            title: 'Series',
            episode: 2,
          ),
        ),
      );
      final secondProgress = second.moveNext();
      await aggregator.firstCancelled.future.timeout(
        const Duration(seconds: 1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(aggregator.secondStarted, isFalse);

      aggregator.cleanupRelease.complete();
      expect(await secondProgress.timeout(const Duration(seconds: 1)), isTrue);
      expect(aggregator.secondStarted, isTrue);

      await first.cancel();
      await second.cancel();
    },
  );
}

class _CountingSharedAggregator extends WebStreamAggregator {
  _CountingSharedAggregator(this.release)
    : super(AddonStore(TetoTvDatabase.instance));

  final Future<void> release;
  int searchCalls = 0;

  @override
  Stream<WebStreamSearchProgress> searchIncrementally(
    EpisodeReference episode,
  ) async* {
    searchCalls++;
    yield const WebStreamSearchProgress(
      totalProviders: 1,
      pendingProviderNames: ['Shared provider'],
    );
    await release;
    yield const WebStreamSearchProgress(
      completedProviders: 1,
      totalProviders: 1,
    );
  }
}

class _RetryInitializationFailureAggregator extends WebStreamAggregator {
  _RetryInitializationFailureAggregator(this.working)
    : super(_ThrowingRetryAddonStore());

  final WebStreamResult working;

  @override
  Stream<WebStreamSearchProgress> searchIncrementally(
    EpisodeReference episode,
  ) async* {
    yield WebStreamSearchProgress(
      aggregation: WebStreamAggregation(
        streams: [working],
        failures: const [
          WebProviderFailure(
            providerId: 'failed',
            providerName: 'Failed',
            status: WebProviderFailureStatus.failed,
            message: 'Provider failed.',
            reason: 'provider_error',
          ),
        ],
      ),
      completedProviders: 2,
      totalProviders: 2,
      foregroundComplete: true,
      diagnosticSessionId: 'provider-search-a1b2c3d4e5f6-1',
    );
  }
}

class _ThrowingRetryAddonStore extends AddonStore {
  _ThrowingRetryAddonStore() : super(TetoTvDatabase.instance);

  @override
  Future<Map<String, ProviderHealth>> providerHealth() =>
      Future.error(StateError('retry setup failed'));
}

class _CancellableSharedAggregator extends WebStreamAggregator {
  _CancellableSharedAggregator(this.source)
    : super(
        AddonStore(TetoTvDatabase.instance),
        sharedSessionGrace: const Duration(milliseconds: 50),
      );

  final Stream<WebStreamSearchProgress> source;
  int searchCalls = 0;

  @override
  Stream<WebStreamSearchProgress> searchIncrementally(
    EpisodeReference episode,
  ) {
    searchCalls++;
    return source;
  }
}

class _SupersedingSharedAggregator extends WebStreamAggregator {
  _SupersedingSharedAggregator()
    : super(
        AddonStore(TetoTvDatabase.instance),
        sharedSessionGrace: const Duration(seconds: 1),
      );

  int searchCalls = 0;
  int activeSearches = 0;
  int maximumActiveSearches = 0;

  @override
  Stream<WebStreamSearchProgress> searchIncrementally(
    EpisodeReference episode,
  ) async* {
    searchCalls++;
    activeSearches++;
    if (activeSearches > maximumActiveSearches) {
      maximumActiveSearches = activeSearches;
    }
    try {
      yield const WebStreamSearchProgress(
        totalProviders: 1,
        pendingProviderNames: ['Provider'],
      );
      await Completer<void>().future;
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      activeSearches--;
    }
  }
}

class _CleanupAwareSupersedingAggregator extends WebStreamAggregator {
  _CleanupAwareSupersedingAggregator()
    : super(
        AddonStore(TetoTvDatabase.instance),
        sharedSessionGrace: const Duration(seconds: 1),
      );

  final firstStarted = Completer<void>();
  final firstCancelled = Completer<void>();
  final cleanupRelease = Completer<void>();
  bool secondStarted = false;

  @override
  Stream<WebStreamSearchProgress> searchIncrementally(
    EpisodeReference episode,
  ) {
    if (episode.episode == 1) {
      return aggregateWebStreamingProvidersIncrementally(
        [
          _DelayedCleanupProvider(
            'first',
            'First',
            cleanupRelease.future,
            onStarted: firstStarted.complete,
            onCancelled: firstCancelled.complete,
            onSettled: () {},
          ),
        ],
        episode,
        deadline: const Duration(minutes: 1),
      );
    }
    return aggregateWebStreamingProvidersIncrementally([
      _FakeProvider('second', 'Second', () async {
        secondStarted = true;
        return const [];
      }),
    ], episode);
  }
}

InstalledStreamingAddon _installedAddon(
  String id, {
  bool reportedBroken = false,
  bool isDeprecated = false,
  String? version,
  String repositoryUrl = 'https://example.com/marketplace.json',
  String? payloadUrl,
}) {
  final manifest = MarketplaceAddon.tryParse({
    'id': id,
    'name': id,
    'manifestURI': 'https://example.com/$id/manifest.json',
    'payloadURI': payloadUrl ?? 'https://example.com/$id/provider.js',
    'type': 'onlinestream-provider',
    'language': 'javascript',
    if (reportedBroken) 'brokenTag': true,
    if (isDeprecated) 'deprecatedTag': true,
    'version': version ?? '',
  }, repositoryUrl: repositoryUrl)!;
  return InstalledStreamingAddon(
    manifest: manifest,
    payload: 'class Provider {}',
    enabled: true,
    installedAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

class _FakeProvider implements WebStreamingProvider {
  const _FakeProvider(this.id, this.name, this.callback);

  @override
  final String id;
  @override
  final String name;
  final Future<List<WebStreamResult>> Function() callback;

  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) => callback();
}

class _CancellableProvider implements WebStreamingProvider {
  const _CancellableProvider(
    this.id,
    this.name, {
    required this.onStarted,
    required this.onCancelled,
  });

  @override
  final String id;
  @override
  final String name;
  final void Function() onStarted;
  final void Function() onCancelled;

  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) async {
    onStarted();
    await cancellation!.whenCancelled;
    onCancelled();
    throw const WebProviderSearchCancelled();
  }
}

class _DelayedCleanupProvider implements WebStreamingProvider {
  const _DelayedCleanupProvider(
    this.id,
    this.name,
    this.cleanupRelease, {
    required this.onStarted,
    required this.onCancelled,
    required this.onSettled,
  });

  @override
  final String id;
  @override
  final String name;
  final Future<void> cleanupRelease;
  final void Function() onStarted;
  final void Function() onCancelled;
  final void Function() onSettled;

  @override
  Future<List<WebStreamResult>> streams(
    EpisodeReference episode, {
    WebProviderCancellation? cancellation,
  }) async {
    onStarted();
    await cancellation!.whenCancelled;
    onCancelled();
    await cleanupRelease;
    onSettled();
    throw const WebProviderSearchCancelled();
  }
}
