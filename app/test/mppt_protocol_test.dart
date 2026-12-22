import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_protocol.dart';
import 'monitoring_test.dart' show reading;

List<int> fixture(String name) {
  final s = File('test/fixtures/$name.hex').readAsStringSync().trim();
  return [
    for (var i = 0; i < s.length; i += 2)
      int.parse(s.substring(i, i + 2), radix: 16)
  ];
}

void main() {
  test('Vendor demo with invalid CRC is rejected rather than trusted', () {
    expect(
        () => MpptProtocol.decode(
            MpptFamily.solarLife, fixture('solarlife_official_demo')),
        throwsFormatException);
  });
  test(
      'Load switch frame and fragmented echo use the documented SolarLife coil',
      () {
    expect(MpptProtocol.loadRequest(true), [1, 5, 0, 0, 255, 0, 140, 58]);
    final request = MpptProtocol.loadRequest(false);
    final d = MpptFrameDecoder(MpptFamily.solarLife);
    expect(d.add(request.sublist(0, 4), function: 5, echo: true, address: 1),
        isEmpty);
    expect(d.add(request.sublist(4), function: 5, echo: true, address: 1),
        [request]);
  });
  test(
      'Published SolarLife physical frame: documented register offsets and units',
      () {
    final frame = fixture('solarlife_physical_capture');
    final s = MpptProtocol.decode(MpptFamily.solarLife, frame);
    expect(s.batteryVoltage, 13.15);
    expect(s.soc, 85);
    expect(s.batteryTemperature, 21);
    expect(s.controllerTemperature, 16);
    expect(s.pvVoltage, 2.1);
    expect(s.pvPower, 0);
    expect(MpptProtocol.read(MpptFamily.solarLife),
        [254, 4, 48, 48, 0, 41, 42, 212]);
  });
  test('Official OLYS demo frame is decoded independently of other families',
      () {
    final s = MpptProtocol.decode(
        MpptFamily.chargerConnect, fixture('olys_official_demo'));
    expect(s.batteryVoltage, 27.8);
    expect(s.chargeCurrent, 30.5);
    expect(s.pvPower, 848);
    expect(s.pvVoltage, 40);
    expect(s.loadCurrent, 12);
    expect(s.loadVoltage, 12.3);
    expect(s.loadPower, 147);
    expect(s.soc, isNull);
    expect(s.controllerTemperature, isNull);
  });
  test('Published HQST capture reproduces independently reported measurements',
      () {
    final s = MpptProtocol.decode(
        MpptFamily.chargePro, fixture('chargepro_hqst_capture'));
    expect(s.batteryVoltage, 13.9);
    expect(s.chargeCurrent, 17.59);
    expect(s.pvPower, 244);
    expect(s.pvVoltage, 68.5);
    expect(s.controllerTemperature, 37);
    expect(s.solarTodayWh, 321);
    expect(s.solarTotalWh, 1723);
    expect(s.loadTotalWh, 52);
    expect(s.soc, isNull);
  });
  for (final (family, name) in [
    (MpptFamily.solarLife, 'solarlife_physical_capture'),
    (MpptFamily.chargerConnect, 'olys_official_demo'),
    (MpptFamily.chargePro, 'chargepro_hqst_capture'),
  ]) {
    test(
        '$family accepts every fragmentation boundary, rejects corrupt frames and resynchronises',
        () {
      final frame = fixture(name);
      for (var split = 1; split < frame.length; split++) {
        final d = MpptFrameDecoder(family);
        expect(d.add(frame.sublist(0, split)), isEmpty);
        expect(d.add(frame.sublist(split)), [frame]);
      }
      final broken = [...frame]..[6] ^= 1;
      expect(() => MpptProtocol.decode(family, broken), throwsFormatException);
      final d = MpptFrameDecoder(family);
      expect(
          d.add([0, 255, 255, ...broken, ...frame, ...frame]), [frame, frame]);
      expect(d.rejected, greaterThan(0));
      expect(
          () => MpptProtocol.decode(family, frame.sublist(0, frame.length - 1)),
          throwsFormatException);
    });
  }
  test('Signed SolarLife fields and word order do not truncate large totals',
      () {
    final frame = fixture('solarlife_physical_capture').sublist(0, 85);
    void setWord(int r, int v) {
      final at = 3 + (r - 0x3030) * 2;
      frame[at] = v >> 8;
      frame[at + 1] = v & 255;
    }

    setWord(0x3036, 65036); // -5.00 C
    setWord(0x3047, 65436); // -1.00 A
    setWord(0x3050, 0x1170);
    setWord(0x3051, 1); // 700.00 W
    setWord(0x3052, 123); // 1.23 kWh -> 1230 Wh
    final s = MpptProtocol.decode(MpptFamily.solarLife, withModbusCrc(frame));
    expect(s.batteryTemperature, -5);
    expect(s.chargeCurrent, -1);
    expect(s.pvPower, 700);
    expect(s.solarTodayWh, 1230);
  });
  test('Generic BLE UUIDs do not misidentify batteries as MPPTs', () {
    expect(advertisedMpptFamily('JBD', ['ff00']), isNull);
    expect(advertisedMpptFamily('', ['ffe0']), isNull);
    expect(advertisedMpptFamily('BT10', []), MpptFamily.chargerConnect);
    expect(advertisedMpptFamily('PVChargePro', []), MpptFamily.chargePro);
    expect(advertisedMpptFamily('SolarLife', []), MpptFamily.solarLife);
  });
  test(
      'Correlation needs an explicit link, real synchronised readings, and freshness',
      () {
    final now = DateTime.now();
    final b = reading(now, current: 3);
    final m = MpptSample(time: now, batteryVoltage: 10.1, chargeCurrent: 5);
    EnergyComparison? compare(
            {bool link = true,
            bool fresh = true,
            bool demo = false,
            MpptSample? sample}) =>
        EnergyComparison.compare(
            battery: b,
            batteryFresh: fresh,
            batteryDemo: demo,
            mppt: sample ?? m,
            mpptFresh: true,
            linked: link,
            now: now);
    expect(compare(link: false), isNull);
    expect(compare(fresh: false), isNull);
    expect(compare(demo: true), isNull);
    expect(
        compare(
            sample: MpptSample(
                time: now.subtract(const Duration(seconds: 16)),
                batteryVoltage: 10,
                chargeCurrent: 5)),
        isNull);
    final result = compare()!;
    expect(result.controllerOutputW, closeTo(50.5, 1e-8));
    expect(result.batteryNetW, 30);
    expect(result.otherBalanceW, closeTo(20.5, 1e-8));
    expect(result.voltageMismatch, false);
    expect(
        compare(
                sample: MpptSample(
                    time: now, batteryVoltage: 25, chargeCurrent: 5))!
            .voltageMismatch,
        true);
  });
}
