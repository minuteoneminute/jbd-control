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

class IdentifiedFakeMpptTransport extends FakeMpptTransport
    implements IdentifiedMpptTransport {
  @override
  final MpptFamily family;
  IdentifiedFakeMpptTransport(this.family);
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

class ObservedMpptTransport extends FakeMpptTransport
    implements MpptConnectionEvents {
  final events = StreamController<void>.broadcast(sync: true);
  bool linkUp = true;
  Completer<void>? closing;
  Future<void>? _closeOperation;
  @override
  bool get isConnected => linkUp && !closed;
  @override
  Stream<void> get disconnected => events.stream;
  void loseLink() {
    linkUp = false;
    events.add(null);
  }

  @override
  Future<void> close() => _closeOperation ??= _close();
  Future<void> _close() async {
    if (pending != null && !pending!.isCompleted) {
      pending!.completeError(StateError('link lost'));
    }
    await closing?.future;
    await super.close();
    await events.close();
  }
}

class ObservedControlledMpptTransport extends ObservedMpptTransport
    implements MpptControlTransport {
  @override
  bool get canSwitchLoad => true;
  @override
  Future<void> switchLoad(bool enabled) async {}
  @override
  Future<MpptSample> read() async {
    final sample = await super.read();
    return MpptSample(
        time: sample.time,
        batteryVoltage: sample.batteryVoltage,
        chargeCurrent: sample.chargeCurrent,
        loadEnabled: false);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'A shared SolarLife LOAD register never enables commands on WIN models without terminals',
      () async {
    for (final model in [MpptModel.win40100K, MpptModel.win60100K]) {
      SharedPreferences.setMockInitialValues({});
      final transport = ControlledMpptTransport();
      final c = MpptController(
          store: MemoryMpptStore(), factory: (_) async => transport);
      await c.initialize();
      final s = await c
          .add(SavedMppt('M', 'Roof', MpptFamily.solarLife, model: model));
      await s.start();
      expect(s.fresh, true);
      expect(s.sample!.loadEnabled, false);
      expect(s.canSwitchLoad, false);
      expect(() => s.switchLoad(true), throwsStateError);
      expect(transport.load, false);
      c.dispose();
      final restored = MpptController(store: MemoryMpptStore());
      await restored.initialize();
      expect(restored.sessions.single.device.model, model);
      expect(restored.sessions.single.device.loadOutputAbsent, true);
      restored.dispose();
      await Future<void>.delayed(Duration.zero);
    }
  });
  test(
      'Automatic family is saved only after valid telemetry, then reused on restart',
      () async {
    var fail = true;
    final c = MpptController(
        store: MemoryMpptStore(),
        factory: (_) async =>
            IdentifiedFakeMpptTransport(MpptFamily.chargePro)..fail = fail);
    await c.initialize();
    final s = await c.add(const SavedMppt('M', 'Generic', MpptFamily.solarLife,
        autoDetect: true));
    await s.start();
    expect(s.device.autoDetect, true);
    expect(s.connected, false);
    fail = false;
    await s.start();
    expect(s.device.family, MpptFamily.chargePro);
    expect(s.device.autoDetect, false);
    expect(s.fresh, true);
    c.dispose();
    final restored = MpptController(store: MemoryMpptStore());
    await restored.initialize();
    expect(restored.sessions.single.device.family, MpptFamily.chargePro);
    expect(restored.sessions.single.device.autoDetect, false);
    expect(restored.sessions.single.enabled, false);
    restored.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'A pending automatic profile can be selected manually without losing its alias or battery association',
      () async {
    final c = MpptController(store: MemoryMpptStore());
    await c.initialize();
    final pending = await c.add(const SavedMppt(
        'M', 'My roof', MpptFamily.solarLife,
        autoDetect: true, batteryId: 'B'));
    final manual =
        await c.add(const SavedMppt('M', 'Generic', MpptFamily.chargePro));
    expect(manual, same(pending));
    expect(manual.device.name, 'My roof');
    expect(manual.device.batteryId, 'B');
    expect(manual.device.family, MpptFamily.chargePro);
    expect(manual.device.autoDetect, false);
    final again = await c.add(const SavedMppt(
        'M', 'Generic', MpptFamily.solarLife,
        autoDetect: true));
    expect(again.device.family, MpptFamily.chargePro);
    expect(again.device.autoDetect, false);
    c.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'Profile persistence failure preserves live data and retries saving on a later read',
      () async {
    var saves = 0;
    final s = MpptSession(
        const SavedMppt('M', 'Roof', MpptFamily.solarLife, autoDetect: true),
        (_) async => IdentifiedFakeMpptTransport(MpptFamily.chargerConnect),
        MemoryMpptStore(),
        () => 10, onIdentified: () async {
      if (++saves == 1) throw StateError('preferences unavailable');
    });
    await s.start();
    expect(s.fresh, true);
    expect(s.device.family, MpptFamily.chargerConnect);
    expect(s.identityStorageError, contains('preferences unavailable'));
    await s.tick(force: true);
    expect(saves, 2);
    expect(s.identityStorageError, isEmpty);
    await s.stop();
    s.dispose();
  });
  test('An unidentifiable automatic transport never reports a confirmed family',
      () async {
    final s = MpptSession(
        const SavedMppt('M', 'Roof', MpptFamily.solarLife, autoDetect: true),
        (_) async => FakeMpptTransport(),
        MemoryMpptStore(),
        () => 10);
    await s.start();
    expect(s.device.autoDetect, true);
    expect(s.connected, false);
    expect(s.sample, isNull);
    expect(s.error, contains('nu a confirmat familia'));
    await s.stop();
    s.dispose();
  });
  test(
      'Retry backoff overrides a long polling interval without reconnecting early',
      () async {
    var now = DateTime.utc(2026, 12, 22);
    var attempts = 0;
    final s =
        MpptSession(const SavedMppt('A', 'A', MpptFamily.solarLife), (_) async {
      attempts++;
      return FakeMpptTransport()..fail = true;
    }, MemoryMpptStore(), () => 180, clock: () => now);
    await s.start();
    expect(attempts, 1);
    now = now.add(const Duration(seconds: 9));
    await s.tick();
    expect(attempts, 1);
    now = now.add(const Duration(seconds: 1));
    await s.tick();
    expect(attempts, 2);
    now = now.add(const Duration(seconds: 19));
    await s.tick();
    expect(attempts, 2);
    now = now.add(const Duration(seconds: 1));
    await s.tick();
    expect(attempts, 3);
    await s.stop();
    s.dispose();
  });
  test(
      'Disconnect invalidates freshness immediately at a 180 second polling interval',
      () async {
    final link = ObservedControlledMpptTransport();
    final s = MpptSession(const SavedMppt('A', 'A', MpptFamily.solarLife),
        (_) async => link, MemoryMpptStore(), () => 180);
    await s.start();
    final previous = s.sample;
    expect(s.fresh, true);
    expect(s.canSwitchLoad, true);
    link.loseLink();
    expect(s.connected, false);
    expect(s.fresh, false);
    expect(s.canSwitchLoad, false);
    expect(s.sample, same(previous));
    expect(s.error, contains('deconectat'));
    await s.stop();
    expect(link.closed, true);
    s.dispose();
  });
  test(
      'Reconnect waits for old link cleanup; stopped sessions do not reconnect',
      () async {
    final first = ObservedMpptTransport()..closing = Completer<void>();
    final second = ObservedMpptTransport();
    var connects = 0;
    final s = MpptSession(
        const SavedMppt('A', 'A', MpptFamily.solarLife),
        (_) async => ++connects == 1 ? first : second,
        MemoryMpptStore(),
        () => 180);
    await s.start();
    first.loseLink();
    final refresh = s.tick(force: true);
    await Future<void>.delayed(Duration.zero);
    expect(connects, 1);
    first.closing!.complete();
    await refresh;
    expect(connects, 2);
    expect(s.fresh, true);
    await s.stop();
    await s.tick(force: true);
    expect(connects, 2);
    expect(second.closed, true);
    s.dispose();
  });
  test('Disconnect during a pending read does not publish an invalid reading',
      () async {
    final link = ObservedMpptTransport()..pending = Completer<MpptSample>();
    final s = MpptSession(const SavedMppt('A', 'A', MpptFamily.chargePro),
        (_) async => link, MemoryMpptStore(), () => 180);
    final start = s.start();
    await Future<void>.delayed(Duration.zero);
    link.loseLink();
    await start;
    expect(s.sample, isNull);
    expect(s.fresh, false);
    expect(s.busy, false);
    await s.stop();
    s.dispose();
  });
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
