import 'dart:async';
import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/settings/presentation/setup_credential_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';

import 'support/setup_sources_capture.dart';

void main() {
  setUpAll(loadSetupCaptureFonts);
  for (final (size, locale) in [
    (const Size(960, 540), const Locale('en')),
    (const Size(390, 844), const Locale('en')),
    (const Size(960, 540), const Locale('de')),
  ]) {
    testWidgets(
      'Kitsu manual session fields fit and traverse at $size $locale',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            child: RepaintBoundary(
              key: const ValueKey('kitsu-capture'),
              child: MaterialApp(
                theme: AppTheme.dark,
                locale: locale,
                supportedLocales: TetoLocalizations.supportedLocales,
                localizationsDelegates: const [
                  TetoLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => showTetoDialog<bool>(
                        context: context,
                        blurBackground: false,
                        builder: (_) => SetupCredentialDialog(
                          providerName: 'Kitsu',
                          tracking: true,
                          onConnect: (_) async => false,
                          onConnectSession: (_, _, _) async => false,
                        ),
                      ),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        for (final focusLabel in [
          'setup.credential.refresh',
          'setup.credential.expiry',
          'setup.credential.connect',
        ]) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
          expect(FocusManager.instance.primaryFocus?.debugLabel, focusLabel);
        }
        final dialogContext = tester.element(
          find.byType(SetupCredentialDialog),
        );
        expect(
          find.text(dialogContext.tr('Connect')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('kitsu-capture')),
          'manual-kitsu-${size.width.toInt()}-${locale.languageCode}',
        );
        await tester.tap(find.text(dialogContext.tr('Cancel')));
        await tester.pumpAndSettle();
        expect(find.byType(SetupCredentialDialog), findsNothing);
      },
    );
  }
  for (final provider in [
    TrackingProvider.anilist,
    TrackingProvider.myAnimeList,
    TrackingProvider.kitsu,
  ]) {
    testWidgets('manual ${provider.name} validates before replacing a token', (
      tester,
    ) async {
      const storage = FlutterSecureStorage();
      FlutterSecureStorage.setMockInitialValues({
        provider.tokenStorageKey: 'previous-account-token',
      });
      var verifiedBeforeSave = false;
      var requests = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) async {
              requests++;
              final credential = request.headers['Authorization'];
              if (credential == 'Bearer invalid-fixture') {
                handler.reject(
                  DioException(
                    requestOptions: request,
                    type: DioExceptionType.badResponse,
                    response: Response<void>(
                      requestOptions: request,
                      statusCode: 401,
                    ),
                  ),
                );
                return;
              }
              expect(credential, 'Bearer verified-fixture');
              if (!verifiedBeforeSave) {
                expect(
                  await storage.read(key: provider.tokenStorageKey),
                  'previous-account-token',
                );
                verifiedBeforeSave = true;
              }
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: request,
                  statusCode: 200,
                  data: switch (provider) {
                    TrackingProvider.anilist => {
                      'data': {
                        'Viewer': {'name': 'FixtureUser'},
                      },
                    },
                    TrackingProvider.myAnimeList => {'name': 'FixtureUser'},
                    TrackingProvider.kitsu => {
                      'data': [
                        {
                          'id': '42',
                          'attributes': {'name': 'FixtureUser'},
                        },
                      ],
                    },
                    TrackingProvider.simkl => throw UnimplementedError(),
                  },
                ),
              );
            },
          ),
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trackingAccountsControllerProvider.overrideWith(
              (ref) => TrackingAccountsController(
                ref,
                TrackingTokenService(storage),
                dio: dio,
              ),
            ),
          ],
          child: RepaintBoundary(
            key: const ValueKey('tracking-test-capture'),
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () =>
                        showSetupTrackingTokenDialog(context, provider),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('setup-credential-input')),
      );
      if (provider == TrackingProvider.kitsu) {
        input.controller.text = 'verified-fixture';
        await tester.pump();
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(requests, 0);
        expect(
          await storage.read(key: provider.tokenStorageKey),
          'previous-account-token',
        );
        final refresh = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('setup-credential-refresh')),
        );
        final expiry = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('setup-credential-expiry')),
        );
        refresh.controller.text = ' fixture-refresh ';
        expiry.controller.text = DateTime.now()
            .toUtc()
            .subtract(const Duration(days: 1))
            .toIso8601String();
        await tester.pump();
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(requests, 0);
        expiry.controller.text = DateTime.now()
            .toUtc()
            .add(const Duration(days: 30))
            .toIso8601String();
        await captureSetupSourcesWidget(
          tester,
          find.byKey(const ValueKey('tracking-test-capture')),
          'manual-kitsu-800',
        );
      }
      input.controller.text = 'invalid-fixture';
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(find.byType(SetupCredentialDialog), findsOneWidget);
      expect(
        await storage.read(key: provider.tokenStorageKey),
        'previous-account-token',
      );
      expect(verifiedBeforeSave, isFalse);
      if (provider == TrackingProvider.kitsu) {
        final refresh = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('setup-credential-refresh')),
        );
        final expiry = tester.widget<TvTextInput>(
          find.byKey(const ValueKey('setup-credential-expiry')),
        );
        expect(refresh.obscureText, isTrue);
        refresh.controller.text = ' fixture-refresh ';
        expiry.controller.text = DateTime.now()
            .toUtc()
            .add(const Duration(days: 30))
            .toIso8601String();
      }
      input.controller.text = ' verified-fixture ';
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(verifiedBeforeSave, isTrue);
      expect(requests, 3); // Rejected, verified without saving, then refreshed.
      expect(
        await storage.read(key: provider.tokenStorageKey),
        'verified-fixture',
      );
      expect(find.byType(SetupCredentialDialog), findsNothing);
      final accounts = ProviderScope.containerOf(
        tester.element(find.text('Open')),
      ).read(trackingAccountsControllerProvider);
      expect(accounts.usernames[provider], 'FixtureUser');
      if (provider == TrackingProvider.kitsu) {
        expect(
          await storage.read(key: provider.refreshTokenStorageKey),
          'fixture-refresh',
        );
        expect(
          await storage.read(key: provider.expiresAtStorageKey),
          isNotNull,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
  for (final size in [const Size(960, 540), const Size(390, 844)]) {
    testWidgets('manual credential validation stays private and fits $size', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      final gate = Completer<bool>();
      await tester.pumpWidget(
        ProviderScope(
          child: RepaintBoundary(
            key: const ValueKey('credential-test-capture'),
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showTetoDialog<bool>(
                      context: context,
                      builder: (_) => SetupCredentialDialog(
                        providerName: 'AniList',
                        tracking: true,
                        onConnect: (value) {
                          expect(value, 'secret-fixture');
                          calls++;
                          return calls == 1
                              ? gate.future
                              : Future.error(
                                  StateError(
                                    'secret-fixture https://private.invalid',
                                  ),
                                );
                        },
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await captureSetupSourcesWidget(
        tester,
        find.byKey(const ValueKey('credential-test-capture')),
        'manual-credential-${size.width.toInt()}',
      );
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(
        find.text('Enter a valid API key or access token.'),
        findsOneWidget,
      );
      final input = tester.widget<TvTextInput>(
        find.byKey(const ValueKey('setup-credential-input')),
      );
      expect(input.obscureText, isTrue);
      input.controller.text = '  secret-fixture  ';
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(calls, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SetupCredentialDialog), findsOneWidget);
      gate.complete(false);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not verify this credential. Check it and try again, or connect by QR.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.textContaining('private.invalid'), findsNothing);
      expect(find.textContaining('secret-fixture'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(input.controller.value.text, isEmpty);
      expect(find.byType(SetupCredentialDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
