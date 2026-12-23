import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_protocol.dart';
import 'package:jbd_companion/mppt_store.dart';
import 'package:jbd_companion/protocol.dart';
import 'monitoring_test.dart' show reading;
import 'mppt_controller_test.dart' show MemoryMpptStore, FakeMpptTransport;
import 'mppt_protocol_test.dart' show fixture;

MpptSample dualReading({DateTime? time}) => MpptProtocol.decode(
    MpptFamily.chargerConnect, fixture('olys_synthetic_dual'),
    olysDeviceType: 7, time: time);

class DualFakeMpptTransport extends FakeMpptTransport {
  @override
  Future<MpptSample> read() async => dualReading();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'OLYS type 7 keeps both outputs separate and never labels charge counters as PV production',
      () {
    final sample = dualReading();
    expect(sample.batteryVoltage, 13);
    expect(sample.chargeCurrent, 4);
    expect(sample.outputPower, 52);
    expect(sample.auxiliaryBatteryVoltage, 12.8);
    expect(sample.auxiliaryChargeCurrent, 1.5);
    expect(sample.auxiliaryOutputPower, closeTo(19.2, 1e-8));
    expect(sample.batteryChargeTotalWh, 12345);
    expect(sample.auxiliaryChargeTotalWh, 2345);
    expect(sample.solarTotalWh, isNull);
    expect(sample.hasLoadTelemetry, false);
    expect(sample.raw['reportedLoadPower'], 99);
    final restored = MpptSample.fromJson(sample.toJson());
    expect(restored.auxiliaryChargeCurrent, 1.5);
    expect(restored.auxiliaryChargeTotalWh, 2345);
  });
  test(
      'Reported OLYS type controls applicable channels; AC and unselected hybrid modes are rejected',
      () {
    for (final type in [1, 2, 3, 5, 7, 16, 17]) {
      final sample = MpptProtocol.decode(
          MpptFamily.chargerConnect, fixture('olys_synthetic_dual'),
          olysDeviceType: type);
      expect(sample.hasAuxiliaryOutput, type == 7);
      expect(sample.hasLoadTelemetry, type == 2 || type == 3);
    }
    for (final type in [4, 6, 255]) {
      expect(
          () => MpptProtocol.decode(
              MpptFamily.chargerConnect, fixture('olys_synthetic_dual'),
              olysDeviceType: type),
          throwsFormatException);
    }
    final unknown = MpptProtocol.decode(
        MpptFamily.chargerConnect, fixture('olys_official_demo'));
    expect(unknown.hasAuxiliaryOutput, false);
  });
  test(
      'A dual source needs explicit port confirmation even when both voltages match the BMS',
      () {
    final at = DateTime.now();
    final battery = BatterySample.fromJson(
        {...reading(at).toJson(), 'voltage': 12.8, 'current': 1});
    final mppt = dualReading(time: at);
    EnergyComparison? compare(
            {MpptBatteryPort port = MpptBatteryPort.primary,
            bool confirmed = true,
            MpptSample? source}) =>
        EnergyComparison.compare(
            battery: battery,
            batteryFresh: true,
            batteryDemo: false,
            mppt: source ?? mppt,
            mpptFresh: true,
            linked: true,
            port: port,
            portConfirmed: confirmed);
    expect(compare(confirmed: false), isNull);
    expect(compare()!.controllerOutputW, 52);
    final secondary = compare(port: MpptBatteryPort.auxiliary)!;
    expect(secondary.controllerOutputW, closeTo(19.2, 1e-8));
    expect(secondary.batteryNetW, 12.8);
    expect(secondary.otherBalanceW, closeTo(6.4, 1e-8));
    expect(secondary.voltageMismatch, false);
    expect(
        compare(
            port: MpptBatteryPort.auxiliary,
            source: MpptSample(time: at, batteryVoltage: 13, chargeCurrent: 4)),
        isNull);
  });
  test(
      'Port association survives a restart; legacy records need confirmation and unlinking clears the port',
      () async {
    final legacy = SavedMppt.fromJson({
      'id': 'O',
      'name': 'Roof',
      'family': 'chargerConnect',
      'batteryId': 'B'
    });
    expect(legacy.batteryPort, isNull);
    final c = MpptController(store: MemoryMpptStore());
    await c.initialize();
    final session = await c.add(legacy);
    await c.update(
        session, session.device.copy(batteryPort: MpptBatteryPort.auxiliary));
    c.dispose();
    final restored = MpptController(store: MemoryMpptStore());
    await restored.initialize();
    final saved = restored.sessions.single.device;
    expect(saved.batteryId, 'B');
    expect(saved.batteryPort, MpptBatteryPort.auxiliary);
    expect(saved.copy(name: 'Rear').batteryPort, MpptBatteryPort.auxiliary);
    expect(saved.copy(unlink: true).batteryId, isNull);
    expect(saved.copy(unlink: true).batteryPort, isNull);
    expect(saved.copy(family: MpptFamily.solarLife).batteryPort, isNull);
    restored.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'History CSV preserves output counters and leaves unavailable secondary values empty',
      () {
    final dual = dualReading();
    final oldJson = dual.toJson()
      ..removeWhere(
          (k, _) => k.startsWith('auxiliary') || k == 'batteryChargeTotalWh');
    final legacy = MpptSample.fromJson(oldJson);
    final rows = mpptHistoryCsv([dual, legacy])
        .split('\n')
        .map((r) => r.split(','))
        .toList();
    final header = rows.first;
    expect(rows.every((r) => r.length == header.length), true);
    expect(
        double.parse(rows[1][header.indexOf('main_charge_total_Wh')]), 12345);
    expect(double.parse(rows[1][header.indexOf('aux_charge_total_Wh')]), 2345);
    expect(rows[2][header.indexOf('aux_battery_V')], '');
    expect(rows[2][header.indexOf('aux_output_A')], '');
    expect(rows[2][header.indexOf('aux_charge_total_Wh')], '');
  });
}
