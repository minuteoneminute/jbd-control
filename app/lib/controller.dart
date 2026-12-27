import 'branding.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'storage.dart';
import 'transport.dart';
import 'service_access.dart';
import 'config_snapshot.dart';
import 'alerts.dart';
import 'service_intervention.dart';
import 'current_average.dart';
import 'reading_schedule.dart';
import 'heating.dart';
import 'connection_options.dart';
import 'bestway_protocol.dart';
import 'bestway_bluetooth.dart';

class SavedBattery {
  final String id;
  String name;
  Chemistry chemistry;
  HeatingProfile heating;
  BatteryConnectionOptions? connectionOptions;
  String location;
  bool favorite;
  SavedBattery(this.id, this.name,
      {this.chemistry = Chemistry.lifepo4,
      this.heating = const HeatingProfile(),
      this.connectionOptions,
      this.location = '',
      this.favorite = false});
  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'chemistry': chemistry.index,
        'heating': heating.toJson(),
        'location': location,
        'favorite': favorite,
        if (connectionOptions != null)
          'connectionOptions': connectionOptions!.toJson()
      };
}

class DischargeStopBlocked implements Exception {
  static const message =
      'Oprirea descărcării nu este permisă în timp ce bateria se încarcă. '
      'Pentru a opri descărcarea, oprește mai întâi încărcarea.';
  const DischargeStopBlocked();
  @override
  String toString() => message;
}

class BmsController extends ChangeNotifier {
  final HistoryStore store;

  /// An in-memory demonstration must never claim radios or native services.
  final bool isolated;
  BmsController(
      {HistoryStore? store,
      ServiceAccess? service,
      this.isolated = false,
      this.verifyBluetoothAdvertisement = verifyBestwayAdvertisement,
      bool automaticPolling = true,
      BmsTransport Function()? demoTransportFactory})
      : store = store ?? HistoryStore(),
        service = service ?? ServiceAccess(),
        _automaticPolling = automaticPolling,
        _demoTransportFactory = demoTransportFactory ?? DemoTransport.new;
  final ServiceAccess service;
  final Future<bool> Function(String id, String name)
      verifyBluetoothAdvertisement;
  BestwayAdapter? get bestway => _transport is BestwayBatteryTransport
      ? (_transport as BestwayBatteryTransport).bestway
      : null;
  String? get bestwayHardware {
    final identity = protocolDiagnostic['identity'];
    return identity is Map ? identity['hardware'] as String? : null;
  }

  bool get isBestway =>
      sample?.sourceProtocol == 'bestway' ||
      selected?.connectionOptions?.protocol == ConnectionProtocol.bestway;
  bool _bestwayStateUncertain = false;
  bool get canSwitchMos => isBestway
      ? !demo &&
          !isolated &&
          bestway?.id.toUpperCase() == selected?.id.toUpperCase() &&
          fresh &&
          !busy &&
          !connecting &&
          !testingConnection &&
          !_bestwayStateUncertain &&
          bestway?.canControl == true
      : canControl;
  bool get canReadBluetoothName =>
      !demo &&
      !isolated &&
      bestway?.id.toUpperCase() == selected?.id.toUpperCase() &&
      fresh &&
      !busy &&
      !connecting &&
      !testingConnection &&
      bestway?.verified == true &&
      bestway?.moduleAvailable == true;
  bool get canRenameBluetooth =>
      canReadBluetoothName &&
      bestway?.canRename == true &&
      !_bestwayStateUncertain;
  String? get mosUnavailableReason => isBestway
      ? !connected
          ? 'Conectează bateria pentru a continua.'
          : !fresh
              ? 'Așteaptă o citire recentă a bateriei.'
              : _bestwayStateUncertain
                  ? 'Așteaptă recitirea stării după ultima comandă.'
                  : bestway?.canControl != true
                      ? 'Comenzile nu sunt confirmate pentru identitatea acestei baterii.'
                      : busy || connecting || testingConnection
                          ? 'Așteaptă finalizarea operației curente.'
                          : null
      : controlUnavailableReason;
  Map<String, Object?>? lastBluetoothRename;
  final _currentWindow = RecentCurrentWindow();
  CurrentAverage? get currentAverage => _currentWindow.value;
  bool get reconnecting =>
      _reconnect?.isActive == true || (connecting && _retry > 0);
  final bool _automaticPolling;
  final BmsTransport Function() _demoTransportFactory;
  static const _platform = MethodChannel('ro.localbms/monitor');
  SharedPreferences? _prefs;
  final Map<String, AlertSettings> _alertSettings = {};
  final Map<String, AlertEngine> _alertEngines = {};
  AlertSettings get alertSettings =>
      _alertSettings[selected?.id] ?? const AlertSettings();
  List<BatteryAlert> get activeAlerts =>
      _alertEngines[selected?.id]?.activeAlerts ?? const [];
  BmsTransport? _transport;
  StreamSubscription<BluetoothConnectionState>? _connection;
  Timer? _timer, _reconnect;
  final List<SavedBattery> batteries = [];
  SavedBattery? get favoriteBattery =>
      batteries.where((b) => b.favorite && b.id != 'demo').firstOrNull;
  SavedBattery? selected;
  SavedBattery? get reconnectTarget {
    if (selected != null && selected!.id != 'demo') return selected;
    final last = _prefs?.getString('last');
    return favoriteBattery ??
        batteries.where((b) => b.id == last && b.id != 'demo').firstOrNull ??
        (batteries.length == 1 && batteries.single.id != 'demo'
            ? batteries.single
            : null);
  }

  bool get canReconnect =>
      ready &&
      !isolated &&
      !connected &&
      !connecting &&
      !busy &&
      !_opening &&
      !testingConnection &&
      reconnectTarget != null;

  Future<void> reconnectLastBattery() async {
    if (!canReconnect) return;
    final battery = reconnectTarget!;
    await connect(battery.id, battery.name,
        connectionOptions: battery.connectionOptions);
  }

