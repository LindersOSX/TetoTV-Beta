import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/desktop/desktop_mode.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'dart:async';

import 'package:anime_tv/core/preferences/title_language_preference.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/tv/tv_navigation.dart';
import 'package:anime_tv/core/widgets/network_artwork.dart';
import 'package:anime_tv/core/widgets/teto_top_level_shell.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/home/presentation/main_navigation_bar.dart';
import 'package:anime_tv/features/settings/application/display_preferences_controller.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_media_follower.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_public_identity_provider.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:anime_tv/features/watch_together/presentation/watch_party_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class WatchTogetherScreen extends ConsumerStatefulWidget {
  const WatchTogetherScreen({
    this.initialRoomCode,
    this.autofocusNavigation = false,
    super.key,
  });

  final String? initialRoomCode;
  final bool autofocusNavigation;

  @override
  ConsumerState<WatchTogetherScreen> createState() =>
      _WatchTogetherScreenState();
}

class _WatchTogetherScreenState extends ConsumerState<WatchTogetherScreen> {
  final _createFocus = FocusNode(debugLabel: 'watch-together.create');
  final _roomCodeFocus = FocusNode(debugLabel: 'watch-together.room-code');
  final _joinFocus = FocusNode(debugLabel: 'watch-together.join');
  final _copyFocus = FocusNode(debugLabel: 'watch-together.copy');
  final _watchFocus = FocusNode(debugLabel: 'watch-together.watch');
  final _leaveFocus = FocusNode(debugLabel: 'watch-together.leave');
  final _classicNavigationFocus = FocusNode(
    debugLabel: 'watch-together.navigation',
  );
  final _contentScope = FocusScopeNode(debugLabel: 'watch-together.content');
  final _pageScroll = ScrollController();
  late final TextEditingController _roomCodeController;

  @override
  void initState() {
    super.initState();
    _roomCodeController = TextEditingController(text: widget.initialRoomCode);
    if (!widget.autofocusNavigation) _focusContentAfterLayout();
  }

  @override
  void dispose() {
    _createFocus.dispose();
    _roomCodeFocus.dispose();
    _joinFocus.dispose();
    _copyFocus.dispose();
    _watchFocus.dispose();
    _leaveFocus.dispose();
    _classicNavigationFocus.dispose();
    _contentScope.dispose();
    _pageScroll.dispose();
    _roomCodeController.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    await ref
        .read(watchPartyControllerProvider.notifier)
        .join(_roomCodeController.text);
  }

