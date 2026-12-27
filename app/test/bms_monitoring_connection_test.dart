import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/bms_monitoring_protocol.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/heating.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'bms_monitoring_protocol_test.dart' show monitoringFixture, hexBytes;
import 'controller_test.dart' show MemoryStore;

/// Native-channel simulator: exercises the production GATT discovery,
/// notification subscription, frame reassembly and controller connection path.
/// It does not represent verification on an actual battery.
class BatteryGattSimulator {
  static const channel = MethodChannel('flutter_blue_plus/methods');
  static const id = 'AA:BB:CC:DD:EE:91';
  final List<MethodCall> calls = [];
  final List<List<int>> writes = [];
  final List<String> writeChannels = [];
  final String remoteId;
  final bool functionCharacteristic;
  final void Function()? onStartScan;
  final List<int>? Function(String characteristic, List<int> request)? response;
  final bool jbd, supported, deviceInformation;
  final int variant;
  final List<int>? moduleBattery;
  final Map<String, List<int>> identityValues;
  final Set<String> identityFailures, unreadableIdentity;
  final demo = DemoTransport();
  BatteryGattSimulator(
      {this.remoteId = id,
      this.onStartScan,
      this.functionCharacteristic = false,
      this.response,
      this.jbd = false,
      this.supported = true,
      this.variant = 0x12,
      this.deviceInformation = false,
      this.moduleBattery,
      this.identityValues = const {},
      this.identityFailures = const {},
      this.unreadableIdentity = const {}});
  Map<String, List<int>> get identity => {
        if (deviceInformation) ...{
          '2a24': utf8.encode('RONIC modèle\x00'),
          '2a29': utf8.encode('OEM test\x00'),
          '2a25': utf8.encode('PRIVATE SERIAL'),
        },
        ...identityValues,
      };

