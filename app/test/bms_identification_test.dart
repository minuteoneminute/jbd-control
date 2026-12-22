import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/bms_identification.dart';
import 'package:jbd_companion/connection_test.dart';
import 'package:jbd_companion/transport.dart';
import 'package:jbd_companion/bms_monitoring_protocol.dart';
import 'bms_monitoring_connection_test.dart' show BatteryGattSimulator;
import 'bms_monitoring_protocol_test.dart' show monitoringFixture;
import 'connection_test_test.dart' show target, legacy, jbd;
import 'monitoring_test.dart' show reading;

ConnectionTestReport example({bool isJbd = false}) {
  final report = ConnectionTestReport.create(target, 'test');
  report.data['status'] = 'success';
  report.data['sample'] = isJbd
      ? reading(DateTime.now()).toJson()
      : BmsMonitoringProtocol.sample(monitoringFixture(0x10)).toJson();
  report.data['successfulConnection'] = (isJbd ? jbd : legacy).toJson();
  report.data['discovery'] = <String, dynamic>{
    'status': 'received',
    'services': [
      {
        'uuid': '1800',
        'characteristics': [
          {'uuid': '2a00', 'read': true}
        ]
      },
      {
        'uuid': 'ffe0',
        'characteristics': [
          {'uuid': 'ffe1', 'read': true}
        ]
      },
    ],
    'deviceInformation': <String, String>{},
  };
  return report;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'Standard identity catalog excludes serial numbers and arbitrary attributes',
      () {
    expect(identityAttributes.map((v) => v.uuid),
        ['2a00', '2a24', '2a26', '2a27', '2a28', '2a29', '2a50']);
    expect(shortIdentityUuid('0000180A-0000-1000-8000-00805F9B34FB'), '180a');
    expect(shortIdentityUuid('abcd2a24-1234-5678-9876-123456789012'),
        'abcd2a24-1234-5678-9876-123456789012');
  });
  test('Identity text preserves UTF-8, removes terminators and limits output',
      () {
    final field = identityAttributes.first;
    expect(identityValue(field, utf8.encode('  RONIC modèle\x00\n')),
        'RONIC modèle');
    expect(identityValue(field, []), '');
    expect(
        identityValue(field, utf8.encode(List.filled(130, 'ă').join()))
            .runes
            .length,
        120);
    expect(() => identityValue(field, [0xff]), throwsFormatException);
    expect(() => identityValue(field, List.filled(513, 65)),
        throwsFormatException);
  });
  test(
      'PnP product identifiers require seven bytes and are not formatted as firmware',
      () {
    final field = identityAttributes.last;
    expect(identityValue(field, [1, 0x34, 0x12, 0xcd, 0xab, 2, 1]),
        'Bluetooth SIG · vendor 0x1234 · produs 0xABCD · revizie 0x0102');
    expect(identityValue(field, [2, 1, 0, 2, 0, 3, 0]), contains('USB-IF'));
    for (final invalid in <List<int>>[
      [],
      [1, 2],
      [0, 0, 0, 0, 0, 0, 0]
    ]) {
      expect(() => identityValue(field, invalid), throwsFormatException);
    }
  });
  test(
      'Legacy telemetry confirms its profile and readable functions, never an exact BMS model',
      () {
    final report = example();
    report.data['device']['name'] = 'DL-OEM-example-614';
    report.data['model'] = 'Misleading saved model';
    final result = report.inspection;
    final bms = result.identification['bms'];
    expect(bms['model']['value'], isNull);
    expect(bms['firmware']['value'], isNull);
    expect(result.identification['bmsModelReported'], false);
    expect(result.identification['protocol'], 'BMS Monitoring · 0x10');
    expect(result.identification['bluetooth']['model']['status'], 'notExposed');
    expect(result.identification['bluetooth']['deviceName']['status'],
        'notChecked');
    final options = {for (final item in result.options) item['id']: item};
    expect(options['cells']!['status'], 'observed');
    expect(options['mosState']!['status'], 'observed');
    expect(options['mosControl']!['status'], 'notTested');
    expect(options['mosControl']!['appSupport'], 'notImplemented');
    expect(options['configurationRead']!['status'], 'unconfirmed');
    expect(options['heating']!['status'], 'unconfirmed');
    expect(options['balancing']!['status'], 'unconfirmed');
  });
  test(
      'Bluetooth identity is separate from BMS identity, including PnP and software revisions',
      () {
    final report = example();
    report.data['discovery']['deviceInformation'] = {
      'model': 'Radio X',
      'firmware': '9.9',
      'hardware': 'R2',
      'software': '8.8',
      'manufacturer': 'Radio OEM',
      'pnpId': '0x0102',
    };
    final result = report.inspection.identification;
    expect(result['bluetooth']['firmware']['value'], '9.9');
    expect(result['bluetooth']['firmware']['source'], 'GATT 180a/2a26');
    expect(result['bms']['firmware']['value'], isNull);
    expect(result['bms']['model']['value'], isNull);
    expect(result['bms']['manufacturer']['value'], isNull);
  });
  test(
      'Only validated JBD responses identify BMS model and firmware; module values stay separate',
      () {
    final report = example(isJbd: true);
    report.data['model'] = 'JBD test board';
    report.data['discovery']
        ['deviceInformation'] = {'model': 'Radio X', 'firmware': '9.9'};
    final bms = report.inspection.identification['bms'];
    expect(bms['model']['value'], 'JBD test board');
    expect(bms['model']['source'], 'JBD 0x05');
    expect(bms['firmware']['value'], '2.10');
    expect(bms['firmware']['source'], 'JBD 0x03');
    expect(bms['manufacturer']['value'], isNull);
    expect(
        report.inspection.options
            .singleWhere((o) => o['id'] == 'heating')['status'],
        'unconfirmed');
  });
  test(
      'Every missing or failed identity read retains its own status in exports',
      () {
    final report = example();
    final rows = <Map<String, dynamic>>[];
    for (final (index, status) in [
      'failed',
      'empty',
      'invalid',
      'notReadable',
      'notExposed',
      'notChecked'
    ].indexed) {
      rows.add({'field': identityAttributes[index].key, 'status': status});
    }
    report.data['discovery']['identityReads'] = rows;
    final exported = jsonDecode(report.encode());
    for (final row in rows) {
      expect(exported['identification']['bluetooth'][row['field']]['status'],
          row['status']);
    }
    expect(exported['identification']['sources'], hasLength(6));
    expect(exported['detectedOptions'], hasLength(10));
    final loaded = ConnectionTestReport.fromJson(exported);
    expect(loaded.inspection.identification['bmsModelReported'], false);
  });
  test(
      'Old saved reports gain evidence summaries without claiming new Bluetooth reads',
      () {
    final report = example();
    final old = jsonDecode(report.encode()) as Map<String, dynamic>;
    old.remove('identification');
    old.remove('detectedOptions');
    final loaded = ConnectionTestReport.fromJson(old);
    expect(
        loaded.inspection.identification['bluetooth']['deviceName']['status'],
        'notChecked');
    expect(jsonDecode(loaded.encode())['detectedOptions'], hasLength(10));
    loaded.data['sample'] = null;
    expect(loaded.inspection.identification['bmsFirmwareReported'], false);
    expect(loaded.inspection.options.every((o) => o['status'] != 'observed'),
        true);
    expect(
        loaded.inspection.options
            .singleWhere((o) => o['id'] == 'mosControl')['appSupport'],
        'unknown');
  });
  test(
      'Production GATT reads the full standard identity catalog while skipping private and unknown fields',
      () async {
    final native = BatteryGattSimulator(identityValues: {
      '2a00': utf8.encode('OEM battery'),
      '2a24': utf8.encode('Radio X'),
      '2a26': utf8.encode('9.9'),
      '2a27': utf8.encode('R2'),
      '2a28': utf8.encode('8.8'),
      '2a29': utf8.encode('Radio OEM'),
      '2a50': [1, 1, 0, 2, 0, 3, 0],
      '2a25': utf8.encode('PRIVATE SERIAL'),
      '2aff': [99],
    }, identityFailures: {
      '2a27'
    }, unreadableIdentity: {
      '2a26'
    })
      ..install();
    final link =
        BleTransport(BluetoothDevice.fromId(target.id), (_) {}, readOnly: true);
    try {
      await link.open(discoveryOnly: true);
      final info = await link.readDeviceInformation();
      expect(info['deviceName'], 'OEM battery');
      expect(info['model'], 'Radio X');
      expect(info['software'], '8.8');
      expect(info['pnpId'], contains('produs 0x0002'));
      expect(info.containsKey('firmware'), false);
      expect(
          link.identityReads
              .singleWhere((r) => r['field'] == 'firmware')['status'],
          'notReadable');
      expect(
          link.identityReads
              .singleWhere((r) => r['field'] == 'hardware')['status'],
          'failed');
      final reads = native.calls
          .where((c) => c.method == 'readCharacteristic')
          .map((c) => c.arguments['characteristic_uuid'])
          .toList();
      expect(reads, ['2a00', '2a24', '2a27', '2a28', '2a29', '2a50']);
      expect(native.writes, isEmpty);
    } finally {
      await link.close();
      native.uninstall();
    }
  });
  test(
      'Malformed and empty identity fields do not erase other successful reads',
      () async {
    final native = BatteryGattSimulator(identityValues: {
      '2a24': utf8.encode('Radio X'),
      '2a26': [],
      '2a27': [0xff],
      '2a50': [1, 2],
    })
      ..install();
    final link =
        BleTransport(BluetoothDevice.fromId(target.id), (_) {}, readOnly: true);
    try {
      await link.open(discoveryOnly: true);
      expect(await link.readDeviceInformation(), {'model': 'Radio X'});
      expect(
          link.identityReads
              .singleWhere((r) => r['field'] == 'firmware')['status'],
          'empty');
      expect(
          link.identityReads
              .singleWhere((r) => r['field'] == 'hardware')['status'],
          'invalid');
      expect(
          link.identityReads
              .singleWhere((r) => r['field'] == 'pnpId')['status'],
          'invalid');
    } finally {
      await link.close();
      native.uninstall();
    }
  });
  test(
      'A complete production scan exports identity evidence and keeps module firmware separate from BMS firmware',
      () async {
    final native = BatteryGattSimulator(variant: 0x10, identityValues: {
      '2a00': utf8.encode('OEM battery'),
      '2a24': utf8.encode('Radio X'),
      '2a26': utf8.encode('9.9'),
      '2a29': utf8.encode('Radio OEM'),
    })
      ..install();
    final snapshots = <String>[];
    final runner =
        ConnectionTestRunner(save: (r) async => snapshots.add(r.encode()));
    try {
      await runner.start(target, 'test');
      expect(runner.report!.data['status'], 'success',
          reason: runner.report!.encode());
      final exported = jsonDecode(snapshots.last);
      expect(exported['identification']['sources'], hasLength(7));
      expect(
          exported['identification']['bluetooth']['model']['value'], 'Radio X');
      expect(exported['identification']['bms']['model']['value'], isNull);
      expect(exported['identification']['bms']['firmware']['value'], isNull);
      expect(
          exported['detectedOptions']
              .singleWhere((o) => o['id'] == 'mosControl')['status'],
          'notTested');
    } finally {
      await runner.cancel();
      runner.dispose();
      native.uninstall();
    }
  });
}