  void _focusContentAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final target = ref.read(watchPartyControllerProvider).isActive
          ? _copyFocus
          : _createFocus;
      if (_pageScroll.hasClients) _pageScroll.jumpTo(0);
      if (target.context?.mounted == true) target.requestFocus();
    });
  }

  void _openHostEpisode(WatchPartyMedia media) {
    if (!media.isCatalogEpisode) return;
    context.push(watchPartyCatalogFollowLocation(media));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<
      bool
    >(watchPartyControllerProvider.select((state) => state.isActive), (
      previous,
      active,
    ) {
      // Lobby/room controls replace one another after an asynchronous request.
      // Keep that focus handoff inside this page, not in the sidebar's history.
      // Polling or a request completed after the user left must not steal focus.
      if (previous != active && _contentScope.hasFocus) {
        _focusContentAfterLayout();
      }
    });
    final preferences = ref.watch(settingsPreferencesProvider);
    final titlePreference = ref.watch(titleLanguagePreferenceProvider);
    final party = ref.watch(watchPartyControllerProvider);
    final publicIdentity = ref.watch(watchPartyPublicIdentityProvider);
    ref.read(watchPartyClientProvider).setPublicIdentity(publicIdentity);
    final screen = Stack(
      fit: StackFit.expand,
      children: [
        TetoTopLevelShell(
          preferences: preferences,
          activeDestination: TopNavigationDestination.watchTogether,
          firstContentFocusNode: party.isActive ? _copyFocus : _createFocus,
          autofocusRail: widget.autofocusNavigation,
          fallbackContentFocusNode: party.isActive
              ? _leaveFocus
              : _roomCodeFocus,
          builder: (context, layout) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!layout.usesPersistentNavigation)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Focus(
                    canRequestFocus: false,
                    onKeyEvent: (_, event) {
                      if (event.logicalKey != LogicalKeyboardKey.arrowDown) {
                        return KeyEventResult.ignored;
                      }
                      if (event is KeyDownEvent || event is KeyRepeatEvent) {
                        final target = party.isActive
                            ? _copyFocus
                            : _createFocus;
                        if (target.context != null) target.requestFocus();
                      }
                      return KeyEventResult.handled;
                    },
                    child: MainNavigationBar(
                      active: MainNavigationDestination.watchTogether,
                      preferences: preferences,
                      activeFocusNode: _classicNavigationFocus,
                      onActivePressed: () {
                        final target = party.isActive
                            ? _copyFocus
                            : _createFocus;
                        if (target.context != null) target.requestFocus();
                      },
                    ),
                  ),
                ),
              Expanded(
                child: FocusScope(
                  node: _contentScope,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final boundedRoom =
                          party.isActive &&
                          layout.usesTvRail &&
                          constraints.maxWidth >= 720 &&
                          constraints.maxHeight >= 340 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 17.5;
                      final card = !party.isActive
                          ? _LobbyCard(
                              state: party,
                              roomCodeController: _roomCodeController,
                              createFocus: _createFocus,
                              roomCodeFocus: _roomCodeFocus,
                              joinFocus: _joinFocus,
                              onCreate: () => unawaited(
                                ref
                                    .read(watchPartyControllerProvider.notifier)
                                    .create(),
                              ),
                              onJoin: () => unawaited(_join()),
                              onLeftEdge: layout.usesPersistentNavigation
                                  ? layout.focusRail
                                  : _classicNavigationFocus.requestFocus,
                            )
                          : _ActivePartyCard(
                              bounded: boundedRoom,
                              state: party,
                              titlePreference: titlePreference,
                              copyFocus: _copyFocus,
                              watchFocus: _watchFocus,
                              leaveFocus: _leaveFocus,
                              onLeftEdge: layout.usesPersistentNavigation
                                  ? layout.focusRail
                                  : _classicNavigationFocus.requestFocus,
                              onWatch: party.snapshot?.media == null
                                  ? null
                                  : () => _openHostEpisode(
                                      party.snapshot!.media!,
                                    ),
                              onLeave: () => unawaited(
                                ref
                                    .read(watchPartyControllerProvider.notifier)
                                    .leave(),
                              ),
                            );
                      final heading = <Widget>[
                        Text(
                          context.tr("Watch Party"),
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontSize: boundedRoom ? 26 : null,
                              ),
                        ),
                        if (!party.isActive) ...[
                          const SizedBox(height: 6),
                          Text(
                            context.tr(
                              "Everyone uses their own TetoTV source or local video. Playback timing, public show identity, and a privacy-preserving source hint are synchronized; stream URLs and credentials stay on each device.",
                            ),
                            style: TextStyle(
                              color: context.appPalette.mutedText,
                              fontSize: boundedRoom ? 13 : null,
                            ),
                          ),
                        ],
                        SizedBox(height: boundedRoom ? 16 : 20),
                      ];
                      if (boundedRoom) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...heading,
                            Expanded(child: card),
                          ],
                        );
                      }
                      return SingleChildScrollView(
                        key: const ValueKey('watch-together-page-scroll'),
                        controller: _pageScroll,
                        padding: layout.usesSideNavigation
                            ? EdgeInsets.zero
                            : const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...heading,
                              card,
                              if (!party.isActive && party.message != null) ...[
                                const SizedBox(height: 14),
                                _PartyMessage(message: party.message!),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return PlatformCapabilities.windows
        ? DesktopInteractionScope(
            enabled: true,
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(visualDensity: VisualDensity.compact),
              child: screen,
            ),
          )
        : screen;
  }
}

class _PartyMessage extends StatelessWidget {
  const _PartyMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Text(
    context.tr(message),
    key: const ValueKey('watch-together-message'),
    style: TextStyle(color: context.appPalette.accentBright),
  );
}

class _LobbyCard extends StatelessWidget {
  const _LobbyCard({
    required this.state,
    required this.roomCodeController,
    required this.createFocus,
    required this.roomCodeFocus,
    required this.joinFocus,
    required this.onCreate,
    required this.onJoin,
    required this.onLeftEdge,
  });

  final WatchPartyState state;
  final TextEditingController roomCodeController;
  final FocusNode createFocus;
  final FocusNode roomCodeFocus;
  final FocusNode joinFocus;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final VoidCallback onLeftEdge;

