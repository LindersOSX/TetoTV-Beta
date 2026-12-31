import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/core/platform/platform_capabilities.dart';
import 'package:anime_tv/features/auth/presentation/account_pairing_widgets.dart';
import 'package:anime_tv/core/theme/app_theme.dart';
import 'package:anime_tv/core/widgets/teto_back_button.dart';
import 'package:anime_tv/core/widgets/copyable_code_interaction.dart';
import 'package:anime_tv/core/widgets/copyable_qr_interaction.dart';
import 'package:anime_tv/core/tv/tv_focusable.dart';
import 'package:anime_tv/core/widgets/tv_text_input.dart';
import 'package:anime_tv/features/auth/application/pairing_controller.dart';
import 'package:anime_tv/features/auth/domain/pairing_session.dart';
import 'package:anime_tv/features/auth/domain/tracking_provider.dart';
import 'package:anime_tv/features/settings/application/tracking_accounts_controller.dart';
import 'package:anime_tv/features/settings/application/simkl_account_controller.dart';
import 'package:anime_tv/features/tracking/application/tracking_home_provider.dart';
import 'package:anime_tv/features/tracking/application/tracking_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

class TrackingPairingScreen extends ConsumerStatefulWidget {
  const TrackingPairingScreen({required this.provider, super.key});

  final TrackingProvider provider;

  @override
  ConsumerState<TrackingPairingScreen> createState() =>
      _TrackingPairingScreenState();
}

class _TrackingPairingScreenState extends ConsumerState<TrackingPairingScreen> {
  late final TextEditingController _brokerController;
  String? _brokerError;
  bool _editingBroker = false;

  @override
  void initState() {
    super.initState();
    _brokerController = TextEditingController();
    Future.microtask(_loadConfigurationAndStart);
  }

  Future<void> _loadConfigurationAndStart() async {
    final storage = ref.read(secureStorageProvider);
    final saved = await storage.read(key: authBrokerUrlStorageKey);
    final effective = await effectiveAuthBrokerBaseUrl(storage);
    if (!mounted) return;
    _brokerController.text = saved ?? effective ?? '';
    await ref.read(pairingControllerProvider(widget.provider).notifier).start();
  }

  Future<void> _saveBrokerAndStart() async {
    final normalized = normalizeAuthBrokerBaseUrl(_brokerController.text);
    if (normalized == null) {
      setState(() {
        _brokerError =
            'Enter the public HTTPS URL where the TetoTV broker is deployed.';
      });
      return;
    }
    await ref
        .read(secureStorageProvider)
        .write(key: authBrokerUrlStorageKey, value: normalized);
    if (!mounted) return;
    setState(() {
      _brokerController.text = normalized;
      _brokerError = null;
      _editingBroker = false;
    });
    await ref.read(pairingControllerProvider(widget.provider).notifier).start();
  }

