import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'mppt_models.dart';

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
