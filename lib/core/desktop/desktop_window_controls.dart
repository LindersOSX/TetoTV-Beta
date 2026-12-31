import 'dart:async';
import 'dart:ui' show KeyEventDeviceType;
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/desktop/desktop_navigation.dart';
import 'package:anime_tv/core/desktop/desktop_shortcuts.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final desktopFullscreenProvider =
    StateNotifierProvider<DesktopFullscreenController, bool>(
      (ref) => DesktopFullscreenController(ref: ref),
    );

// Native mode changes share a queue: a quick F11/mini/Back sequence must not
// leave a normal app screen always-on-top or restore the wrong placement.
final _windowModeQueueProvider = Provider((_) => _WindowModeQueue());

class _WindowModeQueue {
  Future<void> _tail = Future.value();
  Future<void> run(Future<void> Function() change) {
    final next = _tail.then((_) => change());
    _tail = next.catchError((Object _) {});
    return next;
  }
}

class DesktopFullscreenController extends StateNotifier<bool> {
  DesktopFullscreenController({this.ref})
    : _changes = ref?.read(_windowModeQueueProvider) ?? _WindowModeQueue(),
      super(false);
  final Ref? ref;
  final _WindowModeQueue _changes;
  Future<void> set(bool enabled) => _changes.run(() => _apply(enabled));
  Future<void> _apply(bool enabled) async {
    if (!mounted || !PlatformCapabilities.windows) return;
    try {
      if (enabled && ref?.read(desktopMiniPlayerProvider) == true) {
        await ref!.read(desktopMiniPlayerProvider.notifier)._apply(false);
      }
      final result = await WindowsDesktopBridge.channel.invokeMethod<bool>(
        'setFullscreen',
        {'enabled': enabled},
      );
      if (mounted && result != null) state = result;
    } catch (_) {
      // A missing host capability must not close the player or alter TV mode.
    }
  }

  Future<void> toggle() => _changes.run(() => _apply(!state));
}

final desktopMiniPlayerProvider =
    StateNotifierProvider<DesktopMiniPlayerController, bool>(
      (ref) => DesktopMiniPlayerController(ref),
    );

class DesktopMiniPlayerController extends StateNotifier<bool> {
  DesktopMiniPlayerController(this.ref)
    : _changes = ref.read(_windowModeQueueProvider),
      super(false);
  final Ref ref;
  final _WindowModeQueue _changes;
  Future<void> set(bool enabled) => _changes.run(() => _apply(enabled));
  Future<void> _apply(bool enabled) async {
    if (!mounted || !PlatformCapabilities.windows) return;
    try {
      if (enabled && ref.read(desktopFullscreenProvider)) {
        await ref.read(desktopFullscreenProvider.notifier)._apply(false);
      }
      final result = await WindowsDesktopBridge.channel.invokeMethod<bool>(
        'setMiniPlayer',
        {'enabled': enabled},
      );
      if (mounted && result != null) state = result;
    } catch (_) {
      /* Leave the current player/window intact on failure. */
    }
  }
}

