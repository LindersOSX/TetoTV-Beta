import 'dart:io';
import 'dart:convert';

import 'package:anime_tv/core/diagnostics/explicit_diagnostics_reporter.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class DiagnosticsExporter {
  const DiagnosticsExporter();

  Future<File> export({required String report}) async {
    validateAdvancedDiagnosticsExport(report);
    final directory = await getApplicationDocumentsDirectory();
    final file = File(path.join(directory.path, 'tetotv-diagnostics.json'));
    return file.writeAsString(report, flush: true);
  }
}

void validateAdvancedDiagnosticsExport(String report) {
  if (report.length > maximumExplicitDiagnosticsCharacters) {
    throw const FormatException('Diagnostics exceed the export limit.');
  }
  final data = jsonDecode(report);
  if (data is! Map ||
      data['reportMode'] != 'advanced' ||
      data['schema'] != 'tetotv-explicit-diagnostics-v3') {
    throw const FormatException('An advanced diagnostic report is required.');
  }
}
