import 'package:anime_tv/core/localization/teto_localizations.dart';
import 'package:anime_tv/features/manga/application/manga_feature_availability.dart';
import 'package:anime_tv/features/manga/domain/manga_reader_models.dart';
import 'package:anime_tv/features/settings/application/settings_preferences_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Route-level preference access guard for Manga.
///
/// Hiding the navigation icon is not enough because typed route extras and
/// internal links can outlive a settings change. The gate fails closed until
/// the saved preference loads and removes its child immediately when Manga is
/// disabled, without deleting data. Aniyomi retains its separate runtime and
/// source authorization, independent of Experimental options.
class MangaFeatureGate extends ConsumerWidget {
  const MangaFeatureGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(settingsPreferencesProvider);
    if (!preferences.loaded) {
      return const Scaffold(
        key: ValueKey('manga-feature-gate-loading'),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!ref.watch(mangaFeatureAvailableProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) GoRouter.maybeOf(context)?.go('/');
      });
      return Scaffold(
        key: const ValueKey('manga-feature-gate-closed'),
        body: Center(child: Text(context.tr('Manga is disabled in Settings.'))),
      );
    }
    return child;
  }
}

/// Applies the Manga preference to typed reader requests from either runtime.
///
/// The source still retains its separate execution approval boundary.
class MangaReaderRouteGate extends StatelessWidget {
  const MangaReaderRouteGate({
    required this.request,
    required this.child,
    super.key,
  });

  final MangaReaderRequest request;
  final Widget child;

  @override
  Widget build(BuildContext context) => MangaFeatureGate(child: child);
}
