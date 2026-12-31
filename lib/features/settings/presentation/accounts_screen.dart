import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_confirmation_dialog.dart';
import 'dart:async';
import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'package:anime_tv/features/settings/presentation/keyboard_shortcuts_screen.dart';
import 'package:anime_tv/core/desktop/desktop_preferences_panel.dart';
import 'dart:ui' as ui;

import 'package:anime_tv/core/localization/app_language.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/preferences/caption_language.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/core/platform/android_tv_bridge.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/storage/tetotv_database.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/tv/tv_shelf_focus.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/teto_switch_indicator.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/core/widgets/release_highlights.dart';
import 'package:anime_tv/core/widgets/copyable_qr_interaction.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/discord/application/discord_account_link_resolver.dart';
import 'package:anime_tv/features/discord/application/discord_presence_controller.dart';
import 'package:anime_tv/features/discord/presentation/discord_minimum_age_confirmation_dialog.dart';
import 'package:anime_tv/features/downloads/application/download_manager_controller.dart';
import 'package:anime_tv/features/settings/application/all_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/real_debrid_settings_controller.dart';
import 'package:anime_tv/features/settings/application/app_update_controller.dart';
import 'package:anime_tv/features/settings/presentation/app_release_reinstall_guide.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/home_shelf_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/simkl_account_controller.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:anime_tv/features/settings/application/torbox_settings_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/settings/presentation/theme_studio_screen.dart';
import 'package:anime_tv/features/settings/presentation/display_studio_screen.dart';
import 'package:anime_tv/features/settings/presentation/caption_studio_screen.dart';
import 'package:anime_tv/features/settings/presentation/setup_method_screen.dart';
import 'package:anime_tv/features/settings/presentation/settings_backup_screen.dart';
import 'package:anime_tv/features/settings/presentation/test_apk_screen.dart';
import 'package:anime_tv/features/streaming/domain/debrid_service.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

typedef DirectTorrentSettingsCapabilityReader =
    Future<DirectTorrentCapability> Function();

final directTorrentSettingsCapabilityReaderProvider =
    Provider<DirectTorrentSettingsCapabilityReader>((_) {
      return AndroidTvBridge.instance.getDirectTorrentCapability;
    });

enum _SettingsArea { appearance, playback, services, accounts, system }

extension _SettingsAreaMetadata on _SettingsArea {
  String get label => switch (this) {
    _SettingsArea.appearance => 'Appearance',
    _SettingsArea.playback => 'Playback',
    _SettingsArea.services => 'Services',
    _SettingsArea.accounts => 'Accounts',
    _SettingsArea.system => 'System',
  };
  IconData get icon => switch (this) {
    _SettingsArea.appearance => Icons.palette_outlined,
    _SettingsArea.playback => Icons.play_circle_outline_rounded,
    _SettingsArea.services => Icons.hub_outlined,
    _SettingsArea.accounts => Icons.person_outline_rounded,
    _SettingsArea.system => Icons.computer_rounded,
  };
}

enum _SettingsSection {
  themeDisplay,
  languageTitles,
  displayOptions,
  inputFeedback,
  homeShelves,
  navigation,
  closedCaptions,
  playerControls,
  debridStreaming,
  sourcesStreamOrder,
  automaticSourceSelection,
  librariesFeatures,
  streamingPrivacy,
  animeTracking,
  profiles,
  progressNotifications,
  discordRichPresence,
  windowsControls,
  deviceSupport,
  appUpdates,
  experimentalOptions,
  community,
  storageReset,
  aboutLegal,
  privacyDiagnostics,
}

extension _SettingsSectionMetadata on _SettingsSection {
  _SettingsArea get area => switch (this) {
    _SettingsSection.themeDisplay ||
    _SettingsSection.languageTitles ||
    _SettingsSection.displayOptions ||
    _SettingsSection.inputFeedback ||
    _SettingsSection.homeShelves ||
    _SettingsSection.navigation => _SettingsArea.appearance,
    _SettingsSection.closedCaptions ||
    _SettingsSection.playerControls => _SettingsArea.playback,
    _SettingsSection.debridStreaming ||
    _SettingsSection.sourcesStreamOrder ||
    _SettingsSection.automaticSourceSelection ||
    _SettingsSection.librariesFeatures ||
    _SettingsSection.streamingPrivacy => _SettingsArea.services,
    _SettingsSection.animeTracking ||
    _SettingsSection.profiles ||
    _SettingsSection.progressNotifications ||
    _SettingsSection.discordRichPresence => _SettingsArea.accounts,
    _SettingsSection.windowsControls ||
    _SettingsSection.deviceSupport ||
    _SettingsSection.appUpdates ||
    _SettingsSection.experimentalOptions ||
    _SettingsSection.community ||
    _SettingsSection.storageReset ||
    _SettingsSection.aboutLegal ||
    _SettingsSection.privacyDiagnostics => _SettingsArea.system,
  };

  String get slug => switch (this) {
    _SettingsSection.themeDisplay => 'theme-display',
    _SettingsSection.languageTitles => 'language-titles',
    _SettingsSection.displayOptions => 'display-options',
    _SettingsSection.inputFeedback => 'input-feedback',
    _SettingsSection.homeShelves => 'home-shelves',
    _SettingsSection.navigation => 'navigation',
    _SettingsSection.closedCaptions => 'closed-captions',
    _SettingsSection.playerControls => 'player-controls',
    _SettingsSection.debridStreaming => 'debrid-streaming',
    _SettingsSection.sourcesStreamOrder => 'sources-stream-order',
    _SettingsSection.automaticSourceSelection => 'automatic-source-selection',
    _SettingsSection.librariesFeatures => 'libraries-features',
    _SettingsSection.streamingPrivacy => 'streaming-privacy',
    _SettingsSection.animeTracking => 'anime-tracking',
    _SettingsSection.profiles => 'profiles',
    _SettingsSection.progressNotifications => 'progress-notifications',
    _SettingsSection.discordRichPresence => 'discord-rich-presence',
    _SettingsSection.windowsControls => 'windows-controls',
    _SettingsSection.deviceSupport => 'device-support',
    _SettingsSection.appUpdates => 'app-updates',
    _SettingsSection.experimentalOptions => 'experimental-options',
    _SettingsSection.community => 'community',
    _SettingsSection.storageReset => 'storage-reset',
    _SettingsSection.aboutLegal => 'about-legal',
    _SettingsSection.privacyDiagnostics => 'privacy-diagnostics',
  };

  String get title => switch (this) {
    _SettingsSection.themeDisplay => 'Theme & display',
    _SettingsSection.languageTitles => 'Language & titles',
    _SettingsSection.displayOptions => 'Display options',
    _SettingsSection.inputFeedback => 'Input & feedback',
    _SettingsSection.homeShelves => 'Home shelves',
    _SettingsSection.navigation => 'Navigation',
    _SettingsSection.closedCaptions => 'Closed captions',
    _SettingsSection.playerControls => 'Player controls',
    _SettingsSection.debridStreaming => 'Debrid streaming',
    _SettingsSection.sourcesStreamOrder => 'Sources & stream order',
    _SettingsSection.automaticSourceSelection => 'Automatic source selection',
    _SettingsSection.librariesFeatures => 'Libraries & features',
    _SettingsSection.streamingPrivacy => 'Streaming privacy',
    _SettingsSection.animeTracking => 'Anime tracking',
    _SettingsSection.profiles => 'Profiles',
    _SettingsSection.progressNotifications => 'Progress & notifications',
    _SettingsSection.discordRichPresence => 'Discord Rich Presence',
    _SettingsSection.windowsControls => 'Windows controls',
    _SettingsSection.deviceSupport => 'Device & support',
    _SettingsSection.appUpdates => 'App updates',
    _SettingsSection.experimentalOptions => 'Experimental options',
    _SettingsSection.community => 'Community',
    _SettingsSection.storageReset => 'Storage & reset',
    _SettingsSection.aboutLegal => 'About & legal',
    _SettingsSection.privacyDiagnostics => 'Privacy & diagnostics',
  };

  List<String> get searchLabels => switch (this) {
    _SettingsSection.themeDisplay => const [
      'Theme & display',
      'Theme Studio',
      'Display Studio',
      'Interface scale',
      'Thumbnail size',
      'Content density',
      'Layout style',
      'Navigation size',
      'Default landing page',
      'Card details',
      'Menu order',
      'Home shelves',
      'Reset appearance and navigation',
      'Poster metadata',
      'Featured hero',
      'Colors',
      'Appearance',
    ],
    _SettingsSection.languageTitles => const [
      'Language & titles',
      'App language',
      'Title language',
      'Show title style',
    ],
    _SettingsSection.displayOptions => const [
      'Display options',
      'Interface scale',
      'Content density',
      'Thumbnail size',
      'Layout style',
      'Default landing page',
      'Card details',
    ],
    _SettingsSection.inputFeedback => const [
      'Input & feedback',
      'On-screen keyboard',
      'Built-in keyboard',
      'Device keyboard',
      'Controllers',
      'Gamepad',
      'Xbox',
      'PlayStation',
      'Switch controller',
      'Navigation sounds',
      'Click sounds',
    ],
    _SettingsSection.homeShelves => const [
      'Home shelves',
      'Continue watching',
      'Watch history',
      'Recently released',
      'Latest releases on Home',
      'Suggestions',
      'My lists',
      'Trending now',
      'Plan to watch',
      'Airing soon',
      'Recently completed',
    ],
    _SettingsSection.navigation => const [
      'Navigation',
      'Navigation size',
      'Menu order',
      'Reset appearance and navigation',
      'Settings placement',
      'Home',
      'Search',
      'My List',
      'Discover',
      'Calendar',
      'Watch Party',
      'Downloads',
    ],
    _SettingsSection.closedCaptions => const [
      'Closed captions',
      'Caption Studio',
      'Subtitles',
      'Preferred CC',
      'Preferred subtitle language',
      'Default CC language',
      'Caption language',
      'Caption default',
      'Captions on',
      'Captions off',
      'Text color',
      'Caption background',
      'Text size',
    ],
    _SettingsSection.playerControls => const [
      'Player controls',
      'Default player',
      'MPV',
      'Media3',
      'Media3 SurfaceView',
      'SurfaceView',
      'TextureView',
      'Video rendering',
      'ExoPlayer',
      'Built-in player',
      'Preferred audio',
      'Preferred audio language',
      'Default audio language',
      'Open externally',
      'Rewind',
      'Fast-forward',
      'Auto-skip intros',
      'Auto-skip outros',
      'Filler episode labels',
    ],
    _SettingsSection.debridStreaming => const [
      'Debrid streaming',
      'Debrid provider',
      'Real-Debrid',
      'TorBox',
      'AllDebrid',
      'Premiumize',
      'Connect debrid',
    ],
    _SettingsSection.sourcesStreamOrder => const [
      'Sources & stream order',
      'Debrid streams',
      'Direct torrent',
      'Debrid sort',
      if (FeatureAvailability.webStreams) ...[
        'Web streams',
        'HTTP stream add-ons',
        'Source priority',
        'Web quality',
      ],
      if (FeatureAvailability.extensionCatalogs) 'Extension marketplace',
      if (FeatureAvailability.aniyomi) 'Aniyomi extensions',
    ],
    _SettingsSection.automaticSourceSelection => const [
      'Automatic source selection',
      'Auto-pick sources',
      'Source order',
      'Quality order',
      'Audio preference',
    ],
    _SettingsSection.librariesFeatures => const [
      'Libraries & features',
      'Local sources',
      'Jellyfin',
      'Plex',
      'Watch Party',
      if (FeatureAvailability.manga) 'Manga reader',
      'Offline downloads',
      'Download manager',
    ],
    _SettingsSection.streamingPrivacy => const [
      'Streaming privacy',
      'Privacy',
      'Playback privacy',
      'Direct peer torrents',
    ],
    _SettingsSection.animeTracking => const [
      'Anime tracking',
      'Anime-list provider',
      'AniList',
      'MyAnimeList',
      'MAL',
      'Kitsu',
      'SIMKL',
      'Connect tracker',
    ],
    _SettingsSection.profiles => const [
      'Profiles',
      'Local profiles',
      'Manage viewers',
      'Profile switcher',
    ],
    _SettingsSection.progressNotifications => const [
      'Progress & notifications',
      'Episode progress',
      'Tracking threshold',
      'Sub alerts',
      'Simulcast alerts',
      'Dub alerts',
      'Notifications',
    ],
    _SettingsSection.discordRichPresence => const [
      'Discord Rich Presence',
      'Discord',
      'Activity status',
      'Link Discord',
    ],
    _SettingsSection.deviceSupport => const [
      'Device & support',
      'Run setup again',
      'Device calibration',
      'Setup',
    ],
    _SettingsSection.windowsControls => const [
      'Windows controls',
      'Keyboard shortcuts',
      'Remap keys',
      'Hotkeys',
      'Interface size',
      'Background downloads',
      'Close to tray',
    ],
    _SettingsSection.appUpdates => const [
      'App updates',
      'Automatic updates',
      'Check for updates',
      'Update channel',
      'Release history',
      'Downgrade',
    ],
    _SettingsSection.experimentalOptions => const [
      'Experimental options',
      'Build switching',
      'Install test APK',
      'Downloader code',
    ],
    _SettingsSection.community => const [
      'Community',
      'TetoTV Discord',
      'Support',
      'Donate',
    ],
    _SettingsSection.storageReset => const [
      'Storage & reset',
      'Clear cache',
      'Reset app',
      'First-time setup',
      'Backup & transfer',
      'Export settings',
      'Import backup',
    ],
    _SettingsSection.aboutLegal => const [
      'About & legal',
      'Privacy policy',
      'Open-source licenses',
      'Third-party notices',
      'Attribution',
    ],
    _SettingsSection.privacyDiagnostics => const [
      'Privacy & diagnostics',
      'Diagnostics',
      'Automatic crash reports',
      'Anonymous crash reports',
      'Anonymous live count',
      'Telemetry',
      'Usage reporting',
    ],
  };
}

class _SettingsSearchMatch {
  const _SettingsSearchMatch({
    required this.section,
    required this.matchedLabel,
    required this.score,
  });

  final _SettingsSection section;
  final String matchedLabel;
  final int score;
}

