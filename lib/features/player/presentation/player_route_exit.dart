import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

enum ReleasedPlayerRouteExit {
  unsafe,
  alreadyRemoved,
  popped,
  removedUnderAnotherRoute,
  fallback,
  blocked,
}

/// Leaves only the route which owned the released decoder.
///
/// Party followers can replace the initial page, leaving no back stack. In
/// that case maybePop bubbles without removing anything, even after PopScope
/// allows exit. A deterministic catalog/library destination is required.
/// Never pop a dialog or a newer player that appeared during native cleanup.
Future<ReleasedPlayerRouteExit> exitReleasedPlayerRoute({
  required bool releaseCompleted,
  required ModalRoute<dynamic> route,
  required NavigatorState navigator,
  required GoRouter? router,
  required String fallbackLocation,
}) async {
  if (!releaseCompleted) return ReleasedPlayerRouteExit.unsafe;
  if (!route.isActive || route.navigator != navigator) {
    return ReleasedPlayerRouteExit.alreadyRemoved;
  }
  if (!navigator.mounted) return ReleasedPlayerRouteExit.blocked;
  try {
    if (!route.isFirst) {
      // Native ownership is already relinquished. This explicit pop is safe
      // even if the old PopScope rebuild has not propagated for one frame.
      if (route.isCurrent) {
        navigator.pop();
        return route.isActive
            ? ReleasedPlayerRouteExit.blocked
            : ReleasedPlayerRouteExit.popped;
      }
      navigator.removeRoute(route);
      return route.isActive
          ? ReleasedPlayerRouteExit.blocked
          : ReleasedPlayerRouteExit.removedUnderAnotherRoute;
    }
    if (router == null) return ReleasedPlayerRouteExit.blocked;
    // Only replace the root when it is still the current screen. If another
    // page/dialog covers it, report the failure so exit can be retried without
    // overwriting that newer navigation.
    if (!route.isCurrent) return ReleasedPlayerRouteExit.blocked;
    router.go(fallbackLocation);
    await WidgetsBinding.instance.endOfFrame;
    return route.isActive
        ? ReleasedPlayerRouteExit.blocked
        : ReleasedPlayerRouteExit.fallback;
  } catch (_) {
    return ReleasedPlayerRouteExit.blocked;
  }
}