  void event(String method, Map<String, Object?> data) {
    ServicesBinding.instance.channelBuffers.push(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, data)),
        (_) {});
  }

  String hex(List<int> data) =>
      data.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  Map<String, Object?> characteristic(String service, String uuid,
          {bool notify = false, bool write = false, bool read = false}) =>
      {
        'remote_id': remoteId,
        'service_uuid': service,
        'characteristic_uuid': uuid,
        'descriptors': <Object>[],
        'properties': {
          'broadcast': 0,
          'read': read ? 1 : 0,
          'write': write ? 1 : 0,
          'write_without_response': write ? 1 : 0,
          'notify': notify ? 1 : 0,
          'indicate': 0,
          'authenticated_signed_writes': 0,
          'extended_properties': 0,
          'notify_encryption_required': 0,
          'indicate_encryption_required': 0,
        }
      };
  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'flutterRestart':
          return 0;
        case 'getAdapterState':
          return {'adapter_state': 4};
        case 'isSupported':
          return true;
        case 'startScan':
          onStartScan?.call();
          return true;
        case 'connect':
          event('OnConnectionStateChanged',
              {'remote_id': remoteId, 'connection_state': 1});
          return true;
        case 'disconnect':
          event('OnConnectionStateChanged',
              {'remote_id': remoteId, 'connection_state': 0});
          return true;
        case 'readRssi':
          event('OnReadRssi', {
            'remote_id': remoteId,
            'success': 1,
            'rssi': -62,
            'error_code': 0,
            'error_string': '',
          });
          return true;
        case 'discoverServices':
          final service = supported ? (jbd ? 'ff00' : 'ffe0') : 'abcd';
          event('OnDiscoveredServices', {
            'remote_id': remoteId,
            'success': 1,
            'error_code': 0,
            'error_string': '',
            'services': [
              if (moduleBattery != null)
                {
                  'remote_id': remoteId,
                  'service_uuid': '180f',
                  'characteristics': [
                    characteristic('180f', '2a19', read: true)
                  ],
                },
              {
                'remote_id': remoteId,
                'service_uuid': service,
                'characteristics': jbd
                    ? [
                        characteristic(service, 'ff01', notify: true),
                        characteristic(service, 'ff02', write: true),
                      ]
                    : [
                        characteristic(service, 'ffe1',
                            notify: true, write: true),
                        if (functionCharacteristic)
                          characteristic(service, 'ffe2',
                              notify: true, write: true),
                      ],
              },
              if (identity.containsKey('2a00'))
                {
                  'remote_id': remoteId,
                  'service_uuid': '1800',
                  'characteristics': [
                    characteristic('1800', '2a00',
                        read: !unreadableIdentity.contains('2a00'))
                  ],
                },
              if (identity.keys.any((key) => key != '2a00'))
                {
                  'remote_id': remoteId,
                  'service_uuid': '180a',
                  'characteristics': [
                    for (final key
                        in identity.keys.where((key) => key != '2a00'))
                      characteristic('180a', key,
                          read: !unreadableIdentity.contains(key)),
                  ],
                },
            ],
          });
          return true;
        case 'readCharacteristic':
          final args = Map<String, Object?>.from(call.arguments);
          final key = args['characteristic_uuid'] as String;
          if (identityFailures.contains(key)) {
            throw PlatformException(
                code: 'READ_FAILED',
                message: 'Simulated identity read failure');
          }
          event('OnCharacteristicReceived', {
            ...args,
            'success': 1,
            'error_code': 0,
            'error_string': '',
            'value': hex(key == '2a19'
                ? moduleBattery ?? const []
                : identity[key] ?? const [])
          });
          return true;
        case 'setNotifyValue':
          return false; // no CCCD in this simulator
        case 'writeCharacteristic':
          final args = Map<String, Object?>.from(call.arguments);
          final bytes = hexBytes(args['value']! as String);
          writes.add(bytes);
          writeChannels.add(args['characteristic_uuid'] as String);
          event('OnCharacteristicWritten', {
            ...args,
            'success': 1,
            'error_code': 0,
            'error_string': '',
          });
          List<int> reply;
          if (response != null) {
            final value =
                response!(args['characteristic_uuid'] as String, bytes);
            if (value == null) return true;
            reply = value;
          } else if (jbd) {
            final f = await demo.exchange(bytes);
            final body = [f.status, f.data.length, ...f.data];
            final sum = -body.fold<int>(0, (a, b) => a + b) & 0xffff;
            reply = [0xdd, f.register, ...body, sum >> 8, sum & 255, 0x77];
          } else {
            reply = bytes[4] != variant
                ? hexBytes('7f1002060069')
                : [
                    0xaa,
                    0xbb,
                    0xcc,
                    0xdd,
                    0xee,
                    0xff,
                    ...monitoringFixture(variant)
                  ];
          }
          for (var at = 0; at < reply.length; at += 20) {
            event('OnCharacteristicReceived', {
              ...args,
              'characteristic_uuid': response != null
                  ? args['characteristic_uuid']
                  : jbd
                      ? 'ff01'
                      : 'ffe1',
              'value': hex(reply.skip(at).take(20).toList()),
              'success': 1,
              'error_code': 0,
              'error_string': '',
            });
          }
          return true;
        default:
          return true;
      }
    });
  }

  void uninstall() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
}

