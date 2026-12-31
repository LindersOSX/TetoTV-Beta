enum SourcePairingPollStatus { pending, submitted, expired }

class SourcePairingSession {
  const SourcePairingSession({
    required this.pairingId,
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.verificationUriComplete,
    required this.expiresAt,
    required this.pollInterval,
    this.sourceTypes = const [],
    this.confirmationCode,
  });

  final String pairingId;
  final String deviceCode;
  final String userCode;
  String get displayCode =>
      userCode.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  final Uri verificationUri;
  final Uri verificationUriComplete;
  final DateTime expiresAt;
  final Duration pollInterval;
  final List<String> sourceTypes;
  final String? confirmationCode;
}

class SourcePairingPayload {
  const SourcePairingPayload({
    this.repositoryUrls = const [],
    this.manifestUrls = const [],
    this.aniyomiAnimeRepositoryUrls = const [],
    this.aniyomiMangaRepositoryUrls = const [],
    this.httpAddonUrls = const [],
  });

  final List<String> repositoryUrls;
  final List<String> manifestUrls;
  final List<String> aniyomiAnimeRepositoryUrls;
  final List<String> aniyomiMangaRepositoryUrls;
  final List<String> httpAddonUrls;
}

class SourcePairingPollResult {
  const SourcePairingPollResult({required this.status, this.payload});

  final SourcePairingPollStatus status;
  final SourcePairingPayload? payload;
}

enum SourcePairingStage {
  idle,
  starting,
  waiting,
  validating,
  completed,
  expired,
  failed,
  stopped,
}

class SourceImportSummary {
  const SourceImportSummary({
    this.repositoriesAdded = 0,
    this.manifestsAdded = 0,
    this.aniyomiRepositoriesAdded = 0,
    this.httpAddonsAdded = 0,
    this.errors = const [],
  });

  final int repositoriesAdded;
  final int manifestsAdded;
  final int aniyomiRepositoriesAdded;
  final int httpAddonsAdded;
  final List<String> errors;

  int get totalAdded =>
      repositoriesAdded +
      manifestsAdded +
      aniyomiRepositoriesAdded +
      httpAddonsAdded;

  String get message {
    final added = <String>[];
    if (httpAddonsAdded > 0) {
      added.add(
        '$httpAddonsAdded HTTP ${httpAddonsAdded == 1 ? 'add-on' : 'add-ons'}',
      );
    }
    if (repositoriesAdded > 0) {
      added.add(
        '$repositoriesAdded ${repositoriesAdded == 1 ? 'repository' : 'repositories'}',
      );
    }
    if (manifestsAdded > 0) {
      added.add(
        '$manifestsAdded torrent ${manifestsAdded == 1 ? 'manifest' : 'manifests'}',
      );
    }
    if (aniyomiRepositoriesAdded > 0) {
      added.add(
        '$aniyomiRepositoriesAdded Aniyomi ${aniyomiRepositoriesAdded == 1 ? 'repository' : 'repositories'}',
      );
    }
    final success = added.isEmpty
        ? 'No sources were added.'
        : 'Added ${added.join(' and ')}.';
    if (errors.isEmpty) return success;
    return '$success ${errors.length} ${errors.length == 1 ? 'item was' : 'items were'} rejected.';
  }
}

class SourcePairingState {
  const SourcePairingState({
    this.stage = SourcePairingStage.idle,
    this.session,
    this.summary,
    this.message,
    this.canRetryImport = false,
    this.canRetryAcknowledgement = false,
  });

  final SourcePairingStage stage;
  final SourcePairingSession? session;
  final SourceImportSummary? summary;
  final String? message;
  final bool canRetryImport;
  final bool canRetryAcknowledgement;
}
