import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:jbd_companion/bestway_protocol.dart';
import 'package:jbd_companion/bestway_bluetooth.dart';
import 'package:jbd_companion/bestway_name_page.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/transport.dart';
import 'bestway_protocol_test.dart'
    show bestwayFixture, bwHex, bwTelemetry, bwEncode;
import 'bms_monitoring_connection_test.dart' show BatteryGattSimulator;
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;

/// Production Flutter BLE path, with captured replies instead of radio access.
class BestwayGattFixture {
  late final BatteryGattSimulator radio;
  int mos = 0xc0;
  String name = 'PS-minute200';
  bool rejectControl = false,
      lostAfterControl = false,
      controlled = false,
      rejectName = false;
  String? wrongModel;
  BestwayGattFixture({String id = BestwayProtocol.mac, bool module = true}) {
    radio = BatteryGattSimulator(
        remoteId: id, functionCharacteristic: module, response: reply);
  }
  List<int>? reply(String characteristic, List<int> request) {
    if (characteristic == 'ffe2') {
      if (bwEncode(request) == 'e662') return [0x62, ...ascii.encode(name)];
      if (request.length > 2 && request[0] == 0xe6 && request[1] == 0x61) {
        if (!rejectName) name = ascii.decode(request.sublist(2));
        return null;
      }
      if (bwEncode(request) == 'e90101') return null;
      throw StateError('Unexpected module request ${bwEncode(request)}');
    }
    switch (request[4]) {
      case 0x20:
        return [
          255,
          255,
          255,
          ...(wrongModel == null
              ? bwHex(bestwayFixture['identity'])
              : BestwayProtocol.frame(
                  0x20, ascii.encode('$wrongModel H:v20 F:v22')))
        ];
      case 0x12:
        if (controlled && lostAfterControl) return null;
        return [255, 255, 255, ...bwTelemetry(mos: mos)];
      case 0x41:
        controlled = true;
        if (!rejectControl) {
          mos = request[6] == 0 ? mos | request[5] : mos & ~request[5];
        }
        return null;
      default:
        throw StateError('Unexpected BMS request ${bwEncode(request)}');
    }
  }

