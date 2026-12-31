import 'dart:async';

/// Only fixed, first-party API origins are monitored. Media/CDN failures,
/// extension URLs, credentials and response bodies never enter health state.
enum MonitoredService {
  torbox('TorBox', {'api.torbox.app'}),
  realDebrid('Real-Debrid', {'api.real-debrid.com'}),
  allDebrid('AllDebrid', {'api.alldebrid.com'}),
  premiumize('Premiumize', {'www.premiumize.me'}),
  anilist('AniList', {'graphql.anilist.co'}),
  myAnimeList('MyAnimeList', {'api.myanimelist.net'}),
  kitsu('Kitsu', {'kitsu.io'}),
  simkl('SIMKL', {'api.simkl.com'});

  const MonitoredService(this.label, this.hosts);
  final String label;
  final Set<String> hosts;
}

enum ServiceHealthResult { success, serverFailure, connectionFailure }

class ServiceHealthEvent {
  const ServiceHealthEvent({
    required this.service,
    required this.incidentAtUtc,
    required this.observedAtUtc,
    required this.failure,
    this.recovered = false,
  });

  final MonitoredService service;
  final DateTime incidentAtUtc;
  final DateTime observedAtUtc;
  final ServiceHealthResult failure;
  final bool recovered;

  String get notificationId =>
      'service-health:${service.name}:${incidentAtUtc.millisecondsSinceEpoch}';
}

/// Passive observation, not a status-page scraper or a background poller.
/// Two failures separated by at least three seconds are required, so parallel
/// requests/retries cannot create a storm of outage claims. Transport failures
/// are explicitly *not* proof that a provider is globally down.
class ServiceHealthMonitor {
  ServiceHealthMonitor({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final shared = ServiceHealthMonitor();
  final DateTime Function() _now;
  final _events = StreamController<ServiceHealthEvent>.broadcast();
  final _states = <MonitoredService, _HealthEvidence>{};
  int _sequence = 0;

  Stream<ServiceHealthEvent> get events => _events.stream;
  int startRequest() => ++_sequence;

  void observe(
    MonitoredService service,
    ServiceHealthResult result, {
    required int requestSequence,
  }) {
    if (_events.isClosed) return;
    final now = _now().toUtc();
    final evidence = _states.putIfAbsent(service, _HealthEvidence.new);
    if (result == ServiceHealthResult.success) {
      // A successful request started before the failure cannot clear it.
      if (requestSequence <= evidence.lastFailureSequence) return;
      if (requestSequence > evidence.lastSuccessSequence) {
        evidence.lastSuccessSequence = requestSequence;
      }
      if (evidence.incident == null) {
        evidence.firstFailure = null;
        evidence.candidate = null;
        if (evidence.healthy) return;
        evidence.firstSuccess ??= now;
        if (now.difference(evidence.firstSuccess!) >=
            const Duration(seconds: 3)) {
          evidence.healthy = true;
          // Reconcile incidents saved by a previous app process too. The
          // inbox ignores this unless it has an unresolved service notice.
          _events.add(
            ServiceHealthEvent(
              service: service,
              incidentAtUtc: evidence.firstSuccess!,
              observedAtUtc: now,
              failure: ServiceHealthResult.serverFailure,
              recovered: true,
            ),
          );
        }
        return;
      }
      evidence.firstSuccess ??= now;
      if (now.difference(evidence.firstSuccess!) < const Duration(seconds: 3)) {
        return;
      }
      final incident = evidence.incident!;
      _events.add(
        ServiceHealthEvent(
          service: service,
          incidentAtUtc: incident.incidentAtUtc,
          observedAtUtc: now,
          failure: incident.failure,
          recovered: true,
        ),
      );
      evidence.incident = null;
      evidence.healthy = true;
      evidence.resetCandidate();
      return;
    }

    if (requestSequence <= evidence.lastSuccessSequence) return;
    evidence.healthy = false;
    evidence.lastFailureSequence =
        requestSequence > evidence.lastFailureSequence
        ? requestSequence
        : evidence.lastFailureSequence;
    evidence.firstSuccess = null;
    if (evidence.incident != null) return;
    final first = evidence.firstFailure;
    if (first == null ||
        now.isBefore(first) ||
        now.difference(first) > const Duration(minutes: 2) ||
        evidence.candidate != result) {
      evidence.firstFailure = now;
      evidence.candidate = result;
      return;
    }
    if (now.difference(first) < const Duration(seconds: 3)) return;
    final incident = ServiceHealthEvent(
      service: service,
      incidentAtUtc: first,
      observedAtUtc: now,
      failure: result,
    );
    evidence.incident = incident;
    _events.add(incident);
  }

  Future<void> dispose() => _events.close();
}

class _HealthEvidence {
  DateTime? firstFailure;
  DateTime? firstSuccess;
  ServiceHealthResult? candidate;
  ServiceHealthEvent? incident;
  int lastFailureSequence = 0;
  int lastSuccessSequence = 0;
  bool healthy = false;

  void resetCandidate() {
    firstFailure = null;
    firstSuccess = null;
    candidate = null;
  }
}