  BatterySample? sample;
  List<BatterySample> history = [];
  List<Map<String, Object?>> events = [];
  final List<String> diagnostics = [];
  Map<int, int> parameterValues = {};
  final Map<String, Map<String, Object?>> observedReads = {};
  List<Map<String, Object>> bluetoothServices = [];
  String bluetoothWriteMode = 'necunoscut';
  Map<String, Object?> protocolDiagnostic = {};
  bool get monitoringOnly =>
      (_transport is BatteryTelemetryTransport &&
          (_transport as BatteryTelemetryTransport).monitoringOnly) ||
      sample?.sourceProtocol == 'bmsMonitoring' ||
      isBestway;
  String reportCollection = 'Nu s-a solicitat o citire pentru raport.';
  bool mosWriteConfirmed = false, parameterWriteConfirmed = false;
  Map<String, Object?>? lastMosOperation;
  String state = 'Alege bateria', error = '', model = '';
  String storageError = '';
  String applicationVersion = '1.0.1';
  bool connected = false,
      connecting = false,
      busy = false,
      demo = false,
      scanning = false,
      autoReconnect = true,
      background = false,
      ready = false;
  int interval = ReadingSchedule.defaultInterval,
      historyRevision = 0,
      _generation = 0,
      _retry = 0,
      _failures = 0;
  DateTime? _lastStored, _lastPollAttempt;
  String? _wantedId;
  bool _disposed = false, _opening = false;
  Future<void> Function(String id)? beforeConnect;
  Set<String> reservedMpptIds = {};
  bool Function(String id)? usesExternalMonitor;
  String? _openingTarget, _testTarget;
  bool get testingConnection => _testTarget != null;
  String? get connectionTarget =>
      _testTarget ??
      (_opening
          ? _openingTarget
          : (connected || connecting ? selected?.id : null));
  bool get fresh =>
      connected &&
      !_bestwayStateUncertain &&
      sample != null &&
      DateTime.now().difference(sample!.time) <
          ReadingSchedule.freshness(interval);
  bool get canControl =>
      fresh &&
      !monitoringOnly &&
      !testingConnection &&
      !busy &&
      !connecting &&
      sample!.fet & 0x40 == 0;
  String? get controlUnavailableReason {
    if (selected == null) return 'Selectează o baterie pentru a continua.';
    if (monitoringOnly) {
      return 'Această baterie poate fi doar monitorizată în această aplicație.';
    }
    if (testingConnection) return 'Așteaptă încheierea testului de conectare.';
    if (connecting) return 'Așteaptă conectarea bateriei.';
    if (!connected) return 'Conectează bateria pentru a continua.';
    if (!fresh) return 'Așteaptă o citire recentă a bateriei.';
    if (busy) return 'Așteaptă finalizarea operației curente.';
    if (sample!.fet & 0x40 != 0) {
      return 'Bateria nu permite comenzile. Verifică starea și protecțiile.';
    }
    return null;
  }

