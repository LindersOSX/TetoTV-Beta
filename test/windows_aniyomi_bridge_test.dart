import 'package:anime_tv/features/aniyomi/data/aniyomi_gateway.dart';
import 'package:anime_tv/features/settings/data/settings_extension_bundle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test(
    'Windows uses the same scheduling and opaque manga-image contract',
    () async {
      final methods = <String>[];
      final gateway = AniyomiGateway(
        desktopInvoke: (method, arguments) async {
          methods.add(method);
          return {
            'ok': true,
            'data': switch (method) {
              'configure' => {'maxConcurrentRequests': 2},
              'status' => {'available': true, 'isolatedProcess': true},
              'request' => {
                'pages': [
                  {'index': 0, 'imageCapability': 'a' * 43},
                ],
              },
              'fetchImage' => Uint8List.fromList([1, 2, 3]),
              _ => <String, dynamic>{},
            },
          };
        },
      );
      expect(gateway.supportedPlatform, isTrue);
      await gateway.configure(true, revokeApprovals: false);
      expect((await gateway.call('status'))['isolatedProcess'], isTrue);
      final result = await gateway.request({
        'extensionId': 'aniyomi:manga:fixture.source',
        'operation': 'pages',
        'sourceId': '1',
        'url': '/chapter',
      });
      final page = (result['pages'] as List).single as Map;
      expect(page.containsKey('url'), isFalse);
      expect(page.containsKey('headers'), isFalse);
      final capability = page['imageCapability'] as AniyomiImageCapability;
      expect(await capability.load(), [1, 2, 3]);
      await gateway.configure(false, revokeApprovals: false);
      await expectLater(capability.load(), throwsA(isA<AniyomiFailure>()));
      expect(
        methods,
        containsAllInOrder([
          'configure',
          'status',
          'request',
          'fetchImage',
          'configure',
        ]),
      );
      gateway.dispose();
    },
  );

  test(
    'Windows transfer stages verified code separately from committing approvals',
    () async {
      final methods = <String>[];
      final bridge = WindowsSettingsExtensionBridge(
        invoke: (method, args) async {
          methods.add(method);
          return {
            'ok': true,
            'data': method == 'exportExtensions'
                ? <dynamic>[]
                : method == 'prepareExtensions'
                ? {'token': 'b' * 32}
                : <String, dynamic>{},
          };
        },
      );
      expect(await bridge.exportNative(), isEmpty);
      final token = await bridge.prepareNative([
        {'identity': 'bridge mock, not an APK'},
      ]);
      expect(token, 'b' * 32);
      expect(methods, isNot(contains('commitExtensions')));
      await bridge.commitNative(token!);
      await bridge.discardNative(token);
      expect(
        methods,
        containsAllInOrder([
          'exportExtensions',
          'prepareExtensions',
          'commitExtensions',
          'discardExtensions',
        ]),
      );
    },
  );

  test(
    'Windows transfer rejects failed verification before activation',
    () async {
      final methods = <String>[];
      final bridge = WindowsSettingsExtensionBridge(
        invoke: (method, args) async {
          methods.add(method);
          return method == 'configure'
              ? {'ok': true, 'data': <String, dynamic>{}}
              : {'ok': false, 'error': 'apk_signature_invalid_or_multisigner'};
        },
      );
      await expectLater(bridge.prepareNative([{}]), throwsFormatException);
      expect(methods, isNot(contains('commitExtensions')));
    },
  );
}
