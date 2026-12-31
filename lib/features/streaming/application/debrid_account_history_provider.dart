import 'package:anime_tv/features/streaming/data/debrid_account_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final debridAccountHistoryProvider = Provider<DebridAccountHistory>(
  (_) => const DebridAccountHistory(),
);
