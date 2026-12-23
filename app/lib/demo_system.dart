import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'config_snapshot.dart';
import 'controller.dart';
import 'mppt_controller.dart';
import 'mppt_models.dart';
import 'mppt_settings.dart';
import 'mppt_store.dart';
import 'mppt_transport.dart';
import 'protocol.dart';
import 'remote_api.dart';
import 'remote_monitor.dart';
import 'service_access.dart';
import 'service_intervention.dart';
import 'storage.dart';
import 'system_summary.dart';
import 'transport.dart';
import 'updates.dart';
import 'solar_configuration.dart';

enum DemoScenario {
  sunshine('Soare', 'Solarul încarcă bateria și alimentează consumul.'),
  clouds('Nori', 'Producția scade; bateria completează energia necesară.'),
  night('Noapte', 'Bateria alimentează sistemul, iar solarul este în repaus.'),
  demand('Consum ridicat', 'Solarul și bateria lucrează împreună.'),
  extraInput('Altă sursă',
      'Bateria primește mai mult decât livrează controlerul; aportul suplimentar este estimat.'),
  alert('Alertă', 'Exemplu de temperatură ridicată și avertizări.');

  final String label, description;
  const DemoScenario(this.label, this.description);
}

enum DemoLayout {
  system('Baterie + solar'),
  battery('Doar baterie'),
  solar('Doar solar');

  final String label;
  const DemoLayout(this.label);
}

/// Owns every piece of simulated state. No production preferences, databases,
/// secure credentials, BLE factory or remote API are shared with the real app.
class SystemDemo extends ChangeNotifier {
  static const batteryId = 'demo', solarId = 'demo-solar';
  final batteryStore = DemoHistoryStore();
  final solarStore = DemoMpptStore();
  final energy = SystemEnergySession('demo');
  late final batteryTransport = SystemDemoBatteryTransport(this);
  late final solarTransport = DemoSolarTransport(this);
  late final battery = BmsController(
      isolated: true,
      automaticPolling: false,
      store: batteryStore,
      service: ServiceAccess(store: DemoCredentialStore()),
      demoTransportFactory: () => batteryTransport);
  late final solar = MpptController(
      isolated: true,
      automaticPolling: false,
      store: solarStore,
      factory: (_) async => solarTransport);
  DemoScenario scenario = DemoScenario.sunshine;
  DemoLayout layout = DemoLayout.system;
  Timer? _timer;
  bool _disposed = false, changing = false;
  int _frame = 0;
  bool get hasBattery => layout != DemoLayout.solar;
  bool get hasSolar => layout != DemoLayout.battery;
  double get _ripple => math.sin(_frame / 6) * 7;
  double get voltage => scenario == DemoScenario.night ? 13.08 : 13.28;
  double get panelWatts => switch (scenario) {
        DemoScenario.sunshine => 720 + _ripple,
        DemoScenario.clouds => 160 + _ripple,
        DemoScenario.night => 0,
        DemoScenario.demand => 620 + _ripple,
        DemoScenario.extraInput => 160 + _ripple,
        DemoScenario.alert => 260 + _ripple,
      };
  double get batteryWatts => switch (scenario) {
        DemoScenario.sunshine => 350 + _ripple,
        DemoScenario.clouds => -180 + _ripple,
        DemoScenario.night => -285 + _ripple,
        DemoScenario.demand => -710 + _ripple,
        DemoScenario.extraInput => 550 + _ripple,
        DemoScenario.alert => 80 + _ripple,
      };

  BatterySample batteryReading(
      {DateTime? at, double? current, int? soc, double? volts}) {
    final v = volts ?? voltage;
    final requested = current ?? batteryWatts / voltage;
    final amps = requested > 0 && batteryTransport.fet & 1 == 0 ||
            requested < 0 && batteryTransport.fet & 2 == 0
        ? 0.0
        : requested;
    return BatterySample(
        time: at ?? DateTime.now(),
        voltage: v,
        current: amps,
        remaining: (soc ?? 78).toDouble(),
        capacity: 100,
        cycles: 146,
        soc: soc ?? 78,
        balance: 0x4,
        protections: scenario == DemoScenario.alert ? 1 << 4 : 0,
        fet: batteryTransport.fet,
        cellCount: 4,
        firmware: '2.1',
        production: '2025-05-18',
        temperatures: scenario == DemoScenario.alert ? [58, 61] : [25.2, 26.4],
        cells: [for (var i = 0; i < 4; i++) v / 4 + (i - 1.5) * .002]);
  }

