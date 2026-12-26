import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/service_access.dart';
import 'package:jbd_companion/service_page.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore;
import 'service_test.dart' show MemoryCredentials;

class ServiceTransport extends DemoTransport {
  ServiceTransport() : super(latency: Duration.zero);
  final commands = <List<int>>[];
  bool failRead = false;
  @override
  Future<JbdFrame> exchange(List<int> request) {
    commands.add([...request]);
    if (failRead && request[1] == 0xa5 && request[2] == 0xfa) {
      throw StateError('Citirea parametrilor nu a reușit.');
    }
    return super.exchange(request);
  }
}

Future<BmsController> battery(
    WidgetTester t, ServiceTransport transport) async {
  final c = BmsController(
      automaticPolling: false,
      store: MemoryStore(),
      service: ServiceAccess(store: MemoryCredentials()),
      demoTransportFactory: () => transport);
  await t.runAsync(() async {
    await c.initialize();
    await c.service.initialize();
    await c.connect('demo', 'Bateria atelier', simulated: true);
  });
  transport.commands.clear();
  addTearDown(c.dispose);
  return c;
}

Future<void> unlock(WidgetTester t, {String password = '000000'}) async {
  await t.enterText(find.widgetWithText(TextField, 'Parola Service'), password);
  await reveal(t, find.text('Deblochează'));
  final button =
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Deblochează'));
  await t.runAsync(() async {
    await (button.onPressed! as Future<void> Function())();
  });
  await t.pumpAndSettle();
}

