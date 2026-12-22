import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Renaming another saved battery preserves the connection and persists',
      () async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    final a = SavedBattery('AA:BB:CC:DD:EE:12', 'Bateria A');
    final b = SavedBattery('AA:BB:CC:DD:EE:13', 'Bateria B');
    c.batteries.addAll([a, b]);
    c.selected = a;
    c.connected = true;
    c.busy = true;
    await c.rename('  Depozit nord  ', battery: b);
    expect(a.name, 'Bateria A');
    expect(b.name, 'Depozit nord');
    expect(c.selected, same(a));
    expect(c.connected, isTrue);
    expect(c.busy, isTrue);
    expect(c.service.unlocked, isFalse);
    final restored =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await restored.initialize();
    expect(restored.selected!.id, a.id);
    expect(restored.batteries.last.name, 'Depozit nord');
    c.batteries.remove(b);
    await expectLater(
        c.rename('Baterie eliminată', battery: b), throwsStateError);
    expect(a.name, 'Bateria A');
    c.dispose();
    restored.dispose();
  });

  testWidgets('Config exposes renaming without Service and rejects empty names',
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
    final a = SavedBattery('AA:BB:CC:DD:EE:12', 'Bateria A');
    final b = SavedBattery('AA:BB:CC:DD:EE:13', 'Bateria B');
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true
      ..connected = true
      ..selected = a
      ..sample = sample();
    c.batteries.addAll([a, b]);
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsOneWidget);
    await tester.tap(find.text('Redenumește bateria'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Salvează'));
    await tester.pumpAndSettle();
    expect(find.text('Introdu un nume pentru baterie.'), findsOneWidget);
    expect(a.name, 'Bateria A');
    // Saving must still rename the battery for which the dialog was opened.
    c.selected = b;
    await c.preferences();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '  Garaj  ');
    await tester.tap(find.text('Salvează'));
    await tester.pumpAndSettle();
    expect(a.name, 'Garaj');
    expect(b.name, 'Bateria B');
    expect(c.selected, same(b));
    expect(c.service.unlocked, isFalse);
    expect(find.text('Numele bateriei a fost salvat.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Redenumește bateria'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Nume anulat');
    await tester.tap(find.text('Anulează'));
    await tester.pumpAndSettle();
    expect(b.name, 'Bateria B');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
