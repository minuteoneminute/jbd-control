import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/bms_monitoring_protocol.dart';
import 'package:jbd_companion/protocol.dart';

List<int> hexBytes(String value) => [
      for (var i = 0; i < value.length; i += 2)
        int.parse(value.substring(i, i + 2), radix: 16)
    ];
List<int> monitoringFixture(int command) {
  final file =
      jsonDecode(File('test/fixtures/bms_monitoring.json').readAsStringSync());
  return hexBytes(file['frames'][command.toRadixString(16)]);
}

List<int> checked(List<int> data) {
  final result = List<int>.of(data);
  result[3] = result.length;
  result.last =
      (-result.take(result.length - 1).fold<int>(0, (a, b) => a + b)) & 255;
  return result;
}

void main() {
  test('Only the two telemetry requests from the supplied app are exposed', () {
    expect(BmsMonitoringProtocol.request(0x10), hexBytes('7f1002061059'));
    expect(BmsMonitoringProtocol.request(0x12), hexBytes('7f1002061257'));
    for (final command in [0, 1, 0xe1, 0xfa, 255]) {
      expect(() => BmsMonitoringProtocol.request(command), throwsArgumentError);
    }
  });
  test('Both layouts decode engineering units and separate MOS temperatures',
      () {
    for (final command in [0x10, 0x12]) {
      final time = DateTime(2026, 12, 22);
      final s =
          BmsMonitoringProtocol.sample(monitoringFixture(command), time: time);
      expect(s.time, time);
      expect(s.voltage, closeTo(13.26, .00001));
      expect(s.current, 12.3);
      expect(s.cells, [3.3, 3.31, 3.32, 3.33]);
      expect(s.temperatures, [25.0, -5.0]);
      expect(s.remaining, 100);
      expect(s.capacity, 200);
      expect(s.soc, 50);
      expect(s.cycles, 321);
      expect(s.chargingEnabled, true);
      expect(s.dischargingEnabled, true);
      expect(s.sourceProtocol, 'bmsMonitoring');
      expect(s.heatingActive, false);
      expect(s.firmware, 'Neraportat');
      expect(s.alarms, isEmpty);
      final restored = BatterySample.fromJson(s.toJson());
      expect(restored.toJson(), s.toJson());
      expect(restored.withCells(s.cells).sourceProtocol, 'bmsMonitoring');
    }
  });
  test('Signed discharge current, MOS status and alarm mapping are independent',
      () {
    for (final command in [0x10, 0x12]) {
      final data = monitoringFixture(command);
      data[9] = 0x85;
      data[10] = 0xff; // -12.3 A
      data[5] = 0x72; // charge/discharge overcurrent and short circuit
      data[6] = 0xf3; // voltage protections and disconnected sensors
      data[7] = 0xfc; // high/low temperature and temperature differences
      data[data.length - 2] = 0x40; // only charge MOS enabled
      final s = BmsMonitoringProtocol.sample(checked(data));
      expect(s.current, -12.3);
      expect(s.protections, 0x7ff);
      expect(s.additionalAlarms, hasLength(4));
      expect(s.chargingEnabled, true);
      expect(s.dischargingEnabled, false);
      expect(s.heatingActive, false);
      expect(BatterySample.fromJson(s.toJson()).alarms, s.alarms);
    }
  });
  test('Reported flow normalises polarity independently of MOS permissions',
      () {
    for (final raw in [123, 65536 - 123]) {
      for (final flow in [1, 0x10]) {
        final data = monitoringFixture(0x12);
        data[5] = flow;
        data[9] = raw & 255;
        data[10] = raw >> 8;
        final s = BmsMonitoringProtocol.sample(checked(data));
        expect(s.current, flow == 1 ? 12.3 : -12.3);
        expect(s.chargingEnabled, true);
        expect(s.dischargingEnabled, true);
      }
    }
  });
  test('SOC uses integer capacities exactly at the notification threshold', () {
    for (final (remaining, capacity) in [(51, 255), (102, 510), (510, 2550)]) {
      final data = monitoringFixture(0x10);
      data[26] = remaining & 255;
      data[27] = remaining >> 8;
      data[28] = capacity & 255;
      data[29] = capacity >> 8;
      expect(BmsMonitoringProtocol.sample(checked(data)).soc, 20);
    }
  });
  test(
      'Malformed lengths, cell counts, capacities and sensor counts fail closed',
      () {
    final mutations = <void Function(List<int>)>[
      (d) => d[11] = 0,
      (d) => d[11] = 33,
      (d) => d[21] = 9,
      (d) {
        d[28] = 0;
        d[29] = 0;
      }, // no nominal capacity
      (d) {
        d[26] = 0xff;
        d[27] = 0xff;
      }, // remaining > nominal
      (d) {
        d[12] = 0xff;
        d[13] = 0xff;
      },
      (d) => d[4] = 0xe1,
    ];
    for (final mutate in mutations) {
      final data = monitoringFixture(0x10);
      mutate(data);
      expect(() => BmsMonitoringProtocol.sample(checked(data)),
          throwsFormatException);
    }
    for (var n = 0; n < monitoringFixture(0x12).length; n++) {
      expect(
          () => BmsMonitoringProtocol.sample(
              monitoringFixture(0x12).take(n).toList()),
          throwsFormatException);
    }
    final bad = monitoringFixture(0x12)..last ^= 1;
    expect(() => BmsMonitoringProtocol.sample(bad), throwsFormatException);
  });
  test('Invalid temperature bytes are unavailable, never a false cold reading',
      () {
    final data = monitoringFixture(0x12);
    data[22] = 0x80;
    data[23] = 0x7f;
    final s = BmsMonitoringProtocol.sample(checked(data));
    expect(s.temperatures, isEmpty);
    expect(s.additionalAlarms, contains('Senzor de temperatură indisponibil'));
  });
  test(
      'Every BLE split preserves prefixed and unprefixed frames of both layouts',
      () {
    for (final command in [0x10, 0x12]) {
      for (final prefix in [
        <int>[],
        [0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff]
      ]) {
        final bytes = [...prefix, ...monitoringFixture(command)];
        for (var split = 0; split <= bytes.length; split++) {
          final decoder = MonitoringFrameDecoder();
          final frames = [
            ...decoder.add(bytes.take(split).toList()),
            ...decoder.add(bytes.skip(split).toList())
          ];
          expect(frames.map((f) => f.bytes), [monitoringFixture(command)]);
          expect(decoder.add([]), isEmpty);
        }
      }
    }
  });
  test(
      'Reassembly recovers from corrupt frames, junk and false partial headers',
      () {
    final good = monitoringFixture(0x12);
    final bad = List<int>.of(good)..[15] ^= 1;
    final bytes = [
      0x7f,
      0,
      0,
      240,
      0x12,
      1,
      2,
      ...bad,
      ...good,
      ...monitoringFixture(0x10)
    ];
    final decoder = MonitoringFrameDecoder();
    expect(decoder.add(bytes).map((f) => f.command), [0x12, 0x10]);
    expect(decoder.rejected, greaterThan(0));
    final random = Random(23);
    for (var i = 0; i < 200; i++) {
      decoder.add(List.generate(30, (_) => random.nextInt(256)));
    }
    expect(decoder.add(good).last.bytes, good);
  });
  test('Initial read selects 0x12; unsupported response negotiates 0x10 once',
      () async {
    for (final fallback in [false, true]) {
      final commands = <int>[];
      final reader = BmsMonitoringReader((request) async {
        commands.add(request[4]);
        if (fallback && request[4] == 0x12) {
          return MonitoringFrame(hexBytes('7f1002060069'));
        }
        return MonitoringFrame(monitoringFixture(request[4]));
      });
      await reader.read();
      await reader.read();
      expect(commands, fallback ? [0x12, 0x10, 0x10] : [0x12, 0x12]);
      expect(reader.diagnostic['mode'], 'readOnly');
      expect(reader.diagnostic['lastFrameHex'], isNotEmpty);
    }
  });
  test('Timeout probes the other read format; no retry loop for known variants',
      () async {
    final commands = <int>[];
    var stopped = false;
    final reader = BmsMonitoringReader((request) async {
      commands.add(request[4]);
      if (request[4] == 0x12 || stopped) throw TimeoutException('No reply');
      return MonitoringFrame(monitoringFixture(0x10));
    });
    await reader.read();
    stopped = true;
    await expectLater(reader.read(), throwsA(isA<TimeoutException>()));
    expect(commands, [0x12, 0x10, 0x10]);
  });
  test('A different or malformed response never confirms a connection',
      () async {
    for (final data in [
      monitoringFixture(0x10),
      [...monitoringFixture(0x12)]..[11] = 0
    ]) {
      final reader = BmsMonitoringReader((_) async => MonitoringFrame(data));
      await expectLater(reader.read(),
          throwsA(anyOf(isA<StateError>(), isA<FormatException>())));
      expect(reader.diagnostic['variant'], isNull);
    }
  });
}
