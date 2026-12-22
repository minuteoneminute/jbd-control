import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/connection_view.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/protocol.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Reading age and polling do not move or reload the dashboard',
      (tester) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    for (final width in [320.0, 360.0, 412.0]) {
      tester.view.physicalSize = Size(width * 2, 1600);
      for (final scale in [1.0, 1.3, 1.4, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final c = BmsController(store: MemoryStore(), automaticPolling: false)
          ..ready = true
          ..connected = true
          ..selected = SavedBattery('AA:BB:CC:DD:EE:12', 'RONIC · 100 Ah')
          ..sample = sample();
        await tester
            .pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
        await tester.pumpAndSettle();
        final summary = find.byKey(const Key('battery-charge-summary'));
        final element = tester.element(summary);
        final top = tester.getTopLeft(summary).dy;
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        for (final age in [0, 1, 3, 8, 11]) {
          c.sample = BatterySample.fromJson({
            ...sample(current: 20 + age.toDouble()).toJson(),
            'time': DateTime.now()
                .subtract(Duration(seconds: age))
                .toIso8601String()
          });
          c.busy = age.isOdd;
          await c.preferences();
          await tester.pumpAndSettle();
          expect(
              find.descendant(
                  of: find.byType(ConnectionHeader),
                  matching: find.text('Conectat')),
              findsOneWidget);
          expect(
              find.descendant(
                  of: find.byType(ConnectionHeader),
                  matching:
                      find.textContaining(RegExp('actualizat|secund|acum'))),
              findsNothing);
          expect(tester.element(summary), same(element));
          expect(tester.getTopLeft(summary).dy, closeTo(top, .1),
              reason: '$width dp, scale $scale, age $age');
          expect(tester.takeException(), isNull);
        }
        final offset = scroll.maxScrollExtent.clamp(0, 80).toDouble();
        scroll.jumpTo(offset);
        await tester.pumpAndSettle();
        c.sample = sample(current: -12.34);
        c.busy = false;
        await c.preferences();
        await tester.pumpAndSettle();
        expect(scroll.pixels, closeTo(offset, .1));
        expect(find.text('Curent descărcare'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
        for (final tab in ['Celule', 'Config', 'Control']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          final content = find.byType(IndexedStack).first;
          final contentTop = tester.getTopLeft(content).dy;
          for (final age in [0, 1, 8]) {
            c.sample = BatterySample.fromJson({
              ...sample().toJson(),
              'time': DateTime.now()
                  .subtract(Duration(seconds: age))
                  .toIso8601String()
            });
            c.busy = age.isOdd;
            await c.preferences();
            await tester.pumpAndSettle();
            expect(tester.getTopLeft(content).dy, closeTo(contentTop, .1),
                reason: '$tab, $width dp, scale $scale, age $age');
            expect(tester.takeException(), isNull);
          }
        }
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      }
    }
  });
}
