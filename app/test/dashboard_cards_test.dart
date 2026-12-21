import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/battery_time_panel.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/dashboard_cards.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/palette.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });
  Future<void> fonts(WidgetTester tester) => tester.runAsync(() async {
        await (FontLoader('Roboto')
              ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
            .load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      });

  testWidgets(
      'Charge and discharge labels, magnitudes and colors change together',
      (tester) async {
    for (final brightness in Brightness.values) {
      for (final current in [44.83, -44.83, 0.0]) {
        final p = brightness == Brightness.dark
            ? RonicPalette.dark
            : RonicPalette.light;
        final suffix = current > 0
            ? 'încărcare'
            : current < 0
                ? 'descărcare'
                : '· repaus';
        await tester.pumpWidget(MaterialApp(
            theme: ronicTheme(brightness: brightness),
            home: Scaffold(
                body: BatteryElectricalPanel(
                    sample: sample(current: current), fresh: true))));
        await tester.pumpAndSettle();
        expect(find.text('Curent $suffix'), findsOneWidget);
        expect(find.text('Putere $suffix'), findsOneWidget);
        final currentText = tester
            .widget<Text>(find.text('${current.abs().toStringAsFixed(2)} A'));
        expect(
            currentText.style!.color,
            current > 0
                ? p.accentGreen
                : current < 0
                    ? p.accentRed
                    : p.muted);
        final powerText = tester.widget<Text>(
            find.text('${(52 * current).abs().toStringAsFixed(1)} W'));
        expect(powerText.style!.color, currentText.style!.color);
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: BatteryElectricalPanel(
                sample: sample(current: -44.83), fresh: false))));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('44.83 A')).style!.color,
        RonicPalette.dark.muted);
  });

  testWidgets(
      'Phone with enlarged text keeps current and power adjacent and cards compact',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await fonts(tester);
    final c = BmsController(store: MemoryStore())
      ..ready = true
      ..connected = true
      ..selected = SavedBattery('AA:BB:CC:DD:EE:12', 'RONIC · 100 Ah')
      ..sample = sample(current: 44.83);
    final key = GlobalKey();
    await tester
        .pumpWidget(RepaintBoundary(key: key, child: JbdApp(controller: c)));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/ronic-logo.png'), key.currentContext!));
    await tester.pumpAndSettle();
    final a = tester.getRect(find.byKey(const Key('battery-current')));
    final b = tester.getRect(find.byKey(const Key('battery-power')));
    expect((a.top - b.top).abs(), lessThan(1));
    expect(a.right, lessThan(b.left));
    expect(a.height, lessThan(140));
    expect(
        tester.getSize(find.byKey(const Key('battery-charge-summary'))).height,
        lessThan(160));
    expect(find.text('Curent încărcare'), findsOneWidget);
    expect(find.text('Putere încărcare'), findsOneWidget);
    await tester.ensureVisible(find.byType(BatteryTimePanel));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('charging-time'))).height,
        lessThan(140));
    expect(tester.getSize(find.byKey(const Key('discharging-time'))).height,
        lessThan(140));
    expect(tester.takeException(), isNull);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory('build/verification').create(recursive: true);
      await File('build/verification/dashboard-1.0.24-large-text.png')
          .writeAsBytes(bytes.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Very large text can stack measurements without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await fonts(tester);
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  BatteryChargeSummary(sample: sample(), fresh: true),
                  BatteryElectricalPanel(
                      sample: sample(current: -44.83), fresh: true),
                  BatteryTimePanel(sample: sample(), fresh: true),
                ])))));
    await tester.pumpAndSettle();
    final a = tester.getRect(find.byKey(const Key('battery-current')));
    final b = tester.getRect(find.byKey(const Key('battery-power')));
    expect(b.top, greaterThan(a.bottom));
    expect(tester.takeException(), isNull);
  });
}
