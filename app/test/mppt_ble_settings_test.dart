import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_protocol.dart';
import 'package:jbd_companion/mppt_settings.dart';
import 'package:jbd_companion/mppt_transport.dart';
import 'mppt_protocol_test.dart' show fixture;

/// Native-channel simulation, not a radio/hardware compatibility test.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_blue_plus/methods');
  Future<void> emit(String method, Map<String, Object?> data) {
    final delivered = Completer<void>();
    binding.channelBuffers.push(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, data)),
        (_) => delivered.complete());
    return delivered.future;
  }

  String hex(List<int> bytes) =>
      bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  test(
      'Real BLE transport binds GATT, reads settings, survives a valid rejection and resumes telemetry',
      () async {
    for (final family in [MpptFamily.solarLife, MpptFamily.chargePro]) {
      final id = 'TEST:${family.name}';
      var reject = false;
      final requests = <String>[];
      final telemetry = fixture(family == MpptFamily.solarLife
          ? 'solarlife_physical_capture'
          : 'chargepro_hqst_capture');
      final settings = fixture(family == MpptFamily.solarLife
          ? 'solarlife_synthetic_settings'
          : 'chargepro_hqst_settings');
      Map<String, Object?> characteristic(String uuid) => {
            'remote_id': id,
            'service_uuid': family.service,
            'characteristic_uuid': uuid,
            'primary_service_uuid': null,
            'descriptors': [],
            'properties': {
              'broadcast': 0,
              'read': 0,
              'write_without_response': 0,
              'write': uuid == family.write ? 1 : 0,
              'notify': uuid == family.notify ? 1 : 0,
              'indicate': 0,
              'authenticated_signed_writes': 0,
              'extended_properties': 0,
              'notify_encryption_required': 0,
              'indicate_encryption_required': 0,
            },
          };
      Map<String, Object?> response(String uuid, String value) => {
            'remote_id': id,
            'service_uuid': family.service,
            'characteristic_uuid': uuid,
            'primary_service_uuid': null,
            'value': value,
            'success': 1,
            'error_code': 0,
            'error_string': '',
          };
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        switch (call.method) {
          case 'flutterRestart':
            return 0;
          case 'getAdapterState':
            return {'adapter_state': 4};
          case 'isSupported':
            return true;
          case 'connect':
            await emit('OnConnectionStateChanged',
                {'remote_id': id, 'connection_state': 1});
            return true;
          case 'discoverServices':
            await emit('OnDiscoveredServices', {
              'remote_id': id,
              'success': 1,
              'error_code': 0,
              'error_string': '',
              'services': [
                {
                  'remote_id': id,
                  'service_uuid': family.service,
                  'primary_service_uuid': null,
                  'characteristics': [
                    characteristic(family.notify),
                    if (family.write != family.notify)
                      characteristic(family.write),
                  ],
                }
              ],
            });
            return true;
          case 'setNotifyValue':
            return false;
          case 'writeCharacteristic':
            final value = (call.arguments as Map)['value'] as String;
            requests.add(value);
            await emit(
                'OnCharacteristicWritten', response(family.write, value));
            final isSettings =
                value == hex(MpptSettingsProtocol.request(family, address: 1));
            final answer = isSettings
                ? (reject ? withModbusCrc([1, 0x83, 2]) : settings)
                : telemetry;
            for (var start = 0; start < answer.length; start += 11) {
              final end =
                  start + 11 < answer.length ? start + 11 : answer.length;
              await emit('OnCharacteristicReceived',
                  response(family.notify, hex(answer.sublist(start, end))));
            }
            return true;
          case 'disconnect':
            await emit('OnConnectionStateChanged',
                {'remote_id': id, 'connection_state': 0});
            return true;
          default:
            return null;
        }
      });
      final link = BleMpptTransport.automatic(BluetoothDevice.fromId(id));
      try {
        await link.open();
        expect(link.family, family);
        final initial = await link.read();
        reject = true;
        await expectLater(
            link.readSettings(), throwsA(isA<MpptRequestRejected>()));
        expect(link.isConnected, true);
        reject = false;
        final result = await link.readSettings();
        expect(result.family, family);
        expect(result.fields, isNotEmpty);
        final next = await link.read();
        expect(next.batteryVoltage, initial.batteryVoltage);
        expect(requests, [
          hex(MpptProtocol.read(family)),
          hex(MpptSettingsProtocol.request(family, address: 1)),
          hex(MpptSettingsProtocol.request(family, address: 1)),
          hex(MpptProtocol.read(family))
        ]);
      } finally {
        await link.close();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      }
    }
  });
}
