import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;

class ReportTransport extends DemoTransport {
  final commands = <List<int>>[];
  bool failParameters = false;
  @override
  Future<JbdFrame> exchange(List<int> request) {
    commands.add([...request]);
    if (failParameters && request[2] == 0xfa) {
      return Future.error(TimeoutException('Unsupported parameter read'));
    }
    return super.exchange(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Report reads only, identifies demo and does not infer write support',
      () async {
    final transport = ReportTransport();
    final c = BmsController(
        store: MemoryStore(), demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      transport.commands.clear();
      await c.collectBmsReport();
      expect(transport.commands.map((r) => r[2]), [3, 4, 5]);
      expect(transport.commands.every((r) => r[1] == 0xa5), true);
      final report = jsonDecode(await c.report());
      expect(report['demo'], true);
      expect(report['identity']['modelReportedByBms'], 'RONIC DEMO 12V 4S');
      expect(report['identity']['firmwareReported'], '2.1');
      expect(report['identity']['hardwareRevision'], isNull);
      expect(report['capabilities']['mosWrite'], 'notTested');
      expect(report['capabilities']['parametersV12Read'], 'unverified');
      expect(report['observedReads']['0x03']['dataHex'], isNotEmpty);
      expect(report.containsKey('history'), false);

      transport.commands.clear();
      await c.collectBmsReport(includeParameters: true);
      expect(transport.commands.map((r) => r[2]), [3, 4, 5, 0xfa]);
      expect(transport.commands.every((r) => r[1] == 0xa5), true);
      final extended = jsonDecode(await c.report());
      expect(extended['capabilities']['parametersV12Read'], 'validated');
      expect(extended['capabilities']['parametersV12Write'], 'notTested');
      expect(extended['parametersDecoded'], isNotEmpty);
      await c.selectSaved(SavedBattery('other', 'Other battery'));
      final other = jsonDecode(await c.report());
      expect(other['observedReads'], isEmpty);
      expect(other['diagnostics'], isEmpty);
      expect(other['parametersDecoded'], isEmpty);
    } finally {
      c.dispose();
    }
  });

  test(
      'Optional read timeout exports partial report and invalidates connection',
      () async {
    final transport = ReportTransport();
    final c = BmsController(
        store: MemoryStore(), demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.collectBmsReport(includeParameters: true);
      transport.failParameters = true;
      await c.collectBmsReport(includeParameters: true);
      final report = jsonDecode(await c.report());
      expect(report['reportCollection'], contains('Raport parțial'));
      expect(report['observedReads']['0xfa']['result'], 'failed');
      expect(report['capabilities']['parametersV12Read'], 'unverified');
      expect(report['parametersV12'], isEmpty);
      expect(report['sample'], isNotNull);
      expect(c.connected, false);
      expect(c.busy, false);
    } finally {
      c.dispose();
    }
  });
}
