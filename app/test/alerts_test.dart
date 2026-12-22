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
    expect(old.fullCharge, false);
    expect(old.lowSoc, 35);
    expect(old.highTemperature, 60);
    expect(old.cellDeltaMv, 80);
    expect(old.lostSeconds, 45);
    expect(old.enabled, true);
    final saved = AlertSettings.fromJson(const AlertSettings(
            enabled: true, fullCharge: true, lowSoc: 25, lowTemperature: -2.5)
        .toJson());
    expect(saved.lowTemperature, -2.5);
    expect(saved.fullCharge, true);
    expect(const AlertSettings().fullCharge, false);
    expect(saved.lowSoc, 25);
    expect(const AlertSettings().enabled, false);
  });

  test('Full-charge notification needs opt-in and 100% in charging or rest',
      () {
    for (final current in [-10.0, -.1, 0.0, .1, 10.0]) {
      final engine = AlertEngine();
      List<BatteryAlert> at(int seconds, int soc) {
        final now = start.add(Duration(seconds: seconds));
        return engine.evaluate(
            const AlertSettings(enabled: true, fullCharge: true), now,
            connected: true, sample: reading(now, current: current, soc: soc));
      }

      expect(at(0, 99), isEmpty);
      expect(at(6, 99), isEmpty);
      expect(at(7, 100), isEmpty);
      expect(at(11, 100), isEmpty);
      final result = at(12, 100);
      if (current < -.1) {
        expect(result, isEmpty);
      } else {
        expect(result.single.kind, 'fullCharge');
        expect(result.single.active, true);
        expect(result.single.message, contains('100%'));
      }
      expect(at(13, 100), isEmpty);
      expect(at(1000, 100), isEmpty);
    }
  });

  test('Full charge rearms only at 97%; 99/100 jitter does not repeat it', () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, int soc) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(
          const AlertSettings(enabled: true, fullCharge: true), now,
          connected: true, sample: reading(now, current: 0, soc: soc));
    }

    expect(at(0, 100), isEmpty);
    expect(at(5, 100).single.active, true);
    expect(at(6, 99), isEmpty);
    expect(at(700, 100), isEmpty);
    expect(at(701, 98), isEmpty);
    expect(at(702, 97).single.active, false);
    expect(at(703, 100), isEmpty);
    expect(at(708, 100).single.active, true);
    expect(at(709, 97).single.active, false);
    expect(at(710, 100), isEmpty);
    expect(at(715, 100), isEmpty);
    expect(at(1308, 100).single.active, true);
  });

  test('Full charge ignores stale, future and disconnected observations', () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds,
        {bool connected = true, DateTime? measured}) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(
          const AlertSettings(enabled: true, fullCharge: true), now,
          connected: connected,
          maxSampleAge: const Duration(seconds: 5),
          sample: reading(measured ?? now, current: 0, soc: 100));
    }

    expect(at(0), isEmpty);
    expect(at(5, connected: false), isEmpty);
    expect(at(6, measured: start.add(const Duration(seconds: 7))), isEmpty);
    expect(at(7), isEmpty);
    expect(at(11, measured: start), isEmpty);
    expect(at(12), isEmpty);
    expect(at(16), isEmpty);
    expect(at(17).single.kind, 'fullCharge');
  });

  test(
      'Disabling the full-charge option cancels only its notification without a fresh reading',
      () {
    final engine = AlertEngine();
    for (final seconds in [0, 5]) {
      final now = start.add(Duration(seconds: seconds));
      final result = engine.evaluate(
          const AlertSettings(enabled: true, fullCharge: true), now,
          connected: true,
          sample: reading(now, current: 0, soc: 100, temperatures: [4]));
      expect(result.map((a) => a.kind),
          seconds == 0 ? isEmpty : {'fullCharge', 'lowTemperature'});
    }
    final disabled = engine.evaluate(
        enabled, start.add(const Duration(seconds: 6)),
        connected: false);
    expect(disabled.single.kind, 'fullCharge');
    expect(disabled.single.active, false);
    final recovered = engine.evaluate(
        enabled, start.add(const Duration(seconds: 7)),
        connected: true,
        sample: reading(start.add(const Duration(seconds: 7)),
            current: 0, soc: 100, temperatures: [7]));
    expect(recovered.single.kind, 'lowTemperature');
    expect(recovered.single.active, false);
  });

  test('Disabling the option resets an unconfirmed full-charge observation',
      () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, bool option) {
      final now = start.add(Duration(seconds: seconds));
      return engine.evaluate(
          AlertSettings(enabled: true, fullCharge: option), now,
          connected: true, sample: reading(now, current: 0, soc: 100));
    }

    expect(at(0, true), isEmpty);
    expect(at(4, false), isEmpty);
    expect(at(5, true), isEmpty);
    expect(at(9, true), isEmpty);
    expect(at(10, true).single.kind, 'fullCharge');
  });

  test('Full-charge opt-in respects the master switch and monitoring state',
      () {
    for (final scenario in [
      (const AlertSettings(fullCharge: true), true),
      (const AlertSettings(enabled: true), true),
      (const AlertSettings(enabled: true, fullCharge: true), false),
    ]) {
      final engine = AlertEngine();
      for (final seconds in [0, 5, 20]) {
        final now = start.add(Duration(seconds: seconds));
        expect(
            engine.evaluate(scenario.$1, now,
                connected: true,
                monitoring: scenario.$2,
                sample: reading(now, soc: 100)),
            isEmpty);
      }
    }
    final engine = AlertEngine();
    for (final seconds in [0, 5]) {
      final now = start.add(Duration(seconds: seconds));
      engine.evaluate(const AlertSettings(enabled: true, fullCharge: true), now,
          connected: true, sample: reading(now, soc: 100));
    }
    final stopped = engine.evaluate(
        const AlertSettings(enabled: true, fullCharge: true),
        start.add(const Duration(seconds: 6)),
        connected: true,
        monitoring: false);
    expect(stopped.single.kind, 'fullCharge');
    expect(stopped.single.active, false);
  });

  test('Full-charge episodes and cooldowns are independent for each battery',
      () {
    final a = AlertEngine(), b = AlertEngine();
    const settings = AlertSettings(enabled: true, fullCharge: true);
    for (final seconds in [0, 5]) {
      final now = start.add(Duration(seconds: seconds));
      final result = a.evaluate(settings, now,
          connected: true, sample: reading(now, soc: 100));
      expect(result.length, seconds == 0 ? 0 : 1);
      expect(
          b.evaluate(settings, now,
              connected: true, sample: reading(now, soc: 99)),
          isEmpty);
    }
    final pending = start.add(const Duration(seconds: 6));
    expect(
        b.evaluate(settings, pending,
            connected: true, sample: reading(pending, soc: 100)),
        isEmpty);
    final complete = start.add(const Duration(seconds: 11));
    expect(
        b
            .evaluate(settings, complete,
                connected: true, sample: reading(complete, soc: 100))
            .single
            .kind,
        'fullCharge');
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
