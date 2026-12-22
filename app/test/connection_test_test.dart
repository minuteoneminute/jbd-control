import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/bms_monitoring_protocol.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/connection_test.dart';
import 'package:jbd_companion/connection_test_store.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'bms_monitoring_connection_test.dart' show BatteryGattSimulator;
import 'bms_monitoring_protocol_test.dart' show monitoringFixture;
import 'controller_test.dart' show MemoryStore;

const target = TestBatteryTarget('AA:BB:CC:DD:EE:91', 'Baterie de test');
const jbd = BatteryConnectionOptions(ConnectionProtocol.jbd);
const legacy = BatteryConnectionOptions(ConnectionProtocol.bmsMonitoring10,
    preferResponse: true);

class TestReadLink extends BleTransport {
  final List<BatteryConnectionOptions> candidates;
  final bool fails, failOpen, failParameters, mismatchedCells;
  final Completer<void>? gate;
  bool closed = false;
  final requests = <List<int>>[];
  final demo = DemoTransport();
  TestReadLink(BatteryConnectionOptions? options, this.candidates,
      {this.fails = false,
      this.failOpen = false,
      this.failParameters = false,
      this.mismatchedCells = false,
      this.gate})
      : super(BluetoothDevice.fromId(target.id), (_) {},
            connectionOptions: options, readOnly: true) {
    services.add({'uuid': 'test-profile', 'characteristics': <Object>[]});
  }
  @override
  List<BatteryConnectionOptions> get readCandidates => candidates;
  @override
  bool get monitoringOnly => connectionOptions?.isJbd == false;
  @override
  bool get withoutResponse => !(connectionOptions?.preferResponse ?? false);
  @override
  Map<String, Object?> get telemetryDiagnostic =>
      {'protocol': 'bmsMonitoring', 'variant': '0x10'};
  @override
  Future<String> open({bool discoveryOnly = false}) async {
    if (failOpen) throw TimeoutException('Connection failed');
    if (gate != null) await gate!.future;
    if (closed) throw StateError('Closed during connection');
    return 'Simulated GATT';
  }

