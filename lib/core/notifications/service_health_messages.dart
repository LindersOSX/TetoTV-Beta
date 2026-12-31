import '../localization/teto_localizations.dart';
import '../network/service_health_monitor.dart';
import 'app_notification.dart';

String serviceHealthTitle(ServiceHealthEvent event) => event.recovered
    ? '{service} is responding again'
    : event.failure == ServiceHealthResult.serverFailure
    ? '{service} is temporarily unavailable'
    : 'Cannot reach {service}';

String serviceHealthBody(ServiceHealthEvent event) => event.recovered
    ? 'Requests to this service are working again.'
    : event.failure == ServiceHealthResult.serverFailure
    ? 'Repeated server errors. Some features may not work. Try again later or use another source.'
    : 'Check your internet connection and try again. A service outage has not been confirmed.';

/// Translate only our fixed, app-authored status messages. Remote announcement
/// text, show names, credentials, URLs and arbitrary provider text stay untouched.
String notificationText(
  AppNotification item,
  String text,
  TetoLocalizations localizations,
) {
  if (item.kind != AppNotificationKind.serviceStatus) return text;
  final parts = item.id.split(':');
  final service = parts.length == 3 && parts.first == 'service-health'
      ? MonitoredService.values
            .where((value) => value.name == parts[1])
            .firstOrNull
      : null;
  return localizations.text(text, {'service': service?.label ?? 'TetoTV'});
}