  List<List<int>> get controls => radio.writes
      .where((b) => b.length > 4 && b[0] == 0x7f && b[4] == 0x41)
      .toList();
  List<List<int>> get names => radio.writes
      .where((b) => b.length > 2 && b[0] == 0xe6 && b[1] == 0x61)
      .toList();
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
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  test(
      'Normal discovery profile, telemetry, safe capabilities and saved reconnect',
      () async {
    final f = BestwayGattFixture();
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      expect(c.connected, true);
      expect(c.model, BestwayProtocol.model);
      expect(c.sample!.sourceProtocol, 'bestway');
      expect(c.sample!.capacity, 141.7);
      expect(c.sample!.firmware, '2.2');
      expect(c.bestwayHardware, '2.0');
      expect(c.canSwitchMos, true);
      expect(c.canRenameBluetooth, true);
      expect(c.canControl, false);
      expect(c.heatingState, isNull);
      expect(f.controls, isEmpty);
      expect(f.names, isEmpty);
      expect(f.radio.writes.map(bwEncode),
          everyElement(isIn(['7f1002062049', '7f1002061257', 'e662'])));
      expect(
          c.selected!.connectionOptions!.protocol, ConnectionProtocol.bestway);
      await expectLater(c.readParameters(), throwsUnsupportedError);
      await c.loadHistory();
      expect(c.history.last.sourceProtocol, 'bestway');
      final report = jsonDecode(await c.report());
      expect(report['identity']['hardwareRevision'], '2.0');
      expect(report['identity']['firmwareReported'], '2.2');
      expect(report['bestway']['configuredCapacityAh'], 141.7);
      expect(report['bestway']['ownerDeclaredCapacityAh'], 200);
      expect(report['bestway']['measuredRealCapacityAh'], isNull);
      await c.disconnect();
      await c.reconnectLastBattery();
      expect(c.connected, true);
      expect(c.canSwitchMos, true);
      expect(f.controls, isEmpty);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'All four independent MOS operations use FFE1 and require unchanged-other readback',
      () async {
    final f = BestwayGattFixture();
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      for (final state in [
        (false, true),
        (true, true),
        (true, false),
        (true, true)
      ]) {
        await c.setMos(state.$1, state.$2);
        expect(c.sample!.chargingEnabled, state.$1);
        expect(c.sample!.dischargingEnabled, state.$2);
        expect(c.lastMosOperation!['stateConfirmed'], true);
        expect(c.lastMosOperation!['otherMosUnchanged'], true);
      }
      expect(f.controls.map(bwEncode), [
        '7f100208414040a6',
        '7f100208414000e6',
        '7f10020841808026',
        '7f100208418000a6'
      ]);
      for (var i = 0; i < f.radio.writes.length; i++) {
        if (f.radio.writes[i].length > 4 && f.radio.writes[i][4] == 0x41) {
          expect(f.radio.writeChannels[i], 'ffe1');
        }
      }
      final report = jsonDecode(await c.report());
      expect(report['capabilities']['mosWrite'], 'confirmedByReadback');
      expect(report['capabilities']['parametersV12Write'], 'unsupported');
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test('Unexpected MOS readback is shown as actual state and never as success',
      () async {
    final f = BestwayGattFixture()..rejectControl = true;
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      await expectLater(c.setMos(false, true), throwsStateError);
      expect(c.sample!.chargingEnabled, true);
      expect(c.mosWriteConfirmed, false);
      expect(c.lastMosOperation!['stateConfirmed'], false);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'Missing MOS readback disables further commands until a fresh telemetry read',
      () async {
    final f = BestwayGattFixture()..lostAfterControl = true;
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      await expectLater(c.setMos(false, true), throwsA(isA<Exception>()));
      expect(c.mosWriteConfirmed, false);
      expect(c.canSwitchMos, false);
      expect(f.controls.length, 1);
      f.lostAfterControl = false;
      await c.poll();
      expect(c.canSwitchMos, true);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'FFE0/FFE1 and even a matching model on another MAC never grant write access',
      () async {
    final f = BestwayGattFixture(id: 'AA:BB:CC:DD:EE:96');
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(f.radio.remoteId, 'JDY-23',
          connectionOptions:
              const BatteryConnectionOptions(ConnectionProtocol.bestway));
      expect(c.connected, true);
      expect(c.canSwitchMos, false);
      expect(c.canRenameBluetooth, false);
      await expectLater(c.setMos(false, true), throwsStateError);
      expect(f.controls, isEmpty);
      expect(f.names, isEmpty);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'Read-only diagnosis cannot send MOS or rename even on the verified unit',
      () async {
    final f = BestwayGattFixture();
    f.radio.install();
    final t = BleTransport(BluetoothDevice.fromId(BestwayProtocol.mac), (_) {},
        readOnly: true,
        connectionOptions:
            const BatteryConnectionOptions(ConnectionProtocol.bestway));
    try {
      await t.open();
      expect(t.readCandidates.first.protocol, ConnectionProtocol.bestway);
      await t.readTelemetry();
      expect(t.bestway!.verified, true);
      expect(t.bestway!.canControl, false);
      await expectLater(
          t.bestway!
              .exchange(BestwayProtocol.mos(charging: true, enabled: false)),
          throwsUnsupportedError);
      await expectLater(
          t.bestway!.setMos(charging: true, enabled: false), throwsStateError);
      await expectLater(t.bestway!.storeName('Test200'), throwsStateError);
      expect(f.controls, isEmpty);
      expect(f.names, isEmpty);
    } finally {
      await t.close();
      f.radio.uninstall();
    }
  });
  test('A different live model on the known MAC keeps writes disabled',
      () async {
    final f = BestwayGattFixture()..wrongModel = 'BWBM-OTHER-4S';
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'JDY-23');
      expect(c.connected, true);
      expect(c.model, 'BWBM-OTHER-4S');
      expect(c.canSwitchMos, false);
      expect(c.canRenameBluetooth, false);
      await expectLater(c.setMos(false, true), throwsStateError);
      await expectLater(c.renameBluetooth('Test200'), throwsStateError);
      expect(f.controls, isEmpty);
      expect(f.names, isEmpty);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'Production name verifier reads a new advertisement instead of the platform alias',
      () async {
    late final BatteryGattSimulator radio;
    radio = BatteryGattSimulator(
        remoteId: BestwayProtocol.mac,
        onStartScan: () {
          Future<void>.delayed(
              const Duration(milliseconds: 30),
              () => radio.event('OnScanResponse', {
                    'advertisements': [
                      {
                        'remote_id': BestwayProtocol.mac,
                        'platform_name': 'CachedOldName',
                        'adv_name': 'PS-minute201',
                        'rssi': -42,
                        'connectable': 1
                      }
                    ]
                  }));
        });
    radio.install();
    try {
      expect(
          await verifyBestwayAdvertisement(BestwayProtocol.mac, 'PS-minute201'),
          true);
    } finally {
      radio.uninstall();
    }
  });
  test('A rejected stored name never restarts the radio or starts a proof scan',
      () async {
    final f = BestwayGattFixture()..rejectName = true;
    f.radio.install();
    var scans = 0;
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        verifyBluetoothAdvertisement: (_, __) async {
          scans++;
          return true;
        });
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      await expectLater(c.renameBluetooth('PS-minute201'), throwsStateError);
      expect(scans, 0);
      expect(f.names.length, 1);
      expect(f.radio.writes.map(bwEncode), isNot(contains('e90101')));
      expect(c.lastBluetoothRename!['storedConfirmed'], false);
      expect(c.connected, true);
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'Legacy rename requires stored name, fresh advertisement and a new connection',
      () async {
    final f = BestwayGattFixture();
    f.radio.install();
    final proofs = <String>[];
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        verifyBluetoothAdvertisement: (id, name) async {
          proofs.add('$id/$name');
          expect(f.name, name);
          expect(f.radio.writes.map(bwEncode), contains('e90101'));
          return true;
        });
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      await c.renameBluetooth('PS-minute201');
      expect(proofs, ['${BestwayProtocol.mac}/PS-minute201']);
      expect(c.lastBluetoothRename!['storedConfirmed'], true);
      expect(c.lastBluetoothRename!['advertisementConfirmed'], true);
      expect(c.lastBluetoothRename!['reconnected'], true);
      expect(c.connected, true);
      expect(c.selected!.name, 'PS-minute201');
      expect(f.names.length, 1);
      expect(
          f.radio.writes
              .any((b) => b[0] == 0xa1 || b[0] == 0xa2 || b[0] == 0xaa),
          false);
      for (var i = 0; i < f.radio.writes.length; i++) {
        if (f.radio.writes[i][0] == 0xe6 || f.radio.writes[i][0] == 0xe9) {
          expect(f.radio.writeChannels[i], 'ffe2');
        }
      }
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  test(
      'A missing new advertisement never produces successful rename or repeats a write',
      () async {
    final f = BestwayGattFixture();
    f.radio.install();
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        verifyBluetoothAdvertisement: (_, __) async => false);
    try {
      await c.initialize();
      await c.connect(BestwayProtocol.mac, 'PS-minute200');
      await expectLater(c.renameBluetooth('PS-minute201'), throwsStateError);
      expect(c.lastBluetoothRename!['storedConfirmed'], true);
      expect(c.lastBluetoothRename!['advertisementConfirmed'], false);
      expect(c.connected, false);
      expect(f.names.length, 1);
      expect(c.selected!.name, 'PS-minute200');
    } finally {
      await c.disconnect();
      c.dispose();
      f.radio.uninstall();
    }
  });
  testWidgets(
      'Bestway uses the normal workspace with MOS commands and one rename entry point',
      (tester) async {
    final f = BestwayGattFixture();
    f.radio.install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    final m = MpptController(store: MemoryMpptStore(), automaticPolling: false);
    try {
      await tester.runAsync(() async {
        await c.initialize();
        await c.connect(BestwayProtocol.mac, 'PS-minute200');
        await m.initialize();
      });
      await tester.pumpWidget(
          JbdApp(controller: c, mpptController: m, autoTutorial: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PS-minute200'));
      await tester.pumpAndSettle();
      expect(find.text('Rămas / configurat BMS'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Comenzi'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SwitchListTile>(
                  find.widgetWithText(SwitchListTile, 'Oprește încărcarea'))
              .onChanged,
          isNotNull);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Configurare'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Redenumește bateria'));
      await tester.pumpAndSettle();
      expect(find.text('Nume în aplicație'), findsOneWidget);
      expect(find.text('Nume Bluetooth'), findsOneWidget);
      expect(find.text('Mod Service'), findsNothing);
      await tester.tap(find.text('Nume Bluetooth'));
      await tester.pumpAndSettle();
      expect(find.byType(BestwayNamePage), findsOneWidget);
      final field = find.byKey(const Key('bestway-bluetooth-name'));
      expect(
          tester.widget<TextFormField>(field).controller!.text, 'PS-minute200');
      await tester.enterText(field, 'Baterieă');
      await tester.tap(find.byKey(const Key('bestway-rename')));
      await tester.pumpAndSettle();
      expect(find.text('Introdu 1–12 caractere: A–Z, a–z, 0–9, - sau _.'),
          findsOneWidget);
      await tester.enterText(field, 'PS-minute201');
      await tester.tap(find.byKey(const Key('bestway-rename')));
      await tester.pumpAndSettle();
      expect(find.text('Confirmă redenumirea'), findsOneWidget);
      await tester.tap(find.text('Renunță'));
      await tester.pumpAndSettle();
      expect(f.controls, isEmpty);
      expect(f.names, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => c.disconnect());
      c.dispose();
      m.dispose();
      f.radio.uninstall();
    }
  });
}
