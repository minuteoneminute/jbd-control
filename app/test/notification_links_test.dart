import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/manager_navigation.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/notification_links.dart';
import 'package:jbd_companion/notification_page.dart';
import 'package:jbd_companion/smart_manager.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/service_access.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'monitoring_test.dart' show reading;

Map<String, dynamic> payload(String id, String device, {String kind = 'soc'}) =>
    {
      'id': id,
      'device': device,
      'kind': kind,
      'title': 'Alertă $device',
      'message': 'Nivel scăzut · $device',
      'time': DateTime.now().millisecondsSinceEpoch
    };
Future<void> tapNotification(Map<String, dynamic> value) async {
  final done = Completer<void>();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
          NotificationLinks.channel.name,
          const StandardMethodCodec()
              .encodeMethodCall(MethodCall('openAlert', value)),
          (_) => done.complete());
  await done.future;
}

class LockedDraftService extends ServiceAccess {
  @override
  bool get unlocked => true;
}

class AlertNavigationController extends BmsController {
  final connections = <String>[];
  BatteryConnectionOptions? lastOptions;
  bool failConnection = false;
  AlertNavigationController({super.service})
      : super(store: MemoryStore(), automaticPolling: false);
  @override
  Future<void> connect(String id, String name,
      {bool simulated = false,
      bool retry = false,
      BatteryConnectionOptions? connectionOptions}) async {
    connections.add(id);
    lastOptions = connectionOptions;
    if (failConnection) throw StateError('Test connection failure');
    selected = batteries.firstWhere((b) => b.id == id);
    connected = true;
    sample = reading(DateTime.now(), soc: 51);
    await preferences();
  }
}

