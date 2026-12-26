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
import 'package:jbd_companion/protocol.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });
  Future<void> fonts(WidgetTester tester) => tester.runAsync(() async {
        await (FontLoader('Lato')
              ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
            .load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
      });

  testWidgets('Summary shows the maximum sensor temperature and missing data',
      (tester) async {
    for (final temperatures in <List<double>>[
      [23.5, 26.7, 24.0],
      [-12.5, -8.2],
      [],
    ]) {
      final s = BatterySample.fromJson(
          {...sample().toJson(), 'temperatures': temperatures});
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(),
          home: Scaffold(body: BatteryChargeSummary(sample: s, fresh: true))));
      await tester.pumpAndSettle();
      final expected = temperatures.isEmpty
          ? '— °C'
          : temperatures.first < 0
              ? '-8.2 °C'
              : '26.7 °C';
      expect(find.text(expected), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const Key('battery-charge-summary')),
              matching: find.byKey(const Key('battery-temperature'))),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('MOS states follow both BMS flags independently of current flow',
      (tester) async {
    for (final brightness in Brightness.values) {
      final palette = brightness == Brightness.dark
          ? RonicPalette.dark
          : RonicPalette.light;
      for (final fet in [0, 1, 2, 3]) {
        for (final current in [-20.0, 0.0, 20.0]) {
          final s = BatterySample.fromJson(
              {...sample(current: current).toJson(), 'fet': fet});
          await tester.pumpWidget(MaterialApp(
              theme: ronicTheme(brightness: brightness),
              home: Scaffold(
                  body: BatteryChargeSummary(sample: s, fresh: true))));
          await tester.pumpAndSettle();
          for (final entry in {
            'battery-charge-mos': fet & 1 != 0,
            'battery-discharge-mos': fet & 2 != 0
          }.entries) {
            final mos = find.byKey(Key(entry.key));
            expect(
                find.descendant(
                    of: mos,
                    matching: find.text(entry.value ? 'Permisă' : 'Oprită')),
                findsOneWidget);
            final icon = tester.widget<Icon>(
                find.descendant(of: mos, matching: find.byType(Icon)));
            expect(icon.icon,
                entry.value ? Icons.check_circle_outline : Icons.block);
            expect(
                icon.color, entry.value ? palette.accentGreen : palette.muted);
            final tooltip = tester.widget<Tooltip>(
                find.descendant(of: mos, matching: find.byType(Tooltip)));
            expect(
                tooltip.message,
                startsWith(entry.key == 'battery-charge-mos'
                    ? 'Încărcare'
                    : 'Descărcare'));
          }
        }
      }
      final stale = BatterySample.fromJson({...sample().toJson(), 'fet': 1});
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: Scaffold(
              body: BatteryChargeSummary(sample: stale, fresh: false))));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('25.0 °C')).style!.color,
          palette.muted);
      for (final key in ['battery-charge-mos', 'battery-discharge-mos']) {
        final mos = find.byKey(Key(key));
        final icon = tester.widget<Icon>(
            find.descendant(of: mos, matching: find.byType(Icon)));
        expect(icon.color, palette.muted);
        final tooltip = tester.widget<Tooltip>(
            find.descendant(of: mos, matching: find.byType(Tooltip)));
        expect(tooltip.message, contains('la ultima citire'));
      }
      expect(tester.takeException(), isNull);
    }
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
    await tester.pumpWidget(RepaintBoundary(
        key: key, child: JbdApp(initialBatteryPage: true, controller: c)));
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
        lessThan(180));
    final summary =
        tester.getRect(find.byKey(const Key('battery-charge-summary')));
    final temperature =
        tester.getRect(find.byKey(const Key('battery-temperature')));
    final percentage = tester.getRect(find.text('60%'));
    expect(temperature.left, greaterThan(percentage.right));
    expect(temperature.center.dy,
        inInclusiveRange(percentage.top, percentage.bottom));
    for (final key in ['battery-charge-mos', 'battery-discharge-mos']) {
      final mos = tester.getRect(find.byKey(Key(key)));
      expect(summary.contains(mos.center), isTrue);
      expect(mos.bottom, lessThan(a.top));
    }
    expect(find.text('Curent încărcare'), findsOneWidget);
    expect(find.text('Putere încărcare'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Autonomie și încărcare'), 120,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Autonomie și încărcare'));
    await tester.pumpAndSettle();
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
      await File('build/verification/dashboard-1.0.26-large-text.png')
          .writeAsBytes(bytes.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Overview shows active protections without a redundant normal-status card',
      (tester) async {
    await fonts(tester);
    for (final protections in [0, 1 | (1 << 10)]) {
      final c = BmsController(store: MemoryStore())
        ..ready = true
        ..connected = true
        ..selected = SavedBattery('AA:BB:CC:DD:EE:12', 'RONIC · 100 Ah')
        ..sample = BatterySample.fromJson(
            {...sample().toJson(), 'protections': protections});
      await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
      await tester.pumpAndSettle();
      if (protections == 0) {
        expect(find.text('Fără alerte active'), findsNothing);
      } else {
        const label = 'Supratensiune celulă\nScurtcircuit';
        await tester.scrollUntilVisible(find.text(label), 200,
            scrollable: find.byType(Scrollable).first);
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('MOS încărcare'), findsNothing);
      expect(find.text('MOS descărcare'), findsNothing);
      expect(find.text('Temperatură maximă'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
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
