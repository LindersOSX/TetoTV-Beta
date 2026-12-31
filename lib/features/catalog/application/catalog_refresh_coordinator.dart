import 'dart:async';

import 'package:anime_tv/features/catalog/domain/catalog_freshness_policy.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final catalogRefreshCoordinatorProvider = Provider<CatalogRefreshCoordinator>((
  ref,
) {
  final coordinator = CatalogRefreshCoordinator();
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

/// One foreground timer for all observed public catalog requests. Unobserved
/// families remain cached, but never poll; resume catches up once, not per tick
/// missed during sleep. A request has no timer until it finishes.
class CatalogRefreshCoordinator {
  CatalogRefreshCoordinator({DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  final Set<CatalogRefreshLease> _leases = {};
  Timer? _timer;
  bool _foreground = true;
  bool _disposed = false;

  CatalogRefreshLease register(void Function() refresh) {
    final lease = CatalogRefreshLease._(this, refresh);
    _leases.add(lease);
    return lease;
  }

  void setForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !_foreground) return;
    DateTime? first;
    for (final lease in _leases) {
      final due = lease._due;
      if (lease._active &&
          due != null &&
          (first == null || due.isBefore(first))) {
        first = due;
      }
    }
    if (first == null) return;
    final delay = first.difference(_now());
    _timer = Timer(delay.isNegative ? Duration.zero : delay, _refreshDue);
  }

  void _refreshDue() {
    final now = _now();
    for (final lease in List.of(_leases)) {
      if (!_leases.contains(lease) ||
          !lease._active ||
          lease._due == null ||
          lease._due!.isAfter(now)) {
        continue;
      }
      lease._due = null;
      lease._refresh();
    }
    _schedule();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _leases.clear();
  }
}

class CatalogRefreshLease {
  CatalogRefreshLease._(this._owner, this._refresh);
  final CatalogRefreshCoordinator _owner;
  final void Function() _refresh;
  DateTime? _due;
  bool _active = true;

  void loading() {
    _due = null;
    _owner._schedule();
  }

  void loaded({Iterable<DateTime?> releases = const []}) {
    if (!_owner._leases.contains(this)) return;
    _due = nextCatalogRefresh(_owner._now(), releases);
    _owner._schedule();
  }

  void pause() {
    _active = false;
    _owner._schedule();
  }

  void resume() {
    _active = true;
    _owner._schedule();
  }

  void dispose() {
    _owner._leases.remove(this);
    _owner._schedule();
  }
}

Future<T> withCatalogRefresh<T>(
  Ref ref,
  Future<T> Function() load, {
  Iterable<DateTime?> Function(T value)? releases,
}) async {
  final lease = ref
      .watch(catalogRefreshCoordinatorProvider)
      .register(ref.invalidateSelf);
  ref.onDispose(lease.dispose);
  ref.onCancel(lease.pause);
  ref.onResume(lease.resume);
  try {
    final value = await load();
    lease.loaded(releases: releases?.call(value) ?? const []);
    return value;
  } catch (_) {
    lease.loaded(); // Bounded retries, never a tight offline/error loop.
    rethrow;
  }
}

class CatalogRefreshScope extends ConsumerStatefulWidget {
  const CatalogRefreshScope({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<CatalogRefreshScope> createState() =>
      _CatalogRefreshScopeState();
}

class _CatalogRefreshScopeState extends ConsumerState<CatalogRefreshScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    didChangeAppLifecycleState(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref
        .read(catalogRefreshCoordinatorProvider)
        .setForeground(
          state == AppLifecycleState.resumed ||
              state == AppLifecycleState.inactive,
        );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
