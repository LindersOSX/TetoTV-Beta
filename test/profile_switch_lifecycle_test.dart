import 'dart:async';

import 'package:anime_tv/features/auth/application/tracking_token_service.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/local_profiles_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _selected = StoredTrackingProfile(
  id: 'mal-selected',
  provider: TrackingProvider.myAnimeList,
  username: 'Selected',
);
const _menuRow = ValueKey('main-nav-switch-profile-myanimelist-mal-selected');

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final delayedStage in ['tracker', 'local']) {
    testWidgets(
      'profile switch completes after header disposal during $delayedStage change',
      (tester) async {
        final pending = Completer<bool>();
        final accounts = _Accounts(
          switchResult: delayedStage == 'tracker' ? pending.future : null,
        );
        final locals = _Locals(
          clearResult: delayedStage == 'local' ? pending.future : null,
        );
        final settings = _Settings();
        final visible = ValueNotifier(true);
        addTearDown(visible.dispose);
        await _pump(tester, visible, accounts, locals, settings);
        await tester.tap(
          find.byKey(const ValueKey('main-nav-profile-summary')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(_menuRow));
        await tester.pumpAndSettle();
        expect(accounts.switches, 1);

        visible.value = false;
        await tester.pumpAndSettle();
        expect(find.byType(TetoProfileSwitcher), findsNothing);
        pending.complete(true);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(locals.clears, 1);
        expect(settings.selected, TrackingProvider.myAnimeList);
      },
    );
  }

  testWidgets('abandoned profile menu cannot act on a disposed header', (
    tester,
  ) async {
    final accounts = _Accounts();
    final locals = _Locals();
    final settings = _Settings();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await _pump(tester, visible, accounts, locals, settings);
    await tester.tap(find.byKey(const ValueKey('main-nav-profile-summary')));
    await tester.pumpAndSettle();
    visible.value = false;
    await tester.pumpAndSettle();
    // The root dialog outlives the header which opened it.
    expect(find.byType(TetoProfileSwitcher), findsNothing);
    await tester.tap(find.byKey(_menuRow));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(accounts.switches, 0);
    expect(locals.clears, 0);
    expect(settings.selected, isNull);
  });
}

Future<void> _pump(
  WidgetTester tester,
  ValueNotifier<bool> visible,
  _Accounts accounts,
  _Locals locals,
  _Settings settings,
) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        trackingAccountsControllerProvider.overrideWith((_) => accounts),
        localProfilesControllerProvider.overrideWith((_) => locals),
        settingsPreferencesProvider.overrideWith((_) => settings),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: visible,
            builder: (_, show, _) => show
                ? const TetoProfileSwitcher(preferences: SettingsPreferences())
                : const Text('Header removed'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Accounts extends TrackingAccountsController {
  _Accounts({this.switchResult})
    : super(_UnusedRef(), TrackingTokenService(const FlutterSecureStorage())) {
    state = const TrackingAccountsState(
      profiles: {
        TrackingProvider.anilist: TrackingAccountProfile(
          provider: TrackingProvider.anilist,
          username: 'Current',
        ),
      },
      savedProfiles: {
        TrackingProvider.myAnimeList: [_selected],
      },
    );
  }

  final Future<bool>? switchResult;
  int switches = 0;

  @override
  Future<void> load() async {}

  @override
  Future<bool> switchProfile(StoredTrackingProfile profile) async {
    switches++;
    return await (switchResult ?? Future.value(true));
  }
}

class _Locals extends LocalProfilesController {
  _Locals({this.clearResult})
    : super(LocalProfileService(const FlutterSecureStorage()));

  final Future<bool>? clearResult;
  int clears = 0;

  @override
  Future<bool> clearSelection() async {
    clears++;
    return await (clearResult ?? Future.value(true));
  }
}

class _Settings extends SettingsPreferencesController {
  _Settings() : super(const FlutterSecureStorage());

  TrackingProvider? selected;

  @override
  Future<void> load() async {}

  @override
  Future<void> setTrackingProvider(TrackingProvider value) async {
    selected = value;
  }
}

class _UnusedRef extends Fake implements Ref {}
