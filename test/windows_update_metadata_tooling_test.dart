import 'dart:convert';
import 'dart:io';

import 'package:anime_tv/features/settings/data/windows_update_release_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test(
    'hosted verification enforces the Public and Beta tag boundary',
    () async {
      final bash = Platform.isWindows
          ? 'C:/Program Files/Git/bin/bash.exe'
          : 'bash';
      if (Platform.isWindows && !File(bash).existsSync()) return;
      final workflow =
          loadYaml(
                File(
                  '.github/workflows/verify-release-assets.yml',
                ).readAsStringSync(),
              )
              as YamlMap;
      final steps = workflow['jobs']['verify-assets']['steps'] as YamlList;
      final script =
          steps.whereType<YamlMap>().singleWhere(
                (step) => step['id'] == 'channel',
              )['run']
              as String;
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-release-channels-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/verify-tag.sh');
      await file.writeAsString(script);
      for (final (repo, tag, channel) in [
        ('TetoTV-Public', 'v1.0', 'Public'),
        ('TetoTV-Public', 'v1.4', 'Public'),
        ('TetoTV-Public', 'v0.1', 'Public'),
        ('TetoTV-Public', 'v0.0', null),
        ('TetoTV-Public', 'v1.01', null),
        ('TetoTV-Public', 'v1.65536', null),
        ('TetoTV-Public', 'v1.0.91', null),
        ('TetoTV-Public', 'v1.0-test', null),
        ('TetoTV-Beta', 'v1.0.91', 'Beta'),
        ('TetoTV-Beta', 'v2.0.80', 'Beta'),
        ('TetoTV-Beta', 'v1.0', null),
        ('untrusted-fork', 'v1.0', null),
      ]) {
        final output = File('${directory.path}/output');
        await output.writeAsString('');
        final result = await Process.run(
          bash,
          [file.path],
          environment: {
            'GITHUB_REPOSITORY': 'LindersOSX/$repo',
            'RELEASE_TAG': tag,
            'GITHUB_OUTPUT': output.path,
          },
        );
        expect(
          result.exitCode,
          channel == null ? isNonZero : isZero,
          reason: '$repo $tag: ${result.stdout} ${result.stderr}',
        );
        expect(
          (await output.readAsString()).trim(),
          channel == null ? isEmpty : 'name=$channel',
        );
      }
    },
  );

  test('source and Windows payload tools accept Public and Beta versions', () {
    for (final path in [
      'tool/release/build_source_bundle.ps1',
      'tool/release/verify_windows_release_payload.ps1',
    ]) {
      final script = File(path).readAsStringSync();
      final pattern = RegExp(
        r"'\(\?m\)(\^version:.*?)'",
      ).firstMatch(script)!.group(1)!;
      final version = RegExp(pattern, multiLine: true);
      for (final name in ['1.0', '1.2', '1.0.90', '2.0.80']) {
        final match = version.firstMatch('version: $name+410090\n')!;
        expect(match.group(1), name, reason: path);
        expect(match.group(2), '410090', reason: path);
      }
      for (final invalid in ['1', '1.0.0.1', '3.0', '1.0+0', '1.0']) {
        expect(version.hasMatch('version: $invalid\n'), isFalse, reason: path);
      }
    }
  });

  test(
    'Public packaging overrides cannot change the shared build code',
    () async {
      final sharedBuild = int.parse(
        RegExp(
          r'^version: .+\+(\d+)$',
          multiLine: true,
        ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!,
      );
      final directory = await Directory.systemTemp.createTemp('tetotv-public-');
      try {
        final placeholder = File('${directory.path}/input.txt');
        await placeholder.writeAsString('not an installable payload');
        final scripts = <String, List<String>>{
          'build_source_bundle.ps1': [
            '-OutputPath',
            '${directory.path}/source.zip',
          ],
          'verify_windows_release_payload.ps1': [
            '-InstallerPath',
            placeholder.path,
            '-AppSourcePath',
            placeholder.path,
          ],
          'verify_release_apk.ps1': [
            '-ApkPath',
            placeholder.path,
            '-Channel',
            'Public',
          ],
          'verify_release_payloads.ps1': [
            '-Channel',
            'Public',
            '-ApkPath',
            placeholder.path,
            '-NativeSourcePath',
            placeholder.path,
            '-ChecksumsPath',
            placeholder.path,
            '-ReleaseNotesPath',
            placeholder.path,
          ],
        };
        for (final entry in scripts.entries) {
          final result = await Process.run('pwsh', [
            '-NoProfile',
            '-File',
            'tool/release/${entry.key}',
            ...entry.value,
            '-PublicVersion',
            '0.1',
            '-PublicBuildNumber',
            '${sharedBuild + 1}',
          ]);
          expect(result.exitCode, isNot(0), reason: entry.key);
          expect(
            '${result.stdout}\n${result.stderr}',
            contains('match the shared build code'),
            reason: entry.key,
          );
        }
        expect(File('${directory.path}/source.zip').existsSync(), isFalse);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('draft metadata action is manual, main-only and does not publish', () {
    final workflow =
        loadYaml(
              File(
                '.github/workflows/prepare-windows-update.yml',
              ).readAsStringSync(),
            )
            as YamlMap;
    final triggers = workflow['on'] as YamlMap;
    expect(triggers.keys, ['workflow_dispatch']);
    final job = (workflow['jobs'] as YamlMap)['prepare-metadata'] as YamlMap;
    expect(job['if'], contains("github.ref == 'refs/heads/main'"));
    expect(job['runs-on'], 'windows-latest');
    final script = File(
      'tool/release/prepare_windows_update.ps1',
    ).readAsStringSync();
    expect(script, contains("'release', 'upload'"));
    expect(script, isNot(contains("'release', 'create'")));
    expect(script, isNot(contains("'release', 'edit'")));
    expect(script, isNot(contains("'--clobber'")));
    expect(script, contains('Read-Draft'));
    expect(script, contains('Assert-DownloadedAsset'));
  });

  test(
    'offline draft preparation checks generation safety and compatibility',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-windows-metadata-',
      );
      try {
        final result = await Process.run('pwsh', [
          '-NoProfile',
          '-File',
          'tool/release/tests/prepare_windows_update_test.ps1',
          '-WorkDirectory',
          directory.path,
        ]);
        expect(
          result.exitCode,
          0,
          reason: '${result.stdout}\n${result.stderr}',
        );
        expect(
          result.stdout.toString(),
          contains('offline Windows metadata checks'),
        );
        final metadata = jsonDecode(
          File(
            '${directory.path}/windows-update-fixtures/upload_new/TetoTV-v1.0.89-windows-x64-update.json',
          ).readAsStringSync(),
        );
        final legacy = WindowsUpdateManifest.parse(
          metadata,
          expectedVersion: '1.0.89',
        );
        expect(legacy.build, 410089);
        expect(legacy.size, 1024 * 1024);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'release workflow bash syntax and optional JSON asset set remain valid',
    () async {
      final text = File(
        '.github/workflows/verify-release-assets.yml',
      ).readAsStringSync();
      expect(text, contains('legacy_windows_metadata=false'));
      expect(
        text,
        contains(
          r'expected_assets+=("${app_source_name}" "${windows_installer_name}")',
        ),
      );
      expect(text, contains(r'expected_assets+=("${windows_json_name}")'));
      expect(
        text,
        contains(
          'Windows update assets require an uploaded state and a GitHub SHA-256 digest.',
        ),
      );
      final workflow = loadYaml(text) as YamlMap;
      final steps =
          (((workflow['jobs'] as YamlMap)['verify-assets'] as YamlMap)['steps']
              as YamlList);
      final bash = Platform.isWindows
          ? 'C:/Program Files/Git/bin/bash.exe'
          : 'bash';
      if (Platform.isWindows && !File(bash).existsSync()) return;
      final directory = await Directory.systemTemp.createTemp(
        'tetotv-workflow-syntax-',
      );
      try {
        var index = 0;
        for (final step in steps.whereType<YamlMap>()) {
          if (step['shell'] != 'bash') continue;
          // Use a file, matching Actions, rather than a command-line argument
          // that Windows can truncate for a long release-verification script.
          final script = File('${directory.path}/step-${index++}.sh');
          await script.writeAsString(step['run'] as String);
          final result = await Process.run(bash, [
            '-n',
            script.path.replaceAll('\\', '/'),
          ]);
          expect(
            result.exitCode,
            0,
            reason: '${step['name']}: ${result.stderr}',
          );
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
