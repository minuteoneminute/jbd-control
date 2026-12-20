import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/parameters.dart';
import 'controller_test.dart' show MemoryStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('LiFePO4 defaults survive persistence without replacing saved profiles',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'batteries': jsonEncode([
        SavedBattery('new', 'RONIC nouă').toJson(),
        {'id': 'legacy', 'name': 'Fără profil salvat'},
        SavedBattery('nmc', 'Li-ion', chemistry: Chemistry.lithiumIon).toJson(),
        SavedBattery('unspecified', 'Nespecificată',
                chemistry: Chemistry.unknown)
            .toJson(),
      ]),
      'last': 'new',
    });
    final first = BmsController(store: MemoryStore(), automaticPolling: false);
    final restored =
        BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await first.initialize();
      expect(first.chemistry, Chemistry.lifepo4);
      expect(first.batteries.singleWhere((b) => b.id == 'legacy').chemistry,
          Chemistry.lifepo4);
      expect(first.batteries.singleWhere((b) => b.id == 'nmc').chemistry,
          Chemistry.lithiumIon);
      expect(
          first.batteries.singleWhere((b) => b.id == 'unspecified').chemistry,
          Chemistry.unknown);
      await first.setChemistry(Chemistry.lithiumIon);
      await restored.initialize();
      expect(restored.selected!.id, 'new');
      expect(restored.chemistry, Chemistry.lithiumIon);
      expect(restored.batteries.singleWhere((b) => b.id == 'legacy').chemistry,
          Chemistry.lifepo4);
      expect(
          restored.batteries
              .singleWhere((b) => b.id == 'unspecified')
              .chemistry,
          Chemistry.unknown);
    } finally {
      first.dispose();
      restored.dispose();
    }
  });
}