  @override
  Future<Map<String, String>> readDeviceInformation() async =>
      {'model': 'SIMULATED'};
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    requests.add(List.of(request));
    if (fails || (failParameters && request[2] == 0xfa)) {
      throw TimeoutException('No reply');
    }
    final frame = await demo.exchange(request);
    return mismatchedCells && request[2] == 4
        ? const JbdFrame(4, 0, [0x0c, 0xe4])
        : frame;
  }

  @override
  Future<BatterySample> readTelemetry() async {
    final request =
        BmsMonitoringProtocol.request(connectionOptions!.monitoringVariant!);
    requests.add(request);
    trace.add({'direction': 'tx', 'hex': '7f1002061059'});
    if (fails) throw TimeoutException('No reply');
    return BmsMonitoringProtocol.sample(
        monitoringFixture(connectionOptions!.monitoringVariant!));
  }

  @override
  Future<void> close() async {
    closed = true;
    if (gate != null && !gate!.isCompleted) gate!.complete();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Discovery alone does not establish a protocol; unsupported reports remain exportable',
      () async {
    final snapshots = <String>[];
    var links = 0;
    final runner = ConnectionTestRunner(
        save: (r) async => snapshots.add(r.encode()),
        factory: (_, options, log) {
          links++;
          return TestReadLink(options, []);
        });
    try {
      await runner.start(target, 'test');
      expect(links, 1);
      expect(runner.report!.data['status'], 'unsupported');
      expect(runner.report!.successfulOptions, isNull);
      final saved = jsonDecode(snapshots.last);
      expect(saved['device']['id'], target.id);
      expect(saved['discovery']['services'], isNotEmpty);
      expect(saved['discovery']['deviceInformation']['model'], 'SIMULATED');
      expect(saved['capabilities']['writeAccess'], 'notTested');
    } finally {
      runner.dispose();
    }
  });
  test(
      'Discovery retries a failed connection on a fresh link and retains both attempts',
      () async {
    final links = <TestReadLink>[];
    final runner = ConnectionTestRunner(
        save: (_) async {},
        factory: (_, options, log) {
          expect(links.every((l) => l.closed), true);
          final link = TestReadLink(options, [jbd], failOpen: links.isEmpty);
          links.add(link);
          return link;
        });
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success');
      final attempts = runner.report!.data['discovery']['attempts'] as List;
      expect(attempts, hasLength(2));
      expect(attempts.first['status'], 'failed');
      expect(attempts.first['error'], contains('Connection failed'));
      expect(attempts.last['status'], 'received');
      expect(links, hasLength(3));
      expect(links.every((l) => l.closed), true);
    } finally {
      runner.dispose();
    }
  });
  test(
      'Candidates run on fresh links; a validated legacy result stops retries and saves raw replies',
      () async {
    final links = <TestReadLink>[];
    final snapshots = <String>[];
    final runner = ConnectionTestRunner(
        save: (r) async => snapshots.add(r.encode()),
        factory: (_, options, log) {
          expect(links.every((l) => l.closed), true);
          final link = TestReadLink(options, [jbd, legacy],
              fails: options?.isJbd == true);
          links.add(link);
          return link;
        });
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success',
          reason: runner.report!.encode());
      expect(runner.report!.attempts, hasLength(2));
      expect(runner.report!.sample!.sourceProtocol, 'bmsMonitoring');
      expect(runner.report!.successfulOptions!.toJson(), legacy.toJson());
      expect(runner.report!.data['parameters']['status'], 'unsupported');
      expect(runner.report!.attempts.last['trace'], isNotEmpty);
      expect(runner.report!.data['capabilities']['readableFields'],
          contains('batteryTemperatures'));
      expect(links.every((l) => l.closed), true);
      expect(snapshots.any((v) => jsonDecode(v)['attempts'].length == 1), true);
      expect(
          ConnectionTestReport.fromJson(jsonDecode(snapshots.last)).sample!.soc,
          50);
    } finally {
      runner.dispose();
    }
  });
  test(
      'JBD configuration is read without a PIN; writes and unknown register sweeps never occur',
      () async {
    final links = <TestReadLink>[];
    final runner = ConnectionTestRunner(
        save: (_) async {},
        factory: (_, options, log) {
          final link = TestReadLink(options, [jbd]);
          links.add(link);
          return link;
        });
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success',
          reason: runner.report!.encode());
      expect(runner.report!.data['parameters']['raw'], hasLength(32));
      expect(runner.report!.decodedParameters, hasLength(21));
      expect(runner.report!.data['capabilities']['parametersRead'], 'observed');
      expect(links.last.requests.map((r) => r[2]), [3, 4, 5, 0xfa]);
      expect(links.last.requests.every((r) => r[1] == 0xa5), true);
      expect(
          runner.report!.decodedParameters
              .every((p) => p['writeAccess'] == 'notTested'),
          true);
    } finally {
      runner.dispose();
    }
  });
  test(
      'Configuration timeout does not erase validated telemetry or claim parameter support',
      () async {
    final runner = ConnectionTestRunner(
        save: (_) async {},
        factory: (_, options, log) =>
            TestReadLink(options, [jbd], failParameters: true));
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success',
          reason: runner.report!.encode());
      expect(runner.report!.sample, isNotNull);
      expect(runner.report!.data['parameters']['status'], 'failed');
      expect(
          runner.report!.data['capabilities']['parametersRead'], 'unverified');
      expect(
          runner.report!.attempts.single['reads']['0xfa']['status'], 'failed');
    } finally {
      runner.dispose();
    }
  });
  test(
      'Configuration can be skipped and inconsistent cell frames never establish success',
      () async {
    final link = TestReadLink(jbd, [jbd]);
    final runner = ConnectionTestRunner(
        save: (_) async {},
        factory: (_, options, log) =>
            options == null ? TestReadLink(null, [jbd]) : link);
    try {
      await runner.start(target, 'test', includeParameters: false);
      expect(runner.report!.data['parameters']['status'], 'notRequested');
      expect(link.requests.map((r) => r[2]), [3, 4, 5]);
    } finally {
      runner.dispose();
    }
    final invalid = ConnectionTestRunner(
        save: (_) async {},
        factory: (_, options, log) =>
            TestReadLink(options, [jbd], mismatchedCells: true));
    try {
      await invalid.start(target, 'test');
      expect(invalid.report!.data['status'], 'failed');
      expect(invalid.report!.successfulOptions, isNull);
      expect(invalid.report!.attempts, hasLength(2));
    } finally {
      invalid.dispose();
    }
  });
  test(
      'Retries stop at two rounds / twelve candidates and respect the time budget',
      () async {
    final candidates = [
      for (final p in ConnectionProtocol.values)
        for (final response in [false, true])
          BatteryConnectionOptions(p, preferResponse: response)
    ];
    for (final budget in [const Duration(minutes: 2), Duration.zero]) {
      final runner = ConnectionTestRunner(
          save: (_) async {},
          budget: budget,
          factory: (_, options, log) =>
              TestReadLink(options, candidates, fails: true));
      try {
        await runner.start(target, 'test');
        expect(runner.report!.attempts,
            hasLength(budget == Duration.zero ? 0 : 12));
        expect(runner.report!.data['status'], 'failed');
        expect(runner.report!.successfulOptions, isNull);
      } finally {
        runner.dispose();
      }
    }
  });
  test(
      'Cancel closes the pending open before returning and saves a partial report',
      () async {
    final gate = Completer<void>();
    final links = <TestReadLink>[];
    final snapshots = <String>[];
    final runner = ConnectionTestRunner(
        save: (r) async => snapshots.add(r.encode()),
        factory: (_, options, log) {
          final link = TestReadLink(options, [jbd, legacy],
              gate: options == null ? null : gate);
          links.add(link);
          return link;
        });
    final operation = runner.start(target, 'test');
    for (var i = 0; i < 50 && links.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await runner.cancel();
    await operation;
    expect(links, hasLength(2));
    expect(links.every((l) => l.closed), true);
    expect(runner.running, false);
    expect(jsonDecode(snapshots.last)['status'], 'cancelled');
    expect(runner.report!.successfulOptions, isNull);
    runner.dispose();
  });
  test(
      'Storage failures remain explicit while an in-memory report can still be exported',
      () async {
    final runner = ConnectionTestRunner(
        save: (_) async => throw const FileSystemException('disk full'),
        factory: (_, options, log) => TestReadLink(options, [legacy]));
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success',
          reason: runner.report!.encode());
      expect(runner.storageError, contains('nu s-a putut salva'));
      expect(jsonDecode(runner.report!.encode())['sample']['soc'], 50);
    } finally {
      runner.dispose();
    }
  });
  test(
      'Report files survive restart, replace atomically, recover interruptions and bound retention',
      () async {
    final root =
        await Directory.systemTemp.createTemp('ronic_connection_test_');
    try {
      final store = ConnectionTestStore(directory: () async => root);
      final report = ConnectionTestReport.create(target, 'test');
      await store.save(report);
      report.data['status'] = 'failed';
      await store.save(report);
      expect(
          (await ConnectionTestStore(directory: () async => root).load())
              .single
              .data['status'],
          'failed');
      final interrupted = ConnectionTestReport.create(target, 'test');
      await store.save(interrupted);
      expect((await store.load()).first.data['status'], 'interrupted');
      await File(
              '${root.path}/unrelated_connection_test_999999999999999999.json')
          .writeAsString('{}');
      await File('${root.path}/connection_test_999999999999999999.json')
          .writeAsString('damaged');
      for (var i = 0; i < 22; i++) {
        final item = ConnectionTestReport.create(target, 'test');
        item.data['id'] = '${1700000000000000 + i}';
        await store.save(item);
      }
      final files = await root.list().toList();
      expect(
          files.where((f) => RegExp(r'^connection_test_\d+\.json$')
              .hasMatch(f.uri.pathSegments.last)),
          hasLength(20));
      expect(
          await File(
                  '${root.path}/unrelated_connection_test_999999999999999999.json')
              .exists(),
          true);
      expect((await store.load()).length, lessThanOrEqualTo(20));
      report.data['id'] = '../escape';
      expect(() => store.save(report), throwsFormatException);
    } finally {
      await root.delete(recursive: true);
    }
  });
  test('A reserved test MAC stays out of fleet sessions until cleanup finishes',
      () async {
    final primary =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await primary.initialize();
    primary.batteries.add(SavedBattery(target.id, target.name));
    final fleet = FleetController(primary,
        automatic: false, transportFactory: (_, __) async => DemoTransport());
    try {
      await fleet.setMonitoring(target.id, true);
      await primary.prepareConnectionTest(target.id);
      expect(primary.testingConnection, true);
      await fleet.reconcile();
      expect(fleet.sessions.containsKey(target.id), false);
      await expectLater(
          primary.connect(target.id, target.name), throwsStateError);
      primary.finishConnectionTest(target.id);
      await fleet.reconcile();
      expect(fleet.sessions.containsKey(target.id), true);
      await fleet.setMonitoring(target.id, false);
    } finally {
      fleet.dispose();
      primary.dispose();
    }
  });
  test(
      'A successful profile is saved only after reconnection validates it and survives restart',
      () async {
    final native = BatteryGattSimulator(variant: 0x10)..install();
    var controller =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await controller.initialize();
    try {
      await controller.connect(target.id, target.name,
          connectionOptions: legacy);
      expect(controller.connected, true);
      expect(native.writes.first[4], 0x10);
      expect(controller.bluetoothWriteMode, 'writeWithResponse');
      expect(controller.selected!.connectionOptions!.toJson(), legacy.toJson());
      await controller.disconnect();
      controller.dispose();
      controller = BmsController(store: MemoryStore(), automaticPolling: false);
      await controller.initialize();
      native.writes.clear();
      await controller.connect(target.id, target.name);
      expect(controller.connected, true);
      expect(native.writes.first[4], 0x10);
    } finally {
      await controller.disconnect();
      controller.dispose();
      native.uninstall();
    }
  });
  test(
      'Discovery reads only standard identity attributes and does not send telemetry probes',
      () async {
    final native = BatteryGattSimulator(deviceInformation: true)..install();
    final link =
        BleTransport(BluetoothDevice.fromId(target.id), (_) {}, readOnly: true);
    try {
      await link.open(discoveryOnly: true);
      final info = await link.readDeviceInformation();
      expect(info, {'model': 'RONIC modèle', 'manufacturer': 'OEM test'});
      expect(link.readCandidates, hasLength(4));
      final read = native.calls.where((c) => c.method == 'readCharacteristic');
      expect(read.map((c) => c.arguments['characteristic_uuid']),
          ['2a24', '2a29']);
      expect(native.writes, isEmpty);
    } finally {
      await link.close();
      native.uninstall();
    }
  });
  test(
      'Read-only BLE diagnostics reject configuration writes and non-catalog reads before TX',
      () async {
    final native = BatteryGattSimulator(jbd: true)..install();
    final link =
        BleTransport(BluetoothDevice.fromId(target.id), (_) {}, readOnly: true);
    try {
      await link.open();
      for (final request in [
        JbdProtocol.mos(charge: false, discharge: false),
        JbdProtocol.request(0, write: true, data: [0x56, 0x78]),
        JbdProtocol.parameterRead(1, 32),
        JbdProtocol.request(0x55)
      ]) {
        await expectLater(link.exchange(request), throwsUnsupportedError);
      }
      expect(native.writes, isEmpty);
      await link.exchange(JbdProtocol.request(3));
      expect(native.writes, hasLength(1));
      expect(link.trace.map((v) => v['direction']), containsAll(['tx', 'rx']));
    } finally {
      await link.close();
      native.uninstall();
    }
  });
}
