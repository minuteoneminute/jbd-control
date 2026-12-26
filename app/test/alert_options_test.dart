import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/alerts.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/protocol.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;
import 'refinement_ui_test.dart'
    show TestNotifications, battery, openAlerts, editSoc, back;

const options = {
  'soc': 'notifyLowSoc',
  'lowTemperature': 'notifyLowTemperature',
  'temperature': 'notifyHighTemperature',
  'delta': 'notifyCellDelta',
  'connection': 'notifyConnectionLoss',
  'fullCharge': 'fullCharge',
};

AlertSettings selection({String? off}) => AlertSettings.fromJson({
      ...const AlertSettings(enabled: true, fullCharge: true).toJson(),
      if (off != null) options[off]!: false,
    });

BatterySample triggered(String kind, DateTime time) => reading(time,
    soc: kind == 'soc'
        ? 10
        : kind == 'fullCharge'
            ? 100
            : 50,
    current: kind == 'soc' ? -10 : 10,
    temperatures: [
      kind == 'lowTemperature'
          ? -5
          : kind == 'temperature'
              ? 80
              : 20
    ],
    cells: kind == 'delta' ? [3.0, 3.8] : [3.3, 3.3]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime.utc(2026, 12, 26, 12);
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
      'Existing installations retain their notification choices and thresholds',
      () {
    final old = AlertSettings.fromJson({
      'enabled': true,
      'lowSoc': 31,
      'lowTemperature': 3,
      'highTemperature': 62,
      'cellDeltaMv': 85,
      'lostSeconds': 70
    });
    for (final kind in options.keys.where((k) => k != 'fullCharge')) {
      expect(old.notifies(kind), true);
    }
    expect(old.fullCharge, false);
    expect(old.lowSoc, 31);
    expect(old.lowTemperature, 3);
    expect(old.highTemperature, 62);
    expect(old.cellDeltaMv, 85);
    expect(old.lostSeconds, 70);
    final none = AlertSettings.fromJson(
        {...old.toJson(), for (final key in options.values) key: false});
    final restored = AlertSettings.fromJson(none.toJson());
    expect(restored.enabled, true);
    expect(restored.hasNotifications, false);
    for (final kind in options.keys) {
      expect(restored.notifies(kind), false);
    }
    expect(restored.lowSoc, 31);
    expect(restored.lowTemperature, 3);
  });

  for (final kind in options.keys) {
    test('Unchecking $kind prevents its notification', () {
      final engine = AlertEngine();
      final settings = selection(off: kind);
      final seen = <BatteryAlert>[];
      for (final seconds in [0, 6, 40, 50]) {
        final at = start.add(Duration(seconds: seconds));
        seen.addAll(engine.evaluate(settings, at,
            sample: triggered(kind, kind == 'connection' ? start : at),
            connected: kind != 'connection' || seconds == 0));
      }
      expect(seen.where((a) => a.kind == kind), isEmpty);
      expect(engine.activeAlerts.where((a) => a.kind == kind), isEmpty);
    });

    test(
        'Unchecking an active $kind cancels only that notification even without fresh data',
        () {
      final engine = AlertEngine();
      List<BatteryAlert> at(int seconds, AlertSettings settings,
          {bool? connected}) {
        final time = start.add(Duration(seconds: seconds));
        return engine.evaluate(settings, time,
            sample: triggered(kind, time),
            connected: connected ?? (kind != 'connection' || seconds == 0));
      }

      at(0, selection());
      final active = at(40, selection());
      expect(active.where((a) => a.kind == kind && a.active), hasLength(1));
      final canceled = at(41, selection(off: kind), connected: false);
      expect(canceled.where((a) => a.kind == kind && !a.active), hasLength(1));
      expect(engine.activeAlerts.where((a) => a.kind == kind), isEmpty);
      expect(
          at(42, selection(off: kind), connected: false)
              .where((a) => a.kind == kind),
          isEmpty);
    });
  }

  test('Disabled pending alerts restart their debounce when checked again', () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, bool checked) {
      final time = start.add(Duration(seconds: seconds));
      return engine.evaluate(selection(off: checked ? null : 'soc'), time,
          sample: triggered('soc', time), connected: true);
    }

    expect(at(0, true), isEmpty);
    expect(at(3, false), isEmpty);
    expect(at(4, true), isEmpty);
    expect(at(6, true), isEmpty);
    expect(at(9, true).single.kind, 'soc');
  });

  test('Unchecking one warning leaves concurrent selected warnings active', () {
    final engine = AlertEngine();
    List<BatteryAlert> at(int seconds, AlertSettings s) {
      final time = start.add(Duration(seconds: seconds));
      return engine.evaluate(s, time,
          connected: true,
          sample: reading(time,
              current: -10,
              soc: 10,
              temperatures: [-5, 80],
              cells: [3.0, 3.8]));
    }

    at(0, selection());
    expect(at(6, selection()).where((a) => a.active).map((a) => a.kind).toSet(),
        {'soc', 'lowTemperature', 'temperature', 'delta'});
    final changes = at(7, selection(off: 'soc'));
    expect(changes.single.kind, 'soc');
    expect(changes.single.active, false);
    expect(engine.activeAlerts.map((a) => a.kind).toSet(),
        {'lowTemperature', 'temperature', 'delta'});
  });

  testWidgets(
      'Each checkbox persists independently per battery and keeps its threshold',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await tester.tap(find.byType(SwitchListTile));
    final full = find.byKey(const Key('alert-full-charge'));
    await tester.scrollUntilVisible(full, 180,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(full);
    await tester.pumpAndSettle();
    await editSoc(tester, '28');
    for (final id in [
      'soc',
      'low-temperature',
      'temperature',
      'delta',
      'connection'
    ]) {
      final checkbox = find.byKey(Key('alert-enable-$id'));
      await tester.scrollUntilVisible(checkbox, 180,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, true);
      expect(tester.getSize(checkbox).height, greaterThanOrEqualTo(48));
      final key = id == 'soc'
          ? 'alert-low-soc'
          : id == 'low-temperature'
              ? 'alert-low-temperature'
              : 'alert-threshold-$id';
      if (find.byKey(Key(key)).evaluate().isEmpty) {
        await tester.tap(find.byKey(Key('alert-configure-$id')));
        await tester.pumpAndSettle();
      }
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(checkbox).value, false);
      expect(tester.widget<TextField>(find.byKey(Key(key))).enabled, false);
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează alertele'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(c.alertSettings.enabled, true);
    expect(c.alertSettings.fullCharge, true);
    expect(c.alertSettings.lowSoc, 28);
    for (final kind in options.keys.where((k) => k != 'fullCharge')) {
      expect(c.alertSettings.notifies(kind), false);
    }
    c.selected = c.batteries.last;
    expect(c.alertSettings.notifyLowSoc, true);
    expect(c.alertSettings.fullCharge, false);
    c.selected = c.batteries.first;
    final restored =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await restored.initialize();
    restored.selected = c.selected;
    expect(restored.alertSettings.lowSoc, 28);
    expect(restored.alertSettings.fullCharge, true);
    for (final kind in options.keys.where((k) => k != 'fullCharge')) {
      expect(restored.alertSettings.notifies(kind), false);
    }
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    restored.dispose();
  });

  testWidgets(
      'Checkbox changes participate in the unsaved-changes confirmation',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    final checkbox = find.byKey(const Key('alert-enable-soc'));
    await tester.scrollUntilVisible(checkbox, 180,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('Modificări nesalvate'), findsOneWidget);
    await tester.tap(find.text('Renunță'));
    await tester.pumpAndSettle();
    expect(c.alertSettings.notifyLowSoc, true);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'An unchecked threshold cannot block saving with an invalid draft',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await editSoc(tester, '');
    final checkbox = find.byKey(const Key('alert-enable-soc'));
    await tester.ensureVisible(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează alertele'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(c.alertSettings.notifyLowSoc, false);
    expect(c.alertSettings.lowSoc, 20);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Compact alert rows open one threshold at a time and preserve edited values',
      (tester) async {
    final c = await battery();
    await openAlerts(tester, c, TestNotifications());
    expect(find.byType(TextField), findsNothing);
    await editSoc(tester, '28');
    final other = find.byKey(const Key('alert-configure-low-temperature'));
    await tester.scrollUntilVisible(other, 120,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alert-low-soc')), findsNothing);
    expect(find.byKey(const Key('alert-low-temperature')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează alertele'));
    await tester.pumpAndSettle();
    expect(c.alertSettings.lowSoc, 28);
    expect(c.alertSettings.notifyLowSoc, true);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
