import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/controller_scan.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mppt_controller_test.dart' show MemoryMpptStore;

ScanResult found(String id,
        {String name = '',
        List<String> services = const [],
        bool connectable = true,
        int rssi = -60,
        DateTime? at}) =>
    ScanResult(
        device: BluetoothDevice.fromId(id),
        rssi: rssi,
        timeStamp: at ?? DateTime.now(),
        advertisementData: AdvertisementData(
            advName: name,
            txPowerLevel: null,
            appearance: null,
            connectable: connectable,
            manufacturerData: {},
            serviceData: {},
            serviceUuids: services.map(Guid.new).toList()));

void main() {
  testWidgets(
      'Failed attempts leave no new controller and preserve saved devices',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('flutter_blue_plus/methods');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (call) async => call.method == 'flutterRestart' ? 0 : true);
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    var factoryCalls = 0;
    final controller = MpptController(
        automaticPolling: false,
        store: MemoryMpptStore(),
        factory: (_) async {
          factoryCalls++;
          throw StateError('Not a controller');
        });
    await controller.initialize();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MpptDevicePicker(
                controller: controller, batteryIds: const {'BAT'}))));
    await t.pumpAndSettle();
    final dynamic picker = t.state(find.byType(MpptDevicePicker));
    await picker.connect(found('BAT', name: 'BT10'));
    expect(factoryCalls, 0);
    expect(controller.sessions, isEmpty);
    await picker.connect(found('UNRELATED', name: 'Living room TV'));
    await t.pumpAndSettle();
    expect(factoryCalls, 1);
    expect(controller.sessions, isEmpty);
    expect(
        (await SharedPreferences.getInstance())
            .getStringList('ronicMpptDevices'),
        isEmpty);
    final saved = await controller
        .add(const SavedMppt('OLD', 'Al meu', MpptFamily.solarLife));
    await picker.connect(found('OLD'));
    await t.pumpAndSettle();
    expect(factoryCalls, 2);
    expect(controller.sessions.single, same(saved));
    expect(saved.device.name, 'Al meu');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    controller.dispose();
  });

  test(
      'Advertising hints distinguish candidates without treating shared profiles or lookalikes as proof',
      () {
    for (final name in [
      'BT10-1234',
      'PVCharge_A1',
      'SolarLife',
      'RONIC WIN40100-K',
      'MS2420N',
      'MPPT_12',
      'B2B1260'
    ]) {
      expect(possibleControllerAdvertisement(found('A', name: name)), isTrue,
          reason: name);
    }
    expect(possibleControllerAdvertisement(found('A', services: ['18f0'])),
        isTrue);
    expect(
        possibleControllerAdvertisement(
            found('A', services: ['000018f0-0000-1000-8000-00805f9b34fb'])),
        isTrue);
    for (final services in [
      ['ff00'],
      ['ffe0'],
      ['180f']
    ]) {
      expect(possibleControllerAdvertisement(found('A', services: services)),
          isFalse);
    }
    expect(advertisedMpptFamily('', ['000018f0-not-a-standard-uuid']), isNull);
    expect(possibleControllerAdvertisement(found('A', name: 'Living room TV')),
        isFalse);
  });

  test(
      'Only connectable non-battery devices remain, using the latest observation per address',
      () {
    final now = DateTime.now();
    final groups = ControllerScanGroups([
      found('AA:BB:CC:00:00:01', name: 'BT10', rssi: -30, at: now),
      found('AA:BB:CC:00:00:01',
          name: 'BT10', rssi: -90, at: now.add(const Duration(seconds: 1))),
      found('AA:BB:CC:00:00:02', name: 'BT10'),
      found('AA:BB:CC:00:00:03', name: 'MPPT', connectable: false),
      found('AA:BB:CC:00:00:04', name: 'Unknown', services: ['ffe0']),
      found('AA:BB:CC:00:00:05'),
    ], batteryIds: {
      'aa:bb:cc:00:00:02'
    }, knownNames: {
      'aa:bb:cc:00:00:05': 'Acoperiș'
    });
    expect(groups.possible.map((r) => r.device.remoteId.str),
        ['AA:BB:CC:00:00:01', 'AA:BB:CC:00:00:05']);
    expect(groups.possible.first.rssi, -90);
    expect(groups.other.single.device.remoteId.str, 'AA:BB:CC:00:00:04');
    final hidden = ControllerScanGroups([
      found('A', name: 'BT10', at: now),
      found('A',
          name: 'BT10',
          at: now.add(const Duration(seconds: 1)),
          connectable: false)
    ]);
    expect(hidden.possible, isEmpty);
  });

  test(
      'Codes and ordering do not change with result order or signal; colliding suffixes use full addresses',
      () {
    final one = found('AA:BB:CC:11:22:33', name: 'BT10');
    final two = found('AA:BB:CC:11:22:34', name: 'BT10');
    final before = ControllerScanGroups([two, one]);
    final after = ControllerScanGroups(
        [one, found(two.device.remoteId.str, name: 'BT10', rssi: -10)]);
    expect(before.possible.map((r) => r.device.remoteId.str),
        after.possible.map((r) => r.device.remoteId.str));
    expect(before.code(one), '11:22:33');
    expect(after.code(one), '11:22:33');
    final collision = ControllerScanGroups([one, found('DD:EE:FF:11:22:33')]);
    expect(collision.code(one), 'AA:BB:CC:11:22:33');
    expect(collision.code(collision.other.single), 'DD:EE:FF:11:22:33');
  });

  testWidgets(
      'Unrelated BLE devices stay collapsed; selection uses the real address and never numbered controller labels',
      (t) async {
    final possible = found('AA:BB:CC:11:22:33', name: 'OLYS BT10');
    final unknown = found('AA:BB:CC:11:22:34', name: 'Living room TV');
    ScanResult? selected;
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: ControllerScanResults(
                results: [possible, unknown, found('BAT', name: 'BT10')],
                batteryIds: const {'BAT'},
                searched: true,
                onConnect: (r) => selected = r))));
    await t.pumpAndSettle();
    expect(find.text('Controler posibil · 11:22:33'), findsOneWidget);
    expect(find.text('Alte dispozitive Bluetooth (1)'), findsOneWidget);
    expect(find.text('Dispozitiv Bluetooth · 11:22:34'), findsNothing);
    expect(find.textContaining('OLYS'), findsNothing);
    expect(find.textContaining('Living room TV'), findsNothing);
    expect(find.textContaining(RegExp(r'^Controler [0-9]+$')), findsNothing);
    await t.tap(find.text('Controler posibil · 11:22:33'));
    expect(selected, same(possible));
    await t.tap(find.text('Alte dispozitive Bluetooth (1)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dispozitiv Bluetooth · 11:22:34'));
    expect(selected, same(unknown));
  });

  testWidgets(
      'Controllers with ambiguous advertising remain accessible without claiming compatibility',
      (t) async {
    ScanResult? selected;
    final generic = found('AA:BB:CC:11:22:33', services: ['ffe0']);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ControllerScanResults(
                results: [generic],
                searched: true,
                onConnect: (r) => selected = r))));
    await t.pumpAndSettle();
    expect(find.textContaining('Nu am recunoscut încă un controler.'),
        findsOneWidget);
    expect(find.text('Controlere posibile'), findsNothing);
    await t.tap(find.text('Alte dispozitive Bluetooth (1)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dispozitiv Bluetooth · 11:22:33'));
    expect(selected, same(generic));
  });

  testWidgets(
      'Scan results scroll at 200 percent in both themes and ignore taps during connection',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var calls = 0;
    for (final brightness in Brightness.values) {
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                  body: ControllerScanResults(results: [
                found('AA:BB:CC:11:22:33', name: 'BT10'),
                found('AA:BB:CC:11:22:34')
              ], busy: true, searched: true, onConnect: (_) => calls++)))));
      await t.pumpAndSettle();
      await t.tap(find.text('Controler posibil · 11:22:33'));
      expect(calls, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
