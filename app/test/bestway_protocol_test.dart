import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/bestway_protocol.dart';
import 'package:jbd_companion/bms_monitoring_protocol.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/storage.dart';

final bestwayFixture =
    jsonDecode(File('test/fixtures/bestway_bwbm_628.json').readAsStringSync())
        as Map<String, dynamic>;
List<int> bwHex(String value) => [
      for (var i = 0; i < value.length; i += 2)
        int.parse(value.substring(i, i + 2), radix: 16)
    ];
String bwEncode(List<int> value) =>
    value.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
List<int> bwTelemetry({int? mos}) {
  final bytes = bwHex(bestwayFixture['telemetry']);
  if (mos != null) {
    bytes[bytes.length - 2] = mos;
    bytes.last =
        (-bytes.take(bytes.length - 1).fold<int>(0, (a, b) => a + b)) & 255;
  }
  return bytes;
}

class BestwayFixtureDevice {
  final writes = <List<int>>[], queries = <List<int>>[], frames = <List<int>>[];
  final String id;
  bool writable,
      moduleAvailable,
      mismatch = false,
      lostReadback = false,
      wrongStoredName = false;
  String storedName = 'PS-minute200';
  int rawMos = 0xc0;
  late final BestwayAdapter adapter;
  BestwayFixtureDevice(
      {this.id = BestwayProtocol.mac,
      this.writable = true,
      this.moduleAvailable = true}) {
    adapter = BestwayAdapter(
        id: id,
        exchange: exchange,
        writable: () => writable,
        moduleAvailable: moduleAvailable,
        wait: (_) async {},
        sendMos: (bytes) async {
          writes.add(List.of(bytes));
          if (!mismatch) {
            rawMos = bytes[6] == 0 ? rawMos | bytes[5] : rawMos & ~bytes[5];
          }
        },
        queryModule: (bytes) async {
          queries.add(List.of(bytes));
          return [0x62, ...ascii.encode(storedName)];
        },
        writeModule: (bytes) async {
          writes.add(List.of(bytes));
          if (bytes.first == 0xe6 && !wrongStoredName) {
            storedName = ascii.decode(bytes.sublist(2));
          }
        });
  }
  Future<MonitoringFrame> exchange(List<int> bytes) async {
    frames.add(List.of(bytes));
    if (bytes[4] == 0x20) {
      return MonitoringFrame(bwHex(bestwayFixture['identity']));
    }
    if (lostReadback && writes.isNotEmpty) {
      throw TimeoutException('Captured response withheld for negative test');
    }
    return MonitoringFrame(bwTelemetry(mos: rawMos));
  }

  Future<void> connect() async {
    await adapter.identify();
    await adapter.read();
    if (adapter.verified && moduleAvailable) await adapter.readName();
  }
}

