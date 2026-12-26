import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/parameters.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/service_access.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;
import 'service_test.dart' show MemoryCredentials;

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await Directory('build/verification').create(recursive: true);
    await File('build/verification/navigation_$name.png')
        .writeAsBytes(png.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('RONIC welcome, Config and Control fit a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final c = BmsController(store: MemoryStore())..ready = true;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key, child: JbdApp(initialBatteryPage: true, controller: c)));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/ronic-logo.png'), key.currentContext!));
    await tester.pumpAndSettle();
    expect(find.text('Energia ta, sub control.'), findsOneWidget);
    expect(find.textContaining('Conectează bateria ta RONIC ENERGY'),
        findsOneWidget);
    expect(find.text('Bateria ta, mai clar.'), findsNothing);
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.destinations.cast<NavigationDestination>().map((d) => d.label),
        ['Baterie', 'Celule', 'Config', 'Control']);
    expect(tester.takeException(), isNull);
    final connect = tester.getRect(find.ancestor(
        of: find.text('Conectează bateria'),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton)));
    expect(connect.bottom,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(NavigationBar)).dy));
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    expect(find.text('Configurația bateriei'), findsOneWidget);
    expect(find.text('Mod Service'), findsOneWidget);
    expect(find.text('Parametri și protecții V12'), findsOneWidget);
    expect(find.text('Nicio baterie selectată'), findsOneWidget);
    expect(find.text('Smart Manager'), findsOneWidget);
    expect(
        tester.getTopLeft(find.text('Configurația bateriei')).dy,
        greaterThan(
            tester.getBottomLeft(find.text('Nicio baterie selectată')).dy));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    expect(find.text('Comenzi baterie'), findsOneWidget);
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Alerte'))
            .enabled,
        false);
    expect(find.text('Parametri și protecții V12'), findsNothing);
    expect(tester.takeException(), isNull);
    await capture(tester, key, 'control');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Control sections open and return without losing the selected tab',
      (tester) async {
    final c = BmsController(store: MemoryStore())..ready = true;
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    for (final section in {
      'Comenzi baterie': 'Încărcare',
      'Monitorizare': 'Panou cu mai multe baterii',
      'Rapoarte și date': 'Raport PDF RONIC',
      'Setări aplicație': 'Actualizări',
    }.entries) {
      await tester.scrollUntilVisible(find.text(section.key), 150,
          scrollable: find.byType(Scrollable).last);
      await Scrollable.ensureVisible(tester.element(find.text(section.key)),
          alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.text(section.key));
      await tester.pumpAndSettle();
      expect(find.text(section.value), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          3);
    }
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Alerts have their own Control menu and Android back returns to Control',
      (tester) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    c.selected = SavedBattery('AA:BB:CC:DD:EE:91', 'Bateria Garaj');
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Alerte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alerte'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsOneWidget);
    expect(find.text('Bateria Garaj'), findsOneWidget);
    final full = find.byKey(const Key('alert-full-charge'));
    await tester.scrollUntilVisible(full, 150,
        scrollable: find
            .descendant(
                of: find.byType(AlertSettingsPage),
                matching: find.byType(Scrollable))
            .first);
    expect(tester.widget<CheckboxListTile>(full).value, false);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3);
    await tester.ensureVisible(find.text('Monitorizare'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monitorizare'));
    await tester.pumpAndSettle();
    expect(find.text('Panou cu mai multe baterii'), findsOneWidget);
    expect(find.text('Alerte aplicație'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Command page reacts to loss of a current connection',
      (tester) async {
    final c = BmsController(store: MemoryStore())
      ..ready = true
      ..connected = true
      ..sample = reading(DateTime.now());
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comenzi baterie'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<SwitchListTile>(find.byType(SwitchListTile).first)
            .onChanged,
        isNotNull);
    c.connected = false;
    await c.preferences(reconnect: false);
    await tester.pumpAndSettle();
    for (final tile
        in tester.widgetList<SwitchListTile>(find.byType(SwitchListTile))) {
      expect(tile.onChanged, isNull);
    }
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Config reads without PIN; parameter editing needs Service unlock',
      (tester) async {
    final service = ServiceAccess(store: MemoryCredentials());
    final c = BmsController(
        store: MemoryStore(), service: service, automaticPolling: false);
    await tester.runAsync(() async {
      await c.initialize();
      await service.initialize();
      await c.connect('demo', 'RONIC demonstrativă', simulated: true);
      await c.setChemistry(Chemistry.lifepo4);
    });
    await tester.pumpWidget(JbdApp(initialBatteryPage: true, controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Config').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Parametri și protecții V12'));
    await tester.tap(find.text('Parametri și protecții V12'));
    await tester.pumpAndSettle();
    expect(find.byType(ParameterPage), findsOneWidget);
    expect(c.parameterValues.length, 32);
    expect(service.unlocked, false);
    final capacity = find.widgetWithText(TextField, 'Capacitate nominală');
    expect(tester.widget<TextField>(capacity).enabled, false);
    await tester.tap(find.text('Modifică în Service'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Parola Service'), '000000');
    final unlock = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Deblochează'));
    await tester.runAsync(() async {
      await (unlock.onPressed! as Future<void> Function())();
    });
    await tester.pumpAndSettle();
    expect(find.text('Continuă'), findsNothing);
    await tester.scrollUntilVisible(capacity, 180,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(capacity).enabled, true);
    service.lock();
    await tester.pumpAndSettle();
    expect(find.text('Deblochează modul Service'), findsOneWidget);
    expect(capacity, findsNothing);
    expect((c.store as MemoryStore).records, isEmpty);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
