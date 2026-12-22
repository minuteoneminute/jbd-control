import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  test(
      'MPPT history persists independently by device, retains nulls and prunes old readings',
      () async {
    final dir = await Directory.systemTemp.createTemp('ronic_mppt_');
    final path = '${dir.path}/mppt.db';
    var store = MpptStore(path: path);
    await store.open();
    final at = DateTime.now();
    await store.save(
        'A',
        MpptSample(
            time: at.subtract(const Duration(days: 31)), batteryVoltage: 12));
    await store.save(
        'A', MpptSample(time: at, batteryVoltage: 13, pvPower: 70));
    await store.save(
        'B',
        MpptSample(
            time: at,
            batteryVoltage: 25,
            chargeCurrent: 4,
            auxiliaryBatteryVoltage: 12.8,
            auxiliaryChargeCurrent: 1.5,
            batteryChargeTotalWh: 12345,
            auxiliaryChargeTotalWh: 2345));
    await store.save(
        'A',
        MpptSample(
            time: at.add(const Duration(seconds: 10)),
            batteryVoltage: 13.1,
            pvPower: 80));
    await store.close();
    store = MpptStore(path: path);
    await store.open();
    final a = await store.history('A');
    expect(a.map((s) => s.pvPower), [70, 80]);
    expect(a.first.soc, isNull);
    expect((await store.history('A', limit: 1)).single.pvPower, 80);
    expect((await store.history('B')).single.batteryVoltage, 25);
    final dual = (await store.history('B')).single;
    expect(dual.auxiliaryBatteryVoltage, 12.8);
    expect(dual.auxiliaryChargeCurrent, 1.5);
    expect(dual.batteryChargeTotalWh, 12345);
    expect(dual.auxiliaryChargeTotalWh, 2345);
    expect(await store.history('missing'), isEmpty);
    await store.close();
    await dir.delete(recursive: true);
  });
}
