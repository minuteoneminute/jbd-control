import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/battery_time.dart';
import 'package:jbd_companion/protocol.dart';

BatterySample sample(
        {double current = 10, double remaining = 60, double capacity = 100}) =>
    BatterySample(
        time: DateTime.now(),
        voltage: 52,
        current: current,
        remaining: remaining,
        capacity: capacity,
        cycles: 12,
        soc: 60,
        balance: 0,
        protections: 0,
        fet: 3,
        cellCount: 16,
        firmware: '1.2',
        production: '2026-01-01',
        temperatures: const [25]);

void main() {
  test('100 Ah battery with 60 Ah remaining takes 4 h at +10 A to charge', () {
    final times = BatteryTimes.calculate(sample(), fresh: true);
    expect(times.charging.duration, const Duration(hours: 4));
    expect(times.charging.label, '≈ 4 h');
    expect(times.discharging.state, BatteryTimeState.inactive);
    expect(times.discharging.duration, isNull);
  });
  test('60 Ah remaining supplies -12 A for 5 h; charge ETA stays unavailable',
      () {
    final times = BatteryTimes.calculate(sample(current: -12), fresh: true);
    expect(times.discharging.duration, const Duration(hours: 5));
    expect(times.discharging.label, '≈ 5 h');
    expect(times.charging.state, BatteryTimeState.inactive);
  });
  test('Charge and discharge endpoints are zero without negative estimates',
      () {
    final full = BatteryTimes.calculate(sample(remaining: 100), fresh: true);
    final empty =
        BatteryTimes.calculate(sample(current: -10, remaining: 0), fresh: true);
    expect(full.charging.label, '0 min');
    expect(empty.discharging.label, '0 min');
  });
  test('Idle and noise-level currents do not produce huge ETAs', () {
    for (final current in [0.0, .05, -.05, .1, -.1]) {
      final times =
          BatteryTimes.calculate(sample(current: current), fresh: true);
      expect(times.charging.state, BatteryTimeState.lowCurrent);
      expect(times.discharging.state, BatteryTimeState.lowCurrent);
      expect(times.charging.duration, isNull);
      expect(times.discharging.duration, isNull);
    }
  });
  test('Cached readings do not present either estimate as current', () {
    final times = BatteryTimes.calculate(sample(), fresh: false);
    expect(times.charging.state, BatteryTimeState.stale);
    expect(times.discharging.state, BatteryTimeState.stale);
    expect(times.charging.duration, isNull);
    expect(times.discharging.duration, isNull);
  });
  test('Missing, inconsistent and nonfinite BMS values are unavailable', () {
    for (final s in [
      sample(capacity: 0),
      sample(capacity: -1),
      sample(remaining: -1),
      sample(remaining: 101),
      sample(current: double.nan),
      sample(current: double.infinity),
      sample(remaining: double.infinity),
      sample(capacity: double.nan),
    ]) {
      final times = BatteryTimes.calculate(s, fresh: true);
      expect(times.charging.state, BatteryTimeState.invalid);
      expect(times.discharging.state, BatteryTimeState.invalid);
    }
  });
  test('Small positive ETAs are not displayed as already complete', () {
    final times = BatteryTimes.calculate(sample(current: 100, remaining: 99),
        fresh: true);
    expect(times.charging.duration, const Duration(seconds: 36));
    expect(times.charging.label, '< 1 min');
    final partialMinute = BatteryTimes.calculate(
        sample(current: 3, remaining: 96.99),
        fresh: true);
    expect(partialMinute.charging.label, '≈ 1 h 1 min');
  });
  test('Estimates above 999 h are explicitly unavailable', () {
    final times = BatteryTimes.calculate(
        sample(current: -.11, capacity: 1000, remaining: 1000),
        fresh: true);
    expect(times.discharging.state, BatteryTimeState.tooLong);
    expect(times.discharging.duration, isNull);
  });
  test('Decimal Ah values do not add a minute at an exact hour', () {
    final times = BatteryTimes.calculate(sample(current: .2, remaining: 99.8),
        fresh: true);
    expect(times.charging.duration, const Duration(hours: 1));
    expect(times.charging.label, '≈ 1 h');
    final nearFull = BatteryTimes.calculate(
        sample(current: 100, remaining: 99.9999),
        fresh: true);
    expect(nearFull.charging.label, '< 1 min');
  });
}