  @override
  Widget build(BuildContext context) => _PartyPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr("Start a room or enter a code"),
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _PartyButton(
              key: const ValueKey('watch-together-create'),
              focusNode: createFocus,
              icon: Icons.groups_rounded,
              label: state.isBusy
                  ? context.tr("Starting…")
                  : context.tr("Create room"),
              onPressed: state.isBusy ? null : onCreate,
              onLeft: onLeftEdge,
            ),
            SizedBox(
              width: 230,
              child: TvTextInput(
                key: const ValueKey('watch-together-code-input'),
                controller: roomCodeController,
                focusNode: roomCodeFocus,
                autofocus: false,
                labelText: context.tr("Room code"),
                keyboardTitle: context.tr("Enter Watch Party room code"),
                hintText: '123456',
                keyboardType: TextInputType.number,
                numericOnly: true,
                maxLength: 8,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onExitLeft: createFocus.requestFocus,
                onExitUp: createFocus.requestFocus,
                onExitRight: joinFocus.requestFocus,
                onExitDown: joinFocus.requestFocus,
                onSubmitted: (_) => onJoin(),
              ),
            ),
            _PartyButton(
              key: const ValueKey('watch-together-join'),
              focusNode: joinFocus,
              icon: Icons.login_rounded,
              label: state.isBusy
                  ? context.tr("Joining…")
                  : context.tr("Join room"),
              onPressed: state.isBusy ? null : onJoin,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          context.tr(
            "Rooms expire automatically. TetoTV never sends stream URLs, server tokens, headers, magnets, or video data to the room service.",
          ),
          style: TextStyle(color: context.appPalette.mutedText, fontSize: 12),
        ),
      ],
    ),
  );
}

class _ActivePartyCard extends StatefulWidget {
  const _ActivePartyCard({
    required this.bounded,
    required this.state,
    required this.titlePreference,
    required this.copyFocus,
    required this.watchFocus,
    required this.leaveFocus,
    required this.onLeftEdge,
    required this.onWatch,
    required this.onLeave,
  });

  final bool bounded;
  final WatchPartyState state;
  final TitleLanguagePreference titlePreference;
  final FocusNode copyFocus;
  final FocusNode watchFocus;
  final FocusNode leaveFocus;
  final VoidCallback onLeftEdge;
  final VoidCallback? onWatch;
  final VoidCallback onLeave;

  @override
  State<_ActivePartyCard> createState() => _ActivePartyCardState();
}

