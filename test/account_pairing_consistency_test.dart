import 'dart:async';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/auth/data/all_debrid_pin_auth_client.dart';
import 'package:anime_tv/features/auth/data/real_debrid_oauth_client.dart';
import 'package:anime_tv/features/auth/data/torbox_device_auth_client.dart';
import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'package:anime_tv/features/auth/presentation/all_debrid_pairing_screen.dart';
import 'package:anime_tv/features/auth/presentation/premiumize_pairing_screen.dart';
import 'package:anime_tv/features/auth/presentation/real_debrid_pairing_screen.dart';
import 'package:anime_tv/features/auth/presentation/torbox_pairing_screen.dart';
import 'package:anime_tv/features/discord/application/discord_device_pairing_controller.dart';
import 'package:anime_tv/features/discord/data/discord_device_pairing_client.dart';
import 'package:anime_tv/features/discord/domain/discord_device_pairing.dart';
import 'package:anime_tv/features/discord/presentation/discord_device_pairing_screen.dart';
import 'package:anime_tv/features/settings/application/premiumize_settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/setup_sources_capture.dart';

final _palette = AppThemePalette.fromSeeds(
  background: const Color(0xFF071B2C),
  surface: const Color(0xFF12364A),
  accent: const Color(0xFF3CC8A8),
  primaryText: const Color(0xFFF4F9FF),
  mutedText: const Color(0xFF9BC0D1),
);

