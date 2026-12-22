import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/connection_diagnostic.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/connection_test.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'connection_test_test.dart' show TestReadLink, target, legacy, jbd;
import 'bms_monitoring_connection_test.dart' show BatteryGattSimulator;

class DiagnosticLink extends TestReadLink {
  final List<double> currents;
  int reads = 0;
  DiagnosticLink(super.options, super.candidates,
      {super.fails, super.failOpen, this.currents = const [0]});
  @override
  Future<Map<String, Object?>> readBluetoothDiagnostics() async => {
        'rssi': {'status': 'received', 'dbm': -62}
      };
  @override
  Future<BatterySample> readTelemetry() async {
    final sample = await super.readTelemetry();
    final values = sample.toJson();
    values['current'] = currents[reads++ % currents.length];
    return BatterySample.fromJson(values);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Full mode tests all candidates without replacing the first validated profile',
      () async {
    const other = BatteryConnectionOptions(ConnectionProtocol.bmsMonitoring12);
    final links = <DiagnosticLink>[];
    final snapshots = <String>[];
    final runner = ConnectionTestRunner(
        observationInterval: Duration.zero,
        observationCount: 3,
        save: (r) async => snapshots.add(r.encode()),
        factory: (_, options, log) {
          final link = DiagnosticLink(options, [legacy, jbd, other],
              currents: [0, 5, -4]);
          links.add(link);
          return link;
        });
    try {
      await runner.start(target, 'test', comprehensive: true);
      final report = runner.report!;
      expect(report.data['status'], 'success', reason: report.encode());
      expect(report.attempts, hasLength(3));
      expect(report.attempts.every((a) => a['sample'] is Map), true);
      expect(report.successfulOptions!.toJson(), legacy.toJson());
      expect(report.data['model'], isNull);
      expect(report.data['parameters']['status'], 'unsupported');
      expect(links, hasLength(5)); // Discovery, three variants, reconnect.
      expect(links.every((l) => l.closed), true);
      final summary = report.data['observationSummary'];
      expect(summary['received'], 3);
      expect(summary['reportedFlowCounts'],
          {'rest': 1, 'charging': 1, 'discharging': 1});
      expect(summary['missingFlowCoverage'], isEmpty);
      expect(summary['ranges']['currentA'], {'min': -4.0, 'max': 5.0});
      expect(report.data['reconnections'].single['validatedReads'], 3);
      expect(report.data['observations'].every((v) => v['trace'].length == 1),
          true);
      expect(
          report.data['protocolCoverage']
              .every((v) => v['status'] == 'validated'),
          true);
      expect(
          snapshots.any(
              (v) => jsonDecode(v)['observationSummary']?['received'] == 1),
          true);
      expect(utf8.encode(report.encode()).length, lessThan(512 * 1024));
      expect(
          links[2].requests.map((r) => r[2]), [3, 4]); // No second config scan.
    } finally {
      runner.dispose();
    }
  });

  test('Full mode retains failures and recovers on a fresh observation link',
      () async {
    var created = 0;
    final runner = ConnectionTestRunner(
        observationInterval: Duration.zero,
        observationCount: 3,
        save: (_) async {},
        factory: (_, options, log) =>
            DiagnosticLink(options, [legacy], failOpen: ++created == 3));
    try {
      await runner.start(target, 'test', comprehensive: true);
      final report = runner.report!;
      expect(report.data['observationSummary']['received'], 2);
      expect(report.data['observationSummary']['failed'], 1);
      expect(report.data['observationSummary']['missingFlowCoverage'],
          ['charging', 'discharging']);
      expect(report.data['reconnections'].map((r) => r['status']),
          ['failed', 'telemetryValidated']);
      expect(report.successfulOptions!.toJson(), legacy.toJson());
    } finally {
      runner.dispose();
    }
  });

  test(
      'Cancelling the ten-second wait promptly saves partial data and closes the link',
      () async {
    final firstRead = Completer<void>();
    final links = <DiagnosticLink>[];
    final runner = ConnectionTestRunner(save: (r) async {
      if (r.data['observationSummary']?['received'] == 1 &&
          !firstRead.isCompleted) {
        firstRead.complete();
      }
    }, factory: (_, options, log) {
      final link = DiagnosticLink(options, [legacy]);
      links.add(link);
      return link;
    });
    try {
      final operation = runner.start(target, 'test', comprehensive: true);
      await firstRead.future;
      await runner.cancel().timeout(const Duration(seconds: 1));
      await operation;
      expect(runner.report!.data['status'], 'cancelled');
      expect(runner.report!.data['observationPlan']['status'], 'cancelled');
      expect(runner.report!.data['observationSummary']['received'], 1);
      expect(links.every((l) => l.closed), true);
      expect(runner.report!.data['reconnections'].single['ended'], isNotNull);
    } finally {
      runner.dispose();
    }
  });

