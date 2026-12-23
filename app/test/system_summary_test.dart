import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/system_summary.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/solar_configuration.dart';
import 'monitoring_test.dart' show reading;

void main() {
  final time = DateTime.now().subtract(const Duration(hours: 1));
  BatterySample battery(DateTime at, double current) => BatterySample.fromJson({
        ...reading(at, current: current).toJson(),
        'voltage': 13.0,
      });
  SystemSolarSource source(String id, DateTime at,
          {double current = 4,
          bool fresh = true,
          double voltage = 13,
          bool dual = false,
          MpptBatteryPort? port}) =>
      SystemSolarSource(
          id,
          MpptSample(
              time: at,
              batteryVoltage: voltage,
              chargeCurrent: current,
              auxiliaryBatteryVoltage: dual ? 13 : null,
              auxiliaryChargeCurrent: dual ? 1.5 : null),
          fresh,
          port);
  SystemSnapshot? snapshot(DateTime at, double current,
          {List<SystemSolarSource>? sources,
          bool fresh = true,
          bool demo = false}) =>
      SystemSnapshot.combine(
          battery: battery(at, current),
          batteryFresh: fresh,
          demo: demo,
          sources: sources ?? [source('solar', at)]);

  test('A system sums distinct solar outputs and counts battery net flow once',
      () {
    final s = snapshot(time, 2, sources: [
      source('one', time),
      source('two', time, current: 3),
    ])!;
    expect(s.solarW, 91);
    expect(s.solarA, 7);
    expect(s.batteryW, 26);
    expect(s.batteryA, 2);
    expect(s.sourceCount, 2);
    expect(
        snapshot(time, 2, sources: [source('one', time), source('one', time)]),
        isNull);
  });
  test(
      'Requires all sources, matching voltages, recent paired reads and real battery',
      () {
    expect(snapshot(time, 2, sources: []), isNull);
    expect(snapshot(time, 2, fresh: false), isNull);
    expect(snapshot(time, 2, demo: true), isNull);
    expect(
        snapshot(time, 2,
            sources: [source('one', time), source('two', time, fresh: false)]),
        isNull);
    expect(
        snapshot(time, 2, sources: [source('one', time, voltage: 26)]), isNull);
    expect(
        snapshot(time, 2, sources: [
          source('one', time.subtract(const Duration(seconds: 16)))
        ]),
        isNull);
  });
  test('Dual outputs require confirmed port and use only the selected output',
      () {
    expect(
        snapshot(time, 2, sources: [source('one', time, dual: true)]), isNull);
    final s = snapshot(time, 2, sources: [
      source('one', time, dual: true, port: MpptBatteryPort.auxiliary)
    ])!;
    expect(s.solarW, 19.5);
    expect(s.solarA, 1.5);
  });
  test(
      'Session separates delivered energy and net battery charge, skipping duplicate reads',
      () {
    final e = SystemEnergySession('system');
    e.add(snapshot(time, 2)!);
    final next = snapshot(time.add(const Duration(seconds: 10)), 2)!;
    e.add(next);
    e.add(next);
    expect(e.solarWh, closeTo(52 * 10 / 3600, 1e-10));
    expect(e.batteryInWh, closeTo(26 * 10 / 3600, 1e-10));
    expect(e.batteryInAh, closeTo(2 * 10 / 3600, 1e-10));
    expect(e.observed, const Duration(seconds: 10));
  });
  test('A charge to discharge transition integrates only the positive part',
      () {
    final e = SystemEnergySession('system');
    e.add(snapshot(time, 2)!);
    e.add(snapshot(time.add(const Duration(seconds: 10)), -2)!);
    expect(e.batteryInWh, closeTo(26 * 2.5 / 3600, 1e-10));
    expect(e.batteryInAh, closeTo(2 * 2.5 / 3600, 1e-10));
  });
  test('Disconnects and large gaps never become invented charging energy', () {
    final e = SystemEnergySession('system');
    e.add(snapshot(time, 2)!);
    e.pause(at: time.add(const Duration(seconds: 5)));
    e.add(snapshot(time.add(const Duration(seconds: 10)), 2)!);
    expect(e.batteryInWh, 0);
    e.add(snapshot(time.add(const Duration(minutes: 2)), 2)!);
    expect(e.batteryInWh, 0);
    e.add(snapshot(time.add(const Duration(seconds: 130)), 2)!);
    expect(e.batteryInWh, closeTo(26 * 10 / 3600, 1e-10));
  });
  test('A retained pre-disconnect reading cannot start a reconnection interval',
      () {
    final e = SystemEnergySession('system');
    e.add(snapshot(time, 2)!);
    e.pause(at: time.add(const Duration(seconds: 5)));
    e.add(snapshot(time, 2)!);
    e.add(snapshot(time.add(const Duration(seconds: 10)), 2)!);
    expect(e.observed, Duration.zero);
    expect(e.batteryInWh, 0);
    e.add(snapshot(time.add(const Duration(seconds: 20)), 2)!);
    expect(e.batteryInWh, closeTo(26 * 10 / 3600, 1e-10));
  });
  test(
      'Additional input uses every selected battery-side output and a current tolerance, never PV power',
      () {
    final combined = snapshot(time, 12, sources: [
      source('solar', time, current: 4),
      source('dcdc', time, current: 3)
    ])!;
    expect(combined.additionalCandidate!.amps, 5);
    expect(combined.additionalCandidate!.watts, 65);
    expect(snapshot(time, 4.9)!.additionalCandidate, isNull);
    expect(snapshot(time, 0)!.additionalCandidate, isNull);
    expect(snapshot(time, -4)!.additionalCandidate, isNull);
    expect(
        snapshot(time, 105, sources: [source('large', time, current: 100)])!
            .additionalCandidate,
        isNull);
    expect(
        snapshot(time, 12, sources: [
          source('old', time.subtract(const Duration(seconds: 4)))
        ])!
            .additionalCandidate,
        isNull);
    final dual = snapshot(time, 12, sources: [
      source('dual', time, dual: true, port: MpptBatteryPort.auxiliary)
    ])!;
    expect(dual.additionalCandidate!.amps, 10.5);
  });
  test(
      'Additional branch requires distinct sustained readings, and resets on noise, gaps and pause',
      () {
    final e = SystemEnergySession('system');
    SystemSnapshot at(int second, [double current = 12]) =>
        snapshot(time.add(Duration(seconds: second)), current)!;
    e.add(at(0));
    e.add(at(0));
    e.add(at(6));
    expect(e.additionalInput, isNull);
    e.add(at(8));
    expect(e.additionalInput!.amps, 8);
    e.add(at(10, 4.5));
    expect(e.additionalInput, isNull);
    e.add(at(12));
    e.add(at(16));
    e.add(at(18));
    expect(e.additionalInput, isNotNull);
    // Even a duplicate aggregate time must clear a newly unsynchronised read.
    e.add(snapshot(time.add(const Duration(seconds: 22)), 12,
        sources: [source('solar', time.add(const Duration(seconds: 18)))])!);
    expect(e.additionalInput, isNull);
    e.add(at(24));
    e.add(at(28));
    e.add(at(30));
    expect(e.additionalInput, isNotNull);
    e.add(at(90));
    expect(e.additionalInput, isNull);
    e.add(at(94));
    e.add(at(96));
    expect(e.additionalInput, isNotNull);
    e.pause(at: time.add(const Duration(seconds: 97)));
    expect(e.additionalInput, isNull);
  });
  test(
      'DC-DC and hybrid classification never turns their battery output into PV production',
      () {
    final s = SystemSnapshot.combine(
        battery: battery(time, 12),
        batteryFresh: true,
        demo: false,
        sources: [
          SystemSolarSource('dc', source('dc', time).sample, true, null,
              kind: ControllerKind.dcDc)
        ])!;
    expect(s.hasSolarInput, isFalse);
    expect(s.hasDcDc, isTrue);
    expect(
        s.solarW, 52); // Legacy field stores monitored controller output only.
  });
}
