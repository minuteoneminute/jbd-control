import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'battery_time_test.dart' show sample;
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'bms_monitoring_connection_test.dart' show BatteryGattSimulator;
import 'readability_ui_test.dart' show capture;

const id = BatteryGattSimulator.id;
const options = BatteryConnectionOptions(ConnectionProtocol.bmsMonitoring10,
    preferResponse: true);

class ReconnectRecorder extends BmsController {
  final connections = <Map<String, dynamic>>[];
  ReconnectRecorder() : super(store: MemoryStore(), automaticPolling: false);
  @override
  Future<void> connect(String id, String name,
      {bool simulated = false,
      bool retry = false,
      BatteryConnectionOptions? connectionOptions}) async {
    connections.add({
      'id': id,
      'name': name,
      'simulated': simulated,
      'options': connectionOptions?.toJson()
    });
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicGuideSeenVersion': 1});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  test(
      'One saved battery is selected on restart even without a last preference',
      () async {
    final stored = MemoryStore()..rows[id] = [sample()];
    SharedPreferences.setMockInitialValues({
      'automaticUpdates': false,
      'batteries': jsonEncode([
        SavedBattery(id, 'RONIC unică', connectionOptions: options).toJson()
      ])
    });
    final c = BmsController(store: stored, automaticPolling: false);
    try {
      await c.initialize();
      expect(c.selected!.id, id);
      expect(c.sample, isNotNull);
      expect(c.fresh, false);
      expect(c.canReconnect, true);
      expect(c.reconnectTarget!.connectionOptions!.toJson(), options.toJson());
    } finally {
      c.dispose();
    }
  });

  test(
      'Reconnect uses the selected battery and stored protocol, and respects operation locks',
      () async {
    final c = ReconnectRecorder();
    try {
      await c.initialize();
      final battery = SavedBattery(id, 'RONIC', connectionOptions: options);
      c.batteries
          .addAll([SavedBattery('AA:BB:CC:DD:EE:92', 'Altă baterie'), battery]);
      c.selected = battery;
      await c.disconnect();
      await c.reconnectLastBattery();
      expect(c.connections.single, {
        'id': id,
        'name': 'RONIC',
        'simulated': false,
        'options': options.toJson()
      });
      for (final lock in ['busy', 'connecting', 'connected', 'test']) {
        c.busy = lock == 'busy';
        c.connecting = lock == 'connecting';
        c.connected = lock == 'connected';
        if (lock == 'test') await c.prepareConnectionTest(id);
        expect(c.canReconnect, false, reason: lock);
        await c.reconnectLastBattery();
        expect(c.connections, hasLength(1));
        if (lock == 'test') c.finishConnectionTest(id);
      }
    } finally {
      c.dispose();
    }
  });

  test(
      'The last real battery remains the target after a demo session and isolated controllers cannot reconnect',
      () async {
    final first = SavedBattery(id, 'Prima'),
        second = SavedBattery('AA:BB:CC:DD:EE:92', 'Ultima');
    SharedPreferences.setMockInitialValues({
      'automaticUpdates': false,
      'last': second.id,
      'batteries': jsonEncode([first.toJson(), second.toJson()])
    });
    final c = ReconnectRecorder();
    final isolated = BmsController(
        isolated: true, store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      c.selected = SavedBattery('demo', 'Demo');
      c.demo = true;
      await c.reconnectLastBattery();
      expect(c.connections.single['id'], second.id);
      expect(c.connections.single['simulated'], false);
      await isolated.initialize();
      isolated.selected = first;
      expect(isolated.canReconnect, false);
      await isolated.reconnectLastBattery();
      expect(isolated.connecting, false);
    } finally {
      c.dispose();
      isolated.dispose();
    }
  });

  test(
      'Production reconnect reuses the saved legacy protocol twice without a BLE scan',
      () async {
    final native = BatteryGattSimulator(variant: 0x10)..install();
    SharedPreferences.setMockInitialValues({
      'automaticUpdates': false,
      'last': id,
      'batteries': jsonEncode(
          [SavedBattery(id, 'RONIC', connectionOptions: options).toJson()])
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      for (var n = 0; n < 2; n++) {
        await c.reconnectLastBattery();
        expect(c.connected, true, reason: c.error);
        expect(c.selected!.connectionOptions!.toJson(), options.toJson());
        await c.disconnect();
      }
      expect(native.calls.where((v) => v.method == 'connect'), hasLength(2));
      expect(native.calls.where((v) => v.method == 'startScan'), isEmpty);
    } finally {
      await c.disconnect();
      c.dispose();
    }
  });

  testWidgets(
      'The first page reconnects from button, name and diagram and keeps history separate',
      (t) async {
    final c = ReconnectRecorder()
      ..ready = true
      ..selected = SavedBattery(id, 'RONIC', connectionOptions: options)
      ..sample = sample();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: c,
            mppt: m,
            batteryPage: (_, __) => const Text('Detaliile bateriei'))));
    await t.pumpAndSettle();
    final button = find.byKey(const Key('quick-reconnect-battery'));
    expect(t.getSize(button).height, greaterThanOrEqualTo(48));
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('quick-reconnect-name')));
    await t.pumpAndSettle();
    final diagram = find.byKey(const Key('battery-only-target'));
    await t.ensureVisible(diagram);
    await t.tap(diagram);
    await t.pumpAndSettle();
    expect(c.connections, hasLength(3));
    expect(c.connections.every((v) => v['id'] == id), true);
    c.busy = true;
    await c.preferences();
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    final details = find.text('Vezi ultima citire și detaliile');
    await t.ensureVisible(details);
    await t.tap(details);
    await t.pumpAndSettle();
    expect(find.text('Detaliile bateriei'), findsOneWidget);
    expect(c.connections, hasLength(3));
    await t.pumpWidget(const SizedBox());
    c.dispose();
    m.dispose();
  });

  testWidgets(
      'Standalone artwork and reconnect fit a small phone in both themes and large text',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final scale in [1.0, 1.4, 2.0]) {
      for (final brightness in Brightness.values) {
        final c = ReconnectRecorder()
          ..ready = true
          ..selected = SavedBattery(id, 'RONIC baterie cu denumire lungă')
          ..sample = sample();
        final m = MpptController(store: MemoryMpptStore());
        await m.initialize();
        await t.pumpWidget(MaterialApp(
            theme: ronicTheme(brightness: brightness),
            builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true),
                child: child!),
            home: SmartManagerHome(
                battery: c,
                mppt: m,
                batteryPage: (_, __) => const SizedBox())));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$brightness $scale');
        await t.scrollUntilVisible(find.byType(BatteryFlowDiagram), 180,
            scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$brightness $scale');
        await t.pumpWidget(const SizedBox());
        c.dispose();
        m.dispose();
      }
    }
  });

  testWidgets(
      'Capture the connected and disconnected single-battery first page',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final c = ReconnectRecorder()
      ..ready = true
      ..connected = true
      ..selected = SavedBattery(id, 'RONIC 12314SDSG_001')
      ..sample = sample(current: 39.95);
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ronicTheme(),
            home: SmartManagerHome(
                battery: c,
                mppt: m,
                batteryPage: (_, __) => const SizedBox()))));
    await t.pumpAndSettle();
    for (final connected in [true, false]) {
      c.connected = connected;
      await c.preferences();
      await t.pumpAndSettle();
      await capture(t, key, 'reconnect_${connected ? 'connected' : 'offline'}');
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
    c.dispose();
    m.dispose();
  });
}