  MpptSample solarReading({DateTime? at, double? watts}) {
    final power = watts ?? panelWatts;
    return MpptSample(
        time: at ?? DateTime.now(),
        batteryVoltage: voltage,
        chargeCurrent: power * .95 / voltage,
        pvVoltage: power == 0 ? 0 : 76.8,
        pvCurrent: power / 76.8,
        pvPower: power,
        controllerTemperature: scenario == DemoScenario.alert ? 67 : 38.5,
        batteryTemperature: scenario == DemoScenario.alert ? 61 : 26.4,
        soc: 78,
        solarTodayWh: 2840,
        solarTotalWh: 184250,
        batteryChargeTotalWh: 171420,
        loadTodayWh: 540,
        loadTotalWh: 29100,
        loadEnabled: solarTransport.loadEnabled,
        loadVoltage: voltage,
        loadCurrent: solarTransport.loadEnabled ? 1.7 : 0,
        loadPower: solarTransport.loadEnabled ? voltage * 1.7 : 0,
        stage: power == 0 ? 'În repaus' : 'Încărcare',
        alarms: scenario == DemoScenario.alert
            ? ['Temperatură ridicată · simulare']
            : []);
  }

  SystemSnapshot? get snapshot {
    final b = battery.sample, s = solar.sessions.firstOrNull;
    if (!hasBattery ||
        !hasSolar ||
        b == null ||
        !battery.fresh ||
        s == null ||
        !s.fresh ||
        s.device.batteryId != batteryId) return null;
    return SystemSnapshot.simulated(
        time: b.time,
        hasSolarInput: s.kind.hasSolar,
        hasDcDc: s.kind != ControllerKind.solar,
        solarW: s.sample!.outputPower!,
        solarA: s.sample!.chargeCurrent!,
        batteryW: b.power,
        batteryA: b.current);
  }

  Future<void> initialize({bool animate = true}) async {
    await battery.initialize();
    await solar.initialize();
    if (_disposed) return;
    final now = DateTime.now();
    // A whole day is available immediately in charts and daily statistics.
    for (var i = 288; i >= 1; i--) {
      final at = now.subtract(Duration(minutes: i * 5));
      final sun = math.max(
          0.0, math.sin((at.hour + at.minute / 60 - 6) / 12 * math.pi));
      final watts = 800 * sun;
      final b = batteryReading(
          at: at,
          volts: 13.1 + sun * .425,
          current: (watts * .95 - 270) / voltage,
          soc: (55 + 23 * sun).round());
      final s = solarReading(at: at, watts: watts);
      await batteryStore.add(batteryId, b);
      await solarStore.save(solarId, s);
      energy.add(
          SystemSnapshot.simulated(
              time: at,
              solarW: s.outputPower!,
              solarA: s.chargeCurrent!,
              batteryW: b.power,
              batteryA: b.current),
          maxGap: const Duration(minutes: 5));
    }
    await batteryStore.event(
        batteryId, 'Sistem demonstrativ · istoric simulat pentru 24 de ore.');
    await solar.add(_solarDevice);
    await _applyLayout();
    if (_disposed) return;
    await battery.readParameters();
    if (_disposed) return;
    if (animate) {
      _timer = Timer.periodic(
          const Duration(seconds: 2), (_) => unawaited(refresh()));
    }
    notifyListeners();
  }

  static const _solarDevice = SavedMppt(
      solarId, 'Controler solar', MpptFamily.solarLife,
      batteryId: batteryId,
      batteryPort: MpptBatteryPort.primary,
      specifications: MpptSpecifications(
          name: 'Controler demonstrativ 60 A',
          chargeAmps: 60,
          maxPvVoltage: 100,
          maxPvWatts: 800),
      panels: SolarArray(
          name: 'Panou demonstrativ 400 W',
          panelWatts: 400,
          vmp: 38.4,
          imp: 10.42,
          voc: 46,
          isc: 11,
          series: 2));

