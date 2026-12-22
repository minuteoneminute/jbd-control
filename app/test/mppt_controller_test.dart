import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_store.dart';
import 'package:jbd_companion/mppt_transport.dart';

class MemoryMpptStore extends MpptStore {
  final rows = <String, List<MpptSample>>{};
  bool fail = false, failOpen = false;
  @override
  Future<void> open() async {
    if (failOpen) throw StateError('database unavailable');
  }

  @override
  Future<void> close() async {}
  @override
  Future<void> save(String device, MpptSample sample) async {
    if (fail) throw StateError('disk full');
    (rows[device] ??= []).add(sample);
  }

  @override
  Future<List<MpptSample>> history(String device, {int limit = 1000}) async =>
      rows[device] ?? [];
}

class FakeMpptTransport implements MpptTransport {
  int reads = 0;
  bool closed = false, fail = false;
  Completer<MpptSample>? pending;
  @override
  Map<String, Object?> get diagnostic => {'reads': reads};
  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<MpptSample> read() async {
    reads++;
    if (fail) throw TimeoutException('no response');
    return pending?.future ??
        MpptSample(
            time: DateTime.now(),
            batteryVoltage: 13,
            chargeCurrent: 2,
            pvPower: 28);
  }
}

class ControlledMpptTransport extends FakeMpptTransport
    implements MpptControlTransport {
  bool load = false, ignoresCommand = false;
  @override
  bool get canSwitchLoad => true;
  @override
  Future<void> switchLoad(bool enabled) async {
    if (!ignoresCommand) load = enabled;
  }

  @override
  Future<MpptSample> read() async => MpptSample(
      time: DateTime.now(),
      batteryVoltage: 13,
      chargeCurrent: 2,
      loadEnabled: load);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Failed GATT discovery remains available in exported diagnostics',
      () async {
    final s = MpptSession(
        const SavedMppt('A', 'A', MpptFamily.solarLife),
        (_) async => throw const MpptConnectionFailure('unsupported profile', {
              'services': ['abc']
            }),
        MemoryMpptStore(),
        () => 10);
    await s.start();
    expect(s.connected, false);
    expect(s.diagnostic['services'], ['abc']);
    expect(s.error, contains('unsupported profile'));
    s.dispose();
  });
  test('Unavailable history does not discard the saved device registry',
      () async {
    final first = MpptController(store: MemoryMpptStore());
    await first.initialize();
    await first.add(const SavedMppt('A', 'Existing', MpptFamily.solarLife));
    first.dispose();
    final restored = MpptController(store: MemoryMpptStore()..failOpen = true);
    await restored.initialize();
    expect(restored.sessions.single.device.id, 'A');
    await restored.add(const SavedMppt('B', 'New', MpptFamily.chargePro));
    final saved = (await SharedPreferences.getInstance())
        .getStringList('ronicMpptDevices')!;
    expect(saved.length, 2);
    restored.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'Load command success requires readback; acknowledgement alone is not success',
      () async {
    final transport = ControlledMpptTransport();
    final s = MpptSession(const SavedMppt('A', 'A', MpptFamily.solarLife),
        (_) async => transport, MemoryMpptStore(), () => 10);
    expect(() => s.switchLoad(true), throwsStateError);
    await s.start();
    await s.switchLoad(true);
    expect(s.sample!.loadEnabled, true);
    transport.ignoresCommand = true;
    await expectLater(s.switchLoad(false), throwsStateError);
    expect(s.sample!.loadEnabled, true);
    expect(s.error, contains('recitirea nu confirmă'));
    expect(s.canSwitchLoad, false);
    expect(transport.closed, true);
    s.dispose();
  });
  test(
      'Three families have independent sessions, stores and failures; no battery required',
      () async {
    final links = <String, FakeMpptTransport>{};
    final store = MemoryMpptStore();
    final c = MpptController(
        store: store, factory: (d) async => links[d.id] = FakeMpptTransport());
    await c.initialize();
    for (final family in MpptFamily.values) {
      await c.add(SavedMppt(family.name, family.label, family));
    }
    await Future.wait(c.sessions.map((s) => s.start()));
    expect(c.sessions.every((s) => s.fresh), true);
    expect(store.rows.length, 3);
    links['solarLife']!.fail = true;
    await c.sessions.first.tick(force: true);
    expect(c.sessions.first.fresh, false);
    expect(c.sessions.first.sample,
        isNotNull); // clearly stale, retained for context
    expect(c.sessions.last.fresh, true);
    expect(links['solarLife']!.closed, true);
    c.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'Concurrent refreshes coalesce and stopping during a read never publishes it',
      () async {
    final link = FakeMpptTransport()..pending = Completer<MpptSample>();
    final s = MpptSession(const SavedMppt('A', 'A', MpptFamily.chargePro),
        (_) async => link, MemoryMpptStore(), () => 10);
    final start = s.start();
    await Future<void>.delayed(Duration.zero);
    final another = s.tick(force: true);
    expect(link.reads, 1);
    final stop = s.stop();
    link.pending!
        .complete(MpptSample(time: DateTime.now(), batteryVoltage: 13));
    await Future.wait([start, another, stop]);
    expect(s.sample, isNull);
    expect(s.connected, false);
    expect(link.closed, true);
    s.dispose();
  });
  test(
      'Storage failures preserve live readings and links survive reload without auto-connect',
      () async {
    final store = MemoryMpptStore()..fail = true;
    var connects = 0;
    final c = MpptController(
        store: store,
        factory: (_) async {
          connects++;
          return FakeMpptTransport();
        });
    await c.initialize();
    final session =
        await c.add(const SavedMppt('A', 'Solar', MpptFamily.solarLife));
    await session.start();
    expect(session.fresh, true);
    expect(session.storageError, contains('disk full'));
    await c.update(session, session.device.copy(batteryId: 'BMS'));
    c.dispose();
    final restored = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async {
          connects++;
          return FakeMpptTransport();
        });
    await restored.initialize();
    expect(restored.sessions.single.device.batteryId, 'BMS');
    expect(restored.sessions.single.enabled, false);
    expect(connects, 1);
    restored.dispose();
    await Future<void>.delayed(Duration.zero);
  });
}
