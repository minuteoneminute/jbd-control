import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/cells_view.dart';
import 'controller_test.dart' show MemoryStore;

void main() {
  testWidgets(
      'Android back returns through tabs and nested routes without exiting',
      (tester) async {
    final c = BmsController(store: MemoryStore())..ready = true;
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Celule').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Istoric'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
            .selected,
        {0});
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3);
    await tester.scrollUntilVisible(find.text('Setări aplicație'), 120,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setări aplicație'));
    await tester.pumpAndSettle();
    expect(find.text('Verifică acum'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Verifică acum'), findsNothing);
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets(
      'Parameter save footer stays above Android navigation inset on small phone',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final c = BmsController(store: MemoryStore());
    await tester.runAsync(() async {
      await c.connect('demo', 'Demo', simulated: true);
      await c.readParameters();
    });
    await tester.pumpWidget(MaterialApp(home: ParameterPage(c: c)));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const Key('parameter-save-button')));
    expect(rect.bottom, lessThanOrEqualTo(568 - 24 - 16));
    expect(rect.height, greaterThan(40));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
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
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    expect(find.text('78%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Celule').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('C01'), 80,
        scrollable: find
            .descendant(
                of: find.byType(CellsOverview),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    expect(find.text('C01'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    expect(find.text('Controlul bateriei'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
