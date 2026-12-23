import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/appearance.dart';
import 'package:jbd_companion/demo_system.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/history_chart.dart';
import 'package:jbd_companion/solar_setup_page.dart';
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'smart_manager_test.dart' show connectedBattery, rootTab;
import 'readability_ui_test.dart' show capture;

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
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  testWidgets(
      'Android back unwinds nested demo forms and device pages before exiting',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    await rootTab(t, 'Setări');
    await t.tap(find.byKey(const Key('explore-demo-settings')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('flow-panel-target')));
    await t.pumpAndSettle();
    expect(find.byType(SolarEquipmentPage), findsOneWidget);
    await t.tap(find.byKey(const Key('configure-panels')));
    await t.pumpAndSettle();
    expect(find.byType(SolarArrayPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(SolarArrayPage), findsNothing);
    expect(find.byType(SolarEquipmentPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(SolarEquipmentPage), findsNothing);
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    await t.tap(find.byKey(const Key('flow-battery-target')));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    expect(find.byKey(const Key('exit-demo')), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('exit-demo')), findsNothing);
    expect(b.selected!.id, 'B');
    expect(b.sample!.soc, 99);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'A complete demo opens from settings and exits back to the real battery',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    await rootTab(t, 'Setări');
    await t.tap(find.byKey(const Key('explore-demo-settings')));
    await t.pumpAndSettle();
    // Demo transport also exercises the asynchronous identity/parameter read.
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    expect(find.byKey(const Key('demo-scenarios')), findsOneWidget);
    await t.tap(find.byKey(const Key('demo-scenarios')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'Noapte'));
    await t.pumpAndSettle();
    await t.tap(find.text('Explorează').last);
    await t.pumpAndSettle();
    expect(
        t
            .widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram))
            .snapshot
            .solarW,
        0);
    await t.tap(find.byKey(const Key('exit-demo')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('demo-scenarios')), findsNothing);
    expect(b.selected!.id, 'B');
    expect(b.sample!.soc, 99);
    expect(b.connected, isTrue);
    await rootTab(t, 'Sistem');
    expect(find.byType(BatteryFlowDiagram), findsOneWidget);
    await rootTab(t, 'Setări');
    await t.tap(find.byKey(const Key('explore-demo-settings')));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('demo-scenarios')), findsNothing);
    expect(b.selected!.id, 'B');
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'Demo scenarios and independent devices work at 200 percent text on a small phone',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      t.binding.setSurfaceSize(null);
      binding.platformDispatcher.clearTextScaleFactorTestValue();
    });
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    final appearance = AppearanceSettings(persistent: false);
    await t.pumpWidget(JbdApp(
        controller: demo.battery,
        mpptController: demo.solar,
        appearance: appearance,
        demonstration: demo,
        onExitDemo: () {}));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('demo-scenarios')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'Doar baterie'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'Doar baterie'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(BatteryFlowDiagram), findsOneWidget);
    expect(find.byType(EnergyFlowDiagram), findsNothing);
    expect(
        find.byKey(const ValueKey('solar-summary-demo-solar')), findsNothing);
    expect(demo.changing, isFalse);
    await t.tap(find.byKey(const Key('demo-scenarios')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'Doar solar'));
    await t.pumpAndSettle();
    expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Doar solar'))
            .onSelected,
        isNotNull);
    await t.tap(find.widgetWithText(ChoiceChip, 'Doar solar'));
    await t.pumpAndSettle();
    expect(demo.layout, DemoLayout.solar);
    expect(demo.changing, isFalse);
    expect(demo.battery.sample, isNull);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(BatteryFlowDiagram), findsNothing);
    expect(
        find.byKey(const ValueKey('solar-summary-demo-solar')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    demo.dispose();
    appearance.dispose();
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('Demo shows charts and all battery sections in ${mode.name}',
        (t) async {
      await t.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final demo = SystemDemo();
      await demo.initialize(animate: false);
      final appearance = AppearanceSettings(persistent: false)..mode = mode;
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: JbdApp(
              controller: demo.battery,
              mpptController: demo.solar,
              appearance: appearance,
              demonstration: demo,
              onExitDemo: () {})));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(EnergyFlowDiagram), findsOneWidget);
      await capture(t, key, 'demo_system_${mode.name}');
      await t.tap(find.byKey(const Key('flow-battery-target')));
      await t.pumpAndSettle();
      for (final label in ['Celule', 'Configurare', 'Comenzi', 'Informații']) {
        await t.tap(find.widgetWithText(ChoiceChip, label));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await capture(
            t,
            key,
            'demo_${label == 'Celule' ? 'cells' : label == 'Comenzi' ? 'commands' : label == 'Configurare' ? 'settings' : 'battery'}_${mode.name}');
      }
      await rootTab(t, 'Istoric');
      await t.tap(find.text('Baterie'));
      await t.pumpAndSettle();
      expect(find.byType(InteractiveHistoryChart), findsOneWidget);
      expect(demo.battery.history, isNotEmpty);
      await capture(t, key, 'demo_history_${mode.name}');
      await rootTab(t, 'Sistem');
      await t.tap(find.byKey(const Key('flow-solar-target')));
      await t.pumpAndSettle();
      await capture(t, key, 'demo_solar_${mode.name}');
      expect(find.text('38.5 °C'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      demo.dispose();
      appearance.dispose();
    });
  }
}
