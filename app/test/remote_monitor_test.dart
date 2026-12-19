import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/remote_api.dart';
import 'package:jbd_companion/remote_monitor.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;

class FakeApi extends RemoteApi {
  final payloads = <List<Map<String, Object?>>>[];
  int reads = 0;
  bool fail = false;
  @override
  Future<void> publish(String endpoint, String gateway, String token,
      List<Map<String, Object?>> batteries) async {
    if (fail) throw StateError('Offline');
    payloads.add(batteries);
  }

  @override
  Future<List<RemoteBattery>> read(String endpoint, String token) async {
    if (fail) throw StateError('Offline');
    reads++;
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
      'Remote is off by default; opt-in publishes only selected readings in UTC',
      () async {
    final c = BmsController(store: MemoryStore());
    await c.initialize();
    final battery = SavedBattery('AA:BB:CC:DD:EE:FF', 'Battery A');
    c.batteries
        .addAll([battery, SavedBattery('OTHER', 'Private unused battery')]);
    c.selected = battery;
    c.connected = true;
    c.model = 'JBD';
    c.sample = reading(DateTime.now());
    final fleet = FleetController(c, automatic: false);
    await fleet.setMonitoring(battery.id, true);
    final api = FakeApi();
    final remote = RemoteMonitor(fleet, api: api);
    try {
      await remote.initialize();
      await remote.sync();
      expect(api.payloads, isEmpty);
      const token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      await remote.save(const RemoteSettings(
          endpoint: 'https://monitor.example.com',
          publish: true,
          writerToken: token));
      final row = api.payloads.single.single;
      expect(row.keys, ['id', 'name', 'model', 'connected', 'sample']);
      expect(row['id'], battery.id);
      expect((row['sample'] as Map)['time'], endsWith('Z'));
      expect(await c.report(), isNot(contains(token)));
      c.demo = true;
      await remote.sync();
      expect(api.payloads.last, isEmpty);
      await remote.save(const RemoteSettings());
      final count = api.payloads.length;
      await remote.sync();
      expect(api.payloads.length, count);
    } finally {
      remote.dispose();
      fleet.dispose();
      c.dispose();
    }
  });
  test(
      'Viewer failures preserve the last successful timestamp without claiming fresh data',
      () async {
    final c = BmsController(store: MemoryStore());
    final fleet = FleetController(c, automatic: false);
    final api = FakeApi();
    final remote = RemoteMonitor(fleet, api: api);
    try {
      await remote.initialize();
      await remote.save(const RemoteSettings(
          endpoint: 'https://monitor.example.com',
          view: true,
          viewerToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'));
      expect(api.reads, 1);
      expect(remote.recent, true);
      remote.lastRead = DateTime.now().subtract(const Duration(minutes: 2));
      final last = remote.lastRead;
      api.fail = true;
      await remote.sync();
      expect(remote.lastRead, last);
      expect(remote.recent, false);
      expect(remote.error, isNotEmpty);
    } finally {
      remote.dispose();
      fleet.dispose();
      c.dispose();
    }
  });
}
