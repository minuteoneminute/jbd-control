import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/battery_time.dart';
import 'package:jbd_companion/cells_view.dart';
import 'package:jbd_companion/connection_view.dart';
import 'package:jbd_companion/current_average.dart';
import 'package:jbd_companion/history_chart.dart';
import 'package:jbd_companion/parameters.dart';
import 'monitoring_test.dart' show reading;
import 'fleet_test.dart' show TrackedTransport;
import 'controller_test.dart' show MemoryStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  final t = DateTime(2026, 12, 20, 12);
  test(
      'Retry performs only telemetry reads and disconnect clears its current window',
      () async {
    final transport = TrackedTransport();
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        demoTransportFactory: () => transport);
    try {
      await c.connect('demo', 'RONIC demo', simulated: true);
      expect(c.currentAverage, isNotNull);
      transport.commands.clear();
      await c.retryReading();
      expect(transport.commands.map((r) => r[2]), [3, 4]);
      expect(transport.commands.every((r) => r[1] == 0xa5), true);
      await c.disconnect();
      expect(c.currentAverage, isNull);
    } finally {
      c.dispose();
    }
  });
  test('Current average weights elapsed time and clips the one minute window',
      () {
    final w = RecentCurrentWindow();
    w.add(reading(t, current: 10));
    w.add(reading(t.add(const Duration(seconds: 10)), current: 30));
    w.add(reading(t.add(const Duration(seconds: 40)), current: 30));
    expect(w.value!.current, closeTo(27.5, 1e-10));
    expect(w.value!.coverage, const Duration(seconds: 40));
    w.add(reading(t.add(const Duration(seconds: 80)), current: 10));
    // Clip to t=20: 20 s at 30 A, then 40 s averaging 20 A.
    expect(w.value!.current, closeTo(1400 / 60, 1e-10));
    expect(w.value!.coverage, const Duration(seconds: 60));
    expect(w.value!.measuredAt, t.add(const Duration(seconds: 80)));
  });
  test('Current windows reset on direction, idle, gaps and backwards time', () {
    final w = RecentCurrentWindow();
    w.add(reading(t, current: 10));
    w.add(reading(t.add(const Duration(seconds: 10)), current: 20));
    w.add(reading(t.add(const Duration(seconds: 10)), current: 100));
    expect(w.value!.current, 15); // Duplicate is not a second measurement.
    w.add(reading(t.add(const Duration(seconds: 20)), current: -5));
    expect(w.value!.current, -5);
    expect(w.value!.coverage, Duration.zero);
    w.add(reading(t.add(const Duration(seconds: 30)), current: .05));
    expect(w.value, isNull);
    w.add(reading(t.add(const Duration(seconds: 40)), current: 15));
    w.add(reading(t.add(const Duration(minutes: 3)), current: 25));
    expect(w.value!.current, 25);
    expect(w.value!.coverage, Duration.zero);
    w.add(reading(t, current: 3));
    expect(w.value!.current, 3);
    expect(RecentCurrentWindow().value, isNull);
    w.clear();
    expect(w.value, isNull);
  });
  test('ETA uses a matching recent signed mean and rejects unrelated means',
      () {
    final s = reading(t, current: 25);
    final smoothed = BatteryTimes.calculate(s,
        fresh: true,
        average: CurrentAverage(10, const Duration(seconds: 30), t));
    expect(smoothed.charging.duration, const Duration(hours: 5));
    expect(smoothed.charging.explanation(charging: true), contains('30 s'));
    expect(smoothed.discharging.state, BatteryTimeState.inactive);
    for (final mean in [
      CurrentAverage(-10, const Duration(seconds: 30), t),
      CurrentAverage(10, const Duration(seconds: 30),
          t.subtract(const Duration(seconds: 1))),
      CurrentAverage(10, const Duration(minutes: 2), t),
    ]) {
      expect(
          BatteryTimes.calculate(s, fresh: true, average: mean)
              .charging
              .duration,
          const Duration(hours: 2));
    }
    final d = reading(t, current: -25);
    expect(
        BatteryTimes.calculate(d,
                fresh: true,
                average: CurrentAverage(-10, const Duration(seconds: 30), t))
            .discharging
            .duration,
        const Duration(hours: 5));
    expect(
        BatteryTimes.calculate(s,
                fresh: false,
                average: CurrentAverage(10, const Duration(seconds: 30), t))
            .charging
            .state,
        BatteryTimeState.stale);
  });
  test('Graph metrics preserve missing sensors and real time gaps', () {
    final samples = [
      reading(t, temperatures: [-5, 20]),
      reading(t.add(const Duration(seconds: 10)), temperatures: []),
      reading(t.add(const Duration(seconds: 20)), temperatures: [21]),
      reading(t.add(const Duration(minutes: 5)), temperatures: [22]),
    ];
    expect(HistoryMetric.values.length, 6);
    expect(HistoryMetric.temperature.value(samples[1]), isNull);
    expect(HistoryMetric.cellDelta.value(reading(t, cells: [])), isNull);
    final points = historyPoints(samples, HistoryMetric.temperature);
    expect(points.map((p) => p.value), [20, 21, 22]);
    expect(points.every((p) => p.breakBefore), true);
    final bounds = ChartBounds.forPoints(points, HistoryMetric.soc);
    expect([bounds.low, bounds.high], [0, 100]);
  });
  test('Chart selection chooses an actual timestamp even inside a gap', () {
    final points = [0, 10, 300]
        .map((s) => ChartPoint(t.add(Duration(seconds: s)), s.toDouble()))
        .toList();
    expect(nearestChartPoint(points, t.subtract(const Duration(days: 1))), 0);
    expect(nearestChartPoint(points, t.add(const Duration(seconds: 5))), 0);
    expect(nearestChartPoint(points, t.add(const Duration(seconds: 100))), 1);
    expect(nearestChartPoint(points, t.add(const Duration(days: 1))), 2);
    final flat =
        ChartBounds.forPoints([ChartPoint(t, 3.3)], HistoryMetric.voltage);
    expect(flat.high - flat.low, greaterThanOrEqualTo(.1));
  });
  test('Large charts retain real peaks, endpoints and segment breaks', () {
    final points = List.generate(
        12000,
        (i) => ChartPoint(t.add(Duration(seconds: i)),
            i == 3501 ? 999 : (i == 3502 ? -999 : 0),
            breakBefore: i == 0 || i == 6801));
    final thin = thinChartPoints(points);
    expect(thin.length, lessThan(2600));
    expect(thin.first, points.first);
    expect(thin.last, points.last);
    expect(thin,
        containsAll([points[3501], points[3502], points[6800], points[6801]]));
    expect(thin.where((p) => p.breakBefore).length, 2);
  });
  test('Cell bars share a physical scale and do not magnify one millivolt', () {
    final scale = CellVoltageScale.forChemistry(Chemistry.lifepo4);
    expect([scale.low, scale.high], [2, 3.8]);
    expect(scale.fraction(3.301) - scale.fraction(3.300), lessThan(.001));
    expect(scale.fraction(8), 1);
    expect(scale.fraction(-1), 0);
    expect(CellVoltageScale.forChemistry(Chemistry.unknown).high, 5);
  });
  test('Connection captions show status without reading ages', () {
    String caption(
            {bool connected = true,
            bool fresh = true,
            bool reconnecting = false,
            bool hasReading = true,
            bool hasBattery = true,
            bool connecting = false,
            bool demo = false}) =>
        connectionCaption(
            hasBattery: hasBattery,
            connected: connected,
            connecting: connecting,
            reconnecting: reconnecting,
            fresh: fresh,
            hasReading: hasReading,
            demo: demo);
    expect(caption(), 'Conectat');
    expect(caption(fresh: false), 'Conectat · datele nu sunt actualizate');
    expect(caption(connected: false), 'Deconectat');
    expect(caption(reconnecting: true), 'Reconectare…');
    expect(caption(connecting: true), 'Se conectează…');
    expect(caption(hasReading: false), 'Conectat · aștept citirea');
    expect(caption(hasBattery: false), 'Alege bateria');
    expect(caption(demo: true), 'Demo');
  });
}
