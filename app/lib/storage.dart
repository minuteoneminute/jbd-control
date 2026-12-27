import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'protocol.dart';
import 'config_snapshot.dart';
import 'service_intervention.dart';

class HistoryStore {
  final String? path;
  HistoryStore({this.path});
  Database? _db;
  Future<void> open() async {
    _db = await openDatabase(
        path ?? '${await getDatabasesPath()}/jbd_control.db',
        version: 3, onCreate: (db, version) async {
      await db.execute(
          'CREATE TABLE samples (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, data TEXT NOT NULL)');
      await db
          .execute('CREATE INDEX samples_device_time ON samples(device,time)');
      await db.execute(
          'CREATE TABLE events (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, message TEXT NOT NULL)');
      await _createConfigs(db);
      await _createInterventions(db);
    }, onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) await _createConfigs(db);
      if (oldVersion < 3) await _createInterventions(db);
    });
  }

  static Future<void> _createInterventions(Database db) async {
    await db.execute(
        'CREATE TABLE interventions (id TEXT PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, data TEXT NOT NULL)');
    await db.execute(
        'CREATE INDEX interventions_device_time ON interventions(device,time)');
  }

  // Persist the intent before writing, so even process death leaves an audit.
  Future<void> saveIntervention(ServiceIntervention value) async {
    final db = _db;
    if (db == null) {
      throw StateError(
          'Fișa Service nu poate fi salvată. Scrierea a fost oprită.');
    }
    await db.insert(
        'interventions',
        {
          'id': value.id,
          'device': value.device,
          'time': value.started.millisecondsSinceEpoch,
          'data': jsonEncode(value.toJson())
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<ServiceIntervention>> interventions(String device) async =>
      (await _db?.query('interventions',
                  where: 'device = ?',
                  whereArgs: [device],
                  orderBy: 'time DESC',
                  limit: 500) ??
              [])
          .map((r) =>
              ServiceIntervention.fromJson(jsonDecode(r['data'] as String)))
          .toList();

  static Future<void> _createConfigs(Database db) async {
    await db.execute(
        'CREATE TABLE configs (id INTEGER PRIMARY KEY, device TEXT NOT NULL, model TEXT NOT NULL, cells INTEGER NOT NULL, chemistry INTEGER NOT NULL, time INTEGER NOT NULL, kind TEXT NOT NULL, data TEXT NOT NULL)');
    await db.execute(
        "CREATE UNIQUE INDEX configs_initial ON configs(device) WHERE kind = 'initial'");
  }

  Future<void> saveConfig(String device, String model, int cells, int chemistry,
      Map<int, int> values,
      {bool beforeWrite = false}) async {
    final db = _db;
    if (db == null) {
      throw StateError(
          'Copia de siguranță nu poate fi salvată. Scrierea a fost oprită.');
    }
    if (values.length != 32 || values[31] != cells) {
      throw StateError('Configurație incompletă pentru copia de siguranță.');
    }
    await db.transaction((tx) async {
      final row = {
        'device': device,
        'model': model,
        'cells': cells,
        'chemistry': chemistry,
        'time': DateTime.now().millisecondsSinceEpoch,
        'kind': 'initial',
        'data': jsonEncode(values.map((k, v) => MapEntry(k.toString(), v)))
      };
      await tx.insert('configs', row,
          conflictAlgorithm: ConflictAlgorithm.ignore);
      if (beforeWrite) {
        await tx.insert('configs', {...row, 'kind': 'beforeWrite'});
        await tx.rawDelete(
            "DELETE FROM configs WHERE device = ? AND kind = 'beforeWrite' AND id NOT IN (SELECT id FROM configs WHERE device = ? AND kind = 'beforeWrite' ORDER BY id DESC LIMIT 20)",
            [device, device]);
      }
    });
  }

  Future<List<ConfigSnapshot>> configs(String device) async =>
      (await _db?.query('configs',
                  where: 'device = ?',
                  whereArgs: [device],
                  orderBy: 'id DESC') ??
              [])
          .map(ConfigSnapshot.row)
          .toList();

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
        .map((r) => BatterySample.fromJson({
              ...jsonDecode(r['data'] as String) as Map<String, dynamic>,
              // Epoch disambiguates older local-time JSON at DST transitions.
              'time': DateTime.fromMillisecondsSinceEpoch(r['time'] as int,
                      isUtc: true)
                  .toIso8601String()
            }))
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
  final bestway = samples.any((s) => s.sourceProtocol == 'bestway');
  final lines = <String>[
    'device,time,voltage_V,current_A,power_W,soc_percent,remaining_Ah,capacity_Ah,cycles,protections,charge_MOS,discharge_MOS,cells_V,temperatures_C${bestway ? ',source_protocol,capacity_source,soc_source,mos_temperatures_C' : ''}'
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
      s.temperatures.join(';'),
      if (bestway) ...[
        s.sourceProtocol,
        s.sourceProtocol == 'bestway' ? 'configuredByBms' : 'reportedByBms',
        s.sourceProtocol == 'jbd' ? 'reportedByBms' : 'remainingCapacityRatio',
        s.mosTemperatures.join(';'),
      ],
    ].map(csvCell).join(','));
  }
  return '\uFEFF${lines.join('\r\n')}\r\n';
}
