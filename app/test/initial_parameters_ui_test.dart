import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/config_snapshot.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/parameter_page.dart';
import 'package:jbd_companion/service_page.dart';
import 'controller_test.dart' show MemoryStore;
import 'service_ui_test.dart' show ServiceTransport, battery, reveal;
import 'readability_ui_test.dart' show capture;

Future<BmsController> prepared(WidgetTester t, ServiceTransport transport,
    {bool modified = false}) async {
  final c = await battery(t, transport);
  await t.runAsync(() async {
    await c.readParameters();
    await c.service.authenticate('000000');
    if (modified) {
      await c.saveParameters({...c.parameterValues, 0: 11000, 24: 6000});
    }
  });
  transport.commands.clear();
  return c;
}

Future<void> openService(WidgetTester t, BmsController c,
    {Brightness brightness = Brightness.dark, GlobalKey? imageKey}) async {
  Widget app = MaterialApp(
      theme: ronicTheme(brightness: brightness),
      home: Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => ServicePage(c: c))),
                  child: const Text('Deschide Service')))));
  if (imageKey != null) app = RepaintBoundary(key: imageKey, child: app);
  await t.pumpWidget(app);
  await t.tap(find.text('Deschide Service'));
  await t.pumpAndSettle();
}

Future<void> review(WidgetTester t) async {
  final reason = find.widgetWithText(TextField, 'Motivul intervenției Service');
  await reveal(t, reason);
  await t.enterText(reason, 'Intervenție verificată');
  final acknowledged = find.byType(CheckboxListTile);
  await reveal(t, acknowledged);
  if (!t.widget<CheckboxListTile>(acknowledged).value!) {
    await t.tap(acknowledged);
    await t.pumpAndSettle();
  }
  await t.tap(find.byKey(const Key('parameter-save-button')));
  await t.pumpAndSettle();
}

