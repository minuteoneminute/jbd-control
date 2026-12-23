import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:jbd_companion/mppt_identification.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_transport.dart';
import 'package:jbd_companion/solar_configuration.dart';

MpptGattService profile(MpptFamily family,
        {bool writable = true, bool notify = true}) =>
    MpptGattService(family.service, [
      MpptGattCharacteristic(family.notify, canNotify: notify),
      MpptGattCharacteristic(family.write, canWrite: writable),
    ]);

void main() {
  test(
      'Reported DC-DC, hybrid and AC identities are distinguished without accepting unsupported telemetry',
      () {
    Map<String, Object?> identity(int type) =>
        {'family': 'chargerConnect', 'deviceType': type};
    expect(reportedControllerKind(identity(5)), ControllerKind.dcDc);
    expect(reportedControllerKind(identity(17)), ControllerKind.dcDc);
    expect(reportedControllerKind(identity(16)), ControllerKind.hybrid);
    expect(reportedControllerKind(identity(4)), ControllerKind.hybrid);
    expect(controllerConnectionMessage(identity(5)),
        contains('DC-DC identificat'));
    expect(controllerConnectionMessage(identity(6)),
        contains('AC-DC identificat'));
    expect(reportedControllerKind({'family': 'solarLife', 'deviceType': 5}),
        isNull);
    expect(reportedControllerKind({'name': 'BT10', 'deviceType': 5}), isNull);
    expect(reportedControllerKind(identity(99)), isNull);
  });
  test(
      'Physical model survives restart, rename and association; old records remain unknown',
      () {
    const saved = SavedMppt('M', 'Roof', MpptFamily.solarLife,
        model: MpptModel.win40100K, batteryId: 'B');
    final restored = SavedMppt.fromJson(saved.toJson());
    expect(restored.model, MpptModel.win40100K);
    expect(restored.loadOutputAbsent, true);
    final renamed = restored.copy(name: 'Rear', batteryId: 'B2');
    expect(renamed.model, MpptModel.win40100K);
    expect(renamed.batteryId, 'B2');
    expect(renamed.copy(clearModel: true).model, isNull);
    expect(renamed.copy(family: MpptFamily.chargePro).model, isNull);
    expect(
        SavedMppt.fromJson({'id': 'M', 'name': 'Roof', 'family': 'solarLife'})
            .model,
        isNull);
  });
  test(
      'Foreign and future model metadata cannot be mistaken for a supported model',
      () {
    final original =
        const SavedMppt('M', 'Roof', MpptFamily.chargePro).toJson();
    expect(
        SavedMppt.fromJson({...original, 'model': 'win40100K'}).model, isNull);
    expect(SavedMppt.fromJson({...original, 'model': 'futureModel'}).model,
        isNull);
    expect(MpptModel.win2075K.hasLoadOutput, isNull);
    expect(MpptModel.ms2420N.hasLoadOutput, isNull);
  });
  for (final family in MpptFamily.values) {
    test(
        'GATT identifies a $family candidate without using the advertised name',
        () {
      expect(selectMpptGattProfile([profile(family)]), family);
      expect(mpptGattCandidates([profile(family, writable: false)]), isEmpty);
      expect(mpptGattCandidates([profile(family, notify: false)]), isEmpty);
    });
  }
  test('Full standard UUIDs are accepted; prefix lookalikes are not', () {
    expect(
        selectMpptGattProfile([
          const MpptGattService('0000FF00-0000-1000-8000-00805F9B34FB', [
            MpptGattCharacteristic('0000FF01-0000-1000-8000-00805F9B34FB',
                canNotify: true),
            MpptGattCharacteristic('0000FF02-0000-1000-8000-00805F9B34FB',
                canWrite: true),
          ])
        ]),
        MpptFamily.solarLife);
    expect(
        mpptGattCandidates([
          const MpptGattService('0000ff00-not-a-standard-uuid', [
            MpptGattCharacteristic('ff01', canNotify: true),
            MpptGattCharacteristic('ff02', canWrite: true),
          ])
        ]),
        isEmpty);
  });
  test(
      'A shared notify/write characteristic is valid, but channels from different services are not combined',
      () {
    expect(
        selectMpptGattProfile([
          const MpptGattService('ffe0', [
            MpptGattCharacteristic('ffe1', canNotify: true, canWrite: true),
          ])
        ]),
        MpptFamily.chargePro);
    expect(
        mpptGattCandidates([
          const MpptGattService('ff00', [
            MpptGattCharacteristic('ff01', canNotify: true),
          ]),
          const MpptGattService(
              '180f', [MpptGattCharacteristic('ff02', canWrite: true)])
        ]),
        isEmpty);
  });
  test('Unknown and ambiguous GATT layouts never select an arbitrary family',
      () {
    expect(() => selectMpptGattProfile([]), throwsStateError);
    expect(
        () => selectMpptGattProfile(
            [profile(MpptFamily.solarLife), profile(MpptFamily.chargePro)]),
        throwsStateError);
    expect(mpptGattCandidates([const MpptGattService('ff00', [])]), isEmpty);
  });
  test(
      'Automatic connection diagnostics are available before a profile was discovered',
      () {
    final link =
        BleMpptTransport.automatic(BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'));
    expect(link.diagnostic['family'], isNull);
    expect(link.diagnostic['selection'], 'gatt');
    expect(link.diagnostic['rejectedFrames'], 0);
  });
  test(
      'Old saved profiles stay explicit; automatic mode survives a restart and copying',
      () {
    final old =
        SavedMppt.fromJson({'id': 'M', 'name': 'Roof', 'family': 'chargePro'});
    expect(old.autoDetect, false);
    const automatic = SavedMppt('M', 'Roof', MpptFamily.solarLife,
        autoDetect: true, batteryId: 'B');
    final restored = SavedMppt.fromJson(automatic.toJson());
    expect(restored.profileLabel, 'Identificare automată');
    expect(restored.copy(name: 'New').autoDetect, true);
    expect(
        restored.copy(family: MpptFamily.chargePro, autoDetect: false).family,
        MpptFamily.chargePro);
    expect(
        restored
            .copy(family: MpptFamily.chargePro, autoDetect: false)
            .batteryId,
        'B');
  });
}