  @override
  void dispose() {
    _brokerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = pairingControllerProvider(widget.provider);
    ref.listen(provider, (previous, next) {
      final previousStatus = previous?.valueOrNull?.status;
      final nextStatus = next.valueOrNull?.status;
      if (nextStatus == PairingStatus.authorized &&
          previousStatus != PairingStatus.authorized) {
        ref.invalidate(trackingAccountsControllerProvider);
        ref.invalidate(trackingHomeProvider);
        ref.invalidate(pendingTrackingSyncProvider);
        ref.invalidate(trackingOutboxFlushProvider);
      }
    });
    final pairing = ref.watch(provider);

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 720;
          final short = constraints.maxHeight < 600;
          return SafeArea(
            minimum: EdgeInsets.symmetric(
              horizontal: narrow ? 20 : 42,
              vertical: short ? 14 : 28,
            ),
            child: Column(
              children: [
                _TrackingHeader(
                  compact: narrow,
                  providerName: widget.provider.displayName,
                  onBack: context.pop,
                ),
                SizedBox(height: short ? 16 : 28),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, viewport) => SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: short ? 8 : 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (viewport.maxHeight - (short ? 8 : 20))
                              .clamp(0, double.infinity)
                              .toDouble(),
                        ),
                        child: Center(
                          child: pairing.when(
                            loading: () => const CircularProgressIndicator(),
                            error: (error, _) {
                              if (error is AuthBrokerNotConfigured ||
                                  _editingBroker) {
                                return _BrokerSetupPanel(
                                  controller: _brokerController,
                                  error: _brokerError,
                                  onSave: _saveBrokerAndStart,
                                );
                              }
                              return _ErrorPanel(
                                message: error.toString(),
                                onRetry: () => ref
                                    .read(
                                      pairingControllerProvider(
                                        widget.provider,
                                      ).notifier,
                                    )
                                    .start(),
                                onConfigure: () =>
                                    setState(() => _editingBroker = true),
                              );
                            },
                            data: (session) {
                              if (session == null) {
                                return const SizedBox.shrink();
                              }
                              return _PairingPanel(
                                providerName: widget.provider.displayName,
                                showMalCallback:
                                    widget.provider ==
                                    TrackingProvider.myAnimeList,
                                showKitsuPasswordDisclosure:
                                    widget.provider == TrackingProvider.kitsu,
                                session: session,
                                onRestart: () => ref
                                    .read(
                                      pairingControllerProvider(
                                        widget.provider,
                                      ).notifier,
                                    )
                                    .start(),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class SimklPairingScreen extends ConsumerStatefulWidget {
  const SimklPairingScreen({super.key});

  @override
  ConsumerState<SimklPairingScreen> createState() => _SimklPairingScreenState();
}

class _SimklPairingScreenState extends ConsumerState<SimklPairingScreen> {
  late final TextEditingController _brokerController;
  String? _brokerError;
  bool _editingBroker = false;

  @override
  void initState() {
    super.initState();
    _brokerController = TextEditingController();
    Future.microtask(_loadConfigurationAndStart);
  }

  Future<void> _loadConfigurationAndStart() async {
    final storage = ref.read(secureStorageProvider);
    final saved = await storage.read(key: authBrokerUrlStorageKey);
    final effective = await effectiveAuthBrokerBaseUrl(storage);
    if (!mounted) return;
    _brokerController.text = saved ?? effective ?? '';
    await ref.read(simklPairingControllerProvider.notifier).start();
  }

  Future<void> _saveBrokerAndStart() async {
    final normalized = normalizeAuthBrokerBaseUrl(_brokerController.text);
    if (normalized == null) {
      setState(() {
        _brokerError =
            'Enter the public HTTPS URL where the TetoTV companion is deployed.';
      });
      return;
    }
    await ref
        .read(secureStorageProvider)
        .write(key: authBrokerUrlStorageKey, value: normalized);
    if (!mounted) return;
    setState(() {
      _brokerController.text = normalized;
      _brokerError = null;
      _editingBroker = false;
    });
    await ref.read(simklPairingControllerProvider.notifier).start();
  }

  @override
  void dispose() {
    _brokerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(simklPairingControllerProvider, (previous, next) {
      final previousStatus = previous?.valueOrNull?.status;
      final nextStatus = next.valueOrNull?.status;
      if (nextStatus == PairingStatus.authorized &&
          previousStatus != PairingStatus.authorized) {
        ref.invalidate(simklAccountControllerProvider);
        ref.invalidate(trackingAccountsControllerProvider);
        ref.invalidate(trackingHomeProvider);
        ref.invalidate(pendingTrackingSyncProvider);
        ref.invalidate(trackingOutboxFlushProvider);
      }
    });
    final pairing = ref.watch(simklPairingControllerProvider);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 720;
          final short = constraints.maxHeight < 600;
          return SafeArea(
            minimum: EdgeInsets.symmetric(
              horizontal: narrow ? 20 : 42,
              vertical: short ? 14 : 28,
            ),
            child: Column(
              children: [
                _TrackingHeader(
                  compact: narrow,
                  providerName: 'SIMKL',
                  onBack: context.pop,
                ),
                SizedBox(height: short ? 16 : 28),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(bottom: short ? 8 : 20),
                    child: Center(
                      child: pairing.when(
                        loading: () => const CircularProgressIndicator(),
                        error: (error, _) {
                          if (error is AuthBrokerNotConfigured ||
                              _editingBroker) {
                            return _BrokerSetupPanel(
                              controller: _brokerController,
                              error: _brokerError,
                              onSave: _saveBrokerAndStart,
                            );
                          }
                          return _ErrorPanel(
                            message: error.toString(),
                            onRetry: () => ref
                                .read(simklPairingControllerProvider.notifier)
                                .start(),
                            onConfigure: () =>
                                setState(() => _editingBroker = true),
                          );
                        },
                        data: (session) => session == null
                            ? const SizedBox.shrink()
                            : _PairingPanel(
                                providerName: 'SIMKL',
                                session: session,
                                onRestart: () => ref
                                    .read(
                                      simklPairingControllerProvider.notifier,
                                    )
                                    .start(),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TrackingHeader extends StatelessWidget {
  const _TrackingHeader({
    required this.compact,
    required this.providerName,
    required this.onBack,
  });

  final bool compact;
  final String providerName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final leading = Row(
      children: [
        _BackButton(onPressed: onBack),
        const SizedBox(width: 18),
        Expanded(
          child: Text(
            context.tr("Connect {value1}", {'value1': providerName}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
      ],
    );
    final note = Text(
      context.tr("No password is entered on this TV"),
      style: TextStyle(color: context.appPalette.mutedText),
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [leading, const SizedBox(height: 8), note],
      );
    }
    return Row(
      children: [
        Expanded(child: leading),
        const SizedBox(width: 20),
        note,
      ],
    );
  }
}

class _PairingPanel extends StatelessWidget {
  const _PairingPanel({
    required this.providerName,
    required this.session,
    required this.onRestart,
    this.showMalCallback = false,
    this.showKitsuPasswordDisclosure = false,
  });

  final String providerName;
  final PairingSession session;
  final VoidCallback onRestart;
  final bool showMalCallback;
  final bool showKitsuPasswordDisclosure;

  @override
  Widget build(BuildContext context) {
    final verificationUri = Uri.tryParse(session.verificationUri);
    final malCallback = verificationUri
        ?.replace(
          path: '/oauth/myanimelist/callback',
          query: null,
          fragment: null,
        )
        .toString();
    if (session.status == PairingStatus.authorized) {
      return _StatusPanel(
        icon: Icons.check_circle_rounded,
        title: context.tr("{value1} connected", {'value1': providerName}),
        body: context.tr(
          PlatformCapabilities.windows
              ? 'Your token is protected by Windows on this device.'
              : "Your token is encrypted in the Android Keystore.",
        ),
        color: const Color(0xFF67D49B),
      );
    }
    if (session.status == PairingStatus.expired) {
      return _StatusPanel(
        icon: Icons.timer_off_rounded,
        title: context.tr("Code expired"),
        body: context.tr("Generate a fresh code and try again."),
        actionLabel: context.tr("New code"),
        onAction: onRestart,
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 820),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;
          final qrSize = compact ? 190.0 : 220.0;
          final qr = CopyableQrInteraction(
            data: session.verificationUriComplete,
            semanticsLabel: context.tr("QR code for anime tracker pairing"),
            confirmationMessage: context.tr("Tracker pairing link copied."),
            child: Container(
              width: qrSize,
              height: qrSize,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: session.verificationUriComplete,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.Q,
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
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const _WaitingPill(),
              if (session.connectionIssue != null) ...[
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    session.connectionIssue == PairingConnectionIssue.dns
                        ? 'Reconnecting… Check your network or Private DNS. This code stays valid until it expires.'
                        : 'Connection interrupted. Retrying automatically while this code is valid.',
                  ),
                  style: TextStyle(color: context.appPalette.mutedText),
                ),
              ],
              const SizedBox(height: 18),
              Text(
                context.tr(
                  PlatformCapabilities.windows
                      ? 'Approve in your browser'
                      : "Scan with your phone",
                ),
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 12),
              DesktopPairingBrowserAction(
                uri: Uri.parse(session.verificationUriComplete),
              ),
              Text(
                context.tr("Open {value1} and confirm the code:", {
                  'value1': session.verificationUri,
                }),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 18),
              CopyableCodeInteraction(
                code: session.userCode,
                semanticsLabel: context.tr(
                  "{value1} one-time pairing code {value2}",
                  {'value1': providerName, 'value2': session.userCode},
                ),
                confirmationMessage: context.tr(
                  "{value1} pairing code copied.",
                  {'value1': providerName},
                ),
                child: Text(
                  session.userCode,
                  style: TextStyle(
                    color: context.appPalette.primaryText,
                    fontSize: compact ? 28 : 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: compact ? 3 : 4,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                context.tr("This screen updates automatically after approval."),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (showMalCallback) ...[
                const SizedBox(height: 10),
                Text(
                  context.tr("Registered callback: {value1}", {
                    'value1':
                        malCallback ??
                        'your broker /oauth/myanimelist/callback',
                  }),
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: 11,
                  ),
                ),
              ],
              if (showKitsuPasswordDisclosure) ...[
                const SizedBox(height: 10),
                Text(
                  context.tr(
                    'Kitsu does not offer a TV device-code sign-in. Your email and password are entered only on the HTTPS companion page. The companion receives them transiently, immediately forwards them once to Kitsu’s official token endpoint, and never persists or logs them.',
                  ),
                  style: TextStyle(
                    color: context.appPalette.mutedText,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          );
          return Container(
            width: constraints.maxWidth,
            padding: EdgeInsets.all(compact ? 20 : 34),
            decoration: BoxDecoration(
              color: context.appPalette.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: .08)),
            ),
            child: compact
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(alignment: Alignment.center, child: qr),
                      const SizedBox(height: 24),
                      details,
                    ],
                  )
                : Row(
                    children: [
                      qr,
                      const SizedBox(width: 38),
                      Expanded(child: details),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _WaitingPill extends StatelessWidget {
  const _WaitingPill();

  @override
  Widget build(BuildContext context) {
    return _Pill(
      icon: Icons.sync_rounded,
      text: 'WAITING FOR APPROVAL',
      color: context.appPalette.secondaryAccent,
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.icon,
    required this.title,
    required this.body,
    this.color,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final Color? color;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final panelColor = color ?? context.appPalette.accentBright;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 72, color: panelColor),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: 10),
        Text(
          context.tr(body),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              _ActionButton(label: actionLabel!, onPressed: onAction!),
              if (secondaryActionLabel != null && onSecondaryAction != null)
                _ActionButton(
                  label: secondaryActionLabel!,
                  onPressed: onSecondaryAction!,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    required this.onRetry,
    required this.onConfigure,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    return _StatusPanel(
      icon: Icons.error_outline_rounded,
      title: context.tr("Could not start pairing"),
      body: message,
      color: const Color(0xFFFF8892),
      actionLabel: context.tr("Retry"),
      onAction: onRetry,
      secondaryActionLabel: context.tr("Change broker URL"),
      onSecondaryAction: onConfigure,
    );
  }
}

class _BrokerSetupPanel extends StatelessWidget {
  const _BrokerSetupPanel({
    required this.controller,
    required this.error,
    required this.onSave,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: LayoutBuilder(
        builder: (context, constraints) => Container(
          width: constraints.maxWidth,
          padding: EdgeInsets.all(constraints.maxWidth < 600 ? 20 : 30),
          decoration: BoxDecoration(
            color: context.appPalette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Pill(
                icon: Icons.dns_rounded,
                text: 'ONE-TIME QR SETUP',
                color: context.appPalette.secondaryAccent,
              ),
              const SizedBox(height: 16),
              Text(
                context.tr("Connect the TetoTV sign-in broker"),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  "AniList, MAL, and Kitsu do not provide a native TV device-code login. Deploy the included companion with your registered public app clients, then enter its public address here. Confidential provider secrets stay on the server and never enter the APK.",
                ),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 18),
              TvTextInput(
                controller: controller,
                labelText: context.tr("HTTPS broker URL"),
                hintText: 'https://auth.your-domain.example',
                keyboardTitle: context.tr("Enter TetoTV broker URL"),
                autofillSuggestions: const ['https://'],
              ),
              if (error case final message?) ...[
                const SizedBox(height: 10),
                Text(
                  context.tr(message),
                  style: const TextStyle(color: Color(0xFFFF929B)),
                ),
              ],
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: _ActionButton(
                  label: context.tr("Save and connect"),
                  onPressed: onSave,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TetoBackButton(autofocus: true, onPressed: onPressed);
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: context.appPalette.accent,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}
