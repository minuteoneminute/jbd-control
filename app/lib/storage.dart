import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'protocol.dart';

class HistoryStore {
  Database? _db;
  Future<void> open() async {
    _db = await openDatabase('${await getDatabasesPath()}/jbd_control.db',
        version: 1, onCreate: (db, version) async {
      await db.execute(
          'CREATE TABLE samples (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, data TEXT NOT NULL)');
      await db
          .execute('CREATE INDEX samples_device_time ON samples(device,time)');
      await db.execute(
          'CREATE TABLE events (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, message TEXT NOT NULL)');
    });
  }

  Future<void> add(String device, BatterySample sample) async {
    final db = _db;
    if (db == null) {
      throw StateError('Baza de date locală nu este disponibilă.');
    }
    await db.insert('samples', {
      'device': device,
      'time': sample.time.millisecondsSinceEpoch,
      'data': sample.encode()
    });
    // Keep 30 days, and cap total storage even for many batteries.
    await db.delete('samples', where: 'time < ?', whereArgs: [
      DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch
    ]);
    await db.execute(
        'DELETE FROM samples WHERE id IN (SELECT id FROM samples ORDER BY id DESC LIMIT -1 OFFSET 100000)');
  }

  Future<List<BatterySample>> samples(String device, {int limit = 3000}) async {
    final rows = await _db?.query('samples',
            where: 'device = ?',
            whereArgs: [device],
            orderBy: 'time DESC, id DESC',
            limit: limit) ??
        [];
    return rows.reversed
        .map((r) => BatterySample.fromJson(jsonDecode(r['data'] as String)))
        .toList();
  }

  Future<void> event(String device, String message) async {
    await _db?.insert('events', {
      'device': device,
      'time': DateTime.now().millisecondsSinceEpoch,
      'message': message
    });
    await _db?.execute(
        'DELETE FROM events WHERE id IN (SELECT id FROM events ORDER BY id DESC LIMIT -1 OFFSET 5000)');
  }

  Future<List<Map<String, Object?>>> events(String device) async =>
      await _db?.query('events',
          where: 'device = ?',
          whereArgs: [device],
          orderBy: 'id DESC',
          limit: 150) ??
      [];
  Future<void> clear(String device) async {
    await _db?.delete('samples', where: 'device = ?', whereArgs: [device]);
    await _db?.delete('events', where: 'device = ?', whereArgs: [device]);
  }

  Future<void> close() async => _db?.close();
}

String csvCell(Object? value) => '"${value.toString().replaceAll('"', '""')}"';
String samplesCsv(String device, List<BatterySample> samples) {
  final lines = <String>[
    'device,time,voltage_V,current_A,power_W,soc_percent,remaining_Ah,capacity_Ah,cycles,protections,charge_MOS,discharge_MOS,cells_V,temperatures_C'
  ];
  for (final s in samples) {
    lines.add([
      device,
      s.time.toIso8601String(),
      s.voltage,
      s.current,
      s.power,
      s.soc,
      s.remaining,
      s.capacity,
      s.cycles,
      s.protections,
      s.chargingEnabled,
      s.dischargingEnabled,
      s.cells.join(';'),
      s.temperatures.join(';')
    ].map(csvCell).join(','));
  }
  return '\uFEFF${lines.join('\r\n')}\r\n';
}