class _ActivePartyCardState extends State<_ActivePartyCard> {
  final _detailsFocus = FocusNode(debugLabel: 'watch-together.details');
  final _detailsScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _detailsFocus.addListener(_detailsFocusChanged);
  }

  @override
  void dispose() {
    _detailsFocus.dispose();
    _detailsScroll.dispose();
    super.dispose();
  }

  void _detailsFocusChanged() {
    if (mounted) setState(() {});
  }

  void _focusAction(FocusNode node) {
    if (widget.bounded) {
      node.requestFocus();
    } else {
      requestTvFocusAndReveal(node);
    }
  }

  KeyEventResult _handleDetailsKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (event is KeyDownEvent) _focusAction(widget.copyFocus);
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final position = _detailsScroll.hasClients
        ? _detailsScroll.position
        : Scrollable.maybeOf(_detailsFocus.context!)?.position;
    if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
        position != null) {
      final down = key == LogicalKeyboardKey.arrowDown;
      if (!down && position.pixels <= 1) {
        _focusAction(widget.copyFocus);
      } else {
        position.jumpTo(
          (position.pixels + (down ? 120 : -120)).clamp(
            0.0,
            position.maxScrollExtent,
          ),
        );
      }
    }
    return KeyEventResult.handled;
  }

  void _focusDetails() {
    _detailsFocus.requestFocus();
    if (!widget.bounded && _detailsFocus.context != null) {
      unawaited(
        Scrollable.ensureVisible(
          _detailsFocus.context!,
          duration: const Duration(milliseconds: 150),
          alignment: 0,
        ),
      );
    }
  }

  Widget _watchButton(BuildContext context) => _PartyButton(
    key: const ValueKey('watch-together-watch'),
    focusNode: widget.watchFocus,
    icon: Icons.play_arrow_rounded,
    label: context.tr("Open this episode"),
    onPressed: widget.onWatch,
    onLeft: () => _focusAction(widget.copyFocus),
    onRight: () => _focusAction(widget.leaveFocus),
    onUp: () => _focusAction(widget.copyFocus),
    onDown: _focusDetails,
  );

  Widget _actions(BuildContext context, {required bool canWatch}) {
    final onDown = canWatch
        ? () => _focusAction(widget.watchFocus)
        : _focusDetails;
    final copy = _PartyButton(
      key: const ValueKey('watch-together-copy'),
      focusNode: widget.copyFocus,
      icon: Icons.copy_rounded,
      label: context.tr("Copy code"),
      onLeft: widget.onLeftEdge,
      onRight: () => _focusAction(widget.leaveFocus),
      blockUp: true,
      onDown: onDown,
      onPressed: () async {
        await Clipboard.setData(
          ClipboardData(text: widget.state.session!.roomCode),
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr("Room code copied."))),
          );
        }
      },
    );
    final leave = _PartyButton(
      key: const ValueKey('watch-together-leave'),
      focusNode: widget.leaveFocus,
      icon: Icons.logout_rounded,
      label: widget.state.isHost
          ? context.tr("End party")
          : context.tr("Leave party"),
      onPressed: widget.onLeave,
      onLeft: () => _focusAction(widget.copyFocus),
      blockUp: true,
      onDown: onDown,
    );
    if (widget.bounded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: copy),
          const SizedBox(width: 10),
          Expanded(child: leave),
        ],
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [copy, leave, if (canWatch) _watchButton(context)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final session = state.session!;
    final snapshot = state.snapshot;
    final media = snapshot?.media;
    final canWatch = !state.isHost && media?.isCatalogEpisode == true;
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          state.isHost ? context.tr("HOSTING") : context.tr("JOINED"),
          style: TextStyle(
            color: context.appPalette.accentBright,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              session.roomCode,
              key: const ValueKey('watch-together-room-code'),
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontSize: PlatformCapabilities.windows ? 28 : 40,
                height: 1.2,
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.tr('{count} people in this room', {
            'count': watchPartyViewerCount(state),
          }),
          style: TextStyle(color: context.appPalette.mutedText),
        ),
        const SizedBox(height: 18),
        _actions(context, canWatch: canWatch),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        WatchPartyMediaCard(
          media: state.roomDisplayMedia,
          titlePreference: widget.titlePreference,
        ),
        if (media != null ||
            state.connection != WatchPartyConnection.connected) ...[
          const SizedBox(height: 12),
          WatchPartyHealthPanel(state: state, compact: true),
        ],
        if (snapshot != null && snapshot.participants.isNotEmpty) ...[
          const SizedBox(height: 16),
          _ParticipantRoster(
            participants: snapshot.participants,
            showReadiness: media != null,
          ),
        ],
        if (state.message != null &&
            !const {
              'Room created. Share the code, then start an episode.',
              'Joined. Waiting for the host to choose an episode.',
              'Joined. Open the host episode when you are ready.',
            }.contains(state.message)) ...[
          const SizedBox(height: 14),
          _PartyMessage(message: state.message!),
        ],
      ],
    );
    final detailsViewport = Focus(
      focusNode: _detailsFocus,
      onKeyEvent: _handleDetailsKey,
      child: AnimatedContainer(
        key: const ValueKey('watch-together-details-viewport'),
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _detailsFocus.hasFocus
                ? context.appPalette.accentBright
                : Colors.transparent,
            width: 2,
          ),
        ),
        padding: const EdgeInsets.all(6),
        child: widget.bounded
            // This is not the page viewport: scrolling room details must not
            // hide the shell's fixed header or change its focus targets.
            ? NotificationListener<ScrollNotification>(
                onNotification: (_) => true,
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) => true,
                  child: Scrollbar(
                    controller: _detailsScroll,
                    thumbVisibility: false,
                    child: SingleChildScrollView(
                      controller: _detailsScroll,
                      padding: const EdgeInsets.only(right: 12),
                      child: details,
                    ),
                  ),
                ),
              )
            : details,
      ),
    );
    return _PartyPanel(
      padding: widget.bounded ? 20 : 22,
      child: widget.bounded
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: controls),
                const SizedBox(width: 24),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (canWatch) ...[
                        _watchButton(context),
                        const SizedBox(height: 10),
                      ],
                      Expanded(child: detailsViewport),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [controls, const SizedBox(height: 20), detailsViewport],
            ),
    );
  }
}

