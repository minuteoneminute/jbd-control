import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/remote_api.dart';

void main() {
  test('Remote endpoints require HTTPS and never accept credentials in URLs',
      () {
    for (final url in [
      'http://example.com',
      'https://secret@example.com',
      'https://example.com/?token=secret',
      'https://example.com/path',
      'https://example.com/#fragment'
    ]) {
      expect(() => remoteEndpoint(url), throwsArgumentError);
    }
    expect(remoteEndpoint('https://monitor.example.com').host,
        'monitor.example.com');
  });
  test(
      'Gateway sends only a snapshot; viewer reads; redirects never forward credentials',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final endpoint = 'http://127.0.0.1:${server.port}';
    final requests = <String>[];
    const token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    final listener = server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      expect(request.headers.value(HttpHeaders.authorizationHeader),
          'Bearer $token');
      request.response.headers.contentType = ContentType.json;
      if (request.method == 'POST') {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        expect(body.keys, ['batteries']);
        request.response.write('{"accepted":0}');
      } else {
        request.response.write('{"batteries":[]}');
      }
      await request.response.close();
    });
    try {
      final api = RemoteApi(allowLocalTest: true);
      await api.publish(endpoint, 'ronic-1', token, []);
      expect(await api.read(endpoint, token), isEmpty);
      expect(requests,
          ['POST /api/v1/gateways/ronic-1/batteries', 'GET /api/v1/batteries']);
    } finally {
      await listener.cancel();
      await server.close(force: true);
    }
  });
  test('Redirect responses are rejected instead of forwarding authorization',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var count = 0;
    final listener = server.listen((r) async {
      count++;
      r.response.statusCode = HttpStatus.temporaryRedirect;
      r.response.headers.set(HttpHeaders.locationHeader, '/other');
      await r.response.close();
    });
    try {
      await expectLater(
          RemoteApi(allowLocalTest: true).read(
              'http://127.0.0.1:${server.port}',
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
          throwsStateError);
      expect(count, 1);
    } finally {
      await listener.cancel();
      await server.close(force: true);
    }
  });
}
