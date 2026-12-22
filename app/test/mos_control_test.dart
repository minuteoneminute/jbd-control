import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;

class FlowMosTransport extends DemoTransport {
  double current;
  final writes = <List<int>>[];
  FlowMosTransport(this.current);
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    if (request[1] == 0x5a) writes.add(List.of(request));
    final reply = await super.exchange(request);
    if (reply.register != 3) return reply;
    final data = List.of(reply.data);
    final value = (data[20] & 1 == 0 ? 0 : current * 100).round() & 0xffff;
    data.setRange(2, 4, JbdProtocol.bytes(value));
    return JbdFrame(3, 0, data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<BmsController> connect(FlowMosTransport transport) async {
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        demoTransportFactory: () => transport);
    await c.initialize();
    await c.connect('demo', 'Demo', simulated: true);
    return c;
  }

  test('Only actual charging blocks discharge stop and sends no MOS command',
      () async {
    for (final current in [-10.0, -.1, 0.0, .1, .11, 35.61]) {
      final transport = FlowMosTransport(current);
      final c = await connect(transport);
      try {
        expect(c.sample!.chargingEnabled, true);
        if (current > .1) {
          await expectLater(
              c.setMos(true, false), throwsA(isA<DischargeStopBlocked>()));
          expect(transport.writes, isEmpty);
          expect(c.sample!.dischargingEnabled, true);
          expect(c.lastMosOperation, isNull);
          expect(c.error, isEmpty);
          expect(c.busy, false);
          // Stopping charging remains available; discharge can then be stopped.
          await c.setMos(false, true);
          expect(c.sample!.current, 0);
          await c.setMos(false, false);
          expect(transport.writes.map((w) => w[5]), [1, 3]);
        } else {
          await c.setMos(true, false);
          expect(transport.writes.map((w) => w[5]), [2]);
        }
        expect(c.sample!.dischargingEnabled, false);
      } finally {
        c.dispose();
      }
    }
  });

  Future<void> openCommands(WidgetTester tester, BmsController c) async {
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comenzi baterie'));
    await tester.pumpAndSettle();
  }

  Future<void> confirmCommand(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Confirmă'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Charging warning keeps switches unchanged; user stops charging first',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
    });
    final transport = FlowMosTransport(35.61);
    late BmsController c;
    await tester.runAsync(() async {
      c = await connect(transport);
    });
    await openCommands(tester, c);
    await tester.tap(find.text('Oprește descărcarea'));
    await tester.pumpAndSettle();
    expect(find.text('Bateria se încarcă'), findsOneWidget);
    expect(find.text(DischargeStopBlocked.message), findsOneWidget);
    expect(find.text('Modifică starea MOS'), findsNothing);
    expect(transport.writes, isEmpty);
    expect(c.sample!.fet, 3);
    expect(c.error, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Am înțeles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oprește încărcarea'));
    await tester.pumpAndSettle();
    await confirmCommand(tester);
    expect(c.sample!.chargingEnabled, false);
    expect(c.sample!.dischargingEnabled, true);
    await tester.tap(find.text('Oprește descărcarea'));
    await tester.pumpAndSettle();
    expect(find.text('Bateria se încarcă'), findsNothing);
    await confirmCommand(tester);
    expect(c.sample!.fet, 0);
    expect(transport.writes.map((w) => w[5]), [1, 3]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Idle allows confirmation; charging starting during it shows warning',
      (tester) async {
    final transport = FlowMosTransport(0);
    late BmsController c;
    await tester.runAsync(() async {
      c = await connect(transport);
    });
    await openCommands(tester, c);
    await tester.tap(find.text('Oprește descărcarea'));
    await tester.pumpAndSettle();
    expect(find.text('Modifică starea MOS'), findsOneWidget);
    expect(find.text('Bateria se încarcă'), findsNothing);
    await tester.runAsync(() async {
      transport.current = 35.61;
      await c.poll();
    });
    await confirmCommand(tester);
    expect(find.text('Bateria se încarcă'), findsOneWidget);
    expect(find.text(DischargeStopBlocked.message), findsOneWidget);
    expect(transport.writes, isEmpty);
    expect(c.error, isEmpty);
    expect(c.sample!.fet, 3);
    expect(find.text('Starea MOS a fost confirmată de BMS.'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
