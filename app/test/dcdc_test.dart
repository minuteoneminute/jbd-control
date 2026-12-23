import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_catalog.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_protocol.dart';
import 'package:jbd_companion/mppt_store.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/solar_configuration.dart';
import 'package:jbd_companion/solar_setup_page.dart';
import 'package:jbd_companion/system_summary.dart';
import 'package:jbd_companion/protocol.dart';
import 'mppt_controller_test.dart'
    show MemoryMpptStore, IdentifiedFakeMpptTransport;
import 'mppt_protocol_test.dart' show fixture;
import 'smart_manager_test.dart' show connectedBattery;

class DcdcTransport extends IdentifiedFakeMpptTransport {
  DcdcTransport() : super(MpptFamily.chargerConnect);
  @override
  Map<String, Object?> get diagnostic =>
      {'family': family.name, 'deviceType': 5};
  @override
  Future<MpptSample> read() async =>
      MpptProtocol.decode(family, fixture('olys_synthetic_dcdc'),
          olysDeviceType: 5);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'ronicGuideSeenVersion': 1, 'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  test(
      'DC-DC channels retain output and starter voltage, never PV, LOAD or auxiliary output',
      () {
    for (final type in [5, 17]) {
      final sample = MpptProtocol.decode(
          MpptFamily.chargerConnect, fixture('olys_synthetic_dcdc'),
          olysDeviceType: type);
      expect(sample.chargeCurrent, 30);
      expect(sample.batteryVoltage, 13.5);
      expect(sample.outputPower, 405);
      expect(sample.batteryChargeTotalWh, 2000);
      expect(sample.raw['starterVoltage'], 14.2);
      expect(sample.pvPower, isNull);
      expect(sample.pvVoltage, isNull);
      expect(sample.solarTotalWh, isNull);
      expect(sample.hasLoadTelemetry, isFalse);
      expect(sample.hasAuxiliaryOutput, isFalse);
      expect(sample.alarms, isEmpty);
      final restored = MpptSample.fromJson(sample.toJson());
      expect(restored.raw['starterVoltage'], 14.2);
      expect(restored.pvPower, isNull);
      final csv = mpptHistoryCsv([sample])
          .split('\n')
          .map((line) => line.split(','))
          .toList();
      expect(csv[1][csv[0].indexOf('pv_W')], '');
      expect(double.parse(csv[1][csv[0].indexOf('starter_battery_V')]), 14.2);
    }
    final damaged = fixture('olys_synthetic_dcdc')..[2] ^= 1;
    expect(
        () => MpptProtocol.decode(MpptFamily.chargerConnect, damaged,
            olysDeviceType: 5),
        throwsFormatException);
    for (final type in [4, 6, 255]) {
      expect(
          () => MpptProtocol.decode(
              MpptFamily.chargerConnect, fixture('olys_synthetic_dcdc'),
              olysDeviceType: type),
          throwsFormatException);
    }
  });

  test(
      'A validated DC-DC can be identified, assigned a model and included once in battery balance',
      () async {
    final m = MpptController(
        automaticPolling: false,
        store: MemoryMpptStore(),
        factory: (_) async => DcdcTransport());
    await m.initialize();
    final session = await m.add(const SavedMppt(
        'DC', 'Controler', MpptFamily.solarLife,
        autoDetect: true));
    await session.start();
    expect(session.fresh, isTrue);
    expect(session.kind, ControllerKind.dcDc);
    expect(session.device.family, MpptFamily.chargerConnect);
    expect(session.canSwitchLoad, isFalse);
    expect(session.canReadSettings, isFalse);
    final model = bluetoothMpptCatalog.firstWhere((e) => e.id == 'b2b121230');
    await assignConnectedMpptModel(
        m,
        session,
        MpptSetup(model.specifications(12),
            catalogId: model.id, model: model.model));
    expect(session.device.loadOutputAbsent, isTrue);
    final saved = SavedMppt.fromJson(session.device.toJson());
    expect(saved.model, MpptModel.b2b121230);
    expect(saved.specifications!.kind, ControllerKind.dcDc);
    final battery = connectedBattery();
    final at = session.sample!.time;
    final reading = BatterySample.fromJson({
      ...battery.sample!.toJson(),
      'time': at.toIso8601String(),
      'voltage': 13.5,
      'current': 35
    });
    final combined = SystemSnapshot.combine(
        battery: reading,
        batteryFresh: true,
        demo: false,
        sources: [
          SystemSolarSource('DC', session.sample!, true, null,
              kind: session.kind)
        ])!;
    expect(combined.hasSolarInput, isFalse);
    expect(combined.hasDcDc, isTrue);
    expect(combined.solarA, 30);
    expect(combined.additionalCandidate!.amps, 5);
    expect(combined.additionalCandidate!.watts, 67.5);
    battery.dispose();
    m.dispose();
  });

  testWidgets(
      'A battery with only DC-DC uses the shared diagram without a solar branch or panel settings',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final b = connectedBattery();
    b.sample = BatterySample.fromJson({...b.sample!.toJson(), 'voltage': 13.5});
    final m = MpptController(
        isolated: true,
        automaticPolling: false,
        store: MemoryMpptStore(),
        factory: (device) async => device.id == 'DC'
            ? DcdcTransport()
            : IdentifiedFakeMpptTransport(MpptFamily.solarLife));
    await m.initialize();
    final session = await m.add(const SavedMppt(
        'DC', 'Încărcător', MpptFamily.chargerConnect,
        batteryId: 'B', autoDetect: true));
    await session.start();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    expect(
        t
            .widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram))
            .snapshot
            .hasSolarInput,
        isFalse);
    expect(find.byKey(const Key('flow-panel-target')), findsNothing);
    await t.tap(find.byKey(const Key('flow-solar-target')));
    await t.pumpAndSettle();
    expect(find.text('DC-DC'), findsOneWidget);
    expect(find.text('Panouri solare'), findsNothing);
    expect(find.text('Configurează panourile'), findsNothing);
    await t.tap(find.text('Baterie și ieșiri'));
    await t.pumpAndSettle();
    expect(find.text('Baterie de pornire'), findsOneWidget);
    expect(find.text('14.20 V'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final solar = await m.add(const SavedMppt(
        'SOL', 'Solar', MpptFamily.solarLife,
        batteryId: 'B', autoDetect: true));
    await solar.start();
    await t.pumpAndSettle();
    final diagram = t.widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram));
    expect(diagram.snapshot.sourceCount, 2);
    expect(diagram.panelWatts,
        28); // DC-DC's absent PV channel must not erase measured solar input.
    expect(find.byKey(const Key('flow-panel-target')), findsOneWidget);

    await t.pumpWidget(MaterialApp(
        home: MpptHistoryPage(device: session.device, store: m.store)));
    await t.pumpAndSettle();
    expect(find.text('Putere livrată bateriei'), findsOneWidget);
    expect(find.text('Putere solară'), findsNothing);
    expect(find.textContaining('405.0 W'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
}
