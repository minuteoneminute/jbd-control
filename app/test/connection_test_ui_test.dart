import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/connection_test.dart';
import 'package:jbd_companion/connection_test_page.dart';
import 'package:jbd_companion/connection_test_store.dart';
import 'package:jbd_companion/controller.dart';
import 'controller_test.dart' show MemoryStore;
import 'connection_test_test.dart' show target, jbd, legacy, TestReadLink;
import 'connection_diagnostic_test.dart' show DiagnosticLink;

class MemoryConnectionReports extends ConnectionTestStore {
  final reports = <String, String>{};
  @override
  Future<void> save(ConnectionTestReport report) async {
    reports[report.id] = report.encode();
  }

  @override
  Future<List<ConnectionTestReport>> load() async => reports.values
      .map((v) => ConnectionTestReport.fromJson(jsonDecode(v)))
      .toList()
      .reversed
      .toList();
}

Future<void> reveal(WidgetTester tester, Finder finder, double delta) async {
  await tester.scrollUntilVisible(finder, delta);
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  late Directory root;
  late ConnectionTestStore store;
  late BmsController c;
  final shares = <MethodCall>[];
  final screenCalls = <bool>[];
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const sharing = MethodChannel('dev.fluttercommunity.plus/share');
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('ronic_probe_ui_');
    store = MemoryConnectionReports();
    c = BmsController(store: MemoryStore(), automaticPolling: false);
    await c.initialize();
    shares.clear();
    screenCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('ro.localbms/monitor'),
            (call) async {
      if (call.method == 'diagnosticScreenOn') {
        screenCalls.add((call.arguments as Map)['enabled'] as bool);
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => root.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sharing, (call) async {
      shares.add(call);
      return 'test-share';
    });
  });
  tearDown(() async {
    c.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('ro.localbms/monitor'), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sharing, null);
    await root.delete(recursive: true);
  });

  Widget app(ConnectionTestRunner runner) => MaterialApp(
      theme: ronicTheme(),
      home: ConnectionTestPage(
          c: c,
          store: store,
          runner: runner,
          pickBattery: (_) async => target));

  testWidgets(
      'Full diagnostic can be enabled and exports observation coverage at narrow width',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final runner = ConnectionTestRunner(
        save: store.save,
        observationInterval: Duration.zero,
        observationCount: 2,
        factory: (_, options, log) =>
            DiagnosticLink(options, [legacy], currents: [5, -4]));
    await tester.pumpWidget(app(runner));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alege bateria pentru test'));
    await tester.pumpAndSettle();
    final full = find.byKey(const Key('connection-test-comprehensive'));
    await reveal(tester, full, 180);
    await tester.tap(full);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Pornește testul'), 180);
    await tester.tap(find.text('Pornește testul'));
    await tester.pumpAndSettle();
    expect(runner.report!.data['mode'], 'comprehensive');
    await reveal(tester, find.text('Încărcare: 1 citire'), 180);
    expect(find.text('Descărcare: 1 citire'), findsOneWidget);
    expect(find.text('Repaus: neobservat'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final exported = (await store.load()).single;
    expect(exported.data['observations'], hasLength(2));
    expect(exported.data['observationPlan']['status'], 'completed');
    expect(screenCalls, [true, false]);
    await tester.pumpWidget(const SizedBox());
    runner.dispose();
  });

  testWidgets(
      'Unknown battery can be selected, tested, saved and exported at large text sizes',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final runner = ConnectionTestRunner(
        save: store.save,
        factory: (_, options, log) => TestReadLink(options, [jbd]));
    await tester.pumpWidget(app(runner));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Pornește testul'), 180);
    final startButton = find
        .ancestor(
            of: find.text('Pornește testul'),
            matching: find.byWidgetPredicate((w) => w is FilledButton))
        .first;
    expect(tester.widget<FilledButton>(startButton).onPressed, isNull);
    await reveal(tester, find.text('Alege bateria pentru test'), -180);
    await tester.tap(find.text('Alege bateria pentru test'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Pornește testul'), 180);
    await tester.tap(find.text('Pornește testul'));
    await tester.pumpAndSettle();
    expect(find.text('Citire reușită'), findsOneWidget);
    expect(
        c.batteries, isEmpty); // A diagnostic is not yet a normal connection.
    expect(runner.report!.decodedParameters, hasLength(21));
    final identityDetails = find.text('Detalii identificare');
    await reveal(tester, identityDetails, 180);
    await tester.tap(identityDetails);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Identificator produs Bluetooth'), 180);
    expect(tester.takeException(), isNull);
    await reveal(tester, identityDetails, -180);
    await tester.tap(identityDetails);
    await tester.pumpAndSettle();
    final options = find.text('Funcții și opțiuni');
    await reveal(tester, options, 180);
    await tester.tap(options);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Comenzi pornire / oprire MOS'), 180);
    expect(find.textContaining('Testul nu comută încărcarea'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final export = find.text('Exportă raportul testului');
    await reveal(tester, export, 180);
    await tester.pumpAndSettle();
    final button = find
        .ancestor(
            of: export,
            matching: find.byWidgetPredicate((w) => w is FilledButton))
        .first;
    expect(tester.getRect(button).height, greaterThanOrEqualTo(48));
    await tester.tap(export);
    for (var i = 0; i < 30 && shares.isEmpty; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final file =
        File((shares.single.arguments['paths'] as List).single as String);
    late Map<String, dynamic> data;
    await tester.runAsync(() async {
      data = jsonDecode(await file.readAsString());
    });
    expect(data['type'], 'ronic.batteryConnectionTest');
    expect(data['parameters']['raw'], hasLength(32));
    expect(data['device']['id'], target.id);
    expect(data['identification']['bms']['firmware']['source'], 'JBD 0x03');
    expect(data['detectedOptions'], hasLength(10));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    runner.dispose();
  });
  testWidgets(
      'Android back stops an active test, closes its link and returns to the previous menu',
      (tester) async {
    c.selected = SavedBattery(target.id, target.name);
    final gate = Completer<void>();
    final links = <TestReadLink>[];
    final runner = ConnectionTestRunner(
        save: store.save,
        factory: (_, options, log) {
          final link =
              TestReadLink(options, [jbd], gate: options == null ? null : gate);
          links.add(link);
          return link;
        });
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => ConnectionTestPage(
                                c: c,
                                store: store,
                                runner: runner,
                                pickBattery: (_) async => target))),
                    child: const Text('Meniul anterior'))))));
    await tester.tap(find.text('Meniul anterior'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Pornește testul'), 180);
    await tester.tap(find.text('Pornește testul'));
    await tester.pump();
    expect(links, hasLength(2));
    expect(c.testingConnection, true);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Meniul anterior'), findsOneWidget);
    expect(links.every((l) => l.closed), true);
    expect(runner.report!.data['status'], 'cancelled');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    runner.dispose();
  });
  testWidgets(
      'Saved tests of unsaved batteries can be reopened after restart without Bluetooth',
      (tester) async {
    final runner = ConnectionTestRunner(
        save: store.save,
        factory: (_, options, log) => TestReadLink(options, [legacy]));
    await tester.runAsync(() async {
      await runner.start(target, 'test');
    });
    runner.dispose();
    var opens = 0;
    final restored = ConnectionTestRunner(
        save: store.save,
        factory: (_, options, log) {
          opens++;
          return TestReadLink(options, [legacy]);
        });
    await tester.pumpWidget(app(restored));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    await reveal(tester, find.text(target.name), 180);
    await tester.tap(find.text(target.name));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Model BMS: Neraportat'), 180);
    expect(find.text('Firmware BMS: Neraportat'), findsOneWidget);
    await reveal(tester, find.text('Exportă raportul testului'), 180);
    expect(find.text('Exportă raportul testului'), findsOneWidget);
    await reveal(tester, find.text('Conectează cu setările găsite'), 180);
    expect(find.text('Conectează cu setările găsite'), findsOneWidget);
    expect(opens, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    restored.dispose();
  });
}
