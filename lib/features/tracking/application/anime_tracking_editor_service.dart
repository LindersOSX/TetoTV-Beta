import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_repository_factory.dart';
import 'package:anime_tv/features/tracking/domain/anime_tracking_editor.dart';
import 'package:anime_tv/features/tracking/domain/tracking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final animeTrackingEditorServiceProvider = Provider((ref) {
  final tokens = ref.watch(trackingTokenServiceProvider);
  // No account-controller load or credential writes just to label this UI.
  final identityReader = TrackingAccountsController(ref, tokens);
  ref.onDispose(identityReader.dispose);
  return AnimeTrackingEditorService(
    tokens: tokens,
    factory: ref.watch(trackingRepositoryFactoryProvider),
    loadUsername: identityReader.readUsername,
    loadProfile: identityReader.readProfile,
  );
});

class AnimeTrackingEditorService {
  AnimeTrackingEditorService({
    required this.tokens,
    required this.factory,
    this.loadUsername,
    this.loadProfile,
  });
  final TrackingTokenService tokens;
  final TrackingRepositoryFactory factory;
  final Future<String> Function(TrackingProvider, String)? loadUsername;
  final Future<TrackingAccountProfile> Function(TrackingProvider, String)?
  loadProfile;

  Future<TrackingAccountProfile?> _readProfile(
    TrackingProvider provider,
    String token,
  ) async {
    if (loadProfile == null) return null;
    try {
      final profile = await loadProfile!(
        provider,
        token,
      ).timeout(const Duration(seconds: 8));
      if (profile.provider == provider &&
          _safeUsername(profile.username) != null) {
        return profile;
      }
    } catch (_) {
      // An unavailable avatar must not prevent score/status editing.
    }
    return null;
  }

  /// Only show names belonging to the verified active credential, not another
  /// saved profile or a stale account-controller cache after switching users.
  Future<Map<TrackingProvider, String>> cachedUsernames(
    List<TrackingProvider> providers,
  ) async {
    final names = <TrackingProvider, String>{};
    try {
      final profiles = await tokens.savedProfiles();
      await Future.wait([
        for (final provider in providers)
          () async {
            final token = await tokens.accessToken(provider);
            if (token == null) return;
            final id = await tokens.verifiedActiveProfileId(provider, token);
            for (final profile in profiles) {
              if (id != null &&
                  profile.id == id &&
                  profile.provider == provider) {
                final name = _safeUsername(profile.username);
                if (name != null &&
                    await tokens.accessToken(provider) == token &&
                    await tokens.verifiedActiveProfileId(provider, token) ==
                        id) {
                  names[provider] = name;
                }
                break;
              }
            }
          }(),
      ]);
    } catch (_) {
      // Identity labels must not prevent loading the real score/status.
    }
    return names;
  }

  String? _safeUsername(String? name) {
    final value = name?.trim();
    if (value == null ||
        value.isEmpty ||
        value.length > 80 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(value)) {
      return null;
    }
    return value;
  }

  Future<List<TrackingProvider>> linkedProviders() async {
    final results = await Future.wait([
      for (final provider in TrackingProvider.values)
        () async {
          try {
            final token = await tokens
                .accessToken(provider)
                .timeout(const Duration(seconds: 35));
            return token == null || token.isEmpty ? null : provider;
          } catch (_) {
            return null;
          }
        }(),
    ]);
    return results.whereType<TrackingProvider>().toList();
  }

