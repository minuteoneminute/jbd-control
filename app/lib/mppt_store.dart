import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'mppt_models.dart';

String mpptHistoryCsv(Iterable<MpptSample> readings) => [
      'time,pv_W,pv_V,mppt_battery_V,mppt_output_A,load_W,solar_today_Wh,load_today_Wh,aux_battery_V,aux_output_A,aux_output_W,main_charge_total_Wh,aux_charge_total_Wh,starter_battery_V',
      for (final s in readings)
        [
          s.time.toUtc().toIso8601String(),
          s.pvPower ?? '',
          s.pvVoltage ?? '',
          s.batteryVoltage,
          s.chargeCurrent ?? '',
          s.loadPower ?? '',
          s.solarTodayWh ?? '',
          s.loadTodayWh ?? '',
          s.auxiliaryBatteryVoltage ?? '',
          s.auxiliaryChargeCurrent ?? '',
          s.auxiliaryOutputPower ?? '',
          s.batteryChargeTotalWh ?? '',
          s.auxiliaryChargeTotalWh ?? '',
          s.raw['starterVoltage'] is num ? s.raw['starterVoltage']! : ''
        ].join(','),
    ].join('\n');

class MpptStore {
  final String? path;
  Database? _db;
  MpptStore({this.path});
  Future<void> open() async {
    _db = await openDatabase(
        path ?? '${await getDatabasesPath()}/ronic_mppt.db',
        version: 1, onCreate: (db, version) async {
      await db.execute(
          'CREATE TABLE readings (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, data TEXT NOT NULL)');
      await db.execute(
          'CREATE INDEX readings_device_time ON readings(device,time)');
    });
  }

  Future<void> save(String device, MpptSample sample) async {
    final db = _db;
    if (db == null) throw StateError('Istoric MPPT indisponibil.');
    await db.transaction((tx) async {
      await tx.insert('readings', {
        'device': device,
        'time': sample.time.millisecondsSinceEpoch,
        'data': jsonEncode(sample.toJson())
      });
      await tx.delete('readings', where: 'time < ?', whereArgs: [
        DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch
      ]);
      await tx.execute(
          'DELETE FROM readings WHERE id IN (SELECT id FROM readings ORDER BY time DESC,id DESC LIMIT -1 OFFSET 100000)');
    });
  }

  Future<List<MpptSample>> history(String device, {int limit = 1000}) async {
    final db = _db;
    if (db == null) return [];
    final rows = await db.query('readings',
        where: 'device = ?',
        whereArgs: [device],
        orderBy: 'time DESC,id DESC',
        limit: limit);
    return rows
        .map((r) => MpptSample.fromJson(
            jsonDecode(r['data'] as String) as Map<String, dynamic>))
        .toList()
        .reversed
        .toList();
  }

  Future<void> close() async => _db?.close();
}
