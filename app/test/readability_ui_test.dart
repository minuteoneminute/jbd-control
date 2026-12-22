import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/appearance.dart';
import 'package:jbd_companion/cells_view.dart';
import 'package:jbd_companion/connection_view.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/history_chart.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/parameters.dart';
import 'package:jbd_companion/protocol.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await Directory('build/verification').create(recursive: true);
    await File('build/verification/readability_$name.png')
        .writeAsBytes(bytes.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });
  final t = DateTime(2026, 12, 20, 12);
  test('Light and system theme preferences persist', () async {
    final appearance = AppearanceSettings();
    await appearance.initialize();
    expect(appearance.mode, ThemeMode.dark);
    await appearance.setMode(ThemeMode.light);
    final restored = AppearanceSettings();
    await restored.initialize();
    expect(restored.mode, ThemeMode.light);
    await appearance.setMode(ThemeMode.system);
    await restored.initialize();
    expect(restored.mode, ThemeMode.system);
    appearance.dispose();
    restored.dispose();
  });
  test('Text colors have readable contrast in both palettes', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
    }

    for (final p in [RonicPalette.dark, RonicPalette.light]) {
      for (final background in [p.surface, p.backgroundColor]) {
        for (final text in [
          p.text,
          p.muted,
          p.accentGreen,
          p.accentOrange,
          p.accentRed,
          p.warning,
          p.error
        ]) {
          expect(ratio(text, background), greaterThanOrEqualTo(4.5));
        }
      }
    }
    expect(ratio(ronicGreen, backgroundColor), greaterThanOrEqualTo(4.5));
  });
  testWidgets(
      'Chart tap and arrows show actual time and value with accessible targets',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    final samples = [
      reading(t, soc: 40),
      reading(t.add(const Duration(seconds: 10)), soc: 42),
      reading(t.add(const Duration(seconds: 100)), soc: 60),
    ];
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: InteractiveHistoryChart(
                        samples: samples, metric: HistoryMetric.soc))))));
    expect(find.text('60 %'), findsOneWidget);
    await tester.tap(find.byTooltip('Citirea anterioară'));
    await tester.pump();
    expect(find.text('42 %'), findsOneWidget);
    expect(find.textContaining('12:00:10'), findsOneWidget);
    final rect = tester.getRect(find.byKey(const Key('history-chart')));
    // Near t=0, to the right of the vertical labels.
    await tester.tapAt(Offset(rect.left + 68, rect.center.dy));
    await tester.pump();
    expect(find.text('40 %'), findsOneWidget);
    await tester.tap(find.byTooltip('Citirea următoare'));
    await tester.pump();
    expect(find.text('42 %'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });
  testWidgets(
      'Cell filters identify extremes and balancing without misleading equal labels',
      (tester) async {
    final s = BatterySample.fromJson({
      ...reading(t, cells: [3.3, 3.301, 3.302]).toJson(),
      'balance': 2
    });
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: CellsOverview(
                sample: s, chemistry: Chemistry.lifepo4, fresh: true))));
    expect(find.text('C01'), findsOneWidget);
    expect(find.text('C02'), findsOneWidget);
    await tester.tap(find.text('Min / Max'));
    await tester.pumpAndSettle();
    expect(find.text('C01'), findsOneWidget);
    expect(find.text('C02'), findsNothing);
    expect(find.text('C03'), findsOneWidget);
    await tester.tap(find.text('Balansare'));
    await tester.pumpAndSettle();
    expect(find.text('C02'), findsOneWidget);
    expect(find.text('C01'), findsNothing);
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: CellsOverview(
                key: const Key('equal'),
                sample: reading(t),
                chemistry: Chemistry.unknown,
                fresh: true))));
    expect(find.text('Toate tensiunile celulelor sunt egale.'), findsOneWidget);
    expect(find.text('Min'), findsNothing);
    expect(find.text('Max'), findsNothing);
  });
  testWidgets(
      'Error keeps technical detail separate and retry invokes its read callback',
      (tester) async {
    var retries = 0;
    const raw = 'TimeoutException: device AA:BB request 0x03';
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(brightness: Brightness.light),
        home: Scaffold(
            body: ConnectionIssue(
                detail: raw,
                connected: true,
                retry: () async {
                  retries++;
                }))));
    expect(find.text(raw), findsNothing);
    await tester.tap(find.text('Reîncearcă'));
    expect(retries, 1);
    await tester.tap(find.text('Detalii'));
    await tester.pumpAndSettle();
    expect(find.text(raw), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'Changing appearance inside Settings preserves route, battery and tab',
      (tester) async {
    final c = BmsController(store: MemoryStore())..ready = true;
    c.selected = SavedBattery('A', 'RONIC A');
    final appearance = AppearanceSettings();
    await tester.pumpWidget(JbdApp(
        initialBatteryPage: true, controller: c, appearance: appearance));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Setări aplicație'), 120,
        scrollable: find.byType(Scrollable).last);
    await Scrollable.ensureVisible(
        tester.element(find.text('Setări aplicație')),
        alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setări aplicație'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Luminos').last);
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.light);
    expect(Theme.of(tester.element(find.text('Verifică acum'))).brightness,
        Brightness.light);
    expect(c.selected!.id, 'A');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await appearance.setMode(ThemeMode.system);
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.dark);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    appearance.dispose();
  });
  for (final brightness in Brightness.values) {
    testWidgets(
        'Compact phone with 200% text supports $brightness overview, cells and history',
        (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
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
      final appearance = AppearanceSettings();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'ronicTheme', brightness == Brightness.light ? 'light' : 'dark');
      final c = BmsController(store: MemoryStore())..ready = true;
      c.selected = SavedBattery('A', 'RONIC ENERGY 100 Ah',
          chemistry: Chemistry.lifepo4);
      c.sample = reading(DateTime.now(),
          cells: List.generate(16, (i) => 3.3 + i / 1000));
      c.history = List.generate(
          60,
          (i) => reading(
              DateTime.now().subtract(Duration(seconds: (60 - i) * 10)),
              soc: 50 + i ~/ 3));
      c.connected = true;
      c.error = 'Citire nereușită: TimeoutException: technical diagnostic';
      await tester.pumpWidget(JbdApp(
          initialBatteryPage: true, controller: c, appearance: appearance));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Celule').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Istoric'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final metricPicker = find.byType(DropdownButtonFormField<int>);
      await tester.scrollUntilVisible(metricPicker, 80,
          scrollable: find.byType(Scrollable).last);
      for (final metric in [HistoryMetric.soc, HistoryMetric.temperature]) {
        await Scrollable.ensureVisible(tester.element(metricPicker),
            alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(metricPicker);
        await tester.pumpAndSettle();
        final option = find.text('${metric.label} (${metric.unit})');
        await tester.scrollUntilVisible(option, 60,
            scrollable: find.byType(Scrollable).last);
        await tester.tap(option.last);
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<InteractiveHistoryChart>(
                    find.byType(InteractiveHistoryChart))
                .metric,
            metric);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Config').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Control').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      appearance.dispose();
    });
    for (final cells in [false, true]) {
      testWidgets(
          'Render $brightness ${cells ? "cells" : "chart"} with real fonts',
          (tester) async {
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          await (FontLoader('Roboto')
                ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
              .load();
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
        final key = GlobalKey();
        final s = BatterySample.fromJson({
          ...reading(t, cells: List.generate(16, (i) => 3.3 + i / 1000))
              .toJson(),
          'balance': 10
        });
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ronicTheme(brightness: brightness),
                home: Scaffold(
                    body: SafeArea(
                        child: cells
                            ? CellsOverview(
                                sample: s,
                                chemistry: Chemistry.lifepo4,
                                fresh: true)
                            : SingleChildScrollView(
                                child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: InteractiveHistoryChart(
                                        samples: List.generate(
                                            60,
                                            (i) => reading(
                                                    t.add(Duration(
                                                        seconds: i * 10)),
                                                    temperatures: [
                                                      23 + (i % 7) / 10 + i / 30
                                                    ])),
                                        metric:
                                            HistoryMetric.temperature))))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture(
            tester, key, '${brightness.name}_${cells ? "cells" : "chart"}');
      });
    }
  }
  testWidgets(
      'Light dashboard includes RONIC branding and compact connection status',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicTheme': 'light'});
    final c = BmsController(store: MemoryStore())..ready = true;
    c.selected = SavedBattery('A', 'RONIC ENERGY 100 Ah');
    c.sample = reading(DateTime.now());
    c.connected = true;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key, child: JbdApp(initialBatteryPage: true, controller: c)));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/ronic-logo.png'), key.currentContext!));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Conectat'), findsOneWidget);
    expect(find.textContaining('actualizat acum'), findsNothing);
    await capture(tester, key, 'light_dashboard');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
