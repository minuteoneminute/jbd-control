import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/battery_organization.dart';
import 'package:jbd_companion/field_check.dart';
import 'controller_test.dart' show MemoryStore;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Locations and one favorite survive restart without changing the last selected battery',
      () async {
    SharedPreferences.setMockInitialValues({
      'last': 'B',
      'batteries': jsonEncode([
        {'id': 'A', 'name': 'Autorulotă'},
        {'id': 'B', 'name': 'Depozit'}
      ])
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    expect(c.selected!.id, 'B');
    expect(c.favoriteBattery, isNull);
    await c.organizeBattery(c.batteries.first,
        location: ' Acasă ', favorite: true);
    final restored =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await restored.initialize();
    expect(restored.selected!.id, 'B');
    expect(restored.favoriteBattery!.id, 'A');
    expect(restored.batteries.first.location, 'Acasă');
    await restored.organizeBattery(restored.batteries.last,
        location: 'Depozit', favorite: true);
    expect(restored.batteries.where((b) => b.favorite).single.id, 'B');
    await restored.organizeBattery(restored.batteries.last,
        location: '', favorite: false);
    expect(restored.favoriteBattery, isNull);
    c.dispose();
    restored.dispose();
  });
  test('Search accepts Romanian accents, location and MAC; favorite is pinned',
      () {
    final a = SavedBattery('AA:BB', 'Țara', location: 'București');
    final b =
        SavedBattery('CC:DD', 'Depozit', location: 'Brașov', favorite: true);
    expect(organizedBatteries([a, b]).first, b);
    expect(organizedBatteries([a, b], query: 'tara'), [a]);
    expect(organizedBatteries([a, b], query: 'bucuresti'), [a]);
    expect(organizedBatteries([a, b], query: 'cc:dd'), [b]);
    expect(organizedBatteries([a, b], location: 'loc:Brașov'), [b]);
    expect(organizedBatteries([a, b], location: 'none'), isEmpty);
  });
  test(
      'Organization cannot recreate a removed battery or save invalid locations',
      () async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    final b = SavedBattery('A', 'A');
    c.batteries.add(b);
    await expectLater(c.organizeBattery(b, location: 'a\nb', favorite: true),
        throwsArgumentError);
    expect(b.favorite, false);
    c.batteries.clear();
    await expectLater(
        c.organizeBattery(b, location: 'X', favorite: true), throwsStateError);
    c.dispose();
  });
  test(
      'Field reports retain manual results and bounded history; isolation avoids real preferences',
      () async {
    final store = FieldCheckStore();
    for (var i = 0; i < 23; i++) {
      await store.save({
        'schemaVersion': 1,
        'id': '${100 + i}',
        'device': i.isEven ? 'A' : 'B',
        'results': {'connection': i == 22 ? 'failed' : 'pending'},
        'observations': [],
        'physicalValidation': 'notPerformedByApplication'
      });
    }
    final rows = await FieldCheckStore().load();
    expect(rows.length, 20);
    expect(rows.first['id'], '122');
    expect(rows.first['physicalValidation'], 'notPerformedByApplication');
    expect(rows.first['results']['connection'], 'failed');
    final isolated = FieldCheckStore(persistent: false);
    expect(await isolated.load(), isEmpty);
    await isolated.save({
      'schemaVersion': 1,
      'id': '123',
      'device': 'demo',
      'results': {},
      'observations': []
    });
    expect((await store.load()).first['id'], '122');
    expect((await isolated.load()).single['device'], 'demo');
  });
}
