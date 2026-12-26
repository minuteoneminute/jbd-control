import 'package:jbd_companion/controller.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/display_preferences.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/history_chart.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/widgets.dart' show InformationGroup;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'smart_manager_test.dart' show connectedBattery;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), (call) async => true);
  });
  tearDown(() {
    binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), null);
  });

  test(
      'Cold-start choices merge with saved preferences and writes stay ordered',
      () async {
    SharedPreferences.setMockInitialValues({
      DisplayPreferences.storageKey: jsonEncode({
        'controller.history.hours': 168,
        'expanded.information-group-Despre baterie': true,
      })
    });
    final prefs = DisplayPreferences();
    await Future.wait([
      prefs.initialize(),
      prefs.set('battery.history.hours', 1),
      prefs.set('battery.history.hours', 720),
      prefs.set('battery.history.metric', HistoryMetric.soc.index),
    ]);
    prefs.dispose();
    final restored = DisplayPreferences();
    await restored.initialize();
    expect(
        restored.integer('battery.history.hours', 24, [1, 24, 168, 720]), 720);
    expect(restored.integer('controller.history.hours', 24, [1, 24, 168, 720]),
        168);
    expect(restored.flag('expanded.information-group-Despre baterie'), isTrue);
    expect(
        restored.integer('battery.history.metric', 0, [0, 1, 2, 3, 4, 5]), 4);
    restored.dispose();
  });

  test('Demo display choices never read or replace real device preferences',
      () async {
    final real = DisplayPreferences();
    await real.initialize();
    await real.set('battery.history.hours', 168);
    final demo = DisplayPreferences(persistent: false);
    await demo.initialize();
    expect(demo.integer('battery.history.hours', 24, [1, 24, 168, 720]), 24);
    await demo.set('battery.history.hours', 1);
    final restored = DisplayPreferences();
    await restored.initialize();
    expect(
        restored.integer('battery.history.hours', 24, [1, 24, 168, 720]), 168);
    for (final p in [real, demo, restored]) {
      p.dispose();
    }
  });

  test('Invalid saved values keep safe display defaults', () async {
    for (final raw in [
      '{broken',
      jsonEncode({
        'battery.history.hours': -2,
        'battery.history.metric': 999,
        'expanded.test': 'true'
      }),
    ]) {
      SharedPreferences.setMockInitialValues(
          {DisplayPreferences.storageKey: raw});
      final p = DisplayPreferences();
      await p.initialize();
      expect(p.integer('battery.history.hours', 24, [1, 24, 168, 720]), 24);
      expect(p.integer('battery.history.metric', 0, [0, 1, 2, 3, 4, 5]), 0);
      expect(p.flag('expanded.test'), isFalse);
      p.dispose();
    }
  });

  testWidgets(
      'Graph period, metric and expanded details survive app recreation',
      (t) async {
    final b = connectedBattery();
    b.history.add(b.sample!);
    Widget page(DisplayPreferences p) => DisplayPreferencesScope(
        preferences: p,
        child: MaterialApp(
            theme: ronicTheme(),
            home: Scaffold(
                body: Column(children: [
              const InformationGroup(
                  title: 'Despre baterie', children: [Text('Detaliu păstrat')]),
              Expanded(child: HistoryPage(c: b, export: () {})),
            ]))));
    final p = DisplayPreferences();
    await p.initialize();
    await t.pumpWidget(page(p));
    await t.pumpAndSettle();
    await t.tap(find.text('Despre baterie'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, '7 zile'));
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('Procent baterie (%)').last);
    await t.pumpAndSettle();
    // Let pending SharedPreferences writes finish before process recreation.
    await p.set('flush', true);
    await t.pumpWidget(const SizedBox());
    p.dispose();
    final restored = DisplayPreferences();
    await restored.initialize();
    await t.pumpWidget(page(restored));
    await t.pumpAndSettle();
    expect(find.text('Detaliu păstrat'), findsOneWidget);
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '7 zile'))
            .selected,
        isTrue);
    expect(
        t
            .widget<InteractiveHistoryChart>(
                find.byType(InteractiveHistoryChart))
            .metric,
        HistoryMetric.soc);
    await t.tap(find.text('Despre baterie'));
    await t.pumpAndSettle();
    await restored.set('flush', true);
    expect(restored.flag('expanded.information-group-Despre baterie'), isFalse);
    await t.pumpWidget(const SizedBox());
    restored.dispose();
    b.dispose();
  });

  testWidgets('Controller history restores its own period and filters readings',
      (t) async {
    final now = DateTime.now();
    final store = MemoryMpptStore();
    store.rows['M'] = [
      MpptSample(
          time: now.subtract(const Duration(hours: 30)),
          batteryVoltage: 13,
          chargeCurrent: 3),
      MpptSample(time: now, batteryVoltage: 13, chargeCurrent: 4),
    ];
    const device = SavedMppt('M', 'Controler', MpptFamily.solarLife);
    Widget page(DisplayPreferences p) => DisplayPreferencesScope(
        preferences: p,
        child: MaterialApp(
            theme: ronicTheme(),
            home: MpptHistoryPage(device: device, store: store)));
    final p = DisplayPreferences();
    await p.initialize();
    await t.pumpWidget(page(p));
    await t.pumpAndSettle();
    final oldReading = find.textContaining('3.0 A');
    expect(oldReading, findsNothing);
    await t.tap(find.widgetWithText(ChoiceChip, '7 zile'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(oldReading, 120);
    await p.set('flush', true);
    await t.pumpWidget(const SizedBox());
    p.dispose();
    final restored = DisplayPreferences();
    await restored.initialize();
    await t.pumpWidget(page(restored));
    await t.pumpAndSettle();
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '7 zile'))
            .selected,
        isTrue);
    expect(
        restored.integer('battery.history.hours', 24, [1, 24, 168, 720]), 24);
    await t.pumpWidget(const SizedBox());
    restored.dispose();
  });

  testWidgets(
      'Single battery keeps one card and a stable primary action through connection states',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: b,
            mppt: m,
            batteryPage: (_, __) => const Text('Detalii'))));
    await t.pumpAndSettle();
    final card = find.byKey(const Key('battery-summary'));
    expect(find.descendant(of: card, matching: find.byType(BatteryFlowDiagram)),
        findsOneWidget);
    expect(find.text('99%'), findsOneWidget);
    expect(find.byKey(const Key('quick-reconnect-card')), findsNothing);
    final connectedY = t.getTopLeft(find.byKey(const Key('open-battery'))).dy;
    expect(find.text('Conectată'), findsOneWidget);
    b.connected = false;
    await b.preferences();
    await t.pumpAndSettle();
    expect(find.text('Deconectată'), findsOneWidget);
    final reconnect = find.byKey(const Key('quick-reconnect-battery'));
    expect(t.getTopLeft(reconnect).dy, connectedY);
    expect(t.getSize(reconnect).height, greaterThanOrEqualTo(48));
    b.connecting = true;
    await b.preferences();
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Se conectează…'), findsNWidgets(2));
    expect(t.widget<FilledButton>(reconnect).onPressed, isNull);
    expect(t.getTopLeft(reconnect).dy, connectedY);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'System scroll position survives opening battery details and returning',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: b,
            mppt: m,
            batteryPage: (_, onManager) => TextButton(
                onPressed: onManager, child: const Text('Înapoi la sistem')))));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('open-battery')), 120,
        scrollable: find.byType(Scrollable).first);
    final position =
        t.state<ScrollableState>(find.byType(Scrollable).first).position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    await t.tap(find.byKey(const Key('open-battery')));
    await t.pumpAndSettle();
    await t.tap(find.text('Înapoi la sistem'));
    await t.pumpAndSettle();
    expect(position.pixels, offset);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
  testWidgets('Controller cards keep a 48 dp target before the first reading',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await m.add(const SavedMppt('M', 'Controler', MpptFamily.solarLife));
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: b, mppt: m, batteryPage: (_, __) => const SizedBox())));
    await t.pumpAndSettle();
    final card = find.byKey(const ValueKey('solar-summary-M'));
    await t.scrollUntilVisible(card, 150,
        scrollable: find.byType(Scrollable).first);
    final target =
        find.descendant(of: card, matching: find.byType(InkWell)).first;
    expect(t.getSize(target).height, greaterThanOrEqualTo(48));
    expect(find.descendant(of: card, matching: find.text('Deconectat')),
        findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
  testWidgets('Real reconnect never shows a previous demo as the real battery',
      (t) async {
    final b = connectedBattery()
      ..connected = false
      ..demo = true
      ..selected = SavedBattery('demo', 'Baterie demonstrativă');
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: b, mppt: m, batteryPage: (_, __) => const SizedBox())));
    await t.pumpAndSettle();
    expect(find.text('Bateria mea'), findsOneWidget);
    expect(find.text('Baterie demonstrativă'), findsNothing);
    expect(find.text('99%'), findsNothing);
    expect(find.byType(BatteryFlowDiagram), findsNothing);
    expect(find.byKey(const Key('quick-reconnect-battery')), findsOneWidget);
    expect(find.text('Deconectată'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
}
