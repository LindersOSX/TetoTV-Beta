import 'dart:async';
import 'dart:convert';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';

import 'package:anime_tv/core/layout/adaptive_layout.dart';
import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/data/watch_party_client.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/presentation/watch_together_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(() async {
    await loadSetupCaptureFonts();
    // Measure translated controls with real glyph metrics, not Ahem's square
    // placeholder glyphs. Keep these layout checks identical with/without QA
    // image capture, including the app's bundled Hindi fallback.
    if (!captureSetupSources) {
      await (FontLoader(
        'Roboto',
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    }
    await (FontLoader(
      'TetoDevanagari',
    )..addFont(rootBundle.load('assets/fonts/NotoSansDevanagari.ttf'))).load();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<WatchPartyController> pumpTvParty(
    WidgetTester tester, {
    bool active = false,
    _ScreenWatchPartyClient? client,
    Size size = const Size(960, 540),
    bool television = true,
    double textScale = 1,
    Locale locale = const Locale('en'),
    GlobalKey<NavigatorState>? navigatorKey,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    client ??= _ScreenWatchPartyClient();
    final controller = WatchPartyController(client);
    if (active) await controller.create();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isTelevisionProvider.overrideWithValue(television),
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(useBuiltInKeyboard: false),
          ),
          watchPartyClientProvider.overrideWithValue(client),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: locale,
          supportedLocales: TetoLocalizations.supportedLocales,
          localizationsDelegates: const [
            TetoLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          navigatorKey: navigatorKey,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const RepaintBoundary(
            key: ValueKey('watch-party-capture'),
            child: WatchTogetherScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets(
    'creating a room keeps TV focus on Copy code and the sidebar closed',
    (tester) async {
      final controller = await pumpTvParty(tester);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.create',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.state.isActive, isTrue);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('main-navigation'))).width,
        lessThan(100),
      );
    },
  );

  for (final pointer in [false, true]) {
    testWidgets(
      'delayed room creation after visiting the rail keeps content focus with ${pointer ? 'tap' : 'remote'}',
      (tester) async {
        final gate = Completer<void>();
        final client = _ScreenWatchPartyClient()..creationGate = gate;
        final controller = await pumpTvParty(tester, client: client);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'top-level.active-navigation',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'watch-together.create',
        );
        if (pointer) {
          await tester.tap(find.byKey(const ValueKey('watch-together-create')));
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
        }
        await tester.pumpAndSettle();
        expect(controller.state.isBusy, isTrue);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'watch-together.create',
        );
        gate.complete();
        await tester.pumpAndSettle();
        expect(controller.state.isActive, isTrue);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'watch-together.copy',
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('main-navigation'))).width,
          lessThan(100),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'watch-together.leave',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(controller.state.isActive, isFalse);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'watch-together.create',
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('main-navigation'))).width,
          lessThan(100),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'a completed request does not steal deliberately selected sidebar focus',
    (tester) async {
      final gate = Completer<void>();
      await pumpTvParty(
        tester,
        client: _ScreenWatchPartyClient()..creationGate = gate,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      gate.complete();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a completed request does not steal focus from another route', (
    tester,
  ) async {
    final gate = Completer<void>();
    final navigator = GlobalKey<NavigatorState>();
    final controller = await pumpTvParty(
      tester,
      client: _ScreenWatchPartyClient()..creationGate = gate,
      navigatorKey: navigator,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    final otherFocus = FocusNode(debugLabel: 'other-route');
    addTearDown(otherFocus.dispose);
    unawaited(
      navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            body: TvFocusable(
              autofocus: true,
              focusNode: otherFocus,
              onPressed: () {},
              child: const Text('Other screen'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(controller.state.isActive, isTrue);
    expect(otherFocus.hasPrimaryFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'joining and leaving a room hand focus between the mounted controls',
    (tester) async {
      final client = _ScreenWatchPartyClient(role: WatchPartyRole.guest)
        ..media = const WatchPartyMedia(
          kind: 'anilist',
          title: 'Steins;Gate',
          anilistId: 9253,
          episode: 3,
        );
      final controller = await pumpTvParty(tester, client: client);
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('watch-together-code-input')),
      );
      input.controller.text = '23456789';
      input.onExitRight!();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.state.isActive, isTrue);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      final watchRect = tester.getRect(
        find.byKey(const ValueKey('watch-together-watch')),
      );
      expect(watchRect.bottom, lessThanOrEqualTo(516));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.watch',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.leave',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(controller.state.isActive, isFalse);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.create',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long room details scroll with a remote without moving the room code or actions',
    (tester) async {
      final client = _ScreenWatchPartyClient()
        ..media = const WatchPartyMedia(
          kind: 'anilist',
          title:
              'A long show title that wraps across several lines in the room details panel',
          anilistId: 9253,
          episode: 3,
        )
        ..participants = List.generate(
          16,
          (index) => WatchPartyParticipant(
            displayName: 'Guest profile number $index with a long name',
            role: WatchPartyRole.guest,
            ready: false,
          ),
        );
      await pumpTvParty(tester, client: client, active: true);
      final code = find.byKey(const ValueKey('watch-together-room-code'));
      final originalRect = tester.getRect(code);
      final viewport = find.byKey(
        const ValueKey('watch-together-details-viewport'),
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: viewport, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.details',
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var index = 0; index < 20; index++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, scroll.position.maxScrollExtent);
      expect(tester.getRect(code), originalRect);
      final lastGuest = tester.getRect(
        find.byKey(const ValueKey('watch-together-participant-15')),
      );
      expect(
        lastGuest.bottom,
        lessThanOrEqualTo(tester.getRect(viewport).bottom),
      );
      expect(lastGuest.top, greaterThanOrEqualTo(tester.getRect(viewport).top));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.details',
      );
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('watch-party-capture')),
        'watch-party-tv-details-960x540',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'top-level.active-navigation',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      expect(tester.getRect(code), originalRect);
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [
    const Size(960, 540),
    const Size(1280, 720),
    const Size(360, 800),
  ]) {
    testWidgets('room code and actions fit $size with Teto styling', (
      tester,
    ) async {
      await pumpTvParty(
        tester,
        active: true,
        size: size,
        television: size.width > 800,
      );
      final code = find.byKey(const ValueKey('watch-together-room-code'));
      expect(tester.widget<Text>(code).data, '23456789');
      expect(find.byType(SelectableText), findsNothing);
      for (final key in [
        'watch-together-room-code',
        'watch-together-copy',
        'watch-together-leave',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('watch-party-capture')),
        'watch-party-${size.width.toInt()}x${size.height.toInt()}',
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in TetoLocalizations.supportedLocales) {
    testWidgets(
      'joined room controls fit with enlarged ${locale.languageCode} labels',
      (tester) async {
        final client = _ScreenWatchPartyClient(role: WatchPartyRole.guest)
          ..media = const WatchPartyMedia(
            kind: 'anilist',
            title: 'Steins;Gate',
            anilistId: 9253,
            episode: 3,
          );
        await pumpTvParty(
          tester,
          client: client,
          active: true,
          locale: locale,
          textScale: 1.25,
        );
        for (final key in [
          'watch-together-room-code',
          'watch-together-copy',
          'watch-together-leave',
          'watch-together-watch',
        ]) {
          final rect = tester.getRect(find.byKey(ValueKey(key)));
          expect(rect.top, greaterThanOrEqualTo(68), reason: key);
          expect(rect.bottom, lessThanOrEqualTo(516), reason: key);
          expect(rect.right, lessThanOrEqualTo(932), reason: key);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'enlarged fallback layout scrolls details and reveals returning controls',
    (tester) async {
      await pumpTvParty(tester, active: true, textScale: 1.4);
      final pageScroll = find.descendant(
        of: find.byKey(const ValueKey('watch-together-page-scroll')),
        matching: find.byType(Scrollable),
      );
      expect(pageScroll, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.details',
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var index = 0; index < 10; index++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(pageScroll);
      expect(scroll.position.pixels, scroll.position.maxScrollExtent);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.copy',
      );
      final rect = tester.getRect(
        find.byKey(const ValueKey('watch-together-copy')),
      );
      expect(rect.top, greaterThanOrEqualTo(68));
      expect(rect.bottom, lessThanOrEqualTo(516));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Up and held Up on Copy code and End party leave focus and scrolling unchanged',
    (tester) async {
      final controller = await pumpTvParty(tester, active: true);
      for (final control in ['copy', 'leave']) {
        final button = tester.widget<TvFocusable>(
          find.descendant(
            of: find.byKey(ValueKey('watch-together-$control')),
            matching: find.byType(TvFocusable),
          ),
        );
        button.focusNode!.requestFocus();
        await tester.pumpAndSettle();
        final focused = FocusManager.instance.primaryFocus;
        final positions = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .map((s) => s.position.pixels)
            .toList();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus,
          same(focused),
          reason: control,
        );
        expect(
          tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .map((s) => s.position.pixels)
              .toList(),
          positions,
        );
        expect(controller.state.isActive, isTrue);
        expect(
          tester.getSize(find.byKey(const ValueKey('main-navigation'))).width,
          lessThan(100),
        );
      }
    },
  );

  testWidgets(
    'TV room code and primary actions remain fully inside the visible content',
    (tester) async {
      await pumpTvParty(tester, active: true);
      for (final key in [
        'watch-together-room-code',
        'watch-together-copy',
        'watch-together-leave',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.top, greaterThanOrEqualTo(68), reason: key);
        expect(rect.bottom, lessThanOrEqualTo(516), reason: key);
        expect(rect.left, greaterThanOrEqualTo(60), reason: key);
        expect(rect.right, lessThanOrEqualTo(932), reason: key);
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 360.0]) {
    testWidgets(
      'active party and participant readiness fit a $width phone with large text',
      (tester) async {
        tester.view.physicalSize = Size(width, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = _ScreenWatchPartyClient()
          ..media = const WatchPartyMedia(
            kind: 'anilist',
            title: 'Steins;Gate',
            anilistId: 9253,
            episode: 3,
          )
          ..participants = const [
            WatchPartyParticipant(
              displayName: 'Host profile with a long display name',
              role: WatchPartyRole.host,
              ready: true,
            ),
            WatchPartyParticipant(
              displayName: 'Guest profile with a long display name',
              role: WatchPartyRole.guest,
              ready: false,
            ),
          ];
        final controller = WatchPartyController(client);
        expect(await controller.create(), isTrue);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isTelevisionProvider.overrideWithValue(false),
              settingsPreferencesProvider.overrideWith(
                (_) => _WatchSettingsController(),
              ),
              watchPartyClientProvider.overrideWithValue(client),
              watchPartyControllerProvider.overrideWith((_) => controller),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.4)),
                child: child!,
              ),
              home: const WatchTogetherScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('0 of 1 guests ready'), findsNothing);
        expect(find.text('Host • Ready'), findsOneWidget);
        expect(find.text('Guest • Not ready'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [const Size(960, 540), const Size(1280, 720)]) {
    testWidgets(
      'browsing lobby fits $size without repeated status or scrolling',
      (tester) async {
        final client = _ScreenWatchPartyClient(role: WatchPartyRole.guest)
          ..preview = const WatchPartyMedia(
            kind: 'anilist',
            title: 'Lucky Star',
            anilistId: 1887,
          )
          ..participants = const [
            WatchPartyParticipant(
              displayName: 'Teto Host',
              role: WatchPartyRole.host,
              ready: false,
            ),
            WatchPartyParticipant(
              displayName: 'Anime Guest',
              role: WatchPartyRole.guest,
              ready: false,
            ),
          ];
        await pumpTvParty(tester, client: client, active: true, size: size);
        expect(find.text('Lucky Star'), findsOneWidget);
        expect(find.text('Browsing for the next episode'), findsOneWidget);
        expect(find.text('Connected'), findsNothing);
        expect(find.text('0 of 1 guests ready'), findsNothing);
        expect(find.text('Choosing an episode'), findsNothing);
        expect(
          find.text(
            'The host is looking at this show. Playback has not started.',
          ),
          findsNothing,
        );
        expect(find.text('Host • Not ready'), findsNothing);
        final viewport = find.byKey(
          const ValueKey('watch-together-details-viewport'),
        );
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: viewport, matching: find.byType(Scrollable)),
        );
        expect(scroll.position.maxScrollExtent, 0);
        for (var index = 0; index < 2; index++) {
          final rect = tester.getRect(
            find.byKey(ValueKey('watch-together-participant-$index')),
          );
          expect(
            rect.bottom,
            lessThanOrEqualTo(tester.getRect(viewport).bottom),
          );
        }
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('watch-party-capture')),
          'watch-party-clean-browsing-${size.width.toInt()}x${size.height.toInt()}',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('TV lobby initially focuses Create room and keeps code visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WatchPartyController(_ScreenWatchPartyClient());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(),
          ),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: WatchTogetherScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Watch Party'), findsNWidgets(2));
    final watchNavigation = find.byKey(
      const ValueKey('main-nav-watch-together'),
    );
    expect(watchNavigation, findsOneWidget);
    expect(
      find.descendant(
        of: watchNavigation,
        matching: find.byIcon(Icons.people_outline_rounded),
      ),
      findsOneWidget,
    );
    final selectedSemantics = tester
        .widgetList<Semantics>(
          find.descendant(
            of: watchNavigation,
            matching: find.byType(Semantics),
          ),
        )
        .where((widget) => widget.properties.selected != null)
        .single;
    expect(selectedSemantics.properties.selected, isTrue);
    expect(find.byKey(const ValueKey('watch-together-create')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('watch-together-code-input')),
      findsOneWidget,
    );
    final codeField = tester.widget<TvTextInput>(
      find.byKey(const ValueKey('watch-together-code-input')),
    );
    expect(codeField.keyboardType, TextInputType.number);
    expect(codeField.numericOnly, isTrue);
    expect(codeField.maxLength, 8);
    expect(codeField.autofocus, isFalse);
    final formatted = codeField.inputFormatters.single.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: '10102345'),
    );
    expect(formatted.text, '10102345');
    expect(find.byKey(const ValueKey('tv-keyboard-panel')), findsNothing);
    expect(find.text('8 digits using numbers 2-9 only'), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'watch-together.create',
    );
    codeField.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'watch-together.create',
    );
    codeField.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'watch-together.join',
    );
    expect(tester.takeException(), isNull);
  });

  for (final builtIn in [true, false]) {
    testWidgets('room entry accepts 0 and 1 with built-in keyboard $builtIn', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      FlutterSecureStorage.setMockInitialValues({
        'input_use_built_in_keyboard': '$builtIn',
      });
      final controller = WatchPartyController(_ScreenWatchPartyClient());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            watchPartyControllerProvider.overrideWith((_) => controller),
          ],
          child: const MaterialApp(home: WatchTogetherScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('watch-together-code-input'));
      final codeController = tester.widget<TvTextInput>(input).controller;
      if (builtIn) {
        await tester.tap(input);
        await tester.pumpAndSettle();
        for (final digit in '10102345'.split('')) {
          await tester.tap(
            find.descendant(
              of: find.byType(TvKeyboardDialog),
              matching: find.text(digit),
            ),
          );
          await tester.pump();
        }
        expect(find.text('10102345'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(TvKeyboardDialog),
            matching: find.text('Done'),
          ),
        );
        await tester.pumpAndSettle();
      } else {
        await tester.tap(input);
        await tester.pump();
        await tester.enterText(
          find.descendant(of: input, matching: find.byType(EditableText)),
          '10102345',
        );
        await tester.pump();
      }
      expect(codeController.text, '10102345');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('active room exposes share code, counts, and end action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WatchPartyController(_ScreenWatchPartyClient());
    expect(await controller.create(), isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(),
          ),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: WatchTogetherScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('watch-together-qr')), findsNothing);
    expect(find.text('23456789'), findsOneWidget);
    expect(find.text('2 people in this room'), findsOneWidget);
    expect(find.text('Copy code'), findsOneWidget);
    expect(find.text('End party'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'watch-together.copy',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('active room media follows the local Title Language preference', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _ScreenWatchPartyClient()
      ..media = const WatchPartyMedia(
        kind: 'anilist',
        title: 'Canonical shared title',
        titleEnglish: 'English room title',
        titleRomaji: 'Romaji room title',
        anilistId: 12,
        episode: 2,
      );
    final controller = WatchPartyController(client);
    expect(await controller.create(), isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(),
          ),
          titleLanguagePreferenceProvider.overrideWith(
            (_) =>
                _WatchTitleLanguageController(TitleLanguagePreference.romaji),
          ),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: WatchTogetherScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Romaji room title'), findsOneWidget);
    expect(find.text('Episode 2'), findsOneWidget);
    expect(find.text('English room title'), findsNothing);
    expect(find.text('Canonical shared title'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('active room leaves membership notices to the app-wide overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _ScreenWatchPartyClient();
    final controller = WatchPartyController(client);
    expect(await controller.create(), isTrue);
    client.events = const [
      WatchPartyEvent(
        sequence: 1,
        type: WatchPartyEventType.kicked,
        displayName: 'Removed Viewer',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(),
          ),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: WatchTogetherScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();

    expect(controller.state.notices, hasLength(1));
    expect(
      find.byKey(const ValueKey('watch-party-membership-notice-1')),
      findsNothing,
      reason:
          'route screens must not mount a second copy of the global overlay',
    );
  });

  testWidgets('room shows safe public participants and selected profile avatar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _ScreenWatchPartyClient()
      ..participants = const [
        WatchPartyParticipant(
          displayName: 'Teto Host',
          role: WatchPartyRole.host,
          ready: true,
        ),
        WatchPartyParticipant(
          displayName: 'Anime Guest',
          avatarUrl: 'https://cdn.myanimelist.net/images/userimages/456.jpg',
          role: WatchPartyRole.guest,
          ready: false,
        ),
      ];
    final controller = WatchPartyController(client);
    expect(await controller.create(), isTrue);
    final accounts = _StaticTrackingAccountsController(
      const TrackingAccountsState(
        profiles: {
          TrackingProvider.anilist: TrackingAccountProfile(
            provider: TrackingProvider.anilist,
            username: 'Public Profile',
            avatarUrl:
                'https://s4.anilist.co/file/anilistcdn/user/avatar/large/b9.jpg',
            slotId: 'private-account-slot',
          ),
        },
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsPreferencesProvider.overrideWith(
            (_) => _WatchSettingsController(),
          ),
          trackingAccountsControllerProvider.overrideWith((_) => accounts),
          watchPartyClientProvider.overrideWithValue(client),
          watchPartyControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: WatchTogetherScreen()),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('watch-together-participant-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('watch-together-participant-1')),
      findsOneWidget,
    );
    expect(find.text('Teto Host'), findsOneWidget);
    expect(find.text('Anime Guest'), findsOneWidget);
    expect(find.text('Host'), findsOneWidget);
    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('TH'), findsOneWidget);
    final artwork = tester.widget<NetworkArtwork>(
      find.descendant(
        of: find.byKey(const ValueKey('watch-together-participant-1')),
        matching: find.byType(NetworkArtwork),
      ),
    );
    expect(
      artwork.url,
      'https://cdn.myanimelist.net/images/userimages/456.jpg',
    );
    expect(client.lastIdentity?.toJson(), {
      'display_name': 'Public Profile',
      'avatar_url':
          'https://s4.anilist.co/file/anilistcdn/user/avatar/large/b9.jpg',
    });
    final identityJson = jsonEncode(client.lastIdentity?.toJson());
    expect(identityJson, isNot(contains('private-account-slot')));
    expect(identityJson, isNot(contains('provider')));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Classic navigation exposes Watch Together and restores lobby focus',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WatchPartyController(_ScreenWatchPartyClient());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsPreferencesProvider.overrideWith(
              (_) =>
                  _WatchSettingsController(interfaceMode: InterfaceMode.phone),
            ),
            watchPartyControllerProvider.overrideWith((_) => controller),
          ],
          child: const MaterialApp(home: WatchTogetherScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('main-nav-watch-together')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.groups_rounded), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.create',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.navigation',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'watch-together.create',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _WatchSettingsController extends SettingsPreferencesController {
  _WatchSettingsController({
    InterfaceMode interfaceMode = InterfaceMode.automatic,
    bool useBuiltInKeyboard = true,
  }) : super(const FlutterSecureStorage()) {
    state = SettingsPreferences(
      loaded: true,
      interfaceMode: interfaceMode,
      useBuiltInKeyboard: useBuiltInKeyboard,
    );
  }

  @override
  Future<void> load() async {}
}

class _WatchTitleLanguageController extends TitleLanguagePreferenceController {
  _WatchTitleLanguageController(TitleLanguagePreference initial)
    : super(const FlutterSecureStorage()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _ScreenWatchPartyClient extends WatchPartyClient {
  _ScreenWatchPartyClient({this.role = WatchPartyRole.host})
    : super(baseUrl: 'https://tetotv.example', dio: Dio());

  final WatchPartyRole role;
  Completer<void>? creationGate;
  late final session = WatchPartySession(
    roomCode: '23456789',
    token: List.filled(43, 'a').join(),
    role: role,
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 6)),
    watchUrl: Uri.parse('https://tetotv.example/watch?room=23456789'),
  );
  List<WatchPartyParticipant> participants = const [];
  List<WatchPartyEvent> events = const [];
  WatchPartyMedia? media;
  WatchPartyMedia? preview;
  WatchPartyPublicIdentity? lastIdentity;

  @override
  void setPublicIdentity(WatchPartyPublicIdentity? identity) {
    super.setPublicIdentity(identity);
    lastIdentity = identity;
  }

  @override
  Future<WatchPartyCreated> create() async {
    await creationGate?.future;
    return WatchPartyCreated(session: session);
  }

  @override
  Future<WatchPartyJoined> join(String rawCode) async =>
      WatchPartyJoined(session: session, snapshot: await snapshot(session));

  @override
  Future<WatchPartySnapshot> snapshot(WatchPartySession session) async =>
      WatchPartySnapshot(
        roomCode: session.roomCode,
        role: session.role,
        revision: 0,
        playing: false,
        position: Duration.zero,
        effectiveAt: DateTime.now().toUtc(),
        serverTime: DateTime.now().toUtc(),
        participantCount: 1,
        readyCount: 0,
        participants: participants,
        events: events,
        media: media,
        previewMedia: preview,
        expiresAt: session.expiresAt,
      );

  @override
  Future<void> leave(WatchPartySession session) async {}
}

class _StaticTrackingAccountsController extends TrackingAccountsController {
  _StaticTrackingAccountsController(TrackingAccountsState initial)
    : super(
        _TrackingAccountsRef(),
        TrackingTokenService(const FlutterSecureStorage()),
      ) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _TrackingAccountsRef extends Fake implements Ref {}
