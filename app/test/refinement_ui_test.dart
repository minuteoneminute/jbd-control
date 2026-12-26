import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/battery_notifications.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/fleet_page.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/smart_manager.dart' show MpptHistoryPage;
import 'package:jbd_companion/mppt_models.dart';
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;
import 'readability_ui_test.dart' show capture;

class TestNotifications extends BatteryNotifications {
  NotificationAccess status = NotificationAccess.allowed;
  int requests = 0, posts = 0, settings = 0;
  bool posted = true;
  String? target;
  @override
  Future<NotificationAccess> access({bool request = false}) async {
    if (request) requests++;
    return status;
  }

  @override
  Future<bool> test(String device, String name) async {
    posts++;
    target = device;
    return posted;
  }

  @override
  Future<void> openSettings() async {
    settings++;
  }
}

class FailingHistoryStore extends MemoryStore {
  bool fail = true;
  @override
  Future<List<BatterySample>> samples(String device, {int limit = 3000}) async {
    if (fail) throw StateError('Disk unavailable');
    return super.samples(device, limit: limit);
  }
}

class FailingMpptHistoryStore extends MemoryMpptStore {
  bool unavailable = true;
  int calls = 0;
  @override
  Future<List<MpptSample>> history(String device, {int limit = 1000}) async {
    calls++;
    if (unavailable) throw StateError('database unavailable');
    return super.history(device, limit: limit);
  }
}

class FailingFleet extends FleetController {
  int writes = 0;
  FailingFleet(super.primary) : super(automatic: false);
  @override
  Future<void> setMonitoring(String id, bool enabled) async {
    writes++;
    throw StateError('Bluetooth connection timeout');
  }
}

Future<BmsController> battery({MemoryStore? store}) async {
  final c =
      BmsController(store: store ?? MemoryStore(), automaticPolling: false);
  await c.initialize();
  c.batteries
      .addAll([SavedBattery('A', 'Garaj'), SavedBattery('B', 'Depozit')]);
  c.selected = c.batteries.first;
  return c;
}

Future<void> openAlerts(
    WidgetTester tester, BmsController c, TestNotifications n) async {
  await tester.pumpWidget(MaterialApp(
      theme: ronicTheme(),
      home: Builder(
          builder: (context) => Scaffold(
              body: TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              AlertSettingsPage(c: c, notifications: n))),
                  child: const Text('Deschide alertele'))))));
  await tester.tap(find.text('Deschide alertele'));
  await tester.pumpAndSettle();
}

