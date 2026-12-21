import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/storage.dart';
import 'package:jbd_companion/transport.dart';
import 'package:jbd_companion/config_snapshot.dart';
import 'package:jbd_companion/service_intervention.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class MemoryStore extends HistoryStore {
  final rows = <String, List<BatterySample>>{};
  final logs = <String, List<Map<String, Object?>>>{};
  final snapshots = <ConfigSnapshot>[];
  bool failBackup = false;
  bool failIntervention = false;
  final records = <String, ServiceIntervention>{};
  @override
  Future<void> saveIntervention(ServiceIntervention value) async {
    if (failIntervention) throw StateError('Service storage unavailable');
    records[value.id] = value;
  }

  @override
  Future<List<ServiceIntervention>> interventions(String device) async =>
      records.values
          .where((r) => r.device == device)
          .toList()
          .reversed
          .toList();
  @override
  Future<void> saveConfig(String device, String model, int cells, int chemistry,
      Map<int, int> values,
      {bool beforeWrite = false}) async {
    if (failBackup) throw StateError('Backup storage unavailable');
    void add(String kind) => snapshots.add(ConfigSnapshot(
        id: snapshots.length + 1,
        device: device,
        model: model,
        cellCount: cells,
        chemistry: chemistry,
        kind: kind,
        time: DateTime.now(),
        values: values));
    if (!snapshots.any((s) => s.device == device && s.kind == 'initial')) {
      add('initial');
    }
    if (beforeWrite) add('beforeWrite');
  }

  @override
  Future<List<ConfigSnapshot>> configs(String device) async =>
      snapshots.where((s) => s.device == device).toList().reversed.toList();
  @override
  Future<void> open() async {}
  @override
  Future<void> add(String device, BatterySample sample) async =>
      (rows[device] ??= []).add(sample);
  @override
  Future<List<BatterySample>> samples(String device,
          {int limit = 3000}) async =>
      [...rows[device] ?? []];
  @override
  Future<void> event(String device, String message) async =>
      (logs[device] ??= []).insert(0,
          {'message': message, 'time': DateTime.now().millisecondsSinceEpoch});
  @override
  Future<List<Map<String, Object?>>> events(String device) async =>
      logs[device] ?? [];
  @override
  Future<void> clear(String device) async {
    rows.remove(device);
    logs.remove(device);
  }

  @override
  Future<void> close() async {}
}

class RefusingMos extends DemoTransport {
  @override
  Future<JbdFrame> exchange(List<int> request) => request[2] == 0xe1
      ? Future.value(const JbdFrame(0xe1, 0, []))
      : super.exchange(request);
}

class PartialWriteTransport extends DemoTransport {
  final List<List<int>> commands = [];
  @override
  Future<JbdFrame> exchange(List<int> request) {
    commands.add([...request]);
    if (request[1] == 0x5a && request[2] == 0xfa && request[5] == 8) {
      return Future.error(StateError('Simulated parameter rejection'));
    }
    return super.exchange(request);
  }
}

