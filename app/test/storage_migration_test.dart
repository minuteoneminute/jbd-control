import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:jbd_companion/storage.dart';
import 'package:jbd_companion/service_intervention.dart';
import 'monitoring_test.dart' show reading;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  test(
      'Upgrade v2 preserves history/configs; Service records survive history clear and reopen',
      () async {
    final dir = await Directory.systemTemp.createTemp('ronic_db_test_');
    final path = '${dir.path}/test.db';
    final old = await openDatabase(path, version: 2, onCreate: (db, _) async {
      await db.execute(
          'CREATE TABLE samples (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, data TEXT NOT NULL)');
      await db.execute(
          'CREATE TABLE events (id INTEGER PRIMARY KEY, device TEXT NOT NULL, time INTEGER NOT NULL, message TEXT NOT NULL)');
      await db.execute(
          'CREATE TABLE configs (id INTEGER PRIMARY KEY, device TEXT NOT NULL, model TEXT NOT NULL, cells INTEGER NOT NULL, chemistry INTEGER NOT NULL, time INTEGER NOT NULL, kind TEXT NOT NULL, data TEXT NOT NULL)');
      await db.execute(
          "CREATE UNIQUE INDEX configs_initial ON configs(device) WHERE kind = 'initial'");
    });
    final sample = reading(DateTime.now());
    await old.insert('samples', {
      'device': 'A',
      'time': sample.time.millisecondsSinceEpoch,
      'data': sample.encode()
    });
    final values = {for (var i = 0; i < 32; i++) i: i == 31 ? 2 : 100};
    await old.insert('configs', {
      'device': 'A',
      'model': 'JBD',
      'cells': 2,
      'chemistry': 1,
      'time': sample.time.millisecondsSinceEpoch,
      'kind': 'initial',
      'data': jsonEncode(values.map((k, v) => MapEntry('$k', v)))
    });
    await old.close();
    var store = HistoryStore(path: path);
    try {
      await store.open();
      expect(await store.samples('A'), hasLength(1));
      expect(await store.configs('A'), hasLength(1));
      final record = ServiceIntervention(
          id: 'test',
          device: 'A',
          model: 'JBD',
          firmware: '2.10',
          reason: 'Verificare',
          started: DateTime.now(),
          before: values,
          requested: {...values, 0: 110});
      await store.saveIntervention(record);
      await store.saveIntervention(
          record.complete('verified', 'Recitit', actual: {...values, 0: 110}));
      await store.clear('A');
      expect(await store.samples('A'), isEmpty);
      await store.close();
      store = HistoryStore(path: path);
      await store.open();
      expect(await store.configs('A'), hasLength(1));
      final restored = (await store.interventions('A')).single;
      expect(restored.status, 'verified');
      expect(restored.actual?[0], 110);
      expect(await store.interventions('B'), isEmpty);
    } finally {
      await store.close();
      // Only remove this exact file from the temporary directory created above.
      await deleteDatabase(path);
      await dir.delete();
    }
  });
}
