import 'package:anime_tv/core/widgets/teto_dialog.dart';
import 'package:anime_tv/core/widgets/teto_compact_menu.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'dart:async';

import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/theme/teto_box_style.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/features/player/presentation/watch_party_player_status.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_controller.dart';
import 'package:anime_tv/features/watch_together/application/watch_party_public_identity_provider.dart';
import 'package:anime_tv/features/watch_together/domain/watch_party_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showWatchPartyPlayerDialog(BuildContext context) =>
    showTetoDialog<void>(
      context: context,
      barrierColor: PlatformCapabilities.windows
          ? const Color(0x33000000)
          : const Color(0xDD000000),
      builder: (_) => const WatchPartyPlayerDialog(),
    );

String watchPartyViewerCountLabel(int count) {
  final safeCount = count < 0 ? 0 : count;
  return '$safeCount ${safeCount == 1 ? 'person' : 'people'} watching';
}

String watchPartyReadyGuestCountLabel(int count) {
  final safeCount = count < 0 ? 0 : count;
  return '$safeCount ${safeCount == 1 ? 'guest' : 'guests'} ready';
}

/// Playback-safe Watch Party entry point for both built-in players.
///
/// Closing this dialog deliberately leaves the room and player attachment
/// intact. Ending a room remains an explicit action on the full Watch Party
/// screen, so dismissing a HUD never surprises every connected viewer.
class WatchPartyPlayerDialog extends ConsumerStatefulWidget {
  const WatchPartyPlayerDialog({super.key});

  @override
  ConsumerState<WatchPartyPlayerDialog> createState() =>
      _WatchPartyPlayerDialogState();
}

