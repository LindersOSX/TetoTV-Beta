enum PairingStatus { pending, authorized, expired }

enum PairingConnectionIssue { dns, network }

class PairingSession {
  const PairingSession({
    required this.pairingId,
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.verificationUriComplete,
    required this.expiresAt,
    required this.pollInterval,
    this.status = PairingStatus.pending,
    this.connectionIssue,
  });

  final String pairingId;
  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final String verificationUriComplete;
  final DateTime expiresAt;
  final Duration pollInterval;
  final PairingStatus status;
  final PairingConnectionIssue? connectionIssue;

  PairingSession copyWith({
    PairingStatus? status,
    PairingConnectionIssue? connectionIssue,
  }) {
    return PairingSession(
      pairingId: pairingId,
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUri: verificationUri,
      verificationUriComplete: verificationUriComplete,
      expiresAt: expiresAt,
      pollInterval: pollInterval,
      status: status ?? this.status,
      connectionIssue: connectionIssue,
    );
  }
}

class PairingPollResult {
  const PairingPollResult({
    required this.status,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.retryAfter,
    this.diagnosticReason,
  });

  final PairingStatus status;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final Duration? retryAfter;
  final String? diagnosticReason;
}

class TrackingTokenSet {
  const TrackingTokenSet({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
}
