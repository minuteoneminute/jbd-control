import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/palette.dart';
import 'controller_test.dart' show MemoryStore;
import 'refinement_ui_test.dart' show editSoc;

void main() {
  testWidgets(
      'Alert thresholds and full-charge option save per battery with keyboard visible',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'batteries': jsonEncode([
        {'id': 'AA:BB:CC:DD:EE:12', 'name': 'Garaj'},
        {'id': 'AA:BB:CC:DD:EE:13', 'name': 'Depozit'}
      ]),
      'last': 'AA:BB:CC:DD:EE:12'
    });
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => AlertSettingsPage(c: c))),
                    child: const Text('Alerte'))))));
    await tester.tap(find.text('Alerte'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    final fullCharge = find.byKey(const Key('alert-full-charge'));
    await tester.ensureVisible(fullCharge);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(fullCharge).value, false);
    expect(tester.getSize(fullCharge).height, greaterThanOrEqualTo(48));
    await tester.tap(fullCharge);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(fullCharge).value, true);
    final cold = find.byKey(const Key('alert-low-temperature'));
    await editSoc(tester, '25');
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.pumpAndSettle();
    final configureCold =
        find.byKey(const Key('alert-configure-low-temperature'));
    await tester.scrollUntilVisible(configureCold, 120,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(configureCold);
    await tester.pumpAndSettle();
    await tester.ensureVisible(cold);
    await tester.enterText(cold, '3,5');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Salvează alertele');
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(800 - 280));
    expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(c.alertSettings.enabled, true);
    expect(c.alertSettings.fullCharge, true);
    expect(c.alertSettings.lowSoc, 25);
    expect(c.alertSettings.lowTemperature, 3.5);
    c.selected = c.batteries.last;
    expect(c.alertSettings.enabled, false);
    expect(c.alertSettings.fullCharge, false);
    expect(c.alertSettings.lowSoc, 20);
    expect(c.alertSettings.lowTemperature, 5);
    final restored =
        BmsController(store: MemoryStore(), automaticPolling: false);
    await restored.initialize();
    expect(restored.selected!.name, 'Garaj');
    expect(restored.alertSettings.enabled, true);
    expect(restored.alertSettings.fullCharge, true);
    expect(restored.alertSettings.lowSoc, 25);
    expect(restored.alertSettings.lowTemperature, 3.5);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    restored.dispose();
  });
}