class _ParticipantRoster extends StatelessWidget {
  const _ParticipantRoster({
    required this.participants,
    required this.showReadiness,
  });

  final List<WatchPartyParticipant> participants;
  final bool showReadiness;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.tr("People in this room"),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var index = 0; index < participants.length; index++)
          _ParticipantChip(
            key: ValueKey('watch-together-participant-$index'),
            participant: participants[index],
            showReadiness: showReadiness,
          ),
      ],
    ),
  );
}

class _ParticipantChip extends StatelessWidget {
  const _ParticipantChip({
    required this.participant,
    required this.showReadiness,
    super.key,
  });

  final WatchPartyParticipant participant;
  final bool showReadiness;

  @override
  Widget build(BuildContext context) {
    final role = context.tr(
      participant.role == WatchPartyRole.host ? 'Host' : 'Guest',
    );
    final readiness = context.tr(participant.ready ? 'Ready' : 'Not ready');
    return Semantics(
      label: showReadiness
          ? '${participant.displayName}, $role, $readiness'
          : '${participant.displayName}, $role',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.appPalette.selectableSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: context.appPalette.primaryText.withValues(alpha: .12),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 6, 12, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 36,
                child: ClipOval(
                  child: participant.avatarUrl == null
                      ? ColoredBox(
                          color: context.appPalette.accent.withValues(
                            alpha: .22,
                          ),
                          child: Center(
                            child: Text(
                              _participantInitials(participant.displayName),
                              style: TextStyle(
                                color: context.appPalette.accentBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        )
                      : NetworkArtwork(
                          url: participant.avatarUrl,
                          icon: Icons.person_rounded,
                          cacheWidth: 96,
                        ),
                ),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Text(
                        participant.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showReadiness) ...[
                          Icon(
                            participant.ready
                                ? Icons.check_circle_outline_rounded
                                : Icons.hourglass_top_rounded,
                            size: 13,
                            color: context.appPalette.accentBright,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            showReadiness ? '$role • $readiness' : role,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.appPalette.mutedText,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _participantInitials(String value) {
  final words = value.trim().split(RegExp(r'\s+')).take(2);
  final initials = words
      .where((word) => word.isNotEmpty)
      .map((word) => String.fromCharCode(word.runes.first))
      .join()
      .toUpperCase();
  return initials.isEmpty ? '?' : initials;
}

class _PartyPanel extends StatelessWidget {
  const _PartyPanel({required this.child, this.padding = 22});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: TetoBoxStyle.decoration(context.appPalette),
    child: Padding(
      padding: EdgeInsets.all(PlatformCapabilities.windows ? 14 : padding),
      child: child,
    ),
  );
}

class _PartyButton extends StatelessWidget {
  const _PartyButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.onLeft,
    this.onRight,
    this.onUp,
    this.onDown,
    this.blockUp = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final bool blockUp;

  @override
  Widget build(BuildContext context) => TvFocusable(
    focusNode: focusNode,
    onPressed: onPressed ?? () {},
    onKeyEvent: (_, event) {
      if (blockUp && event.logicalKey == LogicalKeyboardKey.arrowUp) {
        return KeyEventResult.handled;
      }
      final action = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowLeft => onLeft,
        LogicalKeyboardKey.arrowRight => onRight,
        LogicalKeyboardKey.arrowUp => onUp,
        LogicalKeyboardKey.arrowDown => onDown,
        _ => null,
      };
      if (action == null) return KeyEventResult.ignored;
      if (event is KeyDownEvent) action();
      return KeyEventResult.handled;
    },
    borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
    child: AnimatedOpacity(
      duration: const Duration(milliseconds: 120),
      opacity: onPressed == null ? .45 : 1,
      child: Container(
        constraints: BoxConstraints(
          minHeight: PlatformCapabilities.windows ? 36 : 52,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: PlatformCapabilities.windows ? 8 : 12,
        ),
        decoration: TetoBoxStyle.decoration(context.appPalette),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: PlatformCapabilities.windows ? 13 : null,
                  fontWeight: PlatformCapabilities.windows
                      ? FontWeight.w600
                      : FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
