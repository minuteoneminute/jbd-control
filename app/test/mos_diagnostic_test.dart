import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;

// Software-lock readback at idle, without device identifiers.
class SoftwareLockedMos extends DemoTransport {
  bool requested = false;
  final writes = <List<int>>[];
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    final register = request[2];
    if (register == 0xe1) {
      requested = true;
      writes.add(List.of(request));
      return const JbdFrame(0xe1, 0, []);
    }
    if (register == 3) {
      const hex =
          '053c0de94b997aa8000135060000000010002a3e0304010bb20000007aa84b990000';
      final bytes = [
        for (var i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16)
      ];
      bytes[2] = 0;
      bytes[3] = 0;
      if (!requested) bytes[16] = 0;
      return JbdFrame(3, 0, bytes);
    }
    if (register == 4) {
      return const JbdFrame(
          4, 0, [0x0d, 0x18, 0x0d, 0x19, 0x0d, 0x17, 0x0d, 0x18]);
    }
    return super.exchange(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Software lock plus accepted E1 does not confirm a MOS has switched off',
      () async {
    final transport = SoftwareLockedMos();
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await expectLater(c.setMos(true, false), throwsStateError);
      expect(c.sample!.fet, 3);
      expect(c.sample!.current, 0);
      expect(c.sample!.protections, 0x1000);
      expect(c.sample!.alarms, ['Blocare MOS prin software']);
      expect(c.sample!.dischargingEnabled, true);
      expect(c.mosWriteConfirmed, false);
      expect(c.error, contains('acceptată'));
      expect(c.error, contains('starea cerută nu este confirmată'));
      expect(c.error, contains('0.00 A'));
      expect(c.error, contains('nu confirmă singur oprirea unui MOS'));
      expect(transport.writes, [
        [0xdd, 0x5a, 0xe1, 2, 0, 2, 0xff, 0x1b, 0x77]
      ]);
      final report = jsonDecode(await c.report());
      expect(report['capabilities']['mosWrite'], 'acknowledgedButUnconfirmed');
      expect(report['lastMosOperation']['acknowledged'], true);
      expect(report['lastMosOperation']['stateConfirmed'], false);
      expect(report['lastMosOperation']['requested'],
          {'charge': true, 'discharge': false});
      expect(report['lastMosOperation']['readback']['discharge'], true);
      expect(report['lastMosOperation']['readback']['protections'], 4096);
      expect(report['readingIntervalSeconds'], 10);
      await c.selectSaved(SavedBattery('other', 'Other'));
      final other = jsonDecode(await c.report());
      expect(other['lastMosOperation'], isNull);
      expect(other['capabilities']['mosWrite'], 'notTested');
    } finally {
      c.dispose();
    }
  });
}