Future<void> pressView(WidgetTester t) async {
  final button = find.byKey(const Key('notification-view'));
  await t.scrollUntilVisible(button, 100,
      scrollable: find.byType(Scrollable).first);
  await Scrollable.ensureVisible(t.element(button), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final acks = <String>[];
  Map<String, dynamic>? initial;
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
    initial = null;
    acks.clear();
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(NotificationLinks.channel, (call) async {
      if (call.method == 'pendingAlert') return initial;
      if (call.method == 'ackAlert') acks.add(call.arguments['id']);
      return null;
    });
  });
  tearDown(() {
    binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(NotificationLinks.channel, null);
  });
  test('Invalid links are ignored; known alert kinds keep device identity', () {
    expect(BatteryNotificationTarget.parse(payload('1', 'A'))!.device, 'A');
    expect(
        BatteryNotificationTarget.parse(payload('1', 'B', kind: 'test'))!.kind,
        'test');
    expect(
        BatteryNotificationTarget.parse({...payload('1', 'A'), 'device': ''}),
        isNull);
    expect(BatteryNotificationTarget.parse(payload('1', 'A', kind: 'writeMos')),
        isNull);
    expect(
        BatteryNotificationTarget.parse(
            {...payload('1', 'A'), 'time': 'wrong'}),
        isNull);
  });
  test(
      'Cold delivery and warm taps are queued and deduplicated until acknowledged',
      () async {
    initial = payload('1', 'A');
    final links = NotificationLinks(supported: true);
    await links.start();
    await links.start();
    expect(links.pending!.device, 'A');
    await tapNotification(payload('1', 'A'));
    await tapNotification(payload('2', 'B', kind: 'temperature'));
    await links.handled(links.pending!);
    expect(links.pending!.device, 'B');
    await links.handled(links.pending!);
    expect(links.pending, isNull);
    expect(acks, ['1', '2']);
    links.dispose();
  });
  testWidgets(
      'Cold alert waits for workspace initialization and never switches the connected battery',
      (t) async {
    final store = MemoryStore();
    await store.add('A', reading(DateTime.now(), soc: 7));
    final c = BmsController(store: store, automaticPolling: false)
      ..selected = SavedBattery('B', 'Bateria B')
      ..connected = true
      ..sample = reading(DateTime.now(), soc: 99);
    c.batteries.addAll([SavedBattery('A', 'Bateria A'), c.selected!]);
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    initial = payload('cold', 'A');
    final links = NotificationLinks(supported: true);
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: c,
            mppt: m,
            notificationLinks: links,
            batteryPage: (_, __) => const SizedBox())));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(BatteryNotificationPage), findsNothing);
    c.ready = true;
    await c.preferences();
    await t.pumpAndSettle();
    expect(find.byType(BatteryNotificationPage), findsOneWidget);
    expect(find.text('Bateria A'), findsOneWidget);
    expect(find.text('7%'), findsOneWidget);
    expect(find.text('99%'), findsNothing);
    expect(c.selected!.id, 'B');
    expect(acks, ['cold']);
    await t.pumpWidget(const SizedBox());
    links.dispose();
    c.dispose();
    m.dispose();
  });
  testWidgets(
      'Warm tap preserves the previous draft route and does not unlock Service',
      (t) async {
    await binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => binding.setSurfaceSize(null));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true;
    c.selected = SavedBattery('A', 'Bateria A');
    c.batteries.add(c.selected!);
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    final links = NotificationLinks(supported: true);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        theme: ronicTheme(),
        home: SmartManagerHome(
            battery: c,
            mppt: m,
            notificationLinks: links,
            batteryPage: (_, __) => const SizedBox())));
    await t.pumpAndSettle();
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
            body: TextField(
                key: Key('draft'),
                decoration: InputDecoration(labelText: 'Valoare în curs')))));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('draft')), '123.45');
    await tapNotification(payload('warm', 'A'));
    await t.pumpAndSettle();
    expect(find.byType(BatteryNotificationPage), findsOneWidget);
    expect(c.service.unlocked, false);
    await pressView(t);
    expect(find.text('Revii la pagina bateriei?'), findsOneWidget);
    await t.tap(find.text('Renunță'));
    await t.pumpAndSettle();
    expect(find.byType(BatteryNotificationPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('123.45'), findsOneWidget);
    await tapNotification(payload('warm-again', 'A'));
    await t.pumpAndSettle();
    await pressView(t);
    await t.tap(find.text('Deschide bateria'));
    await t.pumpAndSettle();
    expect(find.byType(BatteryNotificationPage), findsNothing);
    expect(find.byKey(const Key('draft')), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(c.selected!.id, 'A');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    links.dispose();
    c.dispose();
    m.dispose();
  });
  for (final scenario in ['same', 'offline', 'switch', 'failure', 'blocked']) {
    testWidgets('View opens exactly the requested workspace safely: $scenario',
        (t) async {
      final c = AlertNavigationController(
          service: scenario == 'blocked' ? LockedDraftService() : null)
        ..ready = true
        ..connected = scenario != 'offline'
        ..failConnection = scenario == 'failure';
      const options = BatteryConnectionOptions(
          ConnectionProtocol.bmsMonitoring10,
          preferResponse: true);
      final a = SavedBattery('A', 'Bateria A', connectionOptions: options);
      final b = SavedBattery('B', 'Bateria B');
      c.batteries.addAll([a, b]);
      c.selected = scenario == 'same' ? a : b;
      if (c.connected) c.sample = reading(DateTime.now(), soc: 99);
      await c.store.add('A', reading(DateTime.now(), soc: 7));
      final m = MpptController(store: MemoryMpptStore());
      await m.initialize();
      initial = payload('view-$scenario', 'A');
      final links = NotificationLinks(supported: true);
      final opened = <ManagerBatterySection>[];
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(),
          home: SmartManagerHome(
              battery: c,
              mppt: m,
              notificationLinks: links,
              onBatterySection: opened.add,
              batteryPage: (c, _) => Text('Ecran complet ${c.selected?.id}',
                  key: const Key('workspace')))));
      await t.pumpAndSettle();
      expect(find.byType(BatteryNotificationPage), findsOneWidget);
      if (scenario == 'blocked') {
        expect(
            t
                .widget<FilledButton>(
                    find.byKey(const Key('notification-view')))
                .onPressed,
            isNull);
      } else {
        await pressView(t);
        expect(find.text('Revii la pagina bateriei?'), findsNothing);
        if (scenario == 'switch' || scenario == 'failure') {
          expect(find.text('Schimbă bateria conectată?'), findsOneWidget);
          expect(c.connections, isEmpty);
          await t.tap(find.text('Conectează').last);
          await t.pumpAndSettle();
          expect(c.connections, ['A']);
          expect(c.lastOptions, options);
        }
      }
      if (scenario == 'blocked' || scenario == 'failure') {
        expect(opened, isEmpty);
        expect(find.byType(BatteryNotificationPage), findsOneWidget);
        expect(find.byKey(const Key('workspace')), findsNothing);
      } else {
        expect(opened, [ManagerBatterySection.information]);
        expect(find.byType(BatteryNotificationPage), findsNothing);
        expect(find.text('Ecran complet A'), findsOneWidget);
        expect(c.selected!.id, 'A');
        if (scenario != 'switch') expect(c.connections, isEmpty);
        if (scenario == 'offline') {
          expect(c.connected, false);
          expect(c.sample!.soc, 7);
        }
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      links.dispose();
      c.dispose();
      m.dispose();
    });
  }
  testWidgets(
      'Other-battery alert cannot change connections while Service is unlocked',
      (t) async {
    final c = BmsController(
        store: MemoryStore(),
        service: LockedDraftService(),
        automaticPolling: false)
      ..ready = true;
    c.selected = SavedBattery('B', 'Bateria B');
    c.batteries.addAll([SavedBattery('A', 'Bateria A'), c.selected!]);
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: BatteryNotificationPage(
            c: c,
            target: BatteryNotificationTarget.parse(payload('x', 'A'))!)));
    await t.pumpAndSettle();
    final button = find.byKey(const Key('notification-connect'));
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.text('Închide modul Service înainte de a schimba bateria.'),
        findsOneWidget);
    expect(c.selected!.id, 'B');
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets('Switching batteries requires confirmation and can be cancelled',
      (t) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true
      ..connected = true
      ..selected = SavedBattery('B', 'Bateria B');
    c.batteries.addAll([SavedBattery('A', 'Bateria A'), c.selected!]);
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: BatteryNotificationPage(
            c: c,
            target: BatteryNotificationTarget.parse(payload('switch', 'A'))!)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notification-connect')));
    await t.pumpAndSettle();
    expect(find.text('Schimbă bateria conectată?'), findsOneWidget);
    await t.tap(find.text('Renunță'));
    await t.pumpAndSettle();
    expect(c.selected!.id, 'B');
    expect(c.connected, true);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
  for (final brightness in Brightness.values) {
    testWidgets(
        'Removed battery alerts stay read-only and fit 200% text: $brightness',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = BmsController(store: MemoryStore(), automaticPolling: false)
        ..ready = true
        ..connected = true
        ..selected = SavedBattery('B', 'Bateria B')
        ..sample = reading(DateTime.now(), soc: 99);
      c.batteries.add(c.selected!);
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: BatteryNotificationPage(
              c: c,
              target:
                  BatteryNotificationTarget.parse(payload('removed', 'A'))!)));
      await t.pumpAndSettle();
      expect(find.text('Baterie eliminată'), findsOneWidget);
      expect(find.text('99%'), findsNothing);
      await t.scrollUntilVisible(find.text('Detalii tehnice'), 180,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      await t.tap(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('notification-connect')), findsNothing);
      expect(c.selected!.id, 'B');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
