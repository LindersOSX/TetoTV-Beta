/// A snapshot of startup only. It contains no source or account information.
class PlayerStartupSnapshot {
  const PlayerStartupSnapshot({
    required this.mediaReady,
    required this.playing,
    required this.position,
    this.buffering = false,
    this.seeking = false,
    this.completed = false,
  });

  final bool mediaReady;
  final bool playing;
  final Duration position;
  final bool buffering;
  final bool seeking;
  final bool completed;
}

/// Reconfirms the requested MPV play intent until its timeline actually moves.
/// `open`/`play` can report playing before native file/surface setup settles.
/// Never use this as an ongoing auto-resume watchdog: a user/room pause, real
/// backgrounding, disposal or a new open cancels the current startup intent.
class PlayerStartupPlayGate {
  int? _pendingRevision;
  int _generation = 0;
  int? _runningGeneration;

  void begin(int revision, {required bool play}) {
    cancel();
    _pendingRevision = play ? revision : null;
  }

  void cancel() {
    _pendingRevision = null;
    _generation++;
  }

  Future<void> confirm(
    int revision, {
    required bool Function() isActive,
    required bool Function() canPlay,
    required PlayerStartupSnapshot Function() snapshot,
    required Future<void> Function() play,
    Future<void> Function(Duration)? wait,
    int maxPolls = 120,
  }) async {
    final generation = _generation;
    bool current() => generation == _generation && _pendingRevision == revision;
    if (!current() || _runningGeneration == generation) return;
    _runningGeneration = generation;
    final delay = wait ?? Future<void>.delayed;
    PlayerStartupSnapshot? previous;
    var attempts = 0;
    var nextAttemptPoll = 0;
    try {
      for (var poll = 0; poll < maxPolls && current(); poll++) {
        if (!isActive()) {
          if (current()) cancel();
          return;
        }
        if (canPlay()) {
          final state = snapshot();
          if (state.completed) {
            cancel();
            return;
          }
          final last = previous;
          final delta = last == null
              ? Duration.zero
              : state.position - last.position;
          if (state.mediaReady &&
              state.playing &&
              !state.buffering &&
              !state.seeking &&
              last != null &&
              last.playing &&
              !last.buffering &&
              !last.seeking &&
              delta > Duration.zero &&
              delta <= const Duration(seconds: 2)) {
            // A resume seek or an optimistic playing event is not enough.
            cancel();
            return;
          }
          if (state.mediaReady &&
              attempts < 3 &&
              poll >= nextAttemptPoll &&
              (attempts == 0 || !state.playing)) {
            attempts++;
            nextAttemptPoll = poll + 4;
            try {
              // Explicit play is idempotent; a toggle could pause a good open.
              await play();
            } catch (_) {
              // Existing source/decoder recovery remains authoritative.
            }
          }
          previous = state;
        } else {
          // A brief inactive/focus transition suspends, not consumes, startup.
          previous = null;
        }
        if (current()) await delay(const Duration(milliseconds: 250));
      }
      if (current()) cancel();
    } finally {
      if (_runningGeneration == generation) _runningGeneration = null;
    }
  }
}