void main() {
  test(
      'Captured Bestway identity, firmware and split notifications decode exactly',
      () {
    final raw = bwHex(bestwayFixture['identity']);
    final decoder = MonitoringFrameDecoder(commands: {0x20, 0x12});
    expect(decoder.add([255, 255, 255, ...raw.take(13)]), isEmpty);
    final frame = decoder.add(raw.skip(13).toList()).single;
    final id = BestwayIdentity.parse(frame.bytes);
    expect(id.model, BestwayProtocol.model);
    expect(id.hardware, '2.0');
    expect(id.firmware, '2.2');
    expect(MonitoringFrameDecoder().add(raw), isEmpty);
    final bad = List<int>.of(raw)..last ^= 1;
    expect(() => BestwayIdentity.parse(bad), throwsFormatException);
  });
  test(
      'Captured telemetry retains configured capacity, ratio SOC, cells, cycles and temperatures',
      () async {
    final d = BestwayFixtureDevice();
    await d.connect();
    final s = d.adapter.latest!;
    expect(s.sourceProtocol, 'bestway');
    expect(s.firmware, '2.2');
    expect(s.capacity, 141.7);
    expect(s.remaining, 141.2);
    expect(s.soc, 99);
    expect(s.capacity, isNot(200));
    expect(s.cells, [3.331, 3.332, 3.331, 3.328]);
    expect(s.voltage, closeTo(13.322, .00001));
    expect(s.current, 0);
    expect(s.power, 0);
    expect(s.cycles, 7);
    expect(s.temperatures, [17, 19]);
    expect(s.mosTemperatures, [19]);
    expect(s.alarms, isEmpty);
    expect(s.heatingActive, false);
    expect(d.writes, isEmpty);
    expect(d.queries, [BestwayProtocol.nameQuery]);
    expect(d.adapter.diagnostic['capacitySource'], 'configuredByBms');
    expect(d.adapter.diagnostic['measuredRealCapacityAh'], isNull);
    expect(d.adapter.diagnostic['ownerDeclaredCapacityAh'], 200);
  });
  test('MOS vectors match the AWT implementation and physical readback states',
      () async {
    final d = BestwayFixtureDevice();
    await d.connect();
    for (final item in [
      (true, false, '7f100208414040a6', 128),
      (true, true, '7f100208414000e6', 192),
      (false, false, '7f10020841808026', 64),
      (false, true, '7f100208418000a6', 192),
    ]) {
      final result =
          await d.adapter.setMos(charging: item.$1, enabled: item.$2);
      expect(bwEncode(d.writes.last), item.$3);
      expect(result.confirmed(item.$1, item.$2), true);
      final captured = (bestwayFixture['mosReadbacks'] as List)
          .firstWhere((r) => r['rawMos'] == item.$4);
      final actual = BmsMonitoringProtocol.sample(bwHex(captured['hex']));
      expect(result.after.fet, actual.fet);
    }
  });
  test('MAC, live identity, telemetry and diagnostic mode gate every write',
      () async {
    for (final d in [
      BestwayFixtureDevice(id: 'AA:BB:CC:DD:EE:FF'),
      BestwayFixtureDevice(writable: false)
    ]) {
      await d.connect();
      expect(d.adapter.canControl, false);
      await expectLater(
          d.adapter.setMos(charging: true, enabled: false), throwsStateError);
      await expectLater(d.adapter.storeName('Test200'), throwsStateError);
      expect(d.writes, isEmpty);
    }
    final d = BestwayFixtureDevice();
    await d.connect();
    d.adapter.identity = const BestwayIdentity('BWBM-DIFFERENT', '2.0', '2.2');
    await expectLater(
        d.adapter.setMos(charging: true, enabled: false), throwsStateError);
    expect(d.writes, isEmpty);
    final noModule = BestwayFixtureDevice(moduleAvailable: false);
    await noModule.connect();
    expect(noModule.adapter.canControl, true);
    expect(noModule.adapter.canRename, false);
  });
  test('Missing or different MOS readbacks never count as confirmation',
      () async {
    final d = BestwayFixtureDevice();
    await d.connect();
    d.mismatch = true;
    final result = await d.adapter.setMos(charging: true, enabled: false);
    expect(result.confirmed(true, false), false);
    d.lostReadback = true;
    await expectLater(d.adapter.setMos(charging: false, enabled: false),
        throwsA(isA<TimeoutException>()));
  });
  test('Legacy rename requires stored readback and never tries modern commands',
      () async {
    final d = BestwayFixtureDevice();
    await d.connect();
    await d.adapter.storeName('PS-minute201');
    expect(d.storedName, 'PS-minute201');
    expect(d.writes, [BestwayProtocol.rename('PS-minute201')]);
    expect(d.queries, everyElement(BestwayProtocol.nameQuery));
    await d.adapter.restartRadio();
    expect(d.writes.last, [0xe9, 1, 1]);
    final failure = BestwayFixtureDevice();
    await failure.connect();
    failure.wrongStoredName = true;
    await expectLater(
        failure.adapter.storeName('PS-minute201'), throwsStateError);
    expect(failure.writes, [BestwayProtocol.rename('PS-minute201')]);
  });
  test('ASCII and 12-byte limit are checked before any I/O', () async {
    final d = BestwayFixtureDevice();
    for (final name in ['', 'x' * 13, 'Baterieă', 'PS minute', 'line\nname']) {
      await expectLater(d.adapter.storeName(name), throwsArgumentError);
    }
    expect(d.writes, isEmpty);
    expect(d.queries, isEmpty);
    expect(d.frames, isEmpty);
    expect(BestwayProtocol.moduleName(bwHex(bestwayFixture['legacyNameReply'])),
        'PS-minute200');
  });
  test('A rename proof accepts only the new MAC-matched advertisement', () {
    final now = DateTime(2026, 12, 27);
    bool valid(String id, String name, DateTime stamp) =>
        BestwayProtocol.freshAdvertisement(
            id: BestwayProtocol.mac,
            expected: 'NewName',
            started: now,
            seenId: id,
            name: name,
            seenAt: stamp);
    expect(
        valid(BestwayProtocol.mac, 'NewName',
            now.subtract(const Duration(seconds: 1))),
        false);
    expect(valid('AA:BB:CC:DD:EE:FF', 'NewName', now), false);
    expect(valid(BestwayProtocol.mac, 'JDY-23', now), false);
    expect(valid(BestwayProtocol.mac, 'NewName', now), true);
  });
  test('History JSON and CSV keep values and explicit capacity/SOC provenance',
      () async {
    final d = BestwayFixtureDevice();
    await d.connect();
    final sample =
        BatterySample.fromJson(jsonDecode(d.adapter.latest!.encode()));
    expect(sample.capacity, 141.7);
    expect(sample.sourceProtocol, 'bestway');
    final csv = samplesCsv(BestwayProtocol.mac, [sample]);
    expect(csv, contains('source_protocol,capacity_source,soc_source'));
    expect(
        csv, contains('"bestway","configuredByBms","remainingCapacityRatio"'));
    expect(csv, contains('"141.7"'));
    expect(csv, isNot(contains('"200.0"')));
  });
}