  Future<void> _applyLayout() async {
    if (hasSolar && solar.sessions.isEmpty) {
      await solar.add(_solarDevice);
    }
    if (hasBattery) {
      if (!battery.connected) {
        await battery.connect(batteryId, 'Bateria mea', simulated: true);
        if (!battery.batteries.any((b) => b.id == batteryId)) {
          battery.batteries.add(battery.selected!);
        }
        await battery.loadHistory();
      }
      await battery.poll();
    } else {
      await battery.disconnect();
      battery.selected = null;
      battery.sample = null;
    }
    final session = solar.sessions.firstOrNull;
    if (session != null) {
      if (hasSolar) {
        await session.start();
      } else {
        await session.stop();
      }
    }
  }

  Future<void> choose({DemoScenario? scenario, DemoLayout? layout}) async {
    if (_disposed || changing) return;
    changing = true;
    notifyListeners();
    try {
      this.scenario = scenario ?? this.scenario;
      this.layout = layout ?? this.layout;
      await _applyLayout();
    } finally {
      changing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (_disposed || changing) return;
    _frame++;
    if (hasBattery) await battery.poll();
    if (_disposed) return;
    if (hasSolar && solar.sessions.firstOrNull?.enabled == true) {
      await solar.sessions.first.tick(force: true);
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    battery.dispose();
    solar.dispose();
    super.dispose();
  }
}

class SystemDemoBatteryTransport extends DemoTransport {
  final SystemDemo owner;
  int fet = 3;
  SystemDemoBatteryTransport(this.owner)
      : super(
            latency: Duration.zero,
            parameters: {16: 1460, 17: 1420, 18: 1120, 19: 1200, 31: 4});
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    final register = request[2];
    if (register == 5) return JbdFrame(5, 0, 'RONIC DEMO 12V 4S'.codeUnits);
    if (register == 0xe1) fet = (~request[5]) & 3;
    final s = owner.batteryReading();
    if (register == 4) {
      return JbdFrame(4, 0, [
        for (final cell in s.cells) ...JbdProtocol.bytes((cell * 1000).round())
      ]);
    }
    if (register == 3) {
      return JbdFrame(3, 0, [
        ...JbdProtocol.bytes((s.voltage * 100).round()),
        ...JbdProtocol.bytes((s.current * 100).round() & 0xffff),
        ...JbdProtocol.bytes(7800),
        ...JbdProtocol.bytes(10000),
        ...JbdProtocol.bytes(146),
        ...JbdProtocol.bytes(25 * 512 + 5 * 32 + 18),
        ...JbdProtocol.bytes(s.balance),
        0,
        0,
        ...JbdProtocol.bytes(s.protections),
        0x21,
        s.soc,
        fet,
        4,
        2,
        for (final t in s.temperatures)
          ...JbdProtocol.bytes((t * 10 + 2731).round()),
      ]);
    }
    return super.exchange(request);
  }
}

class DemoSolarTransport
    implements MpptControlTransport, MpptSettingsTransport {
  final SystemDemo owner;
  bool loadEnabled = true;
  DemoSolarTransport(this.owner);
  @override
  bool get canSwitchLoad => true;
  @override
  bool get canReadSettings => true;
  @override
  Map<String, Object?> get diagnostic => {'demo': true};
  @override
  Future<MpptSample> read() async => owner.solarReading();
  @override
  Future<void> switchLoad(bool enabled) async => loadEnabled = enabled;
  @override
  Future<void> close() async {}
  @override
  Future<MpptSettings> readSettings() async => MpptSettings(
      MpptFamily.solarLife,
      DateTime.now(),
      const [
        MpptSettingField('Tip baterie', 'LiFePO₄ · simulare'),
        MpptSettingField('Tensiune sistem', '12 V'),
        MpptSettingField('Tensiune țintă', '14.20 V'),
        MpptSettingField('Reluare încărcare', '13.40 V'),
        MpptSettingField('Protecție la descărcare', '11.20 V'),
      ],
      const {},
      note: 'Parametri demonstrativi. Nu sunt trimiși unui controler.');
}

class DemoCredentialStore implements ServiceCredentialStore {
  String? _value;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String value) async => _value = value;
}

class DemoHistoryStore extends HistoryStore {
  final _samples = <String, List<BatterySample>>{};
  final _events = <String, List<Map<String, Object?>>>{};
  final _configs = <ConfigSnapshot>[];
  final _interventions = <String, ServiceIntervention>{};
  @override
  Future<void> open() async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> add(String device, BatterySample sample) async {
    final rows = _samples.putIfAbsent(device, () => []);
    rows.add(sample);
    if (rows.length > 3000) rows.removeAt(0);
  }

