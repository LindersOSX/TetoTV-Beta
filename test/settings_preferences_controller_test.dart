import 'dart:async';

import 'package:anime_tv/core/config/feature_availability.dart';
import 'package:anime_tv/core/preferences/playback_audio_preference.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/setup_progress_controller.dart';
import 'package:anime_tv/features/streaming/domain/stream_ranking_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'caption outlines and 12-point size persist and reset together',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final first = SettingsPreferencesController(storage);
      addTearDown(first.dispose);
      await first.load();
      expect(first.state.captionOutlineColor, 0xFF000000);
      expect(first.state.captionOutlineWidth, 2.5);
      await first.setCaptionTextSize(12);
      await first.setCaptionOutlineColor(0xFF2979FF);
      await first.setCaptionOutlineWidth(4.5);
      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.captionTextSize, 12);
      expect(restored.state.captionOutlineColor, 0xFF2979FF);
      expect(restored.state.captionOutlineWidth, 4.5);
      await restored.setCaptionOutlineWidth(0);
      await restored.load();
      expect(restored.state.captionOutlineWidth, 0);
      await restored.resetAppearance();
      await first.load();
      expect(first.state.captionTextSize, 34);
      expect(first.state.captionOutlineColor, 0xFF000000);
      expect(first.state.captionOutlineWidth, 2.5);
    },
  );
  test(
    'Downloads defaults to Local and a held-tab choice survives restart',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        playerMedia3SurfaceMigration277Key: 'true',
      });
      const storage = FlutterSecureStorage();
      final first = SettingsPreferencesController(storage);
      addTearDown(first.dispose);
      await first.load();
      expect(first.state.defaultDownloadsView, DownloadsView.local);
      await first.setDefaultDownloadsView(DownloadsView.debrid);
      await first.setBlurEffectsEnabled(false);
      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.defaultDownloadsView, DownloadsView.debrid);
      await restored.setDefaultDownloadsView(DownloadsView.local);
      await first.load();
      expect(first.state.defaultDownloadsView, DownloadsView.local);
    },
  );

  test('unknown saved Downloads view safely falls back to Local', () async {
    FlutterSecureStorage.setMockInitialValues({
      'downloads_default_view': 'unknown',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.state.defaultDownloadsView, DownloadsView.local);
  });
  test(
    'blur is enabled by default and an explicit opt-out survives loading',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        playerMedia3SurfaceMigration277Key: 'true',
      });
      const storage = FlutterSecureStorage();
      final first = SettingsPreferencesController(storage);
      expect(first.state.blurEffectsEnabled, isTrue);
      await first.load();
      expect(first.state.blurEffectsEnabled, isTrue);
      await first.setBlurEffectsEnabled(false);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.blurEffectsEnabled, isFalse);
      await restored.resetAppearanceAndNavigation();
      expect(restored.state.blurEffectsEnabled, isTrue);
      expect(await storage.read(key: 'appearance_blur_effects'), isNull);
      first.dispose();
      restored.dispose();
    },
  );

  test(
    'reduce motion persists and appearance reset restores its default',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        playerMedia3SurfaceMigration277Key: 'true',
      });
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      expect(controller.state.reduceMotion, isFalse);
      await controller.setReduceMotion(true);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.reduceMotion, isTrue);
      await restored.resetAppearanceAndNavigation();
      expect(restored.state.reduceMotion, isFalse);
      expect(await storage.read(key: 'appearance_reduce_motion'), isNull);
      controller.dispose();
      restored.dispose();
    },
  );

  test('stream source and keyboard preferences persist', () async {
    FlutterSecureStorage.setMockInitialValues({
      playerMedia3SurfaceMigration277Key: 'true',
    });
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setDebridStreamsEnabled(false);
    await controller.setWebStreamsEnabled(false);
    await controller.setUseBuiltInKeyboard(false);
    await controller.setAutoSkipIntros(true);
    await controller.setAutoSkipOutros(true);
    await controller.setShowFillerIndicators(false);
    await controller.setHomeLayout(HomeLayout.compact);
    await controller.setShowTitleStyle(ShowTitleStyle.text);
    await controller.setShowHome(false);
    await controller.setShowMyList(false);
    await controller.setShowDiscover(false);
    await controller.setShowCalendar(false);
    await controller.setShowWatchTogether(false);
    await controller.setMangaReaderEnabled(false);
    await controller.setOfflineDownloadsEnabled(false);
    await controller.setShowHero(false);
    await controller.setShowPosterMetadata(false);
    await controller.setShowCardSubtitles(false);
    await controller.setTrackerUpdateThreshold(TrackerUpdateThreshold.halfway);
    await controller.setInterfaceMode(InterfaceMode.television);
    await controller.setInterfaceScale(.8);
    await controller.setNavigationSounds(false);
    await controller.setClickSounds(false);
    await controller.setPreferredPlayer(PreferredPlayer.mpv);
    await controller.setPreferredAudio(PlaybackAudioPreference.sub);
    await controller.setDebridStreamSort(DebridStreamSort.largestSize);
    await controller.setStreamSourcePriority(StreamSourcePriority.webFirst);
    await controller.setWebStreamQuality(WebStreamQualityPreference.p720);
    await controller.setAutoPickSourceEnabled(true);
    await controller.setAutoPickSourcePriority(const [
      AutoPickSourcePriority.web,
      AutoPickSourcePriority.debrid,
    ]);
    await controller.setAutoPickQualityPriority(const [
      AutoPickQuality.p480,
      AutoPickQuality.p720,
      AutoPickQuality.p1080,
      AutoPickQuality.p2160,
    ]);
    await controller.setAutoPickAudio(AutoPickAudio.subOnly);
    await controller.setDefaultLandingPage(LandingPage.myList);
    await controller.setAnonymousCrashReportingEnabled(true);
    await controller.setAnonymousUsageCountEnabled(false);
    await controller.setSubEpisodeNotificationsEnabled(true);
    await controller.setDubEpisodeNotificationsEnabled(true);
    await controller.setNavigationChromeSize(NavigationChromeSize.large);
    await controller.setTopNavigationOrder(const [
      TopNavigationDestination.watchTogether,
      TopNavigationDestination.settings,
      TopNavigationDestination.calendar,
      TopNavigationDestination.discover,
      TopNavigationDestination.myList,
      TopNavigationDestination.home,
      TopNavigationDestination.search,
    ]);

    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.debridStreamsEnabled, isFalse);
    expect(restored.state.webStreamsEnabled, isFalse);
    expect(restored.state.useBuiltInKeyboard, isFalse);
    expect(restored.state.autoSkipIntros, isTrue);
    expect(restored.state.autoSkipOutros, isTrue);
    expect(restored.state.showFillerIndicators, isFalse);
    expect(restored.state.homeLayout, HomeLayout.compact);
    expect(restored.state.showTitleStyle, ShowTitleStyle.text);
    expect(restored.state.showHome, isFalse);
    expect(restored.state.showSettings, isTrue);
    expect(restored.state.showMyList, isFalse);
    expect(restored.state.showDiscover, isFalse);
    expect(restored.state.showCalendar, isFalse);
    expect(restored.state.showWatchTogether, isFalse);
    expect(restored.state.mangaReaderEnabled, isFalse);
    expect(restored.state.offlineDownloadsEnabled, isFalse);
    expect(
      restored.state.isTopNavigationDestinationVisible(
        TopNavigationDestination.downloads,
      ),
      isFalse,
    );
    expect(restored.state.showHero, isFalse);
    expect(restored.state.showPosterMetadata, isFalse);
    expect(restored.state.showCardSubtitles, isFalse);
    expect(
      restored.state.trackerUpdateThreshold,
      TrackerUpdateThreshold.halfway,
    );
    expect(restored.state.interfaceMode, InterfaceMode.television);
    expect(restored.state.interfaceScale, .8);
    expect(restored.state.navigationSounds, isFalse);
    expect(restored.state.clickSounds, isFalse);
    expect(restored.state.preferredPlayer, PreferredPlayer.mpv);
    expect(restored.state.preferredAudio, PlaybackAudioPreference.sub);
    expect(restored.state.debridStreamSort, DebridStreamSort.largestSize);
    expect(restored.state.streamSourcePriority, StreamSourcePriority.webFirst);
    expect(restored.state.webStreamQuality, WebStreamQualityPreference.p720);
    expect(restored.state.autoPickSourceEnabled, isTrue);
    expect(restored.state.autoPickSourcePriority, const [
      AutoPickSourcePriority.web,
      AutoPickSourcePriority.debrid,
      AutoPickSourcePriority.yourMedia,
    ]);
    expect(restored.state.autoPickQualityPriority, const [
      AutoPickQuality.p480,
      AutoPickQuality.p720,
      AutoPickQuality.p1080,
      AutoPickQuality.p2160,
    ]);
    expect(restored.state.autoPickSourceType, AutoPickSourceType.webOnly);
    expect(restored.state.autoPickQuality, AutoPickQuality.p480);
    expect(restored.state.autoPickAudio, AutoPickAudio.subOnly);
    expect(restored.state.defaultLandingPage, LandingPage.myList);
    expect(restored.state.anonymousCrashReportingEnabled, isTrue);
    expect(restored.state.anonymousUsageCountEnabled, isFalse);
    expect(restored.state.subEpisodeNotificationsEnabled, isTrue);
    expect(restored.state.dubEpisodeNotificationsEnabled, isTrue);
    expect(restored.state.navigationChromeSize, NavigationChromeSize.large);
    expect(restored.state.topNavigationOrder, [
      TopNavigationDestination.watchTogether,
      TopNavigationDestination.manga,
      TopNavigationDestination.downloads,
      TopNavigationDestination.settings,
      TopNavigationDestination.calendar,
      TopNavigationDestination.discover,
      TopNavigationDestination.myList,
      TopNavigationDestination.home,
      TopNavigationDestination.search,
    ]);
    expect(restored.state.loaded, isTrue);
  });

  test('retired Classic Layout preference migrates to Automatic', () async {
    final values = <String, String>{
      'appearance_interface_mode': InterfaceMode.phone.name,
    };
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async => values[key],
      writeValue: (key, value) async => values[key] = value,
    );

    await controller.load();

    expect(controller.state.interfaceMode, InterfaceMode.automatic);
    expect(values['appearance_interface_mode'], InterfaceMode.automatic.name);
  });

  test(
    'Watch Party defaults on for a fresh install and preserves an explicit opt-out',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final fresh = SettingsPreferencesController(storage);

      await fresh.load();
      expect(fresh.state.showWatchTogether, isTrue);

      await fresh.setShowWatchTogether(false);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.showWatchTogether, isFalse);
    },
  );

  test(
    'Manga preference defaults on and preserves an explicit opt-out',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final fresh = SettingsPreferencesController(storage);

      await fresh.load();
      expect(fresh.state.mangaReaderPreferenceEnabled, isTrue);
      expect(fresh.state.mangaReaderEnabled, FeatureAvailability.manga);
      expect(
        fresh.state.isTopNavigationDestinationVisible(
          TopNavigationDestination.manga,
        ),
        FeatureAvailability.manga,
      );

      await fresh.setMangaReaderEnabled(false);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.mangaReaderEnabled, isFalse);
      expect(
        restored.state.mangaReaderPreferenceEnabled,
        !FeatureAvailability.manga,
      );
      expect(
        restored.state.isTopNavigationDestinationVisible(
          TopNavigationDestination.manga,
        ),
        isFalse,
      );
    },
  );

  test(
    'fresh installs enable and persist anonymous crash reporting by default',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );
      await controller.load();

      expect(controller.state.debridStreamsEnabled, isTrue);
      expect(controller.state.directTorrentStreamingEnabled, isFalse);
      expect(controller.state.webStreamsPreferenceEnabled, isTrue);
      expect(
        controller.state.webStreamsEnabled,
        FeatureAvailability.webStreams,
      );
      expect(controller.state.useBuiltInKeyboard, isTrue);
      expect(controller.state.autoSkipIntros, isFalse);
      expect(controller.state.autoSkipOutros, isFalse);
      expect(controller.state.showFillerIndicators, isTrue);
      expect(controller.state.homeLayout, HomeLayout.cinematic);
      expect(controller.state.showTitleStyle, ShowTitleStyle.englishLogo);
      expect(controller.state.interfaceMode, InterfaceMode.automatic);
      expect(controller.state.navigationSounds, isTrue);
      expect(controller.state.clickSounds, isTrue);
      expect(controller.state.defaultLandingPage, LandingPage.home);
      expect(controller.state.showHome, isTrue);
      expect(controller.state.showSettings, isTrue);
      expect(
        controller.state.navigationChromeSize,
        NavigationChromeSize.medium,
      );
      expect(
        controller.state.settingsEntryPlacement,
        SettingsEntryPlacement.topNavigation,
      );
      expect(controller.state.topNavigationOrder, const [
        TopNavigationDestination.home,
        TopNavigationDestination.search,
        TopNavigationDestination.myList,
        TopNavigationDestination.discover,
        TopNavigationDestination.calendar,
        TopNavigationDestination.watchTogether,
        TopNavigationDestination.manga,
        TopNavigationDestination.downloads,
        TopNavigationDestination.settings,
      ]);
      expect(controller.state.showMyList, isTrue);
      expect(controller.state.showDiscover, isTrue);
      expect(controller.state.showCalendar, isTrue);
      expect(controller.state.showWatchTogether, isTrue);
      expect(controller.state.mangaReaderEnabled, isTrue);
      expect(controller.state.showDownloads, isTrue);
      expect(controller.state.offlineDownloadsEnabled, isTrue);
      expect(controller.state.anonymousCrashReportingEnabled, isTrue);
      expect(
        await const FlutterSecureStorage().read(
          key: 'privacy_anonymous_crash_reporting',
        ),
        'true',
      );
      expect(controller.state.anonymousUsageCountEnabled, isTrue);
      expect(controller.state.subEpisodeNotificationsEnabled, isFalse);
      expect(controller.state.dubEpisodeNotificationsEnabled, isFalse);
      expect(controller.state.externalPlayerEnabled, isFalse);
      expect(controller.state.preferredAudio, PlaybackAudioPreference.dub);
      expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      expect(controller.state.media3SurfaceViewEnabled, isTrue);
      expect(controller.state.debridStreamSort, DebridStreamSort.bestQuality);
      expect(
        controller.state.streamSourcePriority,
        StreamSourcePriority.debridFirst,
      );
      expect(
        controller.state.webStreamQuality,
        WebStreamQualityPreference.bestAvailable,
      );
      expect(controller.state.autoPickSourceEnabled, isFalse);
      expect(
        controller.state.autoPickSourcePriority,
        defaultAutoPickSourcePriority,
      );
      expect(
        controller.state.autoPickQualityPriority,
        defaultAutoPickQualityPriority,
      );
      expect(controller.state.autoPickSourceType, AutoPickSourceType.any);
      expect(controller.state.autoPickQuality, AutoPickQuality.any);
      expect(controller.state.autoPickAudio, AutoPickAudio.any);
      expect(controller.state.loaded, isTrue);
      expect(
        controller.state.trackerUpdateThreshold,
        TrackerUpdateThreshold.threeQuarters,
      );
    },
  );

  test('preferred captions default to Automatic with clear labels', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(
      controller.state.preferredCaptionMode,
      PreferredCaptionMode.automatic,
    );
    expect(controller.state.preferredCaptionLanguage, 'eng');
    expect(PreferredCaptionMode.automatic.displayName, 'Automatic');
    expect(PreferredCaptionMode.enabled.displayName, 'On');
    expect(PreferredCaptionMode.disabled.displayName, 'Off');
    for (final mode in PreferredCaptionMode.values) {
      expect(mode.description, isNotEmpty);
    }
  });

  test(
    'private caption preparation respects series intent and global defaults',
    () {
      expect(
        preferredCaptionLanguageForPreparation(
          seriesLanguage: 'jpn',
          seriesPreferenceSet: true,
          globalMode: PreferredCaptionMode.enabled,
          globalLanguage: 'spa',
        ),
        'jpn',
      );
      expect(
        preferredCaptionLanguageForPreparation(
          seriesLanguage: 'eng',
          seriesPreferenceSet: false,
          globalMode: PreferredCaptionMode.enabled,
          globalLanguage: 'spa',
        ),
        'spa',
      );
      expect(
        preferredCaptionLanguageForPreparation(
          seriesLanguage: 'eng',
          seriesPreferenceSet: false,
          globalMode: PreferredCaptionMode.automatic,
          globalLanguage: 'spa',
        ),
        'spa',
        reason: 'Automatic preparation must request the preferred language',
      );
      expect(
        preferredCaptionLanguageForPreparation(
          seriesLanguage: 'eng',
          seriesPreferenceSet: false,
          globalMode: PreferredCaptionMode.disabled,
          globalLanguage: 'spa',
        ),
        'eng',
      );
    },
  );

  test('preferred caption mode persists explicit on and off choices', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setPreferredCaptionMode(PreferredCaptionMode.enabled);
    final enabled = SettingsPreferencesController(storage);
    await enabled.load();
    expect(enabled.state.preferredCaptionMode, PreferredCaptionMode.enabled);

    await enabled.setPreferredCaptionMode(PreferredCaptionMode.disabled);
    final disabled = SettingsPreferencesController(storage);
    await disabled.load();
    expect(disabled.state.preferredCaptionMode, PreferredCaptionMode.disabled);
  });

  test(
    'preferred subtitle language persists without changing CC mode',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.setPreferredCaptionMode(PreferredCaptionMode.automatic);
      await controller.setPreferredCaptionLanguage('es-MX');

      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.automatic,
      );
      expect(controller.state.preferredCaptionLanguage, 'spa');
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(
        restored.state.preferredCaptionMode,
        PreferredCaptionMode.automatic,
      );
      expect(restored.state.preferredCaptionLanguage, 'spa');
    },
  );

  test('preferred audio language persists without changing Dub/Sub', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setPreferredAudio(PlaybackAudioPreference.sub);
    await controller.setPreferredAudioLanguage('es-MX');

    expect(controller.state.preferredAudio, PlaybackAudioPreference.sub);
    expect(controller.state.preferredAudioLanguage, 'spa');
    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.preferredAudio, PlaybackAudioPreference.sub);
    expect(restored.state.preferredAudioLanguage, 'spa');

    await restored.setPreferredAudioLanguage('follow-dub-sub');
    expect(restored.state.preferredAudioLanguage, 'auto');
  });

  test(
    'manual caption selection atomically persists mode and safe language',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.setPreferredCaptionSelection(
        mode: PreferredCaptionMode.enabled,
        language: ' JA ',
      );

      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.enabled,
      );
      expect(controller.state.preferredCaptionLanguage, 'ja');
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.preferredCaptionMode, PreferredCaptionMode.enabled);
      expect(restored.state.preferredCaptionLanguage, 'ja');
    },
  );

  test(
    'preferred caption language normalizes storage and unsafe values',
    () async {
      for (final testCase in const [
        (' PT ', 'pt'),
        ('FRA', 'fra'),
        ('en-US', 'eng'),
        ('english', 'eng'),
        ('e1', 'eng'),
        ('', 'eng'),
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          'player_preferred_caption_language': testCase.$1,
        });
        final controller = SettingsPreferencesController(
          const FlutterSecureStorage(),
        );

        await controller.load();

        expect(
          controller.state.preferredCaptionLanguage,
          testCase.$2,
          reason: 'stored ${testCase.$1}',
        );
      }

      FlutterSecureStorage.setMockInitialValues({});
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );
      await controller.setPreferredCaptionSelection(
        mode: PreferredCaptionMode.disabled,
        language: '../eng',
      );
      expect(controller.state.preferredCaptionLanguage, 'eng');
      expect(
        const SettingsPreferences()
            .copyWith(preferredCaptionLanguage: ' DE ')
            .preferredCaptionLanguage,
        'de',
      );
    },
  );

  test('invalid preferred caption storage falls back to Automatic', () async {
    FlutterSecureStorage.setMockInitialValues({
      'player_preferred_captions': 'not-a-caption-mode',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(
      controller.state.preferredCaptionMode,
      PreferredCaptionMode.automatic,
    );
  });

  test('Direct torrent is opt-in and persists explicit changes', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final fresh = SettingsPreferencesController(storage);

    await fresh.load();
    expect(fresh.state.directTorrentStreamingEnabled, isFalse);

    await fresh.setDirectTorrentStreamingEnabled(true);
    final enabled = SettingsPreferencesController(storage);
    await enabled.load();
    expect(enabled.state.directTorrentStreamingEnabled, isTrue);

    await enabled.setDirectTorrentStreamingEnabled(false);
    final disabledAgain = SettingsPreferencesController(storage);
    await disabledAgain.load();
    expect(disabledAgain.state.directTorrentStreamingEnabled, isFalse);
  });

  test(
    'offline downloads default on and master disable preserves navigation choice',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.load();
      expect(controller.state.offlineDownloadsEnabled, isTrue);
      expect(controller.state.showDownloads, isTrue);
      expect(
        controller.state.isTopNavigationDestinationVisible(
          TopNavigationDestination.downloads,
        ),
        isTrue,
      );

      await controller.setOfflineDownloadsEnabled(false);
      expect(controller.state.showDownloads, isTrue);
      expect(
        controller.state.isTopNavigationDestinationVisible(
          TopNavigationDestination.downloads,
        ),
        isFalse,
      );

      final disabled = SettingsPreferencesController(storage);
      await disabled.load();
      expect(disabled.state.offlineDownloadsEnabled, isFalse);
      expect(disabled.state.showDownloads, isTrue);

      await disabled.setOfflineDownloadsEnabled(true);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.offlineDownloadsEnabled, isTrue);
      expect(restored.state.showDownloads, isTrue);
      expect(
        restored.state.isTopNavigationDestinationVisible(
          TopNavigationDestination.downloads,
        ),
        isTrue,
      );
    },
  );

  test('External player handoff is opt-in and persists', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final fresh = SettingsPreferencesController(storage);

    await fresh.load();
    expect(fresh.state.externalPlayerEnabled, isFalse);

    await fresh.setExternalPlayerEnabled(true);
    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.externalPlayerEnabled, isTrue);
  });

  test(
    'Media3 SurfaceView is the default and an explicit MPV choice persists',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      await controller.load();

      expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      expect(controller.state.media3SurfaceViewEnabled, isTrue);
      expect(PreferredPlayer.media3.displayName, 'Media3 (Built in)');

      await controller.setPreferredPlayer(PreferredPlayer.mpv);
      expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
      final restored = SettingsPreferencesController(storage);
      await restored.load();

      expect(restored.state.preferredPlayer, PreferredPlayer.mpv);
      expect(restored.state.media3SurfaceViewEnabled, isTrue);
      expect(restored.state.externalPlayerEnabled, isFalse);
      expect(restored.state.selectedExternalPlayerPackage, isNull);

      await restored.setPreferredPlayer(PreferredPlayer.media3);
      final switchedToDefault = SettingsPreferencesController(storage);
      await switchedToDefault.load();
      expect(switchedToDefault.state.preferredPlayer, PreferredPlayer.media3);
    },
  );

  test(
    'a missing old player migration marker never resets MPV or its renderer',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'player_preferred_engine': 'mpv',
        'player_media3_surface_view_enabled': 'false',
        initialSetupCompletedStorageKey: 'true',
      });
      const storage = FlutterSecureStorage();
      final migrated = SettingsPreferencesController(storage);
      await migrated.load();
      expect(migrated.state.preferredPlayer, PreferredPlayer.mpv);
      expect(migrated.state.media3SurfaceViewEnabled, isFalse);
      expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
      expect(
        await storage.read(key: 'player_media3_surface_view_enabled'),
        'false',
      );
      expect(
        await storage.read(key: playerMedia3SurfaceMigration277Key),
        'true',
      );

      await migrated.setPreferredPlayer(PreferredPlayer.mpv);
      await migrated.setMedia3SurfaceViewEnabled(false);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.preferredPlayer, PreferredPlayer.mpv);
      expect(restored.state.media3SurfaceViewEnabled, isFalse);
    },
  );

  test(
    'disabling external handoff preserves a selected Media3 engine',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      await controller.setDefaultExternalPlayer(
        packageName: 'org.example.player',
        label: 'Example Player',
      );
      await controller.setPreferredPlayer(PreferredPlayer.media3);
      await controller.setExternalPlayerEnabled(false);

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.preferredPlayer, PreferredPlayer.media3);
      expect(restored.state.externalPlayerEnabled, isFalse);
      expect(restored.state.selectedExternalPlayerPackage, isNull);
      expect(restored.state.selectedExternalPlayerLabel, isNull);
    },
  );

  test(
    'SurfaceView default preserves explicit true and false choices',
    () async {
      for (final testCase in const [
        (null, true),
        ('true', true),
        ('false', false),
        ('invalid', true),
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          'player_preferred_engine': 'media3',
          'player_media3_surface_view_enabled': ?testCase.$1,
          playerMedia3SurfaceMigration277Key: 'true',
        });
        final controller = SettingsPreferencesController(
          const FlutterSecureStorage(),
        );
        addTearDown(controller.dispose);
        expect(controller.state.media3SurfaceViewEnabled, isTrue);
        await controller.load();
        expect(
          controller.state.media3SurfaceViewEnabled,
          testCase.$2,
          reason: 'stored value: ${testCase.$1}',
        );
        expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      }
    },
  );

  test('player preference read failures use compatibility defaults', () async {
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async {
        if (key == 'player_preferred_engine' ||
            key == 'player_media3_surface_view_enabled') {
          throw StateError('secure storage unavailable');
        }
        return null;
      },
    );
    addTearDown(controller.dispose);

    await controller.load();

    expect(controller.state.preferredPlayer, PreferredPlayer.mpv);
    expect(controller.state.media3SurfaceViewEnabled, isFalse);
  });

  test(
    'enabling SurfaceView selects Media3 and persists both choices',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.setDefaultExternalPlayer(
        packageName: 'org.example.player',
        label: 'Example player',
      );

      final save = controller.setMedia3SurfaceViewEnabled(true);
      expect(controller.state.media3SurfaceViewEnabled, isTrue);
      expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      await save;
      expect(
        await storage.read(key: 'player_media3_surface_view_enabled'),
        'true',
      );
      expect(await storage.read(key: 'player_preferred_engine'), 'media3');

      final restored = SettingsPreferencesController(storage);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.state.media3SurfaceViewEnabled, isTrue);
      expect(restored.state.preferredPlayer, PreferredPlayer.media3);
      expect(restored.state.externalPlayerEnabled, isTrue);
      expect(
        restored.state.selectedExternalPlayerPackage,
        'org.example.player',
      );

      await restored.setMedia3SurfaceViewEnabled(false);
      expect(restored.state.media3SurfaceViewEnabled, isFalse);
      expect(restored.state.preferredPlayer, PreferredPlayer.media3);
      expect(
        await storage.read(key: 'player_media3_surface_view_enabled'),
        'false',
      );
      expect(await storage.read(key: 'player_preferred_engine'), 'media3');
    },
  );

  test('SurfaceView preference never overrides a later MPV choice', () async {
    FlutterSecureStorage.setMockInitialValues({
      playerMedia3SurfaceMigration277Key: 'true',
    });
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);
    addTearDown(controller.dispose);
    await controller.setMedia3SurfaceViewEnabled(true);
    await controller.setPreferredPlayer(PreferredPlayer.mpv);

    final restored = SettingsPreferencesController(storage);
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.state.media3SurfaceViewEnabled, isTrue);
    expect(restored.state.preferredPlayer, PreferredPlayer.mpv);

    await restored.setMedia3SurfaceViewEnabled(false);
    expect(restored.state.media3SurfaceViewEnabled, isFalse);
    expect(restored.state.preferredPlayer, PreferredPlayer.mpv);
    expect(await storage.read(key: 'player_preferred_engine'), 'mpv');
  });

  test('full preference reset restores Media3 SurfaceView', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);
    addTearDown(controller.dispose);
    await controller.setMedia3SurfaceViewEnabled(false);
    await controller.setPreferredPlayer(PreferredPlayer.mpv);
    expect(
      controller.state.copyWith(loaded: true).media3SurfaceViewEnabled,
      isFalse,
    );
    await controller.resetAppearance();
    expect(controller.state.media3SurfaceViewEnabled, isTrue);
    expect(controller.state.preferredPlayer, PreferredPlayer.media3);
    expect(
      await storage.read(key: 'player_media3_surface_view_enabled'),
      isNull,
    );

    final restored = SettingsPreferencesController(storage);
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.state.media3SurfaceViewEnabled, isTrue);
    expect(restored.state.preferredPlayer, PreferredPlayer.media3);
  });

  for (final beforeLoad in [true, false]) {
    test(
      'SurfaceView choice ${beforeLoad ? 'before' : 'during'} startup survives stale restore',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final gate = Completer<void>();
        final controller = SettingsPreferencesController(
          const FlutterSecureStorage(),
          readValue: (key) async {
            await gate.future;
            return const {
              'player_preferred_engine': 'mpv',
              'player_media3_surface_view_enabled': 'false',
            }[key];
          },
        );
        addTearDown(controller.dispose);
        if (beforeLoad) await controller.setMedia3SurfaceViewEnabled(true);
        final load = controller.load();
        if (!beforeLoad) await controller.setMedia3SurfaceViewEnabled(true);
        gate.complete();
        await load;
        expect(controller.state.media3SurfaceViewEnabled, isTrue);
        expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      },
    );
  }

  test(
    'specific external player persists and returns to the Media3 default',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        playerMedia3SurfaceMigration277Key: 'true',
      });
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.setDefaultExternalPlayer(
        packageName: 'org.example.player',
        label: ' Example   Player ',
      );
      final restored = SettingsPreferencesController(storage);
      await restored.load();

      expect(restored.state.preferredPlayer, PreferredPlayer.external);
      expect(restored.state.externalPlayerEnabled, isTrue);
      expect(
        restored.state.selectedExternalPlayerPackage,
        'org.example.player',
      );
      expect(restored.state.selectedExternalPlayerLabel, 'Example Player');

      await restored.setExternalPlayerEnabled(false);
      final fallback = SettingsPreferencesController(storage);
      await fallback.load();
      expect(fallback.state.preferredPlayer, PreferredPlayer.media3);
      expect(fallback.state.media3SurfaceViewEnabled, isTrue);
      expect(fallback.state.externalPlayerEnabled, isFalse);
      expect(fallback.state.selectedExternalPlayerPackage, isNull);
      expect(fallback.state.selectedExternalPlayerLabel, isNull);
    },
  );

  test(
    'invalid persisted external package safely migrates to Media3',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'player_preferred_engine': 'external',
        'player_external_default_package': '../not-a-package',
        'player_external_default_label': 'Unsafe',
      });
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      expect(controller.state.media3SurfaceViewEnabled, isTrue);
      expect(controller.state.selectedExternalPlayerPackage, isNull);
    },
  );

  test('disabled external playback cannot remain the default', () async {
    FlutterSecureStorage.setMockInitialValues({
      'player_preferred_engine': 'external',
      'player_external_handoff_enabled': 'false',
      'player_external_default_package': 'org.example.player',
      'player_external_default_label': 'Example Player',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(controller.state.externalPlayerEnabled, isFalse);
    expect(controller.state.preferredPlayer, PreferredPlayer.media3);
    expect(controller.state.media3SurfaceViewEnabled, isTrue);
  });

  test('unsupported legacy player choices migrate to Media3', () async {
    for (final legacyValue in ['automatic', 'vlc', 'unknown']) {
      FlutterSecureStorage.setMockInitialValues({
        'player_preferred_engine': legacyValue,
      });
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state.preferredPlayer, PreferredPlayer.media3);
      expect(controller.state.media3SurfaceViewEnabled, isTrue);
    }
  });

  test(
    'legacy custom navigation keeps its order and inserts new destinations',
    () async {
      const customOrder = <TopNavigationDestination>[
        TopNavigationDestination.calendar,
        TopNavigationDestination.settings,
        TopNavigationDestination.discover,
        TopNavigationDestination.myList,
        TopNavigationDestination.search,
        TopNavigationDestination.home,
      ];
      FlutterSecureStorage.setMockInitialValues({
        'navigation_top_bar_order': customOrder
            .map((destination) => destination.name)
            .join(','),
      });
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state.topNavigationOrder, const [
        TopNavigationDestination.calendar,
        TopNavigationDestination.watchTogether,
        TopNavigationDestination.manga,
        TopNavigationDestination.downloads,
        TopNavigationDestination.settings,
        TopNavigationDestination.discover,
        TopNavigationDestination.myList,
        TopNavigationDestination.search,
        TopNavigationDestination.home,
      ]);
    },
  );

  test('invalid Auto Pick values migrate safely without enabling it', () async {
    FlutterSecureStorage.setMockInitialValues({
      'streaming_auto_pick_source_type': 'legacySource',
      'streaming_auto_pick_quality': '8kMaybe',
      'streaming_auto_pick_audio': 'bothSometimes',
      'streaming_auto_pick_source_priority_v2': 'web,unknown,web',
      'streaming_auto_pick_quality_priority_v2': 'p720,any,p720,8k',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(controller.state.autoPickSourceEnabled, isFalse);
    expect(controller.state.autoPickSourceType, AutoPickSourceType.any);
    expect(controller.state.autoPickQuality, AutoPickQuality.any);
    expect(controller.state.autoPickAudio, AutoPickAudio.any);
    expect(controller.state.autoPickSourcePriority, const [
      AutoPickSourcePriority.web,
      AutoPickSourcePriority.debrid,
      AutoPickSourcePriority.yourMedia,
    ]);
    expect(controller.state.autoPickQualityPriority, const [
      AutoPickQuality.p720,
      AutoPickQuality.p2160,
      AutoPickQuality.p1080,
      AutoPickQuality.p480,
    ]);
  });

  test('legacy Auto Pick values seed the first V2 priority', () async {
    FlutterSecureStorage.setMockInitialValues({
      'streaming_auto_pick_source_type': 'webOnly',
      'streaming_auto_pick_quality': 'p1080',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(
      controller.state.autoPickSourcePriority.first,
      AutoPickSourcePriority.web,
    );
    expect(
      controller.state.autoPickQualityPriority.first,
      AutoPickQuality.p1080,
    );
    expect(
      controller.state.autoPickSourcePriority.last,
      AutoPickSourcePriority.yourMedia,
    );
  });

  test(
    'existing V2 source order appends Your Media without reordering',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'streaming_auto_pick_source_priority_v2': 'web,debrid',
      });
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state.autoPickSourcePriority, const [
        AutoPickSourcePriority.web,
        AutoPickSourcePriority.debrid,
        AutoPickSourcePriority.yourMedia,
      ]);
    },
  );

  test('priority move methods normalize, reorder, and persist', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.moveAutoPickSourcePriority(AutoPickSourcePriority.web, -1);
    await controller.moveAutoPickQualityPriority(AutoPickQuality.p480, -3);

    expect(
      controller.state.autoPickSourcePriority.first,
      AutoPickSourcePriority.web,
    );
    expect(
      controller.state.autoPickQualityPriority.first,
      AutoPickQuality.p480,
    );

    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(
      restored.state.autoPickSourcePriority,
      controller.state.autoPickSourcePriority,
    );
    expect(
      restored.state.autoPickQualityPriority,
      controller.state.autoPickQualityPriority,
    );
  });

  test(
    'Your Media can be promoted and persists without a legacy override',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.moveAutoPickSourcePriority(
        AutoPickSourcePriority.yourMedia,
        -2,
      );

      expect(
        controller.state.autoPickSourcePriority.first,
        AutoPickSourcePriority.yourMedia,
      );
      expect(controller.state.autoPickSourceType, AutoPickSourceType.any);

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(
        restored.state.autoPickSourcePriority.first,
        AutoPickSourcePriority.yourMedia,
      );
      expect(
        restored.state.effectiveAutoPickSourcePriority.first,
        AutoPickSourcePriority.yourMedia,
      );
    },
  );

  test('effective priorities honor direct legacy constructor values', () {
    const preferences = SettingsPreferences(
      autoPickSourceType: AutoPickSourceType.webOnly,
      autoPickQuality: AutoPickQuality.p1080,
    );

    expect(
      preferences.effectiveAutoPickSourcePriority.first,
      AutoPickSourcePriority.web,
    );
    expect(
      preferences.effectiveAutoPickQualityPriority.first,
      AutoPickQuality.p1080,
    );
  });

  test(
    'completed legacy installs without a keyboard choice keep device input',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        initialSetupCompletedStorageKey: 'true',
      });
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );

      await controller.load();

      expect(controller.state.useBuiltInKeyboard, isFalse);
    },
  );

  test('legacy installs migrate to visible filler indicators', () async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
      'player_auto_skip_intros': 'true',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(controller.state.showFillerIndicators, isTrue);
  });

  test('reset appearance restores visible filler indicators', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setShowFillerIndicators(false);
    await controller.setShowTitleStyle(ShowTitleStyle.text);
    expect(controller.state.showFillerIndicators, isFalse);
    expect(controller.state.showTitleStyle, ShowTitleStyle.text);
    await controller.resetAppearance();
    expect(controller.state.showFillerIndicators, isTrue);
    expect(controller.state.showTitleStyle, ShowTitleStyle.englishLogo);

    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.showFillerIndicators, isTrue);
    expect(restored.state.showTitleStyle, ShowTitleStyle.englishLogo);
  });

  test(
    'appearance and navigation reset preserves playback preferences',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.setInterfaceScale(.8);
      await controller.setContentDensity(ContentDensity.compact);
      await controller.setShowTitleStyle(ShowTitleStyle.text);
      await controller.setShowHero(false);
      await controller.setMangaReaderEnabled(false);
      await controller.setCaptionTextColor(0xFF00FF00);
      await controller.setSeekBackSeconds(30);
      await controller.setPreferredAudio(PlaybackAudioPreference.sub);
      await controller.setPreferredCaptionSelection(
        mode: PreferredCaptionMode.enabled,
        language: 'jpn',
      );

      await controller.resetAppearanceAndNavigation();

      expect(controller.state.interfaceScale, 1);
      expect(controller.state.contentDensity, ContentDensity.standard);
      expect(controller.state.showTitleStyle, ShowTitleStyle.englishLogo);
      expect(controller.state.showHero, isTrue);
      expect(controller.state.mangaReaderEnabled, isFalse);
      expect(controller.state.captionTextColor, 0xFF00FF00);
      expect(controller.state.seekBackSeconds, 30);
      expect(controller.state.preferredAudio, PlaybackAudioPreference.sub);
      expect(
        controller.state.preferredCaptionMode,
        PreferredCaptionMode.enabled,
      );
      expect(controller.state.preferredCaptionLanguage, 'jpn');

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.interfaceScale, 1);
      expect(restored.state.showTitleStyle, ShowTitleStyle.englishLogo);
      expect(restored.state.mangaReaderEnabled, isFalse);
      expect(restored.state.captionTextColor, 0xFF00FF00);
      expect(restored.state.seekBackSeconds, 30);
      expect(restored.state.preferredAudio, PlaybackAudioPreference.sub);
      expect(restored.state.preferredCaptionMode, PreferredCaptionMode.enabled);
      expect(restored.state.preferredCaptionLanguage, 'jpn');
    },
  );

  test('reset appearance restores preferred captions to Automatic', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setPreferredCaptionSelection(
      mode: PreferredCaptionMode.disabled,
      language: 'spa',
    );
    await controller.resetAppearance();

    expect(
      controller.state.preferredCaptionMode,
      PreferredCaptionMode.automatic,
    );
    expect(controller.state.preferredCaptionLanguage, 'eng');
    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.preferredCaptionMode, PreferredCaptionMode.automatic);
    expect(restored.state.preferredCaptionLanguage, 'eng');
  });

  test('import snapshot restores preferred caption mode', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setPreferredCaptionSelection(
      mode: PreferredCaptionMode.disabled,
      language: 'jpn',
    );
    final snapshot = await controller.snapshotForImport();
    await controller.setPreferredCaptionSelection(
      mode: PreferredCaptionMode.enabled,
      language: 'spa',
    );
    await controller.restoreImportSnapshot(snapshot);

    expect(
      controller.state.preferredCaptionMode,
      PreferredCaptionMode.disabled,
    );
    expect(controller.state.preferredCaptionLanguage, 'jpn');
    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(restored.state.preferredCaptionMode, PreferredCaptionMode.disabled);
    expect(restored.state.preferredCaptionLanguage, 'jpn');
  });

  test('explicit built-in keyboard choice is preserved', () async {
    FlutterSecureStorage.setMockInitialValues({
      'input_use_built_in_keyboard': 'true',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(controller.state.useBuiltInKeyboard, isTrue);
  });

  test('explicit device keyboard choice is preserved', () async {
    FlutterSecureStorage.setMockInitialValues({
      'input_use_built_in_keyboard': 'false',
      initialSetupCompletedStorageKey: 'true',
    });
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.load();

    expect(controller.state.useBuiltInKeyboard, isFalse);
  });

  test('anonymous crash reporting preserves an explicit opt out', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.load();
    expect(controller.state.anonymousCrashReportingEnabled, isTrue);
    await controller.setAnonymousCrashReportingEnabled(false);
    final restored = SettingsPreferencesController(storage);
    await restored.load();

    expect(restored.state.anonymousCrashReportingEnabled, isFalse);
  });

  test('legacy install without crash preference remains opted out', () async {
    FlutterSecureStorage.setMockInitialValues({
      initialSetupCompletedStorageKey: 'true',
      'appearance_home_layout': HomeLayout.compact.name,
    });
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.load();

    expect(controller.state.anonymousCrashReportingEnabled, isFalse);
    expect(
      await storage.read(key: 'privacy_anonymous_crash_reporting'),
      isNull,
    );
  });

  test(
    'incomplete legacy install with another preference remains opted out',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        interfaceLanguageStorageKey: 'es',
        interfaceLanguageChosenStorageKey: 'true',
      });
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.load();

      expect(controller.state.anonymousCrashReportingEnabled, isFalse);
      expect(
        await storage.read(key: 'privacy_anonymous_crash_reporting'),
        isNull,
      );
    },
  );

  test('crash preference read failure stays opted out', () async {
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async {
        if (key == 'privacy_anonymous_crash_reporting') {
          throw StateError('secure storage unavailable');
        }
        return null;
      },
    );

    await controller.load();

    expect(controller.state.anonymousCrashReportingEnabled, isFalse);
  });

  test(
    'missing crash preference fails closed when install evidence cannot be read',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(
        storage,
        readValue: (key) async {
          if (key == 'appearance_home_layout') {
            throw StateError('encrypted preference temporarily unavailable');
          }
          return storage.read(key: key);
        },
      );

      await controller.load();

      expect(controller.state.anonymousCrashReportingEnabled, isFalse);
      expect(
        await storage.read(key: 'privacy_anonymous_crash_reporting'),
        isNull,
      );
    },
  );

  test(
    'explicit crash choice survives unrelated install-evidence read failure',
    () async {
      for (final savedChoice in const ['true', 'false']) {
        FlutterSecureStorage.setMockInitialValues({
          'privacy_anonymous_crash_reporting': savedChoice,
        });
        const storage = FlutterSecureStorage();
        final controller = SettingsPreferencesController(
          storage,
          readValue: (key) async {
            if (key == 'appearance_home_layout') {
              throw StateError('encrypted preference temporarily unavailable');
            }
            return storage.read(key: key);
          },
        );
        addTearDown(controller.dispose);

        await controller.load();

        expect(
          controller.state.anonymousCrashReportingEnabled,
          savedChoice == 'true',
          reason: 'stored choice: $savedChoice',
        );
        expect(
          await storage.read(key: 'privacy_anonymous_crash_reporting'),
          savedChoice,
        );
      }
    },
  );

  test('hidden navigation route cannot remain the landing page', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    await controller.setDefaultLandingPage(LandingPage.search);
    expect(controller.state.defaultLandingPage, LandingPage.search);
    await controller.setShowSearch(false);

    expect(controller.state.showSearch, isFalse);
    expect(controller.state.defaultLandingPage, LandingPage.home);
    expect(controller.takeInitialLandingRoute(), isNull);
  });

  test(
    'Settings navigation can be hidden while Home remains optional',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      await controller.setShowHome(false);
      expect(controller.state.showHome, isFalse);
      expect(controller.state.showSettings, isTrue);
      expect(
        controller.state.settingsEntryPlacement,
        SettingsEntryPlacement.topNavigation,
      );

      await controller.setShowSettings(false);
      expect(controller.state.showSettings, isFalse);

      await controller.setShowHome(true);
      await controller.setShowSettings(false);
      expect(controller.state.showHome, isTrue);
      expect(controller.state.showSettings, isFalse);

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.showHome, isTrue);
      expect(restored.state.showSettings, isFalse);
    },
  );

  test('a saved hidden Settings navigation button remains hidden', () async {
    FlutterSecureStorage.setMockInitialValues({
      'navigation_show_home': 'false',
      'navigation_show_settings': 'false',
    });
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.load();

    expect(controller.state.showHome, isFalse);
    expect(controller.state.showSettings, isFalse);
    expect(
      controller.state.isTopNavigationDestinationVisible(
        TopNavigationDestination.settings,
      ),
      isFalse,
    );
    expect(await storage.read(key: 'navigation_show_settings'), 'false');
  });

  test(
    'precise display sliders survive restart and legacy presets remain readable',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      await controller.setContentDensityScale(.83);
      await controller.setHomeLayoutCompactness(.37);
      await controller.setNavigationChromeScale(1.16);

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.effectiveContentDensityScale, .83);
      expect(restored.state.effectiveHomeLayoutCompactness, .37);
      expect(restored.state.effectiveNavigationChromeScale, 1.16);

      await restored.resetAppearanceAndNavigation();
      expect(restored.state.effectiveContentDensityScale, 1);
      expect(restored.state.effectiveHomeLayoutCompactness, 0);
      expect(restored.state.effectiveNavigationChromeScale, 1);

      FlutterSecureStorage.setMockInitialValues({
        'appearance_content_density': 'compact',
        'appearance_home_layout': 'compact',
        'navigation_chrome_size': 'large',
      });
      final legacy = SettingsPreferencesController(
        const FlutterSecureStorage(),
      );
      await legacy.load();
      expect(legacy.state.effectiveContentDensityScale, .88);
      expect(legacy.state.effectiveHomeLayoutCompactness, 1);
      expect(legacy.state.effectiveNavigationChromeScale, 1.25);
    },
  );

  test(
    'Settings placement persists and customization reset restores top row',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);

      expect(
        controller.state.settingsEntryPlacement,
        SettingsEntryPlacement.topNavigation,
      );
      await controller.setSettingsEntryPlacement(
        SettingsEntryPlacement.profileMenu,
      );
      await controller.setShowWatchTogether(false);
      await controller.setMangaReaderEnabled(false);
      expect(
        controller.state.settingsEntryPlacement,
        SettingsEntryPlacement.profileMenu,
      );
      expect(controller.state.showSettings, isFalse);
      expect(controller.state.showWatchTogether, isFalse);
      expect(controller.state.mangaReaderEnabled, isFalse);

      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(
        restored.state.settingsEntryPlacement,
        SettingsEntryPlacement.profileMenu,
      );
      expect(restored.state.showWatchTogether, isFalse);
      expect(restored.state.mangaReaderEnabled, isFalse);

      await restored.resetCustomization();
      expect(
        restored.state.settingsEntryPlacement,
        SettingsEntryPlacement.topNavigation,
      );
      expect(restored.state.showWatchTogether, isTrue);
      expect(restored.state.mangaReaderEnabled, isFalse);
      final resetRestored = SettingsPreferencesController(storage);
      await resetRestored.load();
      expect(
        resetRestored.state.settingsEntryPlacement,
        SettingsEntryPlacement.topNavigation,
      );
      expect(resetRestored.state.showWatchTogether, isTrue);
      expect(resetRestored.state.mangaReaderEnabled, isFalse);
    },
  );

  test('navigation bar order is normalized, movable, and persisted', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    final controller = SettingsPreferencesController(storage);

    await controller.setTopNavigationOrder(const [
      TopNavigationDestination.settings,
      TopNavigationDestination.search,
    ]);
    expect(controller.state.topNavigationOrder, [
      TopNavigationDestination.watchTogether,
      TopNavigationDestination.manga,
      TopNavigationDestination.downloads,
      TopNavigationDestination.settings,
      TopNavigationDestination.search,
      TopNavigationDestination.home,
      TopNavigationDestination.myList,
      TopNavigationDestination.discover,
      TopNavigationDestination.calendar,
    ]);

    await controller.moveTopNavigationDestination(
      TopNavigationDestination.calendar,
      -2,
    );
    expect(
      controller.state.topNavigationOrder.indexOf(
        TopNavigationDestination.calendar,
      ),
      controller.state.topNavigationOrder.length - 3,
    );

    final restored = SettingsPreferencesController(storage);
    await restored.load();
    expect(
      restored.state.topNavigationOrder,
      controller.state.topNavigationOrder,
    );
  });

  test('manga stays append-only and can be disabled', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const preferences = SettingsPreferences();
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );

    expect(
      TopNavigationDestination.values.last,
      TopNavigationDestination.manga,
    );
    expect(
      preferences.isTopNavigationDestinationVisible(
        TopNavigationDestination.manga,
      ),
      FeatureAvailability.manga,
    );
    expect(
      preferences.canHideTopNavigationDestination(
        TopNavigationDestination.manga,
      ),
      isTrue,
    );

    await controller.setTopNavigationDestinationVisible(
      TopNavigationDestination.manga,
      false,
    );
    expect(controller.state.mangaReaderEnabled, isFalse);
    expect(
      controller.state.isTopNavigationDestinationVisible(
        TopNavigationDestination.manga,
      ),
      isFalse,
    );
    expect(controller.state.topNavigationOrder, defaultTopNavigationOrder);
  });

  test(
    'navigation label expansion defaults on, remains optional, and resets',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      await controller.load();
      expect(controller.state.expandNavigationLabelsOnFocus, isTrue);

      await controller.setExpandNavigationLabelsOnFocus(false);
      final restored = SettingsPreferencesController(storage);
      await restored.load();
      expect(restored.state.expandNavigationLabelsOnFocus, isFalse);

      await restored.resetAppearanceAndNavigation();
      expect(restored.state.expandNavigationLabelsOnFocus, isTrue);
      final reset = SettingsPreferencesController(storage);
      await reset.load();
      expect(reset.state.expandNavigationLabelsOnFocus, isTrue);
    },
  );

  test(
    'upgrade enables expanded labels exactly once, preserving later opt-out',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'navigation_expand_labels_on_focus': 'false',
        playerMedia3SurfaceMigration277Key: 'true',
      });
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.state.expandNavigationLabelsOnFocus, isTrue);
      expect(
        await storage.read(key: 'navigation_expand_labels_on_focus'),
        'true',
      );
      expect(
        await storage.read(key: navigationLabelExpansionMigrationKey),
        'true',
      );
      await controller.setExpandNavigationLabelsOnFocus(false);
      final restarted = SettingsPreferencesController(storage);
      addTearDown(restarted.dispose);
      await restarted.load();
      expect(restarted.state.expandNavigationLabelsOnFocus, isFalse);
      await restarted.load();
      expect(restarted.state.expandNavigationLabelsOnFocus, isFalse);
    },
  );

  test(
    'navigation migration does not consume a failed encrypted read',
    () async {
      final values = <String, String>{
        'navigation_expand_labels_on_focus': 'false',
      };
      var fail = true;
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (key) async {
          if (fail && key == 'navigation_expand_labels_on_focus') {
            throw StateError('unavailable');
          }
          return values[key];
        },
        writeValue: (key, value) async => values[key] = value,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(values[navigationLabelExpansionMigrationKey], isNull);
      fail = false;
      await controller.load();
      expect(controller.state.expandNavigationLabelsOnFocus, isTrue);
      expect(values[navigationLabelExpansionMigrationKey], 'true');
    },
  );

  test(
    'an explicit navigation choice before startup load remains durable',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final controller = SettingsPreferencesController(storage);
      addTearDown(controller.dispose);
      await controller.setExpandNavigationLabelsOnFocus(false);
      await controller.load();
      expect(controller.state.expandNavigationLabelsOnFocus, isFalse);
      final restarted = SettingsPreferencesController(storage);
      addTearDown(restarted.dispose);
      await restarted.load();
      expect(restarted.state.expandNavigationLabelsOnFocus, isFalse);
    },
  );

  test('configured landing page is consumed only once per launch', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
    );
    await controller.setDefaultLandingPage(LandingPage.calendar);

    expect(controller.takeInitialLandingRoute(), '/calendar');
    expect(controller.takeInitialLandingRoute(), isNull);
  });

  test('one failed storage read does not discard other preferences', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async {
        if (key == 'appearance_caption_text_size') {
          throw StateError('one encrypted value is unavailable');
        }
        return const {
          'streaming_web_enabled': 'false',
          'audio_navigation_sounds': 'false',
          'navigation_default_landing_page': 'search',
        }[key];
      },
    );

    await controller.load();

    expect(controller.state.captionTextSize, 34);
    expect(controller.state.webStreamsEnabled, isFalse);
    expect(controller.state.navigationSounds, isFalse);
    expect(controller.state.defaultLandingPage, LandingPage.search);
  });

  test(
    'anonymous live count fails closed when its storage read fails',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (key) async {
          if (key == 'privacy_anonymous_usage_count') {
            throw StateError('encrypted opt-out is temporarily unavailable');
          }
          return null;
        },
      );

      await controller.load();

      expect(controller.state.loaded, isTrue);
      expect(controller.state.anonymousUsageCountEnabled, isFalse);
    },
  );

  test(
    'startup load is single-flight and preserves an early mutation',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final gate = Completer<void>();
      final reads = <String, int>{};
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
        readValue: (key) async {
          reads.update(key, (count) => count + 1, ifAbsent: () => 1);
          await gate.future;
          return const {
            'streaming_web_enabled': 'false',
            'audio_navigation_sounds': 'false',
            'appearance_reduce_motion': 'false',
          }[key];
        },
      );

      final firstLoad = controller.load();
      final duplicateLoad = controller.load();
      await controller.setWebStreamsEnabled(true);
      await controller.setReduceMotion(true);
      gate.complete();
      await Future.wait([firstLoad, duplicateLoad]);

      expect(reads, isNotEmpty);
      expect(
        reads.values,
        everyElement(1),
        reason: 'duplicate startup loads must be coalesced',
      );
      expect(
        controller.state.webStreamsEnabled,
        FeatureAvailability.webStreams,
      );
      expect(controller.state.reduceMotion, isTrue);
      expect(controller.state.navigationSounds, isFalse);
    },
  );

  test('startup load preserves an early preferred caption mutation', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final gate = Completer<void>();
    final values = <String, String>{
      'player_preferred_captions': PreferredCaptionMode.disabled.name,
      'player_preferred_caption_language': 'jpn',
    };
    final controller = SettingsPreferencesController(
      const FlutterSecureStorage(),
      readValue: (key) async {
        await gate.future;
        return values[key];
      },
      writeValue: (key, value) async => values[key] = value,
    );

    final load = controller.load();
    await controller.setPreferredCaptionSelection(
      mode: PreferredCaptionMode.enabled,
      language: 'spa',
    );
    gate.complete();
    await load;

    expect(controller.state.preferredCaptionMode, PreferredCaptionMode.enabled);
    expect(controller.state.preferredCaptionLanguage, 'spa');
    expect(
      values['player_preferred_captions'],
      PreferredCaptionMode.enabled.name,
    );
    expect(values['player_preferred_caption_language'], 'spa');
  });

  test(
    'serializes rapid writes so the newest preference persists last',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final firstWriteGate = Completer<void>();
      final writes = <String>[];
      final controller = SettingsPreferencesController(
        const FlutterSecureStorage(),
        writeValue: (key, value) async {
          writes.add(value);
          if (value == '0.8') await firstWriteGate.future;
        },
      );

      final first = controller.setInterfaceScale(.8);
      await Future<void>.delayed(Duration.zero);
      final second = controller.setInterfaceScale(1.2);
      await Future<void>.delayed(Duration.zero);

      expect(writes, ['0.8']);
      expect(controller.state.interfaceScale, 1.2);
      firstWriteGate.complete();
      await Future.wait([first, second]);
      expect(writes, ['0.8', '1.2']);
    },
  );

  test('tracker threshold only completes a whole episode when crossed', () {
    const duration = Duration(minutes: 24);

    expect(
      trackerUpdateThresholdReached(
        position: const Duration(minutes: 11),
        duration: duration,
        threshold: TrackerUpdateThreshold.halfway,
      ),
      isFalse,
    );
    expect(
      trackerUpdateThresholdReached(
        position: const Duration(minutes: 12),
        duration: duration,
        threshold: TrackerUpdateThreshold.halfway,
      ),
      isTrue,
    );
    expect(
      trackerUpdateThresholdReached(
        position: duration,
        duration: duration,
        threshold: TrackerUpdateThreshold.episodeEnd,
      ),
      isFalse,
    );
    expect(
      trackerUpdateThresholdReached(
        position: duration,
        duration: duration,
        threshold: TrackerUpdateThreshold.episodeEnd,
        playbackEnded: true,
      ),
      isTrue,
    );
  });
}