  test('Full JBD observations use only the two known telemetry registers',
      () async {
    final links = <DiagnosticLink>[];
    final runner = ConnectionTestRunner(
        observationInterval: Duration.zero,
        observationCount: 2,
        save: (_) async {},
        factory: (_, options, log) {
          final link = DiagnosticLink(options, [jbd]);
          links.add(link);
          return link;
        });
    try {
      await runner.start(target, 'test', comprehensive: true);
      expect(runner.report!.data['observationSummary']['received'], 2);
      expect(links.last.requests.map((r) => r[2]), [3, 4, 3, 4]);
      expect(
          links.every(
              (l) => l.requests.every((r) => r[1] == 0xa5 || r[0] == 0x7f)),
          true);
      expect(runner.report!.data['parameters']['status'], 'received');
    } finally {
      runner.dispose();
    }
  });

  test('Later candidate and reconnect failures never erase a validated result',
      () async {
    var created = 0;
    final runner = ConnectionTestRunner(
        observationInterval: Duration.zero,
        observationCount: 2,
        save: (_) async {},
        factory: (_, options, log) =>
            DiagnosticLink(options, [legacy, jbd], fails: ++created >= 3));
    try {
      await runner.start(target, 'test', comprehensive: true);
      final report = runner.report!;
      expect(report.sample, isNotNull);
      expect(report.successfulOptions!.toJson(), legacy.toJson());
      expect(report.attempts.map((a) => a['status']), ['success', 'failed']);
      expect(report.data['observationSummary']['received'], 0);
      expect(report.data['observationSummary']['failed'], 2);
      report.encode(); // Derived export fields are generated during saving.
      expect(report.data['protocolCoverage'].map((a) => a['status']),
          ['validated', 'attemptedWithoutValidation']);
    } finally {
      runner.dispose();
    }
  });

  test('Time budget marks untried candidates without implying lack of support',
      () async {
    final runner = ConnectionTestRunner(
        budget: Duration.zero,
        save: (_) async {},
        factory: (_, options, log) => DiagnosticLink(options, [legacy, jbd]));
    try {
      await runner.start(target, 'test', comprehensive: true);
      expect(runner.report!.attempts, isEmpty);
      runner.report!.encode();
      expect(runner.report!.data['protocolCoverage'].map((a) => a['status']),
          ['notAttempted', 'notAttempted']);
      expect(runner.report!.data['observationPlan']['status'], 'incomplete');
    } finally {
      runner.dispose();
    }
  });

  test('Flow boundaries and missing measurements are explicit', () async {
    final sample = await DiagnosticLink(legacy, []).readTelemetry();
    for (final current in [-0.1, 0.0, 0.1]) {
      expect(
          reportedFlow(
              BatterySample.fromJson({...sample.toJson(), 'current': current})),
          'rest');
    }
    final result = summarizeObservations([
      {'status': 'failed'},
      {'status': 'cancelled'}
    ]);
    expect(result['received'], 0);
    expect(result['failed'], 1);
    expect(result['ranges']['voltageV'], isNull);
    expect(result['missingFlowCoverage'], ['rest', 'charging', 'discharging']);
  });

  test(
      'Advertisement preserves useful radio bytes without assigning a BMS manufacturer',
      () {
    final scanned = TestBatteryTarget.fromScan(
        ScanResult(
            device: BluetoothDevice.fromId(target.id),
            rssi: -70,
            timeStamp: DateTime.utc(2026, 12, 22),
            advertisementData: AdvertisementData(
                advName: 'OEM',
                txPowerLevel: -4,
                appearance: null,
                connectable: true,
                serviceUuids: [
                  Guid('ffe0')
                ],
                manufacturerData: {
                  1234: [0, 255]
                },
                serviceData: {
                  Guid('ffe0'): [16, 18]
                })),
        'Local name');
    final report = ConnectionTestReport.create(scanned, 'test');
    final saved = ConnectionTestReport.fromJson(jsonDecode(report.encode()));
    expect(
        saved.data['advertisement']['manufacturerDataHex'], {'1234': '00ff'});
    expect(saved.data['advertisement']['serviceDataHex'], {'ffe0': '1012'});
    expect(saved.inspection.identification['bms']['manufacturer']['value'],
        isNull);
  });

  test(
      'Standard radio diagnostics keep module battery separate and validate its range',
      () async {
    for (final bytes in [
      <int>[42],
      <int>[101],
      <int>[1, 2]
    ]) {
      final native = BatteryGattSimulator(moduleBattery: bytes)..install();
      final link = BleTransport(
          BluetoothDevice.fromId(BatteryGattSimulator.id), (_) {},
          readOnly: true);
      try {
        await link.open(discoveryOnly: true);
        final diagnostics = await link.readBluetoothDiagnostics();
        expect((diagnostics['rssi'] as Map)['dbm'], -62);
        final level = diagnostics['moduleBatteryLevel'] as Map;
        expect(level['status'],
            bytes.length == 1 && bytes.single == 42 ? 'received' : 'invalid');
        expect(level['percent'],
            bytes.length == 1 && bytes.single == 42 ? 42 : isNull);
        expect(native.writes, isEmpty);
      } finally {
        await link.close();
      }
    }
  });
}