  @override
  Future<List<BatterySample>> samples(String device, {int limit = 3000}) async {
    final rows = _samples[device] ?? [];
    return rows.skip(math.max(0, rows.length - limit)).toList();
  }

  @override
  Future<void> event(String device, String message) async =>
      (_events[device] ??= []).insert(0,
          {'message': message, 'time': DateTime.now().millisecondsSinceEpoch});
  @override
  Future<List<Map<String, Object?>>> events(String device) async =>
      [...?_events[device]];
  @override
  Future<void> clear(String device) async {
    _samples.remove(device);
    _events.remove(device);
  }

  @override
  Future<void> saveConfig(String device, String model, int cells, int chemistry,
      Map<int, int> values,
      {bool beforeWrite = false}) async {
    if (!beforeWrite &&
        _configs.any((c) => c.device == device && c.kind == 'initial')) return;
    _configs.add(ConfigSnapshot(
        id: _configs.length + 1,
        device: device,
        model: model,
        cellCount: cells,
        chemistry: chemistry,
        kind: beforeWrite ? 'beforeWrite' : 'initial',
        time: DateTime.now(),
        values: Map.of(values)));
  }

  @override
  Future<List<ConfigSnapshot>> configs(String device) async =>
      _configs.where((c) => c.device == device).toList().reversed.toList();
  @override
  Future<void> saveIntervention(ServiceIntervention value) async =>
      _interventions[value.id] = value;
  @override
  Future<List<ServiceIntervention>> interventions(String device) async =>
      _interventions.values
          .where((v) => v.device == device)
          .toList()
          .reversed
          .toList();
}

class DemoMpptStore extends MpptStore {
  final _readings = <String, List<MpptSample>>{};
  @override
  Future<void> open() async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> save(String device, MpptSample sample) async {
    final rows = _readings.putIfAbsent(device, () => []);
    rows.add(sample);
    if (rows.length > 5000) rows.removeAt(0);
  }

  @override
  Future<List<MpptSample>> history(String device, {int limit = 1000}) async {
    final rows = _readings[device] ?? [];
    return rows.skip(math.max(0, rows.length - limit)).toList();
  }
}

class DemoRemoteMonitor extends RemoteMonitor {
  DemoRemoteMonitor(super.fleet);
  bool _watching = false;
  void _refresh() => unawaited(sync());
  @override
  Future<void> initialize() async {
    settings = const RemoteSettings(
        endpoint: 'https://demo.invalid', gateway: 'demo-local', view: true);
    ready = true;
    if (!_watching) {
      _watching = true;
      fleet.primary.addListener(_refresh);
    }
    await sync();
  }

  @override
  Future<void> save(RemoteSettings next) async {
    settings = next;
    await sync();
  }

  @override
  Future<void> sync() async {
    final c = fleet.primary;
    batteries = c.sample == null
        ? []
        : [
            RemoteBattery.fromJson({
              'gateway': 'demo-local',
              'id': SystemDemo.batteryId,
              'name': 'Bateria mea · demo',
              'model': 'Simulare locală',
              'connected': c.connected,
              'fresh': c.fresh,
              'gatewayOnline': true,
              'receivedAt': DateTime.now().toIso8601String(),
              'sample': c.sample!.toJson(),
            })
          ];
    lastRead = DateTime.now();
    error = '';
    notifyListeners();
  }

  @override
  void dispose() {
    if (_watching) fleet.primary.removeListener(_refresh);
    super.dispose();
  }
}

class DemoAppUpdater extends AppUpdater {
  DemoAppUpdater() {
    installedName = 'DEMO';
    automatic = false;
  }
  @override
  Future<void> initialize() async {}
  @override
  Future<void> setAutomatic(bool value) async {
    automatic = value;
    notifyListeners();
  }

  @override
  Future<void> check({bool force = false}) async {
    status = 'Demo · actualizările reale se gestionează după ieșirea din demo.';
    notifyListeners();
  }

  @override
  Future<void> download() async => check();
  @override
  Future<String> install() async => 'Demo · instalarea este oprită.';
}
