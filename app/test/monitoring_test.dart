import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/alerts.dart';
import 'package:jbd_companion/daily_statistics.dart';
import 'package:jbd_companion/pdf_report.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/service_intervention.dart';

BatterySample reading(DateTime time,
        {double current = 10,
        int soc = 50,
        List<double> cells = const [3.3, 3.3],
        List<double> temperatures = const [20]}) =>
    BatterySample(
        time: time,
        voltage: 10,
        current: current,
        remaining: 50,
        capacity: 100,
        cycles: 1,
        soc: soc,
        balance: 0,
        protections: 0,
        fet: 3,
        cellCount: cells.length,
        firmware: '2.10',
        production: '2025-01-01',
        temperatures: temperatures,
        cells: cells);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t = DateTime.utc(2026, 12, 19, 12);
  test('Daily integration separates charge and discharge at a sign change', () {
    final d = DailyStatistics.calculate([
      reading(t, current: 10),
      reading(t.add(const Duration(seconds: 60)), current: -10)
    ]).single;
    expect(d.chargeWh, closeTo(100 * 60 / 4 / 3600, 1e-10));
    expect(d.dischargeWh, closeTo(d.chargeWh, 1e-10));
    expect(d.chargeAh, closeTo(d.chargeWh / 10, 1e-10));
    expect(d.coveredSeconds, 60);
  });
  test('Daily integration splits midnight and ignores long gaps', () {
    final start = DateTime.utc(2026, 12, 18, 23, 59, 40);
    final d = DailyStatistics.calculate([
      reading(start),
      reading(start.add(const Duration(seconds: 40))),
      reading(start.add(const Duration(minutes: 5)), current: 99)
    ]);
    expect(d.length, 2);
    expect(d.first.chargeWh, closeTo(100 * 20 / 3600, 1e-10));
    expect(d.last.chargeWh, closeTo(d.first.chargeWh, 1e-10));
    expect(d.first.coveredSeconds + d.last.coveredSeconds, 40);
    expect(d.first.samples, 2);
  });
  test('Duplicate timestamps are not integrated twice and extrema use readings',
      () {
    final d = DailyStatistics.calculate([
      reading(t),
      reading(t),
      reading(t.add(const Duration(seconds: 10)),
          temperatures: [-5, 40], cells: [3.1, 3.4])
    ]).single;
    expect(d.samples, 2);
    expect(d.coveredSeconds, 10);
    expect(d.minTemperature, -5);
    expect(d.maxTemperature, 40);
    expect(d.minCell, 3.1);
    expect(d.maxCell, 3.4);
  });
  test(
      'Alerts require persistence, recover with hysteresis and rate limit episodes',
      () {
    final engine = AlertEngine();
    const config = AlertSettings(enabled: true);
    List<BatteryAlert> at(int seconds, int soc) {
      final now = t.add(Duration(seconds: seconds));
      return engine.evaluate(config, now,
          connected: true, sample: reading(now, soc: soc, current: -10));
    }

    expect(at(0, 19), isEmpty);
    expect(at(6, 19).single.kind, 'soc');
    expect(at(7, 21), isEmpty);
    expect(at(8, 24).single.active, false);
    expect(at(9, 19), isEmpty);
    expect(at(15, 19), isEmpty);
    expect(at(607, 19).single.active, true);
  });
  test('Temperature and delta warnings work independently for each engine', () {
    final a = AlertEngine(), b = AlertEngine();
    const config = AlertSettings(enabled: true);
    for (final second in [0, 6]) {
      final now = t.add(Duration(seconds: second));
      final result = a.evaluate(config, now,
          connected: true,
          sample: reading(now, temperatures: [60], cells: [3.1, 3.4]));
      expect(result.length, second == 0 ? 0 : 2);
      expect(b.evaluate(config, now, connected: true, sample: reading(now)),
          isEmpty);
    }
  });
  test('Lost connection requires a previous reading and respects manual stop',
      () {
    final engine = AlertEngine();
    const config = AlertSettings(enabled: true);
    expect(engine.evaluate(config, t, connected: false), isEmpty);
    expect(engine.evaluate(config, t, connected: true, sample: reading(t)),
        isEmpty);
    expect(
        engine.evaluate(config, t.add(const Duration(seconds: 29)),
            connected: false),
        isEmpty);
    expect(
        engine
            .evaluate(config, t.add(const Duration(seconds: 30)),
                connected: false)
            .single
            .kind,
        'connection');
    expect(
        engine
            .evaluate(config, t.add(const Duration(seconds: 31)),
                connected: false, monitoring: false)
            .single
            .active,
        false);
    expect(
        engine.evaluate(config, t.add(const Duration(minutes: 2)),
            connected: false),
        isEmpty);
  });
  test('Service record roundtrips actual readback and restoration provenance',
      () {
    final r = ServiceIntervention(
            id: '1',
            device: 'battery',
            model: 'JBD',
            firmware: '2.10',
            reason: 'Restaurare',
            started: t,
            before: {8: 3300},
            requested: {8: 3350},
            restoredSnapshotId: 7,
            restoredSnapshotTime: t.subtract(const Duration(days: 1)))
        .complete('verified', 'Recitit', actual: {8: 3350});
    final decoded =
        ServiceIntervention.fromJson(jsonDecode(jsonEncode(r.toJson())));
    expect(decoded.actual, {8: 3350});
    expect(decoded.restoredSnapshotId, 7);
    expect(decoded.status, 'verified');
    expect(() => decoded.before[8] = 123, throwsUnsupportedError);
  });
  test(
      'Offline Romanian PDF handles 32 cells, statistics and intervention pages',
      () async {
    final r = reading(t, cells: List.generate(32, (i) => 3.3 + i / 1000));
    final report = BatteryPdfReport(
        device: 'DEMO',
        name: 'Baterie încercare șțâîă',
        model: 'JBD',
        version: 'test',
        sample: r,
        connected: false,
        demo: true,
        days: DailyStatistics.calculate([r]),
        interventions: List.generate(
            10,
            (i) => ServiceIntervention(
                    id: '$i',
                    device: 'DEMO',
                    model: 'JBD',
                    firmware: '2.10',
                    reason: 'Verificare protecție numărul $i',
                    started: t,
                    before: {0: 100},
                    requested: {0: 110})
                .complete('uncertain', 'Citirea nu a fost confirmată.')));
    final bytes = await report.generate(generatedAt: t);
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes.length, greaterThan(20000));
    // Export only this synthetic fixture for parser/render verification.
    await Directory('build/verification').create(recursive: true);
    await File('build/verification/monitoring_report.pdf').writeAsBytes(bytes);
  });
}
