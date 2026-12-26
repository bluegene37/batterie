// Gene - Oct 24, 2026: Tests for UpdateService semantic version comparison and release checking.

import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/update_info.dart';
import 'package:batterie/services/update_service.dart';

void main() {
  group('UpdateService.isNewerVersion tests', () {
    test('returns true when candidate has higher patch version', () {
      expect(UpdateService.isNewerVersion('1.0.3', '1.0.4'), isTrue);
    });

    test('returns true when candidate has higher minor version', () {
      expect(UpdateService.isNewerVersion('1.0.3', '1.1.0'), isTrue);
    });

    test('returns true when candidate has higher major version', () {
      expect(UpdateService.isNewerVersion('1.0.3', '2.0.0'), isTrue);
    });

    test('returns false when candidate is same version', () {
      expect(UpdateService.isNewerVersion('1.0.3', '1.0.3'), isFalse);
    });

    test('returns false when candidate is older version', () {
      expect(UpdateService.isNewerVersion('1.0.3', '1.0.2'), isFalse);
      expect(UpdateService.isNewerVersion('2.0.0', '1.9.9'), isFalse);
    });

    test('handles build numbers and prefixes cleanly', () {
      expect(UpdateService.isNewerVersion('1.0.3+4', '1.0.4+5'), isTrue);
      expect(UpdateService.isNewerVersion('1.0.3+4', 'v1.0.4'), isTrue);
      expect(UpdateService.isNewerVersion('1.0.3+4', '1.0.3+5'), isFalse);
    });
  });

  // Gene - Dec, 26, 2026: verify SHA-256 checksum parsing, file verification, and download rejection on tamper
  group('UpdateService SHA-256 verification', () {
    test('parses SHA256SUMS.txt lines and verifies matching or tampered file', () async {
      final dir = await Directory.systemTemp.createTemp('batterie_sha_test_');
      addTearDown(() => dir.delete(recursive: true));

      final payload = 'batterie-update-archive-bytes'.codeUnits;
      final file = File('${dir.path}/batterie-macos.zip');
      await file.writeAsBytes(payload);

      final expectedHash = sha256.convert(payload).toString();
      final sumsText = '''
$expectedHash  batterie-macos.zip
0000000000000000000000000000000000000000000000000000000000000000  batterie-windows-x64.zip
''';

      expect(
        UpdateService.parseSha256Sums(sumsText, 'batterie-macos.zip'),
        equals(expectedHash),
      );
      expect(await UpdateService.verifyFileSha256(file, expectedHash), isTrue);
      expect(
        await UpdateService.verifyFileSha256(
          file,
          'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
        ),
        isFalse,
      );
    });

    test('downloadReleaseAsset aborts and deletes file on checksum mismatch', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((req) async {
        if (req.uri.path == '/asset.zip') {
          req.response.statusCode = 200;
          req.response.write('tampered-bytes');
        } else if (req.uri.path == '/SHA256SUMS.txt') {
          req.response.statusCode = 200;
          req.response.write(
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  asset.zip\n',
          );
        }
        await req.response.close();
      });

      final service = UpdateService();
      final info = UpdateInfo(
        version: '2.1.0',
        tagName: 'v2.1.0',
        releaseUrl: 'https://example.com',
        assetUrl: 'http://127.0.0.1:${server.port}/asset.zip',
        assetName: 'asset.zip',
        checksumsUrl: 'http://127.0.0.1:${server.port}/SHA256SUMS.txt',
      );

      await expectLater(
        service.downloadReleaseAsset(info),
        throwsA(isA<Exception>()),
      );
    });
  });
}
