import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/demo_system.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/remote_monitor.dart';
import 'package:jbd_companion/system_summary.dart';
import 'package:jbd_companion/solar_configuration.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final nativeCalls = <String>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'batteries': '[{"id":"REAL","name":"Bateria reală"}]',
      'last': 'REAL',
      'ronicMpptDevices': ['real-source'],
      'fleet_devices': ['REAL'],
      'ronicTheme': 'light',
    });
    FlutterSecureStorage.setMockInitialValues(
        {'ronic_remote_v1': 'real-settings'});
    nativeCalls.clear();
    for (final name in ['flutter_blue_plus/methods', 'ro.localbms/monitor']) {
      binding.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async {
        nativeCalls.add('$name/${call.method}');
        throw StateError('The isolated demo must not use a platform device');
      });
    }
  });
  tearDown(() {
    for (final name in ['flutter_blue_plus/methods', 'ro.localbms/monitor']) {
      binding.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), null);
    }
  });

  test('Demo has correlated live data and a full day of battery/solar history',
      () async {
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    expect(demo.battery.demo, isTrue);
    expect(demo.battery.fresh, isTrue);
    expect(demo.solar.sessions.single.fresh, isTrue);
    expect(demo.battery.history.length, greaterThanOrEqualTo(289));
    final solarHistory = await demo.solarStore.history(SystemDemo.solarId);
    expect(solarHistory.length, greaterThanOrEqualTo(289));
    expect(solarHistory.any((s) => s.pvPower == 0), isTrue);
    expect(solarHistory.any((s) => s.pvPower! > 700), isTrue);
    expect(demo.energy.solarWh, greaterThan(5000));
    expect(demo.energy.batteryInWh, greaterThan(1000));
    expect(demo.snapshot!.simulated, isTrue);
    expect(demo.snapshot!.batteryW, greaterThan(300));
    // The real aggregator still refuses all demo batteries.
    expect(
        SystemSnapshot.combine(
            battery: demo.battery.sample,
            batteryFresh: true,
            demo: true,
            sources: [
              SystemSolarSource(
                  'demo-solar',
                  demo.solar.sessions.single.sample!,
                  true,
                  demo.solar.sessions.single.device.batteryPort)
            ]),
        isNull);
    await demo.choose(scenario: DemoScenario.extraInput);
    expect(demo.snapshot!.additionalCandidate!.amps, greaterThan(20));
    final solar = demo.solar.sessions.single;
    final original = solar.device.specifications!;
    await demo.solar.update(
        solar,
        solar.device.copy(
            specifications: const MpptSpecifications(
                name: 'DC-DC demo',
                chargeAmps: 60,
                kind: ControllerKind.dcDc)));
    expect(demo.snapshot!.hasSolarInput, isFalse);
    expect(demo.snapshot!.hasDcDc, isTrue);
    await demo.solar.update(solar, solar.device.copy(specifications: original));
    await demo.choose(scenario: DemoScenario.night);
    expect(demo.snapshot!.solarW, 0);
    expect(demo.snapshot!.batteryW, lessThan(-280));
    await demo.choose(scenario: DemoScenario.alert);
    expect(demo.battery.sample!.alarms, isNotEmpty);
    expect(demo.solar.sessions.single.sample!.alarms, isNotEmpty);
    await demo.choose(layout: DemoLayout.battery);
    expect(demo.snapshot, isNull);
    expect(demo.solar.sessions.single.enabled, isFalse);
    await demo.choose(layout: DemoLayout.solar);
    expect(demo.battery.selected, isNull);
    expect(demo.battery.connected, isFalse);
    expect(demo.solar.sessions.single.fresh, isTrue);
    await demo.choose(
        layout: DemoLayout.system, scenario: DemoScenario.sunshine);
    expect(demo.snapshot, isNotNull);
    demo.dispose();
    expect(nativeCalls, isEmpty);
  });

  test('Commands, settings, monitoring and disposal never change real state',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final before = {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    await expectLater(demo.battery.connect('REAL', 'Real'), throwsStateError);
    final fleet = FleetController(demo.battery, automatic: false);
    await fleet.setMonitoring(SystemDemo.batteryId, true);
    await fleet.setBackground(true);
    final remote = DemoRemoteMonitor(fleet);
    await remote.initialize();
    await remote.save(const RemoteSettings(
        endpoint: 'https://never-contact.example', view: true));
    expect(remote.batteries.single.sample, isNotNull);
    await demo.battery.setMos(false, true);
    expect(demo.battery.sample!.chargingEnabled, isFalse);
    expect(demo.battery.sample!.current, 0);
    expect(demo.battery.mosWriteConfirmed, isTrue);
    await demo.battery.setMos(true, true);
    final session = demo.solar.sessions.single;
    await session.switchLoad(false);
    expect(session.sample!.loadEnabled, isFalse);
    expect(session.sample!.loadPower, 0);
    await session.readSettings();
    expect(session.settings!.fields, hasLength(5));
    await demo.battery.service.authenticate('000000');
    await demo.battery.saveParameters({...demo.battery.parameterValues, 27: 20},
        reason: 'Demo test');
    expect(demo.battery.parameterValues[27], 20);
    expect((await demo.batteryStore.interventions(SystemDemo.batteryId)).single,
        isNotNull);
    await demo.battery
        .preferences(pollInterval: 30, reconnect: false, keepBackground: true);
    await demo.battery.rename('Nume demo');
    remote.dispose();
    fleet.dispose();
    demo.dispose();
    expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, before);
    expect(nativeCalls, isEmpty);
  });
}
