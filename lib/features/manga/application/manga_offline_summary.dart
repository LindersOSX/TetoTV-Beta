import 'package:anime_tv/features/manga/application/manga_acquisition_controller.dart';
import 'package:anime_tv/features/manga/application/manga_dependencies.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final mangaOfflineStorageProvider =
    FutureProvider<({int bytes, int pages, int chapters})>((ref) async {
      ref.watch(
        mangaAcquisitionControllerProvider.select((state) => state.jobs),
      );
      return ref.read(mangaStoreProvider).downloadStorageUsage();
    });

String mangaStorageSizeLabel(int bytes) => bytes >= 1024 * 1024 * 1024
    ? '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