class _WatchPartyPlayerDialogState
    extends ConsumerState<WatchPartyPlayerDialog> {
  final _copyFocus = FocusNode(debugLabel: 'player.watch-party.copy');
  final _detailsFocus = FocusNode(debugLabel: 'player.watch-party.details');
  final _detailsScroll = ScrollController();
  final _retryFocus = FocusNode(debugLabel: 'player.watch-party.retry');
  final _closeFocus = FocusNode(debugLabel: 'player.watch-party.close');
  final _participantFocusNodes = <String, FocusNode>{};
  bool _creating = false;
  bool _createAttempted = false;
  bool _managingParticipant = false;
  bool _participantFocusCleanupScheduled = false;
  bool _recoverParticipantFocus = false;

  @override
  void initState() {
    super.initState();
    _detailsFocus.addListener(_detailsFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(watchPartyControllerProvider).isActive) {
        unawaited(_createRoom());
      }
    });
  }

  @override
  void dispose() {
    _copyFocus.dispose();
    _detailsFocus.dispose();
    _detailsScroll.dispose();
    _retryFocus.dispose();
    _closeFocus.dispose();
    for (final node in _participantFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _detailsFocusChanged() {
    if (mounted) setState(() {});
  }

  KeyEventResult _handleRoomKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      if (event is KeyDownEvent) Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (!ref.read(watchPartyControllerProvider).isActive) {
      return KeyEventResult.ignored;
    }
    final directional =
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;
    if (!directional) return KeyEventResult.ignored;
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    if (_copyFocus.hasPrimaryFocus) {
      // The code is the first and only top-level action. Never let an edge
      // direction escape to the player or open the app navigation underneath.
      if (pressed && key == LogicalKeyboardKey.arrowDown) {
        final firstParticipant = _participantFocusNodes.values
            .where((node) => node.context != null && node.canRequestFocus)
            .firstOrNull;
        if (firstParticipant != null) {
          firstParticipant.requestFocus();
        } else if (_detailsScroll.hasClients &&
            _detailsScroll.position.maxScrollExtent > 0) {
          _detailsFocus.requestFocus();
        }
      }
      return KeyEventResult.handled;
    }
    if (_detailsFocus.hasPrimaryFocus) {
      if (!pressed) return KeyEventResult.handled;
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight ||
          (key == LogicalKeyboardKey.arrowUp &&
              (!_detailsScroll.hasClients || _detailsScroll.offset <= 1))) {
        _copyFocus.requestFocus();
      } else if (_detailsScroll.hasClients) {
        final position = _detailsScroll.position;
        _detailsScroll.jumpTo(
          (position.pixels + (key == LogicalKeyboardKey.arrowDown ? 120 : -120))
              .clamp(0.0, position.maxScrollExtent),
        );
      }
      return KeyEventResult.handled;
    }
    final participants = _participantFocusNodes.values
        .where((node) => node.context != null && node.canRequestFocus)
        .toList(growable: false);
    final selected = participants.indexWhere((node) => node.hasPrimaryFocus);
    if (selected >= 0) {
      if (selected == 0 &&
          (key == LogicalKeyboardKey.arrowUp ||
              key == LogicalKeyboardKey.arrowLeft)) {
        if (pressed) _copyFocus.requestFocus();
        return KeyEventResult.handled;
      }
      if (selected == participants.length - 1 &&
          (key == LogicalKeyboardKey.arrowDown ||
              key == LogicalKeyboardKey.arrowRight)) {
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Set<String> _actionableParticipantIds(
    Iterable<WatchPartyParticipant> participants, {
    required bool canManageParticipants,
  }) {
    if (!canManageParticipants) return const <String>{};
    return participants
        .where(
          (participant) =>
              participant.role == WatchPartyRole.guest &&
              participant.participantId != null,
        )
        .map((participant) => participant.participantId!)
        .toSet();
  }

  void _syncParticipantFocusNodes(
    List<WatchPartyParticipant> participants, {
    required bool canManageParticipants,
  }) {
    final desiredIds = _actionableParticipantIds(
      participants,
      canManageParticipants: canManageParticipants,
    );
    for (final id in desiredIds) {
      _participantFocusNodes.putIfAbsent(
        id,
        () => FocusNode(debugLabel: 'player.watch-party.participant.$id'),
      );
    }
    final staleNodes = _participantFocusNodes.entries
        .where((entry) => !desiredIds.contains(entry.key))
        .toList(growable: false);
    if (staleNodes.any((entry) => entry.value.hasFocus)) {
      _recoverParticipantFocus = true;
    }
    if (staleNodes.isNotEmpty) _scheduleParticipantFocusCleanup();
  }

  void _scheduleParticipantFocusCleanup({bool recoverFocus = false}) {
    _recoverParticipantFocus = _recoverParticipantFocus || recoverFocus;
    if (_participantFocusCleanupScheduled) return;
    _participantFocusCleanupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _participantFocusCleanupScheduled = false;
      if (!mounted) return;
      final state = ref.read(watchPartyControllerProvider);
      final desiredIds = _actionableParticipantIds(
        state.snapshot?.participants ?? const <WatchPartyParticipant>[],
        canManageParticipants:
            state.isHost &&
            !state.membershipActionInFlight &&
            !_managingParticipant,
      );
      if (_recoverParticipantFocus && _copyFocus.context != null) {
        _copyFocus.requestFocus();
      }
      _recoverParticipantFocus = false;
      final staleIds = _participantFocusNodes.keys
          .where((id) => !desiredIds.contains(id))
          .toList(growable: false);
      for (final id in staleIds) {
        _participantFocusNodes.remove(id)?.dispose();
      }
    });
  }

  Future<void> _createRoom() async {
    if (_creating) return;
    setState(() {
      _creating = true;
      _createAttempted = true;
    });
    ref
        .read(watchPartyClientProvider)
        .setPublicIdentity(ref.read(watchPartyPublicIdentityProvider));
    await ref.read(watchPartyControllerProvider.notifier).create();
    if (!mounted) return;
    setState(() => _creating = false);
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(context.tr('Room code copied.')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _manageParticipant(WatchPartyParticipant participant) async {
    if (_managingParticipant || participant.participantId == null) return;
    final action = await showTetoDialog<_ParticipantManagementAction>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (_) => _ManageParticipantDialog(participant: participant),
    );
    if (!mounted || action == null) return;
    setState(() {
      _managingParticipant = true;
    });
    final controller = ref.read(watchPartyControllerProvider.notifier);
    final succeeded = switch (action) {
      _ParticipantManagementAction.transferHost =>
        await controller.transferHost(participant),
      _ParticipantManagementAction.kick => await controller.kick(participant),
    };
    if (!mounted) return;
    setState(() => _managingParticipant = false);
    if (succeeded) {
      _scheduleParticipantFocusCleanup(recoverFocus: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final state = ref.watch(watchPartyControllerProvider);
    final session = state.session;
    final media = MediaQuery.of(context);
    final compact = media.size.width < 720 || media.size.height < 480;
    final hasRoom = session != null;
    final participants =
        state.snapshot?.participants ?? const <WatchPartyParticipant>[];
    final canManageParticipants =
        state.isHost &&
        !state.membershipActionInFlight &&
        !_managingParticipant;
    _syncParticipantFocusNodes(
      participants,
      canManageParticipants: canManageParticipants,
    );
    final failureMessage = !hasRoom && _createAttempted && !_creating
        ? watchPartyPlayerCopy(
            state.message ?? 'Watch Party could not create a room.',
          )
        : null;

    final panel = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: PlatformCapabilities.windows ? 360 : 520,
        maxHeight: PlatformCapabilities.windows
            ? MediaQuery.sizeOf(context).height * .72
            : double.infinity,
      ),
      child: DecoratedBox(
        key: const ValueKey('player-watch-party-panel'),
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: .98),
          borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
          border: Border.all(color: TetoBoxStyle.outline(palette)),
          boxShadow: [
            BoxShadow(
              color: palette.background.withValues(alpha: .78),
              blurRadius: 34,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(
            PlatformCapabilities.windows
                ? 14
                : compact
                ? 18
                : 24,
          ),
          child: Semantics(
            namesRoute: true,
            label: context.tr(
              hasRoom ? 'Watch Party room' : 'Start Watch Party',
            ),
            child: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Focus(
                canRequestFocus: false,
                onKeyEvent: _handleRoomKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (PlatformCapabilities.windows)
                      Row(
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            size: 18,
                            color: palette.accentBright,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr('Watch Party'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('windows-watch-party-close'),
                            tooltip: context.tr('Close'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    if (hasRoom) ...[
                      Center(
                        child: _RoomCode(
                          roomCode: session.roomCode,
                          focusNode: _copyFocus,
                          onPressed: () =>
                              unawaited(_copyCode(session.roomCode)),
                        ),
                      ),
                      if (participants.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Flexible(
                          child: Focus(
                            focusNode: _detailsFocus,
                            child: Container(
                              key: const ValueKey(
                                'player-watch-party-details-viewport',
                              ),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  TetoBoxStyle.radius,
                                ),
                                border: Border.all(
                                  width: 2,
                                  color: _detailsFocus.hasPrimaryFocus
                                      ? palette.accentBright
                                      : Colors.transparent,
                                ),
                              ),
                              child: SingleChildScrollView(
                                controller: _detailsScroll,
                                padding: const EdgeInsets.all(4),
                                child: _CompactParticipantPreview(
                                  participants: participants,
                                  participantFocusNodes: _participantFocusNodes,
                                  canManageParticipants: canManageParticipants,
                                  onManageParticipant: (participant) =>
                                      unawaited(
                                        _manageParticipant(participant),
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ] else ...[
                      Row(
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            color: palette.accentBright,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              context.tr('Start Watch Party'),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_creating || state.isBusy)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Row(
                            children: [
                              const SizedBox.square(
                                dimension: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  context.tr('Creating a private room…'),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          failureMessage ??
                              context.tr('Preparing Watch Party…'),
                          key: const ValueKey('player-watch-party-error'),
                          style: TextStyle(color: palette.accentBright),
                        ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (!_creating && !state.isBusy)
                            _DialogAction(
                              key: const ValueKey('player-watch-party-retry'),
                              focusNode: _retryFocus,
                              autofocus: true,
                              icon: Icons.refresh_rounded,
                              label: context.tr('Try again'),
                              onPressed: () => unawaited(_createRoom()),
                            ),
                          _DialogAction(
                            key: const ValueKey('player-watch-party-close'),
                            focusNode: _closeFocus,
                            autofocus: _creating || state.isBusy,
                            icon: Icons.close_rounded,
                            label: context.tr('Close'),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (PlatformCapabilities.windows) {
      return TetoAnchoredPanel(
        key: const ValueKey('player-watch-party-dialog'),
        maxWidth: 360,
        maxHeight: MediaQuery.sizeOf(context).height * .8,
        child: Material(type: MaterialType.transparency, child: panel),
      );
    }
    return Dialog(
      key: const ValueKey('player-watch-party-dialog'),
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.all(compact ? 14 : 28),
      child: panel,
    );
  }
}

/// The code itself remains copyable; an extra button and footer are unnecessary.
class _RoomCode extends StatelessWidget {
  const _RoomCode({
    required this.roomCode,
    required this.focusNode,
    required this.onPressed,
  });
  final String roomCode;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    if (PlatformCapabilities.windows) {
      return Tooltip(
        message: context.tr('Copy code'),
        child: TextButton.icon(
          key: const ValueKey('player-watch-party-room-code-action'),
          focusNode: focusNode,
          autofocus: true,
          onPressed: onPressed,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: Text(
            roomCode,
            key: const ValueKey('player-watch-party-room-code'),
            style: TextStyle(
              fontSize: 24,
              letterSpacing: 3,
              color: palette.accentBright,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: context.tr('Room code'),
      child: TvFocusable(
        key: const ValueKey('player-watch-party-room-code-action'),
        focusNode: focusNode,
        autofocus: true,
        focusScale: 1,
        onPressed: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: TetoBoxStyle.decoration(
            palette,
            color: palette.selectableSurface,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              roomCode,
              key: const ValueKey('player-watch-party-room-code'),
              maxLines: 1,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: palette.accentBright,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactParticipantPreview extends StatelessWidget {
  const _CompactParticipantPreview({
    required this.participants,
    required this.participantFocusNodes,
    required this.canManageParticipants,
    required this.onManageParticipant,
  });

  final List<WatchPartyParticipant> participants;
  final Map<String, FocusNode> participantFocusNodes;
  final bool canManageParticipants;
  final ValueChanged<WatchPartyParticipant> onManageParticipant;

  @override
  Widget build(BuildContext context) {
    final people = <Widget>[
      for (final participant in participants)
        _ParticipantChip(
          key: ValueKey(
            'player-watch-party-participant-${_participantStableKey(participant)}',
          ),
          participant: participant,
          focusNode: participant.participantId == null
              ? null
              : participantFocusNodes[participant.participantId],
          onPressed:
              canManageParticipants &&
                  participant.role == WatchPartyRole.guest &&
                  participant.participantId != null
              ? () => onManageParticipant(participant)
              : null,
        ),
    ];
    if (PlatformCapabilities.windows) {
      return Column(
        key: const ValueKey('player-watch-party-participants'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: people,
      );
    }
    return Wrap(
      key: const ValueKey('player-watch-party-participants'),
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: people,
    );
  }
}

String _participantStableKey(WatchPartyParticipant participant) =>
    participant.participantId ??
    '${participant.role.name}:${participant.displayName}:${participant.avatarUrl ?? ''}';

class _ParticipantChip extends StatelessWidget {
  const _ParticipantChip({
    required this.participant,
    this.focusNode,
    this.onPressed,
    super.key,
  });

  final WatchPartyParticipant participant;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final avatarUrl = participant.avatarUrl;
    final chip = Container(
      constraints: BoxConstraints(
        maxWidth: PlatformCapabilities.windows ? double.infinity : 190,
      ),
      padding: const EdgeInsets.fromLTRB(5, 5, 9, 5),
      decoration: BoxDecoration(
        color: palette.selectableSurface,
        borderRadius: BorderRadius.circular(
          PlatformCapabilities.windows ? 8 : 999,
        ),
      ),
      child: Row(
        mainAxisSize: PlatformCapabilities.windows
            ? MainAxisSize.max
            : MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: palette.accent.withValues(alpha: .35),
            foregroundImage: avatarUrl == null ? null : NetworkImage(avatarUrl),
            child: avatarUrl == null
                ? Text(
                    participant.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              participant.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          if (participant.role == WatchPartyRole.host) ...[
            const SizedBox(width: 5),
            Icon(Icons.star_rounded, size: 15, color: palette.accentBright),
          ],
        ],
      ),
    );
    if (onPressed == null) return chip;
    return Semantics(
      button: true,
      label: context.tr("Manage {value1}", {'value1': participant.displayName}),
      child: TvFocusable(
        focusNode: focusNode,
        onPressed: onPressed!,
        onFocusChanged: (focused) {
          final participantContext = focusNode?.context;
          if (focused && participantContext != null) {
            unawaited(
              Scrollable.ensureVisible(
                participantContext,
                alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                duration: const Duration(milliseconds: 120),
              ),
            );
          }
        },
        focusScale: 1.025,
        borderRadius: BorderRadius.circular(999),
        child: chip,
      ),
    );
  }
}

enum _ParticipantManagementAction { transferHost, kick }

class _ManageParticipantDialog extends StatelessWidget {
  const _ManageParticipantDialog({required this.participant});

  final WatchPartyParticipant participant;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr("Manage {value1}", {'value1': participant.displayName}),
    ),
    content: Text(
      context.tr(
        "Transfer makes this person the only playback host. Remove disconnects them from this room.",
      ),
    ),
    actions: [
      _DialogAction(
        key: const ValueKey('player-watch-party-manage-cancel'),
        icon: Icons.close_rounded,
        label: context.tr("Cancel"),
        autofocus: true,
        onPressed: () => Navigator.of(context).pop(),
      ),
      _DialogAction(
        key: const ValueKey('player-watch-party-transfer-host'),
        icon: Icons.manage_accounts_rounded,
        label: context.tr("Make host"),
        onPressed: () => Navigator.of(
          context,
        ).pop(_ParticipantManagementAction.transferHost),
      ),
      _DialogAction(
        key: const ValueKey('player-watch-party-kick'),
        icon: Icons.person_remove_rounded,
        label: context.tr("Remove"),
        onPressed: () =>
            Navigator.of(context).pop(_ParticipantManagementAction.kick),
      ),
    ],
  );
}

class _DialogAction extends StatelessWidget {
  const _DialogAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return TvFocusable(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(TetoBoxStyle.radius),
      focusScale: 1.02,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: TetoBoxStyle.decoration(
          palette,
          color: palette.selectableSurface,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
