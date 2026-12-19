import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;

void main() {
  testWidgets('Dashboard and cell grid fit a small phone', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = BmsController(store: MemoryStore())..ready = true;
    final demo = DemoTransport();
    c.sample = await tester.runAsync(() async {
      final a = await demo.exchange(JbdProtocol.request(3));
      final b = await demo.exchange(JbdProtocol.request(4));
      return JbdProtocol.basic(a.data).withCells(JbdProtocol.cells(b.data));
    });
    c.demo = true;
    c.connected = true;
    await tester.pumpWidget(JbdApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('78%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Celule').last);
    await tester.pumpAndSettle();
    expect(find.text('CELULA 01'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    expect(find.text('Controlul bateriei'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