String _normalizeSettingsSearchText(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[\s\-_&/]+'), ' ').trim();

String _settingsSearchResultSlug(String value) =>
    _normalizeSettingsSearchText(value).replaceAll(' ', '-');

String _settingsSearchResultKey(_SettingsSearchMatch match) =>
    'settings-search-result-${match.section.slug}-'
    '${_settingsSearchResultSlug(match.matchedLabel)}';

enum _CustomizationSection {
  homeShelves,
  display,
  homeNavigation,
  inputFeedback,
  closedCaptions,
  playerControls,
}

enum _AutoPickPrioritySection { source, quality }

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({
    this.openTracking = false,
    this.openAccounts = false,
    this.autofocusNavigation = false,
    super.key,
  });

  /// Opens Settings directly on the tracker profile controls. The regular
  /// Settings entry point keeps the default Customize area.
  final bool openTracking;
  final bool openAccounts;

  /// Focuses the shared TV navigation rail when this screen was selected from
  /// that rail. Direct routes continue to enter the active Settings tab.
  final bool autofocusNavigation;

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  late _SettingsArea _activeArea;
  final _torBoxTokenController = TextEditingController();
  final _allDebridTokenController = TextEditingController();
  final _premiumizeTokenController = TextEditingController();
  final _settingsSearchController = TextEditingController();
  final _settingsSearchFocus = FocusNode(debugLabel: 'accounts.search');
  final _keyboardShortcutsFocus = FocusNode(
    debugLabel: 'accounts.keyboard-shortcuts',
  );
  final _settingsToggleAllFocus = FocusNode(
    debugLabel: 'accounts.sections.toggle-all',
  );
  late final List<FocusNode> _settingsSearchResultFocusNodes = List.generate(
    6,
    (index) => FocusNode(debugLabel: 'accounts.search.result.$index'),
  );
  late final Map<_SettingsSection, FocusNode> _settingsSectionFocusNodes = {
    for (final section in _SettingsSection.values)
      section: FocusNode(
        debugLabel: 'accounts.settings-section.${section.slug}',
      ),
  };
  final Set<_SettingsSection> _expandedSettingsSections = {
    ..._SettingsSection.values,
  };
  bool _settingsSearchResultsVisible = false;
  bool _settingsSearchEditing = false;
  final _backFocus = FocusNode(debugLabel: 'accounts.back');
  final _contentFocus = FocusNode(debugLabel: 'accounts.content');
  final _titleLanguageFocus = FocusNode(debugLabel: 'accounts.title-language');
  final _interfaceLanguageFocus = FocusNode(
    debugLabel: 'accounts.app-language',
  );
  final _showTitleStyleFocus = FocusNode(
    debugLabel: 'accounts.show-title-style',
  );
  final _debridProviderFocus = FocusNode(
    debugLabel: 'accounts.debrid.provider',
  );
  final _trackingProviderFocus = FocusNode(
    debugLabel: 'accounts.tracking.provider',
  );
  final _trackingThresholdFocus = FocusNode(
    debugLabel: 'accounts.tracking.update-threshold',
  );
  final _subEpisodeNotificationsFocus = FocusNode(
    debugLabel: 'accounts.tracking.sub-notifications',
  );
  final _dubEpisodeNotificationsFocus = FocusNode(
    debugLabel: 'accounts.tracking.dub-notifications',
  );
  final _localProfilesFocus = FocusNode(
    debugLabel: 'accounts.tracking.local-profiles',
  );
  final _debridStreamsFocus = FocusNode(
    debugLabel: 'accounts.streaming.debrid',
  );
  final _webStreamsFocus = FocusNode(debugLabel: 'accounts.streaming.web');
  final _directTorrentFocus = FocusNode(
    debugLabel: 'accounts.streaming.direct-torrent',
  );
  final _marketplaceFocus = FocusNode(
    debugLabel: 'accounts.streaming.marketplace',
  );
  final _debridSortFocus = FocusNode(
    debugLabel: 'accounts.streaming.debrid-sort',
  );
  final _sourcePriorityFocus = FocusNode(
    debugLabel: 'accounts.streaming.source-priority',
  );
  final _webQualityFocus = FocusNode(
    debugLabel: 'accounts.streaming.web-quality',
  );
  final _autoPickEnabledFocus = FocusNode(
    debugLabel: 'accounts.streaming.auto-pick-enabled',
  );
  final _autoPickSourceFocus = FocusNode(
    debugLabel: 'accounts.streaming.auto-pick-source',
  );
  final _autoPickQualityFocus = FocusNode(
    debugLabel: 'accounts.streaming.auto-pick-quality',
  );
  final _autoPickAudioFocus = FocusNode(
    debugLabel: 'accounts.streaming.auto-pick-audio',
  );
  final _localMediaFocus = FocusNode(
    debugLabel: 'accounts.streaming.local-media',
  );
  final _offlineDownloadsFocus = FocusNode(
    debugLabel: 'accounts.streaming.offline-downloads',
  );
  final _downloadManagerFocus = FocusNode(
    debugLabel: 'accounts.streaming.download-manager',
  );
  final _watchTogetherFocus = FocusNode(
    debugLabel: 'accounts.streaming.watch-together',
  );
  final _mangaReaderFocus = FocusNode(
    debugLabel: 'accounts.streaming.manga-reader',
  );
  final _customizationFocus = FocusNode(
    debugLabel: 'accounts.customization.first',
  );
  final _displaySectionFocus = FocusNode(
    debugLabel: 'accounts.section.display',
  );
  final _cardDetailsFocus = FocusNode(
    debugLabel: 'accounts.customization.display.card-details',
  );
  final _homeNavigationSectionFocus = FocusNode(
    debugLabel: 'accounts.section.home-navigation',
  );
  final _featuredHomeContentFocus = FocusNode(
    debugLabel: 'accounts.customization.home-content.featured',
  );
  final _posterMetadataFocus = FocusNode(
    debugLabel: 'accounts.customization.home-content.poster-metadata',
  );
  final _navigationSizeFocus = FocusNode(
    debugLabel: 'accounts.customization.navigation-size',
  );
  final _menuOrderFocus = FocusNode(
    debugLabel: 'accounts.customization.menu-order',
  );
  final _inputFeedbackSectionFocus = FocusNode(
    debugLabel: 'accounts.section.input-feedback',
  );
  final _clickSoundsFocus = FocusNode(
    debugLabel: 'accounts.customization.input.click-sounds',
  );
  final _closedCaptionsSectionFocus = FocusNode(
    debugLabel: 'accounts.section.closed-captions',
  );
  final _preferredCaptionsFocus = FocusNode(
    debugLabel: 'accounts.captions.preference',
  );
  final _preferredCaptionLanguageFocus = FocusNode(
    debugLabel: 'accounts.captions.language',
  );
  final _captionTextColorFocus = FocusNode(
    debugLabel: 'accounts.captions.text-color',
  );
  final _captionTextSizeFocus = FocusNode(
    debugLabel: 'accounts.captions.text-size',
  );
  final _playerControlsSectionFocus = FocusNode(
    debugLabel: 'accounts.section.player-controls',
  );
  final _media3SurfaceViewFocus = FocusNode(
    debugLabel: 'accounts.playback.media3-surface-view',
  );
  final _fillerIndicatorsFocus = FocusNode(
    debugLabel: 'accounts.playback.filler-indicators',
  );
  final _customizationResetFocus = FocusNode(
    debugLabel: 'accounts.customization.reset',
  );
  final _setupFocus = FocusNode(debugLabel: 'accounts.system.setup');
  final _calibrationFocus = FocusNode(
    debugLabel: 'accounts.system.calibration',
  );
  final _diagnosticsFocus = FocusNode(
    debugLabel: 'accounts.system.diagnostics',
  );
  final _experimentalFeaturesFocus = FocusNode(
    debugLabel: 'accounts.system.experimental-features',
  );
  final _testApkFocus = FocusNode(debugLabel: 'accounts.system.test-apk');
  final _backupTransferFocus = FocusNode(
    debugLabel: 'accounts.system.backup-transfer',
  );
  final _debridConnectFocus = FocusNode(debugLabel: 'accounts.debrid.connect');
  final _tokenFocus = FocusNode(debugLabel: 'accounts.debrid.token');
  final _tokenSaveFocus = FocusNode(debugLabel: 'accounts.debrid.save');
  final _torBoxActionFocus = FocusNode(debugLabel: 'accounts.torbox.action');
  final _torBoxTokenFocus = FocusNode(debugLabel: 'accounts.torbox.token');
  final _torBoxSaveFocus = FocusNode(debugLabel: 'accounts.torbox.save');
  final _allDebridActionFocus = FocusNode(
    debugLabel: 'accounts.alldebrid.action',
  );
  final _allDebridTokenFocus = FocusNode(
    debugLabel: 'accounts.alldebrid.token',
  );
  final _allDebridSaveFocus = FocusNode(debugLabel: 'accounts.alldebrid.save');
  final _premiumizeActionFocus = FocusNode(
    debugLabel: 'accounts.premiumize.action',
  );
  final _premiumizeTokenFocus = FocusNode(
    debugLabel: 'accounts.premiumize.token',
  );
  final _premiumizeSaveFocus = FocusNode(
    debugLabel: 'accounts.premiumize.save',
  );
  final _anilistFocus = FocusNode(debugLabel: 'accounts.anilist');
  final _malFocus = FocusNode(debugLabel: 'accounts.myanimelist');
  final _kitsuFocus = FocusNode(debugLabel: 'accounts.kitsu');
  final _simklFocus = FocusNode(debugLabel: 'accounts.simkl');
  final _trackingDisconnectFocus = FocusNode(
    debugLabel: 'accounts.tracking.disconnect',
  );
  final _anilistTokenFocus = FocusNode(debugLabel: 'accounts.anilist.token');
  final _anilistSaveFocus = FocusNode(debugLabel: 'accounts.anilist.save');
  final _malTokenFocus = FocusNode(debugLabel: 'accounts.myanimelist.token');
  final _malSaveFocus = FocusNode(debugLabel: 'accounts.myanimelist.save');
  final _automaticUpdatesFocus = FocusNode(
    debugLabel: 'accounts.updates.automatic',
  );
  final _checkUpdatesFocus = FocusNode(debugLabel: 'accounts.updates.check');
  final _updateChannelFocus = FocusNode(debugLabel: 'accounts.updates.channel');
  final _releaseHistoryFocus = FocusNode(
    debugLabel: 'accounts.updates.release-history',
  );
  final _discordFocus = FocusNode(debugLabel: 'accounts.system.discord');
  final _discordQrFocus = FocusNode(debugLabel: 'accounts.system.discord-qr');
  final _discordPresenceFocus = FocusNode(
    debugLabel: 'accounts.system.discord-presence',
  );
  final _discordDisconnectFocus = FocusNode(
    debugLabel: 'accounts.system.discord-unlink',
  );
  final _donateFocus = FocusNode(debugLabel: 'accounts.system.donate');
  final _donationQrFocus = FocusNode(debugLabel: 'accounts.system.donation-qr');
  final _clearCacheFocus = FocusNode(debugLabel: 'accounts.system.clear-cache');
  final _resetAppFocus = FocusNode(debugLabel: 'accounts.system.reset-app');
  final _privacyFocus = FocusNode(debugLabel: 'accounts.system.privacy');
  final _legalFocus = FocusNode(debugLabel: 'accounts.system.legal');
  final _anonymousCrashReportingFocus = FocusNode(
    debugLabel: 'accounts.system.anonymous-crash-reports',
  );
  final _anonymousUsageCountFocus = FocusNode(
    debugLabel: 'accounts.system.anonymous-live-count',
  );
  final _areaFocusNodes = {
    for (final area in _SettingsArea.values)
      area: FocusNode(debugLabel: 'accounts.area.${area.name}'),
  };
  final _shelfFocusNodes = {
    for (final shelf in HomeShelf.values)
      shelf: FocusNode(debugLabel: 'accounts.shelf.${shelf.name}'),
  };
  final _topNavigationRowFocusNodes = {
    for (final destination in TopNavigationDestination.values)
      destination: FocusNode(
        debugLabel: 'accounts.customization.navigation.${destination.name}',
      ),
  };
  final _menuOrderDialogFocusNodes = {
    for (final destination in TopNavigationDestination.values)
      destination: FocusNode(
        debugLabel: 'accounts.customization.menu-order.${destination.name}',
      ),
  };
  final _directionalRepeatGate = TvDirectionalRepeatGate(
    repeatInterval: const Duration(milliseconds: 92),
  );
  final _settingsScrollController = ScrollController();
  // Incremented for every accepted D-pad event so delayed reveals from an
  // earlier move cannot scroll the list after focus has already moved on.
  int _settingsRevealGeneration = 0;
  // Own the whole screen, including its rail/header. A route/platform handoff
  // can leave primary focus on a scope after widget autofocus has already run.
  final _settingsScreenFocusScope = FocusScopeNode(
    debugLabel: 'accounts.screen',
  );
  bool _settingsFocusRecoveryScheduled = false;
  // TV settings are rendered as one vertical list. Keep that list in its own
  // focus scope so Flutter's fallback traversal cannot escape into the app
  // rail when a row does not have an explicit directional mapping.
  final _settingsListFocusScope = FocusScopeNode(
    debugLabel: 'accounts.settings-list',
    skipTraversal: true,
    traversalEdgeBehavior: TraversalEdgeBehavior.stop,
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.stop,
  );
  final Set<_CustomizationSection> _expandedCustomizationSections = {};
  final Set<_AutoPickPrioritySection> _expandedAutoPickPrioritySections = {
    _AutoPickPrioritySection.source,
    _AutoPickPrioritySection.quality,
  };
  late final Map<AutoPickSourcePriority, FocusNode>
  _autoPickSourceRowFocusNodes = {
    for (final value in AutoPickSourcePriority.values)
      value: FocusNode(
        debugLabel: 'accounts.streaming.auto-pick-source.${value.name}',
      ),
  };
  late final Map<AutoPickQuality, FocusNode> _autoPickQualityRowFocusNodes = {
    for (final value in AutoPickQuality.values)
      value: FocusNode(
        debugLabel: 'accounts.streaming.auto-pick-quality.${value.name}',
      ),
  };
  void _setCustomizationSectionExpanded(
    _CustomizationSection section,
    bool expanded,
  ) {
    setState(() {
      if (expanded) {
        _expandedCustomizationSections.add(section);
      } else {
        _expandedCustomizationSections.remove(section);
      }
    });
    _recordCustomizationSectionToggle(
      section: switch (section) {
        _CustomizationSection.homeShelves => 'home-shelves',
        _CustomizationSection.display => 'display',
        _CustomizationSection.homeNavigation => 'home-navigation',
        _CustomizationSection.inputFeedback => 'input-feedback',
        _CustomizationSection.closedCaptions => 'closed-captions',
        _CustomizationSection.playerControls => 'player-controls',
      },
      expanded: expanded,
    );
  }

  void _setAutoPickPrioritySectionExpanded(
    _AutoPickPrioritySection section,
    bool expanded,
  ) {
    setState(() {
      if (expanded) {
        _expandedAutoPickPrioritySections.add(section);
      } else {
        _expandedAutoPickPrioritySections.remove(section);
      }
    });
  }

  void _recordCustomizationSectionToggle({
    required String section,
    required bool expanded,
  }) {
    unawaited(
      TetoTvDatabase.instance.recordDiagnosticEvent(
        category: 'settings',
        message: 'customize-section-toggle',
        details: {
          'section': section,
          'state': expanded ? 'expanded' : 'collapsed',
        },
      ),
    );
  }

  List<_SettingsSection> _sectionsForArea(_SettingsArea area) => [
    for (final section in _SettingsSection.values)
      if (section.area == area &&
          (section != _SettingsSection.windowsControls ||
              PlatformCapabilities.windows) &&
          section != _SettingsSection.displayOptions &&
          section != _SettingsSection.homeShelves &&
          section != _SettingsSection.navigation)
        section,
  ];

  bool get _allActiveSettingsSectionsExpanded =>
      _sectionsForArea(_activeArea).every(_expandedSettingsSections.contains);

  void _setSettingsSectionExpanded(_SettingsSection section, bool expanded) {
    setState(() {
      if (expanded) {
        _expandedSettingsSections.add(section);
      } else {
        _expandedSettingsSections.remove(section);
      }
    });
  }

  void _toggleAllSettingsSections() {
    final sections = _sectionsForArea(_activeArea);
    final collapse = sections.every(_expandedSettingsSections.contains);
    setState(() {
      if (collapse) {
        _expandedSettingsSections.removeAll(sections);
      } else {
        _expandedSettingsSections.addAll(sections);
      }
    });
  }

  bool _settingsSearchLabelIsAvailable(_SettingsSection section, String label) {
    if (section == _SettingsSection.windowsControls &&
        !PlatformCapabilities.windows) {
      return false;
    }
    final normalized = _normalizeSettingsSearchText(label);
    if (section == _SettingsSection.inputFeedback &&
        const {
          'keyboard shortcuts',
          'remap keys',
          'hotkeys',
        }.contains(normalized) &&
        !PlatformCapabilities.windows) {
      return false;
    }
    final preferences = ref.read(settingsPreferencesProvider);
    if (section == _SettingsSection.automaticSourceSelection &&
        const {
          'source order',
          'quality order',
          'audio preference',
        }.contains(normalized)) {
      return preferences.autoPickSourceEnabled;
    }
    if (section == _SettingsSection.librariesFeatures &&
        normalized == 'download manager') {
      return preferences.offlineDownloadsEnabled;
    }
    if (section == _SettingsSection.appUpdates &&
        normalized == 'release history') {
      return ref.read(appUpdateControllerProvider).developerMode;
    }
    if (section == _SettingsSection.privacyDiagnostics &&
        normalized == 'anonymous live count') {
      return ref.read(isInstalledBetaBuildProvider);
    }
    return true;
  }

  List<_SettingsSearchMatch> get _settingsSearchMatches {
    final query = _normalizeSettingsSearchText(_settingsSearchController.text);
    if (query.isEmpty) return const [];
    final queryWords = query.split(' ').where((word) => word.isNotEmpty);
    final matches = <_SettingsSearchMatch>[];
    for (final section in _SettingsSection.values) {
      if (section == _SettingsSection.displayOptions ||
          section == _SettingsSection.homeShelves ||
          section == _SettingsSection.navigation) {
        continue;
      }
      _SettingsSearchMatch? best;
      for (final label in section.searchLabels) {
        if (!_settingsSearchLabelIsAvailable(section, label)) continue;
        final normalizedLabel = _normalizeSettingsSearchText(label);
        final searchable =
            '$normalizedLabel ${section.area.label.toLowerCase()} '
            '${_normalizeSettingsSearchText(context.tr(label))} '
            '${_normalizeSettingsSearchText(context.tr(section.area.label))}';
        if (!queryWords.every(searchable.contains)) continue;
        final score = normalizedLabel == query
            ? 0
            : normalizedLabel.startsWith(query)
            ? 1
            : section.title == label
            ? 2
            : 3;
        final candidate = _SettingsSearchMatch(
          section: section,
          matchedLabel: label,
          score: score,
        );
        if (best == null ||
            candidate.score < best.score ||
            (candidate.score == best.score &&
                candidate.matchedLabel.length < best.matchedLabel.length)) {
          best = candidate;
        }
      }
      if (best != null) matches.add(best);
    }
    matches.sort((left, right) {
      final byScore = left.score.compareTo(right.score);
      if (byScore != 0) return byScore;
      final byArea = left.section.area.index.compareTo(
        right.section.area.index,
      );
      if (byArea != 0) return byArea;
      return left.section.index.compareTo(right.section.index);
    });
    return matches.take(_settingsSearchResultFocusNodes.length).toList();
  }

  void _handleSettingsSearchChanged(String value) {
    // Rebuild for every query, not only when the empty/non-empty state flips;
    // otherwise results would remain frozen after the first typed term.
    setState(() => _settingsSearchResultsVisible = value.trim().isNotEmpty);
  }

  void _handleSettingsSearchEditingChanged(bool editing) {
    if (_settingsSearchEditing == editing) return;
    setState(() => _settingsSearchEditing = editing);
  }

  void _exitSettingsSearchHeaderDown() {
    // Key-up is delivered to the newly focused content subtree, while the
    // matching key-down was handled by the fixed header outside that subtree.
    // Reset the content gate so its next D-pad direction is never mistaken
    // for a held packet.
    _directionalRepeatGate.reset();
    if (_settingsSearchResultsVisible ||
        _settingsSearchController.text.isNotEmpty) {
      _settingsSearchController.clear();
      setState(() => _settingsSearchResultsVisible = false);
    }
    requestTvFocusAndReveal(_areaFocusNodes[_activeArea]!);
  }

  void _scrollSettingsToTop() {
    _settingsRevealGeneration++;

    void jumpIfReady() {
      if (!mounted || !_settingsScrollController.hasClients) return;
      final position = _settingsScrollController.position;
      if ((position.pixels - position.minScrollExtent).abs() > .5) {
        position.jumpTo(position.minScrollExtent);
      }
    }

    jumpIfReady();
    // Area changes rebuild the list. Repeat after layout so selecting the
    // active Settings destination or tab always restores the fixed tools.
    WidgetsBinding.instance.addPostFrameCallback((_) => jumpIfReady());
  }

  void _restoreSettingsHeaderAndFocusSearch() {
    _scrollSettingsToTop();

    void requestWhenMounted(int remainingFrames) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_settingsSearchFocus.context?.mounted == true &&
            _settingsSearchFocus.canRequestFocus) {
          _settingsSearchFocus.requestFocus();
          return;
        }
        if (remainingFrames > 0) {
          requestWhenMounted(remainingFrames - 1);
        } else {
          _areaFocusNodes[_activeArea]?.requestFocus();
        }
      });
    }

    // TetoTopLevelShell restores its fixed header after observing the list at
    // offset zero. Give that rebuild a frame before requesting the search
    // node, which is intentionally unmounted while the list is scrolled.
    requestWhenMounted(2);
  }

  FocusNode? _firstFocusNodeForSection(_SettingsSection section) =>
      switch (section) {
        _SettingsSection.themeDisplay => _customizationFocus,
        _SettingsSection.languageTitles => _interfaceLanguageFocus,
        _SettingsSection.displayOptions => _displaySectionFocus,
        _SettingsSection.inputFeedback => _inputFeedbackSectionFocus,
        _SettingsSection.homeShelves => null,
        _SettingsSection.navigation => _navigationSizeFocus,
        _SettingsSection.closedCaptions => _preferredCaptionsFocus,
        _SettingsSection.playerControls => _playerControlsSectionFocus,
        _SettingsSection.debridStreaming => _debridProviderFocus,
        _SettingsSection.sourcesStreamOrder => _debridStreamsFocus,
        _SettingsSection.automaticSourceSelection => _autoPickEnabledFocus,
        _SettingsSection.librariesFeatures => _localMediaFocus,
        _SettingsSection.streamingPrivacy => null,
        _SettingsSection.animeTracking => _trackingProviderFocus,
        _SettingsSection.profiles => _localProfilesFocus,
        _SettingsSection.progressNotifications => _trackingThresholdFocus,
        _SettingsSection.discordRichPresence => _discordPresenceFocus,
        _SettingsSection.windowsControls => _keyboardShortcutsFocus,
        _SettingsSection.deviceSupport => _setupFocus,
        _SettingsSection.appUpdates => _automaticUpdatesFocus,
        _SettingsSection.experimentalOptions => _experimentalFeaturesFocus,
        _SettingsSection.community => _discordQrFocus,
        _SettingsSection.storageReset => _backupTransferFocus,
        _SettingsSection.aboutLegal => _privacyFocus,
        _SettingsSection.privacyDiagnostics => _anonymousCrashReportingFocus,
      };

  FocusNode? _lastFocusNodeForSection(
    _SettingsSection section,
    SettingsPreferences preferences,
  ) {
    FocusNode? lastMounted(Iterable<FocusNode?> candidates) {
      for (final candidate in candidates) {
        if (candidate?.context?.mounted == true) return candidate;
      }
      return null;
    }

    final selectedDebridNodes = switch (preferences.debridProvider) {
      DebridService.realDebrid => <FocusNode?>[
        _tokenSaveFocus,
        _tokenFocus,
        _debridConnectFocus,
      ],
      DebridService.torBox => <FocusNode?>[
        _torBoxSaveFocus,
        _torBoxTokenFocus,
        _torBoxActionFocus,
      ],
      DebridService.allDebrid => <FocusNode?>[
        _allDebridSaveFocus,
        _allDebridTokenFocus,
        _allDebridActionFocus,
      ],
      DebridService.premiumize => <FocusNode?>[
        _premiumizeSaveFocus,
        _premiumizeTokenFocus,
        _premiumizeActionFocus,
      ],
    };
    final selectedTrackingNodes = switch (preferences.trackingProvider) {
      TrackingProvider.anilist => <FocusNode?>[
        _simklFocus,
        _anilistSaveFocus,
        _anilistTokenFocus,
        _trackingDisconnectFocus,
        _anilistFocus,
      ],
      TrackingProvider.myAnimeList => <FocusNode?>[
        _simklFocus,
        _malSaveFocus,
        _malTokenFocus,
        _trackingDisconnectFocus,
        _malFocus,
      ],
      TrackingProvider.kitsu => <FocusNode?>[
        _simklFocus,
        _trackingDisconnectFocus,
        _kitsuFocus,
      ],
      TrackingProvider.simkl => <FocusNode?>[_simklFocus],
    };
    return switch (section) {
      _SettingsSection.themeDisplay => _customizationResetFocus,
      _SettingsSection.languageTitles => _showTitleStyleFocus,
      _SettingsSection.displayOptions => _cardDetailsFocus,
      _SettingsSection.inputFeedback => _clickSoundsFocus,
      _SettingsSection.homeShelves => null,
      _SettingsSection.navigation => _customizationResetFocus,
      _SettingsSection.closedCaptions => _preferredCaptionsFocus,
      _SettingsSection.playerControls => _fillerIndicatorsFocus,
      _SettingsSection.debridStreaming => lastMounted(selectedDebridNodes),
      _SettingsSection.sourcesStreamOrder => _webQualityFocus,
      _SettingsSection.automaticSourceSelection => lastMounted([
        _autoPickAudioFocus,
        _autoPickQualityFocus,
        _autoPickSourceFocus,
        _autoPickEnabledFocus,
      ]),
      _SettingsSection.librariesFeatures => lastMounted([
        _downloadManagerFocus,
        _offlineDownloadsFocus,
        _mangaReaderFocus,
        _watchTogetherFocus,
        _localMediaFocus,
      ]),
      _SettingsSection.streamingPrivacy => null,
      _SettingsSection.animeTracking => lastMounted(selectedTrackingNodes),
      _SettingsSection.profiles => _localProfilesFocus,
      _SettingsSection.progressNotifications => _dubEpisodeNotificationsFocus,
      _SettingsSection.discordRichPresence => lastMounted([
        _discordDisconnectFocus,
        _discordPresenceFocus,
      ]),
      _SettingsSection.windowsControls => _keyboardShortcutsFocus,
      _SettingsSection.deviceSupport => _calibrationFocus,
      _SettingsSection.appUpdates => lastMounted([
        _releaseHistoryFocus,
        _updateChannelFocus,
        _checkUpdatesFocus,
        _automaticUpdatesFocus,
      ]),
      _SettingsSection.experimentalOptions => lastMounted([
        _testApkFocus,
        _experimentalFeaturesFocus,
      ]),
      _SettingsSection.community => lastMounted([
        _donateFocus,
        _donationQrFocus,
        _discordFocus,
        _discordQrFocus,
      ]),
      _SettingsSection.storageReset => _resetAppFocus,
      _SettingsSection.aboutLegal => _legalFocus,
      _SettingsSection.privacyDiagnostics => _diagnosticsFocus,
    };
  }

  FocusNode? _focusNodeForSettingsSearchMatch(_SettingsSearchMatch match) {
    final label = _normalizeSettingsSearchText(match.matchedLabel);
    final sectionHeader = _settingsSectionFocusNodes[match.section];
    if (label == _normalizeSettingsSearchText(match.section.title)) {
      return sectionHeader;
    }
    return switch (label) {
      'theme studio' || 'colors' || 'appearance' => _customizationFocus,
      'display studio' ||
      'featured hero' ||
      'interface scale' ||
      'thumbnail size' ||
      'content density' ||
      'layout style' ||
      'navigation size' ||
      'default landing page' ||
      'card details' ||
      'menu order' ||
      'home shelves' => _featuredHomeContentFocus,
      'title language' => _titleLanguageFocus,
      'app language' => _interfaceLanguageFocus,
      'show title style' => _showTitleStyleFocus,
      'poster metadata' => _featuredHomeContentFocus,
      'continue watching' ||
      'watch history' ||
      'recently released' ||
      'latest releases on home' ||
      'suggestions' ||
      'my lists' ||
      'trending now' ||
      'plan to watch' ||
      'airing soon' ||
      'recently completed' => sectionHeader,
      'on screen keyboard' ||
      'built in keyboard' ||
      'device keyboard' => _inputFeedbackSectionFocus,
      'keyboard shortcuts' ||
      'remap keys' ||
      'hotkeys' => _keyboardShortcutsFocus,
      'click sounds' => _clickSoundsFocus,
      'home' ||
      'search' ||
      'my list' ||
      'discover' ||
      'calendar' ||
      'downloads' => _menuOrderFocus,
      'watch party' =>
        match.section == _SettingsSection.librariesFeatures
            ? _watchTogetherFocus
            : _menuOrderFocus,
      'manga reader' => _mangaReaderFocus,
      'settings placement' => _featuredHomeContentFocus,
      'reset appearance and navigation' => _customizationResetFocus,
      'preferred cc' ||
      'caption studio' ||
      'caption default' ||
      'captions on' ||
      'captions off' => _preferredCaptionsFocus,
      'preferred subtitle language' ||
      'default cc language' ||
      'caption language' ||
      'text color' ||
      'caption background' ||
      'text size' => _preferredCaptionsFocus,
      'default player' => _playerControlsSectionFocus,
      'media3 surfaceview' ||
      'surfaceview' ||
      'textureview' ||
      'video rendering' => _media3SurfaceViewFocus,
      'filler episode labels' => _fillerIndicatorsFocus,
      'debrid provider' ||
      'real debrid' ||
      'torbox' ||
      'alldebrid' ||
      'premiumize' ||
      'connect debrid' => _debridProviderFocus,
      'debrid streams' => _debridStreamsFocus,
      'web streams' => _webStreamsFocus,
      'direct torrent' => _directTorrentFocus,
      'extension marketplace' || 'aniyomi extensions' => _marketplaceFocus,
      'debrid sort' => _debridSortFocus,
      'source priority' => _sourcePriorityFocus,
      'web quality' => _webQualityFocus,
      'auto pick sources' => _autoPickEnabledFocus,
      'source order' => _autoPickSourceFocus,
      'quality order' => _autoPickQualityFocus,
      'audio preference' => _autoPickAudioFocus,
      'local sources' || 'jellyfin' || 'plex' => _localMediaFocus,
      'offline downloads' => _offlineDownloadsFocus,
      'download manager' => _downloadManagerFocus,
      'anime list provider' ||
      'anilist' ||
      'myanimelist' ||
      'mal' ||
      'kitsu' ||
      'connect tracker' => _trackingProviderFocus,
      'simkl' => _simklFocus,
      'local profiles' ||
      'manage viewers' ||
      'profile switcher' => _localProfilesFocus,
      'episode progress' || 'tracking threshold' => _trackingThresholdFocus,
      'sub alerts' ||
      'simulcast alerts' ||
      'notifications' => _subEpisodeNotificationsFocus,
      'dub alerts' => _dubEpisodeNotificationsFocus,
      'discord' || 'activity status' || 'link discord' => _discordPresenceFocus,
      'run setup again' || 'setup' => _setupFocus,
      'device calibration' => _calibrationFocus,
      'diagnostics' => _diagnosticsFocus,
      'automatic updates' => _automaticUpdatesFocus,
      'check for updates' => _checkUpdatesFocus,
      'update channel' || 'downgrade' => _updateChannelFocus,
      'experimental options' ||
      'experimental features' ||
      'build switching' => _experimentalFeaturesFocus,
      'install test apk' || 'downloader code' => _testApkFocus,
      'backup & transfer' ||
      'export settings' ||
      'import backup' => _backupTransferFocus,
      'release history' => _releaseHistoryFocus,
      'tetotv discord' || 'support' => _discordFocus,
      'donate' => _donateFocus,
      'clear cache' => _clearCacheFocus,
      'reset app' || 'first time setup' => _resetAppFocus,
      'privacy policy' => _privacyFocus,
      'open source licenses' ||
      'third party notices' ||
      'attribution' => _legalFocus,
      'anonymous crash reports' || 'telemetry' => _anonymousCrashReportingFocus,
      'anonymous live count' || 'usage reporting' => _anonymousUsageCountFocus,
      // Labels without a dedicated retained FocusNode land on their exact
      // section header instead of pretending a neighboring row is the match.
      _ => sectionHeader,
    };
  }

  Future<void> _openSettingsSearchMatch(_SettingsSearchMatch match) async {
    setState(() {
      _activeArea = match.section.area;
      _expandedSettingsSections.add(match.section);
      _settingsSearchResultsVisible = false;
      _settingsSearchController.clear();
    });
    if (match.section.area == _SettingsArea.accounts) {
      unawaited(ref.read(simklAccountControllerProvider.notifier).load());
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    var target = _focusNodeForSettingsSearchMatch(match);
    if (target?.context?.mounted != true) {
      target = _settingsSectionFocusNodes[match.section];
    }
    if (target?.context?.mounted == true) {
      requestTvFocusAndReveal(target!);
    }
  }

  @override
  void initState() {
    super.initState();
    _activeArea = widget.openTracking || widget.openAccounts
        ? _SettingsArea.accounts
        : _SettingsArea.appearance;
    _settingsScreenFocusScope.addListener(_scheduleSettingsFocusRecovery);
    _settingsListFocusScope.addListener(_scheduleSettingsFocusRecovery);
    _scheduleSettingsFocusRecovery();
    if (widget.openTracking) {
      Future.microtask(
        () => ref.read(simklAccountControllerProvider.notifier).load(),
      );
    }
  }

  void _scheduleSettingsFocusRecovery() {
    if (_settingsFocusRecoveryScheduled) return;
    _settingsFocusRecoveryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _settingsFocusRecoveryScheduled = false;
      if (!mounted ||
          !ref.read(isTelevisionProvider) ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final current = FocusManager.instance.primaryFocus;
      if (current != null &&
          current is! FocusScopeNode &&
          current.context?.mounted == true &&
          current.canRequestFocus &&
          current.ancestors.contains(_settingsScreenFocusScope)) {
        // Preserve deliberate navigation, text entry, and restored selection.
        return;
      }
      final preferences = ref.read(settingsPreferencesProvider);
      final usesTvList =
          preferences.interfaceMode != InterfaceMode.phone &&
          MediaQuery.sizeOf(context).width >= 840;
      final target = usesTvList || _activeArea != _SettingsArea.appearance
          ? _areaFocusNodes[_activeArea]!
          : _customizationFocus;
      if (target.context?.mounted == true && target.canRequestFocus) {
        requestTvFocusAndReveal(target);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _setDirectTorrentEnabled(bool enabled) async {
    final controller = ref.read(settingsPreferencesProvider.notifier);
    if (!enabled) {
      await controller.setDirectTorrentStreamingEnabled(false);
      return;
    }
    final capability = await ref.read(
      directTorrentSettingsCapabilityReaderProvider,
    )();
    if (!mounted) return;
    if (!capability.supported) {
      await showTetoDialog<void>(
        context: context,
        builder: (dialogContext) => TetoDialogPanel(
          icon: Icons.devices_other_rounded,
          title: 'Direct torrent is unavailable',
          message:
              'Direct torrents require the bundled runtime on Windows x64 or a supported ARM32/ARM64 Android device. The runtime is unavailable in this build or could not be initialized.',
          actions: [
            TetoPanelAction(
              label: 'OK',
              icon: Icons.check_rounded,
              primary: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      );
      if (mounted) _directTorrentFocus.requestFocus();
      return;
    }
    final confirmed = await showTetoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const TetoConfirmationDialog(
        icon: Icons.public_rounded,
        title: 'Enable direct peer torrents?',
        message:
            'This connects directly to public torrent peers without a debrid '
            'account. Your public IP address is visible to peers and trackers, '
            'and selected episode data may upload while you watch or download. '
            'Streaming may use up to 6 GB of temporary storage; offline files '
            'remain until you delete them in Download Manager. Only access '
            'content you are legally allowed to use.',
        cancelLabel: 'Keep off',
        confirmLabel: 'Enable direct peers',
        confirmIcon: Icons.public_rounded,
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      await controller.setDirectTorrentStreamingEnabled(true);
    }
    if (mounted) _directTorrentFocus.requestFocus();
  }

  @override
  void dispose() {
    _settingsScreenFocusScope.removeListener(_scheduleSettingsFocusRecovery);
    _settingsScreenFocusScope.dispose();
    _settingsListFocusScope.removeListener(_scheduleSettingsFocusRecovery);
    _directionalRepeatGate.reset();
    _settingsRevealGeneration++;
    _settingsScrollController.dispose();
    _settingsListFocusScope.dispose();
    _torBoxTokenController.dispose();
    _allDebridTokenController.dispose();
    _premiumizeTokenController.dispose();
    _settingsSearchController.dispose();
    _settingsSearchFocus.dispose();
    _settingsToggleAllFocus.dispose();
    for (final node in _settingsSearchResultFocusNodes) {
      node.dispose();
    }
    for (final node in _settingsSectionFocusNodes.values) {
      node.dispose();
    }
    _backFocus.dispose();
    _contentFocus.dispose();
    _keyboardShortcutsFocus.dispose();
    _titleLanguageFocus.dispose();
    _interfaceLanguageFocus.dispose();
    _showTitleStyleFocus.dispose();
    _debridProviderFocus.dispose();
    _trackingProviderFocus.dispose();
    _trackingThresholdFocus.dispose();
    _subEpisodeNotificationsFocus.dispose();
    _dubEpisodeNotificationsFocus.dispose();
    _localProfilesFocus.dispose();
    _debridStreamsFocus.dispose();
    _webStreamsFocus.dispose();
    _directTorrentFocus.dispose();
    _marketplaceFocus.dispose();
    _debridSortFocus.dispose();
    _sourcePriorityFocus.dispose();
    _webQualityFocus.dispose();
    _autoPickEnabledFocus.dispose();
    _autoPickSourceFocus.dispose();
    _autoPickQualityFocus.dispose();
    _autoPickAudioFocus.dispose();
    _localMediaFocus.dispose();
    _offlineDownloadsFocus.dispose();
    _downloadManagerFocus.dispose();
    _watchTogetherFocus.dispose();
    _mangaReaderFocus.dispose();
    _customizationFocus.dispose();
    _displaySectionFocus.dispose();
    _cardDetailsFocus.dispose();
    _homeNavigationSectionFocus.dispose();
    _featuredHomeContentFocus.dispose();
    _posterMetadataFocus.dispose();
    _navigationSizeFocus.dispose();
    _menuOrderFocus.dispose();
    _inputFeedbackSectionFocus.dispose();
    _clickSoundsFocus.dispose();
    _closedCaptionsSectionFocus.dispose();
    _preferredCaptionsFocus.dispose();
    _preferredCaptionLanguageFocus.dispose();
    _captionTextColorFocus.dispose();
    _captionTextSizeFocus.dispose();
    _playerControlsSectionFocus.dispose();
    _media3SurfaceViewFocus.dispose();
    _fillerIndicatorsFocus.dispose();
    _customizationResetFocus.dispose();
    _setupFocus.dispose();
    _calibrationFocus.dispose();
    _diagnosticsFocus.dispose();
    _experimentalFeaturesFocus.dispose();
    _testApkFocus.dispose();
    _backupTransferFocus.dispose();
    _debridConnectFocus.dispose();
    _tokenFocus.dispose();
    _tokenSaveFocus.dispose();
    _torBoxActionFocus.dispose();
    _torBoxTokenFocus.dispose();
    _torBoxSaveFocus.dispose();
    _allDebridActionFocus.dispose();
    _allDebridTokenFocus.dispose();
    _allDebridSaveFocus.dispose();
    _premiumizeActionFocus.dispose();
    _premiumizeTokenFocus.dispose();
    _premiumizeSaveFocus.dispose();
    _anilistFocus.dispose();
    _malFocus.dispose();
    _kitsuFocus.dispose();
    _simklFocus.dispose();
    _trackingDisconnectFocus.dispose();
    _anilistTokenFocus.dispose();
    _anilistSaveFocus.dispose();
    _malTokenFocus.dispose();
    _malSaveFocus.dispose();
    _automaticUpdatesFocus.dispose();
    _checkUpdatesFocus.dispose();
    _updateChannelFocus.dispose();
    _releaseHistoryFocus.dispose();
    _discordFocus.dispose();
    _discordQrFocus.dispose();
    _discordPresenceFocus.dispose();
    _discordDisconnectFocus.dispose();
    _donateFocus.dispose();
    _donationQrFocus.dispose();
    _clearCacheFocus.dispose();
    _resetAppFocus.dispose();
    _privacyFocus.dispose();
    _legalFocus.dispose();
    _anonymousCrashReportingFocus.dispose();
    _anonymousUsageCountFocus.dispose();
    for (final node in _areaFocusNodes.values) {
      node.dispose();
    }
    for (final node in _shelfFocusNodes.values) {
      node.dispose();
    }
    for (final node in _topNavigationRowFocusNodes.values) {
      node.dispose();
    }
    for (final node in _menuOrderDialogFocusNodes.values) {
      node.dispose();
    }
    for (final node in _autoPickSourceRowFocusNodes.values) {
      node.dispose();
    }
    for (final node in _autoPickQualityRowFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handleKey(
    FocusNode _,
    KeyEvent event, {
    TetoTopLevelLayout? layout,
  }) {
    final key = event.logicalKey;
    final directional =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!directional) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _directionalRepeatGate.accept(event);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    if (!_directionalRepeatGate.accept(event)) {
      return KeyEventResult.handled;
    }
    final current = FocusManager.instance.primaryFocus;
    final tvListLayout = layout?.usesTvRail == true;
    // Stop a previous TV-list reveal before handling this packet. Without
    // this, a held D-pad can leave an old ensureVisible animation driving the
    // viewport toward a stale target. The generation invalidates callbacks
    // already queued for that target as well.
    final revealGeneration = ++_settingsRevealGeneration;
    if (tvListLayout && _settingsScrollController.hasClients) {
      final position = _settingsScrollController.position;
      if (position.isScrollingNotifier.value) {
        // jumpTo cancels Driven/Ballistic activities through the public
        // ScrollPosition API while preserving the current offset.
        position.jumpTo(position.pixels);
      }
    }
    bool focusNodeIsMounted(FocusNode node) => node.context?.mounted ?? false;
    final preferences = ref.read(settingsPreferencesProvider);
    final selectedDebridAction = switch (preferences.debridProvider) {
      DebridService.realDebrid => _debridConnectFocus,
      DebridService.torBox => _torBoxActionFocus,
      DebridService.allDebrid => _allDebridActionFocus,
      DebridService.premiumize => _premiumizeActionFocus,
    };
    final selectedDebridToken = switch (preferences.debridProvider) {
      DebridService.realDebrid => _tokenFocus,
      DebridService.torBox => _torBoxTokenFocus,
      DebridService.allDebrid => _allDebridTokenFocus,
      DebridService.premiumize => _premiumizeTokenFocus,
    };
    final selectedDebridLast = switch (preferences.debridProvider) {
      DebridService.realDebrid => _tokenSaveFocus,
      DebridService.torBox => _torBoxSaveFocus,
      DebridService.allDebrid => _allDebridSaveFocus,
      DebridService.premiumize => _premiumizeSaveFocus,
    };
    final selectedTrackingAction = switch (preferences.trackingProvider) {
      TrackingProvider.anilist => _anilistFocus,
      TrackingProvider.myAnimeList => _malFocus,
      TrackingProvider.kitsu => _kitsuFocus,
      TrackingProvider.simkl => _simklFocus,
    };
    FocusNode? target;
    final topNavigationNodes = [
      for (final destination in preferences.topNavigationOrder.where(
        (destination) =>
            (FeatureAvailability.manga ||
                destination != TopNavigationDestination.manga) &&
            (preferences.offlineDownloadsEnabled ||
                destination != TopNavigationDestination.downloads),
      ))
        _topNavigationRowFocusNodes[destination]!,
    ];
    final topNavigationIndex = current == null
        ? -1
        : topNavigationNodes.indexOf(current);
    final autoPickSourceNodes = [
      for (final value in preferences.autoPickSourcePriority)
        if (FeatureAvailability.webStreams ||
            value != AutoPickSourcePriority.web)
          _autoPickSourceRowFocusNodes[value]!,
    ];
    final autoPickQualityNodes = [
      for (final value in preferences.autoPickQualityPriority)
        _autoPickQualityRowFocusNodes[value]!,
    ];
    final autoPickSourceIndex = current == null
        ? -1
        : autoPickSourceNodes.indexOf(current);
    final autoPickQualityIndex = current == null
        ? -1
        : autoPickQualityNodes.indexOf(current);
    final areaNodes = [
      for (final area in _SettingsArea.values) _areaFocusNodes[area]!,
    ];
    final areaIndex = current == null ? -1 : areaNodes.indexOf(current);
    final activeSections = _sectionsForArea(_activeArea);
    final activeSectionNodes = [
      for (final section in activeSections)
        _settingsSectionFocusNodes[section]!,
    ];
    final activeSectionIndex = current == null
        ? -1
        : activeSectionNodes.indexOf(current);
    final activeSectionFirstContentNodes = [
      for (final section in activeSections) _firstFocusNodeForSection(section),
    ];
    final firstContentSectionIndex = current == null
        ? -1
        : activeSectionFirstContentNodes.indexOf(current);
    final activeSectionLastContentNodes = [
      for (final section in activeSections)
        _lastFocusNodeForSection(section, preferences),
    ];
    final lastContentSectionIndex = current == null
        ? -1
        : activeSectionLastContentNodes.indexOf(current);
    final leftEdgeNodes = <FocusNode>{
      areaNodes.first,
      ...activeSectionNodes,
      _displaySectionFocus,
      _cardDetailsFocus,
      _homeNavigationSectionFocus,
      ...topNavigationNodes,
      _inputFeedbackSectionFocus,
      _keyboardShortcutsFocus,
      _clickSoundsFocus,
      _closedCaptionsSectionFocus,
      _preferredCaptionsFocus,
      _preferredCaptionLanguageFocus,
      _captionTextColorFocus,
      _captionTextSizeFocus,
      _playerControlsSectionFocus,
      _media3SurfaceViewFocus,
      _customizationResetFocus,
      _customizationFocus,
      _interfaceLanguageFocus,
      _titleLanguageFocus,
      _showTitleStyleFocus,
      _navigationSizeFocus,
      _menuOrderFocus,
      _customizationResetFocus,
      _debridProviderFocus,
      selectedDebridAction,
      selectedDebridToken,
      selectedDebridLast,
      _debridStreamsFocus,
      _marketplaceFocus,
      _debridSortFocus,
      _sourcePriorityFocus,
      _webQualityFocus,
      _autoPickEnabledFocus,
      _autoPickSourceFocus,
      _autoPickQualityFocus,
      ...autoPickSourceNodes,
      ...autoPickQualityNodes,
      _autoPickAudioFocus,
      _localMediaFocus,
      _offlineDownloadsFocus,
      _watchTogetherFocus,
      _mangaReaderFocus,
      _trackingProviderFocus,
      selectedTrackingAction,
      _trackingDisconnectFocus,
      _anilistTokenFocus,
      _anilistSaveFocus,
      _malTokenFocus,
      _malSaveFocus,
      _kitsuFocus,
      _simklFocus,
      _localProfilesFocus,
      _trackingThresholdFocus,
      _subEpisodeNotificationsFocus,
      _setupFocus,
      _automaticUpdatesFocus,
      _updateChannelFocus,
      _releaseHistoryFocus,
      _experimentalFeaturesFocus,
      _testApkFocus,
      _backupTransferFocus,
      _discordPresenceFocus,
      _discordQrFocus,
      _discordFocus,
      _donationQrFocus,
      _donateFocus,
      _clearCacheFocus,
      _privacyFocus,
      _anonymousCrashReportingFocus,
      _anonymousUsageCountFocus,
    };
    if (tvListLayout) {
      leftEdgeNodes.addAll({
        _featuredHomeContentFocus,
        _webStreamsFocus,
        _directTorrentFocus,
        _dubEpisodeNotificationsFocus,
        _discordDisconnectFocus,
        _calibrationFocus,
        _diagnosticsFocus,
        _checkUpdatesFocus,
        _resetAppFocus,
        _legalFocus,
      });
    }
    if (key == LogicalKeyboardKey.arrowLeft &&
        layout?.usesSideNavigation != true &&
        leftEdgeNodes.contains(current) &&
        focusNodeIsMounted(_backFocus)) {
      _backFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft &&
        layout?.usesSideNavigation == true &&
        leftEdgeNodes.contains(current)) {
      layout!.focusRail();
      return KeyEventResult.handled;
    }

    if (areaIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowLeft && areaIndex > 0) {
        target = areaNodes[areaIndex - 1];
      }
      if (key == LogicalKeyboardKey.arrowLeft &&
          areaIndex == 0 &&
          layout?.usesTvRail != true &&
          focusNodeIsMounted(_backFocus)) {
        target = _backFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight &&
          areaIndex < areaNodes.length - 1) {
        target = areaNodes[areaIndex + 1];
      }
      if (key == LogicalKeyboardKey.arrowUp && tvListLayout) {
        if (_settingsSearchFocus.context?.mounted == true) {
          target = _settingsSearchFocus;
        } else {
          _restoreSettingsHeaderAndFocusSearch();
          return KeyEventResult.handled;
        }
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout
            ? activeSectionNodes.first
            : switch (_activeArea) {
                _SettingsArea.appearance => _customizationFocus,
                _SettingsArea.playback => _preferredCaptionsFocus,
                _SettingsArea.services => _debridProviderFocus,
                _SettingsArea.accounts => _trackingProviderFocus,
                _SettingsArea.system => _setupFocus,
              };
      }
    } else if (activeSectionIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (activeSectionIndex == 0) {
          target = _areaFocusNodes[_activeArea];
          if (tvListLayout) _scrollSettingsToTop();
        } else {
          // In the TV list, an expanded section is a heading followed by its
          // rows.  Moving UP from the next section's heading should therefore
          // land on the previous section's last row, not skip back to that
          // section's heading.  The old header-to-header jump was especially
          // noticeable between Home screen and Theme & display (and between
          // Navigation and Home shelves), making the D-pad appear to reorder
          // settings.  Collapsed sections intentionally still connect
          // heading-to-heading.
          final previousSection = activeSections[activeSectionIndex - 1];
          final previousLastContent =
              _expandedSettingsSections.contains(previousSection)
              ? _lastFocusNodeForSection(previousSection, preferences)
              : null;
          target =
              previousLastContent != null &&
                  focusNodeIsMounted(previousLastContent) &&
                  previousLastContent.canRequestFocus
              ? previousLastContent
              : activeSectionNodes[activeSectionIndex - 1];
        }
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        final section = activeSections[activeSectionIndex];
        final firstChild = _expandedSettingsSections.contains(section)
            ? _firstFocusNodeForSection(section)
            : null;
        target = firstChild?.context?.mounted == true
            ? firstChild
            : activeSectionIndex < activeSectionNodes.length - 1
            ? activeSectionNodes[activeSectionIndex + 1]
            : null;
        if (target == null) return KeyEventResult.handled;
      }
    }

    if (areaIndex >= 0 || activeSectionIndex >= 0) {
      // Settings-area and section navigation were handled above.
    } else if (tvListLayout &&
        key == LogicalKeyboardKey.arrowDown &&
        lastContentSectionIndex >= 0) {
      if (lastContentSectionIndex == activeSectionNodes.length - 1) {
        return KeyEventResult.handled;
      }
      target = activeSectionNodes[lastContentSectionIndex + 1];
    } else if (tvListLayout &&
        key == LogicalKeyboardKey.arrowUp &&
        firstContentSectionIndex >= 0) {
      target = activeSectionNodes[firstContentSectionIndex];
    } else if (current == _featuredHomeContentFocus) {
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _customizationFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _customizationFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout
            ? _customizationResetFocus
            : _interfaceLanguageFocus;
      }
    } else if (topNavigationIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = topNavigationIndex == 0
            ? _posterMetadataFocus
            : topNavigationNodes[topNavigationIndex - 1];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = topNavigationIndex == topNavigationNodes.length - 1
            ? _inputFeedbackSectionFocus
            : topNavigationNodes[topNavigationIndex + 1];
      }
    } else if (current == _displaySectionFocus) {
      if (_activeArea == _SettingsArea.appearance) {
        if (key == LogicalKeyboardKey.arrowUp) {
          target = tvListLayout
              ? _showTitleStyleFocus
              : _customizationResetFocus;
        }
      } else {
        if (key == LogicalKeyboardKey.arrowUp) {
          target = _settingsSectionFocusNodes[_SettingsSection.homeShelves];
        }
        if (key == LogicalKeyboardKey.arrowDown) {
          target = focusNodeIsMounted(_customizationFocus)
              ? _customizationFocus
              : _homeNavigationSectionFocus;
        }
      }
    } else if (current == _cardDetailsFocus) {
      if (key == LogicalKeyboardKey.arrowDown && tvListLayout) {
        target = _inputFeedbackSectionFocus;
      }
    } else if (current == _backFocus) {
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowDown) {
        target = _activeArea == _SettingsArea.appearance
            ? _customizationFocus
            : _areaFocusNodes[_activeArea];
      }
    } else if (current == _customizationFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _areaFocusNodes[_SettingsArea.appearance];
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _featuredHomeContentFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _featuredHomeContentFocus;
      }
    } else if (current == _interfaceLanguageFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _settingsSectionFocusNodes[_SettingsSection.languageTitles]
            : _featuredHomeContentFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _titleLanguageFocus;
    } else if (current == _titleLanguageFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _interfaceLanguageFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _settingsSectionFocusNodes[_SettingsSection.homeShelves];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _showTitleStyleFocus;
      }
    } else if (current == _showTitleStyleFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _titleLanguageFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _settingsSectionFocusNodes[_SettingsSection.homeShelves];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout
            ? _settingsSectionFocusNodes[_SettingsSection.inputFeedback]
            : _customizationResetFocus;
      }
    } else if (current == _navigationSizeFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _settingsSectionFocusNodes[_SettingsSection.homeShelves]
            : _showTitleStyleFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _settingsSectionFocusNodes[_SettingsSection.homeShelves];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _menuOrderFocus;
      }
    } else if (current == _menuOrderFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _navigationSizeFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _settingsSectionFocusNodes[_SettingsSection.homeShelves];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _customizationResetFocus;
      }
    } else if (current == _posterMetadataFocus) {
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _featuredHomeContentFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _featuredHomeContentFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _interfaceLanguageFocus;
      }
    } else if (current == _homeNavigationSectionFocus) {
      if (key == LogicalKeyboardKey.arrowUp &&
          !_expandedCustomizationSections.contains(
            _CustomizationSection.display,
          )) {
        target = _displaySectionFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown &&
          !_expandedCustomizationSections.contains(
            _CustomizationSection.homeNavigation,
          )) {
        target = _inputFeedbackSectionFocus;
      }
    } else if (current == _inputFeedbackSectionFocus) {
      if (_activeArea == _SettingsArea.appearance && tvListLayout) {
        if (key == LogicalKeyboardKey.arrowUp) {
          target = _customizationResetFocus;
        }
      } else if (_activeArea != _SettingsArea.appearance) {
        if (key == LogicalKeyboardKey.arrowUp &&
            !_expandedCustomizationSections.contains(
              _CustomizationSection.homeNavigation,
            )) {
          target = _homeNavigationSectionFocus;
        }
        if (key == LogicalKeyboardKey.arrowDown &&
            !_expandedCustomizationSections.contains(
              _CustomizationSection.inputFeedback,
            )) {
          target = _customizationResetFocus;
        }
      }
    } else if (current == _clickSoundsFocus) {
      if (key == LogicalKeyboardKey.arrowDown && tvListLayout) {
        return KeyEventResult.handled;
      }
    } else if (current == _closedCaptionsSectionFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _areaFocusNodes[_SettingsArea.playback];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target =
            _expandedCustomizationSections.contains(
              _CustomizationSection.closedCaptions,
            )
            ? _preferredCaptionsFocus
            : _playerControlsSectionFocus;
      }
    } else if (current == _preferredCaptionsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _activeArea == _SettingsArea.playback
            ? _areaFocusNodes[_SettingsArea.playback]
            : _closedCaptionsSectionFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _playerControlsSectionFocus;
      }
    } else if (current == _preferredCaptionLanguageFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _preferredCaptionsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _captionTextColorFocus;
      }
    } else if (current == _captionTextColorFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _preferredCaptionLanguageFocus;
      }
    } else if (current == _captionTextSizeFocus) {
      if (key == LogicalKeyboardKey.arrowDown && tvListLayout) {
        target = _playerControlsSectionFocus;
      }
    } else if (current == _playerControlsSectionFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (tvListLayout && _activeArea == _SettingsArea.playback) {
          target = _preferredCaptionsFocus;
        } else if (!_expandedCustomizationSections.contains(
          _CustomizationSection.closedCaptions,
        )) {
          target = _activeArea == _SettingsArea.playback
              ? _preferredCaptionsFocus
              : _closedCaptionsSectionFocus;
        }
      }
    } else if (current == _customizationResetFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _activeArea == _SettingsArea.appearance
            ? tvListLayout
                  ? _featuredHomeContentFocus
                  : _showTitleStyleFocus
            : _inputFeedbackSectionFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _activeArea == _SettingsArea.appearance
            ? tvListLayout
                  ? _settingsSectionFocusNodes[_SettingsSection.languageTitles]
                  : _inputFeedbackSectionFocus
            : null;
      }
    } else if (current == _debridProviderFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _areaFocusNodes[_SettingsArea.services];
      }
      if (key == LogicalKeyboardKey.arrowDown) target = selectedDebridAction;
    } else if (current == selectedDebridAction) {
      if (key == LogicalKeyboardKey.arrowUp) target = _debridProviderFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = focusNodeIsMounted(selectedDebridToken)
            ? selectedDebridToken
            : _debridStreamsFocus;
      }
    } else if (current == selectedDebridToken) {
      if (key == LogicalKeyboardKey.arrowUp) target = selectedDebridAction;
      if (key == LogicalKeyboardKey.arrowDown) target = selectedDebridLast;
    } else if (current == selectedDebridLast) {
      if (key == LogicalKeyboardKey.arrowUp) target = selectedDebridToken;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _debridStreamsFocus;
      }
    } else if (current == _debridStreamsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = focusNodeIsMounted(selectedDebridLast)
            ? selectedDebridLast
            : selectedDebridAction;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = FeatureAvailability.webStreams
            ? _webStreamsFocus
            : _directTorrentFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout
            ? (FeatureAvailability.webStreams
                  ? _webStreamsFocus
                  : _directTorrentFocus)
            : _debridSortFocus;
      }
    } else if (current == _webStreamsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _debridStreamsFocus
            : focusNodeIsMounted(selectedDebridLast)
            ? selectedDebridLast
            : selectedDebridAction;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _debridStreamsFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _directTorrentFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout ? _directTorrentFocus : _debridSortFocus;
      }
    } else if (current == _directTorrentFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? (FeatureAvailability.webStreams
                  ? _webStreamsFocus
                  : _debridStreamsFocus)
            : focusNodeIsMounted(selectedDebridLast)
            ? selectedDebridLast
            : selectedDebridAction;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = FeatureAvailability.webStreams
            ? _webStreamsFocus
            : _debridStreamsFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _marketplaceFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout ? _marketplaceFocus : _debridSortFocus;
      }
    } else if (current == _marketplaceFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _directTorrentFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _debridSortFocus;
    } else if (current == _debridSortFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout ? _marketplaceFocus : _debridStreamsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = FeatureAvailability.webStreams
            ? _sourcePriorityFocus
            : _autoPickEnabledFocus;
      }
    } else if (current == _sourcePriorityFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _debridSortFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _webQualityFocus;
    } else if (current == _webQualityFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _sourcePriorityFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _autoPickEnabledFocus;
    } else if (current == _autoPickEnabledFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = FeatureAvailability.webStreams
            ? _webQualityFocus
            : _debridSortFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = preferences.autoPickSourceEnabled
            ? _autoPickSourceFocus
            : _localMediaFocus;
      }
    } else if (current == _autoPickSourceFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _autoPickEnabledFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target =
            _expandedAutoPickPrioritySections.contains(
              _AutoPickPrioritySection.source,
            )
            ? autoPickSourceNodes.first
            : _autoPickQualityFocus;
      }
    } else if (autoPickSourceIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = autoPickSourceIndex == 0
            ? _autoPickSourceFocus
            : autoPickSourceNodes[autoPickSourceIndex - 1];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = autoPickSourceIndex == autoPickSourceNodes.length - 1
            ? _autoPickQualityFocus
            : autoPickSourceNodes[autoPickSourceIndex + 1];
      }
    } else if (current == _autoPickQualityFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target =
            _expandedAutoPickPrioritySections.contains(
              _AutoPickPrioritySection.source,
            )
            ? autoPickSourceNodes.last
            : _autoPickSourceFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target =
            _expandedAutoPickPrioritySections.contains(
              _AutoPickPrioritySection.quality,
            )
            ? autoPickQualityNodes.first
            : _autoPickAudioFocus;
      }
    } else if (autoPickQualityIndex >= 0) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = autoPickQualityIndex == 0
            ? _autoPickQualityFocus
            : autoPickQualityNodes[autoPickQualityIndex - 1];
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = autoPickQualityIndex == autoPickQualityNodes.length - 1
            ? _autoPickAudioFocus
            : autoPickQualityNodes[autoPickQualityIndex + 1];
      }
    } else if (current == _autoPickAudioFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target =
            _expandedAutoPickPrioritySections.contains(
              _AutoPickPrioritySection.quality,
            )
            ? autoPickQualityNodes.last
            : _autoPickQualityFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _localMediaFocus;
      }
    } else if (current == _offlineDownloadsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _mangaReaderFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight &&
          preferences.offlineDownloadsEnabled) {
        target = _downloadManagerFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (preferences.offlineDownloadsEnabled) {
          target = _downloadManagerFocus;
        } else {
          return KeyEventResult.handled;
        }
      }
    } else if (current == _localMediaFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = preferences.autoPickSourceEnabled
            ? _autoPickAudioFocus
            : _autoPickEnabledFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _watchTogetherFocus;
    } else if (current == _downloadManagerFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _offlineDownloadsFocus;
      if (key == LogicalKeyboardKey.arrowLeft) {
        target = _offlineDownloadsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.handled;
      }
    } else if (current == _watchTogetherFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _localMediaFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _mangaReaderFocus;
      }
    } else if (current == _mangaReaderFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _watchTogetherFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _offlineDownloadsFocus;
      }
    } else if (current == _trackingProviderFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _areaFocusNodes[_SettingsArea.accounts];
      }
      if (key == LogicalKeyboardKey.arrowDown) target = selectedTrackingAction;
    } else if (current == _anilistFocus) {
      if (key == LogicalKeyboardKey.arrowDown &&
          focusNodeIsMounted(_anilistTokenFocus)) {
        target = _anilistTokenFocus;
      } else if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout && focusNodeIsMounted(_trackingDisconnectFocus)
            ? _trackingDisconnectFocus
            : _simklFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) target = _trackingProviderFocus;
    } else if (current == _malFocus) {
      if (key == LogicalKeyboardKey.arrowDown &&
          focusNodeIsMounted(_malTokenFocus)) {
        target = _malTokenFocus;
      } else if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout && focusNodeIsMounted(_trackingDisconnectFocus)
            ? _trackingDisconnectFocus
            : _simklFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) target = _trackingProviderFocus;
    } else if (current == _kitsuFocus) {
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout && focusNodeIsMounted(_trackingDisconnectFocus)
            ? _trackingDisconnectFocus
            : _simklFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) target = _trackingProviderFocus;
    } else if (current == _anilistTokenFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _anilistFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _anilistSaveFocus;
    } else if (current == _anilistSaveFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _anilistTokenFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _simklFocus;
      }
    } else if (current == _malTokenFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _malFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _malSaveFocus;
    } else if (current == _malSaveFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _malTokenFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _simklFocus;
      }
    } else if (current == _trackingDisconnectFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = selectedTrackingAction;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _simklFocus;
      }
    } else if (current == _simklFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (preferences.trackingProvider == TrackingProvider.simkl) {
          target = _trackingProviderFocus;
        } else if (focusNodeIsMounted(_trackingDisconnectFocus)) {
          target = _trackingDisconnectFocus;
        } else {
          final selectedSave = switch (preferences.trackingProvider) {
            TrackingProvider.anilist => _anilistSaveFocus,
            TrackingProvider.myAnimeList => _malSaveFocus,
            TrackingProvider.kitsu => _kitsuFocus,
            TrackingProvider.simkl => _simklFocus,
          };
          target = focusNodeIsMounted(selectedSave)
              ? selectedSave
              : selectedTrackingAction;
        }
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _localProfilesFocus;
    } else if (current == _localProfilesFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _simklFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _trackingThresholdFocus;
      }
    } else if (current == _trackingThresholdFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _localProfilesFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _subEpisodeNotificationsFocus;
      }
    } else if (current == _subEpisodeNotificationsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _trackingThresholdFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _dubEpisodeNotificationsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (tvListLayout) {
          target = _dubEpisodeNotificationsFocus;
        } else if (focusNodeIsMounted(_discordPresenceFocus) &&
            _discordPresenceFocus.canRequestFocus) {
          target = _discordPresenceFocus;
        } else {
          return KeyEventResult.handled;
        }
      }
    } else if (current == _dubEpisodeNotificationsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _subEpisodeNotificationsFocus
            : _trackingThresholdFocus;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _subEpisodeNotificationsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (focusNodeIsMounted(_discordPresenceFocus) &&
            _discordPresenceFocus.canRequestFocus) {
          target = _discordPresenceFocus;
        } else {
          return KeyEventResult.handled;
        }
      }
    } else if (current == _setupFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _areaFocusNodes[_SettingsArea.system];
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _calibrationFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout ? _calibrationFocus : _automaticUpdatesFocus;
      }
    } else if (current == _calibrationFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _setupFocus
            : _areaFocusNodes[_SettingsArea.system];
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _setupFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _diagnosticsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _automaticUpdatesFocus;
      }
    } else if (current == _diagnosticsFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = focusNodeIsMounted(_anonymousUsageCountFocus)
            ? _anonymousUsageCountFocus
            : _anonymousCrashReportingFocus;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _calibrationFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.handled;
      }
    } else if (current == _experimentalFeaturesFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _releaseHistoryFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = focusNodeIsMounted(_testApkFocus)
            ? _testApkFocus
            : _discordQrFocus;
      }
    } else if (current == _testApkFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _experimentalFeaturesFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _discordQrFocus;
    } else if (current == _automaticUpdatesFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _calibrationFocus;
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _checkUpdatesFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _checkUpdatesFocus;
    } else if (current == _checkUpdatesFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout ? _automaticUpdatesFocus : _setupFocus;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _automaticUpdatesFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        // Update channel is visible in both standard and Developer Mode.
        target = _updateChannelFocus;
      }
    } else if (current == _updateChannelFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _checkUpdatesFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _releaseHistoryFocus;
    } else if (current == _releaseHistoryFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _updateChannelFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout ? _experimentalFeaturesFocus : _discordQrFocus;
      }
    } else if (current == _discordPresenceFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _dubEpisodeNotificationsFocus
            : _subEpisodeNotificationsFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight &&
          !tvListLayout &&
          focusNodeIsMounted(_discordDisconnectFocus)) {
        target = _discordDisconnectFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (tvListLayout &&
            focusNodeIsMounted(_discordDisconnectFocus) &&
            _discordDisconnectFocus.canRequestFocus) {
          target = _discordDisconnectFocus;
        } else {
          return KeyEventResult.handled;
        }
      }
    } else if (current == _discordDisconnectFocus) {
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _discordPresenceFocus;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? _discordPresenceFocus
            : _subEpisodeNotificationsFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.handled;
      }
    } else if (current == _discordQrFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout
            ? (focusNodeIsMounted(_testApkFocus)
                  ? _testApkFocus
                  : _experimentalFeaturesFocus)
            : _releaseHistoryFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowDown) {
        target = _discordFocus;
      }
    } else if (current == _discordFocus) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowUp) {
        target = _discordQrFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowDown) {
        target = _donationQrFocus;
      }
    } else if (current == _donationQrFocus) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowUp) {
        target = _discordFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowDown) {
        target = _donateFocus;
      }
    } else if (current == _donateFocus) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowUp) {
        target = _donationQrFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _backupTransferFocus;
    } else if (current == _backupTransferFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _donateFocus;
      if (key == LogicalKeyboardKey.arrowDown) target = _clearCacheFocus;
    } else if (current == _clearCacheFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _backupTransferFocus;
      if (key == LogicalKeyboardKey.arrowRight && !tvListLayout) {
        target = _resetAppFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = tvListLayout ? _resetAppFocus : _privacyFocus;
      }
    } else if (current == _resetAppFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout ? _clearCacheFocus : _backupTransferFocus;
      }
      if (key == LogicalKeyboardKey.arrowLeft && !tvListLayout) {
        target = _clearCacheFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) target = _privacyFocus;
    } else if (current == _privacyFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = tvListLayout ? _resetAppFocus : _clearCacheFocus;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowDown) {
        target = _legalFocus;
      }
    } else if (current == _legalFocus) {
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowUp) {
        target = _privacyFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _anonymousCrashReportingFocus;
      }
    } else if (current == _anonymousCrashReportingFocus) {
      if (key == LogicalKeyboardKey.arrowUp) target = _legalFocus;
      if (key == LogicalKeyboardKey.arrowDown) {
        if (focusNodeIsMounted(_anonymousUsageCountFocus)) {
          target = _anonymousUsageCountFocus;
        } else {
          target = _diagnosticsFocus;
        }
      }
    } else if (current == _anonymousUsageCountFocus) {
      if (key == LogicalKeyboardKey.arrowUp) {
        target = _anonymousCrashReportingFocus;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        target = _diagnosticsFocus;
      }
    }

    if (target == null || !focusNodeIsMounted(target)) {
      if (tvListLayout &&
          current != null &&
          (key == LogicalKeyboardKey.arrowUp ||
              key == LogicalKeyboardKey.arrowDown)) {
        // Anonymous rows (for example the secondary display options) do not
        // have an explicit node in the screen's directional graph. Traverse
        // them through the TV list scope instead of allowing the global
        // reading-order policy to jump to the navigation rail. The scope's
        // `stop` edge behavior keeps an edge press in place; named rows above
        // already provide the intentional cross-section transitions.
        if (identical(current.nearestScope, _settingsListFocusScope)) {
          if (key == LogicalKeyboardKey.arrowUp) {
            _settingsListFocusScope.previousFocus();
          } else {
            _settingsListFocusScope.nextFocus();
          }
          return KeyEventResult.handled;
        }
      }
      // Some Settings rows intentionally let Flutter traverse between their
      // anonymous option nodes (for example Small -> Medium -> Large). When
      // LEFT leaves the final option, the default directional policy chooses
      // a rail action by geometry, which is not necessarily the active
      // Settings action anchored at the bottom. Let that normal in-row move
      // finish, then correct only an actual content-to-rail exit.
      if (key == LogicalKeyboardKey.arrowLeft &&
          layout?.usesSideNavigation == true) {
        final origin = current;
        final activeLayout = layout;
        scheduleMicrotask(() {
          if (!mounted || activeLayout == null) return;
          final primary = FocusManager.instance.primaryFocus;
          // Check the list scope itself instead of the broader content
          // ancestor. This preserves horizontal child controls when Flutter
          // successfully moved within the list, while normalizing a genuine
          // content-to-rail exit to the active Settings action.
          final stayedInSettingsList =
              primary != null &&
              (identical(primary, _settingsListFocusScope) ||
                  primary.ancestors.contains(_settingsListFocusScope));
          final wasTrappedAtLeftEdge = identical(primary, origin);
          if (!stayedInSettingsList || wasTrappedAtLeftEdge) {
            activeLayout.focusRail();
          }
        });
      }
      return KeyEventResult.ignored;
    }
    final targetToReveal = target;
    targetToReveal.requestFocus();
    // Settings intentionally uses a screen-local focus graph for a few
    // cross-column transitions, so reveal that explicit target exactly once.
    // Normal app-wide D-pad traversal is revealed by Flutter's policy.
    final alignmentPolicy =
        key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowLeft
        ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
        : ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final targetContext = targetToReveal.context;
      if (mounted &&
          revealGeneration == _settingsRevealGeneration &&
          targetToReveal.hasFocus &&
          targetContext != null &&
          targetContext.mounted) {
        Scrollable.ensureVisible(
          targetContext,
          duration: tvListLayout
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          alignmentPolicy: alignmentPolicy,
        );
      }
    });
    return KeyEventResult.handled;
  }

  KeyEventResult _handleSettingsPageKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    // Windows SDL shoulders use the player's media keys. Only reinterpret
    // those keys for gamepads here; keyboard/remote media controls are not tabs.
    final gamepad = event.deviceType == ui.KeyEventDeviceType.gamepad;
    final offset =
        key == LogicalKeyboardKey.gameButtonLeft1 ||
            (gamepad && key == LogicalKeyboardKey.mediaRewind)
        ? -1
        : key == LogicalKeyboardKey.gameButtonRight1 ||
              (gamepad && key == LogicalKeyboardKey.mediaFastForward)
        ? 1
        : 0;
    if (offset == 0 || ModalRoute.of(context)?.isCurrent == false) {
      return KeyEventResult.ignored;
    }
    // A held bumper must not race through pages. Consume repeat/up packets
    // too, including at the first/last tab, without disturbing content focus.
    if (event is KeyDownEvent) {
      final index = (_activeArea.index + offset).clamp(
        0,
        _SettingsArea.values.length - 1,
      );
      final area = _SettingsArea.values[index];
      if (area != _activeArea) {
        unawaited(_selectSettingsArea(area));
        _areaFocusNodes[area]!.requestFocus();
      }
    }
    return KeyEventResult.handled;
  }

  Future<void> _selectSettingsArea(_SettingsArea area) async {
    final changedArea = area != _activeArea;
    if (changedArea) {
      setState(() => _activeArea = area);
    }
    _scrollSettingsToTop();
    if (area == _SettingsArea.accounts) {
      unawaited(ref.read(simklAccountControllerProvider.notifier).load());
    }
  }

  Future<void> _openMenuOrderDialog() async {
    await showTetoDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: Consumer(
          builder: (context, ref, _) {
            final livePreferences = ref.watch(settingsPreferencesProvider);
            final controller = ref.read(settingsPreferencesProvider.notifier);
            final tvScale = _usesTvSettingsScale(context);
            return Container(
              width: tvScale ? 470 : 620,
              padding: EdgeInsets.all(tvScale ? 9 : 18),
              decoration: TetoBoxStyle.decoration(context.appPalette),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .78,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: LocalizedText(
                              'Menu order',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontSize: tvScale ? 18 : null,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      SizedBox(height: tvScale ? 4 : 8),
                      _TopNavigationOrganizer(
                        preferences: livePreferences,
                        focusNodes: _menuOrderDialogFocusNodes,
                        onToggle: (destination) {
                          final visible = livePreferences
                              .isTopNavigationDestinationVisible(destination);
                          controller.setTopNavigationDestinationVisible(
                            destination,
                            !visible,
                          );
                        },
                        onSettingsPlacementChanged:
                            controller.setSettingsEntryPlacement,
                        onMove: controller.moveTopNavigationDestination,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted) _menuOrderFocus.requestFocus();
  }

  Future<void> _openHomeShelvesDialog() async {
    await showTetoDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: Consumer(
          builder: (context, ref, _) {
            final enabled = ref.watch(homeShelfPreferencesProvider);
            final order = ref.watch(homeShelfOrderProvider);
            final tvScale = _usesTvSettingsScale(context);
            return Container(
              width: tvScale ? 500 : 620,
              padding: EdgeInsets.all(tvScale ? 10 : 18),
              decoration: TetoBoxStyle.decoration(context.appPalette),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .78,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: LocalizedText(
                            'Home shelves',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LocalizedText(
                      'Choose what appears on Home and move favorites toward the top.',
                      style: TextStyle(color: context.appPalette.mutedText),
                    ),
                    SizedBox(height: tvScale ? 8 : 14),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (
                              var index = 0;
                              index < order.length;
                              index++
                            ) ...[
                              _HomeShelfRow(
                                index: index,
                                total: order.length,
                                shelf: order[index],
                                enabled: enabled.contains(order[index]),
                                focusNode: _shelfFocusNodes[order[index]]!,
                                autofocus: index == 0,
                                onToggle: () => ref
                                    .read(homeShelfPreferencesProvider.notifier)
                                    .toggle(order[index]),
                                onMoveUp: () => ref
                                    .read(homeShelfOrderProvider.notifier)
                                    .move(order[index], -1),
                                onMoveDown: () => ref
                                    .read(homeShelfOrderProvider.notifier)
                                    .move(order[index], 1),
                              ),
                              if (index != order.length - 1)
                                const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted) {
      _settingsSectionFocusNodes[_SettingsSection.homeShelves]?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final debrid = ref.watch(realDebridSettingsControllerProvider);
    final torBox = ref.watch(torBoxSettingsControllerProvider);
    final allDebrid = ref.watch(allDebridSettingsControllerProvider);
    final premiumize = ref.watch(premiumizeSettingsControllerProvider);
    final tracking = ref.watch(trackingAccountsControllerProvider);
    final simkl = ref.watch(simklAccountControllerProvider);
    final localProfiles = ref.watch(localProfilesControllerProvider);
    final titlePreference = ref.watch(titleLanguagePreferenceProvider);
    final appUpdate = ref.watch(appUpdateControllerProvider);
    final discordPresence = ref.watch(discordPresenceControllerProvider);
    final preferences = ref.watch(settingsPreferencesProvider);
    final downloads = ref.watch(downloadManagerProvider);
    final isTelevision = ref.watch(isTelevisionProvider);
    final showAnonymousUsageCount = ref.watch(isInstalledBetaBuildProvider);
    final collapsibleSettings =
        isTelevision &&
        preferences.interfaceMode != InterfaceMode.phone &&
        MediaQuery.sizeOf(context).width >= 840;

    Widget settingsSectionCard({
      Key? key,
      required _SettingsSection section,
      required String subtitle,
      required Widget child,
    }) => _SettingsSectionCard(
      key: key,
      section: section,
      title: section.title,
      subtitle: subtitle,
      collapsible: collapsibleSettings,
      expanded: _expandedSettingsSections.contains(section),
      focusNode: _settingsSectionFocusNodes[section],
      onExpandedChanged: (expanded) =>
          _setSettingsSectionExpanded(section, expanded),
      child: child,
    );

    Future<void> resetAppearance() async {
      if (!mounted) return;
      // Capture the three controllers before the first write can unmount
      // this screen. A reset should finish even if the user navigates away.
      final controller = ref.read(settingsPreferencesProvider.notifier);
      final shelves = ref.read(homeShelfPreferencesProvider.notifier);
      final order = ref.read(homeShelfOrderProvider.notifier);
      await controller.resetAppearanceAndNavigation();
      await shelves.reset();
      await order.reset();
    }

    Widget customizationPanel(
      Set<_CustomizationSection> visibleSections, {
      required bool showReset,
    }) => _CustomizationPanel(
      preferences: preferences,
      titlePreference: titlePreference,
      titleLanguageFocusNode: _titleLanguageFocus,
      showTitleStyleFocusNode: _showTitleStyleFocus,
      onTitleLanguageChanged: (preference) => ref
          .read(titleLanguagePreferenceProvider.notifier)
          .setPreference(preference),
      controller: ref.read(settingsPreferencesProvider.notifier),
      firstFocusNode: _customizationFocus,
      displaySectionFocusNode: _displaySectionFocus,
      homeNavigationSectionFocusNode: _homeNavigationSectionFocus,
      featuredHomeContentFocusNode: _featuredHomeContentFocus,
      posterMetadataFocusNode: _posterMetadataFocus,
      topNavigationRowFocusNodes: _topNavigationRowFocusNodes,
      inputFeedbackSectionFocusNode: _inputFeedbackSectionFocus,
      closedCaptionsSectionFocusNode: _closedCaptionsSectionFocus,
      preferredCaptionsFocusNode: _preferredCaptionsFocus,
      preferredCaptionLanguageFocusNode: _preferredCaptionLanguageFocus,
      captionTextColorFocusNode: _captionTextColorFocus,
      captionTextSizeFocusNode: _captionTextSizeFocus,
      playerControlsSectionFocusNode: _playerControlsSectionFocus,
      media3SurfaceViewFocusNode: _media3SurfaceViewFocus,
      fillerIndicatorsFocusNode: _fillerIndicatorsFocus,
      resetFocusNode: _customizationResetFocus,
      expandedSections: _expandedCustomizationSections,
      onSectionExpandedChanged: _setCustomizationSectionExpanded,
      onOpenThemeStudio: () => context.push(ThemeStudioScreen.routePath),
      onReset: resetAppearance,
      visibleSections: visibleSections,
      showReset: showReset,
    );

    Widget offlineDownloadsPanel() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AppearanceToggleRow(
          key: const ValueKey('settings-offline-downloads-toggle'),
          label: 'Offline downloads',
          subtitle: !preferences.offlineDownloadsEnabled
              ? 'Hide download controls while keeping existing files and jobs safe.'
              : downloads.jobs.isEmpty
              ? 'Download episodes for normal offline playback.'
              : '${downloads.jobs.length} queued or saved episode${downloads.jobs.length == 1 ? '' : 's'} • ${_formatStorageBytes(downloads.storageUsedBytes)} used',
          icon: Icons.download_for_offline_outlined,
          value: preferences.offlineDownloadsEnabled,
          focusNode: _offlineDownloadsFocus,
          onChanged: ref
              .read(settingsPreferencesProvider.notifier)
              .setOfflineDownloadsEnabled,
        ),
        if (preferences.offlineDownloadsEnabled) ...[
          const SizedBox(height: 8),
          _AppearanceActionRow(
            key: const ValueKey('settings-download-manager-button'),
            label: 'Download manager',
            subtitle: 'Review active jobs, saved episodes, and device storage.',
            icon: Icons.download_rounded,
            focusNode: _downloadManagerFocus,
            onPressed: () => context.push('/downloads'),
          ),
        ],
      ],
    );

    Widget automaticSourceSelectionCard() => settingsSectionCard(
      key: const ValueKey('settings-card-services-autopick'),
      section: _SettingsSection.automaticSourceSelection,
      subtitle:
          'Prioritize source type, quality, and audio when TetoTV chooses for you.',
      child: _AutoPickSourcePanel(
        preferences: preferences,
        enabledFocusNode: _autoPickEnabledFocus,
        sourceSectionFocusNode: _autoPickSourceFocus,
        qualitySectionFocusNode: _autoPickQualityFocus,
        sourceRowFocusNodes: _autoPickSourceRowFocusNodes,
        qualityRowFocusNodes: _autoPickQualityRowFocusNodes,
        sourceExpanded: _expandedAutoPickPrioritySections.contains(
          _AutoPickPrioritySection.source,
        ),
        qualityExpanded: _expandedAutoPickPrioritySections.contains(
          _AutoPickPrioritySection.quality,
        ),
        audioFocusNode: _autoPickAudioFocus,
        onEnabledChanged: ref
            .read(settingsPreferencesProvider.notifier)
            .setAutoPickSourceEnabled,
        onSourceMoved: ref
            .read(settingsPreferencesProvider.notifier)
            .moveAutoPickSourcePriority,
        onQualityMoved: ref
            .read(settingsPreferencesProvider.notifier)
            .moveAutoPickQualityPriority,
        onSourceExpandedChanged: (expanded) =>
            _setAutoPickPrioritySectionExpanded(
              _AutoPickPrioritySection.source,
              expanded,
            ),
        onQualityExpandedChanged: (expanded) =>
            _setAutoPickPrioritySectionExpanded(
              _AutoPickPrioritySection.quality,
              expanded,
            ),
        onAudioSelected: ref
            .read(settingsPreferencesProvider.notifier)
            .setAutoPickAudio,
      ),
    );

    Widget librariesAndFeaturesCard() => settingsSectionCard(
      key: const ValueKey('settings-card-services-features'),
      section: _SettingsSection.librariesFeatures,
      subtitle:
          'Manage local libraries, Manga, Watch Party, and offline viewing.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AppearanceActionRow(
            label: 'Local, Jellyfin & Plex sources',
            subtitle:
                'Connect libraries and add local files that appear in the normal source picker.',
            value: 'Manage sources',
            icon: Icons.video_library_outlined,
            focusNode: _localMediaFocus,
            showDivider: true,
            onPressed: () => context.push('/settings/local-media'),
          ),
          _AppearanceToggleRow(
            key: const ValueKey('settings-watch-party-toggle'),
            label: 'Watch Party',
            subtitle: preferences.showWatchTogether
                ? 'Available in navigation, episode actions, and the player.'
                : 'Hidden from navigation, episode actions, and the player.',
            icon: Icons.groups_2_outlined,
            value: preferences.showWatchTogether,
            focusNode: _watchTogetherFocus,
            showDivider: true,
            onChanged: ref
                .read(settingsPreferencesProvider.notifier)
                .setShowWatchTogether,
          ),
          if (FeatureAvailability.manga)
            _AppearanceToggleRow(
              key: const ValueKey('settings-manga-reader-toggle'),
              label: 'Manga reader',
              subtitle: preferences.mangaReaderEnabled
                  ? 'Available in navigation with your library, sources, downloads, and reader settings.'
                  : 'Hidden from navigation. Your manga library and downloads stay safely on this device.',
              icon: Icons.menu_book_rounded,
              value: preferences.mangaReaderEnabled,
              focusNode: _mangaReaderFocus,
              showDivider: true,
              onChanged: ref
                  .read(settingsPreferencesProvider.notifier)
                  .setMangaReaderEnabled,
            ),
          offlineDownloadsPanel(),
        ],
      ),
    );

    Widget streamingPrivacyCard() => settingsSectionCard(
      key: const ValueKey('settings-card-services-privacy'),
      section: _SettingsSection.streamingPrivacy,
      subtitle: 'Control privacy-sensitive source and playback behavior.',
      child: _StreamingPrivacyPanel(preferences: preferences),
    );

    Widget discordPresenceCard() => settingsSectionCard(
      key: const ValueKey('settings-card-accounts-discord'),
      section: _SettingsSection.discordRichPresence,
      subtitle: 'Control the optional Discord activity shown while you watch.',
      child: _DiscordPresencePanel(
        state: discordPresence,
        primaryFocusNode: _discordPresenceFocus,
        unlinkFocusNode: _discordDisconnectFocus,
        onLink: () async {
          final resolver = ref.read(discordAccountLinkResolverProvider);
          final controller = ref.read(
            discordPresenceControllerProvider.notifier,
          );
          final flow = await resolver.resolve(startupTelevision: isTelevision);
          if (!context.mounted) return;
          if (flow == DiscordAccountLinkFlow.deviceQr) {
            await context.push('/pair/discord');
          } else {
            final confirmation = await showDiscordMinimumAgeConfirmationDialog(
              context,
            );
            if (confirmation != null) {
              await controller.linkAccount(confirmation);
            }
          }
        },
        onToggle: () => ref
            .read(discordPresenceControllerProvider.notifier)
            .setEnabled(!discordPresence.enabled),
        onRetry: () =>
            ref.read(discordPresenceControllerProvider.notifier).retry(),
        onUnlink: () => ref
            .read(discordPresenceControllerProvider.notifier)
            .unlinkAccount(),
      ),
    );

    Widget communityCard() => settingsSectionCard(
      key: const ValueKey('settings-card-system-community'),
      section: _SettingsSection.community,
      subtitle:
          'Join the TetoTV Discord for announcements, support, and feature requests.',
      child: _CommunityPanels(
        forceSingleColumn: isTelevision,
        discordQrFocusNode: _discordQrFocus,
        discordFocusNode: _discordFocus,
        donationQrFocusNode: _donationQrFocus,
        donationFocusNode: _donateFocus,
      ),
    );

    Widget storageAndResetCard() => settingsSectionCard(
      key: const ValueKey('settings-card-system-storage'),
      section: _SettingsSection.storageReset,
      subtitle: 'Remove temporary files or return TetoTV to first-time setup.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsPanelActionRow(
            key: const ValueKey('storage-backup-transfer'),
            label: 'Backup & transfer',
            subtitle:
                'Transfer settings and saved accounts over private Wi-Fi, or use a local file with optional password protection.',
            icon: Icons.inventory_2_outlined,
            focusNode: _backupTransferFocus,
            onPressed: () => context.push(SettingsBackupScreen.routePath),
          ),
          _StorageResetPanel(
            forceSingleColumn: isTelevision,
            clearCacheFocusNode: _clearCacheFocus,
            resetAppFocusNode: _resetAppFocus,
          ),
        ],
      ),
    );

    Widget legalNoticesCard() => settingsSectionCard(
      key: const ValueKey('settings-card-system-legal'),
      section: _SettingsSection.aboutLegal,
      subtitle: 'Privacy, attribution, and open-source notices.',
      child: _LegalNoticesPanel(
        privacyFocusNode: _privacyFocus,
        licenseFocusNode: _legalFocus,
      ),
    );

    Widget privacyAndDiagnosticsCard() => settingsSectionCard(
      key: const ValueKey('settings-card-system-privacy-diagnostics'),
      section: _SettingsSection.privacyDiagnostics,
      subtitle:
          'Review device health and control optional anonymous reporting.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AppearanceToggleRow(
            key: const ValueKey('settings-anonymous-crash-reports'),
            label: 'Automatic error and crash reports',
            subtitle:
                'Send redacted advanced reports for errors and crashes, with impact-based severity and recent technical history. Repeated errors are rate-limited.',
            icon: Icons.monitor_heart_outlined,
            value: preferences.anonymousCrashReportingEnabled,
            focusNode: _anonymousCrashReportingFocus,
            showDivider: true,
            onChanged: ref
                .read(settingsPreferencesProvider.notifier)
                .setAnonymousCrashReportingEnabled,
          ),
          if (showAnonymousUsageCount)
            _AppearanceToggleRow(
              key: const ValueKey('settings-anonymous-live-count'),
              label: 'Anonymous live count',
              subtitle:
                  'Include this device in the privacy-safe Beta activity count.',
              icon: Icons.groups_2_outlined,
              value: preferences.anonymousUsageCountEnabled,
              focusNode: _anonymousUsageCountFocus,
              showDivider: true,
              onChanged: ref
                  .read(settingsPreferencesProvider.notifier)
                  .setAnonymousUsageCountEnabled,
            ),
          _AppearanceActionRow(
            label: 'Diagnostics',
            subtitle:
                'Review system health and export troubleshooting details.',
            icon: Icons.monitor_heart_rounded,
            focusNode: _diagnosticsFocus,
            showDivider: true,
            onPressed: () => context.push('/settings/diagnostics'),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _usesTvSettingsScale(context) ? 10 : 13,
              vertical: _usesTvSettingsScale(context) ? 6 : 11,
            ),
            child: Text(
              context.tr(
                    'Automatic crash reports start enabled on new installs and are optional. Existing installs keep their current choice. You can turn them off here or anytime in Settings. Every report uses advanced diagnostics: crash details, device capabilities, technical settings, extension details and up to 48 hours of saved technical history. Accounts, credentials, private links, media titles and files are excluded. Fatal crashes are sent after reopening the app when possible.',
                  ) +
                  (showAnonymousUsageCount
                      ? ' ${context.tr('The Beta live count shares only whether TetoTV is active or has an MPV player open. It contains no profile or media details; normal HTTPS delivery and short-lived abuse limits may process an IP address, but the presence record does not store it.')}'
                      : ''),
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );

    Widget experimentalOptionsCard() => settingsSectionCard(
      key: const ValueKey('settings-card-system-experimental'),
      section: _SettingsSection.experimentalOptions,
      subtitle: 'Optional unfinished features and advanced build tools.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AppearanceToggleRow(
            key: const ValueKey('settings-experimental-features-toggle'),
            label: 'Experimental options',
            subtitle: appUpdate.developerMode
                ? 'Enabled. Experimental options may be unfinished or unstable.'
                : 'Turn on to access advanced build tools. These options may be unstable.',
            icon: Icons.science_outlined,
            value: appUpdate.developerMode,
            focusNode: _experimentalFeaturesFocus,
            onChanged: (enabled) async {
              await ref
                  .read(appUpdateControllerProvider.notifier)
                  .setDeveloperMode(enabled);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: LocalizedText(
                    enabled
                        ? 'Experimental options enabled. Advanced build tools are available.'
                        : 'Experimental options disabled. Standard features remain available.',
                  ),
                ),
              );
            },
          ),
          if (PlatformCapabilities.apkInstallation &&
              appUpdate.loaded &&
              appUpdate.developerMode)
            _SettingsPanelActionRow(
              key: const ValueKey('settings-test-apk'),
              label: 'Install test APK',
              subtitle:
                  'Enter a Downloader code to download and install a signed TetoTV test build.',
              icon: Icons.install_mobile_rounded,
              focusNode: _testApkFocus,
              onPressed: () => context.push(TestApkScreen.routePath),
            ),
        ],
      ),
    );

    final shell = TetoTopLevelShell(
      preferences: preferences,
      activeDestination: TopNavigationDestination.settings,
      firstContentFocusNode: collapsibleSettings
          ? _areaFocusNodes[_activeArea]!
          : _activeArea == _SettingsArea.appearance
          ? _customizationFocus
          : _areaFocusNodes[_activeArea]!,
      fallbackContentFocusNode: _areaFocusNodes[_activeArea],
      autofocusRail: widget.autofocusNavigation,
      // Settings is itself the active rail destination.  Pressing the
      // already-selected rail item must return focus to this screen's content
      // instead of pushing a second `/settings/accounts` route.  A duplicate
      // route leaves two independent focus graphs mounted and is the source
      // of the intermittent "right does nothing" behavior after exiting to
      // the rail.
      onActiveDestinationPressed: () {
        _scrollSettingsToTop();
        final preferredTarget = collapsibleSettings
            ? _areaFocusNodes[_activeArea]!
            : _activeArea == _SettingsArea.appearance
            ? _customizationFocus
            : _areaFocusNodes[_activeArea]!;
        // The fixed search header is removed while the settings list is
        // scrolled. Its FocusNode can retain a non-null context briefly after
        // removal, so do not hand that detached node back to the shell.
        final target =
            preferredTarget.context?.mounted == true &&
                preferredTarget.canRequestFocus
            ? preferredTarget
            : _areaFocusNodes[_activeArea]!;
        requestTvFocusAndReveal(target);
      },
      tvHeaderFocusNodes: [
        _settingsSearchFocus,
        _settingsToggleAllFocus,
        ..._settingsSearchResultFocusNodes,
      ],
      tvHeaderBuilder: (context, layout, profileFocusNode) {
        return _SettingsSearchHeader(
          controller: _settingsSearchController,
          searchFocusNode: _settingsSearchFocus,
          toggleAllFocusNode: _settingsToggleAllFocus,
          resultFocusNodes: _settingsSearchResultFocusNodes,
          results: _settingsSearchMatches,
          resultsVisible: _settingsSearchResultsVisible,
          editing: _settingsSearchEditing,
          activeArea: _activeArea,
          allExpanded: _allActiveSettingsSectionsExpanded,
          onChanged: _handleSettingsSearchChanged,
          onEditingChanged: _handleSettingsSearchEditingChanged,
          onToggleAll: _toggleAllSettingsSections,
          onResultSelected: (match) =>
              unawaited(_openSettingsSearchMatch(match)),
          onExitLeft: layout.focusRail,
          onExitRight: () {
            if (profileFocusNode.context?.mounted == true) {
              profileFocusNode.requestFocus();
            } else {
              _areaFocusNodes[_activeArea]!.requestFocus();
            }
          },
          onExitDown: _exitSettingsSearchHeaderDown,
        );
      },
      onTvProfileLeft: _settingsToggleAllFocus.requestFocus,
      onTvProfileDown: _exitSettingsSearchHeaderDown,
      resizeToAvoidBottomInset: true,
      builder: (context, layout) => Focus(
        focusNode: _contentFocus,
        canRequestFocus: false,
        onKeyEvent: (node, event) => _handleKey(node, event, layout: layout),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _DesktopSettingsContentWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!layout.usesTvRail) ...[
                      LayoutBuilder(
                        builder: (context, constraints) => Row(
                          children: [
                            if (preferences.interfaceMode ==
                                InterfaceMode.phone) ...[
                              TetoBackButton(
                                focusNode: _backFocus,
                                onPressed: () =>
                                    _returnToPreviousOrHome(context),
                              ),
                              SizedBox(
                                width: constraints.maxWidth < 620 ? 12 : 18,
                              ),
                            ],
                            Expanded(
                              child: LocalizedText(
                                'Settings',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Tooltip(
                              message: 'Secrets stay encrypted on this device',
                              child: Icon(
                                Icons.lock_rounded,
                                size: 18,
                                color: context.appPalette.secondaryAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _SettingsAreaTabs(
                      selected: _activeArea,
                      focusNodes: _areaFocusNodes,
                      autofocusSelected: collapsibleSettings,
                      onSelected: _selectSettingsArea,
                    ),
                    SizedBox(
                      height: layout.usesTvRail
                          ? 6
                          : (_activeArea == _SettingsArea.appearance ? 16 : 12),
                    ),
                    if (PlatformCapabilities.windows && !layout.usesTvRail)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _SettingsSearchHeader(
                          controller: _settingsSearchController,
                          searchFocusNode: _settingsSearchFocus,
                          toggleAllFocusNode: _settingsToggleAllFocus,
                          resultFocusNodes: _settingsSearchResultFocusNodes,
                          results: _settingsSearchMatches,
                          resultsVisible: _settingsSearchResultsVisible,
                          editing: _settingsSearchEditing,
                          activeArea: _activeArea,
                          allExpanded: _allActiveSettingsSectionsExpanded,
                          onChanged: _handleSettingsSearchChanged,
                          onEditingChanged: _handleSettingsSearchEditingChanged,
                          onToggleAll: _toggleAllSettingsSections,
                          onResultSelected: (match) =>
                              unawaited(_openSettingsSearchMatch(match)),
                          onExitLeft: layout.focusRail,
                          onExitRight: _settingsToggleAllFocus.requestFocus,
                          onExitDown: _exitSettingsSearchHeaderDown,
                        ),
                      ),
                    Expanded(
                      child: FocusScope(
                        node: _settingsListFocusScope,
                        skipTraversal: true,
                        child: FocusTraversalGroup(
                          policy: WidgetOrderTraversalPolicy(),
                          child: Scrollbar(
                            controller: _settingsScrollController,
                            thumbVisibility: PlatformCapabilities.windows,
                            interactive: PlatformCapabilities.windows,
                            child: ListView(
                              key: const ValueKey('settings-content-list'),
                              controller: _settingsScrollController,
                              scrollCacheExtent: const ScrollCacheExtent.pixels(
                                5000,
                              ),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.only(
                                bottom:
                                    MediaQuery.viewInsetsOf(context).bottom +
                                    (layout.usesTvRail ? 16 : 24),
                              ),
                              children: [
                                if (_activeArea ==
                                    _SettingsArea.appearance) ...[
                                  if (!layout.usesTvRail) ...[
                                    const _SectionHeader(
                                      icon: Icons.palette_rounded,
                                      title: 'Appearance & language',
                                      subtitle:
                                          'Personalize TetoTV, the Home screen, navigation, and feedback.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _AppearanceSettingsLayout(
                                    usesTvListLayout: layout.usesTvRail,
                                    preferences: preferences,
                                    titlePreference: titlePreference,
                                    controller: ref.read(
                                      settingsPreferencesProvider.notifier,
                                    ),
                                    themeStudioFocusNode: _customizationFocus,
                                    interfaceLanguageFocusNode:
                                        _interfaceLanguageFocus,
                                    titleLanguageFocusNode: _titleLanguageFocus,
                                    showTitleStyleFocusNode:
                                        _showTitleStyleFocus,
                                    navigationSizeFocusNode:
                                        _navigationSizeFocus,
                                    menuOrderFocusNode: _menuOrderFocus,
                                    resetFocusNode: _customizationResetFocus,
                                    featuredFocusNode:
                                        _featuredHomeContentFocus,
                                    posterMetadataFocusNode:
                                        _posterMetadataFocus,
                                    displayOptionsFirstFocusNode:
                                        _displaySectionFocus,
                                    cardDetailsFocusNode: _cardDetailsFocus,
                                    inputFeedbackFirstFocusNode:
                                        _inputFeedbackSectionFocus,
                                    keyboardShortcutsFocusNode:
                                        _keyboardShortcutsFocus,
                                    clickSoundsFocusNode: _clickSoundsFocus,
                                    expandedSections: _expandedSettingsSections,
                                    sectionFocusNodes:
                                        _settingsSectionFocusNodes,
                                    onSectionExpandedChanged:
                                        _setSettingsSectionExpanded,
                                    onOpenThemeStudio: () => context.push(
                                      ThemeStudioScreen.routePath,
                                    ),
                                    onOpenMenuOrder: _openMenuOrderDialog,
                                    onOpenHomeShelves: _openHomeShelvesDialog,
                                    onTitleLanguageChanged: (preference) => ref
                                        .read(
                                          titleLanguagePreferenceProvider
                                              .notifier,
                                        )
                                        .setPreference(preference),
                                    onReset: resetAppearance,
                                  ),
                                  SizedBox(height: layout.usesTvRail ? 5 : 10),
                                ],
                                if (_activeArea == _SettingsArea.playback) ...[
                                  if (!layout.usesTvRail) ...[
                                    const _SectionHeader(
                                      icon: Icons.play_circle_rounded,
                                      title: 'Playback & captions',
                                      subtitle:
                                          'Tune captions, player behavior, audio, skipping, and seeking.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _SettingsResponsiveColumns(
                                    forceSingleColumn: layout.usesTvRail,
                                    left: settingsSectionCard(
                                      key: const ValueKey(
                                        'settings-card-playback-captions',
                                      ),
                                      section: _SettingsSection.closedCaptions,
                                      subtitle:
                                          'Style subtitles for comfortable viewing on every screen.',
                                      child: _AppearanceActionRow(
                                        key: const ValueKey(
                                          'open-caption-studio',
                                        ),
                                        label: 'Caption Studio',
                                        subtitle:
                                            'Preview caption language, colors, and size before applying.',
                                        icon: Icons.closed_caption_rounded,
                                        focusNode: _preferredCaptionsFocus,
                                        onPressed: () => context.push(
                                          CaptionStudioScreen.routePath,
                                        ),
                                      ),
                                    ),
                                    right: settingsSectionCard(
                                      key: const ValueKey(
                                        'settings-card-playback-player',
                                      ),
                                      section: _SettingsSection.playerControls,
                                      subtitle:
                                          'Choose audio, skipping, seeking, and playback behavior.',
                                      child: customizationPanel(const {
                                        _CustomizationSection.playerControls,
                                      }, showReset: false),
                                    ),
                                  ),
                                  SizedBox(height: layout.usesTvRail ? 5 : 10),
                                ],
                                if (_activeArea == _SettingsArea.services) ...[
                                  if (!layout.usesTvRail) ...[
                                    const _SectionHeader(
                                      icon: Icons.hub_rounded,
                                      title: 'Sources & library',
                                      subtitle:
                                          'Connect providers and choose how episode sources are found.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _SettingsResponsiveColumns(
                                    forceSingleColumn: layout.usesTvRail,
                                    left: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-services-debrid',
                                          ),
                                          section:
                                              _SettingsSection.debridStreaming,
                                          subtitle:
                                              'Choose and securely connect the provider used to resolve streams.',
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _SettingsSelection<DebridService>(
                                                focusNode: _debridProviderFocus,
                                                label: 'Debrid provider',
                                                value:
                                                    preferences.debridProvider,
                                                options: [
                                                  for (final service
                                                      in DebridService.values)
                                                    _SettingsOption(
                                                      value: service,
                                                      label:
                                                          service.displayName,
                                                      detail:
                                                          switch (service) {
                                                            DebridService
                                                                .realDebrid =>
                                                              debrid
                                                                  .hasSavedToken,
                                                            DebridService
                                                                .torBox =>
                                                              torBox
                                                                  .hasSavedToken,
                                                            DebridService
                                                                .allDebrid =>
                                                              allDebrid
                                                                  .hasSavedToken,
                                                            DebridService
                                                                .premiumize =>
                                                              premiumize
                                                                  .hasSavedToken,
                                                          }
                                                          ? 'Connected'
                                                          : 'Not connected',
                                                    ),
                                                ],
                                                onSelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setDebridProvider,
                                                showDivider: true,
                                              ),
                                              switch (preferences
                                                  .debridProvider) {
                                                DebridService.realDebrid =>
                                                  _RealDebridPanel(
                                                    state: debrid,
                                                    onDisconnect: () => ref
                                                        .read(
                                                          realDebridSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .disconnect(),
                                                    onDeviceConnect: () =>
                                                        context.push(
                                                          '/pair/realdebrid',
                                                        ),
                                                    connectFocusNode:
                                                        _debridConnectFocus,
                                                  ),
                                                DebridService.torBox => _TorBoxPanel(
                                                  state: torBox,
                                                  tokenController:
                                                      _torBoxTokenController,
                                                  onSave: () async {
                                                    final saved = await ref
                                                        .read(
                                                          torBoxSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .saveAndValidate(
                                                          _torBoxTokenController
                                                              .text,
                                                        );
                                                    if (saved) {
                                                      _torBoxTokenController
                                                          .clear();
                                                    }
                                                  },
                                                  onDisconnect: () => ref
                                                      .read(
                                                        torBoxSettingsControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect(),
                                                  onDeviceConnect: () async {
                                                    await context.push(
                                                      '/pair/torbox',
                                                    );
                                                    await ref
                                                        .read(
                                                          torBoxSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .load();
                                                  },
                                                  actionFocusNode:
                                                      _torBoxActionFocus,
                                                  tokenFocusNode:
                                                      _torBoxTokenFocus,
                                                  saveFocusNode:
                                                      _torBoxSaveFocus,
                                                ),
                                                DebridService.allDebrid => _ApiKeyDebridPanel(
                                                  title: 'AllDebrid',
                                                  icon:
                                                      Icons.cloud_sync_rounded,
                                                  gradient: [
                                                    context.appPalette.accent,
                                                    context
                                                        .appPalette
                                                        .secondaryAccent,
                                                  ],
                                                  connected:
                                                      allDebrid.account != null,
                                                  hasSavedToken:
                                                      allDebrid.hasSavedToken,
                                                  connectedLabel: 'PREMIUM',
                                                  description:
                                                      allDebrid.account == null
                                                      ? 'Authorize with AllDebrid PIN, or enter a personal API key.'
                                                      : 'Connected as ${allDebrid.account!.username}. '
                                                            'Torrent files resolve through AllDebrid only.',
                                                  errorMessage:
                                                      allDebrid.errorMessage,
                                                  isLoading:
                                                      allDebrid.isLoading,
                                                  tokenController:
                                                      _allDebridTokenController,
                                                  tokenTitle:
                                                      'AllDebrid API key',
                                                  keyboardTitle:
                                                      'Enter AllDebrid API key',
                                                  connectLabel:
                                                      'Connect by PIN',
                                                  connectIcon:
                                                      Icons.qr_code_rounded,
                                                  onSave: () async {
                                                    final saved = await ref
                                                        .read(
                                                          allDebridSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .saveAndValidate(
                                                          _allDebridTokenController
                                                              .text,
                                                        );
                                                    if (saved) {
                                                      _allDebridTokenController
                                                          .clear();
                                                    }
                                                  },
                                                  onDisconnect: () => ref
                                                      .read(
                                                        allDebridSettingsControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect(),
                                                  onConnect: () async {
                                                    await context.push(
                                                      '/pair/alldebrid',
                                                    );
                                                    await ref
                                                        .read(
                                                          allDebridSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .load();
                                                  },
                                                  actionFocusNode:
                                                      _allDebridActionFocus,
                                                  tokenFocusNode:
                                                      _allDebridTokenFocus,
                                                  saveFocusNode:
                                                      _allDebridSaveFocus,
                                                ),
                                                DebridService.premiumize => _ApiKeyDebridPanel(
                                                  title: 'Premiumize',
                                                  icon:
                                                      Icons.cloud_queue_rounded,
                                                  gradient: [
                                                    context
                                                        .appPalette
                                                        .secondaryAccent,
                                                    context
                                                        .appPalette
                                                        .accentBright,
                                                  ],
                                                  connected:
                                                      premiumize.account !=
                                                      null,
                                                  hasSavedToken:
                                                      premiumize.hasSavedToken,
                                                  connectedLabel: 'PREMIUM',
                                                  description:
                                                      premiumize.account == null
                                                      ? 'Enter the API key from your Premiumize account page.'
                                                      : 'Connected as customer '
                                                            '${premiumize.account!.customerId}. '
                                                            'Torrent files resolve through Premiumize only.',
                                                  errorMessage:
                                                      premiumize.errorMessage,
                                                  isLoading:
                                                      premiumize.isLoading,
                                                  tokenController:
                                                      _premiumizeTokenController,
                                                  tokenTitle:
                                                      'Premiumize API key',
                                                  keyboardTitle:
                                                      'Enter Premiumize API key',
                                                  connectLabel:
                                                      'Connection help',
                                                  connectIcon:
                                                      Icons.key_rounded,
                                                  onSave: () async {
                                                    final saved = await ref
                                                        .read(
                                                          premiumizeSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .saveAndValidate(
                                                          _premiumizeTokenController
                                                              .text,
                                                        );
                                                    if (saved) {
                                                      _premiumizeTokenController
                                                          .clear();
                                                    }
                                                  },
                                                  onDisconnect: () => ref
                                                      .read(
                                                        premiumizeSettingsControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect(),
                                                  onConnect: () async {
                                                    await context.push(
                                                      '/pair/premiumize',
                                                    );
                                                    await ref
                                                        .read(
                                                          premiumizeSettingsControllerProvider
                                                              .notifier,
                                                        )
                                                        .load();
                                                  },
                                                  actionFocusNode:
                                                      _premiumizeActionFocus,
                                                  tokenFocusNode:
                                                      _premiumizeTokenFocus,
                                                  saveFocusNode:
                                                      _premiumizeSaveFocus,
                                                ),
                                              },
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    right: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-services-sources',
                                          ),
                                          section: _SettingsSection
                                              .sourcesStreamOrder,
                                          subtitle:
                                              'Choose which source types are searched and how results are ranked.',
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _StreamingSourcesPanel(
                                                preferences: preferences,
                                                debridFocusNode:
                                                    _debridStreamsFocus,
                                                webFocusNode: _webStreamsFocus,
                                                directTorrentFocusNode:
                                                    _directTorrentFocus,
                                                marketplaceFocusNode:
                                                    _marketplaceFocus,
                                                onDebridChanged: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setDebridStreamsEnabled,
                                                onWebChanged: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setWebStreamsEnabled,
                                                onDirectTorrentChanged:
                                                    _setDirectTorrentEnabled,
                                                onMarketplace: () =>
                                                    context.push(
                                                      '/settings/marketplace',
                                                    ),
                                              ),
                                              const SizedBox(height: 8),
                                              _StreamRankingPanel(
                                                preferences: preferences,
                                                debridSortFocusNode:
                                                    _debridSortFocus,
                                                sourcePriorityFocusNode:
                                                    _sourcePriorityFocus,
                                                webQualityFocusNode:
                                                    _webQualityFocus,
                                                onDebridSortSelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setDebridStreamSort,
                                                onSourcePrioritySelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setStreamSourcePriority,
                                                onWebQualitySelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setWebStreamQuality,
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (layout.usesTvRail)
                                          automaticSourceSelectionCard(),
                                        if (layout.usesTvRail)
                                          librariesAndFeaturesCard(),
                                        if (layout.usesTvRail)
                                          streamingPrivacyCard(),
                                      ],
                                    ),
                                  ),
                                  if (!layout.usesTvRail) ...[
                                    const SizedBox(height: 8),
                                    automaticSourceSelectionCard(),
                                    const SizedBox(height: 10),
                                  ],
                                ],
                                if (_activeArea == _SettingsArea.services &&
                                    !layout.usesTvRail) ...[
                                  _SettingsResponsiveColumns(
                                    left: librariesAndFeaturesCard(),
                                    right: streamingPrivacyCard(),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (_activeArea == _SettingsArea.accounts) ...[
                                  if (!layout.usesTvRail) ...[
                                    const _SectionHeader(
                                      icon: Icons.sync_alt_rounded,
                                      title: 'Accounts & activity',
                                      subtitle:
                                          'Profiles, anime tracking, notifications, and linked services.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _SettingsResponsiveColumns(
                                    forceSingleColumn: layout.usesTvRail,
                                    left: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-accounts-tracking',
                                          ),
                                          section:
                                              _SettingsSection.animeTracking,
                                          subtitle:
                                              'Connect a list provider and keep episode progress synchronized.',
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _SettingsSelection<
                                                TrackingProvider
                                              >(
                                                focusNode:
                                                    _trackingProviderFocus,
                                                label: 'Anime-list provider',
                                                value: preferences
                                                    .trackingProvider,
                                                options: [
                                                  for (final provider
                                                      in TrackingProvider
                                                          .values)
                                                    _SettingsOption(
                                                      value: provider,
                                                      label:
                                                          provider.displayName,
                                                      detail:
                                                          tracking.isConnected(
                                                            provider,
                                                          )
                                                          ? 'Connected as ${tracking.usernames[provider]}'
                                                          : 'Not connected',
                                                    ),
                                                ],
                                                onSelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setTrackingProvider,
                                                showDivider: true,
                                              ),
                                              if (preferences
                                                      .trackingProvider !=
                                                  TrackingProvider.simkl)
                                                _TrackingPanel(
                                                  provider: preferences
                                                      .trackingProvider,
                                                  color: switch (preferences
                                                      .trackingProvider) {
                                                    TrackingProvider.anilist =>
                                                      context
                                                          .appPalette
                                                          .accentBright,
                                                    TrackingProvider
                                                        .myAnimeList =>
                                                      const Color(0xFFB41F3D),
                                                    TrackingProvider.kitsu =>
                                                      const Color(0xFFFD8320),
                                                    TrackingProvider.simkl =>
                                                      const Color(0xFF32C8FF),
                                                  },
                                                  description: switch (preferences
                                                      .trackingProvider) {
                                                    TrackingProvider.anilist =>
                                                      'Seasonal discovery, lists, and automatic episode progress.',
                                                    TrackingProvider
                                                        .myAnimeList =>
                                                      'Sync watch progress and MAL statuses automatically.',
                                                    TrackingProvider.kitsu =>
                                                      'Sync Kitsu lists, episode progress, and status securely.',
                                                    TrackingProvider.simkl =>
                                                      'Sync watch progress and SIMKL statuses automatically.',
                                                  },
                                                  username:
                                                      tracking
                                                          .usernames[preferences
                                                          .trackingProvider],
                                                  error:
                                                      tracking
                                                          .errors[preferences
                                                          .trackingProvider],
                                                  isLoading: tracking.isLoading,
                                                  onConnect: () async {
                                                    await context.push(
                                                      switch (preferences
                                                          .trackingProvider) {
                                                        TrackingProvider
                                                            .anilist =>
                                                          '/pair/anilist',
                                                        TrackingProvider
                                                            .myAnimeList =>
                                                          '/pair/myanimelist',
                                                        TrackingProvider
                                                            .kitsu =>
                                                          '/pair/kitsu',
                                                        TrackingProvider
                                                            .simkl =>
                                                          '/pair/simkl',
                                                      },
                                                    );
                                                    await ref
                                                        .read(
                                                          trackingAccountsControllerProvider
                                                              .notifier,
                                                        )
                                                        .load();
                                                  },
                                                  onDisconnect: () => ref
                                                      .read(
                                                        trackingAccountsControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect(
                                                        preferences
                                                            .trackingProvider,
                                                      ),
                                                  onSaveToken: (token) => ref
                                                      .read(
                                                        trackingAccountsControllerProvider
                                                            .notifier,
                                                      )
                                                      .save(
                                                        preferences
                                                            .trackingProvider,
                                                        token,
                                                      ),
                                                  focusNode: switch (preferences
                                                      .trackingProvider) {
                                                    TrackingProvider.anilist =>
                                                      _anilistFocus,
                                                    TrackingProvider
                                                        .myAnimeList =>
                                                      _malFocus,
                                                    TrackingProvider.kitsu =>
                                                      _kitsuFocus,
                                                    TrackingProvider.simkl =>
                                                      _simklFocus,
                                                  },
                                                  tokenFocusNode:
                                                      preferences
                                                              .trackingProvider ==
                                                          TrackingProvider
                                                              .anilist
                                                      ? _anilistTokenFocus
                                                      : _malTokenFocus,
                                                  saveFocusNode:
                                                      preferences
                                                              .trackingProvider ==
                                                          TrackingProvider
                                                              .anilist
                                                      ? _anilistSaveFocus
                                                      : _malSaveFocus,
                                                  allowManualToken:
                                                      preferences
                                                          .trackingProvider !=
                                                      TrackingProvider.kitsu,
                                                  disconnectFocusNode:
                                                      _trackingDisconnectFocus,
                                                ),
                                              _SimklPanel(
                                                state: simkl,
                                                focusNode: _simklFocus,
                                                onConnect: () async {
                                                  await context.push(
                                                    '/pair/simkl',
                                                  );
                                                  await ref
                                                      .read(
                                                        trackingAccountsControllerProvider
                                                            .notifier,
                                                      )
                                                      .load();
                                                  await ref
                                                      .read(
                                                        simklAccountControllerProvider
                                                            .notifier,
                                                      )
                                                      .load(force: true);
                                                },
                                                onDisconnect: () async {
                                                  await ref
                                                      .read(
                                                        trackingAccountsControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect(
                                                        TrackingProvider.simkl,
                                                      );
                                                  await ref
                                                      .read(
                                                        simklAccountControllerProvider
                                                            .notifier,
                                                      )
                                                      .disconnect();
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-accounts-profiles',
                                          ),
                                          section: _SettingsSection.profiles,
                                          subtitle:
                                              'Manage local viewers and their separate preferences.',
                                          child: _LocalProfilesPanel(
                                            state: localProfiles,
                                            focusNode: _localProfilesFocus,
                                          ),
                                        ),
                                      ],
                                    ),
                                    right: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-accounts-behavior',
                                          ),
                                          section: _SettingsSection
                                              .progressNotifications,
                                          subtitle:
                                              'Choose when progress syncs and which episode alerts appear.',
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _SettingsSelection<
                                                TrackerUpdateThreshold
                                              >(
                                                key: const ValueKey(
                                                  'settings-tracking-update-threshold',
                                                ),
                                                focusNode:
                                                    _trackingThresholdFocus,
                                                label:
                                                    'When to update episode progress',
                                                value: preferences
                                                    .trackerUpdateThreshold,
                                                options: [
                                                  for (final threshold
                                                      in TrackerUpdateThreshold
                                                          .values)
                                                    _SettingsOption(
                                                      value: threshold,
                                                      label:
                                                          threshold.displayName,
                                                      detail:
                                                          threshold.description,
                                                    ),
                                                ],
                                                onSelected: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setTrackerUpdateThreshold,
                                                showDivider: true,
                                              ),
                                              const _SettingsSupportingText(
                                                'Watch status and episode progress follow the same timing. '
                                                'Trackers count the current episode as watched at the selected point.',
                                              ),
                                              _AppearanceToggleRow(
                                                key: const ValueKey(
                                                  'settings-sub-episode-notifications',
                                                ),
                                                label: 'Sub & simulcast alerts',
                                                subtitle:
                                                    'Notify when a subtitled or simulcast episode reaches its normal airtime.',
                                                icon: Icons.subtitles_outlined,
                                                value: preferences
                                                    .subEpisodeNotificationsEnabled,
                                                focusNode:
                                                    _subEpisodeNotificationsFocus,
                                                showDivider: true,
                                                onChanged: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setSubEpisodeNotificationsEnabled,
                                              ),
                                              _AppearanceToggleRow(
                                                key: const ValueKey(
                                                  'settings-dub-episode-notifications',
                                                ),
                                                label: 'Verified dub alerts',
                                                subtitle:
                                                    'Notify only when a dubbed episode has a verified release schedule.',
                                                icon: Icons
                                                    .record_voice_over_outlined,
                                                value: preferences
                                                    .dubEpisodeNotificationsEnabled,
                                                focusNode:
                                                    _dubEpisodeNotificationsFocus,
                                                onChanged: ref
                                                    .read(
                                                      settingsPreferencesProvider
                                                          .notifier,
                                                    )
                                                    .setDubEpisodeNotificationsEnabled,
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (layout.usesTvRail)
                                          discordPresenceCard(),
                                      ],
                                    ),
                                  ),
                                  if (!layout.usesTvRail)
                                    const SizedBox(height: 10),
                                ],
                                if (_activeArea == _SettingsArea.system) ...[
                                  if (PlatformCapabilities.windows) ...[
                                    settingsSectionCard(
                                      key: const ValueKey(
                                        'settings-windows-controls',
                                      ),
                                      section: _SettingsSection.windowsControls,
                                      subtitle:
                                          'Keyboard, interface size and background downloads on this PC.',
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _AppearanceActionRow(
                                            key: const ValueKey(
                                              'settings-keyboard-shortcuts',
                                            ),
                                            label: 'Keyboard shortcuts',
                                            focusNode: _keyboardShortcutsFocus,
                                            subtitle:
                                                'View, reassign or reset Windows keyboard controls.',
                                            icon: Icons
                                                .keyboard_command_key_rounded,
                                            onPressed: () => context.push(
                                              KeyboardShortcutsScreen.routePath,
                                            ),
                                          ),
                                          const DesktopPreferencesPanel(),
                                          const _WindowsControllerHelp(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  if (!layout.usesTvRail) ...[
                                    const _SectionHeader(
                                      icon: Icons.settings_rounded,
                                      title: 'App & support',
                                      subtitle:
                                          'Manage this device, updates, diagnostics, privacy, storage, and legal information.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _SettingsResponsiveColumns(
                                    forceSingleColumn: layout.usesTvRail,
                                    left: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-system-support',
                                          ),
                                          section:
                                              _SettingsSection.deviceSupport,
                                          subtitle:
                                              'Run setup again or calibrate this device.',
                                          child: Column(
                                            children: [
                                              _AppearanceActionRow(
                                                key: const ValueKey(
                                                  'settings-run-setup-again',
                                                ),
                                                label: 'Run setup again',
                                                subtitle:
                                                    'Change setup method or reconnect your services.',
                                                icon:
                                                    Icons.auto_awesome_rounded,
                                                focusNode: _setupFocus,
                                                showDivider: true,
                                                onPressed: () => context.push(
                                                  SetupMethodScreen
                                                      .restartLocation,
                                                ),
                                              ),
                                              _AppearanceActionRow(
                                                label: 'Device calibration',
                                                subtitle:
                                                    'Adjust display fit, input, and playback compatibility.',
                                                icon: Icons.tune_rounded,
                                                focusNode: _calibrationFocus,
                                                onPressed: () => context.push(
                                                  '/settings/device-setup',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    right: _SettingsCardLane(
                                      children: [
                                        settingsSectionCard(
                                          key: const ValueKey(
                                            'settings-card-system-updates',
                                          ),
                                          section: _SettingsSection.appUpdates,
                                          subtitle:
                                              'Stable public releases download directly to this device.',
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              _AppUpdatePanel(
                                                forceSingleColumn: isTelevision,
                                                state: appUpdate,
                                                automaticFocusNode:
                                                    _automaticUpdatesFocus,
                                                checkFocusNode:
                                                    _checkUpdatesFocus,
                                                onToggleAutomatic: () => ref
                                                    .read(
                                                      appUpdateControllerProvider
                                                          .notifier,
                                                    )
                                                    .setAutomaticUpdates(
                                                      !appUpdate
                                                          .automaticUpdates,
                                                    ),
                                                onCheckOrInstall: () {
                                                  final controller = ref.read(
                                                    appUpdateControllerProvider
                                                        .notifier,
                                                  );
                                                  if (appUpdate
                                                          .downloadedPath !=
                                                      null) {
                                                    controller
                                                        .installDownloadedUpdate();
                                                  } else if (appUpdate.phase ==
                                                          AppUpdatePhase
                                                              .available &&
                                                      appUpdate.release !=
                                                          null) {
                                                    controller.downloadUpdate(
                                                      launchInstaller: true,
                                                    );
                                                  } else {
                                                    controller.checkForUpdates(
                                                      launchInstaller: true,
                                                    );
                                                  }
                                                },
                                              ),
                                              const SizedBox(height: 8),
                                              _DeveloperUpdatePanel(
                                                state: appUpdate,
                                                channelFocusNode:
                                                    _updateChannelFocus,
                                                releaseHistoryFocusNode:
                                                    _releaseHistoryFocus,
                                                onChannelSelected: ref
                                                    .read(
                                                      appUpdateControllerProvider
                                                          .notifier,
                                                    )
                                                    .setUpdateChannel,
                                                onRefreshHistory: () async {
                                                  final controller = ref.read(
                                                    appUpdateControllerProvider
                                                        .notifier,
                                                  );
                                                  await controller
                                                      .refreshReleaseHistory();
                                                  if (!mounted) {
                                                    return const <
                                                      AppReleaseInfo
                                                    >[];
                                                  }
                                                  return ref
                                                      .read(
                                                        appUpdateControllerProvider,
                                                      )
                                                      .releaseHistory;
                                                },
                                                onReleaseSelected: ref
                                                    .read(
                                                      appUpdateControllerProvider
                                                          .notifier,
                                                    )
                                                    .installReleaseFromHistory,
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (layout.usesTvRail)
                                          experimentalOptionsCard(),
                                        if (layout.usesTvRail) communityCard(),
                                        if (layout.usesTvRail)
                                          storageAndResetCard(),
                                        if (layout.usesTvRail)
                                          legalNoticesCard(),
                                        if (layout.usesTvRail)
                                          privacyAndDiagnosticsCard(),
                                      ],
                                    ),
                                  ),
                                  if (!layout.usesTvRail)
                                    const SizedBox(height: 12),
                                ],
                                if (_activeArea == _SettingsArea.accounts &&
                                    !layout.usesTvRail) ...[
                                  discordPresenceCard(),
                                  const SizedBox(height: 12),
                                ],
                                if (_activeArea == _SettingsArea.system &&
                                    !layout.usesTvRail) ...[
                                  _SettingsResponsiveColumns(
                                    left: communityCard(),
                                    right: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        experimentalOptionsCard(),
                                        const SizedBox(height: 12),
                                        storageAndResetCard(),
                                        const SizedBox(height: 12),
                                        legalNoticesCard(),
                                        const SizedBox(height: 12),
                                        privacyAndDiagnosticsCard(),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return FocusScope(
      node: _settingsScreenFocusScope,
      onKeyEvent: _handleSettingsPageKey,
      child: PlatformCapabilities.windows
          ? DesktopInteractionScope(
              enabled: true,
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(visualDensity: VisualDensity.compact),
                child: SelectionArea(child: shell),
              ),
            )
          : shell,
    );
  }
}

class _DesktopSettingsContentWidth extends StatelessWidget {
  const _DesktopSettingsContentWidth({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      DesktopInteractionScope.enabledOf(context)
      ? Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: child,
          ),
        )
      : child;
}

class _SettingsAreaTabs extends StatelessWidget {
  const _SettingsAreaTabs({
    required this.selected,
    required this.focusNodes,
    required this.autofocusSelected,
    required this.onSelected,
  });

  final _SettingsArea selected;
  final Map<_SettingsArea, FocusNode> focusNodes;
  final bool autofocusSelected;
  final ValueChanged<_SettingsArea> onSelected;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    if (PlatformCapabilities.windows) {
      return Wrap(
        key: const ValueKey('windows-settings-tabs'),
        runSpacing: 4,
        children: [
          for (final area in _SettingsArea.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton.icon(
                key: ValueKey('settings-area-${area.name}'),
                focusNode: focusNodes[area],
                autofocus: autofocusSelected && area == selected,
                onPressed: () => onSelected(area),
                icon: Icon(area.icon, size: 17),
                label: Text(
                  context.tr(area.label),
                  style: const TextStyle(fontSize: 13),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  foregroundColor: selected == area
                      ? context.appPalette.accentBright
                      : context.appPalette.mutedText,
                  backgroundColor: selected == area
                      ? context.appPalette.accent.withValues(alpha: .12)
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    Widget tab(_SettingsArea area, {required bool compact}) {
      final active = area == selected;
      final label = area.label;
      return TvFocusable(
        key: ValueKey('settings-area-${area.name}'),
        focusNode: focusNodes[area],
        autofocus:
            area == selected &&
            (autofocusSelected || selected != _SettingsArea.appearance),
        onPressed: () => onSelected(area),
        focusScale: 1.01,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: BoxConstraints(
            minWidth: compact ? 0 : (tvScale ? 104 : 150),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 3 : (tvScale ? 8 : 16),
            vertical: compact ? 10 : (tvScale ? 4 : 10),
          ),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      context.appPalette.accent.withValues(alpha: .34),
                      context.appPalette.accent.withValues(alpha: .12),
                      Colors.transparent,
                    ],
                    stops: const [0, .56, 1],
                  )
                : null,
            border: Border(
              bottom: BorderSide(
                color: active
                    ? context.appPalette.accentBright
                    : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: LocalizedText(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: active
                          ? context.appPalette.primaryText
                          : context.appPalette.mutedText,
                      fontSize: compact ? 10 : (tvScale ? 16 : 22),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        if (compact) {
          return SizedBox(
            height: 50,
            child: Row(
              children: [
                for (final area in _SettingsArea.values) ...[
                  if (area != _SettingsArea.values.first)
                    const SizedBox(width: 2),
                  Expanded(child: tab(area, compact: true)),
                ],
              ],
            ),
          );
        }
        if (tvScale) {
          return SizedBox(
            height: 38,
            child: Row(
              children: [
                for (
                  var index = 0;
                  index < _SettingsArea.values.length;
                  index++
                ) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Expanded(
                    child: tab(_SettingsArea.values[index], compact: false),
                  ),
                ],
              ],
            ),
          );
        }
        return SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            itemCount: _SettingsArea.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) =>
                tab(_SettingsArea.values[index], compact: false),
          ),
        );
      },
    );
  }
}

class _SettingsSearchHeader extends StatelessWidget {
  const _SettingsSearchHeader({
    required this.controller,
    required this.searchFocusNode,
    required this.toggleAllFocusNode,
    required this.resultFocusNodes,
    required this.results,
    required this.resultsVisible,
    required this.editing,
    required this.activeArea,
    required this.allExpanded,
    required this.onChanged,
    required this.onEditingChanged,
    required this.onToggleAll,
    required this.onResultSelected,
    required this.onExitLeft,
    required this.onExitRight,
    required this.onExitDown,
  });

  final TextEditingController controller;
  final FocusNode searchFocusNode;
  final FocusNode toggleAllFocusNode;
  final List<FocusNode> resultFocusNodes;
  final List<_SettingsSearchMatch> results;
  final bool resultsVisible;
  final bool editing;
  final _SettingsArea activeArea;
  final bool allExpanded;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback onToggleAll;
  final ValueChanged<_SettingsSearchMatch> onResultSelected;
  final VoidCallback onExitLeft;
  final VoidCallback onExitRight;
  final VoidCallback onExitDown;

  @override
  Widget build(BuildContext context) {
    final search = Expanded(
      child: TvTextInput(
        key: const ValueKey('settings-search-field'),
        controller: controller,
        focusNode: searchFocusNode,
        autofocus: false,
        labelText: 'Search settings',
        hintText: 'Search settings',
        keyboardTitle: 'Search settings',
        variant: TvTextInputVariant.headerSearch,
        compactHeader: true,
        onChanged: onChanged,
        onSubmitted: onChanged,
        onEditingChanged: onEditingChanged,
        onExitLeft: onExitLeft,
        onExitRight: toggleAllFocusNode.requestFocus,
        onExitDown: () {
          if (resultsVisible && results.isNotEmpty) {
            resultFocusNodes.first.requestFocus();
          } else {
            onExitDown();
          }
        },
      ),
    );
    final content = Column(
      key: const ValueKey('settings-tv-header-tools'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            search,
            const SizedBox(width: 10),
            _SettingsToggleAllButton(
              key: const ValueKey('settings-toggle-all-sections'),
              focusNode: toggleAllFocusNode,
              label: allExpanded ? 'Collapse all' : 'Expand all',
              semanticLabel:
                  '${allExpanded ? 'Collapse' : 'Expand'} all ${activeArea.label} sections',
              expanded: allExpanded,
              onPressed: onToggleAll,
              onExitLeft: searchFocusNode.requestFocus,
              onExitRight: onExitRight,
              onExitDown: onExitDown,
            ),
          ],
        ),
        if (resultsVisible) ...[
          const SizedBox(height: 8),
          // Match the search field exactly: 148px action + 10px gap occupy
          // the right side of the toolbar at every supported TV width.
          Padding(
            padding: const EdgeInsets.only(right: 158),
            child: _SettingsSearchResults(
              results: results,
              focusNodes: resultFocusNodes,
              onSelected: onResultSelected,
              onReturnToSearch: searchFocusNode.requestFocus,
              onExitDown: onExitDown,
            ),
          ),
        ],
      ],
    );
    return Shortcuts(
      // Keep this ancestry stable while the Android keyboard opens. Swapping
      // between a bare child and Shortcuts would remount TvTextInput and end
      // device-keyboard editing immediately. Empty shortcuts still let arrow
      // keys move the text cursor while editing.
      shortcuts: editing
          ? const <ShortcutActivator, Intent>{}
          : const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.arrowLeft):
                  DirectionalFocusIntent(TraversalDirection.left),
              SingleActivator(LogicalKeyboardKey.arrowRight):
                  DirectionalFocusIntent(TraversalDirection.right),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  DirectionalFocusIntent(TraversalDirection.up),
              SingleActivator(LogicalKeyboardKey.arrowDown):
                  DirectionalFocusIntent(TraversalDirection.down),
            },
      child: Actions(
        actions: <Type, Action<Intent>>{
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) {
              final current = FocusManager.instance.primaryFocus;
              if (current == searchFocusNode) {
                switch (intent.direction) {
                  case TraversalDirection.left:
                    onExitLeft();
                  case TraversalDirection.right:
                    toggleAllFocusNode.requestFocus();
                  case TraversalDirection.down:
                    if (resultsVisible && results.isNotEmpty) {
                      resultFocusNodes.first.requestFocus();
                    } else {
                      onExitDown();
                    }
                  case TraversalDirection.up:
                    break;
                }
                return null;
              }
              if (current == toggleAllFocusNode) {
                switch (intent.direction) {
                  case TraversalDirection.left:
                    searchFocusNode.requestFocus();
                  case TraversalDirection.right:
                    onExitRight();
                  case TraversalDirection.down:
                    onExitDown();
                  case TraversalDirection.up:
                    break;
                }
                return null;
              }
              final resultIndex = resultFocusNodes.indexOf(current!);
              if (resultIndex >= 0 && resultIndex < results.length) {
                switch (intent.direction) {
                  case TraversalDirection.left:
                    searchFocusNode.requestFocus();
                  case TraversalDirection.up:
                    (resultIndex == 0
                            ? searchFocusNode
                            : resultFocusNodes[resultIndex - 1])
                        .requestFocus();
                  case TraversalDirection.down:
                    if (resultIndex == results.length - 1) {
                      onExitDown();
                    } else {
                      resultFocusNodes[resultIndex + 1].requestFocus();
                    }
                  case TraversalDirection.right:
                    break;
                }
              }
              return null;
            },
          ),
        },
        child: content,
      ),
    );
  }
}

class _SettingsToggleAllButton extends StatelessWidget {
  const _SettingsToggleAllButton({
    required this.focusNode,
    required this.label,
    required this.semanticLabel,
    required this.expanded,
    required this.onPressed,
    required this.onExitLeft,
    required this.onExitRight,
    required this.onExitDown,
    super.key,
  });

  final FocusNode focusNode;
  final String label;
  final String semanticLabel;
  final bool expanded;
  final VoidCallback onPressed;
  final VoidCallback onExitLeft;
  final VoidCallback onExitRight;
  final VoidCallback onExitDown;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 148,
    height: 44,
    child: Semantics(
      button: true,
      label: semanticLabel,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: TvFocusable(
          focusNode: focusNode,
          borderRadius: BorderRadius.circular(9),
          focusScale: 1.01,
          onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
            event,
            TvDirectionalFocusCallbacks(
              left: onExitLeft,
              right: onExitRight,
              down: onExitDown,
            ),
          ),
          onPressed: onPressed,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .76),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: context.appPalette.primaryText.withValues(alpha: .28),
                width: 1.2,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    expanded
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    size: 20,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: LocalizedText(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SettingsSearchResults extends StatelessWidget {
  const _SettingsSearchResults({
    required this.results,
    required this.focusNodes,
    required this.onSelected,
    required this.onReturnToSearch,
    required this.onExitDown,
  });

  final List<_SettingsSearchMatch> results;
  final List<FocusNode> focusNodes;
  final ValueChanged<_SettingsSearchMatch> onSelected;
  final VoidCallback onReturnToSearch;
  final VoidCallback onExitDown;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return Semantics(
        liveRegion: true,
        label: 'No matching settings found',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: _settingsSearchResultsDecoration(context),
          child: LocalizedText(
            'No matching settings',
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        92;
    final maxResultsHeight = availableHeight.clamp(120.0, 330.0);
    void focusResult(int index) {
      requestTvFocusAndReveal(focusNodes[index]);
    }

    return Semantics(
      container: true,
      liveRegion: true,
      label:
          '${results.length} matching setting${results.length == 1 ? '' : 's'}',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxResultsHeight),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: _settingsSearchResultsDecoration(context),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < results.length; index++)
                  _SettingsSearchResultButton(
                    key: ValueKey(_settingsSearchResultKey(results[index])),
                    match: results[index],
                    focusNode: focusNodes[index],
                    onPressed: () => onSelected(results[index]),
                    onExitLeft: onReturnToSearch,
                    onExitUp: index == 0
                        ? onReturnToSearch
                        : () => focusResult(index - 1),
                    onExitDown: index == results.length - 1
                        ? onExitDown
                        : () => focusResult(index + 1),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _settingsSearchResultsDecoration(BuildContext context) =>
    BoxDecoration(
      color: Color.alphaBlend(
        context.appPalette.accent.withValues(alpha: .08),
        context.appPalette.background,
      ),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _settingsBorderColor(context, .24)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .52),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    );

class _SettingsSearchResultButton extends StatelessWidget {
  const _SettingsSearchResultButton({
    required this.match,
    required this.focusNode,
    required this.onPressed,
    required this.onExitLeft,
    required this.onExitUp,
    required this.onExitDown,
    super.key,
  });

  final _SettingsSearchMatch match;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback onExitLeft;
  final VoidCallback onExitUp;
  final VoidCallback onExitDown;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '${match.matchedLabel}, ${match.section.area.label}, ${match.section.title}',
    onTap: onPressed,
    child: ExcludeSemantics(
      child: TvFocusable(
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(7),
        focusScale: 1.01,
        onKeyEvent: (_, event) => handleTvDirectionalFocusEvent(
          event,
          TvDirectionalFocusCallbacks(
            left: onExitLeft,
            up: onExitUp,
            down: onExitDown,
          ),
        ),
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 18,
                color: context.appPalette.secondaryAccent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LocalizedText(
                      match.matchedLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    LocalizedText(
                      '${context.tr(match.section.area.label)}  ›  ${context.tr(match.section.title)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appPalette.mutedText,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, size: 16),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SettingsResponsiveColumns extends StatelessWidget {
  const _SettingsResponsiveColumns({
    required this.left,
    required this.right,
    this.leftFlex = 1,
    this.rightFlex = 1,
    this.gap = 20,
    this.forceSingleColumn = false,
  });

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final double gap;
  final bool forceSingleColumn;
  static const double _breakpoint = 800;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (forceSingleColumn || DesktopInteractionScope.enabledOf(context)) {
        return _SettingsCardLane(children: [left, right]);
      }
      if (constraints.maxWidth < _breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: 18), right],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: leftFlex, child: left),
          SizedBox(width: _usesTvSettingsScale(context) ? 8 : gap),
          Expanded(flex: rightFlex, child: right),
        ],
      );
    },
  );
}

class _SettingsCardLane extends StatelessWidget {
  const _SettingsCardLane({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var index = 0; index < children.length; index++) ...[
        if (index > 0) const SizedBox(height: 8),
        children[index],
      ],
    ],
  );
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.child,
    this.collapsible = false,
    this.expanded = true,
    this.focusNode,
    this.onExpandedChanged,
    super.key,
  });

  final _SettingsSection section;
  final String title;
  final String subtitle;
  final Widget child;
  final bool collapsible;
  final bool expanded;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  Widget build(BuildContext context) => _SettingsCardFrame(
    section: section,
    title: title,
    subtitle: subtitle,
    collapsible: collapsible,
    expanded: expanded,
    focusNode: focusNode,
    onExpandedChanged: onExpandedChanged,
    child: child,
  );
}

class _SettingsCardFrame extends StatelessWidget {
  const _SettingsCardFrame({
    required this.title,
    required this.child,
    this.subtitle,
    this.section,
    this.collapsible = false,
    this.expanded = true,
    this.focusNode,
    this.onExpandedChanged,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final _SettingsSection? section;
  final bool collapsible;
  final bool expanded;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (subtitle case final detail?) ...[
          SizedBox(height: tvScale ? 2 : 4),
          LocalizedText(
            detail,
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: tvScale ? 11 : 11,
              height: 1.3,
            ),
          ),
        ],
        SizedBox(height: tvScale ? 5 : 10),
        SizedBox(
          width: double.infinity,
          key: section == null
              ? null
              : ValueKey('settings-section-content-${section!.slug}'),
          child: _SettingsCardScope(child: child),
        ),
      ],
    );
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (collapsible && section != null)
            _SettingsCollapsibleCardHeader(
              key: ValueKey('settings-section-toggle-${section!.slug}'),
              title: title,
              expanded: expanded,
              focusNode: focusNode,
              onPressed: () => onExpandedChanged?.call(!expanded),
            )
          else
            _AppearanceCardTitle(title),
          if (!collapsible || expanded) body,
        ],
      ),
    );
  }
}

class _SettingsCollapsibleCardHeader extends StatelessWidget {
  const _SettingsCollapsibleCardHeader({
    required this.title,
    required this.expanded,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final String title;
  final bool expanded;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: expanded,
    label: '$title, ${expanded ? 'expanded' : 'collapsed'}',
    onTap: onPressed,
    child: ExcludeSemantics(
      child: TvFocusable(
        focusNode: focusNode,
        focusScale: 1.005,
        borderRadius: BorderRadius.circular(7),
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: Row(
            children: [
              Expanded(child: _AppearanceCardTitle(title)),
              AnimatedRotation(
                turns: expanded ? .5 : 0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: _usesTvSettingsScale(context) ? 22 : 24,
                  color: context.appPalette.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SettingsCardScope extends InheritedWidget {
  const _SettingsCardScope({required super.child});

  static bool isInset(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettingsCardScope>() != null;

  @override
  bool updateShouldNotify(_SettingsCardScope oldWidget) => false;
}

class _AppearanceSettingsLayout extends StatelessWidget {
  const _AppearanceSettingsLayout({
    required this.usesTvListLayout,
    required this.preferences,
    required this.titlePreference,
    required this.controller,
    required this.themeStudioFocusNode,
    required this.interfaceLanguageFocusNode,
    required this.titleLanguageFocusNode,
    required this.showTitleStyleFocusNode,
    required this.navigationSizeFocusNode,
    required this.menuOrderFocusNode,
    required this.resetFocusNode,
    required this.featuredFocusNode,
    required this.posterMetadataFocusNode,
    required this.displayOptionsFirstFocusNode,
    required this.cardDetailsFocusNode,
    required this.inputFeedbackFirstFocusNode,
    required this.keyboardShortcutsFocusNode,
    required this.clickSoundsFocusNode,
    required this.expandedSections,
    required this.sectionFocusNodes,
    required this.onSectionExpandedChanged,
    required this.onOpenThemeStudio,
    required this.onOpenMenuOrder,
    required this.onOpenHomeShelves,
    required this.onTitleLanguageChanged,
    required this.onReset,
  });

  final bool usesTvListLayout;
  final SettingsPreferences preferences;
  final TitleLanguagePreference titlePreference;
  final SettingsPreferencesController controller;
  final FocusNode themeStudioFocusNode;
  final FocusNode interfaceLanguageFocusNode;
  final FocusNode titleLanguageFocusNode;
  final FocusNode showTitleStyleFocusNode;
  final FocusNode navigationSizeFocusNode;
  final FocusNode menuOrderFocusNode;
  final FocusNode resetFocusNode;
  final FocusNode featuredFocusNode;
  final FocusNode posterMetadataFocusNode;
  final FocusNode displayOptionsFirstFocusNode;
  final FocusNode cardDetailsFocusNode;
  final FocusNode inputFeedbackFirstFocusNode;
  final FocusNode keyboardShortcutsFocusNode;
  final FocusNode clickSoundsFocusNode;
  final Set<_SettingsSection> expandedSections;
  final Map<_SettingsSection, FocusNode> sectionFocusNodes;
  final void Function(_SettingsSection section, bool expanded)
  onSectionExpandedChanged;
  final VoidCallback onOpenThemeStudio;
  final VoidCallback onOpenMenuOrder;
  final VoidCallback onOpenHomeShelves;
  final ValueChanged<TitleLanguagePreference> onTitleLanguageChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final usesTvDashboard =
        mediaSize.width >= 900 && mediaSize.width > mediaSize.height;
    Widget paletteDots() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in const [
          Color(0xFFFF466C),
          Color(0xFF6B35D8),
          Color(0xFF168EE8),
          Color(0xFF10B7C7),
          Color(0xFFFFB323),
        ]) ...[
          Container(
            width: usesTvDashboard ? 18 : 18,
            height: usesTvDashboard ? 18 : 18,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          if (color != const Color(0xFFFFB323))
            SizedBox(width: usesTvDashboard ? 4 : 4),
        ],
      ],
    );

    final themeAndDisplay = _AppearanceCard(
      key: const ValueKey('appearance-theme-display-card'),
      section: _SettingsSection.themeDisplay,
      title: 'Theme & display',
      subtitle: 'Colors, screen layout, and home navigation.',
      collapsible: usesTvListLayout,
      expanded: expandedSections.contains(_SettingsSection.themeDisplay),
      focusNode: sectionFocusNodes[_SettingsSection.themeDisplay],
      onExpandedChanged: (expanded) =>
          onSectionExpandedChanged(_SettingsSection.themeDisplay, expanded),
      children: [
        _AppearanceActionRow(
          key: const ValueKey('open-theme-studio'),
          label: 'Theme Studio',
          icon: Icons.palette_outlined,
          focusNode: themeStudioFocusNode,
          // The fixed Settings search is the intentional entry point on TV.
          // Phone/tablet keeps the existing direct-layout autofocus behavior.
          autofocus: !usesTvListLayout,
          trailing: paletteDots(),
          showDivider: true,
          onPressed: onOpenThemeStudio,
        ),
        _AppearanceActionRow(
          key: const ValueKey('open-display-studio'),
          label: 'Display Studio',
          subtitle:
              'Preview size, layout, cards, and navigation before applying.',
          icon: Icons.tune_rounded,
          focusNode: featuredFocusNode,
          showDivider: true,
          onPressed: () => context.push(DisplayStudioScreen.routePath),
        ),
        _AppearanceActionRow(
          key: const ValueKey('settings-appearance-reset'),
          label: 'Reset appearance and navigation',
          icon: Icons.refresh_rounded,
          focusNode: resetFocusNode,
          showChevron: false,
          destructive: true,
          onPressed: onReset,
        ),
      ],
    );

    final languageAndTitles = _AppearanceCard(
      key: const ValueKey('appearance-language-titles-card'),
      section: _SettingsSection.languageTitles,
      title: 'Language & titles',
      subtitle: 'Choose the app language and how show names appear.',
      collapsible: usesTvListLayout,
      expanded: expandedSections.contains(_SettingsSection.languageTitles),
      focusNode: sectionFocusNodes[_SettingsSection.languageTitles],
      onExpandedChanged: (expanded) =>
          onSectionExpandedChanged(_SettingsSection.languageTitles, expanded),
      children: [
        _AppearanceSelectionRow<AppLanguage>(
          key: const ValueKey('settings-app-language'),
          label: 'App language',
          icon: Icons.translate_rounded,
          value: preferences.interfaceLanguage,
          valueLabel: preferences.interfaceLanguage.nativeName,
          translateValue: false,
          focusNode: interfaceLanguageFocusNode,
          options: [
            for (final language in AppLanguage.values)
              _SettingsOption(
                value: language,
                label: language.nativeName,
                translateLabel: false,
                detail:
                    'Also sets preferred audio and captions. You can change them separately in Playback.',
              ),
          ],
          onSelected: controller.setInterfaceLanguage,
          showDivider: true,
        ),
        _AppearanceSelectionRow<TitleLanguagePreference>(
          key: const ValueKey('settings-appearance-title-language'),
          label: 'Title language',
          icon: Icons.language_rounded,
          value: titlePreference,
          valueLabel: titlePreference.displayName,
          focusNode: titleLanguageFocusNode,
          options: [
            for (final language in TitleLanguagePreference.values)
              _SettingsOption(value: language, label: language.displayName),
          ],
          onSelected: onTitleLanguageChanged,
          showDivider: true,
        ),
        _AppearanceSelectionRow<ShowTitleStyle>(
          key: const ValueKey('settings-appearance-show-title-style'),
          label: 'Show title style',
          icon: Icons.title_rounded,
          value: preferences.showTitleStyle,
          valueLabel: preferences.showTitleStyle.displayName,
          focusNode: showTitleStyleFocusNode,
          options: [
            for (final style in ShowTitleStyle.values)
              _SettingsOption(value: style, label: style.displayName),
          ],
          onSelected: controller.setShowTitleStyle,
        ),
      ],
    );

    final inputAndFeedback = _AppearanceCard(
      key: const ValueKey('appearance-input-feedback-card'),
      section: _SettingsSection.inputFeedback,
      title: 'Input & feedback',
      subtitle: 'Keyboard, navigation sounds, and click feedback.',
      collapsible: usesTvListLayout,
      expanded: expandedSections.contains(_SettingsSection.inputFeedback),
      focusNode: sectionFocusNodes[_SettingsSection.inputFeedback],
      onExpandedChanged: (expanded) =>
          onSectionExpandedChanged(_SettingsSection.inputFeedback, expanded),
      children: [
        if (!PlatformCapabilities.windows)
          _AppearanceSelectionRow<bool>(
            label: 'On-screen keyboard',
            icon: Icons.keyboard_alt_outlined,
            value: preferences.useBuiltInKeyboard,
            valueLabel: preferences.useBuiltInKeyboard ? 'Built-in' : 'Device',
            focusNode: inputFeedbackFirstFocusNode,
            options: const [
              _SettingsOption(value: true, label: 'Built-in'),
              _SettingsOption(value: false, label: 'Device keyboard'),
            ],
            showDivider: true,
            onSelected: controller.setUseBuiltInKeyboard,
          ),
        _AppearanceToggleRow(
          label: 'Navigation sounds',
          subtitle: 'Play feedback while moving between controls.',
          icon: Icons.spatial_audio_off_rounded,
          value: preferences.navigationSounds,
          showDivider: true,
          onChanged: controller.setNavigationSounds,
        ),
        _AppearanceToggleRow(
          label: 'Click sounds',
          subtitle: 'Play confirmation feedback when selecting an option.',
          icon: Icons.touch_app_outlined,
          value: preferences.clickSounds,
          focusNode: clickSoundsFocusNode,
          onChanged: controller.setClickSounds,
        ),
      ],
    );

    if (usesTvListLayout) {
      return _SettingsCardLane(
        children: [themeAndDisplay, languageAndTitles, inputAndFeedback],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsResponsiveColumns(
          leftFlex: 51,
          rightFlex: 49,
          gap: 20,
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              themeAndDisplay,
              const SizedBox(height: 18),
              languageAndTitles,
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [inputAndFeedback],
          ),
        ),
      ],
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard({
    required this.section,
    required this.title,
    required this.children,
    this.subtitle,
    this.collapsible = false,
    this.expanded = true,
    this.focusNode,
    this.onExpandedChanged,
    super.key,
  });

  final _SettingsSection section;
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool collapsible;
  final bool expanded;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  Widget build(BuildContext context) => _SettingsCardFrame(
    section: section,
    title: title,
    subtitle: subtitle,
    collapsible: collapsible,
    expanded: expanded,
    focusNode: focusNode,
    onExpandedChanged: onExpandedChanged,
    child: Column(children: children),
  );
}

class _AppearanceCardTitle extends StatelessWidget {
  const _AppearanceCardTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final tvScale =
        mediaSize.width >= 900 && mediaSize.width > mediaSize.height;
    return LocalizedText(
      title,
      style: TextStyle(
        color: _settingsPrimaryText(context),
        fontSize: DesktopInteractionScope.enabledOf(context)
            ? 15
            : tvScale
            ? 18
            : 16,
        fontWeight: DesktopInteractionScope.enabledOf(context)
            ? FontWeight.w700
            : FontWeight.w800,
      ),
    );
  }
}

class _AppearanceActionRow extends StatefulWidget {
  const _AppearanceActionRow({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.subtitle,
    this.value,
    this.translateValue = true,
    this.trailing,
    this.focusNode,
    this.autofocus = false,
    this.showDivider = false,
    this.showChevron = true,
    this.destructive = false,
    super.key,
  });

  final String label;
  final String? subtitle;
  final String? value;
  final bool translateValue;
  final Widget? trailing;
  final IconData icon;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool showDivider;
  final bool showChevron;
  final bool destructive;

  @override
  State<_AppearanceActionRow> createState() => _AppearanceActionRowState();
}

class _AppearanceActionRowState extends State<_AppearanceActionRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopInteractionScope.enabledOf(context);
    final mediaSize = MediaQuery.sizeOf(context);
    final tvScale =
        !desktop &&
        mediaSize.width >= 900 &&
        mediaSize.width > mediaSize.height;
    return Padding(
      // The TV focus ring and glow render outside the option bounds. Keep a
      // small lane around every row so the selected outline remains visually
      // separate from the options immediately above and below it.
      padding: EdgeInsets.symmetric(vertical: widget.showDivider ? 5 : 4),
      child: TvFocusable(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChanged: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        onPressed: widget.onPressed,
        focusScale: 1.005,
        borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          constraints: BoxConstraints(
            minHeight: desktop
                ? 44
                : tvScale
                ? 48
                : 64,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: tvScale ? 10 : 13,
            vertical: desktop
                ? 7
                : tvScale
                ? 5
                : 11,
          ),
          decoration: desktop
              ? BoxDecoration(
                  border: widget.showDivider
                      ? Border(
                          bottom: BorderSide(
                            color: context.appPalette.mutedText.withValues(
                              alpha: .12,
                            ),
                          ),
                        )
                      : null,
                )
              : TetoBoxStyle.decoration(context.appPalette),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: tvScale ? 22 : 22,
                color: widget.destructive
                    ? context.appPalette.mutedText
                    : (_focused
                          ? context.appPalette.accentBright
                          : _settingsPrimaryText(context)),
              ),
              SizedBox(width: tvScale ? 8 : 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LocalizedText(
                      widget.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.destructive
                            ? context.appPalette.mutedText
                            : _settingsPrimaryText(context),
                        fontSize: desktop
                            ? 14
                            : tvScale
                            ? 16
                            : 14,
                        fontWeight: desktop ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                    if (widget.subtitle case final subtitle?) ...[
                      SizedBox(height: tvScale ? 2 : 3),
                      LocalizedText(
                        subtitle,
                        maxLines: tvScale ? 2 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.appPalette.mutedText,
                          fontSize: tvScale ? 12 : 11,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.trailing case final trailing?) ...[
                SizedBox(width: tvScale ? 6 : 10),
                trailing,
              ] else if (widget.value case final value?) ...[
                SizedBox(width: tvScale ? 6 : 10),
                Flexible(
                  child: Text(
                    widget.translateValue ? context.tr(value) : value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: context.appPalette.mutedText,
                      fontSize: tvScale ? 14 : 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (widget.showChevron) ...[
                SizedBox(width: tvScale ? 5 : 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: tvScale ? 22 : 22,
                  color: _settingsPrimaryText(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSupportingText extends StatelessWidget {
  const _SettingsSupportingText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: tvScale ? 10 : 13,
        vertical: tvScale ? 5 : 9,
      ),
      decoration: BoxDecoration(
        color: context.appPalette.surface,
        border: Border(
          bottom: BorderSide(color: _settingsBorderColor(context, .14)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: tvScale ? 18 : 18,
            color: context.appPalette.mutedText,
          ),
          SizedBox(width: tvScale ? 7 : 14),
          Expanded(
            child: LocalizedText(
              text,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: tvScale ? 12 : 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceSelectionRow<T> extends StatelessWidget {
  const _AppearanceSelectionRow({
    required this.label,
    required this.icon,
    required this.value,
    required this.valueLabel,
    required this.options,
    required this.onSelected,
    this.translateValue = true,
    this.focusNode,
    this.showDivider = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final T value;
  final String valueLabel;
  final bool translateValue;
  final List<_SettingsOption<T>> options;
  final ValueChanged<T> onSelected;
  final FocusNode? focusNode;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => _AppearanceActionRow(
    label: label,
    value: valueLabel,
    translateValue: translateValue,
    icon: icon,
    focusNode: focusNode,
    showDivider: showDivider,
    onPressed: () async {
      final selected = await _showSettingsSelectionDialog<T>(
        context: context,
        label: label,
        value: value,
        options: options,
      );
      if (selected != null) onSelected(selected);
    },
  );
}

class _AppearanceToggleRow extends StatelessWidget {
  const _AppearanceToggleRow({
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.focusNode,
    this.subtitle,
    this.showDivider = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  final FocusNode? focusNode;
  final String? subtitle;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return _AppearanceActionRow(
      label: label,
      subtitle: subtitle,
      icon: icon,
      focusNode: focusNode,
      showDivider: showDivider,
      showChevron: false,
      trailing: PlatformCapabilities.windows
          ? Switch(value: value, onChanged: onChanged)
          : TetoSwitchIndicator(value: value, compact: tvScale),
      onPressed: () => onChanged(!value),
    );
  }
}

class _SettingsOption<T> {
  const _SettingsOption({
    required this.value,
    required this.label,
    this.translateLabel = true,
    this.detail,
    this.enabled = true,
    this.focusableWhenDisabled = false,
  });

  final T value;
  final String label;
  final bool translateLabel;
  final String? detail;
  final bool enabled;
  final bool focusableWhenDisabled;
}

Future<T?> _showSettingsSelectionDialog<T>({
  required BuildContext context,
  required String label,
  required T value,
  required List<_SettingsOption<T>> options,
}) => showTetoDialog<T>(
  context: context,
  barrierDismissible: true,
  builder: (context) =>
      _SettingsSelectionDialog<T>(label: label, value: value, options: options),
);

class _SettingsSelectionDialog<T> extends StatefulWidget {
  const _SettingsSelectionDialog({
    required this.label,
    required this.value,
    required this.options,
  });

  final String label;
  final T value;
  final List<_SettingsOption<T>> options;

  @override
  State<_SettingsSelectionDialog<T>> createState() =>
      _SettingsSelectionDialogState<T>();
}

class _SettingsSelectionDialogState<T>
    extends State<_SettingsSelectionDialog<T>> {
  late final List<FocusNode> _optionFocusNodes;

  bool _canFocus(int index) {
    final option = widget.options[index];
    return option.enabled || option.focusableWhenDisabled;
  }

  @override
  void initState() {
    super.initState();
    _optionFocusNodes = List.generate(
      widget.options.length,
      (index) =>
          FocusNode(debugLabel: 'settings.selection.${widget.label}.$index'),
    );
  }

  @override
  void dispose() {
    for (final node in _optionFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  int? _nextFocusableIndex(int index, int offset) {
    for (
      var candidate = index + offset;
      candidate >= 0 && candidate < widget.options.length;
      candidate += offset
    ) {
      if (_canFocus(candidate)) return candidate;
    }
    return null;
  }

  KeyEventResult _handleOptionKey(int index, KeyEvent event) {
    final offset = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (offset == 0) return KeyEventResult.ignored;
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final targetIndex = _nextFocusableIndex(index, offset);
      if (targetIndex != null) {
        requestTvFocusAndReveal(
          _optionFocusNodes[targetIndex],
          towardEnd: offset > 0,
          duration: const Duration(milliseconds: 90),
        );
      }
    }
    // Keep vertical traversal inside the modal. Consuming key-up as well
    // avoids a remote packet leaking into the settings screen underneath.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    final selectedIndex = widget.options.indexWhere(
      (option) =>
          option.value == widget.value &&
          (option.enabled || option.focusableWhenDisabled),
    );
    final firstFocusableIndex = selectedIndex >= 0
        ? selectedIndex
        : widget.options.indexWhere(
            (option) => option.enabled || option.focusableWhenDisabled,
          );
    if (PlatformCapabilities.windows) {
      return TetoCompactMenu<T>(
        title: context.tr(widget.label),
        icon: _settingsIconForLabel(widget.label),
        playerMenu: false,
        selectedValue: widget.value,
        entries: [
          for (final option in widget.options)
            TetoCompactMenuEntry(
              value: option.value,
              label: option.translateLabel
                  ? context.tr(option.label)
                  : option.label,
              detail: option.detail == null ? null : context.tr(option.detail!),
              enabled: option.enabled,
            ),
        ],
      );
    }
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: tvScale ? 430 : 560,
        padding: EdgeInsets.all(tvScale ? 11 : 22),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LocalizedText(
                widget.label,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: tvScale ? 18 : null,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: tvScale ? 7 : 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < widget.options.length;
                        index++
                      ) ...[
                        _buildOption(
                          context,
                          index,
                          autofocus: index == firstFocusableIndex,
                          tvScale: tvScale,
                        ),
                        if (index != widget.options.length - 1)
                          SizedBox(height: tvScale ? 4 : 8),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOption(
    BuildContext context,
    int index, {
    required bool autofocus,
    required bool tvScale,
  }) {
    final option = widget.options[index];
    final canFocus = _canFocus(index);
    final optionContent = Opacity(
      opacity: option.enabled ? 1 : .45,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: tvScale ? 9 : 16,
          vertical: tvScale ? 6 : 13,
        ),
        decoration: TetoBoxStyle.decoration(
          context.appPalette,
          color: option.value == widget.value
              ? Color.alphaBlend(
                  context.appPalette.accent.withValues(alpha: .05),
                  TetoBoxStyle.fill(context.appPalette),
                )
              : null,
        ),
        child: Row(
          children: [
            Icon(
              option.value == widget.value
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: option.value == widget.value
                  ? context.appPalette.accentBright
                  : context.appPalette.mutedText,
            ),
            SizedBox(width: tvScale ? 7 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.translateLabel
                        ? context.tr(option.label)
                        : option.label,
                    style: TextStyle(
                      color: _settingsPrimaryText(context),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (option.detail case final detail?) ...[
                    const SizedBox(height: 2),
                    LocalizedText(
                      detail,
                      style: TextStyle(
                        color: context.appPalette.mutedText,
                        fontSize: tvScale ? 12 : 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final optionControl = TvFocusable(
      focusNode: _optionFocusNodes[index],
      autofocus: autofocus,
      enabled: option.enabled,
      onKeyEvent: (_, event) => _handleOptionKey(index, event),
      onPressed: option.enabled
          ? () => Navigator.of(context).pop(option.value)
          : () {},
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      child: optionContent,
    );
    if (canFocus) return optionControl;
    return ExcludeFocus(
      excluding: true,
      child: IgnorePointer(child: optionControl),
    );
  }
}

class _SettingsSelection<T> extends StatelessWidget {
  const _SettingsSelection({
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
    this.focusNode,
    this.showDivider = false,
    super.key,
  });

  final String label;
  final T value;
  final List<_SettingsOption<T>> options;
  final ValueChanged<T> onSelected;
  final FocusNode? focusNode;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final selected = options.firstWhere((option) => option.value == value);
    return _AppearanceActionRow(
      label: label,
      subtitle: selected.detail,
      value: selected.label,
      icon: _settingsIconForLabel(label),
      focusNode: focusNode,
      showDivider: showDivider,
      onPressed: () async {
        final result = await _showSettingsSelectionDialog<T>(
          context: context,
          label: label,
          value: value,
          options: options,
        );
        if (result != null) onSelected(result);
      },
    );
  }
}

class _SettingsNavigationRow extends StatelessWidget {
  const _SettingsNavigationRow({
    required this.label,
    required this.detail,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final String label;
  final String detail;
  final IconData icon;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => _AppearanceActionRow(
    label: label,
    subtitle: detail,
    icon: icon,
    focusNode: focusNode,
    onPressed: onPressed,
  );
}

class _CustomizationPanel extends StatelessWidget {
  const _CustomizationPanel({
    required this.preferences,
    required this.titlePreference,
    required this.titleLanguageFocusNode,
    required this.showTitleStyleFocusNode,
    required this.onTitleLanguageChanged,
    required this.controller,
    required this.firstFocusNode,
    required this.displaySectionFocusNode,
    required this.homeNavigationSectionFocusNode,
    required this.featuredHomeContentFocusNode,
    required this.posterMetadataFocusNode,
    required this.topNavigationRowFocusNodes,
    required this.inputFeedbackSectionFocusNode,
    required this.closedCaptionsSectionFocusNode,
    required this.preferredCaptionsFocusNode,
    required this.preferredCaptionLanguageFocusNode,
    required this.captionTextColorFocusNode,
    required this.captionTextSizeFocusNode,
    required this.playerControlsSectionFocusNode,
    required this.media3SurfaceViewFocusNode,
    required this.fillerIndicatorsFocusNode,
    required this.resetFocusNode,
    required this.expandedSections,
    required this.onSectionExpandedChanged,
    required this.onOpenThemeStudio,
    required this.onReset,
    this.visibleSections = const {
      _CustomizationSection.display,
      _CustomizationSection.homeNavigation,
      _CustomizationSection.inputFeedback,
      _CustomizationSection.closedCaptions,
      _CustomizationSection.playerControls,
    },
    this.showReset = true,
  });

  final SettingsPreferences preferences;
  final TitleLanguagePreference titlePreference;
  final FocusNode titleLanguageFocusNode;
  final FocusNode showTitleStyleFocusNode;
  final ValueChanged<TitleLanguagePreference> onTitleLanguageChanged;
  final SettingsPreferencesController controller;
  final FocusNode firstFocusNode;
  final FocusNode displaySectionFocusNode;
  final FocusNode homeNavigationSectionFocusNode;
  final FocusNode featuredHomeContentFocusNode;
  final FocusNode posterMetadataFocusNode;
  final Map<TopNavigationDestination, FocusNode> topNavigationRowFocusNodes;
  final FocusNode inputFeedbackSectionFocusNode;
  final FocusNode closedCaptionsSectionFocusNode;
  final FocusNode preferredCaptionsFocusNode;
  final FocusNode preferredCaptionLanguageFocusNode;
  final FocusNode captionTextColorFocusNode;
  final FocusNode captionTextSizeFocusNode;
  final FocusNode playerControlsSectionFocusNode;
  final FocusNode media3SurfaceViewFocusNode;
  final FocusNode fillerIndicatorsFocusNode;
  final FocusNode resetFocusNode;
  final Set<_CustomizationSection> expandedSections;
  final void Function(_CustomizationSection section, bool expanded)
  onSectionExpandedChanged;
  final VoidCallback onOpenThemeStudio;
  final VoidCallback onReset;
  final Set<_CustomizationSection> visibleSections;
  final bool showReset;

  @override
  Widget build(BuildContext context) {
    Widget toggle({
      required String label,
      required bool value,
      required ValueChanged<bool> onChanged,
      FocusNode? focusNode,
    }) => _PreferenceChip(
      label: '$label ${value ? 'ON' : 'OFF'}',
      selected: value,
      focusNode: focusNode,
      onPressed: () => onChanged(!value),
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visibleSections.contains(_CustomizationSection.display))
          _InlineCollapsibleSection(
            key: const ValueKey('customize-section-display'),
            label: 'DISPLAY',
            focusNode: displaySectionFocusNode,
            expanded: expandedSections.contains(_CustomizationSection.display),
            onExpandedChanged: (expanded) => onSectionExpandedChanged(
              _CustomizationSection.display,
              expanded,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                _SettingsNavigationRow(
                  key: const ValueKey('open-theme-studio'),
                  label: 'Theme Studio',
                  detail: 'Customize colors and preview the TetoTV interface.',
                  icon: Icons.palette_rounded,
                  focusNode: firstFocusNode,
                  onPressed: onOpenThemeStudio,
                ),
                _SettingsNavigationRow(
                  key: const ValueKey('open-display-studio'),
                  label: 'Display Studio',
                  detail:
                      'Preview size, layout, cards, and navigation before applying.',
                  icon: Icons.tune_rounded,
                  focusNode: featuredHomeContentFocusNode,
                  onPressed: () => context.push(DisplayStudioScreen.routePath),
                ),
                _PreferenceRow(
                  label: 'Poster metadata',
                  children: [
                    toggle(
                      label: 'Poster badges',
                      value: preferences.showPosterMetadata,
                      focusNode: posterMetadataFocusNode,
                      onChanged: controller.setShowPosterMetadata,
                    ),
                  ],
                ),
                _PreferenceRow(
                  label: 'Navigation & logo size',
                  children: [
                    for (final size in NavigationChromeSize.values)
                      _PreferenceChip(
                        label: size.displayName,
                        selected: preferences.navigationChromeSize == size,
                        onPressed: () =>
                            controller.setNavigationChromeSize(size),
                      ),
                  ],
                ),
                _PreferenceRow(
                  label: 'Content density',
                  children: [
                    for (final density in ContentDensity.values)
                      _PreferenceChip(
                        label: density.displayName,
                        selected: preferences.contentDensity == density,
                        onPressed: () => controller.setContentDensity(density),
                      ),
                  ],
                ),
                _PreferenceRow(
                  label: 'Layout style',
                  children: [
                    for (final layout in HomeLayout.values)
                      _PreferenceChip(
                        label: layout.displayName,
                        selected: preferences.homeLayout == layout,
                        onPressed: () => controller.setHomeLayout(layout),
                      ),
                  ],
                ),
                _SettingsSelection<TitleLanguagePreference>(
                  label: 'Title language',
                  value: titlePreference,
                  focusNode: titleLanguageFocusNode,
                  options: [
                    for (final language in TitleLanguagePreference.values)
                      _SettingsOption(
                        value: language,
                        label: language.displayName,
                      ),
                  ],
                  onSelected: onTitleLanguageChanged,
                  showDivider: true,
                ),
                _PreferenceRow(
                  label: 'Show title style',
                  children: [
                    for (final style in ShowTitleStyle.values)
                      _PreferenceChip(
                        key: ValueKey('show-title-style-${style.name}'),
                        label: style.displayName,
                        selected: preferences.showTitleStyle == style,
                        focusNode: style == ShowTitleStyle.englishLogo
                            ? showTitleStyleFocusNode
                            : null,
                        onPressed: () => controller.setShowTitleStyle(style),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (visibleSections.contains(_CustomizationSection.homeNavigation) &&
            visibleSections.contains(_CustomizationSection.display))
          const _PreferenceDivider(),
        if (visibleSections.contains(_CustomizationSection.homeNavigation))
          _InlineCollapsibleSection(
            key: const ValueKey('customize-section-home-navigation'),
            label: 'HOME & NAVIGATION',
            focusNode: homeNavigationSectionFocusNode,
            expanded: expandedSections.contains(
              _CustomizationSection.homeNavigation,
            ),
            onExpandedChanged: (expanded) => onSectionExpandedChanged(
              _CustomizationSection.homeNavigation,
              expanded,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                _SettingsSelection<LandingPage>(
                  label: 'Default landing page',
                  value: preferences.defaultLandingPage,
                  options: [
                    for (final page in LandingPage.values.where(
                      (page) => switch (page) {
                        LandingPage.home => true,
                        LandingPage.search => preferences.showSearch,
                        LandingPage.myList => preferences.showMyList,
                        LandingPage.discover => preferences.showDiscover,
                        LandingPage.calendar => preferences.showCalendar,
                      },
                    ))
                      _SettingsOption(
                        value: page,
                        label: page.displayName,
                        detail: page.route,
                      ),
                  ],
                  onSelected: controller.setDefaultLandingPage,
                  showDivider: true,
                ),
                _PreferenceRow(
                  label: 'Card details',
                  children: [
                    toggle(
                      label: 'Card details',
                      value: preferences.showCardSubtitles,
                      onChanged: controller.setShowCardSubtitles,
                    ),
                  ],
                ),
                _TopNavigationOrganizer(
                  preferences: preferences,
                  focusNodes: topNavigationRowFocusNodes,
                  onToggle: (destination) {
                    final visible = preferences
                        .isTopNavigationDestinationVisible(destination);
                    controller.setTopNavigationDestinationVisible(
                      destination,
                      !visible,
                    );
                  },
                  onSettingsPlacementChanged:
                      controller.setSettingsEntryPlacement,
                  onMove: controller.moveTopNavigationDestination,
                ),
              ],
            ),
          ),
        if (visibleSections.contains(_CustomizationSection.inputFeedback) &&
            visibleSections.any(
              (section) =>
                  section == _CustomizationSection.display ||
                  section == _CustomizationSection.homeNavigation,
            ))
          const _PreferenceDivider(),
        if (visibleSections.contains(_CustomizationSection.inputFeedback))
          _InlineCollapsibleSection(
            key: const ValueKey('customize-section-input-feedback'),
            label: 'INPUT & FEEDBACK',
            focusNode: inputFeedbackSectionFocusNode,
            expanded: expandedSections.contains(
              _CustomizationSection.inputFeedback,
            ),
            onExpandedChanged: (expanded) => onSectionExpandedChanged(
              _CustomizationSection.inputFeedback,
              expanded,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PreferenceRow(
                  label: 'On-screen keyboard',
                  children: [
                    _PreferenceChip(
                      label: 'Built-in',
                      selected: preferences.useBuiltInKeyboard,
                      onPressed: () => controller.setUseBuiltInKeyboard(true),
                    ),
                    _PreferenceChip(
                      label: 'Device keyboard',
                      selected: !preferences.useBuiltInKeyboard,
                      onPressed: () => controller.setUseBuiltInKeyboard(false),
                    ),
                  ],
                ),
                if (PlatformCapabilities.windows)
                  const _WindowsControllerHelp(),
                _PreferenceRow(
                  label: 'Interface sounds',
                  children: [
                    toggle(
                      label: 'Navigation',
                      value: preferences.navigationSounds,
                      onChanged: controller.setNavigationSounds,
                    ),
                    toggle(
                      label: 'Click',
                      value: preferences.clickSounds,
                      onChanged: controller.setClickSounds,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (visibleSections.contains(_CustomizationSection.closedCaptions) &&
            visibleSections.any(
              (section) =>
                  section == _CustomizationSection.display ||
                  section == _CustomizationSection.homeNavigation ||
                  section == _CustomizationSection.inputFeedback,
            ))
          const _PreferenceDivider(),
        if (visibleSections.contains(_CustomizationSection.closedCaptions))
          _InlineCollapsibleSection(
            key: const ValueKey('customize-section-closed-captions'),
            semanticId: 'closed-captions',
            direct: visibleSections.length == 1,
            label: visibleSections.length == 1
                ? 'CAPTION OPTIONS'
                : 'CLOSED CAPTIONS',
            focusNode: closedCaptionsSectionFocusNode,
            firstChildFocusNode: preferredCaptionsFocusNode,
            expanded: expandedSections.contains(
              _CustomizationSection.closedCaptions,
            ),
            onExpandedChanged: (expanded) => onSectionExpandedChanged(
              _CustomizationSection.closedCaptions,
              expanded,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                _AppearanceSelectionRow<PreferredCaptionMode>(
                  key: const ValueKey('settings-preferred-cc'),
                  label: 'Preferred CC',
                  icon: Icons.closed_caption_rounded,
                  value: preferences.preferredCaptionMode,
                  valueLabel: preferences.preferredCaptionMode.displayName,
                  focusNode: preferredCaptionsFocusNode,
                  options: [
                    for (final mode in PreferredCaptionMode.values)
                      _SettingsOption(
                        value: mode,
                        label: mode.displayName,
                        detail: mode.description,
                      ),
                  ],
                  showDivider: true,
                  onSelected: controller.setPreferredCaptionMode,
                ),
                _AppearanceSelectionRow<String>(
                  key: const ValueKey('settings-preferred-cc-language'),
                  label: 'Preferred subtitle language',
                  icon: Icons.translate_rounded,
                  value: preferences.preferredCaptionLanguage,
                  valueLabel: captionLanguageDisplayName(
                    preferences.preferredCaptionLanguage,
                  ),
                  focusNode: preferredCaptionLanguageFocusNode,
                  options: [
                    if (!preferredCaptionLanguageOptions.any(
                      (option) =>
                          option.code == preferences.preferredCaptionLanguage,
                    ))
                      _SettingsOption(
                        value: preferences.preferredCaptionLanguage,
                        label: captionLanguageDisplayName(
                          preferences.preferredCaptionLanguage,
                        ),
                      ),
                    for (final language in preferredCaptionLanguageOptions)
                      _SettingsOption(
                        value: language.code,
                        label: language.label,
                        detail: language.code.toUpperCase(),
                      ),
                  ],
                  showDivider: true,
                  onSelected: controller.setPreferredCaptionLanguage,
                ),
                _AppearanceSelectionRow<int>(
                  label: 'Text color',
                  icon: Icons.format_color_text_rounded,
                  value: preferences.captionTextColor,
                  valueLabel: switch (preferences.captionTextColor) {
                    0xFFFFFF66 => 'Yellow',
                    0xFF66E7FF => 'Cyan',
                    _ => 'White',
                  },
                  focusNode: captionTextColorFocusNode,
                  options: [
                    for (final option in const [
                      (0xFFFFFFFF, 'White'),
                      (0xFFFFFF66, 'Yellow'),
                      (0xFF66E7FF, 'Cyan'),
                    ])
                      _SettingsOption(value: option.$1, label: option.$2),
                  ],
                  showDivider: true,
                  onSelected: controller.setCaptionTextColor,
                ),
                _AppearanceSelectionRow<int>(
                  label: 'Background',
                  icon: Icons.format_color_fill_rounded,
                  value: preferences.captionBackgroundColor,
                  valueLabel: switch (preferences.captionBackgroundColor) {
                    0x99000000 => 'Dark',
                    0xDD000000 => 'Strong',
                    _ => 'Off',
                  },
                  options: [
                    for (final option in const [
                      (0x00000000, 'Off'),
                      (0x99000000, 'Dark'),
                      (0xDD000000, 'Strong'),
                    ])
                      _SettingsOption(value: option.$1, label: option.$2),
                  ],
                  showDivider: true,
                  onSelected: controller.setCaptionBackgroundColor,
                ),
                _AppearanceSelectionRow<double>(
                  label: 'Text size',
                  icon: Icons.text_fields_rounded,
                  value: preferences.captionTextSize,
                  focusNode: captionTextSizeFocusNode,
                  valueLabel: '${preferences.captionTextSize.round()}',
                  options: [
                    for (final size in const [
                      12.0,
                      18.0,
                      28.0,
                      34.0,
                      42.0,
                      50.0,
                    ])
                      _SettingsOption(value: size, label: '${size.round()}'),
                  ],
                  onSelected: controller.setCaptionTextSize,
                ),
              ],
            ),
          ),
        if (visibleSections.contains(_CustomizationSection.playerControls) &&
            visibleSections.length > 1)
          const _PreferenceDivider(),
        if (visibleSections.contains(_CustomizationSection.playerControls))
          _InlineCollapsibleSection(
            key: const ValueKey('customize-section-player-controls'),
            semanticId: 'player-controls',
            direct: visibleSections.length == 1,
            label: visibleSections.length == 1
                ? 'PLAYBACK OPTIONS'
                : 'PLAYER CONTROLS',
            focusNode: playerControlsSectionFocusNode,
            expanded: expandedSections.contains(
              _CustomizationSection.playerControls,
            ),
            onExpandedChanged: (expanded) => onSectionExpandedChanged(
              _CustomizationSection.playerControls,
              expanded,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ExternalPlayerDefaultSelection(
                  preferences: preferences,
                  controller: controller,
                  focusNode: visibleSections.length == 1
                      ? playerControlsSectionFocusNode
                      : null,
                ),
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  _AppearanceToggleRow(
                    key: const ValueKey('settings-media3-surface-view'),
                    label: 'Media3 SurfaceView',
                    subtitle: preferences.media3SurfaceViewEnabled
                        ? 'SurfaceView (default). Media3 only; applies to the next video.'
                        : 'TextureView. Turn on to restore the default SurfaceView renderer and select Media3 for the next video.',
                    icon: Icons.video_settings_rounded,
                    focusNode: media3SurfaceViewFocusNode,
                    value: preferences.media3SurfaceViewEnabled,
                    showDivider: true,
                    onChanged: controller.setMedia3SurfaceViewEnabled,
                  ),
                const SizedBox(height: 8),
                _AppearanceSelectionRow<PlaybackAudioPreference>(
                  label: 'Preferred audio',
                  icon: Icons.graphic_eq_rounded,
                  value: preferences.preferredAudio,
                  valueLabel: preferences.preferredAudio.displayName,
                  options: [
                    for (final preference in PlaybackAudioPreference.values)
                      _SettingsOption(
                        value: preference,
                        label: preference.displayName,
                        detail: preferences.preferredAudioLanguage == 'auto'
                            ? preference.description
                            : preference == PlaybackAudioPreference.dub
                            ? 'Prefer dubbed sources. Track selection follows Preferred audio language.'
                            : 'Prefer subtitled sources. Track selection follows Preferred audio language.',
                      ),
                  ],
                  showDivider: true,
                  onSelected: controller.setPreferredAudio,
                ),
                _AppearanceSelectionRow<String>(
                  key: const ValueKey('settings-preferred-audio-language'),
                  label: 'Preferred audio language',
                  icon: Icons.language_rounded,
                  value: preferences.preferredAudioLanguage,
                  valueLabel: preferences.preferredAudioLanguage == 'auto'
                      ? 'Follow Dub/Sub'
                      : captionLanguageDisplayName(
                          preferences.preferredAudioLanguage,
                        ),
                  options: [
                    const _SettingsOption(
                      value: 'auto',
                      label: 'Follow Dub/Sub',
                      detail: 'English for Dubbed, Japanese for Subtitled',
                    ),
                    for (final language in preferredCaptionLanguageOptions)
                      _SettingsOption(
                        value: language.code,
                        label: language.label,
                        detail: language.code.toUpperCase(),
                      ),
                  ],
                  showDivider: true,
                  onSelected: controller.setPreferredAudioLanguage,
                ),
                _AppearanceToggleRow(
                  label: 'Open externally',
                  subtitle:
                      'Offer installed video players for compatible, header-free streams.',
                  icon: Icons.open_in_new_rounded,
                  value: preferences.externalPlayerEnabled,
                  showDivider: true,
                  onChanged: controller.setExternalPlayerEnabled,
                ),
                const _SettingsSupportingText(
                  'Adds an Open externally action for compatible streams. '
                  'Turning this off returns an external default to Media3; '
                  'your built-in player choice stays selected. TetoTV never '
                  'shares account headers or private-server credentials.',
                ),
                _AppearanceSelectionRow<int>(
                  label: 'Rewind',
                  icon: Icons.replay_10_rounded,
                  value: preferences.seekBackSeconds,
                  valueLabel: '${preferences.seekBackSeconds}s',
                  options: [
                    for (final seconds in const [5, 10, 15, 30, 60])
                      _SettingsOption(value: seconds, label: '${seconds}s'),
                  ],
                  showDivider: true,
                  onSelected: controller.setSeekBackSeconds,
                ),
                _AppearanceSelectionRow<int>(
                  label: 'Fast-forward',
                  icon: Icons.forward_10_rounded,
                  value: preferences.seekForwardSeconds,
                  valueLabel: '${preferences.seekForwardSeconds}s',
                  options: [
                    for (final seconds in const [5, 10, 15, 30, 60])
                      _SettingsOption(value: seconds, label: '${seconds}s'),
                  ],
                  showDivider: true,
                  onSelected: controller.setSeekForwardSeconds,
                ),
                _AppearanceToggleRow(
                  label: 'Auto-skip intros',
                  subtitle: 'Skip detected opening segments automatically.',
                  icon: Icons.skip_next_rounded,
                  value: preferences.autoSkipIntros,
                  showDivider: true,
                  onChanged: controller.setAutoSkipIntros,
                ),
                _AppearanceToggleRow(
                  label: 'Auto-skip outros',
                  subtitle: 'Skip detected ending segments automatically.',
                  icon: Icons.last_page_rounded,
                  value: preferences.autoSkipOutros,
                  showDivider: true,
                  onChanged: controller.setAutoSkipOutros,
                ),
                _AppearanceToggleRow(
                  label: 'Filler episode labels',
                  subtitle:
                      'Mark episodes identified as anime-original filler.',
                  icon: Icons.info_outline_rounded,
                  value: preferences.showFillerIndicators,
                  focusNode: fillerIndicatorsFocusNode,
                  onChanged: controller.setShowFillerIndicators,
                ),
              ],
            ),
          ),
        if (showReset) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: _TvTextButton(
              label: 'Reset appearance & navigation',
              icon: Icons.restart_alt_rounded,
              focusNode: resetFocusNode,
              onPressed: onReset,
            ),
          ),
        ],
      ],
    );
    return _SettingsCardScope.isInset(context)
        ? content
        : _Panel(child: content);
  }
}

class _ExternalPlayerDefaultSelection extends StatefulWidget {
  const _ExternalPlayerDefaultSelection({
    required this.preferences,
    required this.controller,
    this.focusNode,
  });

  final SettingsPreferences preferences;
  final SettingsPreferencesController controller;
  final FocusNode? focusNode;

  @override
  State<_ExternalPlayerDefaultSelection> createState() =>
      _ExternalPlayerDefaultSelectionState();
}

class _ExternalPlayerDefaultSelectionState
    extends State<_ExternalPlayerDefaultSelection> {
  static const _mpvValue = 'teto:mpv';
  static const _media3Value = 'teto:media3';
  late Future<List<ExternalVideoPlayerApp>> _players;

  @override
  void initState() {
    super.initState();
    _players = AndroidTvBridge.instance.installedExternalVideoPlayers();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ExternalVideoPlayerApp>>(
      future: _players,
      builder: (context, snapshot) {
        final installed = snapshot.data ?? const <ExternalVideoPlayerApp>[];
        final savedPackage = widget.preferences.selectedExternalPlayerPackage;
        final savedLabel = widget.preferences.selectedExternalPlayerLabel;
        final selectedValue = switch (widget.preferences.preferredPlayer) {
          PreferredPlayer.mpv => _mpvValue,
          PreferredPlayer.media3 =>
            PlatformCapabilities.media3 ? _media3Value : _mpvValue,
          PreferredPlayer.external => savedPackage ?? _mpvValue,
        };
        final hasSavedPlayer = installed.any(
          (player) => player.packageName == savedPackage,
        );
        final options = <_SettingsOption<String>>[
          const _SettingsOption(
            value: _mpvValue,
            label: 'MPV (Built in)',
            detail: 'Compatibility engine with full TetoTV controls',
          ),
          if (PlatformCapabilities.android)
            const _SettingsOption(
              value: _media3Value,
              label: 'Media3 (Built in)',
              detail: 'Default Android engine with the same TetoTV controls',
            ),
          for (final player in installed)
            _SettingsOption(
              value: player.packageName,
              label: player.label,
              detail: player.packageName,
            ),
          if (widget.preferences.preferredPlayer == PreferredPlayer.external &&
              savedPackage != null &&
              !hasSavedPlayer)
            _SettingsOption(
              value: selectedValue,
              label: savedLabel ?? 'Unavailable player',
              detail: PlatformCapabilities.windows
                  ? 'Not installed — TetoTV will fall back to built-in MPV'
                  : 'Not installed — TetoTV will fall back to Media3',
            ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AppearanceSelectionRow<String>(
              key: const ValueKey('settings-default-player'),
              label: 'Default player',
              icon: Icons.ondemand_video_rounded,
              focusNode: widget.focusNode,
              value: selectedValue,
              valueLabel: options
                  .firstWhere((option) => option.value == selectedValue)
                  .label,
              options: options,
              showDivider: true,
              onSelected: (value) {
                if (value == _mpvValue) {
                  unawaited(
                    widget.controller.setPreferredPlayer(PreferredPlayer.mpv),
                  );
                  return;
                }
                if (value == _media3Value) {
                  unawaited(
                    widget.controller.setPreferredPlayer(
                      PreferredPlayer.media3,
                    ),
                  );
                  return;
                }
                final player = installed
                    .where((candidate) => candidate.packageName == value)
                    .firstOrNull;
                if (player == null) {
                  unawaited(
                    widget.controller
                        .fallBackToBuiltInPlayerAndClearExternalPlayer(),
                  );
                  return;
                }
                unawaited(
                  widget.controller.setDefaultExternalPlayer(
                    packageName: player.packageName,
                    label: player.label,
                  ),
                );
              },
            ),
            _SettingsSupportingText(
              snapshot.connectionState == ConnectionState.waiting
                  ? 'Checking installed video players…'
                  : 'External apps can only receive safe, header-free streams. '
                        'Private Plex and Jellyfin sessions stay in TetoTV.',
            ),
          ],
        );
      },
    );
  }
}

class _InlineCollapsibleSection extends StatefulWidget {
  const _InlineCollapsibleSection({
    super.key,
    required this.label,
    required this.child,
    required this.expanded,
    required this.onExpandedChanged,
    this.focusNode,
    this.firstChildFocusNode,
    this.semanticId,
    this.direct = false,
  });

  final String label;
  final Widget child;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final FocusNode? focusNode;
  final FocusNode? firstChildFocusNode;
  final String? semanticId;
  final bool direct;

  @override
  State<_InlineCollapsibleSection> createState() =>
      _InlineCollapsibleSectionState();
}

class _InlineCollapsibleSectionState extends State<_InlineCollapsibleSection> {
  static const _resizeDuration = Duration(milliseconds: 150);

  late final FocusNode _fallbackFocusNode = FocusNode(
    debugLabel: 'accounts.section.${widget.label.toLowerCase()}',
  );
  Timer? _settledRevealTimer;
  int _focusGeneration = 0;

  FocusNode get _headerFocusNode => widget.focusNode ?? _fallbackFocusNode;

  @override
  void dispose() {
    _settledRevealTimer?.cancel();
    _fallbackFocusNode.dispose();
    super.dispose();
  }

  void _toggle() {
    final expanding = !widget.expanded;
    final generation = ++_focusGeneration;
    final target = expanding
        ? widget.firstChildFocusNode ?? _headerFocusNode
        : _headerFocusNode;
    _settledRevealTimer?.cancel();
    if (!expanding) {
      // Move focus out before descendants are unmounted. This prevents the
      // traversal policy retaining a stale, off-screen child after collapse.
      _headerFocusNode.requestFocus();
    }
    widget.onExpandedChanged(expanding);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _focusGeneration ||
          widget.expanded != expanding) {
        return;
      }
      _focusAndReveal(target, expanding: expanding);
      _settledRevealTimer = Timer(_resizeDuration, () {
        if (!mounted ||
            generation != _focusGeneration ||
            widget.expanded != expanding) {
          return;
        }
        // AnimatedSize changes every following target's geometry. Reveal the
        // focused control once more after it settles so the next D-pad event
        // can continue through the ListView instead of using stale bounds.
        _focusAndReveal(target, expanding: expanding);
      });
    });
  }

  void _focusAndReveal(FocusNode requested, {required bool expanding}) {
    final requestedContext = requested.context;
    final target = requestedContext != null && requestedContext.mounted
        ? requested
        : _headerFocusNode;
    target.requestFocus();
    final targetContext = target.context;
    if (targetContext == null || !targetContext.mounted) return;
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOutCubic,
      alignmentPolicy: expanding
          ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
          : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.direct) {
      return Semantics(container: true, child: widget.child);
    }
    final id =
        widget.semanticId ??
        widget.label.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: widget.expanded,
          label:
              '${widget.label}, ${widget.expanded ? 'expanded' : 'collapsed'}',
          child: TvFocusable(
            key: ValueKey('inline-section-toggle-$id'),
            focusNode: _headerFocusNode,
            onPressed: _toggle,
            focusScale: 1.005,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(
                minHeight: _usesTvSettingsScale(context) ? 48 : 64,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: _usesTvSettingsScale(context) ? 10 : 13,
                vertical: _usesTvSettingsScale(context) ? 5 : 10,
              ),
              decoration: BoxDecoration(
                color: context.appPalette.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _settingsBorderColor(context, .14)),
              ),
              child: Row(
                children: [
                  Icon(
                    _settingsIconForLabel(widget.label),
                    size: _usesTvSettingsScale(context) ? 22 : 22,
                    color: _settingsPrimaryText(context),
                  ),
                  SizedBox(width: _usesTvSettingsScale(context) ? 8 : 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocalizedText(
                          _settingsDisplayLabel(widget.label),
                          style: TextStyle(
                            color: _settingsPrimaryText(context),
                            fontSize: _usesTvSettingsScale(context) ? 16 : 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        LocalizedText(
                          widget.expanded
                              ? 'Options shown'
                              : 'Open to view and change these options',
                          style: TextStyle(
                            color: context.appPalette.mutedText,
                            fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    widget.expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: context.appPalette.accentBright,
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: _resizeDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: ExcludeFocus(
            excluding: !widget.expanded,
            child: widget.expanded
                ? Padding(
                    padding: EdgeInsets.only(
                      top: _usesTvSettingsScale(context) ? 4 : 8,
                    ),
                    child: widget.child,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

class _PreferenceDivider extends StatelessWidget {
  const _PreferenceDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      vertical: _usesTvSettingsScale(context) ? 5 : 10,
    ),
    child: Divider(color: _settingsBorderColor(context, .07), height: 1),
  );
}

class _StreamingSourcesPanel extends StatelessWidget {
  const _StreamingSourcesPanel({
    required this.preferences,
    required this.debridFocusNode,
    required this.webFocusNode,
    required this.directTorrentFocusNode,
    required this.marketplaceFocusNode,
    required this.onDebridChanged,
    required this.onWebChanged,
    required this.onDirectTorrentChanged,
    required this.onMarketplace,
  });

  final SettingsPreferences preferences;
  final FocusNode debridFocusNode;
  final FocusNode webFocusNode;
  final FocusNode directTorrentFocusNode;
  final FocusNode marketplaceFocusNode;
  final ValueChanged<bool> onDebridChanged;
  final ValueChanged<bool> onWebChanged;
  final ValueChanged<bool> onDirectTorrentChanged;
  final VoidCallback onMarketplace;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _AppearanceToggleRow(
          label: 'Debrid streams',
          subtitle: 'Use cached and resolved streams from your linked service.',
          icon: Icons.cloud_download_outlined,
          value: preferences.debridStreamsEnabled,
          focusNode: debridFocusNode,
          showDivider: true,
          onChanged: onDebridChanged,
        ),
        if (FeatureAvailability.webStreams)
          _AppearanceToggleRow(
            label: 'Web streams',
            subtitle: 'Include streams from your connected HTTPS add-ons.',
            icon: Icons.language_rounded,
            value: preferences.webStreamsEnabled,
            focusNode: webFocusNode,
            showDivider: true,
            onChanged: onWebChanged,
          ),
        _AppearanceToggleRow(
          key: const ValueKey('settings-direct-torrent-toggle'),
          label: 'Direct peer streaming',
          subtitle: 'Play torrent releases directly without a debrid service.',
          icon: Icons.public_rounded,
          value: preferences.directTorrentStreamingEnabled,
          focusNode: directTorrentFocusNode,
          showDivider: true,
          onChanged: onDirectTorrentChanged,
        ),
        _AppearanceActionRow(
          label: 'Manage sources',
          subtitle: FeatureAvailability.webStreams
              ? 'Manage torrent manifests and HTTPS stream add-ons.'
              : 'Add and manage torrent manifests.',
          icon: Icons.hub_rounded,
          focusNode: marketplaceFocusNode,
          onPressed: onMarketplace,
        ),
      ],
    );
  }
}

class _StreamRankingPanel extends StatelessWidget {
  const _StreamRankingPanel({
    required this.preferences,
    required this.debridSortFocusNode,
    required this.sourcePriorityFocusNode,
    required this.webQualityFocusNode,
    required this.onDebridSortSelected,
    required this.onSourcePrioritySelected,
    required this.onWebQualitySelected,
  });

  final SettingsPreferences preferences;
  final FocusNode debridSortFocusNode;
  final FocusNode sourcePriorityFocusNode;
  final FocusNode webQualityFocusNode;
  final ValueChanged<DebridStreamSort> onDebridSortSelected;
  final ValueChanged<StreamSourcePriority> onSourcePrioritySelected;
  final ValueChanged<WebStreamQualityPreference> onWebQualitySelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SettingsSelection<DebridStreamSort>(
          key: const ValueKey('settings-debrid-stream-sort'),
          focusNode: debridSortFocusNode,
          label: 'Debrid results',
          value: preferences.debridStreamSort,
          options: [
            for (final value in DebridStreamSort.values)
              _SettingsOption(
                value: value,
                label: value.displayName,
                detail: value.description,
              ),
          ],
          onSelected: onDebridSortSelected,
          showDivider: true,
        ),
        if (FeatureAvailability.webStreams)
          _SettingsSelection<StreamSourcePriority>(
            key: const ValueKey('settings-stream-source-priority'),
            focusNode: sourcePriorityFocusNode,
            label: 'Source priority',
            value: preferences.streamSourcePriority,
            options: [
              for (final value in StreamSourcePriority.values)
                _SettingsOption(
                  value: value,
                  label: value.displayName,
                  detail: value.description,
                ),
            ],
            onSelected: onSourcePrioritySelected,
            showDivider: true,
          ),
        if (FeatureAvailability.webStreams)
          _SettingsSelection<WebStreamQualityPreference>(
            key: const ValueKey('settings-web-stream-quality'),
            focusNode: webQualityFocusNode,
            label: 'Preferred Web quality',
            value: preferences.webStreamQuality,
            options: [
              for (final value in WebStreamQualityPreference.values)
                _SettingsOption(
                  value: value,
                  label: value.displayName,
                  detail: value.description,
                ),
            ],
            onSelected: onWebQualitySelected,
            showDivider: true,
          ),
        const SizedBox(height: 5),
        LocalizedText(
          'Preferences change ranking only. Other usable streams remain '
          'available for manual choice and automatic failover.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: _usesTvSettingsScale(context) ? 13 : 11,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _AutoPickSourcePanel extends StatelessWidget {
  const _AutoPickSourcePanel({
    required this.preferences,
    required this.enabledFocusNode,
    required this.sourceSectionFocusNode,
    required this.qualitySectionFocusNode,
    required this.sourceRowFocusNodes,
    required this.qualityRowFocusNodes,
    required this.sourceExpanded,
    required this.qualityExpanded,
    required this.audioFocusNode,
    required this.onEnabledChanged,
    required this.onSourceMoved,
    required this.onQualityMoved,
    required this.onSourceExpandedChanged,
    required this.onQualityExpandedChanged,
    required this.onAudioSelected,
  });

  final SettingsPreferences preferences;
  final FocusNode enabledFocusNode;
  final FocusNode sourceSectionFocusNode;
  final FocusNode qualitySectionFocusNode;
  final Map<AutoPickSourcePriority, FocusNode> sourceRowFocusNodes;
  final Map<AutoPickQuality, FocusNode> qualityRowFocusNodes;
  final bool sourceExpanded;
  final bool qualityExpanded;
  final FocusNode audioFocusNode;
  final ValueChanged<bool> onEnabledChanged;
  final void Function(AutoPickSourcePriority source, int offset) onSourceMoved;
  final void Function(AutoPickQuality quality, int offset) onQualityMoved;
  final ValueChanged<bool> onSourceExpandedChanged;
  final ValueChanged<bool> onQualityExpandedChanged;
  final ValueChanged<AutoPickAudio> onAudioSelected;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AppearanceToggleRow(
          key: const ValueKey('settings-auto-pick-source-enabled'),
          label: 'Automatic selection',
          subtitle: 'Choose the highest-ranked playable source automatically.',
          icon: Icons.auto_awesome_outlined,
          value: preferences.autoPickSourceEnabled,
          focusNode: enabledFocusNode,
          onChanged: onEnabledChanged,
        ),
        if (preferences.autoPickSourceEnabled) ...[
          const SizedBox(height: 3),
          _PriorityListEditor<AutoPickSourcePriority>(
            key: const ValueKey('settings-auto-pick-source-priority'),
            label: 'Source priority',
            description: 'TetoTV tries each source class from top to bottom.',
            values: [
              for (final source in preferences.autoPickSourcePriority)
                if (FeatureAvailability.webStreams ||
                    source != AutoPickSourcePriority.web)
                  source,
            ],
            sectionFocusNode: sourceSectionFocusNode,
            rowFocusNodes: sourceRowFocusNodes,
            expanded: sourceExpanded,
            onExpandedChanged: onSourceExpandedChanged,
            valueLabel: (value) => value.displayName,
            valueDescription: (value) => value.description,
            valueId: (value) => value.name,
            onMove: onSourceMoved,
          ),
          const SizedBox(height: 8),
          _PriorityListEditor<AutoPickQuality>(
            key: const ValueKey('settings-auto-pick-quality-priority'),
            label: 'Quality priority',
            description:
                'The first available quality in this order is selected.',
            values: preferences.autoPickQualityPriority,
            sectionFocusNode: qualitySectionFocusNode,
            rowFocusNodes: qualityRowFocusNodes,
            expanded: qualityExpanded,
            onExpandedChanged: onQualityExpandedChanged,
            valueLabel: (value) => value.displayName,
            valueDescription: (value) => switch (value) {
              AutoPickQuality.any => '',
              _ => 'Preferred before lower-ranked qualities',
            },
            valueId: (value) => value.name,
            onMove: onQualityMoved,
          ),
          const SizedBox(height: 8),
          _SettingsSelection<AutoPickAudio>(
            key: const ValueKey('settings-auto-pick-audio'),
            focusNode: audioFocusNode,
            label: 'Strict audio',
            value: preferences.autoPickAudio,
            options: [
              for (final value in AutoPickAudio.values)
                _SettingsOption(
                  value: value,
                  label: value.displayName,
                  detail: value.description,
                ),
            ],
            onSelected: onAudioSelected,
            showDivider: true,
          ),
        ],
        const SizedBox(height: 5),
        LocalizedText(
          preferences.autoPickSourceEnabled
              ? 'Priorities are tried from top to bottom. The audio rule '
                    'still filters candidates; if none play, the complete '
                    'source picker opens instead.'
              : 'Off by default. Episodes continue to open the full source '
                    'picker until you enable this.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: _usesTvSettingsScale(context) ? 13 : 11,
            height: 1.35,
          ),
        ),
      ],
    );
    return content;
  }
}

class _PriorityListEditor<T> extends StatelessWidget {
  const _PriorityListEditor({
    super.key,
    required this.label,
    required this.description,
    required this.values,
    required this.sectionFocusNode,
    required this.rowFocusNodes,
    required this.expanded,
    required this.onExpandedChanged,
    required this.valueLabel,
    required this.valueDescription,
    required this.valueId,
    required this.onMove,
  });

  final String label;
  final String description;
  final List<T> values;
  final FocusNode sectionFocusNode;
  final Map<T, FocusNode> rowFocusNodes;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final String Function(T value) valueLabel;
  final String Function(T value) valueDescription;
  final String Function(T value) valueId;
  final void Function(T value, int offset) onMove;

  @override
  Widget build(BuildContext context) {
    return _InlineCollapsibleSection(
      label: label,
      expanded: expanded,
      focusNode: sectionFocusNode,
      firstChildFocusNode: rowFocusNodes[values.first],
      onExpandedChanged: onExpandedChanged,
      child: Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Semantics(
          container: true,
          label: '$label priority list',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LocalizedText(
                '$description Select a row or use its arrows to reorder it.',
                style: TextStyle(
                  color: context.appPalette.mutedText,
                  fontSize: _usesTvSettingsScale(context) ? 13 : 11,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 7),
              for (var index = 0; index < values.length; index++) ...[
                _PriorityListRow<T>(
                  key: ValueKey('auto-pick-priority-${valueId(values[index])}'),
                  index: index,
                  total: values.length,
                  value: values[index],
                  label: valueLabel(values[index]),
                  description: valueDescription(values[index]),
                  focusNode: rowFocusNodes[values[index]],
                  onMoveEarlier: () => onMove(values[index], -1),
                  onMoveLater: () => onMove(values[index], 1),
                ),
                if (index != values.length - 1) const SizedBox(height: 5),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PriorityListRow<T> extends StatelessWidget {
  const _PriorityListRow({
    super.key,
    required this.index,
    required this.total,
    required this.value,
    required this.label,
    required this.description,
    required this.focusNode,
    required this.onMoveEarlier,
    required this.onMoveLater,
  });

  final int index;
  final int total;
  final T value;
  final String label;
  final String description;
  final FocusNode? focusNode;
  final VoidCallback onMoveEarlier;
  final VoidCallback onMoveLater;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    final primaryOffset = index == 0 ? 1 : -1;
    final primaryAction = index == 0 ? 'later' : 'earlier';
    return Semantics(
      container: true,
      label: '$label, priority ${index + 1} of $total',
      child: Row(
        children: [
          SizedBox(
            width: tvScale ? 24 : 24,
            child: LocalizedText(
              '${index + 1}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: tvScale ? 12 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Move $label $primaryAction',
              child: TvFocusable(
                focusNode: focusNode,
                onPressed: () =>
                    primaryOffset < 0 ? onMoveEarlier() : onMoveLater(),
                focusScale: 1.01,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: BoxConstraints(minHeight: tvScale ? 48 : 64),
                  padding: EdgeInsets.symmetric(
                    horizontal: tvScale ? 10 : 13,
                    vertical: tvScale ? 5 : 11,
                  ),
                  decoration: BoxDecoration(
                    color: context.appPalette.surfaceRaised,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: index == 0
                          ? context.appPalette.accentBright.withValues(
                              alpha: .62,
                            )
                          : _settingsBorderColor(context, .08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            LocalizedText(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _settingsPrimaryText(context),
                                fontSize: tvScale ? 16 : 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (description.isNotEmpty)
                              LocalizedText(
                                description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: context.appPalette.mutedText,
                                  fontSize: tvScale ? 12 : 11,
                                  height: 1.25,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (index == 0)
                        LocalizedText(
                          'FIRST',
                          style: TextStyle(
                            color: context.appPalette.accentBright,
                            fontSize: tvScale ? 9 : 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .7,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          _ShelfOrderButton(
            key: ValueKey('auto-pick-priority-earlier-$value'),
            icon: Icons.keyboard_arrow_up_rounded,
            label: 'Move $label earlier',
            onPressed: index == 0 ? null : onMoveEarlier,
          ),
          const SizedBox(width: 5),
          _ShelfOrderButton(
            key: ValueKey('auto-pick-priority-later-$value'),
            icon: Icons.keyboard_arrow_down_rounded,
            label: 'Move $label later',
            onPressed: index == total - 1 ? null : onMoveLater,
          ),
        ],
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Container(
      constraints: BoxConstraints(minHeight: tvScale ? 48 : 64),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: EdgeInsets.symmetric(
        horizontal: tvScale ? 10 : 13,
        vertical: tvScale ? 5 : 10,
      ),
      decoration: BoxDecoration(
        color: context.appPalette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _settingsBorderColor(context, .14)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final options = Wrap(
            alignment: WrapAlignment.end,
            spacing: 7,
            runSpacing: 7,
            children: children,
          );
          final title = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _settingsIconForLabel(label),
                size: tvScale ? 22 : 21,
                color: _settingsPrimaryText(context),
              ),
              SizedBox(width: tvScale ? 8 : 13),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LocalizedText(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _settingsPrimaryText(context),
                        fontSize: tvScale ? 16 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          if (constraints.maxWidth < 680) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                SizedBox(height: tvScale ? 5 : 10),
                Align(alignment: Alignment.centerRight, child: options),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: title),
              SizedBox(width: tvScale ? 8 : 16),
              Expanded(
                flex: 6,
                child: Align(alignment: Alignment.centerRight, child: options),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PreferenceChip extends StatelessWidget {
  const _PreferenceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.focusNode,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return TvFocusable(
      focusNode: focusNode,
      onPressed: onPressed,
      focusScale: 1.025,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: tvScale ? 30 : 36,
        padding: EdgeInsets.symmetric(horizontal: tvScale ? 8 : 11),
        decoration: BoxDecoration(
          color: selected
              ? context.appPalette.accent.withValues(alpha: .36)
              : context.appPalette.surfaceRaised,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? context.appPalette.accentBright
                : _settingsBorderColor(context, .16),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: LocalizedText(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected
                        ? _settingsPrimaryText(context)
                        : _settingsPrimaryText(context),
                    fontSize: tvScale ? 11 : 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeveloperUpdatePanel extends StatelessWidget {
  const _DeveloperUpdatePanel({
    required this.state,
    required this.channelFocusNode,
    required this.releaseHistoryFocusNode,
    required this.onChannelSelected,
    required this.onRefreshHistory,
    required this.onReleaseSelected,
  });

  final AppUpdateState state;
  final FocusNode channelFocusNode;
  final FocusNode releaseHistoryFocusNode;
  final ValueChanged<AppUpdateChannel> onChannelSelected;
  final Future<List<AppReleaseInfo>> Function() onRefreshHistory;
  final ValueChanged<AppReleaseInfo> onReleaseSelected;

  String _releaseCompatibilityDetail(AppReleaseInfo release) {
    final installedVersion = normalizeAppVersion(
      state.currentVersion,
    ).split('+').first;
    final installedBuild = appVersionCode(state.currentVersion);
    final targetBuild = release.androidVersionCode;
    if (PlatformCapabilities.windows) {
      if (targetBuild == null || installedBuild == null) {
        return 'Windows manifest build required';
      }
      if (targetBuild < installedBuild) {
        return 'Older Windows build • cannot be selected';
      }
      return targetBuild == installedBuild
          ? 'Currently installed build'
          : 'Newer Windows release • manifest and SHA-256 checked before install';
    }
    if (installedVersion == release.version &&
        (installedBuild == null ||
            targetBuild == null ||
            installedBuild == targetBuild)) {
      return 'Currently installed';
    }
    if (installedBuild != null &&
        targetBuild != null &&
        targetBuild < installedBuild) {
      return 'Older Android build • backup and reinstall required';
    }
    if (installedBuild != null && targetBuild == installedBuild) {
      return 'Same build number • package and signature checked before install';
    }
    if (installedBuild != null &&
        targetBuild != null &&
        targetBuild > installedBuild) {
      return 'Newer release • package and signature checked before install';
    }
    if (_requiresAndroidReinstall(release)) {
      return 'Older Android build • backup and reinstall required';
    }
    if (compareAppVersions(release.version, state.currentVersion) < 0) {
      return 'Older release • Android build compatibility checked before download';
    }
    return 'Newer release • package and signature checked before install';
  }

  Future<void> _loadAndOpenReleaseHistory(BuildContext context) async {
    final releases = await onRefreshHistory();
    if (!context.mounted || releases.isEmpty) return;
    final selected = await _showSettingsSelectionDialog<AppReleaseInfo>(
      context: context,
      label: PlatformCapabilities.windows
          ? 'Verified Windows release'
          : 'Choose a compatible signed release',
      value: releases.first,
      options: [
        for (final release in releases)
          _SettingsOption(
            value: release,
            label: _localizedReleaseLabel(
              context,
              release,
              state.updateChannel,
            ),
            detail: _releaseCompatibilityDetail(release),
            enabled:
                !PlatformCapabilities.windows ||
                !isKnownAndroidVersionDowngrade(
                  currentVersion: state.currentVersion,
                  releaseVersionCode: release.androidVersionCode,
                ),
            focusableWhenDisabled: true,
          ),
      ],
    );
    if (selected != null && context.mounted) _selectRelease(context, selected);
  }

  bool _requiresAndroidReinstall(AppReleaseInfo release) =>
      isKnownAndroidVersionDowngrade(
        currentVersion: state.currentVersion,
        releaseVersionCode: release.androidVersionCode,
      ) ||
      isSupersededAppRelease(
        currentVersion: state.currentVersion,
        releaseVersion: release.version,
        releaseVersionCode: release.androidVersionCode,
        channel: state.updateChannel,
      );

  void _selectRelease(BuildContext context, AppReleaseInfo release) {
    if (!PlatformCapabilities.windows && _requiresAndroidReinstall(release)) {
      unawaited(
        showAppReleaseReinstallGuide(
          context,
          release: release,
          channel: state.updateChannel,
        ),
      );
    } else {
      onReleaseSelected(release);
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalized = normalizeAppVersion(state.currentVersion);
    final versionParts = normalized.split('+');
    final versionName = versionParts.first;
    final installedRelease = _releaseForVersion(state, versionName);
    final installedReleaseDate = installedRelease?.releasedAtUtc == null
        ? null
        : TetoLocalizations.of(context).date(
            installedRelease!.releasedAtUtc!,
            short: true,
            localTime: false,
          );
    final buildNumber = versionParts.length > 1
        ? versionParts.sublist(1).join('+')
        : 'Not reported';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SettingsPanelSummary(
          title: state.developerMode
              ? 'Experimental update tools'
              : 'Update channel',
          subtitle: PlatformCapabilities.windows
              ? 'Choose Public or Beta for Windows x64. Only the current verified Windows release is offered; unsigned test installers still require approval.'
              : state.developerMode
              ? 'Switch channels or inspect signed release history. Android only installs the same or a higher build code.'
              : 'Choose Public or Beta. Beta builds may be less stable.',
          icon: state.developerMode
              ? Icons.science_outlined
              : Icons.new_releases_rounded,
          status: state.developerMode
              ? const _StatusPill(connected: true, label: 'EXPERIMENTS ON')
              : null,
        ),
        _SettingsSelection<AppUpdateChannel>(
          label: 'Update channel',
          value: state.updateChannel,
          focusNode: channelFocusNode,
          options: [
            for (final channel in AppUpdateChannel.values)
              _SettingsOption(
                value: channel,
                label: channel.displayName,
                detail: channel.description,
              ),
          ],
          onSelected: onChannelSelected,
          showDivider: state.developerMode,
        ),
        if (state.developerMode) ...[
          if (state.releaseHistory.isNotEmpty)
            _SettingsSelection<AppReleaseInfo>(
              label: PlatformCapabilities.windows
                  ? 'Verified Windows release'
                  : 'Choose a compatible signed release',
              value: state.releaseHistory.first,
              focusNode: releaseHistoryFocusNode,
              options: [
                for (final release in state.releaseHistory)
                  _SettingsOption(
                    value: release,
                    label: _localizedReleaseLabel(
                      context,
                      release,
                      state.updateChannel,
                    ),
                    detail: _releaseCompatibilityDetail(release),
                    enabled:
                        !PlatformCapabilities.windows ||
                        !isKnownAndroidVersionDowngrade(
                          currentVersion: state.currentVersion,
                          releaseVersionCode: release.androidVersionCode,
                        ),
                    focusableWhenDisabled: true,
                  ),
              ],
              onSelected: (release) => _selectRelease(context, release),
              showDivider: true,
            )
          else
            _SettingsPanelActionRow(
              key: const ValueKey('release-history-refresh'),
              label: state.releaseHistoryLoading
                  ? 'Loading releases…'
                  : 'Load release history',
              subtitle: PlatformCapabilities.windows
                  ? 'Fetch the current verified Windows installer for this channel.'
                  : 'Fetch the signed release list for the selected update channel.',
              icon: Icons.history_rounded,
              focusNode: releaseHistoryFocusNode,
              onPressed: state.isBusy || state.releaseHistoryLoading
                  ? null
                  : () => _loadAndOpenReleaseHistory(context),
            ),
          SizedBox(height: _usesTvSettingsScale(context) ? 4 : 7),
          LocalizedText(
            PlatformCapabilities.windows
                ? 'Windows only offers the verified current release. Older installers and Android APKs cannot be installed through this updater. SHA-256 checks are not a publisher signature.'
                : 'Older Android builds require a backup and reinstall. Select one for instructions. TetoTV will not uninstall itself.',
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: _usesTvSettingsScale(context) ? 11 : 10,
            ),
          ),
        ],
        SizedBox(height: _usesTvSettingsScale(context) ? 5 : 10),
        Wrap(
          spacing: _usesTvSettingsScale(context) ? 10 : 18,
          runSpacing: _usesTvSettingsScale(context) ? 3 : 6,
          children: [
            LocalizedText(
              'Installed version: {version}{date}',
              arguments: {
                'version': versionName,
                'date': installedReleaseDate == null
                    ? ''
                    : ' • $installedReleaseDate',
              },
              style: TextStyle(
                color: context.appPalette.primaryText,
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            LocalizedText(
              'Build: {number}',
              arguments: {'number': buildNumber},
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
              ),
            ),
            if (state.latestVersion case final latest?)
              LocalizedText(
                'Latest {channel}: {version}',
                arguments: {
                  'channel': context.tr(state.updateChannel.displayName),
                  'version': _releaseLabelForVersion(context, state, latest),
                },
                style: TextStyle(
                  color: context.appPalette.mutedText,
                  fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _AppUpdatePanel extends StatelessWidget {
  const _AppUpdatePanel({
    required this.forceSingleColumn,
    required this.state,
    required this.automaticFocusNode,
    required this.checkFocusNode,
    required this.onToggleAutomatic,
    required this.onCheckOrInstall,
  });

  final bool forceSingleColumn;
  final AppUpdateState state;
  final FocusNode automaticFocusNode;
  final FocusNode checkFocusNode;
  final VoidCallback onToggleAutomatic;
  final VoidCallback onCheckOrInstall;

  @override
  Widget build(BuildContext context) {
    final latest = state.latestVersion;
    final numberingNotice = appVersionNumberingNotice(state.currentVersion);
    final currentRelease = _releaseForVersion(state, state.currentVersion);
    final currentReleaseDate = currentRelease?.releasedAtUtc == null
        ? null
        : TetoLocalizations.of(
            context,
          ).date(currentRelease!.releasedAtUtc!, short: true, localTime: false);
    final latestRelease = state.release;
    final currentVersionName = normalizeAppVersion(
      state.currentVersion,
    ).split('+').first;
    final showSeparateLatestRelease =
        latestRelease != null &&
        !state.publishedReleaseIsSuperseded &&
        latestRelease.version != currentVersionName;
    final status =
        state.message ??
        context.tr('Current {version}{latest}', {
          'version': state.currentVersion,
          'latest': latest == null || state.publishedReleaseIsSuperseded
              ? ''
              : ' • ${context.tr('Latest {version}', {'version': _releaseLabelForVersion(context, state, latest)})}',
        });
    final checkLabel = switch (state.phase) {
      AppUpdatePhase.checking => 'Checking…',
      AppUpdatePhase.downloading => context.tr('Downloading {percent}%', {
        'percent': (state.progress * 100).round(),
      }),
      AppUpdatePhase.installing => 'Opening installer…',
      AppUpdatePhase.ready => 'Install update',
      AppUpdatePhase.available => 'Download update',
      _ => 'Check for updates',
    };
    final tvScale = _usesTvSettingsScale(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (numberingNotice != null)
          Padding(
            key: const ValueKey('app-version-numbering-notice'),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
            child: _SettingsPanelSummary(
              title: 'New version numbering',
              subtitle: numberingNotice,
              icon: Icons.info_outline_rounded,
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: tvScale ? 10 : 13,
            vertical: tvScale ? 6 : 11,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    color: context.appPalette.accentBright,
                    size: tvScale ? 22 : 22,
                  ),
                  SizedBox(width: tvScale ? 8 : 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            LocalizedText(
                              'TetoTV ${state.currentVersion}'
                              '${currentReleaseDate == null ? '' : ' • $currentReleaseDate'}',
                              key: const ValueKey(
                                'app-update-version-and-date',
                              ),
                              style: TextStyle(
                                color: _settingsPrimaryText(context),
                                fontSize: tvScale ? 16 : 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (showSeparateLatestRelease)
                              LocalizedText(
                                'Latest {version}',
                                arguments: {
                                  'version': _localizedReleaseLabel(
                                    context,
                                    latestRelease,
                                    state.updateChannel,
                                  ),
                                },
                                key: const ValueKey(
                                  'app-update-latest-version-and-date',
                                ),
                                style: TextStyle(
                                  color: context.appPalette.mutedText,
                                  fontSize: tvScale ? 12 : 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            _StatusPill(
                              connected: true,
                              label: PlatformCapabilities.windows
                                  ? 'WINDOWS TEST UPDATES'
                                  : 'SECURE UPDATES READY',
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        LocalizedText(
                          PlatformCapabilities.windows
                              ? 'Windows installers are checked against the official release manifest and SHA-256 digest. Test installers are unsigned; Windows may show a publisher warning.'
                              : 'Signed releases download securely from the official TetoTV repository.',
                          style: TextStyle(
                            color: context.appPalette.mutedText,
                            fontSize: tvScale ? 12 : 11,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: tvScale ? 5 : 10),
              LocalizedText(
                status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: state.phase == AppUpdatePhase.error
                      ? const Color(0xFFFF929B)
                      : context.appPalette.mutedText,
                  fontSize: tvScale ? 12 : 11,
                  height: 1.25,
                ),
              ),
              if (!state.publishedReleaseIsSuperseded &&
                  state.release?.notes.trim().isNotEmpty == true) ...[
                SizedBox(height: tvScale ? 5 : 10),
                Divider(color: _settingsBorderColor(context, .14), height: 1),
                SizedBox(height: tvScale ? 5 : 10),
                LocalizedText(
                  'WHAT’S NEW',
                  style: TextStyle(
                    color: context.appPalette.accentBright,
                    fontSize: tvScale ? 12 : 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                ReleaseHighlightsList(
                  notes: state.release!.notes,
                  style: TextStyle(fontSize: tvScale ? 12 : 11, height: 1.35),
                ),
              ],
            ],
          ),
        ),
        LayoutBuilder(
          key: const ValueKey('app-update-actions'),
          builder: (context, constraints) {
            final automatic = _SettingsPanelActionRow(
              label: state.automaticUpdates
                  ? 'Automatic: ON'
                  : 'Automatic: OFF',
              subtitle: PlatformCapabilities.windows
                  ? 'Download verified Windows updates automatically. Installing always requires your approval.'
                  : 'Download signed updates automatically when a newer build is available.',
              icon: state.automaticUpdates
                  ? Icons.autorenew_rounded
                  : Icons.update_disabled_rounded,
              onPressed: state.isBusy ? null : onToggleAutomatic,
              focusNode: automaticFocusNode,
              showDivider: forceSingleColumn || !tvScale,
            );
            final check = _SettingsPanelActionRow(
              label: checkLabel,
              subtitle: PlatformCapabilities.windows
                  ? 'Check this channel and open the Windows installer when ready. Settings and downloads are kept.'
                  : 'Check this channel and open Android’s installer when the package is ready.',
              icon: state.downloadedPath != null
                  ? Icons.install_mobile_rounded
                  : state.phase == AppUpdatePhase.available
                  ? Icons.download_rounded
                  : Icons.refresh_rounded,
              onPressed: state.isBusy ? null : onCheckOrInstall,
              focusNode: checkFocusNode,
            );
            if (forceSingleColumn || !tvScale) {
              return Column(children: [automatic, check]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: automatic),
                const SizedBox(width: 8),
                Expanded(child: check),
              ],
            );
          },
        ),
        if (state.phase == AppUpdatePhase.downloading)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: LinearProgressIndicator(
              value: state.progress > 0 ? state.progress : null,
              color: context.appPalette.accentBright,
              backgroundColor: const Color(0xFF2A2A2A),
            ),
          ),
      ],
    );
  }
}

AppReleaseInfo? _releaseForVersion(AppUpdateState state, String version) {
  final normalizedVersion = normalizeAppVersion(version).split('+').first;
  final latestRelease = state.release;
  if (latestRelease != null && latestRelease.version == normalizedVersion) {
    return latestRelease;
  }
  for (final release in state.releaseHistory) {
    if (release.version == normalizedVersion) return release;
  }
  return null;
}

String _localizedReleaseLabel(
  BuildContext context,
  AppReleaseInfo release,
  AppUpdateChannel channel,
) {
  final version = channel.versionLabel(release.version);
  final date = release.releasedAtUtc;
  // Keep the existing GitHub release calendar date; localization should not
  // silently shift a release into the previous day in western time zones.
  return date == null
      ? version
      : '$version • ${TetoLocalizations.of(context).date(date, short: true, localTime: false)}';
}

String _releaseLabelForVersion(
  BuildContext context,
  AppUpdateState state,
  String version,
) {
  final release = _releaseForVersion(state, version);
  return release == null
      ? state.updateChannel.versionLabel(version)
      : _localizedReleaseLabel(context, release, state.updateChannel);
}

class _TopNavigationOrganizer extends StatelessWidget {
  const _TopNavigationOrganizer({
    required this.preferences,
    required this.focusNodes,
    required this.onToggle,
    required this.onSettingsPlacementChanged,
    required this.onMove,
  });

  final SettingsPreferences preferences;
  final Map<TopNavigationDestination, FocusNode> focusNodes;
  final ValueChanged<TopNavigationDestination> onToggle;
  final ValueChanged<SettingsEntryPlacement> onSettingsPlacementChanged;
  final void Function(TopNavigationDestination destination, int offset) onMove;

  @override
  Widget build(BuildContext context) {
    final order = preferences.topNavigationOrder
        .where(
          (destination) =>
              (FeatureAvailability.manga ||
                  destination != TopNavigationDestination.manga) &&
              (preferences.offlineDownloadsEnabled ||
                  destination != TopNavigationDestination.downloads),
        )
        .toList(growable: false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocalizedText(
            'Navigation bar',
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          LocalizedText(
            'Choose which buttons are shown and move them into your preferred order. Settings can move to the profile menu, with a top-row fallback on small screens or when no profile is linked.',
            style: TextStyle(color: context.appPalette.mutedText, fontSize: 10),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < order.length; index++) ...[
            _TopNavigationRow(
              index: index,
              total: order.length,
              destination: order[index],
              visible: preferences.isTopNavigationDestinationVisible(
                order[index],
              ),
              settingsPlacement:
                  order[index] == TopNavigationDestination.settings
                  ? preferences.settingsEntryPlacement
                  : null,
              focusNode: focusNodes[order[index]]!,
              onToggle: () {
                if (order[index] == TopNavigationDestination.settings) {
                  onSettingsPlacementChanged(
                    preferences.settingsEntryPlacement ==
                            SettingsEntryPlacement.topNavigation
                        ? SettingsEntryPlacement.profileMenu
                        : SettingsEntryPlacement.topNavigation,
                  );
                } else {
                  onToggle(order[index]);
                }
              },
              onMoveEarlier: () => onMove(order[index], -1),
              onMoveLater: () => onMove(order[index], 1),
            ),
            if (index != order.length - 1) const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _TopNavigationRow extends StatelessWidget {
  const _TopNavigationRow({
    required this.index,
    required this.total,
    required this.destination,
    required this.visible,
    required this.settingsPlacement,
    required this.focusNode,
    required this.onToggle,
    required this.onMoveEarlier,
    required this.onMoveLater,
  });

  final int index;
  final int total;
  final TopNavigationDestination destination;
  final bool visible;
  final SettingsEntryPlacement? settingsPlacement;
  final FocusNode focusNode;
  final VoidCallback onToggle;
  final VoidCallback onMoveEarlier;
  final VoidCallback onMoveLater;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    final id = destination.name;
    final isSettings = settingsPlacement != null;
    final settingsInProfileMenu =
        settingsPlacement == SettingsEntryPlacement.profileMenu;
    final visibilityControl = Container(
      height: tvScale ? 48 : 48,
      padding: EdgeInsets.symmetric(horizontal: tvScale ? 10 : 12),
      decoration: BoxDecoration(
        color: visible
            ? context.appPalette.accent.withValues(alpha: .28)
            : context.appPalette.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: visible
              ? context.appPalette.accentBright.withValues(alpha: .7)
              : _settingsBorderColor(context, .08),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isSettings
                ? (settingsInProfileMenu
                      ? Icons.account_box_rounded
                      : Icons.view_week_rounded)
                : (visible
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded),
            size: tvScale ? 20 : 19,
            color: visible
                ? _settingsPrimaryText(context)
                : context.appPalette.mutedText,
          ),
          SizedBox(width: tvScale ? 6 : 9),
          Expanded(
            child: LocalizedText(
              destination.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: visible
                    ? _settingsPrimaryText(context)
                    : context.appPalette.mutedText,
                fontSize: tvScale ? 15 : 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          LocalizedText(
            isSettings
                ? (settingsInProfileMenu ? 'PROFILE MENU' : 'TOP ROW')
                : (visible ? 'SHOWN' : 'HIDDEN'),
            style: TextStyle(
              color: visible
                  ? context.appPalette.accentBright
                  : context.appPalette.mutedText,
              fontSize: tvScale ? 9 : 9,
              fontWeight: FontWeight.w900,
              letterSpacing: .7,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      key: ValueKey('settings-top-navigation-$id'),
      container: true,
      label:
          '${destination.displayName}, position ${index + 1} of $total, '
          '${isSettings ? '${settingsPlacement!.displayName} placement' : (visible ? 'shown' : 'hidden')}',
      child: Row(
        children: [
          SizedBox(
            width: tvScale ? 24 : 24,
            child: LocalizedText(
              '${index + 1}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: tvScale ? 12 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TvFocusable(
              key: ValueKey('settings-top-navigation-toggle-$id'),
              focusNode: focusNode,
              onPressed: onToggle,
              focusScale: 1.01,
              borderRadius: BorderRadius.circular(8),
              child: visibilityControl,
            ),
          ),
          const SizedBox(width: 7),
          _ShelfOrderButton(
            key: ValueKey('settings-top-navigation-earlier-$id'),
            icon: Icons.keyboard_arrow_up_rounded,
            label: 'Move ${destination.displayName} earlier',
            onPressed: index == 0 ? null : onMoveEarlier,
          ),
          const SizedBox(width: 5),
          _ShelfOrderButton(
            key: ValueKey('settings-top-navigation-later-$id'),
            icon: Icons.keyboard_arrow_down_rounded,
            label: 'Move ${destination.displayName} later',
            onPressed: index == total - 1 ? null : onMoveLater,
          ),
        ],
      ),
    );
  }
}

class _HomeShelfRow extends StatelessWidget {
  const _HomeShelfRow({
    required this.index,
    required this.total,
    required this.shelf,
    required this.enabled,
    required this.focusNode,
    this.autofocus = false,
    required this.onToggle,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final int index;
  final int total;
  final HomeShelf shelf;
  final bool enabled;
  final FocusNode focusNode;
  final bool autofocus;
  final VoidCallback onToggle;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Row(
      children: [
        SizedBox(
          width: tvScale ? 24 : 24,
          child: LocalizedText(
            '${index + 1}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.appPalette.mutedText,
              fontSize: tvScale ? 11 : 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TvFocusable(
            focusNode: focusNode,
            autofocus: autofocus,
            onPressed: onToggle,
            focusScale: 1.005,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: BoxConstraints(minHeight: tvScale ? 48 : 54),
              padding: EdgeInsets.symmetric(horizontal: tvScale ? 10 : 12),
              decoration: BoxDecoration(
                color: enabled
                    ? context.appPalette.accent.withValues(alpha: .28)
                    : context.appPalette.surfaceRaised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: enabled
                      ? context.appPalette.accentBright.withValues(alpha: .7)
                      : _settingsBorderColor(context, .08),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    enabled
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: tvScale ? 20 : 20,
                    color: enabled
                        ? _settingsPrimaryText(context)
                        : context.appPalette.mutedText,
                  ),
                  SizedBox(width: tvScale ? 6 : 9),
                  Expanded(
                    child: LocalizedText(
                      shelf.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: enabled
                            ? _settingsPrimaryText(context)
                            : context.appPalette.mutedText,
                        fontSize: tvScale ? 15 : 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  LocalizedText(
                    enabled ? 'SHOWN' : 'HIDDEN',
                    style: TextStyle(
                      color: enabled
                          ? context.appPalette.accentBright
                          : context.appPalette.mutedText,
                      fontSize: tvScale ? 9 : 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .7,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        _ShelfOrderButton(
          icon: Icons.keyboard_arrow_up_rounded,
          label: 'Move ${shelf.displayName} up',
          onPressed: index == 0 ? null : onMoveUp,
        ),
        const SizedBox(width: 5),
        _ShelfOrderButton(
          icon: Icons.keyboard_arrow_down_rounded,
          label: 'Move ${shelf.displayName} down',
          onPressed: index == total - 1 ? null : onMoveDown,
        ),
      ],
    );
  }
}

class _ShelfOrderButton extends StatelessWidget {
  const _ShelfOrderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final size = _usesTvSettingsScale(context) ? 36.0 : 40.0;
    final iconSize = _usesTvSettingsScale(context) ? 20.0 : 20.0;
    if (onPressed == null) {
      return SizedBox(
        width: size,
        height: size,
        child: Icon(
          icon,
          color: _settingsBorderColor(context, .24),
          size: iconSize,
        ),
      );
    }
    return Semantics(
      label: label,
      button: true,
      child: TvFocusable(
        onPressed: onPressed!,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.appPalette.surfaceRaised,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: iconSize),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: tvScale ? 20 : 21,
                color: context.appPalette.accentBright,
              ),
              SizedBox(width: tvScale ? 6 : 10),
              Expanded(
                child: LocalizedText(
                  _settingsDisplayLabel(title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _settingsPrimaryText(context),
                    fontSize: tvScale ? 18 : 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: tvScale ? 3 : 5),
          Padding(
            padding: EdgeInsets.only(left: tvScale ? 26 : 31),
            child: LocalizedText(
              subtitle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: tvScale ? 12 : 11,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsPanelSummary extends StatelessWidget {
  const _SettingsPanelSummary({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.status,
    this.error,
    this.errorKey,
    this.iconColor,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? status;
  final String? error;
  final Key? errorKey;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Container(
      constraints: BoxConstraints(minHeight: tvScale ? 48 : 64),
      padding: EdgeInsets.symmetric(
        horizontal: tvScale ? 10 : 13,
        vertical: tvScale ? 5 : 11,
      ),
      decoration: BoxDecoration(
        color: context.appPalette.surface,
        border: Border(
          bottom: BorderSide(color: _settingsBorderColor(context, .14)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: tvScale ? 22 : 22,
            color: iconColor ?? _settingsPrimaryText(context),
          ),
          SizedBox(width: tvScale ? 8 : 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedText(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _settingsPrimaryText(context),
                    fontSize: tvScale ? 16 : 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: tvScale ? 2 : 3),
                LocalizedText(
                  subtitle,
                  maxLines: tvScale ? 3 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: tvScale ? 12 : 11,
                    height: 1.25,
                  ),
                ),
                if (error case final message?) ...[
                  const SizedBox(height: 5),
                  LocalizedText(
                    message,
                    key: errorKey,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: const Color(0xFFFF929B),
                      fontSize: tvScale ? 12 : 11,
                      height: 1.25,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (status case final trailing?) ...[
            SizedBox(width: tvScale ? 6 : 10),
            trailing,
          ],
        ],
      ),
    );
  }
}

class _SettingsPanelActionRow extends StatelessWidget {
  const _SettingsPanelActionRow({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.subtitle,
    this.focusNode,
    this.showDivider = false,
    this.showChevron = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool showDivider;
  final bool showChevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final row = _AppearanceActionRow(
      label: label,
      subtitle: subtitle,
      icon: icon,
      focusNode: enabled ? focusNode : null,
      showDivider: showDivider,
      showChevron: showChevron,
      destructive: destructive,
      onPressed: onPressed ?? () {},
    );
    if (enabled) return row;
    return ExcludeFocus(
      excluding: true,
      child: IgnorePointer(child: Opacity(opacity: .5, child: row)),
    );
  }
}

class _LegalNoticesPanel extends StatelessWidget {
  const _LegalNoticesPanel({
    required this.privacyFocusNode,
    required this.licenseFocusNode,
  });

  final FocusNode privacyFocusNode;
  final FocusNode licenseFocusNode;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _usesTvSettingsScale(context) ? 10 : 13,
          vertical: _usesTvSettingsScale(context) ? 6 : 11,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocalizedText(
              'TetoTV is an independent, unofficial client. It is not affiliated with or endorsed by AniList, MAL, Kitsu, SIMKL, debrid services, addon authors, or media rights holders. Users add and are responsible for their own services and repositories.',
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 7),
            LocalizedText(
              '重音テト © 線 / 小山乃舞世 / TWINDRILL',
              style: TextStyle(
                color: _settingsPrimaryText(context),
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            LocalizedText(
              'Development disclosure: TetoTV includes code created and reviewed with AI-assisted development tools. Releases are tested and maintained by the project owner.',
              style: TextStyle(
                color: context.appPalette.mutedText,
                fontSize: _usesTvSettingsScale(context) ? 12 : 11,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
      _AppearanceActionRow(
        label: 'Privacy & data',
        subtitle: 'Review what TetoTV stores, processes, and shares.',
        icon: Icons.privacy_tip_outlined,
        focusNode: privacyFocusNode,
        showDivider: true,
        onPressed: () => context.push('/settings/privacy'),
      ),
      _AppearanceActionRow(
        label: 'Third-party notices',
        subtitle: 'Read attribution and open-source license notices.',
        icon: Icons.description_outlined,
        focusNode: licenseFocusNode,
        onPressed: () => context.push('/settings/notices'),
      ),
    ],
  );
}

class _CommunityPanels extends StatelessWidget {
  const _CommunityPanels({
    required this.forceSingleColumn,
    required this.discordQrFocusNode,
    required this.discordFocusNode,
    required this.donationQrFocusNode,
    required this.donationFocusNode,
  });

  final bool forceSingleColumn;
  final FocusNode discordQrFocusNode;
  final FocusNode discordFocusNode;
  final FocusNode donationQrFocusNode;
  final FocusNode donationFocusNode;

  @override
  Widget build(BuildContext context) {
    final discord = _DiscordCommunityPanel(
      qrFocusNode: discordQrFocusNode,
      focusNode: discordFocusNode,
    );
    final donation = _DonationPanel(
      qrFocusNode: donationQrFocusNode,
      focusNode: donationFocusNode,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900 || forceSingleColumn) {
          return Column(
            children: [
              discord,
              Divider(color: _settingsBorderColor(context, .14), height: 1),
              donation,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: discord),
            SizedBox(
              width: 1,
              height: _usesTvSettingsScale(context) ? 132 : 160,
              child: ColoredBox(color: _settingsBorderColor(context, .14)),
            ),
            Expanded(child: donation),
          ],
        );
      },
    );
  }
}

class _DiscordCommunityPanel extends StatelessWidget {
  const _DiscordCommunityPanel({
    required this.qrFocusNode,
    required this.focusNode,
  });

  static const inviteUrl = 'https://discord.gg/juC6k7d4WY';
  final FocusNode qrFocusNode;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final qr = CopyableQrInteraction(
      data: inviteUrl,
      semanticsLabel: 'QR code for the TetoTV Discord invite',
      confirmationMessage: 'Discord invite copied.',
      focusNode: qrFocusNode,
      showHint: false,
      child: Container(
        width: _usesTvSettingsScale(context) ? 96 : 132,
        height: _usesTvSettingsScale(context) ? 96 : 132,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: QrImageView(
          data: inviteUrl,
          version: QrVersions.auto,
          padding: EdgeInsets.zero,
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Colors.black,
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Colors.black,
          ),
        ),
      ),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        LocalizedText(
          'Join the TetoTV Discord',
          style: TextStyle(
            color: _settingsPrimaryText(context),
            fontSize: _usesTvSettingsScale(context) ? 16 : 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        LocalizedText(
          'Scan the code with your phone, or select the invite below to copy it.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: _usesTvSettingsScale(context) ? 12 : 11,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        _SettingsPanelActionRow(
          label: 'Copy Discord invite',
          subtitle: inviteUrl,
          icon: Icons.copy_rounded,
          focusNode: focusNode,
          showChevron: false,
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: inviteUrl));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: LocalizedText('Discord invite copied.')),
            );
          },
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.all(_usesTvSettingsScale(context) ? 8 : 13),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 380) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                qr,
                SizedBox(height: _usesTvSettingsScale(context) ? 8 : 14),
                Align(alignment: Alignment.centerLeft, child: copy),
              ],
            );
          }
          return Row(
            children: [
              qr,
              SizedBox(width: _usesTvSettingsScale(context) ? 10 : 18),
              Expanded(child: copy),
            ],
          );
        },
      ),
    );
  }
}

class _WindowsControllerHelp extends StatelessWidget {
  const _WindowsControllerHelp();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.sports_esports_rounded,
              color: context.appPalette.secondaryAccent,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: LocalizedText('Xbox, PlayStation & Switch controllers'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const LocalizedText(
          'Connect by USB or pair in Windows Bluetooth settings. Controllers work automatically while TetoTV is the active window.',
        ),
        const SizedBox(height: 8),
        const LocalizedText(
          'D-pad / left stick: navigate. A / Cross: select. B / Circle: back. Switch uses A to select and B to go back. Options / Menu / +: options. LB / RB (L1 / R1, L / R): previous / next Settings page; seek in video. Right-stick click: play or pause.',
        ),
      ],
    ),
  );
}

class _DiscordPresencePanel extends StatelessWidget {
  const _DiscordPresencePanel({
    required this.state,
    required this.primaryFocusNode,
    required this.unlinkFocusNode,
    required this.onLink,
    required this.onToggle,
    required this.onRetry,
    required this.onUnlink,
  });

  final DiscordPresenceState state;
  final FocusNode primaryFocusNode;
  final FocusNode unlinkFocusNode;
  final VoidCallback onLink;
  final VoidCallback onToggle;
  final VoidCallback onRetry;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final statusLabel = !state.loaded
        ? 'CHECKING'
        : !state.available
        ? 'UNAVAILABLE'
        : !state.linked
        ? 'NOT LINKED'
        : state.connected
        ? 'CONNECTED'
        : state.enabled
        ? switch (state.connectionStatus) {
            'waiting_for_discord' => 'OPEN DISCORD',
            'activity_error' => 'ACTIVITY REJECTED',
            'connecting' => 'CONNECTING',
            _ => state.connectionStatus.replaceAll('_', ' ').toUpperCase(),
          }
        : 'DISABLED';
    final primaryLabel = !state.loaded
        ? 'Checking Discord'
        : !state.available
        ? 'Unavailable on this device'
        : !state.linked
        ? 'Connect Discord'
        : state.desktopClient
        ? state.enabled
              ? 'Disable Rich Presence'
              : 'Enable Rich Presence'
        : state.enabled && !state.connected
        ? 'Retry connection'
        : state.enabled
        ? 'Disable Rich Presence'
        : 'Enable Rich Presence';
    final primaryIcon = !state.linked
        ? Icons.login_rounded
        : state.enabled && state.connected
        ? Icons.visibility_off_rounded
        : Icons.sensors_rounded;
    final VoidCallback? primaryAction = state.busy || !state.available
        ? null
        : !state.linked
        ? onLink
        : state.desktopClient
        ? onToggle
        : state.enabled && !state.connected
        ? onRetry
        : onToggle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsPanelSummary(
          title: state.desktopClient
              ? 'Discord desktop presence'
              : state.linked
              ? 'Discord account linked'
              : 'Discord account',
          subtitle: state.desktopClient
              ? 'Optional. Uses the signed-in Discord desktop app on this PC. No separate account linking is needed. Open Discord and allow activity sharing to show what you watch or read.'
              : 'Optional. When enabled, Discord can show the anime title, episode, playing or paused state, and playback timer. TetoTV never asks for or stores your Discord password.',
          icon: Icons.sports_esports_rounded,
          iconColor: const Color(0xFFB7BCFF),
          status: _StatusPill(connected: state.connected, label: statusLabel),
          error: state.error,
        ),
        Column(
          key: const ValueKey('discord-presence-actions'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SettingsPanelActionRow(
              label: state.busy ? 'Please wait…' : primaryLabel,
              subtitle: state.desktopClient
                  ? 'Turn local Discord activity sharing on or off. Discord reconnects automatically when opened.'
                  : !state.linked
                  ? 'Authorize TetoTV through Discord’s secure account-linking flow.'
                  : state.enabled
                  ? 'Control whether your current playback appears on Discord.'
                  : 'Turn Rich Presence back on for this linked account.',
              icon: primaryIcon,
              focusNode: primaryFocusNode,
              showDivider: state.linked && !state.desktopClient,
              showChevron: !state.linked,
              onPressed: primaryAction,
            ),
            if (state.linked && !state.desktopClient)
              _SettingsPanelActionRow(
                label: 'Unlink Discord',
                subtitle:
                    'Remove this Discord connection from TetoTV on this device.',
                icon: Icons.link_off_rounded,
                focusNode: unlinkFocusNode,
                destructive: true,
                onPressed: state.busy ? null : onUnlink,
              ),
          ],
        ),
      ],
    );
  }
}

class _DonationPanel extends StatelessWidget {
  const _DonationPanel({required this.qrFocusNode, required this.focusNode});

  static const donationUrl = 'https://ko-fi.com/lindowsosx';
  final FocusNode qrFocusNode;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final qr = CopyableQrInteraction(
      data: donationUrl,
      semanticsLabel: 'QR code for the TetoTV Ko-fi donation page',
      confirmationMessage: 'Ko-fi donation link copied.',
      focusNode: qrFocusNode,
      showHint: false,
      child: Container(
        width: _usesTvSettingsScale(context) ? 96 : 132,
        height: _usesTvSettingsScale(context) ? 96 : 132,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: QrImageView(
          data: donationUrl,
          version: QrVersions.auto,
          padding: EdgeInsets.zero,
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Colors.black,
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Colors.black,
          ),
        ),
      ),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        LocalizedText(
          'Support TetoTV',
          style: TextStyle(
            color: _settingsPrimaryText(context),
            fontSize: _usesTvSettingsScale(context) ? 16 : 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        LocalizedText(
          'Donations are optional. Scan with your phone to open the official '
          'TetoTV Ko-fi page, or select the link below to copy it.',
          style: TextStyle(
            color: context.appPalette.mutedText,
            fontSize: _usesTvSettingsScale(context) ? 12 : 11,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),
        _SettingsPanelActionRow(
          label: 'Copy Ko-fi link',
          subtitle: donationUrl,
          icon: Icons.volunteer_activism_rounded,
          focusNode: focusNode,
          showChevron: false,
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: donationUrl));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: LocalizedText('Ko-fi donation link copied.'),
              ),
            );
          },
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.all(_usesTvSettingsScale(context) ? 8 : 13),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 380) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                qr,
                SizedBox(height: _usesTvSettingsScale(context) ? 8 : 14),
                Align(alignment: Alignment.centerLeft, child: copy),
              ],
            );
          }
          return Row(
            children: [
              qr,
              SizedBox(width: _usesTvSettingsScale(context) ? 10 : 18),
              Expanded(child: copy),
            ],
          );
        },
      ),
    );
  }
}

class _ServiceAccountHeader extends StatelessWidget {
  const _ServiceAccountHeader({
    required this.icon,
    required this.gradient,
    required this.title,
    required this.status,
    required this.description,
    required this.action,
  });

  final IconData icon;
  final List<Color> gradient;
  final String title;
  final Widget status;
  final String description;
  final Widget action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SettingsPanelSummary(
        title: title,
        subtitle: description,
        icon: icon,
        status: status,
        iconColor: Color.lerp(gradient.first, gradient.last, .5),
      ),
      action,
    ],
  );
}

class _RealDebridPanel extends StatelessWidget {
  const _RealDebridPanel({
    required this.state,
    required this.onDisconnect,
    required this.onDeviceConnect,
    required this.connectFocusNode,
  });

  final RealDebridSettingsState state;
  final VoidCallback onDisconnect;
  final VoidCallback onDeviceConnect;
  final FocusNode connectFocusNode;

  @override
  Widget build(BuildContext context) {
    final account = state.account;
    return Column(
      children: [
        _ServiceAccountHeader(
          icon: Icons.cloud_download_rounded,
          gradient: [
            context.appPalette.accent,
            context.appPalette.secondaryAccent,
          ],
          title: 'Real-Debrid',
          status: _StatusPill(
            connected: account != null,
            label: account == null
                ? state.hasSavedToken
                      ? 'RECONNECTING'
                      : 'NOT CONNECTED'
                : account.isPremium
                ? 'PREMIUM'
                : account.type.toUpperCase(),
          ),
          description: account == null
              ? 'Authorize securely with Real-Debrid on your phone or computer.'
              : 'Connected as ${account.username}. Cached torrents will '
                    'resolve almost instantly.',
          action: account == null
              ? _SettingsPanelActionRow(
                  label: 'Connect by QR',
                  subtitle: 'Open the secure device authorization flow.',
                  icon: Icons.qr_code_rounded,
                  onPressed: onDeviceConnect,
                  focusNode: connectFocusNode,
                )
              : _SettingsPanelActionRow(
                  label: 'Disconnect',
                  subtitle: 'Remove the saved Real-Debrid connection.',
                  icon: Icons.link_off_rounded,
                  onPressed: onDisconnect,
                  focusNode: connectFocusNode,
                ),
        ),
        if (state.errorMessage case final error?) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              error,
              style: TextStyle(
                color: const Color(0xFFFF929B),
                fontSize: _usesTvSettingsScale(context) ? 13 : 11,
                height: 1.3,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TorBoxPanel extends StatelessWidget {
  const _TorBoxPanel({
    required this.state,
    required this.tokenController,
    required this.onSave,
    required this.onDisconnect,
    required this.onDeviceConnect,
    required this.actionFocusNode,
    required this.tokenFocusNode,
    required this.saveFocusNode,
  });

  final TorBoxSettingsState state;
  final TextEditingController tokenController;
  final VoidCallback onSave;
  final VoidCallback onDisconnect;
  final VoidCallback onDeviceConnect;
  final FocusNode actionFocusNode;
  final FocusNode tokenFocusNode;
  final FocusNode saveFocusNode;

  @override
  Widget build(BuildContext context) {
    final account = state.account;
    return Column(
      children: [
        _ServiceAccountHeader(
          icon: Icons.cloud_circle_rounded,
          gradient: [
            context.appPalette.accent,
            context.appPalette.accentBright,
          ],
          title: 'TorBox',
          status: _StatusPill(
            connected: account != null,
            label: account == null
                ? state.hasSavedToken
                      ? 'RECONNECTING'
                      : 'NOT CONNECTED'
                : account.planName.toUpperCase(),
          ),
          description: account == null
              ? 'Authorize with a QR code, or enter a TorBox API token below.'
              : 'Connected as ${account.email}. Torrent files are resolved '
                    'and streamed through TorBox only.',
          action: account == null
              ? _SettingsPanelActionRow(
                  label: 'Connect by QR',
                  subtitle: 'Open TorBox device authorization.',
                  icon: Icons.qr_code_rounded,
                  onPressed: onDeviceConnect,
                  focusNode: actionFocusNode,
                  showDivider: true,
                )
              : _SettingsPanelActionRow(
                  label: 'Disconnect',
                  subtitle: 'Remove the saved TorBox connection.',
                  icon: Icons.link_off_rounded,
                  onPressed: onDisconnect,
                  focusNode: actionFocusNode,
                ),
        ),
        if (state.errorMessage case final error?) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              error,
              style: TextStyle(
                color: const Color(0xFFFF929B),
                fontSize: _usesTvSettingsScale(context) ? 13 : 11,
                height: 1.3,
              ),
            ),
          ),
        ],
        if (account == null) ...[
          _SettingsTokenEditor(
            title: 'TorBox API token',
            labelText: 'Personal API token',
            keyboardTitle: 'Enter TorBox token',
            controller: tokenController,
            tokenFocusNode: tokenFocusNode,
            saveFocusNode: saveFocusNode,
            isLoading: state.isLoading,
            onSave: onSave,
          ),
        ],
      ],
    );
  }
}

class _ApiKeyDebridPanel extends StatelessWidget {
  const _ApiKeyDebridPanel({
    required this.title,
    required this.icon,
    required this.gradient,
    required this.connected,
    required this.hasSavedToken,
    required this.connectedLabel,
    required this.description,
    required this.isLoading,
    required this.tokenController,
    required this.tokenTitle,
    required this.keyboardTitle,
    required this.connectLabel,
    required this.connectIcon,
    required this.onSave,
    required this.onDisconnect,
    required this.onConnect,
    required this.actionFocusNode,
    required this.tokenFocusNode,
    required this.saveFocusNode,
    this.errorMessage,
  });

  final String title;
  final IconData icon;
  final List<Color> gradient;
  final bool connected;
  final bool hasSavedToken;
  final String connectedLabel;
  final String description;
  final String? errorMessage;
  final bool isLoading;
  final TextEditingController tokenController;
  final String tokenTitle;
  final String keyboardTitle;
  final String connectLabel;
  final IconData connectIcon;
  final VoidCallback onSave;
  final VoidCallback onDisconnect;
  final VoidCallback onConnect;
  final FocusNode actionFocusNode;
  final FocusNode tokenFocusNode;
  final FocusNode saveFocusNode;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _ServiceAccountHeader(
        icon: icon,
        gradient: gradient,
        title: title,
        status: _StatusPill(
          connected: connected,
          label: connected
              ? connectedLabel
              : hasSavedToken
              ? 'RECONNECTING'
              : 'NOT CONNECTED',
        ),
        description: description,
        action: _SettingsPanelActionRow(
          label: connected ? 'Disconnect' : connectLabel,
          subtitle: connected
              ? 'Remove this saved debrid connection.'
              : 'Open the provider authorization flow.',
          icon: connected ? Icons.link_off_rounded : connectIcon,
          onPressed: connected ? onDisconnect : onConnect,
          focusNode: actionFocusNode,
          showDivider: !connected,
        ),
      ),
      if (errorMessage case final error?) ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            error,
            style: TextStyle(
              color: const Color(0xFFFF929B),
              fontSize: _usesTvSettingsScale(context) ? 13 : 11,
              height: 1.3,
            ),
          ),
        ),
      ],
      if (!connected) ...[
        _SettingsTokenEditor(
          title: tokenTitle,
          labelText: 'Personal API key',
          keyboardTitle: keyboardTitle,
          controller: tokenController,
          tokenFocusNode: tokenFocusNode,
          saveFocusNode: saveFocusNode,
          isLoading: isLoading,
          onSave: onSave,
        ),
      ],
    ],
  );
}

class _SettingsTokenEditor extends StatelessWidget {
  const _SettingsTokenEditor({
    required this.title,
    required this.labelText,
    required this.keyboardTitle,
    required this.controller,
    required this.tokenFocusNode,
    required this.saveFocusNode,
    required this.isLoading,
    required this.onSave,
    this.onSubmitted,
    this.error,
  });

  final String title;
  final String labelText;
  final String keyboardTitle;
  final TextEditingController controller;
  final FocusNode tokenFocusNode;
  final FocusNode saveFocusNode;
  final bool isLoading;
  final VoidCallback onSave;
  final ValueChanged<String>? onSubmitted;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: context.appPalette.surface,
          padding: EdgeInsets.symmetric(
            horizontal: tvScale ? 10 : 13,
            vertical: tvScale ? 6 : 11,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.key_rounded,
                    size: tvScale ? 22 : 22,
                    color: _settingsPrimaryText(context),
                  ),
                  SizedBox(width: tvScale ? 8 : 14),
                  Expanded(
                    child: LocalizedText(
                      title,
                      style: TextStyle(
                        color: _settingsPrimaryText(context),
                        fontSize: tvScale ? 16 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tvScale ? 6 : 9),
              TvTextInput(
                focusNode: tokenFocusNode,
                controller: controller,
                labelText: labelText,
                hintText: 'Select to open the TV keyboard',
                keyboardTitle: keyboardTitle,
                obscureText: true,
                onSubmitted: onSubmitted ?? (_) => onSave(),
              ),
              if (error case final message?) ...[
                SizedBox(height: tvScale ? 5 : 8),
                LocalizedText(
                  message,
                  style: TextStyle(
                    color: const Color(0xFFFF8DA0),
                    fontSize: tvScale ? 12 : 11,
                  ),
                ),
              ],
            ],
          ),
        ),
        _SettingsPanelActionRow(
          label: isLoading ? 'Checking…' : 'Save & verify',
          subtitle: 'Validate and save this credential securely.',
          icon: isLoading ? Icons.sync_rounded : Icons.verified_user_rounded,
          focusNode: saveFocusNode,
          onPressed: isLoading ? null : onSave,
        ),
      ],
    );
  }
}

class _LocalProfilesPanel extends StatelessWidget {
  const _LocalProfilesPanel({required this.state, required this.focusNode});

  final LocalProfilesState state;
  final FocusNode focusNode;

  Future<void> _openManager(BuildContext context) => showTetoDialog<void>(
    context: context,
    barrierColor: const Color(0xD9000000),
    builder: (_) => const _LocalProfilesDialog(),
  );

  @override
  Widget build(BuildContext context) {
    final active = state.activeProfile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsPanelSummary(
          title: 'Local profiles',
          subtitle: active == null
              ? 'Use TetoTV without linking AniList, MAL, Kitsu, or SIMKL by creating a name stored only on this device. History and settings are shared; account credentials stay separate.'
              : 'Using ${active.displayName}. This name appears in the profile switcher and Watch Party. History and settings are shared; tracker credentials stay separate.',
          icon: Icons.person_outline_rounded,
          iconColor: context.appPalette.secondaryAccent,
          status: _StatusPill(
            connected: active != null,
            label: active == null ? 'OPTIONAL' : 'ACTIVE',
          ),
          error: state.error,
          errorKey: const ValueKey('local-profiles-error'),
        ),
        _SettingsPanelActionRow(
          key: const ValueKey('manage-local-profiles'),
          label: state.isLoading ? 'Loading…' : 'Manage',
          subtitle:
              'Create, switch, or remove names stored locally on this device.',
          icon: Icons.manage_accounts_outlined,
          focusNode: focusNode,
          showChevron: true,
          onPressed: state.isLoading ? null : () => _openManager(context),
        ),
      ],
    );
  }
}

class _LocalProfilesDialog extends ConsumerStatefulWidget {
  const _LocalProfilesDialog();

  @override
  ConsumerState<_LocalProfilesDialog> createState() =>
      _LocalProfilesDialogState();
}

class _LocalProfilesDialogState extends ConsumerState<_LocalProfilesDialog> {
  final _nameController = TextEditingController();
  final _backFocus = FocusNode(debugLabel: 'local-profiles.back');
  final _nameFocus = FocusNode(debugLabel: 'local-profiles.name');
  final _createFocus = FocusNode(debugLabel: 'local-profiles.create');
  final Map<String, FocusNode> _deleteFocusNodes = <String, FocusNode>{};
  String? _message;

  FocusNode _deleteFocusFor(LocalProfile profile) =>
      _deleteFocusNodes.putIfAbsent(
        profile.id,
        () => FocusNode(debugLabel: 'local-profiles.delete.${profile.id}'),
      );

  FocusNode? get _nearestDeleteFocus {
    final profiles = ref.read(localProfilesControllerProvider).profiles;
    if (profiles.isEmpty) return null;
    return _deleteFocusNodes[profiles.last.id];
  }

  void _rehomeFocusAfterProfileMutation({String? preferredProfileId}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final profiles = ref.read(localProfilesControllerProvider).profiles;
      final preferred = preferredProfileId == null
          ? null
          : profiles
                .where((profile) => profile.id == preferredProfileId)
                .firstOrNull;
      final target = preferred == null
          ? (_nearestDeleteFocus ?? _backFocus)
          : _deleteFocusFor(preferred);
      final targetContext = target.context;
      if (!target.canRequestFocus ||
          targetContext == null ||
          !targetContext.mounted) {
        _backFocus.requestFocus();
        return;
      }
      target.requestFocus();
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _backFocus.dispose();
    _nameFocus.dispose();
    _createFocus.dispose();
    for (final node in _deleteFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final current = FocusManager.instance.primaryFocus;
    FocusNode? target;
    if (current == _nameFocus) {
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        target = _createFocus;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        target = _nearestDeleteFocus ?? _backFocus;
      }
    } else if (current == _createFocus) {
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        target = _nameFocus;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        target = _nearestDeleteFocus ?? _backFocus;
      }
    } else if (_deleteFocusNodes.containsValue(current) &&
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      target = _backFocus;
    } else if (current == _backFocus &&
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      target = _nearestDeleteFocus ?? _nameFocus;
    }
    if (target == null || target.context == null) {
      return KeyEventResult.ignored;
    }
    target.requestFocus();
    return KeyEventResult.handled;
  }

  Future<void> _create([String? submitted]) async {
    final value = (submitted ?? _nameController.text).trim();
    final created = await ref
        .read(localProfilesControllerProvider.notifier)
        .create(value);
    if (!mounted) return;
    if (created) {
      _nameController.clear();
      setState(() => _message = 'Local profile created and selected.');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _backFocus.requestFocus();
        final backContext = _backFocus.context;
        if (backContext != null && backContext.mounted) {
          Scrollable.ensureVisible(
            backContext,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  Future<void> _activate(LocalProfile profile) async {
    final selected = await ref
        .read(localProfilesControllerProvider.notifier)
        .activate(profile);
    if (mounted && selected) {
      setState(() => _message = '${profile.displayName} is now active.');
      _rehomeFocusAfterProfileMutation(preferredProfileId: profile.id);
    }
  }

  Future<void> _delete(LocalProfile profile) async {
    final profilesBeforeDelete = ref
        .read(localProfilesControllerProvider)
        .profiles;
    final deletedIndex = profilesBeforeDelete.indexWhere(
      (candidate) => candidate.id == profile.id,
    );
    final confirmed = await showTetoDialog<bool>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (context) => TetoConfirmationDialog(
        title: context.tr('Delete {name}?', {'name': profile.displayName}),
        message:
            'This removes only the local profile name. Shared history, settings, and connected trackers stay saved.',
        confirmLabel: 'Delete',
        icon: Icons.person_remove_outlined,
        confirmIcon: Icons.delete_outline_rounded,
      ),
    );
    if (!mounted || confirmed != true) return;
    final deleted = await ref
        .read(localProfilesControllerProvider.notifier)
        .delete(profile);
    if (mounted && deleted) {
      setState(() => _message = '${profile.displayName} was deleted.');
      final remaining = ref.read(localProfilesControllerProvider).profiles;
      final preferredIndex = remaining.isEmpty
          ? -1
          : deletedIndex.clamp(0, remaining.length - 1);
      _rehomeFocusAfterProfileMutation(
        preferredProfileId: preferredIndex < 0
            ? null
            : remaining[preferredIndex].id,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(localProfilesControllerProvider);
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleKey,
      child: Dialog(
        key: const ValueKey('local-profiles-dialog'),
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(_usesTvSettingsScale(context) ? 10 : 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _usesTvSettingsScale(context) ? 560 : 760,
            maxHeight: MediaQuery.sizeOf(context).height * .86,
          ),
          child: DecoratedBox(
            decoration: TetoBoxStyle.decoration(context.appPalette),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(_usesTvSettingsScale(context) ? 10 : 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TetoBackButton(
                        key: const ValueKey('local-profiles-back'),
                        focusNode: _backFocus,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      SizedBox(width: _usesTvSettingsScale(context) ? 6 : 10),
                      Icon(
                        Icons.person_outline_rounded,
                        color: context.appPalette.secondaryAccent,
                      ),
                      SizedBox(width: _usesTvSettingsScale(context) ? 5 : 9),
                      Expanded(
                        child: LocalizedText(
                          'Local profiles',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  LocalizedText(
                    'Names are stored only on this device and never include tracker credentials. The selected name is shared with Watch Party participants.',
                    style: TextStyle(color: context.appPalette.mutedText),
                  ),
                  if (state.profiles.isEmpty) ...[
                    SizedBox(height: _usesTvSettingsScale(context) ? 8 : 16),
                    const LocalizedText('No local profiles yet.'),
                  ] else ...[
                    SizedBox(height: _usesTvSettingsScale(context) ? 7 : 14),
                    for (final profile in state.profiles) ...[
                      _LocalProfileRow(
                        profile: profile,
                        active: state.activeProfileId == profile.id,
                        busy: state.isLoading,
                        deleteFocusNode: _deleteFocusFor(profile),
                        onActivate: () => _activate(profile),
                        onDelete: () => _delete(profile),
                      ),
                      SizedBox(height: _usesTvSettingsScale(context) ? 4 : 8),
                    ],
                  ],
                  SizedBox(height: _usesTvSettingsScale(context) ? 5 : 10),
                  Divider(color: _settingsBorderColor(context, .10), height: 1),
                  SizedBox(height: _usesTvSettingsScale(context) ? 7 : 14),
                  _ResponsiveTokenRow(
                    title: 'New local profile',
                    input: TvTextInput(
                      key: const ValueKey('local-profile-name-input'),
                      controller: _nameController,
                      focusNode: _nameFocus,
                      autofocus: state.profiles.isEmpty,
                      labelText: 'Display name',
                      hintText: 'Select to enter a name',
                      helperText:
                          '1–48 characters; do not use an email address',
                      keyboardTitle: 'Enter local profile name',
                      maxLength: localProfileMaximumDisplayNameLength,
                      onSubmitted: _create,
                    ),
                    action: _TvTextButton(
                      key: const ValueKey('create-local-profile'),
                      label: state.isLoading ? 'Saving…' : 'Create',
                      icon: Icons.person_add_alt_1_rounded,
                      focusNode: _createFocus,
                      onPressed: state.isLoading ? null : _create,
                    ),
                  ),
                  if (_message ?? state.error case final message?) ...[
                    SizedBox(height: _usesTvSettingsScale(context) ? 5 : 10),
                    LocalizedText(
                      message,
                      key: const ValueKey('local-profiles-dialog-message'),
                      style: TextStyle(
                        color: state.error == null
                            ? context.appPalette.accentBright
                            : const Color(0xFFFF8DA0),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalProfileRow extends StatelessWidget {
  const _LocalProfileRow({
    required this.profile,
    required this.active,
    required this.busy,
    required this.deleteFocusNode,
    required this.onActivate,
    required this.onDelete,
  });

  final LocalProfile profile;
  final bool active;
  final bool busy;
  final FocusNode deleteFocusNode;
  final VoidCallback onActivate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('local-profile-row-${profile.id}'),
    padding: EdgeInsets.symmetric(
      horizontal: _usesTvSettingsScale(context) ? 8 : 12,
      vertical: _usesTvSettingsScale(context) ? 5 : 10,
    ),
    decoration: BoxDecoration(
      color: context.appPalette.background.withValues(alpha: .62),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(
        color: active
            ? context.appPalette.accentBright.withValues(alpha: .7)
            : _settingsBorderColor(context, .10),
      ),
    ),
    child: Row(
      children: [
        Icon(
          active ? Icons.person_rounded : Icons.person_outline_rounded,
          color: active
              ? context.appPalette.accentBright
              : context.appPalette.mutedText,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            profile.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 8),
        if (active)
          const _StatusPill(connected: true, label: 'ACTIVE')
        else
          _TvTextButton(
            key: ValueKey('activate-local-profile-${profile.id}'),
            label: 'Use',
            icon: Icons.check_rounded,
            onPressed: busy ? null : onActivate,
          ),
        const SizedBox(width: 8),
        _TvTextButton(
          key: ValueKey('delete-local-profile-${profile.id}'),
          label: 'Delete',
          icon: Icons.delete_outline_rounded,
          focusNode: deleteFocusNode,
          onPressed: busy ? null : onDelete,
        ),
      ],
    ),
  );
}

class _TrackingPanel extends StatefulWidget {
  const _TrackingPanel({
    required this.provider,
    required this.color,
    required this.description,
    required this.onConnect,
    required this.onDisconnect,
    required this.onSaveToken,
    required this.focusNode,
    required this.tokenFocusNode,
    required this.saveFocusNode,
    required this.disconnectFocusNode,
    required this.isLoading,
    this.allowManualToken = true,
    this.username,
    this.error,
  });

  final TrackingProvider provider;
  final Color color;
  final String description;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final Future<void> Function(String) onSaveToken;
  final FocusNode focusNode;
  final FocusNode tokenFocusNode;
  final FocusNode saveFocusNode;
  final FocusNode disconnectFocusNode;
  final bool isLoading;
  final bool allowManualToken;
  final String? username;
  final String? error;

  @override
  State<_TrackingPanel> createState() => _TrackingPanelState();
}

class _TrackingPanelState extends State<_TrackingPanel> {
  final _tokenController = TextEditingController();
  String? _inputError;
  bool _saving = false;

  Future<void> _saveToken([String? submitted]) async {
    final token = (submitted ?? _tokenController.text).trim();
    if (token.isEmpty) {
      setState(() => _inputError = 'Enter a token before saving.');
      return;
    }
    setState(() {
      _inputError = null;
      _saving = true;
    });
    try {
      await widget.onSaveToken(token);
      if (mounted && widget.error == null) _tokenController.clear();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = widget.username != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsPanelSummary(
          title: widget.provider.displayName,
          subtitle: connected
              ? 'Connected as ${widget.username}.'
              : widget.description,
          icon: Icons.playlist_add_check_rounded,
          iconColor: widget.color,
          status: _StatusPill(
            connected: connected,
            label: connected ? 'CONNECTED' : 'NOT CONNECTED',
          ),
          error: connected || !widget.allowManualToken ? widget.error : null,
        ),
        _SettingsPanelActionRow(
          label: connected ? 'Add profile' : 'Connect by QR',
          subtitle: connected
              ? 'Authorize another ${widget.provider.displayName} profile.'
              : 'Open the secure account-pairing flow on another device.',
          icon: connected
              ? Icons.person_add_alt_1_rounded
              : Icons.qr_code_rounded,
          focusNode: widget.focusNode,
          showDivider: true,
          showChevron: true,
          onPressed: widget.onConnect,
        ),
        if (connected)
          _SettingsPanelActionRow(
            label: 'Disconnect',
            subtitle:
                'Remove this ${widget.provider.displayName} connection from TetoTV.',
            icon: Icons.link_off_rounded,
            focusNode: widget.disconnectFocusNode,
            destructive: true,
            onPressed: widget.onDisconnect,
          ),
        if (!connected && widget.allowManualToken)
          _SettingsTokenEditor(
            title: 'Manual API token',
            labelText: 'Personal Access Token',
            keyboardTitle: 'Enter ${widget.provider.displayName} token',
            controller: _tokenController,
            tokenFocusNode: widget.tokenFocusNode,
            saveFocusNode: widget.saveFocusNode,
            isLoading: _saving || widget.isLoading,
            onSave: _saveToken,
            onSubmitted: _saveToken,
            error: _inputError ?? widget.error,
          ),
      ],
    );
  }
}

class _SimklPanel extends StatelessWidget {
  const _SimklPanel({
    required this.state,
    required this.focusNode,
    required this.onConnect,
    required this.onDisconnect,
  });

  final SimklAccountState state;
  final FocusNode focusNode;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final connected = state.isConnected;
    final hasCredentials = state.hasSavedCredentials;
    final reconnect = hasCredentials && !connected;
    final statusLabel = state.isLoading
        ? 'CHECKING'
        : connected
        ? 'CONNECTED'
        : hasCredentials
        ? 'RECONNECT'
        : state.isAvailable
        ? 'READY'
        : 'UNAVAILABLE';
    final description = connected
        ? context.tr(
            'Connected as {name}. Lists and episode progress sync automatically.',
            {'name': state.username ?? ''},
          )
        : hasCredentials
        ? state.error ?? 'Reconnect SIMKL to verify this saved account.'
        : state.isAvailable
        ? 'Link SIMKL securely through its official sign-in page.'
        : state.error ??
              'SIMKL sign-in must be enabled on the TetoTV companion first.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: _settingsBorderColor(context, .10), height: 1),
        _SettingsPanelSummary(
          title: 'SIMKL',
          subtitle: description,
          icon: Icons.playlist_add_check_circle_rounded,
          iconColor: const Color(0xFF32C8FF),
          status: _StatusPill(connected: connected, label: statusLabel),
          error: hasCredentials && !connected ? state.error : null,
        ),
        _SettingsPanelActionRow(
          key: const ValueKey('accounts-simkl-action'),
          label: connected
              ? 'Disconnect'
              : reconnect
              ? 'Reconnect SIMKL'
              : 'Connect SIMKL',
          subtitle: connected
              ? 'Remove the saved SIMKL connection from TetoTV.'
              : reconnect
              ? 'Replace the saved connection through SIMKL’s secure sign-in.'
              : 'Open the secure SIMKL authorization flow.',
          icon: connected ? Icons.link_off_rounded : Icons.open_in_new_rounded,
          focusNode: focusNode,
          showChevron: !connected,
          destructive: connected,
          onPressed: connected ? onDisconnect : onConnect,
        ),
      ],
    );
  }
}

class _StreamingPrivacyPanel extends StatelessWidget {
  const _StreamingPrivacyPanel({required this.preferences});

  final SettingsPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final tvScale = _usesTvSettingsScale(context);
    return Container(
      constraints: BoxConstraints(minHeight: tvScale ? 48 : 64),
      padding: EdgeInsets.symmetric(
        horizontal: tvScale ? 10 : 13,
        vertical: tvScale ? 5 : 11,
      ),
      color: context.appPalette.surface,
      child: Row(
        children: [
          Icon(
            Icons.verified_user_rounded,
            size: tvScale ? 22 : 22,
            color: _settingsPrimaryText(context),
          ),
          SizedBox(width: tvScale ? 8 : 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedText(
                  preferences.directTorrentStreamingEnabled
                      ? 'Direct peer streaming enabled'
                      : 'Protected streaming paths',
                  style: TextStyle(
                    color: _settingsPrimaryText(context),
                    fontSize: tvScale ? 16 : 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: tvScale ? 2 : 3),
                LocalizedText(
                  preferences.directTorrentStreamingEnabled
                      ? 'Torrent releases can play without a debrid account. '
                            'Public peers can see your IP address; temporary '
                            'episode data is removed when playback closes.'
                      : 'Torrents are only played through the debrid service '
                            'you connect. Installed web addons run without '
                            'access to account tokens or device files.',
                  maxLines: tvScale ? 3 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: tvScale ? 12 : 11,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: tvScale ? 7 : 12),
          Icon(
            preferences.directTorrentStreamingEnabled
                ? Icons.public_rounded
                : Icons.lock_rounded,
            size: tvScale ? 22 : 22,
            color: context.appPalette.accentBright,
          ),
        ],
      ),
    );
  }
}

class _ResponsiveTokenRow extends StatelessWidget {
  const _ResponsiveTokenRow({
    required this.title,
    required this.input,
    required this.action,
  });

  final String title;
  final Widget input;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fieldAndAction = constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  input,
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerRight, child: action),
                ],
              )
            : Row(
                children: [
                  Expanded(child: input),
                  const SizedBox(width: 12),
                  action,
                ],
              );
        if (constraints.maxWidth < 1100) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LocalizedText(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              fieldAndAction,
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: 210,
              child: LocalizedText(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(child: fieldAndAction),
          ],
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = _SettingsCardScope.isInset(context);
    final desktop = DesktopInteractionScope.enabledOf(context);
    return Container(
      padding: EdgeInsets.all(
        desktop
            ? (inset ? 0 : 16)
            : inset
            ? (_usesTvSettingsScale(context) ? 6 : 12)
            : (_usesTvSettingsScale(context) ? 8 : 14),
      ),
      decoration: desktop
          ? (inset
                ? null
                : BoxDecoration(
                    color: context.appPalette.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: context.appPalette.mutedText.withValues(
                        alpha: .14,
                      ),
                    ),
                  ))
          : TetoBoxStyle.decoration(
              context.appPalette,
              color: inset
                  ? context.appPalette.surfaceRaised
                  : context.appPalette.surface,
            ),
      child: child,
    );
  }
}

class _StorageResetPanel extends StatefulWidget {
  const _StorageResetPanel({
    required this.forceSingleColumn,
    required this.clearCacheFocusNode,
    required this.resetAppFocusNode,
  });

  final bool forceSingleColumn;
  final FocusNode clearCacheFocusNode;
  final FocusNode resetAppFocusNode;

  @override
  State<_StorageResetPanel> createState() => _StorageResetPanelState();
}

class _StorageResetPanelState extends State<_StorageResetPanel> {
  bool _clearingCache = false;
  bool _resetting = false;

  Future<void> _clearCache() async {
    if (_clearingCache || _resetting) return;
    setState(() => _clearingCache = true);
    try {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      final bytes = await AndroidTvBridge.instance.clearAppCache();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: LocalizedText(
            bytes > 0
                ? 'Cleared ${_formatStorageBytes(bytes)} of temporary files.'
                : 'TetoTV cache is already clear.',
          ),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.message ?? 'This device could not clear the TetoTV cache.',
          ),
        ),
      );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedText(
            'This device does not support TetoTV cache cleanup.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  Future<void> _confirmReset() async {
    if (_clearingCache || _resetting) return;
    final firstConfirmed = await showTetoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const _ResetWarningDialog(),
    );
    if (firstConfirmed != true || !mounted) return;
    final finalConfirmed = await showTetoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ResetFinalDialog(),
    );
    if (finalConfirmed != true || !mounted) return;
    setState(() => _resetting = true);
    try {
      await AndroidTvBridge.instance.resetApplicationData();
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _resetting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'This device could not reset TetoTV.'),
        ),
      );
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _resetting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedText(
            'This device does not support resetting TetoTV.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          widget.forceSingleColumn || !_usesTvSettingsScale(context);
      final enabled = !_clearingCache && !_resetting;
      final clear = _SettingsPanelActionRow(
        key: const ValueKey('storage-clear-cache'),
        focusNode: widget.clearCacheFocusNode,
        icon: Icons.cleaning_services_rounded,
        label: _clearingCache ? 'Clearing cache…' : 'Clear cache',
        subtitle:
            'Remove temporary images, playback cache, and update leftovers. Accounts and settings stay saved.',
        showDivider: compact,
        onPressed: enabled ? _clearCache : null,
      );
      final reset = _SettingsPanelActionRow(
        key: const ValueKey('storage-reset-app'),
        focusNode: widget.resetAppFocusNode,
        icon: Icons.delete_forever_rounded,
        label: _resetting ? 'Resetting TetoTV…' : 'Reset TetoTV',
        subtitle:
            'Erase accounts, preferences, sources, and history, then return to first-time setup.',
        destructive: true,
        onPressed: enabled ? _confirmReset : null,
      );
      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [clear, reset],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: clear),
          const SizedBox(width: 8),
          Expanded(child: reset),
        ],
      );
    },
  );
}

class _ResetWarningDialog extends StatelessWidget {
  const _ResetWarningDialog();

  @override
  Widget build(BuildContext context) => TetoConfirmationDialog(
    key: const ValueKey('reset-warning-dialog'),
    icon: Icons.warning_amber_rounded,
    title: 'Reset all TetoTV data?',
    message: PlatformCapabilities.windows
        ? 'This erases linked accounts, encrypted credentials, preferences, sources, history, and downloads in TetoTV private app storage. Files in custom download folders are kept, but their library entries are reset. It cannot be undone.'
        : 'This erases linked accounts, encrypted credentials, preferences, Marketplace sources, and local watch history. It cannot be undone.',
    cancelKey: const ValueKey('reset-warning-cancel'),
    confirmKey: const ValueKey('reset-warning-continue'),
    cancelLabel: 'Keep my data',
    confirmLabel: 'Continue',
    confirmIcon: Icons.warning_rounded,
  );
}

class _ResetFinalDialog extends StatelessWidget {
  const _ResetFinalDialog();

  @override
  Widget build(BuildContext context) => const TetoConfirmationDialog(
    key: ValueKey('reset-final-dialog'),
    icon: Icons.delete_forever_rounded,
    title: 'Final confirmation',
    message:
        'TetoTV will close immediately. When you reopen it, first-time setup begins with no saved data.',
    cancelKey: ValueKey('reset-final-cancel'),
    confirmKey: ValueKey('reset-final-confirm'),
    cancelLabel: 'Cancel reset',
    confirmLabel: 'Erase everything',
    confirmIcon: Icons.delete_forever_rounded,
  );
}

bool _usesDefaultSettingsPalette(BuildContext context) =>
    context.appPalette == AppThemePalette.defaults;

bool _usesTvSettingsScale(BuildContext context) {
  if (PlatformCapabilities.windows) return false;
  final size = MediaQuery.sizeOf(context);
  return size.width >= 900 && size.width > size.height;
}

String _settingsDisplayLabel(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed != trimmed.toUpperCase()) return trimmed;
  const preserved = <String, String>{
    'api': 'API',
    'app': 'App',
    'discord': 'Discord',
    'mpv': 'MPV',
    'plex': 'Plex',
    'qr': 'QR',
    'tv': 'TV',
  };
  return trimmed
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .map((word) {
        final special = preserved[word];
        if (special != null) return special;
        return '${word[0].toUpperCase()}${word.substring(1)}';
      })
      .join(' ');
}

IconData _settingsIconForLabel(String value) {
  final label = value.toLowerCase();
  if (label.contains('caption') || label.contains('subtitle')) {
    return Icons.closed_caption_outlined;
  }
  if (label.contains('text color') || label.contains('theme')) {
    return Icons.palette_outlined;
  }
  if (label.contains('background')) return Icons.format_color_fill_rounded;
  if (label.contains('text size') || label.contains('scale')) {
    return Icons.format_size_rounded;
  }
  if (label.contains('audio')) return Icons.audiotrack_rounded;
  if (label.contains('external')) return Icons.open_in_new_rounded;
  if (label.contains('player')) return Icons.play_circle_outline_rounded;
  if (label.contains('rewind')) return Icons.replay_rounded;
  if (label.contains('forward')) return Icons.forward_rounded;
  if (label.contains('skip') || label.contains('intro')) {
    return Icons.skip_next_rounded;
  }
  if (label.contains('episode') || label.contains('filler')) {
    return Icons.info_outline_rounded;
  }
  if (label.contains('debrid') || label.contains('cloud')) {
    return Icons.cloud_outlined;
  }
  if (label.contains('torrent')) return Icons.download_for_offline_outlined;
  if (label.contains('source') || label.contains('quality')) {
    return Icons.tune_rounded;
  }
  if (label.contains('language')) return Icons.language_rounded;
  if (label.contains('tracking') || label.contains('provider')) {
    return Icons.sync_rounded;
  }
  if (label.contains('notification')) return Icons.notifications_outlined;
  if (label.contains('profile')) return Icons.person_outline_rounded;
  if (label.contains('download')) return Icons.download_rounded;
  if (label.contains('privacy') || label.contains('secure')) {
    return Icons.shield_outlined;
  }
  if (label.contains('navigation') || label.contains('menu')) {
    return Icons.menu_rounded;
  }
  if (label.contains('home') || label.contains('landing')) {
    return Icons.home_outlined;
  }
  if (label.contains('card') || label.contains('thumbnail')) {
    return Icons.view_module_outlined;
  }
  if (label.contains('keyboard') || label.contains('input')) {
    return Icons.keyboard_outlined;
  }
  if (label.contains('sound')) return Icons.volume_up_outlined;
  if (label.contains('update')) return Icons.system_update_alt_rounded;
  if (label.contains('storage') || label.contains('cache')) {
    return Icons.storage_rounded;
  }
  if (label.contains('legal') || label.contains('license')) {
    return Icons.description_outlined;
  }
  return Icons.tune_rounded;
}

Color _settingsPrimaryText(BuildContext context) =>
    _usesDefaultSettingsPalette(context)
    ? Colors.white
    : context.appPalette.primaryText;

Color _settingsDisabledActionSurface(BuildContext context) =>
    _usesDefaultSettingsPalette(context)
    ? const Color(0xFF3A2228)
    : context.appPalette.selectableSurface;

Color _settingsDisabledText(BuildContext context) =>
    _usesDefaultSettingsPalette(context)
    ? Colors.white54
    : context.appPalette.mutedText;

Color _settingsBorderColor(BuildContext context, double opacity) =>
    (_usesDefaultSettingsPalette(context)
            ? Colors.white
            : context.appPalette.primaryText)
        .withValues(alpha: opacity);

String _formatStorageBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kib = bytes / 1024;
  if (kib < 1024) return '${kib.toStringAsFixed(1)} KB';
  final mib = kib / 1024;
  if (mib < 1024) return '${mib.toStringAsFixed(1)} MB';
  return '${(mib / 1024).toStringAsFixed(1)} GB';
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.connected, required this.label});

  final bool connected;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = connected
        ? const Color(0xFF67D49B)
        : context.appPalette.mutedText;
    final tvScale = _usesTvSettingsScale(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tvScale ? 8 : 10,
        vertical: tvScale ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: LocalizedText(
        label,
        style: TextStyle(
          color: color,
          fontSize: tvScale ? 10 : 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

void _returnToPreviousOrHome(BuildContext context) {
  if (Navigator.of(context).canPop()) {
    context.pop();
    return;
  }
  context.go('/');
}

class _TvTextButton extends StatelessWidget {
  const _TvTextButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final tvScale = _usesTvSettingsScale(context);
    return TvFocusable(
      onPressed: onPressed ?? () {},
      focusNode: focusNode,
      borderRadius: BorderRadius.circular(8),
      focusScale: 1.015,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        constraints: BoxConstraints(minHeight: tvScale ? 36 : 44),
        decoration: BoxDecoration(
          color: enabled
              ? context.appPalette.surfaceRaised
              : _settingsDisabledActionSurface(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled
                ? _settingsBorderColor(context, .2)
                : _settingsBorderColor(context, .08),
          ),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: tvScale ? 9 : 12,
          vertical: tvScale ? 6 : 9,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: enabled
                  ? context.appPalette.accentBright
                  : _settingsDisabledText(context),
              size: tvScale ? 17 : 18,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: LocalizedText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: enabled
                      ? _settingsPrimaryText(context)
                      : _settingsDisabledText(context),
                  fontSize: tvScale ? 12 : 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
