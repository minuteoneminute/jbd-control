import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/updates.dart';

Map<String, dynamic> manifest(List<int> bytes) => {
      'versionName': '1.0.2',
      'versionCode': 3,
      'size': bytes.length,
      'sha256': sha256.convert(bytes).toString(),
      'url':
          'https://github.com/minuteoneminute/jbd-control/releases/download/v1.0.2/JBD-Control-1.0.2.apk',
    };

void main() {
  test(
      'Release manifests require an official HTTPS APK, bounded size and a digest',
      () {
    final good = manifest([1, 2, 3]);
    expect(AppRelease.parse(good).code, 3);
    for (final change in [
      {'versionCode': '3'},
      {'versionName': 'latest'},
      {'size': 0},
      {'size': 300000000},
      {'sha256': 'wrong'},
      {
        'url':
            'http://github.com/minuteoneminute/jbd-control/releases/download/v1.0.2/x.apk'
      },
      {'url': 'https://github.com/other/repo/releases/download/v1/x.apk'},
      {'url': 'https://evil.example/x.apk'},
    ]) {
      expect(
          () => AppRelease.parse({...good, ...change}), throwsFormatException);
    }
  });
  test('Updater refuses insecure metadata requests before network access',
      () async {
    final client = HttpClient();
    try {
      await expectLater(
          githubGet(client, Uri.parse('http://github.com/example')),
          throwsFormatException);
    } finally {
      client.close(force: true);
    }
  });
  for (final corrupt in [false, true]) {
    test(
        'HTTP download validates ${corrupt ? 'corruption and removes the partial file' : 'size and digest before declaring it installable'}',
        () async {
      final dir = await Directory.systemTemp.createTemp('jbd-update-test-');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final expected = utf8.encode('verified apk test payload');
      server.listen((request) async {
        if (request.uri.path == '/manifest') {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(manifest(expected)));
        } else {
          final bytes = [...expected];
          if (corrupt) bytes[0] ^= 1;
          request.response.contentLength = bytes.length;
          request.response.add(bytes);
        }
        await request.response.close();
      });
      final updater = AppUpdater(
          directory: () async => dir,
          fetch: (client, uri) async {
            final request = await client.getUrl(Uri.parse(
                'http://127.0.0.1:${server.port}/${uri.path.endsWith('.apk') ? 'apk' : 'manifest'}'));
            return request.close();
          });
      try {
        await updater.check(force: true);
        expect(updater.available, true, reason: updater.error);
        await updater.download();
        expect(updater.downloaded, !corrupt);
        expect(updater.downloading, false);
        if (corrupt) {
          expect(updater.error, contains('SHA-256'));
          expect(dir.listSync(), isEmpty);
        } else {
          expect(await File('${dir.path}/jbd-3.apk').readAsBytes(), expected);
          expect(updater.progress, 1);
        }
      } finally {
        updater.dispose();
        await server.close(force: true);
        // This directory was created above solely for this test.
        final resolved = await dir.resolveSymbolicLinks();
        final tempRoot = await Directory.systemTemp.resolveSymbolicLinks();
        if (!resolved
            .startsWith('$tempRoot${Platform.pathSeparator}jbd-update-test-')) {
          throw StateError('Unexpected temporary test directory');
        }
        await Directory(resolved).delete(recursive: true);
      }
    });
  }
}
