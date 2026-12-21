import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/transport.dart';
import 'controller_test.dart' show MemoryStore, FailingStore;

class TrackedTransport extends DemoTransport {
  bool closed = false, inFlight = false;
  bool fail = false;
  final commands = <List<int>>[];
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    if (closed) throw StateError('Closed');
    if (inFlight) throw StateError('Overlapping requests on one battery');
    inFlight = true;
    commands.add([...request]);
    try {
      if (fail) throw StateError('Disconnected');
      return await super.exchange(request);
    } finally {
      inFlight = false;
    }
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

Future<void> settled(FleetController fleet) async {
  for (var i = 0; i < 100; i++) {
    if (fleet.sessions.values.every((s) => !s.busy)) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Sessions did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Concurrent batteries use independent read queues and isolate histories/failures',
      () async {
    final store = MemoryStore();
    final primary = BmsController(store: store);
    await primary.initialize();
    primary.batteries.addAll([SavedBattery('A', 'A'), SavedBattery('B', 'B')]);
    final transports = <String, TrackedTransport>{};
    final fleet = FleetController(primary,
        automatic: false,
        transportFactory: (id, _) async => transports[id] = TrackedTransport());
    try {
      await fleet.setMonitoring('A', true);
      await fleet.setMonitoring('B', true);
      await settled(fleet);
      expect(fleet.readings.where((r) => r.connected), hasLength(2));
      expect(store.rows['A'], hasLength(1));
      expect(store.rows['B'], hasLength(1));
      for (final t in transports.values) {
        expect(
            t.commands.every((r) => r[1] == 0xa5 && [3, 4, 5].contains(r[2])),
            true);
      }
      transports['A']!.fail = true;
      await fleet.sessions['A']!
          .tick(at: DateTime.now().add(const Duration(seconds: 11)));
      expect(fleet.sessions['A']!.connected, false);
      expect(fleet.sessions['B']!.connected, true);
      expect(fleet.sessions['A']!.sample, isNotNull);
      expect(fleet.sessions['A']!.fresh, false);
      await fleet.setMonitoring('B', false);
      expect(transports['B']!.closed, true);
      expect(fleet.sessions.containsKey('B'), false);
    } finally {
      fleet.dispose();
      primary.dispose();
    }
  });
  test('Control claims a MAC before connecting and never keeps a second owner',
      () async {
    final primary = BmsController(store: MemoryStore());
    await primary.initialize();
    primary.batteries.addAll([SavedBattery('A', 'A'), SavedBattery('B', 'B')]);
    final old = TrackedTransport();
    final fleet = FleetController(primary,
        automatic: false, transportFactory: (_, __) async => old);
    try {
      await fleet.setMonitoring('A', true);
      await settled(fleet);
      expect(old.closed, false);
      await primary.connect('A', 'A', simulated: true);
      expect(old.closed, true);
      expect(fleet.sessions.containsKey('A'), false);
      await fleet.reconcile();
      expect(fleet.sessions.containsKey('A'), false);
      expect(primary.connected, true);
    } finally {
      fleet.dispose();
      primary.dispose();
    }
  });
  test(
      'Closing a session during opening closes the late transport without recording data',
      () async {
    final created = Completer<BmsTransport>();
    final store = MemoryStore();
    final session = BatteryMonitorSession(
        battery: SavedBattery('A', 'A'),
        store: store,
        factory: (_, __) => created.future,
        interval: () => 10);
    final tick = session.tick();
    final closing = session.close();
    final transport = TrackedTransport();
    created.complete(transport);
    await closing;
    await tick;
    expect(transport.closed, true);
    expect(store.rows, isEmpty);
    session.dispose();
  });
  test('Storage errors do not tear down a working monitor connection',
      () async {
    final transport = TrackedTransport();
    final s = BatteryMonitorSession(
        battery: SavedBattery('A', 'A'),
        store: FailingStore(),
        factory: (_, __) async => transport,
        interval: () => 10);
    try {
      await s.tick();
      expect(s.connected, true);
      expect(s.error, contains('istoricul'));
      expect(transport.closed, false);
    } finally {
      await s.close();
      s.dispose();
    }
  });
}
