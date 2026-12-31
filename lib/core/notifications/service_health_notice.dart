import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../localization/teto_localizations.dart';
import '../network/service_health_monitor.dart';
import '../theme/app_theme.dart';
import 'app_notification.dart';
import 'app_notification_controller.dart';
import 'service_health_messages.dart';

final serviceHealthMonitorProvider = Provider<ServiceHealthMonitor>(
  (_) => ServiceHealthMonitor.shared,
);

final serviceHealthNoticeProvider =
    StateNotifierProvider<ServiceHealthNoticeController, AppNotification?>((
      ref,
    ) {
      final inbox = ref.watch(appNotificationControllerProvider.notifier);
      return ServiceHealthNoticeController(
        monitor: ref.watch(serviceHealthMonitorProvider),
        save: inbox.syncServiceHealth,
      );
    });

/// Does not take keyboard/controller focus or pause playback. Notifications are
/// saved even in the background; transient cards are foreground-only, bounded,
/// and never replayed on every resume.
class ServiceHealthNoticeController extends StateNotifier<AppNotification?>
    with WidgetsBindingObserver {
  ServiceHealthNoticeController({
    required ServiceHealthMonitor monitor,
    required Future<AppNotification?> Function(ServiceHealthEvent) save,
  }) : super(null) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _subscription = monitor.events.listen((event) async {
      AppNotification? notice;
      try {
        notice = await save(event);
      } catch (_) {
        return;
      }
      final ready = notice;
      if (!mounted || !_foreground || ready == null) return;
      if (state?.id == ready.id) {
        state = ready;
        _startExpiry();
        return;
      }
      _pending.removeWhere((item) => item.id == ready.id);
      if (_pending.length == 3) _pending.removeAt(0);
      _pending.add(ready);
      if (state == null) _showNext();
    });
  }

  late final StreamSubscription<ServiceHealthEvent> _subscription;
  final _pending = <AppNotification>[];
  Timer? _timer;
  bool _foreground = true;

  void _showNext() {
    state = _pending.isEmpty ? null : _pending.removeAt(0);
    if (state != null) _startExpiry();
  }

  void _startExpiry() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 8), _showNext);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _timer?.cancel();
      _pending.clear();
      this.state = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription.cancel());
    _timer?.cancel();
    super.dispose();
  }
}

class ServiceHealthNoticeOverlay extends ConsumerWidget {
  const ServiceHealthNoticeOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(serviceHealthNoticeProvider);
    if (notice == null) return const SizedBox.shrink();
    final localizations = TetoLocalizations.of(context);
    final title = notificationText(notice, notice.title, localizations);
    final body = notificationText(notice, notice.body, localizations);
    final palette = context.appPalette;
    return IgnorePointer(
      child: SafeArea(
        minimum: const EdgeInsets.all(20),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 370),
            child: Semantics(
              container: true,
              liveRegion: true,
              label: '$title. $body',
              excludeSemantics: true,
              child: Material(
                key: const ValueKey('service-health-notice'),
                color: palette.surfaceRaised,
                elevation: 8,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.cloud_outlined,
                        size: 23,
                        color: palette.accentBright,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: palette.primaryText,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              body,
                              style: TextStyle(
                                color: palette.mutedText,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
