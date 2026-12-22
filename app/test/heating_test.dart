import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/dashboard_cards.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/fleet_page.dart';
import 'package:jbd_companion/heating.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;
import 'fleet_test.dart' show settled;

BatterySample heatingSample(int fet, {DateTime? time}) =>
    BatterySample.fromJson({
      ...sample().toJson(),
      'fet': fet,
      'time': (time ?? DateTime.now()).toIso8601String(),
    });

class HeatingTransport extends DemoTransport {
  int fet;
  final commands = <List<int>>[];
  HeatingTransport(this.fet);
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    commands.add([...request]);
    final reply = await super.exchange(request);
    if (request[1] == 0xa5 && request[2] == 3) {
      return JbdFrame(3, 0, [...reply.data]..[20] = fet);
    }
    return reply;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Heating decodes bit 3 independently of MOS and capacity unit flags',
      () {
    for (final fet in [0, 1, 2, 3, 4, 8, 9, 10, 11, 0x80, 0x83, 0x8b]) {
      final s = heatingSample(fet);
      expect(s.heatingActive, [8, 9, 10, 11, 0x8b].contains(fet));
      expect(s.chargingEnabled, fet & 1 != 0);
      expect(s.dischargingEnabled, fet & 2 != 0);
      expect(BatterySample.fromJson(s.toJson()).heatingActive, s.heatingActive);
    }
  });

  test('Old batteries migrate to hidden automatic heating, preserving data',
      () async {
    SharedPreferences.setMockInitialValues({
      'batteries': jsonEncode([
        {'id': 'A', 'name': 'RONIC fără încălzire', 'chemistry': 2},
        {'id': 'B', 'name': 'RONIC necunoscută'}
      ]),
      'last': 'A',
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    try {
      expect(c.selected!.name, 'RONIC fără încălzire');
      expect(c.batteries[0].chemistry.index, 2);
      for (final b in c.batteries) {
        expect(b.heating.mode, HeatingMode.automatic);
        expect(b.heating.reportingObserved, false);
        expect(b.heating.stateFor(heatingSample(3)), isNull);
      }
      expect(c.service.unlocked, false);
    } finally {
      c.dispose();
    }
  });

  test('Zero, historical, disconnected and future flags never prove support',
      () async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    final b = SavedBattery('A', 'A');
    c.batteries.add(b);
    try {
      for (final (s, connected) in [
        (heatingSample(3), true),
        (heatingSample(11), false),
        (
          heatingSample(11,
              time: DateTime.now().subtract(const Duration(minutes: 5))),
          true
        ),
        (
          heatingSample(11,
              time: DateTime.now().add(const Duration(minutes: 5))),
          true
        ),
      ]) {
        await c.observeHeating(b, s, connected: connected);
        expect(b.heating.reportingObserved, false);
        expect(b.heating.stateFor(s), isNull);
      }
    } finally {
      c.dispose();
    }
  });

  test('Profiles and observed reporting persist per MAC and stay isolated',
      () async {
    var c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    final a = SavedBattery('A', 'Baterie cu încălzire');
    final b = SavedBattery('B', 'Baterie fără încălzire');
    c.batteries.addAll([a, b]);
    c.selected = a;
    await c.setHeatingMode(HeatingMode.absent, battery: b);
    await c.observeHeating(a, heatingSample(11), connected: true);
    await c.observeHeating(b, heatingSample(11), connected: true);
    expect(a.heating.stateFor(heatingSample(11)), HeatingState.active);
    expect(a.heating.stateFor(heatingSample(3)), HeatingState.inactive);
    expect(b.heating.stateFor(heatingSample(11)), isNull);
    expect(b.heating.reportingObserved, false);
    await c.rename('RONIC redenumită', battery: a);
    c.dispose();
    c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    try {
      expect(c.batteries[0].name, 'RONIC redenumită');
      expect(c.batteries[0].heating.mode, HeatingMode.automatic);
      expect(c.batteries[0].heating.reportingObserved, true);
      expect(c.batteries[0].heating.stateFor(heatingSample(3)),
          HeatingState.inactive);
      expect(c.batteries[1].heating.mode, HeatingMode.absent);
      await c.setHeatingMode(HeatingMode.present, battery: c.batteries[1]);
      expect(c.batteries[1].heating.stateFor(heatingSample(3)),
          HeatingState.unavailable);
      expect(c.service.unlocked, false, reason: 'Local display preference');
    } finally {
      c.dispose();
    }
  });

  test('Primary reads detect heating without extra reads or BMS writes',
      () async {
    final transport = HeatingTransport(3);
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        demoTransportFactory: () => transport);
    await c.initialize();
    final a = SavedBattery('A', 'A');
    c.batteries.add(a);
    try {
      await c.connect('A', 'A', simulated: true);
      expect(c.heatingState, isNull);
      transport.fet = 11;
      await c.poll();
      expect(c.heatingState, HeatingState.active);
      transport.fet = 3;
      await c.poll();
      expect(c.heatingState, HeatingState.inactive);
      final count = transport.commands.length;
      await c.setHeatingMode(HeatingMode.absent, battery: a);
      expect(c.heatingState, isNull);
      await c.setHeatingMode(HeatingMode.present, battery: a);
      expect(c.heatingState, HeatingState.inactive);
      expect(transport.commands.length, count);
      expect(
          transport.commands
              .every((r) => r[1] == 0xa5 && [3, 4, 5].contains(r[2])),
          true);
      final report = jsonDecode(await c.report());
      expect(report['heating']['reportingObserved'], true);
      expect(report['heating']['activeFlag'], false);
      expect(report['heating']['displayState'], 'inactive');
    } finally {
      c.dispose();
    }
  });

  test('Fleet detects heating only on the battery reporting it', () async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    c.batteries.addAll([SavedBattery('A', 'A'), SavedBattery('B', 'B')]);
    final transports = <String, HeatingTransport>{};
    final fleet = FleetController(c,
        automatic: false,
        transportFactory: (id, _) async =>
            transports[id] = HeatingTransport(id == 'A' ? 11 : 3));
    try {
      await fleet.setMonitoring('A', true);
      await fleet.setMonitoring('B', true);
      await settled(fleet);
      for (var i = 0;
          i < 30 && !c.batteries[0].heating.reportingObserved;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(c.batteries[0].heating.reportingObserved, true);
      expect(c.batteries[1].heating.reportingObserved, false);
      expect(
          transports.values.every((t) => t.commands.every((r) => r[1] == 0xa5)),
          true);
    } finally {
      fleet.dispose();
      c.dispose();
    }
  });

  testWidgets('No-heating profiles leave no indicator or reserved space',
      (tester) async {
    final s = heatingSample(3);
    double? originalHeight;
    for (final profile in [
      const HeatingProfile(),
      const HeatingProfile(mode: HeatingMode.absent, reportingObserved: true)
    ]) {
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(),
          home: Scaffold(
              body: BatteryChargeSummary(
                  sample: s, fresh: true, heating: profile.stateFor(s)))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('battery-heating')), findsNothing);
      final height = tester.getSize(find.byType(BatteryChargeSummary)).height;
      if (originalHeight != null) expect(height, originalHeight);
      originalHeight = height;
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'Heating states fit small phones and enlarged text in both themes',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    for (final brightness in Brightness.values) {
      final palette = brightness == Brightness.dark
          ? RonicPalette.dark
          : RonicPalette.light;
      for (final width in [320.0, 360.0]) {
        tester.view.physicalSize = Size(width, 640);
        for (final scale in [1.0, 1.4, 2.0]) {
          for (final state in HeatingState.values) {
            for (final fresh in [true, false]) {
              final key = GlobalKey();
              await tester.pumpWidget(MaterialApp(
                  theme: ronicTheme(brightness: brightness),
                  builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!),
                  home: RepaintBoundary(
                      key: key,
                      child: Scaffold(
                          body: ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                            BatteryChargeSummary(
                                sample: heatingSample(11),
                                fresh: fresh,
                                heating: state),
                            BatteryElectricalPanel(
                                sample: heatingSample(11), fresh: fresh),
                          ])))));
              await tester.pumpAndSettle();
              final heater = find.byKey(const Key('battery-heating'));
              final icon = tester.widget<Icon>(
                  find.descendant(of: heater, matching: find.byType(Icon)));
              expect(
                  icon.color,
                  fresh && state == HeatingState.active
                      ? palette.accentOrange
                      : palette.muted);
              final rect = tester.getRect(heater);
              final summary = tester
                  .getRect(find.byKey(const Key('battery-charge-summary')));
              expect(summary.contains(rect.topLeft), true);
              expect(summary.contains(rect.bottomRight), true);
              if (!fresh && state != HeatingState.unavailable) {
                expect(find.textContaining('Ultima citire:'), findsOneWidget);
              }
              if (scale == 1) expect(rect.height, lessThan(40));
              expect(tester.takeException(), isNull);
              if (brightness == Brightness.dark &&
                  width == 360 &&
                  scale == 1 &&
                  state == HeatingState.active &&
                  fresh) {
                final boundary = key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
                await tester.runAsync(() async {
                  final image = await boundary.toImage(pixelRatio: 2);
                  final bytes =
                      (await image.toByteData(format: ui.ImageByteFormat.png))!;
                  await Directory('build/verification').create(recursive: true);
                  await File('build/verification/heating-summary.png')
                      .writeAsBytes(bytes.buffer.asUint8List());
                  image.dispose();
                });
              }
            }
          }
        }
      }
    }
  });

  testWidgets('Config saves heating on the battery chosen when dialog opened',
      (tester) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    final a = SavedBattery('A', 'Cu încălzire'),
        b = SavedBattery('B', 'Fără încălzire');
    c.batteries.addAll([a, b]);
    c.selected = a;
    c.sample = heatingSample(3);
    c.connected = true;
    try {
      await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Config'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Încălzire baterie'), 180);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Încălzire baterie'));
      await tester.pumpAndSettle();
      c.selected = b;
      final option =
          find.widgetWithText(RadioListTile<HeatingMode>, 'Cu încălzire');
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(a.heating.mode, HeatingMode.present);
      expect(b.heating.mode, HeatingMode.automatic);
      expect(c.service.unlocked, false);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
  });

  testWidgets(
      'Fleet omits heater for batteries explicitly marked without heating',
      (tester) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    final b = SavedBattery('A', 'RONIC',
        heating: const HeatingProfile(
            mode: HeatingMode.absent, reportingObserved: true));
    c.batteries.add(b);
    c.selected = b;
    c.sample = heatingSample(11);
    c.connected = true;
    final fleet = FleetController(c, automatic: false);
    try {
      await tester.pumpWidget(
          MaterialApp(theme: ronicTheme(), home: FleetPage(fleet: fleet)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Deschide bateria'), 180);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('battery-heating')), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      fleet.dispose();
      c.dispose();
    }
  });
}
