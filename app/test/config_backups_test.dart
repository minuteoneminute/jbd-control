import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/config_snapshot.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;

class RecordingTransport extends DemoTransport {
  final commands = <List<int>>[];
  @override
  Future<JbdFrame> exchange(List<int> request) {
    commands.add([...request]);
    return super.exchange(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Snapshots precede writes, initial is immutable, restore is isolated and backup failure stops writes',
      () async {
    final store = MemoryStore(), transport = RecordingTransport();
    final c = BmsController(
        automaticPolling: false,
        store: store,
        demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      final initial = (await store.configs('demo')).single;
      transport.commands.clear();
      await expectLater(
          c.saveParameters({...c.parameterValues, 0: 11000}), throwsStateError);
      expect(transport.commands.any((r) => r[1] == 0x5a), false);
      await c.service.authenticate('000000');
      await c.poll();
      await c.saveParameters({...c.parameterValues, 0: 11000});
      expect(c.parameterValues[0], 11000);
      expect(initial.values[0], 10000);
      final copies = await store.configs('demo');
      expect(copies.first.values[0], 10000);
      await c.saveParameters(c.restorationValues(initial),
          restoreFrom: initial);
      expect(c.parameterValues[0], 10000);
      expect((await store.configs('demo')).first.values[0], 11000);
      final foreign = ConfigSnapshot(
          id: 99,
          device: 'another-battery',
          model: initial.model,
          cellCount: initial.cellCount,
          chemistry: initial.chemistry,
          kind: 'initial',
          time: initial.time,
          values: initial.values);
      expect(() => c.restorationValues(foreign), throwsStateError);
      store.failBackup = true;
      transport.commands.clear();
      await expectLater(
          c.saveParameters({...c.parameterValues, 0: 12000}), throwsStateError);
      expect(transport.commands.any((r) => r[1] == 0x5a), false);
      expect(c.parameterValues[0], 10000);
      c.service.lock();
      expect(() => c.restorationValues(initial), throwsStateError);
      await store.clear('demo');
      expect(await store.configs('demo'), isNotEmpty);
    } finally {
      c.dispose();
    }
  });
}