class LegacyTestTransport implements BatteryTelemetryTransport {
  final reader = BmsMonitoringReader(
      (request) async => MonitoringFrame(monitoringFixture(0x12)));
  int jbdCommands = 0;
  @override
  bool get monitoringOnly => true;
  @override
  Map<String, Object?> get telemetryDiagnostic => reader.diagnostic;
  @override
  Future<BatterySample> readTelemetry() => reader.read();
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    jbdCommands++;
    throw StateError('JBD commands must never reach this device');
  }

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });
  for (final variant in [0x10, 0x12]) {
    test(
        'Production GATT connection negotiates variant ${variant.toRadixString(16)}',
        () async {
      final native = BatteryGattSimulator(variant: variant)..install();
      final store = MemoryStore();
      final c = BmsController(store: store, automaticPolling: false);
      await c.initialize();
      try {
        await c.connect(BatteryGattSimulator.id, 'OEM veche');
        expect(c.error, isEmpty);
        expect(c.connected, true);
        expect(c.monitoringOnly, true);
        expect(c.canControl, false);
        expect(c.sample!.soc, 50);
        expect(c.sample!.temperatures, [25.0, -5.0]);
        expect(c.model, isEmpty);
        expect(c.heatingState, isNull);
        expect(store.rows[BatteryGattSimulator.id], hasLength(1));
        await c.service.authenticate('000000');
        await expectLater(c.setMos(false, false), throwsUnsupportedError);
        await expectLater(c.readParameters(), throwsUnsupportedError);
        await c.poll();
        await c.collectBmsReport(includeParameters: true);
        final report = jsonDecode(await c.report());
        expect(report['protocol']['variant'], '0x${variant.toRadixString(16)}');
        expect(report['protocol']['recentRxHex'], isNotEmpty);
        expect(report['capabilities']['mosWrite'], 'unsupported');
        expect(report['capabilities']['parametersV12Read'], 'unsupported');
        expect(report['capabilities']['basicRead'], 'observed');
        expect(report['capabilities']['cellRead'], 'observed');
        expect(c.parameterValues, isEmpty);
        expect(
            native.writes.every((w) => w.length == 6 && w.first == 0x7f), true);
        expect(native.calls.any((c) => c.method == 'requestMtu'), false);
      } finally {
        await c.disconnect();
        c.dispose();
        native.uninstall();
      }
    });
  }
  test(
      'Legacy transport rejects every JBD exchange before a characteristic write',
      () async {
    final native = BatteryGattSimulator()..install();
    final transport =
        BleTransport(BluetoothDevice.fromId(BatteryGattSimulator.id), (_) {});
    try {
      await transport.open();
      for (final request in [
        JbdProtocol.request(3),
        JbdProtocol.mos(charge: false, discharge: false),
        JbdProtocol.parameterRead(0, 32)
      ]) {
        await expectLater(transport.exchange(request), throwsUnsupportedError);
      }
      expect(native.writes, isEmpty);
      expect((await transport.readTelemetry()).soc, 50);
      expect(native.writes, hasLength(1));
    } finally {
      await transport.close();
      native.uninstall();
    }
  });
  test('JBD GATT continues to use FF00 and retains verified MOS control',
      () async {
    final native = BatteryGattSimulator(jbd: true)..install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    try {
      await c.connect(BatteryGattSimulator.id, 'JBD');
      expect(c.error, isEmpty);
      expect(c.connected, true);
      expect(c.monitoringOnly, false);
      expect(c.canControl, true);
      await c.setMos(true, false);
      expect(c.sample!.dischargingEnabled, false);
      expect(native.writes.every((w) => w.first == 0xdd), true);
    } finally {
      await c.disconnect();
      c.dispose();
      native.uninstall();
    }
  });
  test(
      'Unsupported GATT retains discovered services without claiming a connection',
      () async {
    final native = BatteryGattSimulator(supported: false)..install();
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    try {
      await c.connect(BatteryGattSimulator.id, 'Necunoscută');
      expect(c.connected, false);
      expect(c.sample, isNull);
      expect(native.writes, isEmpty);
      expect(c.bluetoothServices, isNotEmpty);
      expect(c.error, contains('profil Bluetooth compatibil'));
    } finally {
      await c.disconnect();
      c.dispose();
      native.uninstall();
    }
  });
  test('Independent fleet session uses telemetry and never sends JBD commands',
      () async {
    final transport = LegacyTestTransport();
    final session = BatteryMonitorSession(
        battery: SavedBattery('legacy', 'OEM'),
        store: MemoryStore(),
        factory: (_, __) async => transport,
        interval: () => 10);
    try {
      await session.tick();
      expect(session.connected, true);
      expect(session.sample!.sourceProtocol, 'bmsMonitoring');
      expect(session.model, isEmpty);
      await session.retryReading();
      expect(transport.jbdCommands, 0);
      const profile =
          HeatingProfile(mode: HeatingMode.present, reportingObserved: true);
      expect(profile.stateFor(session.sample), isNull);
    } finally {
      await session.close();
      session.dispose();
    }
  });
  testWidgets('Legacy configuration and commands explain monitoring mode',
      (tester) async {
    final transport = LegacyTestTransport();
    final c = BmsController(
        store: MemoryStore(),
        automaticPolling: false,
        demoTransportFactory: () => transport);
    await tester.runAsync(() async {
      await c.initialize();
      await c.connect('demo', 'OEM veche', simulated: true);
    });
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsOneWidget);
    expect(find.text('Mod Service'), findsNothing);
    expect(
        find.textContaining(
            'Pentru această baterie este disponibilă monitorizarea.'),
        findsOneWidget);
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comenzi baterie'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining(
            'Controlul încărcării, al descărcării și modificarea parametrilor nu sunt disponibile'),
        findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    for (final tile
        in tester.widgetList<SwitchListTile>(find.byType(SwitchListTile))) {
      expect(tile.onChanged, isNull);
    }
    expect(transport.jbdCommands, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
