import 'dart:convert';
import 'dart:io';
import 'package:anime_tv/features/marketplace/data/source_pairing_client.dart';
import 'package:anime_tv/features/marketplace/domain/source_pairing.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'phone_setup_crypto_integration_test.dart' as existing;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  existing.main();
  testWidgets(
    'real device P-256 decrypts independent WebCrypto HTTP links and rejects tampering',
    (_) async {
      const pairingId = 'http_pairing_fixture_12345';
      const personalLink =
          'https://addon.example/config/manifest.json?auth=synthetic-secret';
      var key = '';
      Map<String, dynamic>? envelope;
      Object? acknowledgement;
      final dio = Dio(BaseOptions(baseUrl: 'https://pair.example/'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            Object body;
            if (options.path.endsWith('health')) {
              body = {
                'status': 'ok',
                'source_pairing': true,
                'source_pairing_version': 4,
              };
            } else if (options.method == 'POST' &&
                options.path.endsWith('complete')) {
              acknowledgement = options.data;
              body = <String, Object?>{};
            } else if (options.method == 'POST') {
              key = (options.data as Map)['device_public_key'] as String;
              body = {
                'pairing_id': pairingId,
                'device_code': 'A' * 43,
                'user_code': 'ABCD-EFGH',
                'verification_uri': 'https://pair.example/source-pair',
                'verification_uri_complete':
                    'https://pair.example/source-pair?code=ABCD-EFGH#key=$key',
                'expires_at': DateTime.now()
                    .add(const Duration(minutes: 10))
                    .toUtc()
                    .toIso8601String(),
                'interval': 3,
                'source_types': ['http_addon'],
              };
            } else {
              body = {
                'status': 'submitted',
                'repository_urls': [],
                'manifest_urls': [],
                'http_addon_envelope': envelope,
                'http_addon_count': 1,
              };
            }
            handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: body),
            );
          },
        ),
      );
      final client = SourcePairingClient(
        baseUrl: 'https://pair.example',
        dio: dio,
      );
      await client.ensureReady();
      final session = await client.createSession();
      expect(session.confirmationCode, matches(r'^\d{6}$'));
      final generated = await Process.run('node', [
        '-e',
        _encrypt,
        key,
        pairingId,
      ]);
      expect(generated.exitCode, 0, reason: generated.stderr.toString());
      envelope = Map<String, dynamic>.from(
        jsonDecode(generated.stdout.toString()) as Map,
      );
      expect(envelope.toString(), isNot(contains('synthetic-secret')));
      final result = await client.poll(session);
      expect(result.payload!.httpAddonUrls, [personalLink]);
      await client.acknowledge(
        session,
        const SourceImportSummary(httpAddonsAdded: 1),
      );
      expect(acknowledgement, containsPair('http_addons_saved', 1));
      expect(acknowledgement.toString(), isNot(contains('synthetic-secret')));
      final original = envelope['ciphertext'] as String;
      final bytes = base64Url.decode(base64Url.normalize(original))..[0] ^= 1;
      envelope['ciphertext'] = base64Url.encode(bytes).replaceAll('=', '');
      await expectLater(client.poll(session), throwsFormatException);
    },
  );
}

const _encrypt = r'''
(async()=>{const c=require('node:crypto').webcrypto;const pub=Buffer.from(process.argv[1],'base64url');const context=new TextEncoder().encode(process.argv[2]);const remote=await c.subtle.importKey('raw',pub,{name:'ECDH',namedCurve:'P-256'},false,[]);const pair=await c.subtle.generateKey({name:'ECDH',namedCurve:'P-256'},true,['deriveBits']);const shared=await c.subtle.deriveBits({name:'ECDH',public:remote},pair.privateKey,256);const seed=await c.subtle.importKey('raw',shared,'HKDF',false,['deriveKey']);const key=await c.subtle.deriveKey({name:'HKDF',hash:'SHA-256',salt:context,info:new TextEncoder().encode('tetotv-source-v1')},seed,{name:'AES-GCM',length:256},false,['encrypt']);const iv=c.getRandomValues(new Uint8Array(12));const ciphertext=await c.subtle.encrypt({name:'AES-GCM',iv,additionalData:context},key,new TextEncoder().encode(JSON.stringify({version:1,http_addon_urls:['https://addon.example/config/manifest.json?auth=synthetic-secret']})));console.log(JSON.stringify({version:1,algorithm:'P-256-HKDF-SHA256-AES-256-GCM',ephemeral_public_key:Buffer.from(await c.subtle.exportKey('raw',pair.publicKey)).toString('base64url'),iv:Buffer.from(iv).toString('base64url'),ciphertext:Buffer.from(ciphertext).toString('base64url')}));})().catch(()=>process.exit(1));
''';