void main() {
  setUpAll(loadSetupCaptureFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final size in [
    const Size(320, 568),
    const Size(360, 740),
    const Size(800, 360),
    const Size(960, 540),
    const Size(1280, 720),
  ]) {
    testWidgets('pairing code/QR directional navigation and layout $size', (
      tester,
    ) async {
      _viewport(tester, size);
      final focus = AccountPairingFocus();
      addTearDown(focus.dispose);
      var backs = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          builder: (_, child) => RepaintBoundary(
            key: const ValueKey('pairing-default-preview'),
            child: child!,
          ),
          home: AccountPairingScaffold(
            title: 'Connect Real-Debrid',
            focus: focus,
            focusRevision: 'waiting',
            onBack: () => backs++,
            child: AccountPairingDevicePanel(
              providerName: 'Real-Debrid',
              code: 'ABCD1234EFGHI',
              verificationUri: Uri.parse('https://real-debrid.com/device'),
              displayUri: Uri.parse('https://real-debrid.com/device'),
              expiresAt: DateTime.now().add(const Duration(minutes: 15)),
              focus: focus,
              body: 'This screen updates automatically after approval.',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focus.back.hasFocus, isTrue);
      if (size.width == 360 || size.width == 1280) {
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('pairing-default-preview')),
          'account-pairing-default-${size.width.toInt()}',
        );
      }
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(focus.code.hasFocus, isTrue);
      if (size.width < 800) {
        await _key(tester, LogicalKeyboardKey.arrowDown);
        expect(focus.qr.hasFocus, isTrue);
        final qrRect = tester.getRect(find.byType(QrImageView));
        expect(qrRect.bottom, lessThanOrEqualTo(size.height));
        await _key(tester, LogicalKeyboardKey.arrowUp);
        expect(focus.code.hasFocus, isTrue);
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        expect(focus.back.hasFocus, isTrue);
      } else {
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        expect(focus.qr.hasFocus, isTrue);
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focus.code.hasFocus, isTrue);
        await _key(tester, LogicalKeyboardKey.arrowUp);
        expect(focus.back.hasFocus, isTrue);
      }
      expect(
        backs,
        0,
        reason: 'Moving focus must not activate Back or pairing.',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final size in [const Size(360, 740), const Size(1280, 720)]) {
    for (final provider in [
      'Discord',
      'Real-Debrid',
      'Premiumize',
      'TorBox',
      'AllDebrid',
    ]) {
      testWidgets('$provider shares branded themed pairing at $size', (
        tester,
      ) async {
        _viewport(tester, size);
        final premiumize = _PremiumizeController();
        final discord = DiscordDevicePairingController(
          _DiscordApi(),
          (_, _) async {},
        );
        final screen = switch (provider) {
          'Discord' => const DiscordDevicePairingScreen(),
          'Real-Debrid' => RealDebridPairingScreen(client: _RealDebridClient()),
          'Premiumize' => const PremiumizePairingScreen(),
          'TorBox' => TorBoxPairingScreen(
            client: _TorBoxClient(),
            diagnosticRecorder: (_) async {},
          ),
          _ => AllDebridPairingScreen(client: _AllDebridClient()),
        };
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              premiumizeSettingsControllerProvider.overrideWith(
                (_) => premiumize,
              ),
              discordDevicePairingControllerProvider.overrideWith(
                (_) => discord,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkFor(_palette),
              home: RepaintBoundary(
                key: const ValueKey('pairing-preview'),
                child: screen,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (provider == 'Discord') {
          expect(find.text('Discord age requirement'), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('discord-age-confirm')));
          await tester.pumpAndSettle();
        }
        expect(find.byType(AccountPairingScaffold), findsOneWidget);
        expect(find.byType(AccountPairingPanel), findsOneWidget);
        expect(
          tester
              .widget<AccountPairingPanel>(find.byType(AccountPairingPanel))
              .framed,
          isTrue,
          reason: 'Functional pairing codes and forms keep their panel.',
        );
        expect(find.text('Connect $provider'), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        final logo = tester
            .widgetList<Image>(find.byType(Image))
            .where(
              (image) =>
                  image.image is AssetImage &&
                  (image.image as AssetImage).assetName ==
                      'assets/branding/tetotv_icon.png',
            );
        expect(logo, hasLength(1));
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          _palette.background,
        );
        final panels = tester
            .widgetList<Container>(find.byType(Container))
            .map((widget) => widget.decoration)
            .whereType<BoxDecoration>();
        expect(
          panels.map((d) => d.color),
          contains(TetoBoxStyle.fill(_palette)),
        );
        if (provider != 'Premiumize') {
          final qr = tester.widget<QrImageView>(find.byType(QrImageView));
          expect(qr.backgroundColor, Colors.white);
          expect(qr.eyeStyle.color, Colors.black);
          expect(qr.dataModuleStyle.color, Colors.black);
        } else {
          expect(
            tester.widget<TvTextInput>(find.byType(TvTextInput)).obscureText,
            isTrue,
          );
          expect(
            premiumize.calls,
            0,
            reason: 'Opening a screen never submits credentials.',
          );
        }
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('pairing-preview')),
          'account-pairing-${provider.toLowerCase()}-${size.width.toInt()}',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        // Overrides not read by a screen are not constructed/disposed by Riverpod.
        if (provider != 'Premiumize') premiumize.dispose();
        if (provider != 'Discord') discord.dispose();
      });
    }
  }

  testWidgets(
    'expiry and success use the same panel and focus their next action',
    (tester) async {
      _viewport(tester, const Size(360, 640));
      final focus = AccountPairingFocus();
      addTearDown(focus.dispose);
      for (final (title, action) in [
        ('Code expired', 'New code'),
        ('TorBox connected', 'Done'),
      ]) {
        var actions = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: RepaintBoundary(
              key: const ValueKey('pairing-status-preview'),
              child: AccountPairingScaffold(
                title: 'Connect TorBox',
                focus: focus,
                focusRevision: title,
                focusAction: true,
                onBack: () {},
                child: AccountPairingStatusPanel(
                  focus: focus,
                  title: title,
                  body: action == 'Done'
                      ? 'Your API token is encrypted in the Android Keystore.'
                      : 'Create a new one-time code and try again.',
                  actionIcon: action == 'Done'
                      ? Icons.check_rounded
                      : Icons.refresh_rounded,
                  icon: title == 'Code expired'
                      ? Icons.timer_off_rounded
                      : Icons.check_circle_rounded,
                  actionLabel: action,
                  onAction: () => actions++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(focus.action.hasFocus, isTrue);
        final panel = find.byType(AccountPairingPanel);
        expect(tester.widget<AccountPairingPanel>(panel).framed, isFalse);
        expect(
          tester
              .widget<Container>(
                find
                    .descendant(of: panel, matching: find.byType(Container))
                    .first,
              )
              .decoration,
          isNull,
          reason: 'Expiry and success do not have an outer status box.',
        );
        await _key(tester, LogicalKeyboardKey.arrowUp);
        expect(focus.back.hasFocus, isTrue);
        await _key(tester, LogicalKeyboardKey.arrowDown);
        expect(focus.action.hasFocus, isTrue);
        await _key(tester, LogicalKeyboardKey.enter);
        expect(actions, 1);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('pairing-status-preview')),
          'account-pairing-${action == 'Done' ? 'success' : 'expired'}-360',
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final provider in ['TorBox', 'AllDebrid']) {
    testWidgets('$provider expiry requests a new code only on selection', (
      tester,
    ) async {
      _viewport(tester, const Size(1280, 720));
      final torBox = _TorBoxClient(expiredFirst: true);
      final allDebrid = _AllDebridClient(expiredFirst: true);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: provider == 'TorBox'
                ? TorBoxPairingScreen(
                    client: torBox,
                    diagnosticRecorder: (_) async {},
                  )
                : AllDebridPairingScreen(client: allDebrid),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Code expired'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(provider == 'TorBox' ? torBox.starts : allDebrid.starts, 1);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(provider == 'TorBox' ? torBox.starts : allDebrid.starts, 2);
      expect(find.text('WAITING FOR APPROVAL'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Premiumize validates once, allows correction, then clears the input',
    (tester) async {
      _viewport(tester, const Size(1280, 720));
      final controller = _PremiumizeController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            premiumizeSettingsControllerProvider.overrideWith(
              (_) => controller,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const PremiumizePairingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final input = tester.widget<TvTextInput>(find.byType(TvTextInput));
      input.controller.text = 'first-test-key';
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(input.focusNode!.hasFocus, isTrue);
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(controller.calls, 1);
      expect(find.text('Validating…'), findsWidgets);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'account-pairing.action',
      );
      controller.finish(false);
      await tester.pumpAndSettle();
      expect(find.text('Check your API key and try again.'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.arrowUp);
      expect(input.focusNode!.hasFocus, isTrue);
      input.controller.text = 'replacement-test-key';
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(controller.calls, 2);
      controller.finish(true);
      await tester.pumpAndSettle();
      expect(find.text('Premiumize connected'), findsOneWidget);
      expect(input.controller.text, isEmpty);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'account-pairing.action',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('large type and loading/error states fit a short phone', (
    tester,
  ) async {
    _viewport(tester, const Size(320, 568));
    final focus = AccountPairingFocus();
    addTearDown(focus.dispose);
    for (final loading in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: AccountPairingScaffold(
            title: 'Connect Real-Debrid',
            focus: focus,
            focusRevision: loading,
            focusAction: !loading,
            onBack: () {},
            child: AccountPairingStatusPanel(
              focus: focus,
              title: loading ? 'Creating a one-time code' : 'Could not connect',
              body: loading
                  ? 'Connecting securely to Real-Debrid…'
                  : 'Check the internet connection, then create a new code.',
              busy: loading,
              error: !loading,
              actionLabel: loading ? null : 'Try again',
              onAction: loading ? null : () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(loading ? focus.back.hasFocus : focus.action.hasFocus, isTrue);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

class _RealDebridClient extends RealDebridOAuthClient {
  @override
  Future<RealDebridDeviceSession> startDeviceAuthorization() async =>
      RealDebridDeviceSession(
        deviceCode: 'private-device-proof',
        userCode: 'ABCD1234EFGHI',
        verificationUrl: Uri.parse('https://real-debrid.com/device'),
        interval: const Duration(hours: 1),
        expiresAt: DateTime.now().add(const Duration(hours: 2)),
      );
  @override
  Future<RealDebridOAuthCredentials?> pollCredentials(
    RealDebridDeviceSession session,
  ) async => null;
}

class _TorBoxClient extends TorBoxDeviceAuthClient {
  _TorBoxClient({this.expiredFirst = false});
  final bool expiredFirst;
  int starts = 0;
  @override
  Future<TorBoxDeviceSession> start() async {
    starts++;
    return TorBoxDeviceSession(
      deviceCode: 'private-device-proof',
      userCode: 'TETO-1234',
      verificationUrl: Uri.parse('https://torbox.app/link?code=TETO-1234'),
      friendlyVerificationUrl: Uri.parse('https://torbox.app/link'),
      interval: expiredFirst && starts == 1
          ? const Duration(seconds: 1)
          : const Duration(hours: 1),
      expiresAt: expiredFirst && starts == 1
          ? DateTime.now().subtract(const Duration(seconds: 1))
          : DateTime.now().add(const Duration(hours: 2)),
    );
  }

  @override
  Future<String?> poll(TorBoxDeviceSession session) async => null;
}

class _AllDebridClient extends AllDebridPinAuthClient {
  _AllDebridClient({this.expiredFirst = false});
  final bool expiredFirst;
  int starts = 0;
  @override
  Future<AllDebridPinSession> start() async {
    starts++;
    return AllDebridPinSession(
      pin: 'TETO',
      check: 'private-check-proof',
      verificationUrl: Uri.parse('https://alldebrid.com/pin'),
      expiresAt: expiredFirst && starts == 1
          ? DateTime.now().subtract(const Duration(seconds: 1))
          : DateTime.now().add(const Duration(hours: 2)),
    );
  }

  @override
  Future<String?> poll(AllDebridPinSession session) async => null;
}

class _DiscordApi implements DiscordDevicePairingApi {
  @override
  Future<DiscordDevicePairingSession> createSession() async =>
      DiscordDevicePairingSession(
        pairingId: 'test',
        deviceCode: 'private-device-proof',
        userCode: 'ABCD-EFGH',
        verificationUri: Uri.parse('https://discord.com/activate'),
        verificationUriComplete: Uri.parse(
          'https://discord.com/activate?user_code=ABCD-EFGH',
        ),
        pollInterval: const Duration(hours: 1),
        expiresAt: DateTime.now().add(const Duration(hours: 2)),
      );
  @override
  Future<DiscordDevicePairingPollResult> poll(
    DiscordDevicePairingSession session,
  ) async => const DiscordDevicePairingPollResult(
    status: DiscordDevicePairingPollStatus.pending,
  );
  @override
  Future<void> cancel(DiscordDevicePairingSession session) async {}
}

class _PremiumizeController extends PremiumizeSettingsController {
  _PremiumizeController()
    : super(
        const FlutterSecureStorage(),
        (_) => throw StateError('No network in UI tests.'),
      );
  int calls = 0;
  Completer<bool>? _pending;
  @override
  Future<void> load() async {}
  @override
  Future<bool> saveAndValidate(String token) async {
    calls++;
    state = const PremiumizeSettingsState(isLoading: true);
    _pending = Completer<bool>();
    final result = await _pending!.future;
    state = PremiumizeSettingsState(
      hasSavedToken: result,
      errorMessage: result ? null : 'Check your API key and try again.',
    );
    return result;
  }

  void finish(bool result) => _pending!.complete(result);
}
