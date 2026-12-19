import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/parameters.dart';
import 'package:jbd_companion/transport.dart';
import 'package:jbd_companion/storage.dart';

List<int> hex(String value) =>
    value.split(' ').map((v) => int.parse(v, radix: 16)).toList();
const basic =
    'DD 03 00 1B 17 00 00 00 02 D0 03 E8 00 00 20 78 00 00 00 00 00 00 10 48 03 0F 02 0B 76 0B 82 FB FF 77';
const cells =
    'DD 04 00 1E 0F 66 0F 63 0F 63 0F 64 0F 3E 0F 63 0F 37 0F 5B 0F 65 0F 3B 0F 63 0F 63 0F 3C 0F 66 0F 3D F9 F9 77';

void main() {
  test('Official V4 read and MOS command vectors', () {
    expect(JbdProtocol.request(3), hex('DD A5 03 00 FF FD 77'));
    expect(JbdProtocol.request(4), hex('DD A5 04 00 FF FC 77'));
    expect(JbdProtocol.request(5), hex('DD A5 05 00 FF FB 77'));
    expect(JbdProtocol.mos(charge: true, discharge: false),
        hex('DD 5A E1 02 00 02 FF 1B 77'));
    expect(
        JbdProtocol.parameterRead(1, 2), hex('DD A5 FA 03 00 01 02 FF 00 77'));
  });
  test('Official replies survive every possible BLE fragmentation boundary',
      () {
    final bytes = hex(basic);
    for (var split = 1; split < bytes.length; split++) {
      final decoder = FrameDecoder();
      expect(decoder.add(bytes.sublist(0, split)), isEmpty);
      final frame = decoder.add(bytes.sublist(split)).single;
      final s = JbdProtocol.basic(frame.data);
      expect(s.voltage, 58.88);
      expect(s.current, 0);
      expect(s.soc, 72);
      expect(s.remaining, 7.2);
      expect(s.capacity, 10);
      expect(s.cellCount, 15);
      expect(s.production, '2016-03-24');
      expect(s.temperatures[0], closeTo(20.3, .001));
      expect(s.temperatures[1], closeTo(21.5, .001));
    }
  });
  test('Noise, corruption and coalesced frames cannot publish corrupted data',
      () {
    final decoder = FrameDecoder(), bad = hex(basic)..[6] ^= 1;
    final frames = decoder.add([1, 2, 3, ...bad, ...hex(basic), ...hex(cells)]);
    expect(decoder.rejected, greaterThan(0));
    expect(frames.length, 2);
    final s = JbdProtocol.basic(frames[0].data)
        .withCells(JbdProtocol.cells(frames[1].data));
    expect(s.cells.length, 15);
    expect(s.cells.first, 3.942);
    expect(s.cells[6], 3.895);
  });
  test(
      'Signed discharge, large-capacity flag, balancing above cell 16 and alarms',
      () {
    final d = FrameDecoder().add(hex(basic)).single.data.toList();
    d[2] = 0xff;
    d[3] = 0x9c;
    d[20] = 0x83;
    d[14] = 0;
    d[15] = 1;
    d[16] = 4;
    d[17] = 1;
    final s = JbdProtocol.basic(d);
    expect(s.current, -10);
    expect(s.capacity, 100);
    expect(s.balance & (1 << 16), isNot(0));
    expect(s.alarms, ['Supratensiune celulă', 'Scurtcircuit']);
  });
  test(
      'Truncated data, invalid cell count, SOC and temperature count are rejected',
      () {
    expect(() => JbdProtocol.basic([1, 2]), throwsFormatException);
    final d = FrameDecoder().add(hex(basic)).single.data.toList();
    expect(() => JbdProtocol.basic([...d]..[22] = 20), throwsFormatException);
    expect(() => JbdProtocol.basic([...d]..[21] = 0), throwsFormatException);
    expect(() => JbdProtocol.basic([...d]..[19] = 101), throwsFormatException);
    expect(() => JbdProtocol.cells([0, 1, 2]), throwsFormatException);
    expect(() => JbdProtocol.basic(d).withCells([3.2]), throwsFormatException);
  });
  test('Parameter replies must echo exact address, count and payload size', () {
    expect(
        JbdProtocol.parameters(
            const JbdFrame(0xfa, 0, [0, 1, 2, 0x0f, 0xa0, 0x10, 0x36]), 1, 2),
        {1: 4000, 2: 4150});
    expect(
        () => JbdProtocol.parameters(
            const JbdFrame(0xfa, 0, [0, 2, 2, 0, 1]), 1, 2),
        throwsFormatException);
  });
  test(
      'Configuration validation rejects crossed thresholds, wrong chemistry and NaN',
      () async {
    final t = DemoTransport();
    final s =
        JbdProtocol.basic((await t.exchange(JbdProtocol.request(3))).data);
    final values = JbdProtocol.parameters(
        await t.exchange(JbdProtocol.parameterRead(0, 32)), 0, 32);
    expect(() => validateParameters(values, Chemistry.lifepo4, s),
        returnsNormally);
    expect(() => validateParameters(values, Chemistry.unknown, s),
        throwsArgumentError);
    expect(
        () => validateParameters({...values, 20: 4200}, Chemistry.lifepo4, s),
        throwsArgumentError);
    expect(
        () => validateParameters({...values, 21: 3700}, Chemistry.lifepo4, s),
        throwsArgumentError);
    expect(
        () => validateParameters({...values, 11: 3300}, Chemistry.lifepo4, s),
        throwsArgumentError);
    expect(() => parameters.first.encode(double.nan), throwsArgumentError);
    expect(
        parameters.first.decode(parameters.first.encode(1000, largeUnits: true),
            largeUnits: true),
        1000);
  });
  test(
      'Existing BMS thresholds can be preserved or restored without allowing a new out-of-profile threshold',
      () async {
    final t = DemoTransport();
    final s =
        JbdProtocol.basic((await t.exchange(JbdProtocol.request(3))).data);
    final values = JbdProtocol.parameters(
        await t.exchange(JbdProtocol.parameterRead(0, 32)), 0, 32);
    final original = {...values, 20: 3750, 16: (375 * s.cellCount)};
    expect(() => validateParameters(original, Chemistry.lifepo4, s),
        throwsArgumentError);
    expect(
        () => validateParameters({...original, 0: 11000}, Chemistry.lifepo4, s,
            preservedValues: original),
        returnsNormally);
    expect(
        () => validateParameters({...original, 20: 3800}, Chemistry.lifepo4, s,
            preservedValues: original),
        throwsArgumentError);
    expect(
        () => validateParameters(original, Chemistry.lifepo4, s,
            preservedValues: Map.of(original)),
        returnsNormally);
  });
  test(
      'CSV escapes user-supplied names and keeps sign and all cell measurements',
      () {
    final s = JbdProtocol.basic(FrameDecoder().add(hex(basic)).single.data);
    final csv = samplesCsv('Baterie, "acasă"', [s]);
    expect(csv, contains('"Baterie, ""acasă"""'));
    expect(csv, contains('"58.88"'));
    expect(csv.split('\r\n').length, 3);
    expect(BatterySample.fromJson(s.toJson()).toJson(), s.toJson());
  });
}
