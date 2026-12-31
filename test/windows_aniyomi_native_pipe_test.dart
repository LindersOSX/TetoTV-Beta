import 'dart:io';

import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/aniyomi/data/windows_aniyomi_runtime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Opt-in offline integration: our signed fixtures only, never community APKs,
/// app account storage, live providers or network content.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native discovery batches and controller restart use the real Dart pipe',
    () async {
      final bundle = Directory('build/windows-aniyomi/runtime').absolute.path;
      final temporary = await Directory(
        'build/windows-aniyomi',
      ).createTemp('dart-pipe-fixture-');
      final state = p.join(temporary.absolute.path, 'windows-aniyomi');
      final processes = <Process>[];
      final runtime = WindowsAniyomiRuntime.forTesting(() async {
        final process = await Process.start(
          p.join(bundle, 'java/bin/java.exe'),
          [
            '-Xmx384m',
            '-XX:+DisableAttachMechanism',
            '-XX:-UsePerfData',
            '-cp',
            '${p.join(bundle, 'tetotv-extension-host.jar')};${p.join(bundle, 'lib', '*')}',
            'dev.animetv.anime_tv.aniyomi.WindowsControlHost',
          ],
          workingDirectory: bundle,
          includeParentEnvironment: false,
          environment: {
            for (final name in ['SystemRoot', 'WINDIR'])
              name: ?Platform.environment[name],
            'TEMP': temporary.absolute.path,
            'TMP': temporary.absolute.path,
          },
        );
        processes.add(process);
        final connection = WindowsAniyomiConnection(process);
        expect(
          (await connection.call('initialize', {'root': state}))['ok'],
          isTrue,
        );
        return connection;
      });
      addTearDown(() async {
        await runtime.close();
        for (final process in processes) {
          process.kill();
          await process.exitCode;
        }
      });
      final gateway = AniyomiGateway(
        supportedPlatform: true,
        desktopInvoke: runtime.invoke,
      );
      addTearDown(gateway.dispose);
      await gateway.configure(true, revokeApprovals: false);
      final identities = <String>[];
      for (final kind in ['anime', 'manga']) {
        final inspection = await gateway.call('inspect', {
          'path': File(
            'android/app/src/androidTest/assets/aniyomi-fixture-$kind.apk',
          ).absolute.path,
          'kind': kind,
        });
        final identity = await gateway.call('approve', {
          'inspectionId': inspection['inspectionId'],
        });
        identities.add(identity['extensionId'] as String);
      }
      for (var batch = 0; batch < 7; batch++) {
        final results = await Future.wait([
          for (final id in identities)
            gateway.request({'operation': 'sources', 'extensionId': id}),
        ]);
        for (final result in results) {
          expect(result['sources'], hasLength(1));
        }
      }
      // Simulate only our test controller terminating, not the running app.
      processes.single.kill();
      await processes.single.exitCode;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final recovered = await Future.wait([
        for (final id in identities)
          gateway.request({'operation': 'sources', 'extensionId': id}),
      ]);
      expect(
        recovered.every((reply) => (reply['sources'] as List).length == 1),
        isTrue,
      );
      expect(processes, hasLength(2));
      expect((await gateway.call('list'))['extensions'], hasLength(2));
    },
    skip:
        !Platform.isWindows ||
        Platform.environment['TETO_WINDOWS_ANIYOMI_NATIVE_CHECKS'] != '1',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