Future<void> editSoc(WidgetTester tester, String value) async {
  final field = find.byKey(const Key('alert-low-soc'));
  if (field.evaluate().isEmpty) {
    final configure = find.byKey(const Key('alert-configure-soc'));
    await tester.scrollUntilVisible(configure, 180,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(configure);
    await tester.pumpAndSettle();
    await tester.tap(configure);
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(field, 180,
      scrollable: find.byType(Scrollable).first);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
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
  });

  test('Notification bridge checks access without prompting and isolates demo',
      () async {
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(BatteryNotifications.channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'alertStatus' => false,
        'requestAlertPermission' => true,
        'testAlert' => true,
        _ => null
      };
    });
    addTearDown(() => binding.defaultBinaryMessenger
        .setMockMethodCallHandler(BatteryNotifications.channel, null));
    final n = BatteryNotifications(supported: true);
    expect(await n.access(), NotificationAccess.blocked);
    expect(calls.map((c) => c.method), ['alertStatus']);
    expect(await n.access(request: true), NotificationAccess.allowed);
    expect(await n.test('A', 'Garaj'), true);
    expect((calls.last.arguments as Map)['device'], 'A');
    expect((calls.last.arguments as Map)['message'], contains('nu o alertă'));
    await n.openSettings();
    expect(calls.last.method, 'openAlertSettings');
    calls.clear();
    final demo = BatteryNotifications(simulated: true, supported: true);
    expect(await demo.access(request: true), NotificationAccess.simulated);
    expect(await demo.test('demo', 'Demo'), false);
    await demo.openSettings();
    expect(calls, isEmpty);
  });

  testWidgets(
      'Testing a notification preserves an unsaved draft and real alerts',
      (tester) async {
    final store = MemoryStore();
    final c = await battery(store: store);
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    expect(n.requests, 0);
    expect(find.text('Permise în Android'), findsOneWidget);
    await editSoc(tester, '27');
    final button = find.byKey(const Key('test-notification'));
    await tester.drag(find.byType(ListView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(n.requests, 1);
    expect(n.posts, 1);
    expect(n.target, 'A');
    expect(c.alertSettings.enabled, false);
    expect(c.alertSettings.lowSoc, 20);
    expect(c.activeAlerts, isEmpty);
    expect(
        store.logs.values
            .expand((e) => e)
            .where((e) => '${e['message']}'.contains('test')),
        isEmpty);
    await back(tester);
    expect(find.text('Modificări nesalvate'), findsOneWidget);
    await tester.tap(find.text('Continuă editarea'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('alert-low-soc')))
            .controller!
            .text,
        '27');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Blocked notifications offer Android settings and refresh on resume',
      (tester) async {
    final c = await battery();
    final n = TestNotifications()..status = NotificationAccess.blocked;
    await openAlerts(tester, c, n);
    expect(find.text('Blocate în Android'), findsOneWidget);
    final button = find.byKey(const Key('test-notification'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(n.posts, 0);
    final settings = find.text('Deschide setările Android');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(n.settings, 1);
    n.status = NotificationAccess.allowed;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Permise în Android'), findsOneWidget);
    expect(find.text('Deschide setările Android'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'A permission revoked while posting never reports a successful test',
      (tester) async {
    final c = await battery();
    final n = TestNotifications()..posted = false;
    await openAlerts(tester, c, n);
    final button = find.byKey(const Key('test-notification'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Blocate în Android'), findsOneWidget);
    expect(find.text('Test trimis. Verifică notificările telefonului.'),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Back leaves untouched or reverted alerts without confirmation',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await back(tester);
    expect(find.byType(AlertSettingsPage), findsNothing);
    await tester.tap(find.text('Deschide alertele'));
    await tester.pumpAndSettle();
    await editSoc(tester, '25');
    await editSoc(tester, '20');
    await back(tester);
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(find.text('Modificări nesalvate'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Discard leaves persisted alert values unchanged',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await editSoc(tester, '25');
    await back(tester);
    await tester.tap(find.text('Renunță'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(c.alertSettings.lowSoc, 20);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Save from the Back confirmation persists only the original battery',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await editSoc(tester, '25');
    await back(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsNothing);
    expect(c.alertSettings.lowSoc, 25);
    c.selected = c.batteries.last;
    expect(c.alertSettings.lowSoc, 20);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Validation failure keeps an unsaved alert draft open',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await editSoc(tester, '100');
    await back(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertSettingsPage), findsOneWidget);
    expect(find.textContaining('Introdu o valoare între'), findsOneWidget);
    expect(c.alertSettings.lowSoc, 20);
    await back(tester);
    expect(find.text('Modificări nesalvate'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Changing selected battery cannot redirect an existing alert draft',
      (tester) async {
    final c = await battery();
    final n = TestNotifications();
    await openAlerts(tester, c, n);
    await editSoc(tester, '25');
    c.selected = c.batteries.last;
    await back(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvează'));
    await tester.pumpAndSettle();
    expect(find.text('Bateria selectată s-a schimbat.'), findsOneWidget);
    expect(c.alertSettings.lowSoc, 20);
    c.selected = c.batteries.first;
    expect(c.alertSettings.lowSoc, 20);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  test('Disabled battery commands explain the actual prerequisite', () async {
    final c = await battery();
    expect(c.controlUnavailableReason, contains('Conectează bateria'));
    c.connected = true;
    expect(c.controlUnavailableReason, contains('citire recentă'));
    c.sample = reading(DateTime.now());
    expect(c.canControl, true);
    expect(c.controlUnavailableReason, isNull);
    c.busy = true;
    expect(c.controlUnavailableReason, contains('operației curente'));
    c.busy = false;
    c.sample = BatterySample.fromJson({...c.sample!.toJson(), 'fet': 0x43});
    expect(c.canControl, false);
    expect(
        c.controlUnavailableReason, contains('Bateria nu permite comenzile'));
    c.dispose();
  });

  testWidgets(
      'Battery history can recover saved samples outside the selected period',
      (tester) async {
    final store = MemoryStore();
    final c = await battery(store: store);
    await store.add(
        'A', reading(DateTime.now().subtract(const Duration(days: 3))));
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(body: HistoryPage(c: c, export: () {}))));
    await tester.pumpAndSettle();
    expect(
        find.text('Nu există măsurători în perioada aleasă'), findsOneWidget);
    await tester.tap(find.text('Schimbă perioada'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '7 zile'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chart-selected-value')), findsOneWidget);
    expect(find.text('Nu există măsurători în perioada aleasă'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
      'Failed history load offers retry without a raw exception snackbar',
      (tester) async {
    final store = FailingHistoryStore();
    final c = BmsController(store: store, automaticPolling: false)
      ..selected = SavedBattery('A', 'Garaj');
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(body: HistoryPage(c: c, export: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('Istoric indisponibil'), findsOneWidget);
    expect(find.text('Reîncearcă'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('Bad state:'), findsNothing);
    store.fail = false;
    await tester.tap(find.text('Reîncearcă'));
    await tester.pumpAndSettle();
    expect(find.text('Istoric indisponibil'), findsNothing);
    expect(find.text('Nu există încă măsurători'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('Controller history recovers older data by changing the period',
      (tester) async {
    final store = MemoryMpptStore();
    const device = SavedMppt('C', 'Solar', MpptFamily.solarLife);
    await store.save(
        'C',
        MpptSample(
            time: DateTime.now().subtract(const Duration(days: 3)),
            batteryVoltage: 13,
            chargeCurrent: 2,
            pvPower: 27));
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: MpptHistoryPage(device: device, store: store)));
    await tester.pumpAndSettle();
    expect(
        find.text('Nu există măsurători în perioada aleasă'), findsOneWidget);
    await tester.tap(find.text('Schimbă perioada'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '7 zile'));
    await tester.pumpAndSettle();
    expect(find.text('Nu există măsurători în perioada aleasă'), findsNothing);
    expect(find.text('Putere solară'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Controller history failure has retry and an explained empty export',
      (tester) async {
    final store = FailingMpptHistoryStore();
    const device = SavedMppt('C', 'Solar', MpptFamily.solarLife);
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: MpptHistoryPage(device: device, store: store)));
    await tester.pumpAndSettle();
    expect(find.text('Istoric indisponibil'), findsOneWidget);
    expect(find.textContaining('database unavailable'), findsNothing);
    store.unavailable = false;
    await tester.tap(find.text('Reîncearcă'));
    await tester.pumpAndSettle();
    expect(store.calls, 2);
    expect(find.text('Istoric indisponibil'), findsNothing);
    expect(find.text('Nu există încă măsurători'), findsOneWidget);
    final export = find.text('Exportă tot istoricul CSV');
    await tester.scrollUntilVisible(export, 180);
    await tester.pumpAndSettle();
    final exportButton = find
        .ancestor(
            of: export,
            matching: find.byWidgetPredicate((w) => w is TextButton))
        .first;
    expect(tester.widget<TextButton>(exportButton).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Fleet keeps technical data collapsed and errors in one friendly area',
      (tester) async {
    final c = await battery();
    c.connected = true;
    c.sample = reading(DateTime.now());
    c.error = 'Bad state: Bluetooth connection timeout';
    final fleet = FailingFleet(c);
    await tester.pumpWidget(
        MaterialApp(theme: ronicTheme(), home: FleetPage(fleet: fleet)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bad state:'), findsNothing);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('MAC'), findsNothing);
    expect(find.text('Tensiune'), findsNothing);
    final toggle = find.widgetWithText(SwitchListTile, 'Garaj');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(fleet.writes, 1);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('Bad state:'), findsNothing);
    final details = find.widgetWithText(ExpansionTile, 'Detalii').first;
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Tensiune'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    fleet.dispose();
    c.dispose();
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Alert test, unsaved dialog and fleet fit 320px at 200% in ${brightness.name}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      tester.view.padding = const FakeViewPadding(bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await battery();
      final n = TestNotifications();
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => RepaintBoundary(
                                  key: key,
                                  child: AlertSettingsPage(
                                      c: c, notifications: n)))),
                      child: const Text('Alerte'))))));
      await tester.tap(find.text('Alerte'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Salvează alertele');
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(568 - 24));
      final test = find.byKey(const Key('test-notification'));
      await tester.scrollUntilVisible(test, 100,
          scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(test);
      await tester.pumpAndSettle();
      expect(tester.getSize(test).height, greaterThanOrEqualTo(48));
      await capture(tester, key, 'refinement_alerts_${brightness.name}');
      await editSoc(tester, '25');
      await back(tester);
      expect(find.text('Modificări nesalvate'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Continuă editarea'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      c.connected = true;
      c.sample = reading(DateTime.now());
      final fleet = FleetController(c, automatic: false);
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: RepaintBoundary(key: key, child: FleetPage(fleet: fleet))));
      await tester.pumpAndSettle();
      final open =
          find.widgetWithText(OutlinedButton, 'Deschide bateria').first;
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'refinement_fleet_${brightness.name}');
      await tester.pumpWidget(const SizedBox());
      fleet.dispose();
      c.dispose();
    });
  }
}
