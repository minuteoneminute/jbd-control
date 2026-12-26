import 'package:jbd_companion/solar_setup_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/appearance.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart'
    show MemoryMpptStore, FakeMpptTransport, ControlledMpptTransport;
import 'olys_dual_test.dart' show DualFakeMpptTransport;
import 'monitoring_test.dart' show reading;
import 'readability_ui_test.dart' show capture;

Future<void> rootTab(WidgetTester t, String label) async {
  await t.tap(find.widgetWithText(NavigationDestination, label));
  await t.pumpAndSettle();
}

BmsController connectedBattery() {
  final b = BmsController(store: MemoryStore(), automaticPolling: false)
    ..ready = true
    ..connected = true
    ..selected = SavedBattery('B', 'Bateria mea')
    ..sample = BatterySample.fromJson({
      ...reading(DateTime.now(), current: 1, soc: 99).toJson(),
      'voltage': 12.8
    });
  b.batteries.add(b.selected!);
  return b;
}

class WarmDualTransport extends DualFakeMpptTransport {
  @override
  Future<MpptSample> read() async => MpptSample.fromJson({
        ...(await super.read()).toJson(),
        'controllerTemperature': 38.5,
        'batteryTemperature': 22.0,
      });
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicGuideSeenVersion': 1});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'),
        (call) async => switch (call.method) {
              'flutterRestart' => 0,
              'getAdapterState' => {'adapter_state': 4},
              'isSupported' => true,
              _ => true
            });
  });
  tearDown(() {
    binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), null);
  });
  testWidgets(
      'One app shell keeps the same navigation while opening battery information and commands',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.text('99%'), findsOneWidget);
    expect(find.text('Putere baterie'), findsNothing);
    expect(find.byType(Scaffold), findsOneWidget);
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Informații'))
            .selected,
        true);
    await t.tap(find.widgetWithText(ChoiceChip, 'Comenzi'));
    await t.pumpAndSettle();
    expect(find.text('Controlul bateriei'), findsOneWidget);
    await rootTab(t, 'Sistem');
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Informații'))
            .selected,
        true);
    await rootTab(t, 'Istoric');
    expect(find.text('Rapoarte și export'), findsOneWidget);
    await rootTab(t, 'Setări');
    await t.tap(find.text('Preferințe'));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<ThemeMode>), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Preferințe'), findsOneWidget);
    await t.tap(find.text('Asistență'));
    await t.pumpAndSettle();
    expect(find.text('Test conectare baterie'), findsOneWidget);
    expect(find.text('Setări aplicație'), findsNothing);
    expect(find.byType(Scaffold), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('Alerte baterie'));
    await t.pumpAndSettle();
    expect(find.byType(Scaffold), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
  testWidgets(
      'First connection scans batteries directly; solar remains optional in Devices',
      (t) async {
    t.view.physicalSize = const Size(640, 1136);
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = BmsController(store: MemoryStore())..ready = true;
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.add_circle_outline), findsNothing);
    expect(t.getRect(find.text('Conectează bateria')).bottom,
        lessThan(t.getRect(find.byType(NavigationBar)).top));
    await t.tap(find.text('Conectează bateria'));
    await t.pumpAndSettle();
    expect(find.byType(DeviceSheet), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Construiește-ți sistemul'), findsOneWidget);
    await rootTab(t, 'Dispozitive');
    await t.tap(find.text('Controler'));
    await t.pumpAndSettle();
    expect(find.byType(MpptDevicePicker), findsOneWidget);
    expect(find.byType(MpptCatalogPage), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    for (final word in ['OLYS', 'Lumiax', 'ChargePro', 'SolarLife']) {
      expect(find.textContaining(word), findsNothing);
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
  testWidgets(
      'A dual controller appears as a system only after its wired output is confirmed; disconnect removes the flow',
      (t) async {
    t.view.physicalSize = const Size(720, 1440);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final b = connectedBattery();
    final m = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async => DualFakeMpptTransport());
    await m.initialize();
    final s = await m.add(const SavedMppt(
        'O', 'OLYS duo', MpptFamily.chargerConnect,
        batteryId: 'B'));
    await s.start();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsNothing);
    await t.tap(find.text('Controler solar'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Opțiuni controler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Asociază cu bateria'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bateria mea · Port secundar'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    expect(
        t
            .widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram))
            .snapshot
            .solarW,
        closeTo(19.2, 1e-10));
    await t.scrollUntilVisible(find.text('Energie în perioada conectată'), 120);
    await t.tap(find.text('Energie în perioada conectată'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Intrat în baterie'), 120);
    expect(find.text('Intrat în baterie'), findsOneWidget);
    await t.scrollUntilVisible(
        find.byKey(const Key('flow-battery-target')), -180);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('flow-battery-target')));
    await t.pumpAndSettle();
    expect(find.byType(Scaffold), findsOneWidget);
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Informații'))
            .selected,
        true);
    await rootTab(t, 'Sistem');
    await t.tap(find.byKey(const Key('flow-solar-target')));
    await t.pumpAndSettle();
    expect(find.byTooltip('Opțiuni controler'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await t.scrollUntilVisible(find.byKey(const Key('solar-summary-O')), 150);
    await t.pumpAndSettle();
    final solarCard = find.byKey(const Key('solar-summary-O'));
    expect(find.descendant(of: solarCard, matching: find.text('Livrat 19.2 W')),
        findsOneWidget);
    expect(
        find.descendant(
            of: solarCard, matching: find.byTooltip('Temperatură controler')),
        findsOneWidget);
    await t.tap(
        find.descendant(of: solarCard, matching: find.text('Controler solar')));
    await t.pumpAndSettle();
    await t.tap(find.text('Baterie și ieșiri'));
    await t.pumpAndSettle();
    expect(find.text('Temperatură baterie'), findsOneWidget);
    expect(find.text('Tensiune a doua ieșire'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('battery-summary')), -150);
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byKey(const Key('battery-summary')),
        matching: find.text('Bateria mea')));
    await t.pumpAndSettle();
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Informații'))
            .selected,
        true);
    await rootTab(t, 'Sistem');
    await s.stop();
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsNothing);
    expect(find.byType(BatteryFlowDiagram), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('battery-summary')), -150);
    expect(find.text('99%'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
  testWidgets(
      'Solar alone stays independent with no invented battery level or system flow',
      (t) async {
    final b = BmsController(store: MemoryStore())..ready = true;
    final m = MpptController(
        store: MemoryMpptStore(), factory: (_) async => FakeMpptTransport());
    await m.initialize();
    final s =
        await m.add(const SavedMppt('M', 'Acoperiș', MpptFamily.chargePro));
    await s.start();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsNothing);
    await t.tap(find.text('Acoperiș'));
    await t.pumpAndSettle();
    expect(find.text('28.0 W'), findsOneWidget);
    expect(find.textContaining('Nivel baterie'), findsNothing);
    await t.tap(find.byTooltip('Opțiuni controler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Redenumește'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Solar rulotă');
    await t.tap(find.text('Salvează'));
    await t.pumpAndSettle();
    expect(find.text('Solar rulotă'), findsWidgets);
    await t.tap(find.byTooltip('Opțiuni controler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Elimină dispozitivul'));
    await t.pumpAndSettle();
    await t.tap(find.text('Elimină'));
    await t.pumpAndSettle();
    expect(m.sessions, isEmpty);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byTooltip('Opțiuni controler'), findsNothing);

    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
  testWidgets(
      'A provisioned controller without consumer output never offers its command',
      (t) async {
    final b = BmsController(store: MemoryStore())..ready = true;
    final m = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async => ControlledMpptTransport());
    await m.initialize();
    final s = await m.add(const SavedMppt('M', 'Acoperiș', MpptFamily.solarLife,
        model: MpptModel.win60100K));
    await s.start();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    await t.tap(find.text('Acoperiș'));
    await t.pumpAndSettle();
    expect(find.text('Pornește consumatorii'), findsNothing);
    expect(find.text('Consumatori'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets(
        'Battery alone is complete without any solar drawing in ${brightness.name}',
        (t) async {
      t.view.physicalSize = const Size(720, 1440);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final b = connectedBattery();
      b.sample = BatterySample.fromJson({
        ...b.sample!.toJson(),
        'temperatures': [21.0, 27.5]
      });
      final m = MpptController(store: MemoryMpptStore());
      await m.initialize();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(padding: const EdgeInsets.only(bottom: 28)),
                  child: child!),
              home: SmartManagerHome(
                  battery: b,
                  mppt: m,
                  batteryPage: (_, __) => const SizedBox()))));
      await t.pumpAndSettle();
      expect(find.byType(BatteryFlowDiagram), findsOneWidget);
      expect(find.byType(EnergyFlowDiagram), findsNothing);
      expect(find.byKey(const Key('flow-solar-target')), findsNothing);
      expect(find.text('Construiește-ți sistemul'), findsNothing);
      expect(
          find.descendant(
              of: find.byKey(const Key('battery-summary')),
              matching: find.text('27.5 °C')),
          findsOneWidget);
      expect(find.text('Energie în perioada conectată'), findsNothing);
      await capture(t, key, 'battery_only_${brightness.name}');
      await t.ensureVisible(find.text('Adaugă controler'));
      await t.pumpAndSettle();
      await t.tap(find.text('Adaugă controler'));
      await t.pumpAndSettle();
      expect(find.byType(MpptDevicePicker), findsOneWidget);
      expect(find.byType(MpptCatalogPage), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(BatteryFlowDiagram), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      b.dispose();
      m.dispose();
      await t.pump();
    });
  }
  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets(
        'System graphic and one navigation fit a small phone in ${brightness.name}',
        (t) async {
      t.view.physicalSize = const Size(720, 1440);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final b = connectedBattery();
      final m = MpptController(
          store: MemoryMpptStore(), factory: (_) async => WarmDualTransport());
      await m.initialize();
      final s = await m.add(const SavedMppt(
          'M', 'Controler solar', MpptFamily.chargerConnect,
          batteryId: 'B', batteryPort: MpptBatteryPort.auxiliary));
      await s.start();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(padding: const EdgeInsets.only(bottom: 28)),
                  child: child!),
              home: SmartManagerHome(
                  battery: b,
                  mppt: m,
                  batteryPage: (_, __) => const SizedBox()))));
      await t.pumpAndSettle();
      expect(find.byType(EnergyFlowDiagram), findsOneWidget);
      expect(
          t
              .widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram))
              .controllerTemperature,
          38.5);
      final overviewScroll =
          t.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(overviewScroll.maxScrollExtent, lessThanOrEqualTo(24),
          reason:
              'Paired overview should fit a 360 × 720 phone with Android inset.');
      expect(
          t
              .getBottomLeft(
                  find.byKey(const PageStorageKey('system-session-energy')))
              .dy,
          lessThanOrEqualTo(t.getTopLeft(find.byType(NavigationBar)).dy));
      await capture(t, key, 'unified_system_${brightness.name}');
      await t.scrollUntilVisible(find.byKey(const Key('solar-summary-M')), 150);
      await t.pumpAndSettle();
      expect(find.text('38.5 °C'), findsOneWidget);
      await capture(t, key, 'system_details_${brightness.name}');
      await t.scrollUntilVisible(
          find.text('Energie în perioada conectată'), 150);
      await t.pumpAndSettle();
      expect(t.getBottomLeft(find.text('Energie în perioada conectată')).dy,
          lessThanOrEqualTo(t.getTopLeft(find.byType(NavigationBar)).dy));
      await t.tap(find.descendant(
          of: find.byKey(const Key('solar-summary-M')),
          matching: find.text('Controler solar')));
      await t.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.text('Tensiune a doua ieșire'), findsNothing);
      await capture(t, key, 'compact_mppt_${brightness.name}');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await rootTab(t, 'Dispozitive');
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      b.dispose();
      m.dispose();
      await t.pump();
    });
  }
  for (final brightness in Brightness.values) {
    testWidgets(
        'Device details and preferences use the same compact shell in ${brightness.name}',
        (t) async {
      t.view.physicalSize = const Size(720, 1440);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final b = connectedBattery();
      final m = MpptController(store: MemoryMpptStore());
      await m.initialize();
      final appearance = AppearanceSettings();
      await appearance.setMode(
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light);
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: JbdApp(
              controller: b, mpptController: m, appearance: appearance)));
      await t.pumpAndSettle();
      await t.tap(find.text('Bateria mea'));
      await t.pumpAndSettle();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Curent încărcare'), findsOneWidget);
      expect(find.text('Cicluri'), findsNothing);
      final detailScroll =
          t.state<ScrollableState>(find.byType(Scrollable).last).position;
      expect(detailScroll.maxScrollExtent, lessThan(180));
      await capture(t, key, 'compact_battery_details_${brightness.name}');
      await t.scrollUntilVisible(find.text('Detalii tehnice'), 120,
          scrollable: find.byType(Scrollable).last);
      await t.tap(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      expect(find.text('Cicluri'), findsOneWidget);
      await rootTab(t, 'Sistem');
      await t.tap(find.text('Bateria mea'));
      await t.pumpAndSettle();
      for (final section in ['Celule', 'Configurare', 'Comenzi']) {
        final chip = find.widgetWithText(ChoiceChip, section);
        expect(t.getRect(chip).right, lessThanOrEqualTo(360));
        await t.tap(chip);
        await t.pumpAndSettle();
        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        await capture(t, key, 'compact_battery_${section}_${brightness.name}');
      }
      for (final tab in ['Dispozitive', 'Istoric', 'Setări']) {
        await rootTab(t, tab);
        await capture(t, key, 'compact_menu_${tab}_${brightness.name}');
      }
      for (final title in ['Monitorizare', 'Rapoarte și export', 'Asistență']) {
        await rootTab(t, title == 'Rapoarte și export' ? 'Istoric' : 'Setări');
        await t.tap(find.text(title));
        await t.pumpAndSettle();
        expect(find.byType(Scaffold), findsOneWidget);
        await capture(t, key, 'compact_menu_${title}_${brightness.name}');
        await rootTab(t, 'Setări');
      }
      await rootTab(t, 'Setări');
      await t.tap(find.text('Preferințe'));
      await t.pumpAndSettle();
      expect(find.text('Verifică automat actualizările'), findsNothing);
      expect(find.text('Actualizări'), findsOneWidget);
      expect(find.text('Conexiune și citiri'), findsOneWidget);
      await capture(t, key, 'compact_preferences_${brightness.name}');
      await t.tap(find.text('Actualizări'));
      await t.pumpAndSettle();
      expect(find.text('Verifică acum'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Conexiune și citiri'));
      await t.pumpAndSettle();
      expect(find.byType(DropdownButton<int>), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      b.dispose();
      m.dispose();
      appearance.dispose();
      await t.pump();
    });
  }
  for (final textScale in [1.0, 2.0]) {
    testWidgets(
        'Paired system and solar detail stay usable on a 320 pixel phone at $textScale text',
        (t) async {
      t.view.physicalSize = const Size(640, 1136);
      t.view.devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final b = connectedBattery();
      final m = MpptController(
          store: MemoryMpptStore(), factory: (_) async => WarmDualTransport());
      await m.initialize();
      final s = await m.add(const SavedMppt(
          'M', 'Controler solar', MpptFamily.chargerConnect,
          batteryId: 'B', batteryPort: MpptBatteryPort.auxiliary));
      await s.start();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key, child: JbdApp(controller: b, mpptController: m)));
      await t.pumpAndSettle();
      if (textScale == 1) {
        expect(
            t
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position
                .maxScrollExtent,
            lessThan(150));
      }
      final solarTitle = find.descendant(
          of: find.byKey(const Key('solar-summary-M')),
          matching: find.text('Controler solar'));
      await t.scrollUntilVisible(solarTitle, 120);
      await Scrollable.ensureVisible(t.element(solarTitle), alignment: .4);
      await t.pumpAndSettle();
      await t.tap(find.descendant(
          of: find.byKey(const Key('solar-summary-M')),
          matching: find.text('Controler solar')));
      await t.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      await t.ensureVisible(find.text('Baterie și ieșiri'));
      await t.tap(find.text('Baterie și ieșiri'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Tensiune a doua ieșire'), 120,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Tensiune a doua ieșire'), findsOneWidget);
      await capture(t, key, 'compact_mppt_text_$textScale');
      expect(t.takeException(), isNull);
      await rootTab(t, 'Setări');
      expect(find.text('Preferințe'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      b.dispose();
      m.dispose();
      await t.pump();
    });
  }
  testWidgets('Unified menus fit a 320 pixel phone with enlarged text',
      (t) async {
    t.view.physicalSize = const Size(640, 1136);
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    await rootTab(t, 'Dispozitive');
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    await rootTab(t, 'Setări');
    await t.tap(find.text('Preferințe'));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<ThemeMode>), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    await t.pump();
  });
}