Future<void> reveal(WidgetTester t, Finder target, {double delta = 180}) async {
  await t.scrollUntilVisible(target, delta,
      scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
      'Unlock reads editable parameters on the same Service route; locking hides them',
      (t) async {
    final transport = ServiceTransport();
    final c = await battery(t, transport);
    await t
        .pumpWidget(MaterialApp(theme: ronicTheme(), home: ServicePage(c: c)));
    await t.pumpAndSettle();
    expect(find.byType(ParameterPage), findsNothing);
    await unlock(t, password: '111111');
    expect(find.text('Parolă Service incorectă.'), findsOneWidget);
    expect(transport.commands, isEmpty);
    await unlock(t);
    expect(find.byType(ServicePage), findsOneWidget);
    expect(find.byType(ParameterPage), findsOneWidget);
    expect(find.text('Continuă'), findsNothing);
    expect(c.parameterValues.length, 32);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    final capacity = find.widgetWithText(TextField, 'Capacitate nominală');
    await reveal(t, capacity);
    expect(t.widget<TextField>(capacity).enabled, true);
    await t.enterText(capacity, '110');
    c.busy = true;
    await c.preferences();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(capacity).enabled, true);
    expect(t.widget<TextField>(capacity).controller!.text, '110');
    c.busy = false;
    await c.preferences();
    c.service.lock();
    await t.pumpAndSettle();
    expect(find.byType(ParameterPage), findsNothing);
    expect(find.text('Deblochează modul Service'), findsOneWidget);
    expect((c.store as MemoryStore).records, isEmpty);
    await unlock(t);
    await reveal(t, capacity);
    expect(t.widget<TextField>(capacity).controller!.text, '100.00');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Confirmed write and restoration stay in Service with verified values and backups',
      (t) async {
    final transport = ServiceTransport();
    final c = await battery(t, transport);
    final store = c.store as MemoryStore;
    await t
        .pumpWidget(MaterialApp(theme: ronicTheme(), home: ServicePage(c: c)));
    await t.pumpAndSettle();
    await unlock(t);
    final reason =
        find.widgetWithText(TextField, 'Motivul intervenției Service');
    final capacity = find.widgetWithText(TextField, 'Capacitate nominală');
    await reveal(t, capacity);
    await t.enterText(capacity, '110');
    await reveal(t, reason);
    await t.enterText(reason, 'Ajustare conform fișei bateriei');
    final acknowledged = find.byType(CheckboxListTile);
    await reveal(t, acknowledged);
    await t.tap(acknowledged);
    await t.pumpAndSettle();
    await t.tap(find.text('Revizuiește modificările'));
    await t.pumpAndSettle();
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.tap(find.text('Aplică modificările'));
    await t.pumpAndSettle();
    expect(find.byType(ServicePage), findsOneWidget);
    expect(find.byType(ParameterPage), findsOneWidget);
    expect(c.parameterValues[0], 11000);
    expect(store.records.values.single.status, 'verified');
    expect(store.snapshots.where((s) => s.kind == 'beforeWrite'), hasLength(1));
    expect(t.widget<CheckboxListTile>(acknowledged).value, false);
    await t.tap(find.byTooltip('Copii și restaurare'));
    await t.pumpAndSettle();
    await t.tap(find.text('Configurație inițială'));
    await t.pumpAndSettle();
    await reveal(t, capacity, delta: -180);
    expect(t.widget<TextField>(capacity).controller!.text, '100.00');
    await reveal(t, reason);
    await t.enterText(reason, 'Revenire la configurația inițială');
    await reveal(t, acknowledged);
    await t.tap(acknowledged);
    await t.pumpAndSettle();
    await t.tap(find.text('Revizuiește restaurarea'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aplică modificările'));
    await t.pumpAndSettle();
    expect(c.parameterValues[0], 10000);
    expect(store.records.values, hasLength(2));
    expect(store.records.values.last.status, 'verified');
    expect(find.byType(ParameterPage), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Failed Service read can retry without reentering the password',
      (t) async {
    final transport = ServiceTransport()..failRead = true;
    final c = await battery(t, transport);
    await t
        .pumpWidget(MaterialApp(theme: ronicTheme(), home: ServicePage(c: c)));
    await t.pumpAndSettle();
    await unlock(t);
    expect(c.service.unlocked, true);
    expect(find.byType(ParameterPage), findsNothing);
    expect(find.text('Citirea parametrilor nu a reușit.'), findsOneWidget);
    transport.failRead = false;
    await t.tap(find.text('Recitește parametrii'));
    await t.pumpAndSettle();
    expect(find.byType(ParameterPage), findsOneWidget);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Changing the Service password preserves the current parameter draft',
      (t) async {
    final transport = ServiceTransport();
    final c = await battery(t, transport);
    await t
        .pumpWidget(MaterialApp(theme: ronicTheme(), home: ServicePage(c: c)));
    await t.pumpAndSettle();
    await unlock(t);
    final capacity = find.widgetWithText(TextField, 'Capacitate nominală');
    await reveal(t, capacity);
    await t.enterText(capacity, '110');
    await reveal(t, find.text('Schimbă parola'), delta: -180);
    await t.tap(find.text('Schimbă parola'));
    await t.pumpAndSettle();
    await t.enterText(
        find.widgetWithText(TextField, 'Parola Service'), '000000');
    await t.enterText(
        find.widgetWithText(TextField, 'Parolă nouă · minimum 6 caractere'),
        '123456');
    await t.enterText(
        find.widgetWithText(TextField, 'Repetă parola nouă'), '123456');
    final button = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Salvează parola nouă'));
    await t.runAsync(() async {
      await (button.onPressed! as Future<void> Function())();
    });
    await t.pumpAndSettle();
    expect(find.byType(ServicePage), findsOneWidget);
    await reveal(t, capacity);
    expect(t.widget<TextField>(capacity).controller!.text, '110');
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    c.service.lock();
    await t.pumpAndSettle();
    await unlock(t, password: '123456');
    expect(find.byType(ParameterPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Changing the battery or its units disables the old Service form',
      (t) async {
    final transport = ServiceTransport();
    final c = await battery(t, transport);
    await t
        .pumpWidget(MaterialApp(theme: ronicTheme(), home: ServicePage(c: c)));
    await t.pumpAndSettle();
    await unlock(t);
    final original = c.selected;
    c.selected = SavedBattery('other', 'Altă baterie');
    await c.preferences();
    await t.pumpAndSettle();
    final capacity = find.widgetWithText(TextField, 'Capacitate nominală');
    await reveal(t, capacity);
    expect(t.widget<TextField>(capacity).enabled, false);
    final save = find.descendant(
        of: find.byKey(const Key('parameter-save-button')),
        matching: find.byWidgetPredicate((w) => w is FilledButton));
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    c.selected = original;
    c.sample = BatterySample.fromJson({...c.sample!.toJson(), 'fet': 131});
    await c.preferences();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(capacity).enabled, false);
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Service fits a small phone with text at 200% in ${brightness.name}',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final transport = ServiceTransport();
      final c = await battery(t, transport);
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness), home: ServicePage(c: c)));
      await t.pumpAndSettle();
      await unlock(t);
      await reveal(t, find.widgetWithText(TextField, 'Capacitate nominală'));
      expect(t.getRect(find.byKey(const Key('parameter-save-button'))).bottom,
          lessThanOrEqualTo(568 - 16));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