/// F11 is window fullscreen, independently of TV/desktop presentation. Escape
/// dismisses a dialog first; otherwise it leaves fullscreen before navigation.
class DesktopWindowShortcuts extends ConsumerStatefulWidget {
  const DesktopWindowShortcuts({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<DesktopWindowShortcuts> createState() =>
      _DesktopWindowShortcutsState();
}

class _DesktopWindowShortcutsState
    extends ConsumerState<DesktopWindowShortcuts> {
  Timer? _zoomNoticeTimer;
  String? _zoomNotice;
  bool _backPending = false;

  Future<void> _back(NavigatorState navigator) async {
    _backPending = true;
    try {
      final popped = await navigator.maybePop();
      if (!popped && mounted) ref.read(desktopNavigationProvider).back();
    } finally {
      _backPending = false;
    }
  }

  Future<void> _zoom(int direction) async {
    try {
      await ref
          .read(desktopPreferencesProvider.notifier)
          .changeUiScale(direction);
      if (!mounted) return;
      final percent = (ref.read(desktopPreferencesProvider).uiScale * 100)
          .round();
      setState(
        () => _zoomNotice = context.tr('Interface size: {value1}%', {
          'value1': percent,
        }),
      );
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _zoomNotice = context.tr(
          'Could not save display preferences. Try again.',
        ),
      );
    }
    _zoomNoticeTimer?.cancel();
    _zoomNoticeTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _zoomNotice = null);
    });
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_key);
  }

  KeyEventResult _key(KeyEvent event) {
    if (!mounted ||
        !PlatformCapabilities.windows ||
        event.deviceType == KeyEventDeviceType.gamepad) {
      return KeyEventResult.ignored;
    }
    if (ref.read(desktopShortcutCaptureProvider)) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final bindings = ref.read(desktopShortcutsProvider);
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null &&
        focusContext.mounted &&
        ModalRoute.of(focusContext)?.isCurrent == true &&
        ModalRoute.of(focusContext) is! PopupRoute) {
      final router = GoRouter.maybeOf(focusContext);
      final path = router?.routeInformationProvider.value.uri.path;
      if (const [
        '/',
        '/search',
        '/discover',
        '/my-list',
        '/calendar',
        '/downloads',
        '/manga',
        '/watch-together',
        '/settings/accounts',
      ].contains(path)) {
        for (final action in [
          DesktopShortcutAction.search,
          DesktopShortcutAction.settings,
          DesktopShortcutAction.sidebar,
        ]) {
          if (!bindings.matches(action, event)) continue;
          if (event is KeyDownEvent) {
            if (action == DesktopShortcutAction.settings) {
              router!.go('/settings/accounts');
            } else if (action == DesktopShortcutAction.search) {
              if (path != '/search') router!.go('/search');
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  ref.read(windowsSearchFocusRequestProvider.notifier).state++;
                }
              });
              WidgetsBinding.instance.ensureVisualUpdate();
            } else {
              ref.read(windowsNavigationFocusRequestProvider.notifier).state++;
            }
          }
          return KeyEventResult.handled;
        }
      }
    }
    if (bindings.matches(DesktopShortcutAction.forward, event) &&
        focusContext != null &&
        focusContext.mounted &&
        focusContext.findAncestorWidgetOfExactType<EditableText>() == null &&
        focusContext.widget is! EditableText &&
        ModalRoute.of(focusContext)?.isCurrent == true &&
        Navigator.maybeOf(focusContext)?.canPop() == false) {
      if (event is KeyDownEvent) ref.read(desktopNavigationProvider).forward();
      return KeyEventResult.handled;
    }
    if (bindings.matches(DesktopShortcutAction.back, event) &&
        focusContext != null &&
        focusContext.mounted &&
        focusContext.findAncestorWidgetOfExactType<EditableText>() == null &&
        focusContext.widget is! EditableText) {
      final navigator = Navigator.maybeOf(focusContext);
      if (navigator != null && ModalRoute.of(focusContext)?.isCurrent == true) {
        if (event is KeyDownEvent && !_backPending) {
          unawaited(_back(navigator));
        }
        return KeyEventResult.handled;
      }
    }
    for (final action in [
      DesktopShortcutAction.zoomIn,
      DesktopShortcutAction.zoomOut,
      DesktopShortcutAction.zoomReset,
    ]) {
      if (bindings.matches(action, event)) {
        if (event is KeyDownEvent) {
          unawaited(
            _zoom(
              action == DesktopShortcutAction.zoomIn
                  ? 1
                  : action == DesktopShortcutAction.zoomOut
                  ? -1
                  : 0,
            ),
          );
        }
        return KeyEventResult.handled;
      }
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (key == LogicalKeyboardKey.escape) {
      final keyboard = HardwareKeyboard.instance;
      if (keyboard.isControlPressed ||
          keyboard.isAltPressed ||
          keyboard.isMetaPressed ||
          keyboard.isShiftPressed) {
        return KeyEventResult.ignored;
      }
      if (!ref.read(desktopFullscreenProvider) ||
          focused == null ||
          ModalRoute.of(focused) is PopupRoute ||
          focused.widget is EditableText ||
          focused.findAncestorWidgetOfExactType<EditableText>() != null) {
        return KeyEventResult.ignored;
      }
    } else if (!bindings.matches(DesktopShortcutAction.fullscreen, event)) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      final controller = ref.read(desktopFullscreenProvider.notifier);
      unawaited(
        key == LogicalKeyboardKey.escape
            ? controller.set(false)
            : controller.toggle(),
      );
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _zoomNoticeTimer?.cancel();
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DesktopShortcutScope(
    bindings: ref.watch(desktopShortcutsProvider),
    capturing: ref.watch(desktopShortcutCaptureProvider),
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_zoomNotice != null)
          Positioned(
            top: 16,
            right: 16,
            child: IgnorePointer(
              child: Material(
                color: context.appPalette.surfaceRaised,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Text(
                    _zoomNotice!,
                    key: const ValueKey('windows-interface-size-notice'),
                    style: TextStyle(
                      fontSize: 13,
                      color: context.appPalette.primaryText,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
