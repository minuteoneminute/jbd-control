import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/battery_organization.dart';
import 'package:jbd_companion/connection_help.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/field_check.dart';
import 'package:jbd_companion/field_check_page.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'monitoring_test.dart' show reading;
import 'smart_manager_test.dart' show rootTab;
import 'readability_ui_test.dart' show capture;

class RetryFieldStore extends FieldCheckStore {
  bool fail = true;
  RetryFieldStore() : super(persistent: false);
  @override
  Future<void> save(Map<String, dynamic> session) async {
    if (fail) throw StateError('Storage unavailable');
    await super.save(session);
  }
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());
  testWidgets('A failed save can be retried without losing entered results',
      (t) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true
      ..selected = SavedBattery('A', 'Bateria A');
    final store = RetryFieldStore();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(), home: FieldCheckPage(c: c, store: store)));
    await t.pumpAndSettle();
    expect(find.text('Reîncearcă salvarea'), findsOneWidget);
    store.fail = false;
    await t.tap(find.text('Reîncearcă salvarea'));
    await t.pumpAndSettle();
    expect(find.text('Reîncearcă salvarea'), findsNothing);
    expect((await store.load()).single['results']['connection'], 'pending');
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets(
      'Export contains only this battery and never invents physical test results',
      (t) async {
    final root = await t
        .runAsync(() => Directory.systemTemp.createTemp('ronic_field_ui_'));
    addTearDown(() async {
      for (final entity in root!.listSync()) {
        await entity.delete();
      }
      await root.delete();
    });
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const shares = MethodChannel('dev.fluttercommunity.plus/share');
    Map<dynamic, dynamic>? sent;
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => root!.path);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(shares,
        (call) async {
      sent = call.arguments as Map;
      return 'test-share';
    });
    addTearDown(() {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
      binding.defaultBinaryMessenger.setMockMethodCallHandler(shares, null);
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true
      ..connected = true
      ..selected = SavedBattery('AA:BB:CC:DD:EE:FF', 'Bateria mea')
      ..sample = reading(DateTime.now(), soc: 23);
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: FieldCheckPage(c: c, store: FieldCheckStore(persistent: false))));
    await t.pumpAndSettle();
    final export = find.byKey(const Key('export-field-check'));
    await t.scrollUntilVisible(export, 300,
        scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(export);
    await t.pumpAndSettle();
    await t.tap(export);
    for (var i = 0; i < 40 && sent == null; i++) {
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(sent, isNotNull);
    final report = await t.runAsync(() async => jsonDecode(
        await File((sent!['paths'] as List).single as String)
            .readAsString()) as Map);
    expect(report!['device'], 'AA:BB:CC:DD:EE:FF');
    expect(report['results'].values, everyElement('pending'));
    expect(report['physicalValidation'], 'notPerformedByApplication');
    expect(report['manualReportStatus'], 'inProgress');
    expect((report['observations'] as List).any((r) => r['soc'] == 23), true);
    expect(jsonEncode(report), isNot(contains('"password"')));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets(
      'Devices search and location filters do not change the connected battery',
      (t) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true;
    c.batteries.addAll([
      SavedBattery('A', 'Autorulotă', location: 'București'),
      SavedBattery('B', 'Rezervă', location: 'Brașov', favorite: true)
    ]);
    c.selected = c.batteries.first;
    c.connected = true;
    c.sample = reading(DateTime.now());
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: c, mppt: m, batteryPage: (_, __) => const SizedBox())));
    await t.pumpAndSettle();
    await rootTab(t, 'Dispozitive');
    await t.enterText(find.byKey(const Key('battery-search')), 'brasov');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('saved-battery-A')), findsNothing);
    expect(find.byKey(const Key('saved-battery-B')), findsOneWidget);
    expect(c.selected!.id, 'A');
    await t.tap(find.byTooltip('Șterge căutarea'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('battery-location-filter')));
    await t.pumpAndSettle();
    await t.tap(find.text('București').last);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('saved-battery-A')), findsOneWidget);
    expect(find.byKey(const Key('saved-battery-B')), findsNothing);
    await t.enterText(find.byKey(const Key('battery-search')), 'brasov');
    await t.pumpAndSettle();
    expect(find.text('Nicio baterie găsită'), findsOneWidget);
    c.batteries.removeWhere((b) => b.id == 'B');
    await c.preferences();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('battery-search')), findsNothing);
    expect(find.byKey(const Key('battery-location-filter')), findsNothing);
    expect(find.byKey(const Key('saved-battery-A')), findsOneWidget);
    expect(c.selected!.id, 'A');
    expect(c.connected, true);
    await t.pumpWidget(const SizedBox());
    c.dispose();
    m.dispose();
  });
  testWidgets('Location filtering appears only when there are distinct groups',
      (t) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true;
    c.batteries.addAll([
      SavedBattery('A', 'A', location: 'Atelier'),
      SavedBattery('B', 'B', location: 'Atelier')
    ]);
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: c, mppt: m, batteryPage: (_, __) => const SizedBox())));
    await t.pumpAndSettle();
    await rootTab(t, 'Dispozitive');
    expect(find.byKey(const Key('battery-search')), findsOneWidget);
    expect(find.byKey(const Key('battery-location-filter')), findsNothing);
    c.batteries.last.location = '';
    await c.preferences();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('battery-location-filter')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    c.dispose();
    m.dispose();
  });
  for (final brightness in Brightness.values) {
    testWidgets('One battery stays compact at 200% text: $brightness',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = BmsController(store: MemoryStore(), automaticPolling: false)
        ..ready = true;
      c.selected = SavedBattery('A', 'Bateria din autorulotă',
          location: 'Brașov', favorite: true);
      c.batteries.add(c.selected!);
      final m = MpptController(store: MemoryMpptStore());
      await m.initialize();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              home: SmartManagerHome(
                  battery: c,
                  mppt: m,
                  batteryPage: (_, __) => const SizedBox()))));
      await t.pumpAndSettle();
      await rootTab(t, 'Dispozitive');
      expect(find.byKey(const Key('battery-search')), findsNothing);
      expect(find.byKey(const Key('battery-location-filter')), findsNothing);
      expect(find.byKey(const Key('saved-battery-A')), findsOneWidget);
      await capture(t, key, 'single_battery_${brightness.name}');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
      m.dispose();
    });
    testWidgets(
        'Organization and help remain usable at 320px with 200% text: $brightness',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = BmsController(store: MemoryStore(), automaticPolling: false)
        ..ready = true;
      final b = SavedBattery('A', 'Bateria din autorulotă');
      c.batteries.add(b);
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => organizeBattery(context, c, b),
                      child: const Text('Organizare'))))));
      await t.tap(find.text('Organizare'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('battery-location')), 'Atelier');
      t.testTextInput.hide();
      await t.pumpAndSettle();
      final favorite = find.byKey(const Key('battery-favorite'));
      await t.ensureVisible(favorite);
      await t.pumpAndSettle();
      await t.tap(favorite);
      await t.pumpAndSettle();
      final save = find.text('Salvează organizarea');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(b.location, 'Atelier');
      expect(b.favorite, true);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: const ConnectionHelpPage(
              detail: 'TimeoutException: debug',
              deviceSettingsEnabled: false)));
      await t.pumpAndSettle();
      expect(find.text('TimeoutException: debug'), findsNothing);
      await t.scrollUntilVisible(find.text('Detalii tehnice'), 150,
          scrollable: find.byType(Scrollable).first);
      final detailsCard = find.ancestor(
          of: find.text('Detalii tehnice'), matching: find.byType(Card));
      await Scrollable.ensureVisible(t.element(detailsCard), alignment: 1);
      await t.pumpAndSettle();
      await t.tap(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      expect(find.text('TimeoutException: debug'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
    testWidgets(
        'Field results stay manual, persist and never mix batteries: $brightness',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = BmsController(store: MemoryStore(), automaticPolling: false)
        ..ready = true
        ..connected = true;
      c.selected = SavedBattery('A', 'Bateria A');
      c.sample = reading(DateTime.now());
      final store = FieldCheckStore(persistent: false);
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              home: FieldCheckPage(c: c, store: store))));
      await t.pumpAndSettle();
      var report = (await store.load()).single;
      expect((report['results'] as Map).values, everyElement('pending'));
      expect(report['physicalValidation'], 'notPerformedByApplication');
      await capture(t, key, 'field_check_${brightness.name}');
      final field = find.byKey(const Key('field-result-connection'));
      await t.scrollUntilVisible(field, 140,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await t.tap(field);
      await t.pumpAndSettle();
      await t.tap(find.text('Funcționează').last);
      await t.pumpAndSettle();
      report = (await store.load()).single;
      expect(report['results']['connection'], 'passed');
      expect(report['manualReportStatus'], 'inProgress');
      c.selected = SavedBattery('B', 'Bateria B');
      c.sample = reading(DateTime.now(), soc: 99);
      await c.preferences();
      await t.pumpAndSettle();
      report = (await store.load()).single;
      expect((report['observations'] as List).where((r) => r['soc'] == 99),
          isEmpty);
      expect(
          t.widget<DropdownButtonFormField<String>>(field).onChanged, isNull);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
