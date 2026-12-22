import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/widgets.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/protocol.dart';
import 'olys_dual_test.dart' show DualFakeMpptTransport;
import 'monitoring_test.dart' show reading;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart'
    show MemoryMpptStore, FakeMpptTransport, ControlledMpptTransport;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_blue_plus/methods'),
            (call) async => switch (call.method) {
                  'flutterRestart' => 0,
                  'getAdapterState' => {'adapter_state': 4},
                  'isSupported' => true,
                  _ => true,
                });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_blue_plus/methods'), null);
  });
  testWidgets(
      'A dual OLYS association requires a port and compares only the explicitly selected output',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final savedBattery = SavedBattery('B', 'Bateria test');
    final battery = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true
      ..connected = true
      ..selected = savedBattery
      ..sample = BatterySample.fromJson(
          {...reading(DateTime.now()).toJson(), 'voltage': 12.8, 'current': 1});
    battery.batteries.add(savedBattery);
    final mppt = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async => DualFakeMpptTransport());
    await mppt.initialize();
    final session = await mppt.add(const SavedMppt(
        'O', 'OLYS duo', MpptFamily.chargerConnect,
        batteryId: 'B'));
    await session.start();
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: battery,
            mppt: mppt,
            batteryPage: (_, __) => const SizedBox())));
    await tester.pumpAndSettle();
    expect(find.text('Curent a doua ieșire'), findsOneWidget);
    expect(find.text('Consumatori'), findsNothing);
    expect(find.textContaining('Alege ieșirea conectată'), findsOneWidget);
    expect(find.textContaining('Bilanț orientativ al acestei surse:'),
        findsNothing);
    await tester.ensureVisible(find.byTooltip('Opțiuni controler'));
    await tester.tap(find.byTooltip('Opțiuni controler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asociază cu bateria'));
    await tester.pumpAndSettle();
    expect(find.text('Bateria test · Port principal'), findsOneWidget);
    await tester.tap(find.text('Bateria test · Port secundar'));
    await tester.pumpAndSettle();
    expect(session.device.batteryPort, MpptBatteryPort.auxiliary);
    expect(find.text('Sistemul tău'), findsOneWidget);
    expect(find.text('19.2 W'), findsOneWidget);
    expect(find.text('12.8 W'), findsOneWidget);
    expect(find.text('Livrat de solar'), findsOneWidget);
    expect(find.text('Intrat în baterie'), findsOneWidget);
    await session.stop();
    await tester.pumpAndSettle();
    expect(find.text('Sistemul tău'), findsNothing);
    expect(find.text('Intrat în baterie'), findsNothing);
    expect(find.text('Nivel baterie'), findsNothing);
    expect(find.text('Bateria test'), findsOneWidget);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
  testWidgets(
      'Selecting the physical WIN model hides nonexistent LOAD values and commands',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final battery = BmsController(store: MemoryStore())..ready = true;
    final mppt = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async => ControlledMpptTransport());
    await mppt.initialize();
    final session =
        await mppt.add(const SavedMppt('M', 'Roof', MpptFamily.solarLife));
    await session.start();
    await tester.pumpWidget(JbdApp(controller: battery, mpptController: mppt));
    await tester.pumpAndSettle();
    expect(find.text('Pornește consumatorii'), findsOneWidget);
    await mppt.update(session, session.device.copy(model: MpptModel.win60100K));
    await tester.pumpAndSettle();
    expect(session.device.model, MpptModel.win60100K);
    expect(find.text('Pornește consumatorii'), findsNothing);
    expect(find.text('Consumatori'), findsNothing);
    expect(session.fresh, true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
  testWidgets('Customer discovery hides manufacturers and protocol choices',
      (tester) async {
    final c = MpptController(store: MemoryMpptStore());
    await c.initialize();
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: MpptDevicePicker(controller: c, batteryIds: const {}))));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    for (final word in ['OLYS', 'Lumiax', 'ChargePro', 'SolarLife']) {
      expect(find.textContaining(word), findsNothing);
    }
    expect(find.text('Caută prin Bluetooth'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await tester.pump();
  });
  testWidgets(
      'Hub connects battery directly through the existing picker and cancellation stays on hub',
      (tester) async {
    final battery = BmsController(store: MemoryStore())..ready = true;
    final mppt = MpptController(store: MemoryMpptStore());
    await mppt.initialize();
    await tester.pumpWidget(JbdApp(controller: battery, mpptController: mppt));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conectează bateria'));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DeviceSheet), findsNothing);
    expect(find.text('Energia ta, într-un singur loc.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
  testWidgets(
      'Battery title opens information even when the previous workspace tab was Control',
      (tester) async {
    final battery = BmsController(store: MemoryStore())
      ..ready = true
      ..selected = SavedBattery('B', 'Bateria mea')
      ..sample = reading(DateTime.now(), soc: 99);
    final mppt = MpptController(store: MemoryMpptStore());
    await mppt.initialize();
    await tester.pumpWidget(JbdApp(controller: battery, mpptController: mppt));
    await tester.pumpAndSettle();
    expect(find.text('Bateria mea'), findsOneWidget);
    await tester.tap(find.byTooltip('Deschide toate funcțiile bateriei'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3);
    await tester.tap(find.byTooltip('Panou energie'));
    await tester.pumpAndSettle();
    expect(find.text('Adaugă controler solar'), findsOneWidget);
    expect(find.text('99%'), findsOneWidget);
    expect(find.text('Tensiune'), findsNothing);
    expect(find.text('Putere baterie'), findsNothing);
    await tester.tap(find.text('Bateria mea'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
  testWidgets(
      'Hub fits a small phone; battery workspace stays mounted when switching',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final battery = BmsController(store: MemoryStore())..ready = true;
    final mppt = MpptController(store: MemoryMpptStore());
    await mppt.initialize();
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(bottom: 28)),
            child: child!),
        home: SmartManagerHome(
            battery: battery,
            mppt: mppt,
            batteryPage: (b, back) => Scaffold(
                body: TextButton(
                    onPressed: back, child: const Text('Retour panou'))))));
    await tester.pumpAndSettle();
    expect(find.text('Conectează bateria'), findsOneWidget);
    expect(find.text('Adaugă controler solar'), findsOneWidget);
    expect(find.textContaining('OLYS'), findsNothing);
    final solarText =
        find.text('Adaugă un controler pentru a vedea producția.');
    await tester.ensureVisible(solarText);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(solarText).dy, lessThanOrEqualTo(568 - 28));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Deschide toate funcțiile bateriei'));
    await tester.pumpAndSettle();
    expect(find.text('Retour panou'), findsOneWidget);
    await tester.tap(find.text('Retour panou'));
    await tester.pumpAndSettle();
    expect(find.text('Adaugă controler solar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
  testWidgets(
      'MPPT-only shows controller values with no invented BMS percentage or correlation',
      (tester) async {
    final battery = BmsController(store: MemoryStore())..ready = true;
    final mppt = MpptController(
        store: MemoryMpptStore(), factory: (_) async => FakeMpptTransport());
    await mppt.initialize();
    final session =
        await mppt.add(const SavedMppt('M', 'Acoperiș', MpptFamily.chargePro));
    await session.start();
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: battery,
            mppt: mppt,
            batteryPage: (_, __) => const SizedBox())));
    await tester.pumpAndSettle();
    expect(find.text('Acoperiș'), findsOneWidget);
    expect(find.text('Sistemul tău'), findsNothing);
    expect(find.text('28.0 W'), findsOneWidget);
    expect(find.textContaining('Nivel estimat de MPPT:'), findsNothing);
    expect(find.textContaining('Bilanț orientativ al acestei surse:'),
        findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    battery.dispose();
    mppt.dispose();
    await tester.pump();
  });
}
