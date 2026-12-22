import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jbd_companion/main.dart' as app;
import 'package:jbd_companion/controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'Android demo: real SQLite, tabs, verified controls and parameter reads',
      (tester) async {
    final controller = BmsController();
    await controller.initialize();
    await controller.store.clear('demo');
    addTearDown(controller.dispose);
    runApp(app.JbdApp(initialBatteryPage: true, controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explorează modul demo').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('78%'), findsOneWidget);
    expect(find.textContaining('MOD DEMO'), findsOneWidget);
    await tester.tap(find.text('Celule').last);
    await tester.pumpAndSettle();
    expect(find.text('C01'), findsOneWidget);
    await tester.tap(find.text('Istoric').last);
    await tester.pumpAndSettle();
    expect(find.text('Istoricul bateriei'), findsOneWidget);
    await tester.tap(find.text('Încarcă istoricul'));
    await tester.pumpAndSettle();
    expect(await controller.store.samples('demo'), isNotEmpty);
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comenzi baterie'));
    await tester.pumpAndSettle();
    final switches = find.byType(SwitchListTile);
    for (var i = 0; i < 30 && !controller.canControl; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(switches.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Modifică starea MOS'), findsOneWidget);
    await tester.tap(find.text('Confirmă'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('MOS oprit'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Parametri și protecții V12'));
    await tester.tap(find.text('Parametri și protecții V12'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Parametri BMS · V12'), findsOneWidget);
    expect(
        find.widgetWithText(TextField, 'Capacitate nominală'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baterie').last);
    await tester.pumpAndSettle();
    expect(find.text('78%'), findsOneWidget);
    const channel = MethodChannel('ro.localbms/monitor');
    await channel.invokeMethod('start', {'name': 'Test emulator'});
    await tester.pump(const Duration(seconds: 1));
    expect(await channel.invokeMethod<bool>('isRunning'), true);
    await channel.invokeMethod('stop');
    await tester.pump(const Duration(seconds: 1));
    expect(await channel.invokeMethod<bool>('isRunning'), false);
  });
}
