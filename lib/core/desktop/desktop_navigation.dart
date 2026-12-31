import 'dart:async';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final desktopNavigationProvider = ChangeNotifierProvider(
  (_) => DesktopNavigationHistory(),
);

class DesktopNavigationHistory extends ChangeNotifier {
  GoRouter? _router;
  final List<String> _entries = [];
  int _cursor = -1;
  String? _expected;
  bool get canBack => _cursor > 0;
  bool get canForward => _cursor >= 0 && _cursor < _entries.length - 1;
  void attach(GoRouter router) {
    _router = router;
    record(router.routeInformationProvider.value.uri);
  }

  static bool accepts(Uri uri) =>
      uri.scheme.isEmpty &&
      uri.host.isEmpty &&
      (const [
            '/',
            '/search',
            '/discover',
            '/my-list',
            '/calendar',
            '/downloads',
            '/manga',
            '/watch-together',
            '/settings/accounts',
          ].contains(uri.path) ||
          RegExp(
            r'^/anime/[0-9]+(?:/(franchise|credits))?$',
          ).hasMatch(uri.path));
  void record(Uri uri) {
    if (!accepts(uri)) return;
    final value = uri.toString();
    if (_expected == value) {
      _expected = null;
      notifyListeners();
      return;
    }
    if (_cursor >= 0 && _entries[_cursor] == value) return;
    _expected = null;
    if (_cursor + 1 < _entries.length) {
      _entries.removeRange(_cursor + 1, _entries.length);
    }
    _entries.add(value);
    if (_entries.length > 100) _entries.removeAt(0);
    _cursor = _entries.length - 1;
    notifyListeners();
  }

  void back() => _move(-1);
  void forward() => _move(1);
  void _move(int step) {
    if (_router == null || step < 0 && !canBack || step > 0 && !canForward) {
      return;
    }
    _cursor += step;
    _expected = _entries[_cursor];
    _router!.go(_expected!);
    notifyListeners();
  }
}

class DesktopNavigationScope extends ConsumerStatefulWidget {
  const DesktopNavigationScope({
    required this.router,
    required this.child,
    super.key,
  });
  final GoRouter router;
  final Widget child;
  @override
  ConsumerState<DesktopNavigationScope> createState() =>
      _DesktopNavigationScopeState();
}

class _DesktopNavigationScopeState
    extends ConsumerState<DesktopNavigationScope> {
  StreamSubscription<dynamic>? _events;
  final _bucket = PageStorageBucket();
  DateTime? _lastMouseNavigation;
  void _mouseNavigate(bool back) {
    final now = DateTime.now();
    if (_lastMouseNavigation != null &&
        now.difference(_lastMouseNavigation!) <
            const Duration(milliseconds: 180)) {
      return;
    }
    _lastMouseNavigation = now;
    if (back) {
      _back();
    } else if (!widget.router.canPop()) {
      ref.read(desktopNavigationProvider).forward();
    }
  }

  @override
  void initState() {
    super.initState();
    if (!PlatformCapabilities.windows) return;
    final history = ref.read(desktopNavigationProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) history.attach(widget.router);
    });
    widget.router.routeInformationProvider.addListener(_changed);
    _events = WindowsDesktopBridge.events.listen((event) {
      if (event.method == 'navigateBack') _mouseNavigate(true);
      if (event.method == 'navigateForward') _mouseNavigate(false);
    });
  }

  void _changed() => ref
      .read(desktopNavigationProvider)
      .record(widget.router.routeInformationProvider.value.uri);
  void _back() {
    final focused = FocusManager.instance.primaryFocus?.context;
    final navigator = focused == null ? null : Navigator.maybeOf(focused);
    final root = widget.router.routerDelegate.navigatorKey.currentState;
    if (root?.canPop() == true) {
      unawaited(root!.maybePop());
    } else if (navigator?.canPop() == true) {
      unawaited(navigator!.maybePop());
    } else {
      ref.read(desktopNavigationProvider).back();
    }
  }

  @override
  void dispose() {
    if (PlatformCapabilities.windows) {
      widget.router.routeInformationProvider.removeListener(_changed);
    }
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: !PlatformCapabilities.windows
        ? null
        : (event) {
            if (event.kind != PointerDeviceKind.mouse) return;
            if (event.buttons & kBackMouseButton != 0) _mouseNavigate(true);
            if (event.buttons & kForwardMouseButton != 0) _mouseNavigate(false);
          },
    child: PageStorage(bucket: _bucket, child: widget.child),
  );
}

/// Keep top-level desktop screens alive between sidebar visits. Android uses
/// its original routes and lifecycle. Detail/player pushes remain ordinary
/// navigator pages, preserving their existing safe Back/teardown behavior.
List<RouteBase> desktopStatefulRoutes(List<RouteBase> routes) {
  if (!PlatformCapabilities.windows) return routes;
  const roots = [
    '/',
    '/search',
    '/discover',
    '/my-list',
    '/calendar',
    '/downloads',
    '/manga',
    '/watch-together',
    '/settings/accounts',
  ];
  return [
    ...routes.where((r) => r is! GoRoute || !roots.contains(r.path)),
    StatefulShellRoute(
      builder: (_, _, shell) => shell,
      navigatorContainerBuilder: (_, shell, children) => IndexedStack(
        index: shell.currentIndex,
        children: [
          for (var i = 0; i < children.length; i++)
            ExcludeFocus(
              excluding: i != shell.currentIndex,
              child: Offstage(
                offstage: i != shell.currentIndex,
                child: TickerMode(
                  enabled: i == shell.currentIndex,
                  child: children[i],
                ),
              ),
            ),
        ],
      ),
      branches: [
        for (final path in roots)
          if (routes.whereType<GoRoute>().any((r) => r.path == path))
            StatefulShellBranch(
              routes: routes
                  .whereType<GoRoute>()
                  .where((r) => r.path == path)
                  .toList(),
            ),
      ],
    ),
  ];
}
