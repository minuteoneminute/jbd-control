import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'package:jbd_companion/remote_api.dart';

void main() {
  test('JBD read -> Android gateway API -> actual server -> remote viewer',
      () async {
    final python = Platform.environment['RONIC_SERVER_PYTHON']!;
    final dir = await Directory.systemTemp.createTemp('ronic_e2e_');
    const writer = 'writer_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    const viewer = 'viewer_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    final config = File('${dir.path}/config.json');
    await config.writeAsString(jsonEncode({
      'gateways': {
        'test': {'writeToken': writer}
      },
      'viewers': [
        {
          'token': viewer,
          'gateways': ['test']
        }
      ]
    }));
    final available = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = available.port;
    await available.close();
    final process = await Process.start(
        python,
        [
          '-m',
          'uvicorn',
          'ronic_server:app_from_env',
          '--factory',
          '--host',
          '127.0.0.1',
          '--port',
          '$port',
          '--no-access-log'
        ],
        workingDirectory: '${Directory.current.parent.path}/server',
        environment: {
          'RONIC_CONFIG': config.path,
          'RONIC_DATABASE': '${dir.path}/readings.db'
        });
    final output = <int>[];
    process.stdout.listen(output.addAll);
    process.stderr.listen(output.addAll);
    try {
      final endpoint = 'http://127.0.0.1:$port';
      var healthy = false;
      for (var i = 0; i < 50; i++) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(milliseconds: 200);
        try {
          final response =
              await (await client.getUrl(Uri.parse('$endpoint/health')))
                  .close();
          healthy = response.statusCode == 200;
          await response.drain<void>();
        } catch (_) {/* Wait for this child server only. */} finally {
          client.close(force: true);
        }
        if (healthy) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(healthy, true, reason: utf8.decode(output, allowMalformed: true));
      final transport = DemoTransport();
      final basic = await transport.exchange(JbdProtocol.request(3));
      final cells = await transport.exchange(JbdProtocol.request(4));
      final sample = JbdProtocol.basic(basic.data)
          .withCells(JbdProtocol.cells(cells.data));
      final api = RemoteApi(allowLocalTest: true);
      final item = <String, Object?>{
        'id': 'DEMO',
        'name': 'DEMO RONIC',
        'model': 'DEMO JBD',
        'connected': true,
        'sample': {
          ...sample.toJson(),
          'time': sample.time.toUtc().toIso8601String()
        }
      };
      await api.publish(endpoint, 'test', writer, [item]);
      final remote = (await api.read(endpoint, viewer)).single;
      expect(remote.fresh, true);
      expect(remote.sample!.cells, sample.cells);
      expect(remote.sample!.current, sample.current);
      await api.publish(endpoint, 'test', writer, [
        {...item, 'connected': false}
      ]);
      expect((await api.read(endpoint, viewer)).single.fresh, false);
      await expectLater(
          api.publish(endpoint, 'test', viewer, [item]), throwsStateError);
      await api.publish(endpoint, 'test', writer, []);
      expect(await api.read(endpoint, viewer), isEmpty);
    } finally {
      process.kill();
      await process.exitCode;
      // All files belong to this freshly created, named fixture directory.
      for (final entity in dir.listSync()) {
        if (entity is File) await entity.delete();
      }
      await dir.delete();
    }
  },
      skip: Platform.environment['RONIC_SERVER_PYTHON'] == null
          ? 'Set RONIC_SERVER_PYTHON to a Python with server/requirements.txt installed.'
          : false);
}