  Future<AnimeTrackingEditorSession> open(
    TrackingProvider provider,
    TrackingMediaIds ids,
  ) async {
    final token = await tokens.accessToken(provider);
    if (token == null || token.isEmpty) {
      throw StateError('Reconnect this tracker in Settings.');
    }
    final profile = await tokens.verifiedActiveProfileId(provider, token);
    final repository = factory(provider, token);
    if (repository is! AnimeTrackingEditorRepository) {
      throw StateError('Score editing is not available for this tracker.');
    }
    final session = AnimeTrackingEditorSession._(
      tokens,
      provider,
      token,
      profile,
      repository,
      ids,
    );
    // Identity and entry reads run concurrently. The returned profile is
    // accepted only after the same credential/slot is verified again below.
    final identity = _readProfile(provider, token);
    await session.read();
    final accountProfile = await identity;
    var username =
        _safeUsername(accountProfile?.username) ??
        (await cachedUsernames([provider]))[provider];
    if (username == null && loadProfile == null && loadUsername != null) {
      try {
        username = _safeUsername(
          await loadUsername!(
            provider,
            token,
          ).timeout(const Duration(seconds: 8)),
        );
      } catch (_) {
        // Offline/missing identity has an honest label, never a guessed name.
      }
    }
    await session._checkAccount();
    session._username = username;
    session._accountProfile = accountProfile;
    return session;
  }
}

/// An editor is pinned to its original credential/profile, not whichever
/// account happens to be active when a delayed Save button is pressed.
class AnimeTrackingEditorSession {
  AnimeTrackingEditorSession._(
    this._tokens,
    this.provider,
    this._token,
    this._profile,
    this._repository,
    this.ids,
  );

  final TrackingTokenService _tokens;
  final TrackingProvider provider;
  final String _token;
  final String? _profile;
  final TrackingRepository _repository;
  final TrackingMediaIds ids;
  late AnimeTrackingEditorState state;
  String? _username;
  String? get username => _username;
  TrackingAccountProfile? _accountProfile;
  TrackingAccountProfile? get accountProfile => _accountProfile;

  Future<void> _checkAccount() async {
    final token = await _tokens.accessToken(provider);
    if (token != _token ||
        await _tokens.verifiedActiveProfileId(provider, _token) != _profile) {
      throw StateError('The linked account changed. Reopen this editor.');
    }
  }

  Future<AnimeTrackingEditorState> read() async {
    await _checkAccount();
    final result = await (_repository as AnimeTrackingEditorRepository)
        .readAnimeEditor(ids)
        .timeout(const Duration(seconds: 35));
    await _checkAccount();
    state = result;
    return result;
  }

  Future<void> setScore(double? score) async {
    final expectedScale = state.scale;
    expectedScale.validate(score);
    final current = await read();
    if (current.scale.label != expectedScale.label) {
      throw StateError('Your score format changed. Reopen this editor.');
    }
    if (current.status == null) {
      throw StateError(
        'Choose and save a watch status before setting a score.',
      );
    }
    await (_repository as AnimeTrackingEditorRepository).updateAnimeScore(
      ids: ids,
      score: score,
      expectedScale: expectedScale,
    );
    await _checkAccount();
  }

  int get _mediaId => switch (provider) {
    TrackingProvider.anilist => ids.anilistId ?? 0,
    TrackingProvider.myAnimeList => ids.malId ?? 0,
    TrackingProvider.kitsu => ids.kitsuId ?? 0,
    TrackingProvider.simkl => ids.simklId ?? 0,
  };

  Future<void> setStatus(TrackingListStatus status) async {
    await _checkAccount();
    if (_repository is ExternalIdTrackingRepository) {
      await (_repository as ExternalIdTrackingRepository).updateStatusByIds(
        ids: ids,
        status: status,
      );
    } else {
      if (_mediaId <= 0) {
        throw StateError('This tracker has no matching catalog ID.');
      }
      await _repository.updateStatus(mediaId: _mediaId, status: status);
    }
    await _checkAccount();
  }

  Future<void> remove() async {
    await _checkAccount();
    if (_repository is ExternalIdTrackingRepository) {
      await (_repository as ExternalIdTrackingRepository).removeFromListByIds(
        ids,
      );
    } else {
      if (_mediaId <= 0) {
        throw StateError('This tracker has no matching catalog ID.');
      }
      await _repository.removeFromList(mediaId: _mediaId);
    }
    await _checkAccount();
  }
}
