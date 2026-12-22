import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/alerts.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/current_average.dart';
import 'package:jbd_companion/daily_statistics.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/history_chart.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/reading_schedule.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;
import 'fleet_test.dart' show TrackedTransport;
import 'monitoring_test.dart' show reading;

class FailingPollTransport extends DemoTransport {
  int basicRequests = 0;
  bool failReads = false;
  @override
  Future<JbdFrame> exchange(List<int> request) {
    if (request[2] == 3) {
      basicRequests++;
      if (failReads) return Future.error(StateError('Read failed'));
    }
    return super.exchange(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Existing read intervals migrate and the default persists as 10 seconds',
      () async {
    for (final entry in <int?, int>{
      null: 10,
      2: 10,
      3: 10,
      5: 10,
      10: 10,
      20: 30,
      30: 30,
      60: 60,
      180: 180,
      600: 180
    }.entries) {
      SharedPreferences.setMockInitialValues({
        if (entry.key != null) 'interval': entry.key!,
      });
      final c = BmsController(store: MemoryStore(), automaticPolling: false);
      await c.initialize();
      expect(c.interval, entry.value, reason: 'Saved interval: ${entry.key}');
      expect((await SharedPreferences.getInstance()).getInt('interval'),
          entry.value);
      c.dispose();
    }
  });

  test(
      'All four intervals survive restart and invalid writes preserve settings',
      () async {
    var c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    for (final seconds in [30, 60, 180, 10]) {
      await c.preferences(pollInterval: seconds);
      c.dispose();
      c = BmsController(store: MemoryStore(), automaticPolling: false);
      await c.initialize();
      expect(c.interval, seconds);
    }
    for (final invalid in [-1, 0, 2, 3, 5, 20, 181]) {
      await expectLater(
          c.preferences(pollInterval: invalid), throwsArgumentError);
      expect(c.interval, 10);
      expect((await SharedPreferences.getInstance()).getInt('interval'), 10);
    }
    c.dispose();
  });

  test(
      'Failed primary reads retain their interval instead of retrying every second',
      () async {
    for (final seconds in [10, 180]) {
      SharedPreferences.setMockInitialValues({'interval': seconds});
      final transport = FailingPollTransport();
      final c = BmsController(
          store: MemoryStore(), demoTransportFactory: () => transport);
      await c.initialize();
      try {
        await c.connect('demo', 'Demo', simulated: true);
        expect(transport.basicRequests, 1);
        c.sample = BatterySample.fromJson({
          ...c.sample!.toJson(),
          'time': DateTime.now()
              .subtract(Duration(seconds: seconds + 1))
              .toIso8601String()
        });
        transport.failReads = true;
        await c.poll();
        expect(transport.basicRequests, 2);
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        expect(transport.basicRequests, 2, reason: 'Interval: $seconds');
        expect(c.connected, true);
      } finally {
        c.dispose();
      }
    }
  });

  test('Each battery session waits for the selected interval before reading',
      () async {
    final start = DateTime.utc(2026, 12, 21);
    for (final seconds in [10, 30, 60, 180]) {
      final transport = TrackedTransport();
      final s = BatteryMonitorSession(
          battery: SavedBattery('demo', 'Demo'),
          store: MemoryStore(),
          factory: (_, __) async => transport,
          interval: () => seconds);
      try {
        await s.tick(at: start);
        expect(transport.commands.map((r) => r[2]), [3, 4, 5]);
        await s.tick(at: start.add(Duration(seconds: seconds - 1)));
        expect(transport.commands, hasLength(3));
        await s.tick(at: start.add(Duration(seconds: seconds)));
        expect(transport.commands.map((r) => r[2]), [3, 4, 5, 3, 4]);
        expect(s.connected, true);
      } finally {
        await s.close();
        s.dispose();
      }
    }
  });

  test('Scheduled pauses do not trigger lost-reading alerts; actual loss does',
      () {
    final start = DateTime.utc(2026, 12, 21);
    for (final seconds in [10, 30, 60, 180]) {
      final engine = AlertEngine();
      var measured = start;
      List<BatteryAlert> at(int elapsed, {bool connected = true}) =>
          engine.evaluate(const AlertSettings(enabled: true),
              start.add(Duration(seconds: elapsed)),
              connected: connected,
              sample: reading(measured),
              maxSampleAge: ReadingSchedule.freshness(seconds),
              connectionGrace: ReadingSchedule.connectionGrace(seconds));
      for (var elapsed = 0; elapsed <= seconds * 3; elapsed++) {
        if (elapsed % seconds == 0) {
          measured = start.add(Duration(seconds: elapsed));
        }
        expect(at(elapsed), isEmpty, reason: 'Interval $seconds, at $elapsed');
      }
      final timeout =
          max(30, ReadingSchedule.connectionGrace(seconds).inSeconds);
      final lostAt = seconds * 3 + timeout;
      expect(at(lostAt - 1, connected: false), isEmpty);
      final lost = at(lostAt, connected: false).single;
      expect(lost.kind, 'connection');
      expect(lost.active, true);
      measured = start.add(Duration(seconds: lostAt + 1));
      expect(at(lostAt + 1).single.active, false);
    }
  });

  test(
      'Three-minute history supports charts and energy estimates with real gaps',
      () {
    final start = DateTime.utc(2026, 12, 21);
    final values = [
      reading(start),
      reading(start.add(const Duration(seconds: 180))),
      reading(start.add(const Duration(seconds: 780))),
    ];
    final day = DailyStatistics.calculate(values).single;
    expect(day.coveredSeconds, 180);
    expect(day.chargeWh, closeTo(5, 1e-10));
    expect(
        historyPoints(values, HistoryMetric.voltage)
            .map((point) => point.breakBefore),
        [true, false, true]);
  });

  test(
      'Three-minute reads use an initial ETA rather than a false recent average',
      () {
    final start = DateTime.utc(2026, 12, 21);
    final window = RecentCurrentWindow();
    window.add(reading(start, current: 10),
        maxGap: ReadingSchedule.currentAverageGap(180));
    window.add(reading(start.add(const Duration(seconds: 180)), current: 40),
        maxGap: ReadingSchedule.currentAverageGap(180));
    expect(window.value!.current, 40);
    expect(window.value!.coverage, Duration.zero);
  });

  testWidgets(
      'Settings offer four intervals; renaming is available only in Config',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    c.selected = SavedBattery('demo', 'Demo');
    c.sample = reading(DateTime.now());
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Setări aplicație'), 150,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Setări aplicație'));
    await tester.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsNothing);
    await tester.tap(find.text('Conexiune și citiri'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(DropdownButton<int>), 150,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    final choices = tester
        .widgetList<DropdownMenuItem<int>>(find.byType(DropdownMenuItem<int>));
    expect(choices.map((item) => item.value).toSet(), {10, 30, 60, 180});
    await tester.tap(find.text('180 s').last);
    await tester.pumpAndSettle();
    expect(c.interval, 180);
    expect((await SharedPreferences.getInstance()).getInt('interval'), 180);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