  bool get dischargeStopBlocked =>
      fresh &&
      sample!.dischargingEnabled &&
      sample!.current.isFinite &&
      sample!.current > .1;
  Chemistry get chemistry => selected?.chemistry ?? Chemistry.unknown;
  HeatingState? get heatingState =>
      monitoringOnly ? null : selected?.heating.stateFor(sample);
  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    service.addListener(_update);
    try {
      if (!isolated) _prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(_prefs?.getString('batteries') ?? '[]') as List;
      for (final item in saved) {
        batteries.add(SavedBattery(item['id'], item['name'],
            chemistry: Chemistry.values[
                (item['chemistry'] as int? ?? Chemistry.lifepo4.index)
                    .clamp(0, 2)],
            heating: HeatingProfile.fromJson(item['heating']),
            location: item['location'] is String
                ? (item['location'] as String).trim()
                : '',
            favorite:
                item['favorite'] == true && !batteries.any((b) => b.favorite),
            connectionOptions:
                BatteryConnectionOptions.fromJson(item['connectionOptions'])));
      }
      autoReconnect = _prefs?.getBool('reconnect') ?? true;
      final savedInterval = _prefs?.getInt('interval');
      interval = ReadingSchedule.migrate(savedInterval);
      if (savedInterval != interval) await _prefs?.setInt('interval', interval);
      final alerts = jsonDecode(_prefs?.getString('alerts') ?? '{}') as Map;
      for (final entry in alerts.entries) {
        _alertSettings[entry.key as String] =
            AlertSettings.fromJson(Map<String, dynamic>.from(entry.value));
      }
      final last = _prefs?.getString('last');
      selected = batteries.where((b) => b.id == last).firstOrNull ??
          favoriteBattery ??
          (batteries.length == 1 ? batteries.single : null);
      await store.open();
      if (selected != null) await loadHistory();
    } catch (e) {
      error = 'Inițializare: $e';
      log(error);
    }
    ready = true;
    if (_automaticPolling) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        unawaited(_evaluateAlerts());
        if (connected &&
            !testingConnection &&
            !busy &&
            !connecting &&
            (_lastPollAttempt == null ||
                DateTime.now().difference(_lastPollAttempt!).inSeconds >=
                    interval)) {
          unawaited(poll());
        }
        _update();
      });
    }
    _update();
  }

  void log(String message) {
    diagnostics.add('${DateTime.now().toIso8601String()} $message');
    if (diagnostics.length > 200) diagnostics.removeAt(0);
  }

  Future<void> _persist() async {
    await _prefs?.setString(
        'batteries',
        jsonEncode(batteries
            .where((b) => b.id != 'demo')
            .map((b) => b.toJson())
            .toList()));
    if (selected != null && !demo) {
      await _prefs?.setString('last', selected!.id);
    }
  }

  Future<void> loadHistory() async {
    final id = selected?.id;
    if (id == null) return;
    final data = await store.samples(id);
    final logs = await store.events(id);
    if (selected?.id != id) return;
    history = data;
    events = logs;
    if (!connected) sample = data.lastOrNull;
    _update();
  }

  Future<void> _event(String message) async {
    log(message);
    final id = selected?.id;
    if (id == null) return;
    try {
      await store.event(id, message);
      final data = await store.events(id);
      if (selected?.id == id) events = data;
    } catch (e) {
      log('Jurnal indisponibil: $e');
    }
  }

  Future<void> connect(String id, String name,
      {bool simulated = false,
      bool retry = false,
      BatteryConnectionOptions? connectionOptions}) async {
    if (isolated && !simulated) {
      throw StateError('Modul demo folosește doar dispozitive simulate.');
    }
    if (!simulated && reservedMpptIds.contains(id)) {
      throw StateError(
          'Dispozitivul este salvat ca MPPT. Folosește panoul MPPT.');
    }
    if (testingConnection) {
      throw StateError(
          'Oprește testul de conectare înainte de a conecta bateria.');
    }
    if (_opening || connecting || busy) return;
    _opening = true;
    _openingTarget = id;
    try {
      await beforeConnect?.call(id);
    } catch (_) {
      _opening = false;
      rethrow;
    }
    await disconnect(manual: !retry);
    final generation = ++_generation;
    _wantedId = id;
    demo = simulated;
    selected = batteries.where((b) => b.id == id).firstOrNull ??
        SavedBattery(id, name);
    final options = connectionOptions ?? selected!.connectionOptions;
    sample = null;
    history = [];
    events = [];
    model = '';
    parameterValues = {};
    _resetReport();
    _lastStored = null;
    _lastPollAttempt = null;
    connecting = true;
    error = '';
    state = 'Se conectează…';
    _update();
    BmsTransport? transport;
    try {
      if (simulated) {
        transport = _demoTransportFactory();
      } else {
        if (!await FlutterBluePlus.isSupported) {
          throw StateError(
              'Bluetooth LE nu este disponibil pe acest dispozitiv.');
        }
        await FlutterBluePlus.stopScan();
        final device = BluetoothDevice.fromId(id);
        final ble = BleTransport(device, log, connectionOptions: options);
        transport = ble;
        await ble.open();
      }
      if (generation != _generation) {
        await transport.close();
        return;
      }
      _transport = transport;
      _recordBluetooth(transport);
      // A BLE profile alone does not identify a BMS: validate telemetry first.
      BatterySample first;
      try {
        first = await _readSample(transport);
      } on TimeoutException {
        if (transport is! BleTransport ||
            !transport.hasAlternativeWriteMode ||
            generation != _generation) rethrow;
        log('Prima citire nu a primit răspuns. Reconectare pentru modul de scriere GATT alternativ.');
        state = 'Încerc modul Bluetooth alternativ…';
        _update();
        final fallback = BleTransport(transport.device, log,
            preferResponse: !transport.preferResponse,
            connectionOptions: options);
        transport = fallback;
        _transport = fallback;
        await fallback.open();
        _recordBluetooth(fallback);
        if (generation != _generation) {
          await fallback.close();
          return;
        }
        first = await _readSample(fallback);
      }
      if (first.sourceProtocol == 'jbd') {
        try {
          final identity = await _read(transport, JbdProtocol.request(5));
          model = ascii
              .decode(identity.data, allowInvalid: true)
              .replaceAll('\u0000', '')
              .trim();
        } catch (e) {
          log('Modelul nu a putut fi citit: $e');
        }
      }
      if (transport is BestwayBatteryTransport && transport.bestway != null) {
        model = transport.bestway!.identity?.model ?? '';
      }
      _recordBluetooth(transport);
      if (generation != _generation) {
        await transport.close();
        return;
      }
      connected = true;
      connecting = false;
      _retry = 0;
      _failures = 0;
      state = simulated ? 'Demonstrație' : 'Conectat';
      if (!simulated && !batteries.any((b) => b.id == id)) {
        batteries.add(selected!);
      }
      selected!.connectionOptions =
          transport is BleTransport && transport.bestway != null
              ? BatteryConnectionOptions(ConnectionProtocol.bestway,
                  preferResponse: !transport.withoutResponse)
              : transport is BleTransport && options != null
                  ? BatteryConnectionOptions(options.protocol,
                      preferResponse: !transport.withoutResponse)
                  : options;
      await _accept(first);
      await _persist();
      await _event(
          'Conectat: ${selected!.name}; model: ${model.isEmpty ? 'necomunicat' : model}');
      if (transport is BleTransport) {
        _connection = transport.device.connectionState.listen((value) {
          if (value == BluetoothConnectionState.disconnected &&
              connected &&
              generation == _generation) {
            unawaited(_lost('Legătura Bluetooth s-a întrerupt.'));
          }
        });
      }
      if (background && !simulated && !await _background(true)) {
        background = false;
      }
    } catch (e) {
      if (generation == _generation && transport != null) {
        _recordBluetooth(transport);
      }
      try {
        await transport?.close();
      } catch (_) {/* Already disconnected. */}
      if (generation != _generation) return;
      _transport = null;
      connected = false;
      connecting = false;
      error = e is TimeoutException
          ? 'Conexiunea Bluetooth s-a realizat, dar nu am primit date BMS compatibile. Închide conexiunea din cealaltă aplicație BMS și exportă diagnosticul pentru verificare.'
          : e.toString();
      state = 'Conectare nereușită';
      await _event(error);
      if (retry) _scheduleReconnect();
    } finally {
      _opening = false;
    }
    _update();
  }

  Future<void> prepareConnectionTest(String id) async {
    if (testingConnection || busy || connecting || _opening) {
      throw StateError('Așteaptă finalizarea operației curente.');
    }
    // Reserve the MAC before yielding so Fleet cannot reopen it during a probe.
    _testTarget = id;
    _update();
    try {
      await disconnect();
      await beforeConnect?.call(id);
    } catch (_) {
      _testTarget = null;
      _update();
      rethrow;
    }
  }

  void finishConnectionTest(String id) {
    if (_testTarget == id) {
      _testTarget = null;
      _update();
    }
  }

  Future<void> selectSaved(SavedBattery battery) async {
    if (testingConnection) throw StateError('Oprește testul de conectare.');
    await disconnect();
    selected = battery;
    demo = false;
    sample = null;
    history = [];
    events = [];
    model = '';
    parameterValues = {};
    _resetReport();
    await loadHistory();
    await _persist();
    _update();
  }

  Future<void> disconnect({bool manual = true}) async {
    _bestwayStateUncertain = false;
    _currentWindow.clear();
    _generation++;
    _reconnect?.cancel();
    _reconnect = null;
    if (manual) _wantedId = null;
    if (manual) await _evaluateAlerts();
    await _connection?.cancel();
    _connection = null;
    final transport = _transport;
    _transport = null;
    connected = false;
    connecting = false;
    try {
      await transport?.close();
    } catch (e) {
      log('Închidere Bluetooth: $e');
    }
    // Keep the foreground service alive during automatic reconnection so
    // Android can deliver the lost-reading alert and keep the retry running.
    if (manual || !background) await _background(false);
    state = 'Deconectat';
    _update();
  }

  Future<void> _lost(String reason) async {
    await disconnect(manual: false);
    error = reason;
    await _event(reason);
    _scheduleReconnect();
    _update();
  }

  void _scheduleReconnect() {
    if (!autoReconnect || demo || _wantedId == null || _disposed) return;
    final id = _wantedId!, name = selected!.name;
    final seconds = min(30, 2 << min(_retry++, 4));
    state = 'Reconectare în $seconds s';
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: seconds),
        () => unawaited(connect(id, name, retry: true)));
  }

  Future<void> _accept(BatterySample value) async {
    if (value.sourceProtocol == 'bestway') _bestwayStateUncertain = false;
    _lastPollAttempt = DateTime.now();
    _currentWindow.add(value,
        maxGap: ReadingSchedule.currentAverageGap(interval));
    final previous = sample;
    sample = value;
    if (selected != null) {
      await observeHeating(selected!, value, connected: connected);
    }
    await _evaluateAlerts();
    if (previous != null && !listEquals(previous.alarms, value.alarms)) {
      await _event(value.alarms.isEmpty
          ? 'Protecțiile s-au dezactivat.'
          : 'Protecții: ${value.alarms.join('; ')}');
    }
    if (_lastStored == null ||
        value.time.difference(_lastStored!).inSeconds >= 10) {
      _lastStored = value.time;
      history.add(value);
      if (history.length > 3000) history.removeAt(0);
      try {
        await store.add(selected!.id, value);
        storageError = '';
      } catch (e) {
        storageError =
            'Măsurătorile se citesc, dar istoricul nu s-a putut salva: $e';
        log(storageError);
      }
    }
  }

  Future<void> retryReading() async {
    if (busy || connecting || _opening || selected == null) return;
    if (connected) {
      await poll();
    } else {
      await connect(selected!.id, selected!.name, simulated: demo);
    }
  }

  Future<void> poll() async {
    if (!connected || busy || connecting || _transport == null) return;
    _lastPollAttempt = DateTime.now();
    final generation = _generation;
    busy = true;
    try {
      final next = await _readSample(_transport!);
      if (generation == _generation) {
        await _accept(next);
        error = '';
        _failures = 0;
      }
    } catch (e) {
      if (generation == _generation) {
        error = 'Citire nereușită: $e';
        log(error);
        _failures++;
      }
    } finally {
      busy = false;
      _update();
    }
    if (_failures >= 3 && generation == _generation) {
      await _lost('BMS nu mai răspunde. Valorile afișate sunt ultima citire.');
    }
  }

  Future<T> action<T>(Future<T> Function(BmsTransport transport) operation) =>
      _action(operation);
  Future<T> _action<T>(Future<T> Function(BmsTransport transport) operation,
      {bool bestwayOperation = false}) async {
    if (monitoringOnly && !bestwayOperation) {
      throw UnsupportedError(isBestway
          ? 'Parametrii Service nu sunt disponibili pentru această baterie Bestway.'
          : 'Această generație permite monitorizarea. Comenzile MOS și parametrii Service nu sunt încă disponibili.');
    }
    if (!(bestwayOperation ? canSwitchMos : canControl) || _transport == null) {
      throw StateError('Așteaptă o conexiune activă și o citire recentă.');
    }
    busy = true;
    _update();
    try {
      return await operation(_transport!);
    } on DischargeStopBlocked {
      rethrow;
    } catch (e) {
      error = e.toString();
      await _event('Operație nereușită: $e');
      rethrow;
    } finally {
      busy = false;
      _update();
    }
  }

  Future<void> setMos(bool charge, bool discharge) {
    if (isBestway) return _setBestwayMos(charge, discharge);
    return action((transport) async {
      if (!discharge && dischargeStopBlocked) {
        throw const DischargeStopBlocked();
      }
      final before = sample!;
      final operation = <String, Object?>{
        'time': DateTime.now().toIso8601String(),
        'requested': {'charge': charge, 'discharge': discharge},
        'acknowledged': false,
        'stateConfirmed': false,
      };
      lastMosOperation = operation;
      await _event(
          'Solicitare MOS: încărcare ${before.chargingEnabled} → $charge; descărcare ${before.dischargingEnabled} → $discharge');
      final ack = await transport
          .exchange(JbdProtocol.mos(charge: charge, discharge: discharge));
      if (ack.register != 0xe1 || ack.status != 0 || ack.data.isNotEmpty) {
        throw const FormatException('Confirmare MOS incompatibilă.');
      }
      operation['acknowledged'] = true;
      await _event('Comanda MOS a fost acceptată de BMS; verific starea.');
      final freshBasic = await _read(transport, JbdProtocol.request(3));
      var actual = JbdProtocol.basic(freshBasic.data);
      final cells = await _read(transport, JbdProtocol.request(4));
      actual = actual.withCells(JbdProtocol.cells(cells.data));
      await _accept(actual);
      operation['readback'] = {
        'time': actual.time.toIso8601String(),
        'charge': actual.chargingEnabled,
        'discharge': actual.dischargingEnabled,
        'fet': actual.fet,
        'protections': actual.protections,
        'current': actual.current,
      };
      if (actual.chargingEnabled != charge ||
          actual.dischargingEnabled != discharge) {
        final locks = actual.protections & 0x1000 != 0
            ? ' Este raportată și blocarea MOS prin software; acest indicator nu confirmă singur oprirea unui MOS.'
            : '';
        throw StateError(
            'Comanda MOS a fost acceptată, dar starea cerută nu este confirmată. '
            'BMS raportează: încărcare ${actual.chargingEnabled ? "activă" : "oprită"}, '
            'descărcare ${actual.dischargingEnabled ? "activă" : "oprită"}; '
            'curent ${actual.current.toStringAsFixed(2)} A.$locks');
      }
      operation['stateConfirmed'] = true;
      mosWriteConfirmed = true;
      await _event('Starea MOS a fost recitită și confirmată.');
    });
  }

  Future<void> _setBestwayMos(bool charge, bool discharge) =>
      _action((transport) async {
        final adapter = (transport as BestwayBatteryTransport).bestway!;
        final before = sample!;
        final generation = _generation;
        final changeCharge = before.chargingEnabled != charge;
        final changeDischarge = before.dischargingEnabled != discharge;
        if (changeCharge && changeDischarge) {
          throw ArgumentError('Schimbă încărcarea și descărcarea pe rând.');
        }
        if (!changeCharge && !changeDischarge) return;
        if (!discharge && dischargeStopBlocked) {
          throw const DischargeStopBlocked();
        }
        final op = <String, Object?>{
          'time': DateTime.now().toIso8601String(),
          'protocol': 'bestway',
          'requested': {'charge': charge, 'discharge': discharge},
          'acknowledged': false,
          'stateConfirmed': false
        };
        lastMosOperation = op;
        mosWriteConfirmed = false;
        _bestwayStateUncertain = true;
        await _event(
            'Solicitare Bestway: ${changeCharge ? 'încărcare' : 'descărcare'} ${changeCharge ? charge : discharge}.');
        BestwayMosResult result;
        try {
          result = await adapter.setMos(
              charging: changeCharge,
              enabled: changeCharge ? charge : discharge);
        } on BestwayChargingActive catch (e) {
          if (generation == _generation) await _accept(e.sample);
          throw const DischargeStopBlocked();
        }
        if (generation != _generation || _transport != transport) {
          throw StateError('Conexiunea s-a schimbat înaintea confirmării.');
        }
        await _accept(result.after);
        _recordBluetooth(transport);
        op['gattWriteCompleted'] = true;
        op['readback'] = result.after.toJson();
        op['otherMosUnchanged'] = changeCharge
            ? result.before.dischargingEnabled ==
                result.after.dischargingEnabled
            : result.before.chargingEnabled == result.after.chargingEnabled;
        if (!result.confirmed(
                changeCharge, changeCharge ? charge : discharge) ||
            result.after.chargingEnabled != charge ||
            result.after.dischargingEnabled != discharge) {
          throw StateError(
              'Recitirea nu confirmă starea cerută sau celălalt MOS s-a schimbat. Verifică starea reală și alarmele.');
        }
        op['stateConfirmed'] = true;
        mosWriteConfirmed = true;
        await _event(
            'Starea Bestway a fost recitită și confirmată; celălalt MOS este neschimbat.');
      }, bestwayOperation: true);

  Future<String> readBluetoothName() async {
    if (!canReadBluetoothName) {
      throw StateError(
          'Conectează bateria Bestway verificată înainte de citirea numelui.');
    }
    busy = true;
    _update();
    try {
      final name = await bestway!.readName();
      if (_transport != null) _recordBluetooth(_transport!);
      return name;
    } finally {
      busy = false;
      _update();
    }
  }

  Future<void> renameBluetooth(String name) async {
    BestwayProtocol.rename(name);
    if (!canRenameBluetooth || isolated || demo) {
      throw StateError(
          'Redenumirea Bluetooth nu este disponibilă pentru această conexiune.');
    }
    final adapter = bestway!;
    final battery = selected!;
    final oldName = adapter.bluetoothName;
    final startGeneration = _generation;
    final op = <String, Object?>{
      'time': DateTime.now().toIso8601String(),
      'name': name,
      'storedConfirmed': false,
      'advertisementConfirmed': false,
      'reconnected': false
    };
    lastBluetoothRename = op;
    busy = true;
    _update();
    bool verified = false;
    int? disconnectedGeneration;
    try {
      await adapter.storeName(name);
      op['storedConfirmed'] = true;
      if (startGeneration != _generation || selected?.id != battery.id) {
        throw StateError('Conexiunea s-a schimbat în timpul redenumirii.');
      }
      _reconnect?.cancel();
      _wantedId = null;
      await _connection?.cancel();
      _connection = null;
      state = 'Verific numele Bluetooth…';
      _update();
      try {
        await adapter.restartRadio();
      } catch (e) {
        op['radioRestartUncertain'] = '$e';
      }
      await disconnect();
      disconnectedGeneration = _generation;
      verified = await verifyBluetoothAdvertisement(battery.id, name);
      if (_generation != disconnectedGeneration || selected?.id != battery.id) {
        throw StateError('Bateria selectată s-a schimbat.');
      }
      if (!verified) {
        throw StateError(
            'Numele memorat a fost confirmat, dar nu a fost verificat într-un anunț Bluetooth nou. Reconectează bateria după MAC; nu repeta automat redenumirea.');
      }
      op['advertisementConfirmed'] = true;
      if (battery.name == oldName) battery.name = name;
      await _persist();
      await _event('Nume Bluetooth confirmat prin anunț nou: $name.');
    } catch (e) {
      error = '$e';
      op['error'] = error;
      await _event('Redenumire Bluetooth neconfirmată: $e');
      rethrow;
    } finally {
      busy = false;
      _update();
    }
    if (verified &&
        disconnectedGeneration == _generation &&
        selected?.id == battery.id) {
      await connect(battery.id, battery.name,
          connectionOptions: battery.connectionOptions);
      lastBluetoothRename = op;
      op['transportConnected'] = connected;
      op['reconnected'] = connected &&
          selected?.id == battery.id &&
          bestway?.verified == true &&
          bestway?.bluetoothName == name;
      if (op['reconnected'] != true) {
        throw StateError(
            'Numele Bluetooth este confirmat. Reconectarea nu a reușit; reîncearcă după MAC.');
      }
    }
  }

  Future<void> readParameters() => action((transport) async {
        final reply = await _read(transport, JbdProtocol.parameterRead(0, 32));
        final values = JbdProtocol.parameters(reply, 0, 32);
        if (values[31] != sample!.cellCount) {
          throw const FormatException(
              'Profilul V12 nu corespunde numărului de celule. Nu se permite scrierea.');
        }
        parameterValues = values;
        await _captureInitialConfig();
        await _event('Citiți 32 de parametri prin protocolul V12.');
      });
  Future<void> _captureInitialConfig() async {
    try {
      await store.saveConfig(selected!.id, model, sample!.cellCount,
          chemistry.index, parameterValues);
    } catch (e) {
      log('Copia inițială nu a putut fi salvată: $e');
    }
  }

  bool configCompatible(ConfigSnapshot snapshot) =>
      snapshot.device == selected?.id &&
      model.isNotEmpty &&
      snapshot.model == model &&
      snapshot.cellCount == sample?.cellCount &&
      (snapshot.chemistry == 0 || snapshot.chemistry == chemistry.index) &&
      snapshot.values.length == 32 &&
      snapshot.values[31] == sample?.cellCount &&
      ((snapshot.values[29] ?? 0) & 0x1000 != 0) ==
          ((sample?.fet ?? 0) & 128 != 0);

  void _checkSnapshot(ConfigSnapshot snapshot) {
    if (!configCompatible(snapshot)) {
      throw StateError(
          'Copia nu corespunde bateriei, modelului, chimiei sau unităților curente.');
    }
  }

  Map<int, int> restorationValues(ConfigSnapshot snapshot) {
    service.requireUnlocked();
    _checkSnapshot(snapshot);
    if (parameterValues.length != 32) {
      throw StateError('Recitește configurația curentă înainte de restaurare.');
    }
    return {
      ...parameterValues,
      for (final p in parameters) p.id: snapshot.values[p.id]!
    };
  }

  Future<void> saveParameters(Map<int, int> next,
          {ConfigSnapshot? restoreFrom,
          String reason = 'Modificare parametri'}) =>
      action((transport) async {
        service.requireUnlocked();
        final generation = _generation;
        if (restoreFrom != null) {
          _checkSnapshot(restoreFrom);
          if (parameters.any((p) => next[p.id] != restoreFrom.values[p.id])) {
            throw StateError(
                'Valorile de restaurat au fost modificate. Încarcă din nou copia.');
          }
        }
        if (parameterValues.length != 32) {
          throw StateError('Recitește configurația BMS înainte de modificare.');
        }
        validateParameters(next, chemistry, sample!,
            preservedValues: restoreFrom?.values ?? parameterValues);
        final beforeReply =
            await _read(transport, JbdProtocol.parameterRead(0, 32));
        final before = JbdProtocol.parameters(beforeReply, 0, 32);
        if (before[31] != sample!.cellCount) {
          throw StateError('Profil V12 incompatibil.');
        }
        if (parameterValues.entries.any((e) => before[e.key] != e.value)) {
          parameterValues = before;
          throw StateError(
              'Setările BMS s-au schimbat. Recitește și revizuiește modificările.');
        }
        final changed =
            parameters.where((p) => next[p.id] != before[p.id]).toList();
        if (changed.isEmpty) return;
        if (reason.trim().isEmpty || reason.length > 1000) {
          throw ArgumentError(
              'Completează motivul intervenției (maximum 1000 de caractere).');
        }
        await store.saveConfig(
            selected!.id, model, sample!.cellCount, chemistry.index, before,
            beforeWrite: true);
        service.requireUnlocked();
        if (generation != _generation) {
          throw StateError('Conexiunea s-a schimbat înainte de scriere.');
        }
        final started = DateTime.now();
        final intervention = ServiceIntervention(
            id: '${selected!.id}-${started.microsecondsSinceEpoch}',
            device: selected!.id,
            model: model,
            firmware: sample!.firmware,
            reason: reason.trim(),
            started: started,
            before: before,
            requested: next,
            restoredSnapshotId: restoreFrom?.id,
            restoredSnapshotTime: restoreFrom?.time);
        await store.saveIntervention(intervention);
        var writeAttempted = false;
        Map<int, int>? readback;
        try {
          service.requireUnlocked();
          if (generation != _generation) {
            throw StateError('Conexiunea s-a schimbat înainte de scriere.');
          }
          final audit = changed
              .map((p) => '${p.label}: ${before[p.id]} → ${next[p.id]} (raw)')
              .join('; ');
          await _event('Început modificări V12: $audit');
          var attemptedFactory = false;
          try {
            // The journal write can take time; verify immediately before I/O.
            service.requireUnlocked();
            if (generation != _generation) {
              throw StateError('Conexiunea s-a schimbat înainte de scriere.');
            }
            attemptedFactory = true;
            writeAttempted = true;
            await transport.exchange(
                JbdProtocol.request(0, write: true, data: [0x56, 0x78]));
            for (final p in changed) {
              final ack = await transport.exchange(JbdProtocol.request(0xfa,
                  write: true,
                  data: [
                    ...JbdProtocol.bytes(p.id),
                    1,
                    ...JbdProtocol.bytes(next[p.id]!)
                  ]));
              if (ack.data.length != 3 ||
                  JbdProtocol.word(ack.data, 0) != p.id ||
                  ack.data[2] != 1) {
                throw const FormatException(
                    'Confirmarea scrierii nu corespunde parametrului.');
              }
            }
          } catch (e) {
            parameterValues = {};
            await _event(
                'Scriere incompletă. Recitește configurația înainte de alte modificări.');
            rethrow;
          } finally {
            if (attemptedFactory) {
              try {
                final exit = await transport.exchange(
                    JbdProtocol.request(1, write: true, data: [0x28, 0x28]));
                if (exit.data.isNotEmpty) {
                  throw const FormatException(
                      'Confirmare de ieșire din configurare incompatibilă.');
                }
              } catch (e) {
                parameterValues = {};
                await _event(
                    'Ieșirea din configurare nu a putut fi confirmată: $e');
                rethrow;
              }
            }
          }
          final afterReply =
              await _read(transport, JbdProtocol.parameterRead(0, 32));
          parameterValues = JbdProtocol.parameters(afterReply, 0, 32);
          readback = parameterValues;
          if (changed.any((p) => parameterValues[p.id] != next[p.id])) {
            throw StateError(
                'Unele valori recitite diferă. Verifică setările reale înainte de utilizare.');
          }
          parameterWriteConfirmed = true;
          await _finishIntervention(intervention.complete(
              'verified', 'Modificări confirmate prin recitire.',
              actual: readback));
          await _event(
              'Modificări salvate și confirmate prin recitire: $audit');
        } catch (e) {
          await _finishIntervention(intervention.complete(
              writeAttempted && readback == null ? 'uncertain' : 'failed', '$e',
              actual: readback));
          rethrow;
        }
      });

  Future<void> _finishIntervention(ServiceIntervention value) async {
    try {
      await store.saveIntervention(value);
    } catch (e) {
      storageError =
          'Rezultatul fișei Service nu s-a putut salva: $e. Fișa inițială rămâne neconfirmată.';
      log(storageError);
    }
  }

  Future<void> setAlertSettings(AlertSettings value) async {
    final id = selected?.id;
    if (id == null) throw StateError('Alege bateria.');
    if (value.enabled &&
        value.hasNotifications &&
        Platform.isAndroid &&
        !isolated) {
      final allowed =
          await _platform.invokeMethod<bool>('requestAlertPermission') ?? false;
      if (!allowed) {
        throw StateError('Notificările sunt dezactivate în setările Android.');
      }
    }
    final settings = {..._alertSettings, id: value};
    final saved = await _prefs?.setString(
        'alerts', jsonEncode(settings.map((k, v) => MapEntry(k, v.toJson()))));
    if (!isolated && saved != true) {
      throw StateError('Alertele nu au putut fi salvate pe telefon.');
    }
    _alertSettings[id] = value;
    await _evaluateAlerts();
    _update();
  }

  Future<void> _evaluateAlerts() async {
    final battery = selected;
    if (battery == null) return;
    if (_wantedId == null && usesExternalMonitor?.call(battery.id) == true) {
      return;
    }
    await evaluateBatteryAlerts(battery, sample,
        connected: connected, monitoring: _wantedId != null, simulated: demo);
  }

  Future<void> evaluateBatteryAlerts(SavedBattery battery, BatterySample? value,
      {required bool connected,
      required bool monitoring,
      bool simulated = false}) async {
    final transitions = _alertEngines
        .putIfAbsent(battery.id, AlertEngine.new)
        .evaluate(
            _alertSettings[battery.id] ?? const AlertSettings(), DateTime.now(),
            sample: value,
            connected: connected,
            monitoring: monitoring,
            maxSampleAge: ReadingSchedule.freshness(interval),
            connectionGrace: ReadingSchedule.connectionGrace(interval));
    for (final a in transitions) {
      try {
        await store.event(battery.id, 'Alertă aplicație: ${a.message}');
        if (Platform.isAndroid && !isolated) {
          await _platform.invokeMethod(a.active ? 'showAlert' : 'cancelAlert', {
            'device': battery.id,
            'kind': a.kind,
            'title': '${simulated ? "DEMO · " : ""}${battery.name}',
            'message': a.message
          });
        }
      } catch (e) {
        log('Alertă indisponibilă: $e');
      }
    }
  }

  Future<void> organizeBattery(SavedBattery battery,
      {required String location, required bool favorite}) async {
    final target = batteries.where((b) => b.id == battery.id).firstOrNull;
    if (target == null) {
      throw StateError('Bateria nu mai este în lista salvată.');
    }
    final name = location.trim();
    if (name.length > 48 || RegExp(r'[\x00-\x1f]').hasMatch(name)) {
      throw ArgumentError(
          'Locația poate avea maximum 48 de caractere, pe un singur rând.');
    }
    final previousLocation = target.location;
    final previousFavorites = {for (final b in batteries) b.id: b.favorite};
    target.location = name;
    target.favorite = favorite;
    if (favorite) {
      for (final b in batteries) {
        if (b.id != target.id) b.favorite = false;
      }
    }
    try {
      final saved = await _prefs?.setString(
          'batteries',
          jsonEncode(batteries
              .where((b) => b.id != 'demo')
              .map((b) => b.toJson())
              .toList()));
      if (saved == false) {
        throw StateError('Organizarea bateriilor nu a putut fi salvată.');
      }
    } catch (_) {
      target.location = previousLocation;
      for (final b in batteries) {
        b.favorite = previousFavorites[b.id] ?? false;
      }
      rethrow;
    }
    _update();
  }

  Future<void> rename(String name, {SavedBattery? battery}) async {
    final target = battery ?? selected;
    if (target == null || name.trim().isEmpty) return;
    final saved = batteries.where((b) => b.id == target.id).firstOrNull;
    final current = selected?.id == target.id ? selected : null;
    if (saved == null && current == null) {
      throw StateError('Bateria nu mai este în lista salvată.');
    }
    if (saved != null) saved.name = name.trim();
    if (current != null) current.name = name.trim();
    await _persist();
    _update();
  }

  Future<void> setChemistry(Chemistry value) async {
    selected?.chemistry = value;
    await _persist();
    _update();
  }

  Future<void> setHeatingMode(HeatingMode mode,
      {required SavedBattery battery}) async {
    final target = batteries.where((b) => b.id == battery.id).firstOrNull ??
        (selected?.id == battery.id ? selected : null);
    if (target == null) {
      throw StateError('Bateria nu mai este în lista salvată.');
    }
    final before = target.heating;
    final current = selected?.id == battery.id ? selected : null;
    final currentBefore = current?.heating;
    target.heating =
        HeatingProfile(mode: mode, reportingObserved: before.reportingObserved);
    if (current != null) current.heating = target.heating;
    try {
      await _persist();
    } catch (_) {
      target.heating = before;
      if (current != null) current.heating = currentBefore!;
      rethrow;
    }
    if (selected?.id == battery.id && fresh) {
      await observeHeating(target, sample, connected: connected);
    }
    _update();
  }

  Future<void> observeHeating(SavedBattery battery, BatterySample? value,
      {required bool connected}) async {
    final target = batteries.where((b) => b.id == battery.id).firstOrNull ??
        (selected?.id == battery.id ? selected : null);
    if (target == null ||
        target.heating.mode == HeatingMode.absent ||
        target.heating.reportingObserved ||
        !connected ||
        value == null ||
        !value.heatingActive) return;
    final age = DateTime.now().difference(value.time);
    if (age.isNegative || age >= ReadingSchedule.freshness(interval)) return;
    target.heating =
        HeatingProfile(mode: target.heating.mode, reportingObserved: true);
    if (selected?.id == battery.id) selected!.heating = target.heating;
    try {
      await _persist();
    } catch (e) {
      log('Detectarea încălzirii nu s-a putut salva: $e');
    }
    _update();
  }

  Future<void> preferences(
      {int? pollInterval, bool? reconnect, bool? keepBackground}) async {
    if (pollInterval != null) {
      if (!ReadingSchedule.intervals.contains(pollInterval)) {
        throw ArgumentError.value(pollInterval, 'pollInterval',
            'Alege 10, 30, 60 sau 180 de secunde.');
      }
      interval = pollInterval;
      await _prefs?.setInt('interval', interval);
    }
    if (reconnect != null) {
      autoReconnect = reconnect;
      await _prefs?.setBool('reconnect', reconnect);
      if (!reconnect) _reconnect?.cancel();
    }
    if (keepBackground != null) {
      final success = await _background(keepBackground && connected && !demo);
      background = keepBackground && success;
    }
    _update();
  }

  Future<bool> _background(bool enable) async {
    if (isolated) return true;
    if (!Platform.isAndroid) return true;
    try {
      await _platform.invokeMethod(
          enable ? 'start' : 'stop', {'name': selected?.name ?? 'Baterie'});
      return true;
    } catch (e) {
      if (enable) {
        background = false;
        error = 'Monitorizarea în fundal nu a pornit: $e';
        log(error);
      }
      return false;
    }
  }

  Future<void> clearHistory() async {
    if (selected == null) return;
    await store.clear(selected!.id);
    historyRevision++;
    history = [];
    events = [];
    _lastStored = null;
    _update();
  }

  Future<void> forget(SavedBattery battery) async {
    if (selected?.id == battery.id) {
      await disconnect();
      selected = null;
      sample = null;
      history = [];
      events = [];
    }
    batteries.removeWhere((b) => b.id == battery.id);
    await _persist();
    _update();
  }

  void _resetReport() {
    diagnostics.clear();
    observedReads.clear();
    bluetoothServices = [];
    bluetoothWriteMode = 'necunoscut';
    protocolDiagnostic = {};
    reportCollection = 'Nu s-a solicitat o citire pentru raport.';
    mosWriteConfirmed = false;
    lastMosOperation = null;
    lastBluetoothRename = null;
    parameterWriteConfirmed = false;
  }

  void _recordBluetooth(BmsTransport transport) {
    if (transport is BatteryTelemetryTransport && transport.monitoringOnly) {
      protocolDiagnostic = transport.telemetryDiagnostic;
    }
    if (transport is BleTransport) {
      bluetoothServices = List.of(transport.services);
      bluetoothWriteMode = transport.withoutResponse
          ? 'writeWithoutResponse'
          : 'writeWithResponse';
    }
  }

  Future<BatterySample> _readSample(BmsTransport transport) async {
    if (transport is BatteryTelemetryTransport && transport.monitoringOnly) {
      final generation = _generation;
      try {
        final next = await transport.readTelemetry();
        if (next.sourceProtocol != 'bmsMonitoring' &&
            !(next.sourceProtocol == 'bestway' &&
                transport is BestwayBatteryTransport &&
                transport.bestway != null)) {
          throw const FormatException('Protocol de monitorizare incompatibil.');
        }
        if (generation == _generation) {
          _recordBluetooth(transport);
          observedReads['telemetry'] = {
            'result': 'received',
            'time': next.time.toIso8601String(),
            ...transport.telemetryDiagnostic,
          };
        }
        return next;
      } catch (e) {
        if (generation == _generation) {
          _recordBluetooth(transport);
          observedReads['telemetry'] = {
            'result': 'failed',
            'time': DateTime.now().toIso8601String(),
            'error': e.toString(),
            ...transport.telemetryDiagnostic,
          };
        }
        rethrow;
      }
    }
    final basic = await _read(transport, JbdProtocol.request(3));
    final cells = await _read(transport, JbdProtocol.request(4));
    return JbdProtocol.basic(basic.data)
        .withCells(JbdProtocol.cells(cells.data));
  }

  Future<JbdFrame> _read(BmsTransport transport, List<int> request) async {
    final generation = _generation;
    final key = '0x${request[2].toRadixString(16).padLeft(2, '0')}';
    try {
      final reply = await transport.exchange(request);
      if (generation != _generation) return reply;
      observedReads[key] = {
        'result': 'received',
        'time': DateTime.now().toIso8601String(),
        'status': reply.status,
        'length': reply.data.length,
        'dataHex':
            reply.data.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
      };
      return reply;
    } catch (e) {
      if (generation != _generation) rethrow;
      observedReads[key] = {
        'result': 'failed',
        'time': DateTime.now().toIso8601String(),
        'error': e.toString(),
      };
      rethrow;
    }
  }

  // Only documented reads already used by the app. No register sweep or writes.
  Future<void> collectBmsReport({bool includeParameters = false}) async {
    if (!connected || connecting || busy || _transport == null) {
      reportCollection =
          'Raport din ultimele date disponibile; fără citire nouă.';
      return;
    }
    final generation = _generation;
    final transport = _transport!;
    busy = true;
    reportCollection = 'Citire pentru raport în curs…';
    _update();
    try {
      final next = await _readSample(transport);
      if (generation != _generation) return;
      await _accept(next);
      if (monitoringOnly) {
        reportCollection =
            'Citire BMS Monitoring finalizată; mod monitorizare. Parametrii Service și comenzile MOS nu sunt acceptate.';
        return;
      }
      if (generation != _generation) return;
      final identity = await _read(transport, JbdProtocol.request(5));
      if (generation != _generation) return;
      model = ascii
          .decode(identity.data, allowInvalid: true)
          .replaceAll('\u0000', '')
          .trim();
      if (includeParameters) {
        parameterValues = {};
        final reply = await _read(transport, JbdProtocol.parameterRead(0, 32));
        if (generation != _generation) return;
        final values = JbdProtocol.parameters(reply, 0, 32);
        if (values[31] != sample!.cellCount) {
          throw const FormatException(
              'Profil V12 diferit de numărul de celule.');
        }
        parameterValues = values;
        await _captureInitialConfig();
      }
      reportCollection =
          'Citire finalizată; nu s-au trimis comenzi de scriere.';
    } catch (e) {
      if (generation == _generation) {
        reportCollection = 'Raport parțial: $e';
        log(reportCollection);
        if (e is TimeoutException) {
          await _lost(
              'Citirea raportului a expirat. Raportul parțial poate fi trimis.');
        }
      }
    } finally {
      busy = false;
      _update();
    }
  }

  Future<String> report() async => const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': 2,
        'application': '$appName $applicationVersion',
        'reportCollection': reportCollection,
        'platform': Platform.operatingSystem,
        'platformVersion': Platform.operatingSystemVersion,
        'connectionState': state,
        'connectionError': error,
        'storageError': storageError,
        'generated': DateTime.now().toIso8601String(),
        'device': selected?.toJson(),
        'model': model,
        'connected': connected,
        'sampleFresh': fresh,
        'protocol': {
          'name': sample?.sourceProtocol ?? 'unverified',
          ...protocolDiagnostic,
        },
        'heating': {
          'configuration': selected?.heating.mode.name ?? 'automatic',
          'reportingObserved': selected?.heating.reportingObserved ?? false,
          'displayState': heatingState?.name ?? 'hidden',
          'activeFlag': sample?.heatingActive,
          'note': monitoringOnly
              ? 'Starea încălzirii nu este disponibilă prin acest protocol.'
              : 'Stare declarată de BMS prin bitul 3 FET; nu măsoară curentul rezistenței. Un bit zero singur nu confirmă prezența sau absența încălzirii.',
        },
        'demo': demo,
        'identity': {
          'modelReportedByBms': model.isEmpty ? null : model,
          'firmwareReported':
              monitoringOnly && !isBestway ? null : sample?.firmware,
          'hardwareRevision': isBestway ? bestwayHardware : null,
          'hardwareRevisionNote': isBestway
              ? 'Raportată prin identificarea Bestway 0x20.'
              : 'Nefurnizată de citirile de monitorizare folosite.',
          'productionDate': sample?.production,
          'cellCount': sample?.cellCount,
          'temperatureSensorCount': sample?.temperatures.length,
          'chemistrySelectedByUser': chemistry.name,
          'note':
              'Numele Bluetooth nu identifică sigur placa BMS. Datele demo sunt simulate.',
        },
        'bluetooth': {
          'services': bluetoothServices,
          'writeMode': bluetoothWriteMode
        },
        'observedReads': observedReads,
        'capabilities': {
          'basicRead': (monitoringOnly
                      ? observedReads['telemetry']
                      : observedReads['0x03'])?['result'] ==
                  'received'
              ? 'observed'
              : 'unverified',
          'cellRead': (monitoringOnly
                      ? observedReads['telemetry']
                      : observedReads['0x04'])?['result'] ==
                  'received'
              ? 'observed'
              : 'unverified',
          'modelRead': monitoringOnly && !isBestway
              ? 'unsupported'
              : model.isNotEmpty
                  ? 'observed'
                  : 'unverified',
          'parametersV12Read': monitoringOnly
              ? 'unsupported'
              : parameterValues.length == 32
                  ? 'validated'
                  : 'unverified',
          'mosWrite': monitoringOnly && !isBestway
              ? 'unsupported'
              : mosWriteConfirmed
                  ? 'confirmedByReadback'
                  : lastMosOperation == null
                      ? 'notTested'
                      : lastMosOperation!['acknowledged'] == true
                          ? 'acknowledgedButUnconfirmed'
                          : 'attemptedUnconfirmed',
          'parametersV12Write': monitoringOnly
              ? 'unsupported'
              : parameterWriteConfirmed
                  ? 'confirmedByReadback'
                  : 'notTested',
          'note':
              'O citire reușită nu dovedește permisiunea de scriere. Raportul nu testează scrieri.',
        },
        'sample': sample?.toJson(),
        'readingIntervalSeconds': interval,
        'lastMosOperation': lastMosOperation,
        if (isBestway)
          'bestway': {
            'identity': protocolDiagnostic['identity'],
            'capacityMeaning': 'configuredByBms',
            'configuredCapacityAh': sample?.capacity,
            'remainingCapacityAh': sample?.remaining,
            'socSource': 'remainingCapacityRatio',
            'ownerDeclaredCapacityAh':
                BestwayProtocol.knownUnit(selected?.id ?? '')
                    ? BestwayProtocol.declaredCapacityAh
                    : null,
            'measuredRealCapacityAh': null,
            'lastBluetoothRename': lastBluetoothRename,
          },
        'parametersV12':
            parameterValues.map((k, v) => MapEntry(k.toString(), v)),
        'parametersDecoded': [
          for (final p in parameters)
            if (parameterValues.containsKey(p.id))
              {
                'id': p.id,
                'name': p.label,
                'unit': p.unit,
                'raw': parameterValues[p.id],
                'value': p.decode(parameterValues[p.id]!,
                    largeUnits: (sample?.fet ?? 0) & 128 != 0),
              }
        ],
        'events': events,
        'diagnostics': diagnostics,
      });
  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _reconnect?.cancel();
    service.removeListener(_update);
    service.dispose();
    unawaited(_connection?.cancel());
    unawaited(_transport?.close());
    unawaited(_background(false));
    unawaited(store.close());
    super.dispose();
  }
}