class FailingStore extends MemoryStore {
  @override
  Future<void> add(String device, BatterySample sample) async =>
      throw StateError('Disk unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Storage failures remain visible even after successful Bluetooth polling',
      () async {
    final c = BmsController(automaticPolling: false, store: FailingStore());
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      expect(c.connected, true);
      expect(c.storageError, contains('Disk unavailable'));
      await c.poll();
      expect(c.storageError, contains('Disk unavailable'));
      expect(c.error, isEmpty);
    } finally {
      c.dispose();
    }
  });
  test('Demo uses complete polling, readback, settings and isolated storage',
      () async {
    final c = BmsController(automaticPolling: false, store: MemoryStore());
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      expect(c.connected, true);
      expect(c.sample!.cells.length, 16);
      expect(c.history.length, 1);
      expect(c.canControl, true);
      expect(c.batteries, isEmpty);
      await c.setMos(true, false);
      expect(c.sample!.dischargingEnabled, false);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      final next = {...c.parameterValues, 0: 11000};
      await c.saveParameters(next);
      expect(c.parameterValues[0], 11000);
      expect(
          c.events.any((e) =>
              (e['message'] as String).contains('confirmate prin recitire')),
          true);
      await c.disconnect();
      expect(c.fresh, false);
      expect(c.canControl, false);
      await expectLater(c.setMos(true, true), throwsStateError);
      await c.clearHistory();
      expect(c.history, isEmpty);
    } finally {
      c.dispose();
    }
  });
  test(
      'Positive command acknowledgement without matching readback is a failure',
      () async {
    final c = BmsController(
        automaticPolling: false,
        store: MemoryStore(),
        demoTransportFactory: RefusingMos.new);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await expectLater(c.setMos(true, false), throwsStateError);
      expect(c.sample!.dischargingEnabled, true);
      expect(c.error, contains('starea cerută nu este confirmată'));
      expect(c.busy, false);
    } finally {
      c.dispose();
    }
  });
  test('Old sample cannot authorize writes', () async {
    final c = BmsController(automaticPolling: false, store: MemoryStore());
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      c.sample = BatterySample.fromJson({
        ...c.sample!.toJson(),
        'time': DateTime.now()
            .subtract(const Duration(minutes: 2))
            .toIso8601String()
      });
      expect(c.fresh, false);
      await expectLater(c.readParameters(), throwsStateError);
    } finally {
      c.dispose();
    }
  });
  test(
      'Partial configuration writes attempt factory exit and require a new read',
      () async {
    final transport = PartialWriteTransport();
    final c = BmsController(
        automaticPolling: false,
        store: MemoryStore(),
        demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      final next = {...c.parameterValues, 0: 11000, 8: 3301};
      await expectLater(c.saveParameters(next), throwsStateError);
      expect(c.parameterValues, isEmpty);
      expect(transport.commands.any((r) => r[1] == 0x5a && r[2] == 1), true);
      await expectLater(c.saveParameters(next), throwsStateError);
      await c.readParameters();
      expect(c.parameterValues[0], 11000);
      expect(c.parameterValues[8], 3281);
    } finally {
      c.dispose();
    }
  });
  test('Configuration changed by another client is never overwritten silently',
      () async {
    final transport = DemoTransport();
    final c = BmsController(
        automaticPolling: false,
        store: MemoryStore(),
        demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      final next = {...c.parameterValues, 0: 11000};
      await transport.exchange(JbdProtocol.request(0xfa,
          write: true, data: [0, 0, 1, ...JbdProtocol.bytes(12000)]));
      await expectLater(c.saveParameters(next), throwsStateError);
      expect(c.parameterValues[0], 12000);
    } finally {
      c.dispose();
    }
  });
  test('Service record stores verified values and survives clearing history',
      () async {
    final store = MemoryStore();
    final c = BmsController(automaticPolling: false, store: store);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      final before = {...c.parameterValues};
      await c.saveParameters({...before, 0: 11000},
          reason: 'Conform specificației');
      final record = store.records.values.single;
      expect(record.before, before);
      expect(record.requested[0], 11000);
      expect(record.actual?[0], 11000);
      expect(record.status, 'verified');
      await c.clearHistory();
      expect(await store.interventions('demo'), hasLength(1));
    } finally {
      c.dispose();
    }
  });
  test('Missing Service audit storage prevents every hardware write', () async {
    final store = MemoryStore()..failIntervention = true;
    final transport = PartialWriteTransport();
    final c = BmsController(
        automaticPolling: false,
        store: store,
        demoTransportFactory: () => transport);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      await expectLater(
          c.saveParameters({...c.parameterValues, 0: 11000}), throwsStateError);
      expect(transport.commands.where((r) => r[1] == 0x5a), isEmpty);
    } finally {
      c.dispose();
    }
  });
  test(
      'Partial writes leave an uncertain Service record without invented readback',
      () async {
    final store = MemoryStore();
    final c = BmsController(
        automaticPolling: false,
        store: store,
        demoTransportFactory: PartialWriteTransport.new);
    await c.initialize();
    try {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
      await c.service.authenticate('000000');
      await c.poll();
      await expectLater(
          c.saveParameters({...c.parameterValues, 0: 11000, 8: 3301}),
          throwsStateError);
      final record = store.records.values.single;
      expect(record.status, 'uncertain');
      expect(record.actual, isNull);
      expect(record.result, contains('Simulated parameter rejection'));
    } finally {
      c.dispose();
    }
  });
}
