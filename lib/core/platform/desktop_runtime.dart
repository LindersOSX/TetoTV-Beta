import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Called before pending imports, themes, or providers can open the database.
/// Android keeps its existing platform SQLite implementation and data paths.
Future<void> initializeDesktopDatabase() async {
  if (!kIsWeb &&
      const {
        TargetPlatform.windows,
        TargetPlatform.linux,
      }.contains(defaultTargetPlatform)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Never store a portable app's state relative to its ZIP/executable or
    // current working directory: updates/moving the folder must retain it.
    final support = await getApplicationSupportDirectory();
    await databaseFactory.setDatabasesPath(
      path.join(support.path, 'databases'),
    );
  }
}
