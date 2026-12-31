import 'dart:convert';

// Local lifecycle state, deliberately excluded from portable configuration.
const configurationSetupPendingStorageKey = 'settings_config_first_setup_v1';
const configurationAppliedNoticeStorageKey =
    'settings_config_applied_notice_v1';

class SettingsConfigAppliedNotice {
  const SettingsConfigAppliedNotice({
    required this.id,
    required this.needsSetup,
  });
  final String id;
  final bool needsSetup;

  String encode() => jsonEncode({'id': id, 'needsSetup': needsSetup});

  static SettingsConfigAppliedNotice? decode(String? value) {
    if (value == null) return null;
    try {
      final data = jsonDecode(value);
      if (data is! Map ||
          data['id'] is! String ||
          data['needsSetup'] is! bool) {
        return null;
      }
      return SettingsConfigAppliedNotice(
        id: data['id'] as String,
        needsSetup: data['needsSetup'] as bool,
      );
    } on FormatException {
      return null;
    }
  }
}
