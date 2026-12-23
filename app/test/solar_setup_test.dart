import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jbd_companion/appearance.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/mppt_catalog.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/solar_configuration.dart';
import 'package:jbd_companion/solar_setup_page.dart';
import 'package:jbd_companion/demo_system.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/controller.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart'
    show MemoryMpptStore, IdentifiedFakeMpptTransport;
import 'readability_ui_test.dart' show capture;

const panels = SolarArray(
    name: 'Test 200 W',
    panelWatts: 200,
    vmp: 20,
    imp: 10,
    voc: 24,
    isc: 10.5,
    series: 2,
    parallel: 3);
const specs = MpptSpecifications(
    name: 'MPPT propriu', chargeAmps: 60, maxPvVoltage: 100, maxPvWatts: 800);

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
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());
  setUp(() => SharedPreferences.setMockInitialValues(
      {'ronicGuideSeenVersion': 1, 'automaticUpdates': false}));

  test(
      'Array arithmetic respects series and parallel, unknowns and input validation',
      () {
    expect(panels.count, 6);
    expect(panels.totalWatts, 1200);
    expect(panels.totalVmp, 40);
    expect(panels.totalImp, 30);
    expect(panels.totalVoc, 48);
    expect(panels.totalIsc, 31.5);
    expect(panels.notices(specs), hasLength(1));
    expect(
        panels.notices(const MpptSpecifications(
            name: 'Small', chargeAmps: 10, maxPvVoltage: 45)),
        hasLength(1));
    expect(const SolarArray(name: 'Unknown', panelWatts: 100).totalVoc, isNull);
    for (final value in [
      const SolarArray(name: 'Invalid', panelWatts: double.nan),
      const SolarArray(name: 'Invalid', panelWatts: 100, series: 0),
      const SolarArray(name: 'Invalid', panelWatts: 100, vmp: 30, voc: 20),
      const SolarArray(name: 'Invalid', panelWatts: 100, imp: 8, isc: 7),
    ]) {
      expect(value.validate, throwsFormatException);
    }
  });

  test(
      'Catalog covers 18 distinct controllers including legacy offline profiles with explicit connectivity and voltage-specific ratings',
      () {
    expect(mpptCatalog, hasLength(18));
    expect(mpptCatalog.map((e) => e.id).toSet(), hasLength(18));
    expect(bluetoothMpptCatalog, hasLength(12));
    expect(
        bluetoothMpptCatalog.any((e) => e.bluetooth == CatalogBluetooth.none),
        isFalse);
    expect(
        bluetoothMpptCatalog
            .firstWhere((e) => e.id == 'bs126030')
            .specifications(12)
            .dcDcAmps,
        60);
    expect(bluetoothMpptCatalog.firstWhere((e) => e.id == 'm2430').kind,
        ControllerKind.hybrid);
    expect(
        bluetoothMpptCatalog.any((e) =>
            e.name.toLowerCase().contains('srne') ||
            e.source.toLowerCase().contains('srne')),
        isFalse);
    for (final id in ['b2b121230', 'b2b1260']) {
      final entry = bluetoothMpptCatalog.firstWhere((e) => e.id == id);
      expect(entry.kind, ControllerKind.dcDc);
      expect(entry.specifications(12).maxPvVoltage, isNull);
      expect(entry.specifications(12).maxPvWatts, isNull);
      expect(entry.bluetooth, CatalogBluetooth.optional);
    }
    for (final e in mpptCatalog) {
      expect(e.source, startsWith('https://www.ronicenergy.com/cumpara/'));
      for (final v in e.voltages) {
        e.specifications(v).validate();
      }
    }
    final win = mpptCatalog.firstWhere((e) => e.id == 'win40100');
    expect(win.specifications(12).maxPvWatts, 520);
    expect(win.specifications(24).maxPvWatts, 1040);
    expect(win.model!.hasLoadOutput, isFalse);
    expect(mpptCatalog.firstWhere((e) => e.id == 'rs60').bluetooth,
        CatalogBluetooth.none);
    expect(mpptCatalog.firstWhere((e) => e.id == '5025').bluetooth,
        CatalogBluetooth.optional);
  });

  test(
      'Equipment survives copy, JSON and restart; manual equipment cannot open a radio',
      () async {
    var radioCalls = 0;
    final c = MpptController(
        store: MemoryMpptStore(),
        automaticPolling: false,
        factory: (_) async {
          radioCalls++;
          throw StateError('Must never connect');
        });
    await c.initialize();
    final s = await c.add(const SavedMppt(
        'manual-1', 'Controler', MpptFamily.solarLife,
        manual: true,
        specifications: specs,
        panels: panels,
        catalogId: 'custom'));
    final clone = SavedMppt.fromJson(
        jsonDecode(jsonEncode(s.device.copy(name: 'Solar').toJson())));
    expect(clone.panels!.totalWatts, 1200);
    expect(clone.specifications!.systemVoltage, 12);
    expect(clone.manual, isTrue);
    await expectLater(s.start(), throwsStateError);
    await s.tick(force: true);
    expect(radioCalls, 0);
    final c2 =
        MpptController(store: MemoryMpptStore(), automaticPolling: false);
    await c2.initialize();
    expect(c2.sessions.single.device.panels!.count, 6);
    expect(c2.sessions.single.sample, isNull);
    expect(
        SavedMppt.fromJson({'id': 'old', 'name': 'Old', 'family': 'solarLife'})
            .panels,
        isNull);
    c.dispose();
    c2.dispose();
  });

  testWidgets('Catalog search selects a model and updates the rating for 24 V',
      (t) async {
    MpptSetup? chosen;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      chosen = await Navigator.push<MpptSetup>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const MpptCatalogPage()));
                    },
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('catalog-search')), 'WIN40100');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('catalog-win2075')), findsNothing);
    await t.tap(find.byKey(const ValueKey('catalog-win40100')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(DropdownButtonFormField<double>));
    await t.tap(find.byType(DropdownButtonFormField<double>));
    await t.pumpAndSettle();
    await t.tap(find.text('24 V').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    expect(chosen!.catalogId, 'win40100');
    expect(chosen!.specifications.maxPvWatts, 1040);
    expect(chosen!.manual, isFalse);
  });

  test('A catalog family mismatch cannot become live telemetry', () async {
    final link = IdentifiedFakeMpptTransport(MpptFamily.chargerConnect);
    final store = MemoryMpptStore();
    final controller = MpptController(
        store: store, automaticPolling: false, factory: (_) async => link);
    await controller.initialize();
    final s = await controller.add(const SavedMppt(
        'wrong', 'Controler', MpptFamily.solarLife,
        autoDetect: true, model: MpptModel.win40100K));
    await s.start();
    expect(s.sample, isNull);
    expect(s.fresh, isFalse);
    expect(s.error, contains('modelului ales'));
    expect(link.closed, isTrue);
    expect(store.rows, isEmpty);
    controller.dispose();
  });

  testWidgets(
      'Demo catalog saves only isolated equipment and never opens Bluetooth scanning',
      (t) async {
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    await t.pumpWidget(JbdApp(
        controller: demo.battery,
        mpptController: demo.solar,
        demonstration: demo));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('demo-scenarios')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('demo-catalog')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('demo-catalog')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('catalog-win2075')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('save-mppt-profile')), 150,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    expect(demo.solar.sessions, hasLength(2));
    expect(demo.solar.sessions.last.device.catalogId, 'win2075');
    expect(demo.solar.sessions.last.device.manual, isTrue);
    expect(demo.solar.sessions.last.sample, isNull);
    expect(find.text('Caută prin Bluetooth'), findsNothing);
    expect(
        (await SharedPreferences.getInstance())
            .getStringList('ronicMpptDevices'),
        isNull);
    await t.pumpWidget(const SizedBox());
    demo.dispose();
  });

  testWidgets('Custom connected controller accepts Romanian decimal input',
      (t) async {
    MpptSetup? chosen;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      chosen = await Navigator.push<MpptSetup>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const MpptProfilePage()));
                    },
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    final inputs = find.byType(TextFormField);
    await t.enterText(inputs.at(0), 'Controler personal');
    await t.enterText(inputs.at(1), '40');
    await t.enterText(inputs.at(2), '95,5');
    await t.enterText(inputs.at(3), '520');
    await t.ensureVisible(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    expect(chosen!.manual, isFalse);
    expect(chosen!.specifications.maxPvVoltage, 95.5);
    expect(chosen!.catalogId, isNull);
  });

  testWidgets('Panel form computes totals and saves electrical fields',
      (t) async {
    SolarArray? chosen;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      chosen = await Navigator.push<SolarArray>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SolarArrayPage(
                                  initial: panels, specifications: specs)));
                    },
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.text(panels.summary), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('save-panels')), 150,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-panels')));
    await t.pumpAndSettle();
    expect(chosen!.totalVoc, 48);
    expect(chosen!.totalImp, 30);
  });

  testWidgets(
      'Typing panel power digit by digit keeps focus when the preview appears',
      (t) async {
    await t.pumpWidget(const MaterialApp(home: SolarArrayPage()));
    await t.pumpAndSettle();
    await t.showKeyboard(find.byType(TextFormField).at(1));
    final focus =
        t.widget<EditableText>(find.byType(EditableText).at(1)).focusNode;
    for (final text in ['2', '20', '200']) {
      t.testTextInput.enterText(text);
      await t.pump();
      expect(t.widget<EditableText>(find.byType(EditableText).at(1)).focusNode,
          same(focus));
      expect(focus.hasFocus, isTrue);
      expect(t.testTextInput.isRegistered, isTrue);
    }
    expect(
        t
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        '200');
  });

  testWidgets(
      'Real layout and demo share the tappable panel entry; demo is a coherent 12 V system',
      (t) async {
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    final b = demo.battery.sample!;
    expect(b.voltage, inInclusiveRange(12, 14.6));
    expect(b.cellCount, 4);
    expect(b.cells, hasLength(4));
    expect(b.cells.reduce((a, b) => a + b), closeTo(b.voltage, .01));
    expect(demo.battery.parameterValues[31], 4);
    expect(demo.battery.parameterValues[16], 1460);
    expect(
        demo.battery.history.every((s) => s.voltage > 12 && s.voltage < 14.6),
        isTrue);
    await t.pumpWidget(JbdApp(
        controller: demo.battery,
        mpptController: demo.solar,
        demonstration: demo));
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    await t.tap(find.byKey(const Key('flow-panel-target')));
    await t.pumpAndSettle();
    expect(find.text('Panouri și controler'), findsOneWidget);
    expect(find.text('2 panouri · 800 Wp · 2S × 1P'), findsOneWidget);
    await t.tap(find.byKey(const Key('configure-panels')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).at(0), 'Demo editat');
    await t.scrollUntilVisible(find.byKey(const Key('save-panels')), 150,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-panels')));
    await t.pumpAndSettle();
    expect(demo.solar.sessions.single.device.panels!.name, 'Demo editat');
    await t.pumpWidget(const SizedBox());
    demo.dispose();
    expect(
        (await SharedPreferences.getInstance())
            .getStringList('ronicMpptDevices'),
        isNull);
  });

  testWidgets(
      'Only Bluetooth models are offered after connecting and cancellation keeps the live session',
      (t) async {
    final b = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true;
    final m = MpptController(
        store: MemoryMpptStore(),
        automaticPolling: false,
        factory: (_) async =>
            IdentifiedFakeMpptTransport(MpptFamily.solarLife));
    await m.initialize();
    final session = await m.add(const SavedMppt(
        'connected', 'Controler', MpptFamily.solarLife,
        autoDetect: true));
    await session.start();
    expect(session.fresh, isTrue);
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, 'Dispozitive'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('add-controller')));
    await t.pumpAndSettle();
    expect(find.byType(MpptDevicePicker), findsOneWidget);
    expect(find.byType(MpptCatalogPage), findsNothing);
    Navigator.of(t.element(find.byType(MpptDevicePicker))).pop(session);
    await t.pumpAndSettle();
    expect(find.byType(MpptCatalogPage), findsOneWidget);
    await t.enterText(find.byKey(const Key('catalog-search')), 'RS48');
    await t.pumpAndSettle();
    expect(find.text('RONIC RS48L60'), findsNothing);
    expect(find.textContaining('Modelul nu este în listă'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(session.fresh, isTrue);
    expect(session.device.specifications, isNull);
    expect(m.sessions, hasLength(1));
    await t.tap(find.byTooltip('Opțiuni controler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Alege / schimbă modelul'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('catalog-search')), 'WIN40100');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('catalog-win40100')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    expect(session.device.model, MpptModel.win40100K);
    expect(session.device.loadOutputAbsent, isTrue);
    expect(session.fresh, isTrue);
    const custom = MpptSetup(MpptSpecifications(
        name: 'Încărcător propriu', chargeAmps: 30, kind: ControllerKind.dcDc));
    await assignConnectedMpptModel(m, session, custom);
    expect(session.device.catalogId, isNull);
    expect(session.device.model, isNull);
    expect(session.device.specifications!.kind, ControllerKind.dcDc);
    expect(session.device.specifications!.maxPvVoltage, isNull);
    final reloaded =
        MpptController(store: MemoryMpptStore(), automaticPolling: false);
    await reloaded.initialize();
    expect(reloaded.sessions.single.kind, ControllerKind.dcDc);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
    reloaded.dispose();
  });

  test(
      'Post-connection model assignment rejects foreign family and unconfirmed sessions',
      () async {
    final m = MpptController(
        isolated: true, store: MemoryMpptStore(), automaticPolling: false);
    await m.initialize();
    final session = await m.add(const SavedMppt(
        'M', 'Controler', MpptFamily.solarLife,
        autoDetect: true));
    final win = mpptCatalog.firstWhere((e) => e.id == 'win2075');
    await expectLater(
        assignConnectedMpptModel(
            m, session, MpptSetup(win.specifications(12), model: win.model)),
        throwsStateError);
    await m.update(session, session.device.copy(autoDetect: false));
    final foreign = mpptCatalog.firstWhere((e) => e.id == 'ms2420');
    await expectLater(
        assignConnectedMpptModel(m, session,
            MpptSetup(foreign.specifications(12), model: foreign.model)),
        throwsFormatException);
    expect(session.device.specifications, isNull);
    m.dispose();
  });

  testWidgets('Custom DC-DC needs no invented solar voltage or panel rating',
      (t) async {
    MpptSetup? chosen;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      chosen = await Navigator.push<MpptSetup>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const MpptProfilePage()));
                    },
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('controller-kind')));
    await t.pumpAndSettle();
    await t.tap(find.text('DC-DC').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).at(0), 'DC-DC 30 A');
    await t.enterText(find.byType(TextFormField).at(1), '30');
    await t.ensureVisible(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-mppt-profile')));
    await t.pumpAndSettle();
    expect(chosen!.specifications.kind, ControllerKind.dcDc);
    expect(chosen!.specifications.maxPvVoltage, isNull);
    expect(chosen!.specifications.maxPvWatts, isNull);
    expect(MpptSpecifications.fromJson(chosen!.specifications.toJson()).kind,
        ControllerKind.dcDc);
  });

  testWidgets(
      'Catalog and panel forms fit small phones in both themes at 200 percent',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      t.binding.setSurfaceSize(null);
      t.platformDispatcher.clearTextScaleFactorTestValue();
    });
    for (final brightness in Brightness.values) {
      for (final page in [
        const MpptCatalogPage(),
        const SolarArrayPage(initial: panels, specifications: specs),
        const MpptProfilePage()
      ]) {
        await t.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
                data: const MediaQueryData(
                    size: Size(320, 568),
                    textScaler: TextScaler.linear(2),
                    padding: EdgeInsets.only(bottom: 28)),
                child: page)));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('Preview 12 V panels and configuration ${mode.name}',
        (t) async {
      await t.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final demo = SystemDemo();
      await demo.initialize(animate: false);
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: JbdApp(
              controller: demo.battery,
              mpptController: demo.solar,
              demonstration: demo,
              appearance: AppearanceSettings(persistent: false)..mode = mode)));
      await t.pumpAndSettle();
      await capture(t, key, 'system_12v_${mode.name}');
      await t.tap(find.byKey(const Key('flow-panel-target')));
      await t.pumpAndSettle();
      await capture(t, key, 'panels_${mode.name}');
      await t.pumpWidget(const SizedBox());
      demo.dispose();
    });
  }
}