Future<void> editCapacity(WidgetTester t, String text) async {
  final field = find.byKey(const Key('parameter-0'));
  await reveal(t, field);
  await t.enterText(field, text);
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
      'Initial values stay immutable after individual reset, verified write, reread and reopening',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport, modified: true);
    final store = c.store as MemoryStore;
    final baseline = store.snapshots.singleWhere((s) => s.kind == 'initial');
    await openService(t, c);
    await reveal(t, find.byKey(const Key('parameter-0')));
    expect(find.text('Inițial: 100.00 Ah'), findsOneWidget);
    expect(
        t
            .widget<TextField>(find.byKey(const Key('parameter-0')))
            .controller!
            .text,
        '110.00');
    await t.tap(find.byKey(const Key('reset-parameter-0')));
    await t.pumpAndSettle();
    expect(
        t
            .widget<TextField>(find.byKey(const Key('parameter-0')))
            .controller!
            .text,
        '100.00');
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await review(t);
    expect(find.text('Actuală\n110.00 Ah'), findsOneWidget);
    expect(find.text('Nouă\n100.00 Ah'), findsOneWidget);
    await t.tap(find.text('Aplică modificările'));
    await t.pumpAndSettle();
    expect(c.parameterValues[0], 10000);
    expect(c.parameterValues[24], 6000);
    expect(store.snapshots.singleWhere((s) => s.kind == 'initial'),
        same(baseline));
    expect(baseline.values[24], 5000);
    await t.tap(find.byTooltip('Recitește configurația'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('Deschide Service'));
    await t.pumpAndSettle();
    await reveal(t, find.byKey(const Key('parameter-0')));
    expect(find.text('Inițial: 100.00 Ah'), findsOneWidget);
    expect(store.snapshots.where((s) => s.kind == 'initial'), hasLength(1));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Load all initial values prepares the form and canceling review never writes',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport, modified: true);
    await openService(t, c);
    final reset = find.byKey(const Key('parameter-reset-initial'));
    await reveal(t, reset);
    await t.tap(reset);
    await t.pumpAndSettle();
    expect(find.text('2 parametri modificați'), findsOneWidget);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await review(t);
    expect(find.text('Supracurent încărcare'), findsOneWidget);
    await t.tap(find.text('Renunță'));
    await t.pumpAndSettle();
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.tap(find.byKey(const Key('parameter-save-button')));
    await t.pumpAndSettle();
    await t.tap(find.text('Aplică modificările'));
    await t.pumpAndSettle();
    expect(c.parameterValues[0], 10000);
    expect(c.parameterValues[24], 5000);
    expect((c.store as MemoryStore).snapshots.where((s) => s.kind == 'initial'),
        hasLength(1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Back protects a Service draft; reverting the value clears the change count',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport);
    await openService(t, c);
    await editCapacity(t, '115');
    expect(find.text('1 parametru modificat'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Modificări nesalvate'), findsOneWidget);
    await t.tap(find.text('Continuă editarea'));
    await t.pumpAndSettle();
    expect(
        t
            .widget<TextField>(find.byKey(const Key('parameter-0')))
            .controller!
            .text,
        '115');
    await editCapacity(t, '100.0');
    expect(find.byKey(const Key('parameter-change-count')), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(ParameterPage), findsNothing);
    expect(find.text('Modificări nesalvate'), findsNothing);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Rereading asks before discarding and keeps the initial reference',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport);
    await openService(t, c);
    await editCapacity(t, '115');
    transport.commands.clear();
    await t.tap(find.byTooltip('Recitește configurația'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continuă editarea'));
    await t.pumpAndSettle();
    expect(transport.commands, isEmpty);
    expect(
        t
            .widget<TextField>(find.byKey(const Key('parameter-0')))
            .controller!
            .text,
        '115');
    await t.tap(find.byTooltip('Recitește configurația'));
    await t.pumpAndSettle();
    await t.tap(find.text('Renunță'));
    await t.pumpAndSettle();
    expect(
        t
            .widget<TextField>(find.byKey(const Key('parameter-0')))
            .controller!
            .text,
        '100.00');
    expect(find.text('Inițial: 100.00 Ah'), findsOneWidget);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Incompatible initial metadata is not shown as a default and cannot be loaded',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport);
    final store = c.store as MemoryStore;
    final s = store.snapshots.single;
    store.snapshots[0] = ConfigSnapshot(
        id: s.id,
        device: s.device,
        model: 'Alt BMS',
        cellCount: s.cellCount,
        chemistry: s.chemistry,
        kind: s.kind,
        time: s.time,
        values: {...s.values, 0: 9000});
    await openService(t, c);
    expect(find.byKey(const Key('parameter-reset-initial')), findsNothing);
    await reveal(t, find.byKey(const Key('parameter-0')));
    expect(find.textContaining('Inițial:'), findsNothing);
    expect(find.byKey(const Key('reset-parameter-0')), findsNothing);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Read-only parameters show the initial reference without a Service unlock',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport, modified: true);
    c.service.lock();
    await t.pumpWidget(
        MaterialApp(theme: ronicTheme(), home: ParameterPage(c: c)));
    await t.pumpAndSettle();
    await reveal(t, find.byKey(const Key('parameter-0')));
    expect(find.text('Inițial: 100.00 Ah'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('parameter-0'))).enabled,
        false);
    expect(find.byKey(const Key('parameter-reset-initial')), findsNothing);
    expect(find.byKey(const Key('reset-parameter-0')), findsNothing);
    expect(c.service.unlocked, false);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Invalid value reopens its category and shows the error without writing',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport);
    await openService(t, c);
    final category = find.byKey(const Key('parameter-group-temperature'));
    await reveal(t, category);
    await t.tap(find.text('Temperaturi'));
    await t.pumpAndSettle();
    final field = find.byKey(const Key('parameter-8'));
    await reveal(t, field);
    await t.enterText(field, '200');
    await reveal(t, category, delta: -180);
    await t.tap(find.text('Temperaturi'));
    await t.pumpAndSettle();
    await review(t);
    expect(find.text('Confirmă modificările'), findsNothing);
    expect(t.widget<TextField>(field).decoration!.errorText, isNotNull);
    expect(t.widget<TextField>(field).focusNode!.hasFocus, true);
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Changing the battery while reviewing never writes the old draft to the new battery',
      (t) async {
    final transport = ServiceTransport();
    final c = await prepared(t, transport);
    await openService(t, c);
    await editCapacity(t, '115');
    await review(t);
    c.selected = SavedBattery('other', 'Altă baterie');
    await c.preferences();
    await t.pumpAndSettle();
    await t.tap(find.text('Aplică modificările'));
    await t.pumpAndSettle();
    expect(transport.commands.any((r) => r[1] == 0x5a), false);
    expect((c.store as MemoryStore).records, isEmpty);
    expect(find.byType(ParameterPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Initial reference and review fit 320px with 200% text in ${brightness.name}',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final transport = ServiceTransport();
      final c = await prepared(t, transport);
      final key = GlobalKey();
      await openService(t, c, brightness: brightness, imageKey: key);
      await editCapacity(t, '115');
      expect(t.getRect(find.byKey(const Key('parameter-save-button'))).bottom,
          lessThanOrEqualTo(568 - 16));
      await capture(t, key, 'service_initial_${brightness.name}');
      await review(t);
      expect(find.text('Confirmă modificările'), findsOneWidget);
      await capture(t, key, 'service_review_${brightness.name}');
      expect(t.takeException(), isNull);
      await t.tap(find.text('Renunță'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
    });
  }
}
