import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/alerts.dart';
import 'monitoring_test.dart' show reading;

void main() {
  final start = DateTime.utc(2026, 12, 21, 12);
  const enabled = AlertSettings(enabled: true);

  test('Existing alert settings gain 5 C without changing saved thresholds',
      () {
    final old = AlertSettings.fromJson({
      'enabled': true,
      'lowSoc': 35,
      'highTemperature': 60,
      'cellDeltaMv': 80,
      'lostSeconds': 45
    });
    expect(old.lowTemperature, 5);
    expect(old.lowSoc, 35);
    expect(old.highTemperature, 60);
    expect(old.cellDeltaMv, 80);
    expect(old.lostSeconds, 45);
    expect(old.enabled, true);
    final saved = AlertSettings.fromJson(
        const AlertSettings(enabled: true, lowSoc: 25, lowTemperature: -2.5)
            .toJson());
    expect(saved.lowTemperature, -2.5);
    expect(saved.lowSoc, 25);
    expect(const AlertSettings().enabled, false);
  });

  test('Cold alert uses the coldest sensor strictly below 5 C in every flow',
      () {
    for (final current in [-10.0, 0.0, 10.0]) {
      final engine = AlertEngine();
      List<BatteryAlert> at(int seconds, double temperature) {
        final now = start.add(Duration(seconds: seconds));
        return engine.evaluate(enabled, now,
            connected: true,
            sample: reading(now,
                current: current, temperatures: [25, temperature]));
      }

      expect(at(0, 5), isEmpty);
      expect(at(6, 5), isEmpty);
      expect(at(7, 4.9), isEmpty);
      expect(at(11, 4.9), isEmpty);
      final alert = at(12, 4.9).single;
      expect(alert.kind, 'lowTemperature');
      expect(alert.message, contains('4.9 °C'));
      expect(at(13, 4), isEmpty);
      expect(at(30, 2), isEmpty);
    }
  });

  test('Cold episodes recover at threshold plus 2 C and have a cooldown', () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, double temperature) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(enabled, now,
          connected: true, sample: reading(now, temperatures: [temperature]));
    }

    expect(at(0, 4), isEmpty);
    expect(at(5, 4).single.active, true);
    expect(at(6, 5.1), isEmpty);
    expect(at(7, 6.9), isEmpty);
    expect(at(8, 7).single.active, false);
    expect(at(9, 4), isEmpty);
    expect(at(15, 4), isEmpty);
    expect(at(604, 4), isEmpty);
    expect(at(605, 4).single.active, true);
  });

  test('Missing or invalid sensors interrupt a pending temperature warning',
      () {
    for (final missing in <List<double>>[
      [],
      [double.nan, double.infinity]
    ]) {
      final engine = AlertEngine();
      List<BatteryAlert> at(int seconds, List<double> temperatures) {
        final now = start.add(Duration(seconds: seconds));
        return engine.evaluate(enabled, now,
            connected: true, sample: reading(now, temperatures: temperatures));
      }

      expect(at(0, [4]), isEmpty);
      expect(at(4, missing), isEmpty);
      expect(at(6, [4, double.nan]), isEmpty);
      expect(at(10, [4]), isEmpty);
      expect(at(11, [4]).single.kind, 'lowTemperature');
      expect(at(12, missing), isEmpty);
      expect(at(13, [7]).single.active, false);
    }
  });

  test('Configured cold thresholds and engines are independent', () {
    final a = AlertEngine(), b = AlertEngine();
    const config = AlertSettings(enabled: true, lowTemperature: -2);
    for (final second in [0, 5]) {
      final now = start.add(Duration(seconds: second));
      final alerts = a.evaluate(config, now,
          connected: true, sample: reading(now, temperatures: [-3, 10]));
      expect(alerts.length, second == 0 ? 0 : 1);
      expect(
          b.evaluate(config, now,
              connected: true, sample: reading(now, temperatures: [4])),
          isEmpty);
    }
  });

  test('SOC warns at the configured level only during discharge beyond noise',
      () {
    for (final threshold in [20, 35]) {
      final config = AlertSettings(enabled: true, lowSoc: threshold);
      for (final current in [-10.0, -.1, 0.0, .1, 10.0]) {
        final engine = AlertEngine();
        List<BatteryAlert> at(int seconds, int soc) {
          final now = start.add(Duration(seconds: seconds));
          return engine.evaluate(config, now,
              connected: true,
              sample: reading(now, current: current, soc: soc));
        }

        expect(at(0, threshold + 1), isEmpty);
        expect(at(6, threshold + 1), isEmpty);
        expect(at(7, threshold), isEmpty);
        final result = at(12, threshold);
        if (current < -.1) {
          expect(result.single.kind, 'soc');
          expect(result.single.message, contains('$threshold%'));
          expect(at(13, threshold - 1), isEmpty);
        } else {
          expect(result, isEmpty);
        }
      }
    }
  });

  test('Charging interrupts pending SOC warnings and closes an active episode',
      () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, double current, {int soc = 19}) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(enabled, now,
          connected: true, sample: reading(now, current: current, soc: soc));
    }

    expect(at(0, -10), isEmpty);
    expect(at(4, 10), isEmpty);
    expect(at(5, -10), isEmpty);
    expect(at(9, -10), isEmpty);
    expect(at(10, -10).single.active, true);
    expect(at(11, 0), isEmpty);
    final recovery = at(12, 10).single;
    expect(recovery.active, false);
    expect(recovery.message, contains('Încărcare începută'));
    expect(at(13, -10), isEmpty);
    expect(at(20, -10), isEmpty);
  });

  test('Stale data resets both pending thresholds; disabling cancels episodes',
      () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, {DateTime? measured}) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(enabled, now,
          connected: true,
          maxSampleAge: const Duration(seconds: 12),
          sample: reading(measured ?? now,
              current: -10, soc: 19, temperatures: [4]));
    }

    expect(at(0), isEmpty);
    expect(at(13, measured: start), isEmpty);
    expect(at(14), isEmpty);
    expect(at(18), isEmpty);
    expect(at(19).map((a) => a.kind), {'soc', 'lowTemperature'});
    final cancelled = engine.evaluate(
        const AlertSettings(), start.add(const Duration(seconds: 20)),
        connected: true);
    expect(cancelled.length, 2);
    expect(cancelled.every((a) => !a.active), true);
    final future = AlertEngine().evaluate(enabled, start,
        connected: true,
        sample: reading(start.add(const Duration(seconds: 1)),
            current: -10, soc: 19, temperatures: [4]));
    expect(future, isEmpty);
  });
}
